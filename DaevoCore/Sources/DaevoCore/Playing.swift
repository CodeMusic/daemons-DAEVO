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
    /// 1, and 2 once a second ticket is wanted: `open()` is called for each
    public private(set) var attempt = 1
    /// the film was paused when it failed, so the second try waits for the person
    public private(set) var paused = false

    private let ask: @MainActor () async throws -> Ticket
    private let session: URLSession
    @ObservationIgnored private var places: Places
    /// where this showing has got to, which is exact where a kept place may start over
    @ObservationIgnored private var reached: Double?

    init(_ video: Video, places: Places, session: URLSession, ask: @escaping @MainActor () async throws -> Ticket) {
        (self.video, self.places, self.session, self.ask) = (video, places, session, ask)
    }

    /// Asks for a ticket and looks for the file. Changes nothing when cancelled.
    public func open() async {
        guard state == .asking else { return }
        let now = attempt
        do {
            let ticket = try await ask()
            let url = await Hub.reach(ticket.urls, size: Int64(video.size), session: session)
            guard !Task.isCancelled, now == attempt else { return }
            if let url {
                state = .ready(url)
            } else {
                fail("This TV cannot reach \(video.nodeName), which holds it. See that it is on and on the home network.")   // DRAFT
            }
        } catch is CancellationError {
        } catch {
            if now == attempt { fail(words(error)) }
        }
    }

    /// Seconds to start at, once the player knows the film's length.
    public func start(length: Double) -> Double { reached ?? places.place(of: video.id, length: length) }

    /// Keeps the place. Never call it before the player has got to `start`, or that place is lost.
    public func keep(at seconds: Double) {
        guard seconds.isFinite, seconds >= 0 else { return }
        reached = seconds
        places.keep(video.id, at: seconds, now: Date())
    }

    /// The player failed. A film that `played` is asked for once more, as its ticket may have ended.
    public func stopped(played: Bool, paused: Bool = false, said: String?) {
        guard case .ready = state else { return }
        if played, attempt == 1 {
            self.paused = paused
            attempt = 2
            state = .asking
        } else {
            fail(said, played: played)
        }
    }

    /// On the second try the film had been playing, however far that try got.
    private func fail(_ why: String?, played: Bool = false) {
        let name = video.title.heading
        let what = played || attempt > 1 ? "\(name) stopped playing." : "\(name) could not be opened."   // DRAFT
        state = .failed([what, why].compactMap { $0 }.joined(separator: " "))
    }

    private func words(_ error: any Error) -> String {
        switch error as? HubError {
        case .refused("cannot play"): Readout.why(nil)
        case .refused("away"): "\(video.nodeName), which holds it, is not offering it now. See that it is on."   // DRAFT
        case .refused("not here"): "It is no longer in the library."   // DRAFT
        default: Screens.words(error)
        }
    }
}
