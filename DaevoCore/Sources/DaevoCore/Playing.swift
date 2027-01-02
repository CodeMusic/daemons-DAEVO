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
            state = url.map(State.ready) ?? .failed(
                "\(video.nodeName) holds \(video.title.heading), and this TV cannot reach it. See that it is on and on the home network.")   // DRAFT
        } catch is CancellationError {
        } catch {
            if now == attempt { state = .failed(words(error)) }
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
    public func stopped(played: Bool, said: String?) {
        guard case .ready = state else { return }
        if played, attempt == 1 {
            attempt = 2
            state = .asking
        } else {
            let what = played ? "\(video.title.heading) stopped playing." : "\(video.title.heading) could not be opened."   // DRAFT
            state = .failed([what, said].compactMap { $0 }.joined(separator: " "))
        }
    }

    private func words(_ error: any Error) -> String {
        switch error as? HubError {
        case .refused("cannot play"): Readout.why(nil)
        case .refused("away"): "\(video.nodeName) holds \(video.title.heading), and is not offering it now. See that it is on."   // DRAFT
        case .refused("not here"): "\(video.title.heading) is no longer in the library."   // DRAFT
        default: Screens.words(error)
        }
    }
}
