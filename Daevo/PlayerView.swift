import AVKit
import DaevoCore
import SwiftUI

/// A film on screen: the looking for it, Apple's player, or why not.
struct PlayerView: View {
    let playing: Playing
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            switch playing.state {
            case .asking:
                VStack(spacing: 40) {
                    Text("Looking for \(playing.video.title.heading)…").font(.title3)   // DRAFT
                    ProgressView()
                    Button("Back") { dismiss() }   // DRAFT
                }
            case .ready(let url):
                Player(playing: playing, url: url).id(playing.attempt).ignoresSafeArea()
            case .failed(let words):
                VStack(spacing: 40) {
                    Text(words).font(.title3).multilineTextAlignment(.center).frame(maxWidth: 1200)
                    HStack(spacing: 40) {
                        Button("Try again") { playing.again() }   // DRAFT
                        Button("Back") { dismiss() }   // DRAFT
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: playing.attempt) { await playing.open() }
    }
}

private struct Player: UIViewControllerRepresentable {
    let playing: Playing
    let url: URL

    func makeCoordinator() -> Watch { Watch(playing, url: url) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let watch = context.coordinator
        let readout = UIHostingController(rootView: ReadoutPanel(video: playing.video, item: watch.item))
        readout.title = "THE READOUT"   // DRAFT
        readout.preferredContentSize = CGSize(width: 0, height: 360)
        let controller = AVPlayerViewController()
        controller.player = watch.player
        controller.delegate = watch
        controller.customInfoViewControllers = [readout]
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Watch) {
        coordinator.leave()
        controller.player = nil
    }
}

/// Starts one player at the kept place, keeps the place while it plays, and tells `Playing` when it fails.
@MainActor private final class Watch: NSObject, @preconcurrency AVPlayerViewControllerDelegate {
    let item: AVPlayerItem
    let player: AVPlayer
    private let playing: Playing
    private var opening: Task<Void, Never>?
    /// the opening seek is over, so the player's time may be kept
    private var opened = false
    /// the opening seek was cut short, so the player may still say 0
    private var cut = false
    /// the person moved to another time
    private var sought = false
    private var paused: Bool
    private var ended = false
    private var status: NSKeyValueObservation?
    private var notices: [any NSObjectProtocol] = []
    private var clock: Any?

    init(_ playing: Playing, url: URL) {
        self.playing = playing
        paused = playing.paused
        item = AVPlayerItem(url: url)
        player = AVPlayer()
        super.init()
        item.externalMetadata = [Self.title(playing.video.title.heading)]
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        status = item.observe(\.status) { [weak self] _, _ in
            Task { @MainActor in self?.statusChanged() }
        }
        notices.append(NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] note in
            let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? any Error
            let said = error?.localizedDescription
            MainActor.assumeIsolated { self?.failed(said) }
        })
        let why = AVPlayer.rateDidChangeReasonKey
        notices.append(NotificationCenter.default.addObserver(
            forName: AVPlayer.rateDidChangeNotification, object: player, queue: .main
        ) { [weak self] note in
            let reason = note.userInfo?[why] as? AVPlayer.RateDidChangeReason
            MainActor.assumeIsolated { self?.rateChanged(reason) }
        })
        player.replaceCurrentItem(with: item)
    }

    /// The person left, or a second try takes over.
    func leave() {
        if opened { passed(player.currentTime().seconds) }
        end()
    }

    private func statusChanged() {
        switch item.status {
        case .readyToPlay: if opening == nil, !ended { opening = Task { await open() } }
        case .failed: failed(item.error?.localizedDescription)
        default: break
        }
    }

    private func open() async {
        let length = item.duration.seconds
        let place = playing.start(length: length.isFinite && length > 0 ? length : playing.video.facts.seconds ?? 0)
        if place > 0 {
            cut = await !seek(to: place)
            // a move of the person's own stands; otherwise the place is still wanted
            if cut, !sought, !ended, player.currentTime().seconds < 1 { cut = await !seek(to: place) }
        }
        guard !ended, item.status == .readyToPlay else { return }
        opened = true
        clock = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 10, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.passed(time.seconds) }
        }
        if !paused { player.play() }
    }

    private func seek(to seconds: Double) async -> Bool {
        let second = CMTime(seconds: 1, preferredTimescale: 600)
        return await player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                                 toleranceBefore: second, toleranceAfter: second)
    }

    /// Called only for the person's own moves, before the player makes them.
    func playerViewController(_ controller: AVPlayerViewController, timeToSeekAfterUserNavigatedFrom oldTime: CMTime,
                              to targetTime: CMTime) -> CMTime {
        sought = true
        playing.sought()
        return targetTime
    }

    /// A rate that fell because the film failed is not a pause.
    private func rateChanged(_ reason: AVPlayer.RateDidChangeReason?) {
        if player.rate != 0 {
            paused = false
        } else if reason == .setRateCalled || reason == .appBackgrounded || reason == .audioSessionInterrupted {
            paused = true
        }
    }

    private func passed(_ seconds: Double) {
        // until the person's own move lands the player still says 0, which would lose the kept place
        if cut, seconds == 0 { return }
        if !ended, item.status == .readyToPlay { playing.keep(at: seconds) }
    }

    private func failed(_ said: String?) {
        guard !ended else { return }
        // a failed item may say 0, which is no place
        let at = player.currentTime().seconds
        if opened, at.isFinite, at > 0 { playing.keep(at: at) }
        end()
        playing.stopped(played: opened, paused: paused, said: said)
    }

    private func end() {
        ended = true
        opening?.cancel()
        status = nil
        if let clock { player.removeTimeObserver(clock) }
        notices.forEach(NotificationCenter.default.removeObserver)
        (clock, notices) = (nil, [])
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    private static func title(_ name: String) -> AVMetadataItem {
        let title = AVMutableMetadataItem()
        title.identifier = .commonIdentifierTitle
        title.value = name as NSString
        title.extendedLanguageTag = "und"
        return title
    }
}

/// THE READOUT beside the film: the file as the hub read it, and what the player reports now.
private struct ReadoutPanel: View {
    let video: Video
    let item: AVPlayerItem
    @State private var stream: String?
    @FocusState private var line: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let stream {
                    ReadoutLines(name: "STREAM", lines: [stream], line: $line)   // DRAFT
                }
                ReadoutLines(name: "FILE", lines: Readout.file(video.facts), line: $line, from: 1)   // DRAFT
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task {
            while !Task.isCancelled {
                stream = await Self.read(item)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Off the main thread, as reading the log may block.
    private static func read(_ item: AVPlayerItem) async -> String? {
        await Task.detached {
            guard let last = item.accessLog()?.events.last else { return nil }
            return Readout.stream(observedBitRate: last.observedBitrate, indicatedBitRate: last.indicatedBitrate,
                                  stalls: last.numberOfStalls, droppedFrames: last.numberOfDroppedVideoFrames)
        }.value
    }
}

/// Each line takes the focus, which is what scrolls a long list on a TV.
struct ReadoutLines: View {
    let name: String
    let lines: [String]
    let line: FocusState<Int?>.Binding
    /// the first line's number, where lists share a focus
    var from = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.headline)
            ForEach(Array(lines.enumerated()), id: \.offset) { n, text in
                Text(text)
                    .font(.callout.monospaced())
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.secondary.opacity(line.wrappedValue == from + n ? 0.3 : 0), in: .rect(cornerRadius: 8))
                    .focusable()
                    .focused(line, equals: from + n)
            }
        }
        .focusSection()
    }
}
