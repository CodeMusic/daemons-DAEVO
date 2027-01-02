import Foundation
import Testing
@testable import DaevoCore

private let home = URL(string: "http://192.168.0.10:4761/v/one")!
private let again = URL(string: "http://192.168.0.10:4761/v/two")!

private let film = Video(id: "v1", node: "den", nodeName: "Den", path: "films/Example (2001).mp4", size: 1000,
                         title: .film(name: "Example", year: 2001),
                         facts: Facts(video: .init(codec: "h264", width: 1920, height: 1080)), plays: true)

/// hands out each answer in turn, then the last again
@MainActor private final class Tickets {
    private var answers: [Result<Ticket, any Error>]
    private(set) var asked = 0
    init(_ answers: Result<Ticket, any Error>...) { self.answers = answers }

    func next() throws -> Ticket {
        asked += 1
        return try (answers.count > 1 ? answers.removeFirst() : answers[0]).get()
    }
}

private func ticket(_ url: URL) -> Result<Ticket, any Error> { .success(Ticket(urls: [url], until: .distantFuture)) }

private actor Waits {
    private(set) var all: [Duration] = []
    func add(_ wait: Duration) { all.append(wait) }
}

// nested so that it is serialized with the other users of Stub
extension HubTests {
    @MainActor @Suite final class PlayingTests {
        private let suite = "playing-" + UUID().uuidString
        private let defaults: UserDefaults
        init() { defaults = UserDefaults(suiteName: suite)! }
        deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

        private func playing(_ tickets: Tickets, size: Int = 1000) -> Playing {
            let session = Stub.session { _ in (206, "x") }
            Stub.headers = { _ in ["Content-Range": "bytes 0-0/\(size)"] }
            return Playing(film, places: Places(defaults: defaults), session: session) { try tickets.next() }
        }

        /// a node that gives each status in turn, then the last again, with the waits between kept in `waits`
        private func playing(_ tickets: Tickets, answering statuses: [Int], waits: Waits = Waits()) -> Playing {
            let session = Stub.session { _ in (statuses[min(Stub.asked.count, statuses.count) - 1], "x") }
            Stub.headers = { _ in ["Content-Range": "bytes 0-0/1000"] }
            return Playing(film, places: Places(defaults: defaults), session: session, wait: { await waits.add($0) }) { try tickets.next() }
        }

        private func said(_ p: Playing) -> String? {
            if case .failed(let words) = p.state { words } else { nil }
        }

        @Test func aFilmIsAskedForAndReached() async {
            let p = playing(Tickets(ticket(home)))
            #expect(p.state == .asking)
            await p.open()
            #expect(p.state == .ready(home))
        }

        @Test func aFileNotReachedNamesTheMachineAndTheFilm() async {
            let p = playing(Tickets(ticket(home)), size: 999)
            await p.open()
            #expect(said(p)?.contains("Den") == true)
            #expect(said(p)?.hasPrefix("Example could not be opened.") == true)
        }

        @Test func aBusyMachineIsAskedAgain() async {
            let tickets = Tickets(ticket(home)), waits = Waits()
            let p = playing(tickets, answering: [503, 206], waits: waits)
            await p.open()
            #expect(p.state == .ready(home))
            #expect(await waits.all == [.seconds(2)])
            #expect(tickets.asked == 1)
        }

        @Test func aMachineThatStaysBusyIsSaidToBe() async {
            let waits = Waits()
            let p = playing(Tickets(ticket(home)), answering: [503], waits: waits)
            await p.open()
            #expect(Stub.asked.count == 4)
            #expect(await waits.all == [.seconds(2), .seconds(2), .seconds(2)])
            #expect(said(p)?.contains("Den, which holds it, is busy") == true)
        }

        @Test func leavingWhileItIsBusySaysNothing() async {
            let session = Stub.session { _ in (503, "x") }
            let p = Playing(film, places: Places(defaults: defaults), session: session,
                            wait: { _ in throw CancellationError() }) { try ticket(home).get() }
            await p.open()
            #expect(p.state == .asking)
            #expect(Stub.asked.count == 1)
        }

        @Test func aMachineWithoutTheFilmIsNotSaidToBeOutOfReach() async {
            let p = playing(Tickets(ticket(home)), answering: [404])
            await p.open()
            #expect(Stub.asked.count == 1)
            #expect(said(p)?.contains("Den answered") == true)
            #expect(said(p)?.contains("cannot reach") == false)
        }

        @Test func aMachineThatDoesNotAnswerIsOutOfReach() async {
            let session = Stub.session { _ in throw URLError(.cannotConnectToHost) }
            let p = Playing(film, places: Places(defaults: defaults), session: session) { try ticket(home).get() }
            await p.open()
            #expect(said(p)?.contains("cannot reach Den") == true)
        }

        @Test func tryingAgainStartsOverWithAFreshTicket() async {
            let tickets = Tickets(ticket(home), ticket(again))
            let p = playing(tickets, answering: [404, 206])
            p.again()
            #expect(p.attempt == 1)
            await p.open()
            p.again()
            #expect(p.state == .asking && p.attempt == 2)
            await p.open()
            #expect(p.state == .ready(again))
            // it has its second try as a first showing does
            p.keep(at: 600)
            p.stopped(played: true, paused: true, said: nil)
            #expect(p.state == .asking && p.attempt == 3 && p.paused)
            await p.open()
            p.stopped(played: true, said: "Lost")
            p.again()
            #expect(p.state == .asking && !p.paused)
            #expect(p.start(length: 7200) == 600)
        }

        @Test(arguments: ["container", "video", "audio", "not read yet"]) func theHubsReasonIsWorded(reason: String) async {
            let p = playing(Tickets(.failure(HubError.refused("cannot play", reason: reason))))
            await p.open()
            #expect(said(p) == "Example could not be opened. " + Readout.why(reason))
        }

        @Test(arguments: [HubError.refused("cannot play"), .refused("away"), .refused("not here"), .unreachable, .unexpected(500)])
        func aHubsFailureIsSaidInPlainWordsWithTheFilmsName(error: HubError) async {
            let p = playing(Tickets(.failure(error)))
            await p.open()
            #expect(said(p)?.hasPrefix("Example could not be opened. ") == true)
            if case .refused(let hub, _) = error { #expect(said(p)?.contains(hub) == false) }
        }

        @Test func aSecondTryThatFailsSaysTheFilmStopped() async {
            for second in [ticket(again), .failure(HubError.unreachable)] {
                let p = playing(Tickets(ticket(home), second))
                await p.open()
                p.stopped(played: true, said: nil)
                await p.open()
                p.stopped(played: false, said: "Cannot Open")
                #expect(said(p)?.hasPrefix("Example stopped playing. ") == true)
            }
        }

        @Test(arguments: [true, false]) func aSecondTryIsPausedIfTheFilmWas(paused: Bool) async {
            let p = playing(Tickets(ticket(home)))
            #expect(!p.paused)
            await p.open()
            p.stopped(played: true, paused: paused, said: nil)
            #expect(p.paused == paused)
        }

        @Test func aCancelledAskingSaysNothing() async {
            let p = playing(Tickets(.failure(CancellationError())))
            await p.open()
            #expect(p.state == .asking)
        }

        @Test func aFilmThatNeverPlayedIsNotAskedForAgain() async {
            let tickets = Tickets(ticket(home))
            let p = playing(tickets)
            await p.open()
            p.stopped(played: false, said: "Cannot Open")
            #expect(said(p)?.contains("Example") == true)
            #expect(said(p)?.contains("Cannot Open") == true)
            #expect(tickets.asked == 1 && p.attempt == 1)
        }

        @Test func aFilmThatWasPlayingIsAskedForOnceMore() async {
            let tickets = Tickets(ticket(home), ticket(again))
            let p = playing(tickets)
            await p.open()
            p.keep(at: 600)
            p.stopped(played: true, said: nil)
            #expect(p.state == .asking && p.attempt == 2)
            // the same failure told twice
            p.stopped(played: true, said: nil)
            #expect(p.state == .asking)
            await p.open()
            #expect(p.state == .ready(again))
            #expect(p.start(length: 7200) == 600)
            p.stopped(played: true, said: "Lost")
            #expect(said(p)?.contains("Lost") == true)
            #expect(tickets.asked == 2)
        }

        @Test(arguments: [20.0, 980]) func theSecondTryCarriesOnEvenInTheFirstOrLastMinute(at: Double) async {
            let p = playing(Tickets(ticket(home)))
            await p.open()
            p.keep(at: at)
            p.stopped(played: true, said: nil)
            #expect(p.start(length: 1000) == at)
            // a new showing starts over
            #expect(playing(Tickets(ticket(home))).start(length: 1000) == 0)
        }

        @Test func aNewShowingStartsWhereTheLastWasLeft() {
            playing(Tickets(ticket(home))).keep(at: 600)
            let p = playing(Tickets(ticket(home)))
            p.keep(at: .nan)
            #expect(p.start(length: 7200) == 600)
        }

        private var kept: Double { Places(defaults: defaults).place(of: film.id, length: 7200) }

        /// the opening seek did not take, so the film began at 0
        @Test func theFirstMinuteForgetsNothingUntilThePersonHasSought() {
            playing(Tickets(ticket(home))).keep(at: 600)
            let p = playing(Tickets(ticket(home)))
            p.keep(at: 10)
            #expect(kept == 600)
            p.sought()
            p.keep(at: 10)
            #expect(kept == 0)
        }

        @Test func onceBeyondTheFirstMinuteGoingBackForgets() {
            let p = playing(Tickets(ticket(home)))
            p.keep(at: 70)
            #expect(kept == 70)
            p.keep(at: 10)
            #expect(kept == 0)
        }

        @Test func theSecondTryForgetsNothingUntilThePersonHasSought() async {
            let p = playing(Tickets(ticket(home)))
            await p.open()
            p.sought()
            p.keep(at: 600)
            p.stopped(played: true, said: nil)
            await p.open()
            p.keep(at: 10)
            #expect(kept == 600)
        }
    }
}
