// THROWAWAY (C-860, step 1): plays what spike/rewrap.sh made and prints what Apple's player and the screen report.
// Nothing here is kept. Change SERVER if the Mac serving the files has another name.
import AVKit
import SwiftUI

let SERVER = "http://roverbyteseer.local:4790"

@main
struct DaevoSpikeApp: App {
    var body: some Scene { WindowGroup { ListPage() } }
}

struct ListPage: View {
    @State private var names: [String] = []
    @State private var problem = ""
    var body: some View {
        NavigationStack {
            List(names, id: \.self) { name in
                NavigationLink(name) { PlayerPage(name: name).ignoresSafeArea() }
            }
            .navigationTitle("DAEVO test · \(names.count) files")
            .overlay { if names.isEmpty { Text(problem.isEmpty ? "Asking \(SERVER) ..." : problem) } }
        }
        .task { await load() }
    }
    func load() async {
        do {
            let (data, _) = try await URLSession.shared.data(from: URL(string: "\(SERVER)/list.json")!)
            names = try JSONDecoder().decode([String].self, from: data)
            if names.isEmpty { problem = "The server answered with no files. Run rewrap.sh first." }
        } catch { problem = "Could not reach \(SERVER): \(error.localizedDescription)" }
    }
}

struct PlayerPage: UIViewControllerRepresentable {
    let name: String
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let item = AVPlayerItem(url: URL(string: "\(SERVER)/\(name)/index.m3u8")!)
        let player = AVPlayer(playerItem: item)
        let page = AVPlayerViewController()
        page.player = player
        page.appliesPreferredDisplayCriteriaAutomatically = true   // let the TV's mode follow the film
        let readout = ReadoutController(player: player)
        page.customOverlayViewController = readout
        context.coordinator.readout = readout
        player.play()
        return page
    }
    func updateUIViewController(_ page: AVPlayerViewController, context: Context) {}
    static func dismantleUIViewController(_ page: AVPlayerViewController, coordinator: Coordinator) {
        page.player?.pause(); coordinator.readout?.stop()
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var readout: ReadoutController? }
}

final class ReadoutController: UIViewController {
    private let player: AVPlayer
    private let label = UILabel()
    private var timer: Timer?
    init(player: AVPlayer) { self.player = player; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        label.numberOfLines = 0
        label.font = .monospacedSystemFont(ofSize: 26, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 80),
                                     label.topAnchor.constraint(equalTo: view.topAnchor, constant: 60)])
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }
    func stop() { timer?.invalidate() }

    @MainActor private func refresh() async {
        guard let item = player.currentItem else { return }
        var lines: [String] = []
        // STREAM: what Apple's player says it is being sent
        if let e = item.accessLog()?.events.last {
            lines.append(String(format: "STREAM  said %.1f Mb/s · measured %.1f Mb/s · %d stalls · %d dropped frames",
                                e.indicatedBitrate / 1e6, e.observedBitrate / 1e6, e.numberOfStalls, e.numberOfDroppedVideoFrames))
        } else { lines.append("STREAM  no report yet") }
        if let e = item.errorLog()?.events.last { lines.append("ERROR   \(e.errorStatusCode) \(e.errorComment ?? "")") }
        if let e = item.error { lines.append("FAILED  \(e.localizedDescription)") }
        // PICTURE: what the player decoded
        let size = item.presentationSize
        var picture = "PICTURE \(Int(size.width))x\(Int(size.height))"
        for track in item.tracks where track.assetTrack?.mediaType == .video {
            picture += String(format: " · %.3f fps", track.currentVideoFrameRate)
            if let formats = try? await track.assetTrack?.load(.formatDescriptions), let f = formats.first {
                let ext = CMFormatDescriptionGetExtensions(f) as? [String: Any] ?? [:]
                let codec = CMFormatDescriptionGetMediaSubType(f)
                picture += " · " + fourCC(codec)
                picture += " · primaries \(ext[kCMFormatDescriptionExtension_ColorPrimaries as String] ?? "?")"
                picture += " · transfer \(ext[kCMFormatDescriptionExtension_TransferFunction as String] ?? "?")"
                picture += " · matrix \(ext[kCMFormatDescriptionExtension_YCbCrMatrix as String] ?? "?")"
                picture += " · depth \(ext[kCMFormatDescriptionExtension_BitsPerComponent as String] ?? "?")"
            }
        }
        lines.append(picture)
        // SCREEN: what this Apple TV can send and is being asked to send
        var screen = "SCREEN  HDR allowed here: \(AVPlayer.eligibleForHDRPlayback) · modes: \(hdrModes())"
        if let manager = view.window?.avDisplayManager {
            screen += " · switching: \(manager.isDisplayModeSwitchInProgress)"
            screen += " · match content on: \(manager.isDisplayCriteriaMatchingEnabled)"
        }
        screen += " · gamut: \(traitCollection.displayGamut == .P3 ? "P3" : "sRGB")"
        lines.append(screen)
        label.text = " " + lines.joined(separator: " \n ") + " "
        print(lines.joined(separator: "\n"))
    }
    private func hdrModes() -> String {
        let m = AVPlayer.availableHDRModes
        var out: [String] = []
        if m.contains(.hlg) { out.append("HLG") }
        if m.contains(.hdr10) { out.append("HDR10") }
        if m.contains(.dolbyVision) { out.append("Dolby Vision") }
        return out.isEmpty ? "none" : out.joined(separator: ", ")
    }
    private func fourCC(_ c: FourCharCode) -> String {
        String(bytes: [UInt8(c >> 24 & 255), UInt8(c >> 16 & 255), UInt8(c >> 8 & 255), UInt8(c & 255)], encoding: .ascii) ?? "?"
    }
}
