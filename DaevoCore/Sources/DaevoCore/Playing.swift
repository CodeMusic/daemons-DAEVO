import Foundation
import Observation

/// One film from PLAY to leaving it: its ticket, where its file was reached, and where it has got to.
@MainActor @Observable public final class Playing: Identifiable {
    public enum State: Equatable, Sendable {
        case asking
        /// the URL carries the ticket, so it is never logged
        case ready(URL)
        case failed(String)
    }

    public let video: Video
    public private(set) var state = State.asking
    /// one more each time another ticket is wanted: `open()` is called for each
    public private(set) var attempt = 1
    /// the film was paused when it failed, so the second try waits for the person
    public private(set) var paused = false

    private let ask: @MainActor () async throws -> Ticket
    private let session: URLSession
    private let wait: @Sendable (Duration) async throws -> Void
    /// the film had been playing, and was asked for once more without the person
    @ObservationIgnored private var second = false
    @ObservationIgnored private var places: Places
    /// where this showing has got to, which is exact where a kept place may start over
    @ObservationIgnored private var reached: Double?
    /// a time in the first minute is one the person went back to, and not a film that began at 0 for want of its place
    @ObservationIgnored private var settled = false

    init(_ video: Video, places: Places, session: URLSession,
         wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         ask: @escaping @MainActor () async throws -> Ticket) {
        (self.video, self.places, self.session, self.wait, self.ask) = (video, places, session, wait, ask)
    }

    /// Asks for a ticket and looks for the file, again for a while where the machine is busy. Changes nothing when cancelled.
    public func open() async {
        guard state == .asking else { return }
        let now = attempt
        do {
            let ticket = try await ask()
            var found = await Hub.reach(ticket.urls, size: Int64(video.size), session: session)
            var tries = 3
            while found == .busy, tries > 0, now == attempt {
                tries -= 1
                try await wait(.seconds(2))
                found = await Hub.reach(ticket.urls, size: Int64(video.size), session: session)
            }
            guard !Task.isCancelled, now == attempt else { return }
            switch found {
            case .found(let url):
                state = .ready(url)
            case .busy:
                fail("\(video.nodeName), which holds it, is busy. Try again shortly.")   // DRAFT
            case .notTheFilm:
                fail("\(video.nodeName) answered, but not with this film. It may have been moved or changed there.")   // DRAFT
            case .noAnswer:
                fail("This TV cannot reach \(video.nodeName), which holds it. See that it is on and on the home network.")   // DRAFT
            }
        } catch is CancellationError {
        } catch {
            if now == attempt { fail(words(error)) }
        }
    }

    /// Seconds to start at, once the player knows the film's length.
    public func start(length: Double) -> Double { reached ?? places.place(of: video.id, length: length) }

    /// The person moved to another time.
    public func sought() { settled = true }

    /// Keeps the place. A time in the first minute forgets the kept one only once the person has sought or been beyond it.
    public func keep(at seconds: Double) {
        guard seconds.isFinite, seconds >= 0 else { return }
        reached = seconds
        if seconds >= 60 { settled = true }
        if settled { places.keep(video.id, at: seconds, now: Date()) }
    }

    /// The player failed. A film that `played` is asked for once more, as its ticket may have ended.
    public func stopped(played: Bool, paused: Bool = false, said: String?) {
        guard case .ready = state else { return }
        if played, !second {
            askAgain(second: true, paused: paused)
        } else {
            fail(said, played: played)
        }
    }

    /// The person wants to try once more after a failure: a fresh ticket, and the place it had got to.
    public func again() {
        guard case .failed = state else { return }
        askAgain(second: false, paused: false)
    }

    private func askAgain(second: Bool, paused: Bool) {
        (self.second, self.paused, settled) = (second, paused, false)
        attempt += 1
        state = .asking
    }

    /// On the second try the film had been playing, however far that try got.
    private func fail(_ why: String?, played: Bool = false) {
        let name = video.title.heading
        let what = played || second ? "\(name) stopped playing." : "\(name) could not be opened."   // DRAFT
        state = .failed([what, why].compactMap { $0 }.joined(separator: " "))
    }

    private func words(_ error: any Error) -> String {
        switch error as? HubError {
        case .refused("cannot play", let reason): Readout.why(reason)
        case .refused("away", _): "\(video.nodeName), which holds it, is not offering it now. See that it is on."   // DRAFT
        case .refused("not here", _): "It is no longer in the library."   // DRAFT
        default: Screens.words(error)
        }
    }
}
