import Foundation
import Testing
@testable import DaevoCore

private final class Keys: KeyStore {
    var key: String?
    var broken = false
    init(_ key: String? = nil) { self.key = key }
    func get() -> String? { key }
    func set(_ key: String) -> Bool {
        if !broken { self.key = key }
        return !broken
    }
    func clear() { key = nil }
}

private final class Kept: Notes {
    var address: String?
    var device: String?
    init(address: String? = nil) { self.address = address }
}

/// a hub with `total` invented films, `page` at a time
private func hub(total: Int = 1, page: Int = 200, bad: Set<Int> = [],
                 shown: String = #"[{"personality":101,"name":"D1","species":1,"art":"/art/party/0.png?p=101"}]"#,
                 party: String = #"{"lead":101,"daemons":[101]}"#) -> @Sendable (URLRequest) throws -> (Int, String) {
    { request in
        switch request.url!.path {
        case "/api/pair": return (200, #"{"token":"a-key","name":"Den"}"#)
        case "/api/daevo/party": return (200, #"{"party":\#(party),"most":6,"shown":\#(shown)}"#)
        case "/api/daevo/members": return (200, #"{"members":[{"id":"a","name":"Ada"},{"id":"b","name":"Bea"}],"watching":["b"],"me":null}"#)
        case "/api/daevo/watching": return (200, #"{"watching":[]}"#)
        default:
            let from = Int(request.url!.query!.dropFirst("from=".count))!
            let videos = (from..<max(from, min(from + page, total))).map { i in
                bad.contains(i) ? #"{"id":"v\#(i)"}"# : videoJSON(title: #"{"kind":"film","name":"Lanterns \#(i)","year":null}"#, facts: bareFacts)
                    .replacingOccurrences(of: "0123456789abcdef", with: "v\(i)")
            }
            return (200, #"{"videos":[\#(videos.joined(separator: ","))],"total":\#(total),"from":\#(from)}"#)
        }
    }
}

private let down: @Sendable (URLRequest) throws -> (Int, String) = { _ in throw URLError(.cannotConnectToHost) }
private let forgotten: @Sendable (URLRequest) throws -> (Int, String) = { _ in (403, #"{"error":"no"}"#) }

private func asked(_ path: String) -> [URLRequest] { Stub.asked.filter { $0.url?.path == path } }

private func watchingSent() -> [[String]] {
    zip(Stub.asked, Stub.bodies).filter { $0.0.url?.path == "/api/daevo/watching" }
        .compactMap { try? JSONDecoder().decode([String: [String]].self, from: $0.1)["members"] }
}

/// after two seconds records an issue and lets everything held go, so the test ends
@MainActor private func until(_ met: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let deadline = ContinuousClock.now + .seconds(2)
    while !met() {
        guard ContinuousClock.now < deadline else {
            Issue.record("waited two seconds", sourceLocation: sourceLocation)
            Stub.holds = { _ in false }
            Stub.release()
            return
        }
        try? await Task.sleep(for: .milliseconds(1))
    }
}

// nested so that it is serialized with the other users of Stub
extension HubTests {
    @MainActor @Suite struct ScreensTests {
        private func screens(_ keys: Keys, _ kept: Kept = Kept(address: "hub.test"),
                             _ answer: @escaping @Sendable (URLRequest) throws -> (Int, String)) -> Screens {
            Screens(keys: keys, notes: kept, session: Stub.session(answer))
        }

        @Test func withNoKeyTheDoorIsPairing() async {
            let s = screens(Keys(), Kept(), hub())
            #expect(s.door == .pairing(said: nil))
            await s.open()
            #expect(s.door == .pairing(said: nil))
            #expect(Stub.asked.isEmpty)
        }

        @Test func aRightCodeKeepsTheKeyAndOpensHome() async {
            let keys = Keys(), kept = Kept()
            let s = screens(keys, kept, hub())
            await s.pair(address: "hub.test", code: " 123456 ")
            #expect(keys.key == "a-key")
            #expect(kept.address == "hub.test")
            #expect(s.door == .home)
            #expect(s.loaded && !s.loading)
            #expect(s.people.map(\.name) == ["Ada", "Bea"])
            #expect(s.watching == ["b"])
            #expect(s.videos.count == 1 && s.total == 1)
            #expect(asked("/api/pair").first?.url?.absoluteString == "http://hub.test:4730/api/pair")
            #expect(asked("/api/daevo/party").first?.value(forHTTPHeaderField: "Authorization") == "Bearer a-key")
        }

        @Test func theDeviceIdIsMadeOnceAndIsOneTheHubTakes() async throws {
            let kept = Kept()
            let s = screens(Keys(), kept, { _ in (403, #"{"error":"that code is not right"}"#) })
            await s.pair(address: "hub.test", code: "1")
            let first = try #require(kept.device)
            #expect(first.wholeMatch(of: /[a-z0-9][a-z0-9-]{2,47}/) != nil)
            await s.pair(address: "hub.test", code: "2")
            #expect(kept.device == first)
        }

        @Test func aWrongCodeSaysTheHubsWordsAndKeepsTheAddress() async {
            let keys = Keys(), kept = Kept(address: "hub.test")
            let s = screens(keys, kept, { _ in (403, #"{"error":"that code is not right"}"#) })
            await s.pair(address: "hub.test:4731", code: "000000")
            #expect(s.door == .pairing(said: "that code is not right"))
            #expect(kept.address == "hub.test")
            #expect(s.address == "hub.test:4731")
            #expect(keys.key == nil && !s.loading)
        }

        @Test func pairingWithNoHubStaysOnPairingWithWords() async {
            let s = screens(Keys(), Kept(), down)
            await s.pair(address: "hub.test", code: "123456")
            guard case .pairing(let said) = s.door else { Issue.record("\(s.door)"); return }
            #expect(said != nil)
        }

        @Test func anAddressThatIsNotOneAsksNothing() async {
            let s = screens(Keys(), Kept(), hub())
            await s.pair(address: "  ", code: "123456")
            guard case .pairing(let said) = s.door else { Issue.record("\(s.door)"); return }
            #expect(said != nil)
            #expect(Stub.asked.isEmpty)
        }

        @Test(arguments: [
            ("daemons-hub.local", "http://daemons-hub.local:4730"),
            (" 192.0.2.9 ", "http://192.0.2.9:4730"),
            ("daemons-hub.local:8080", "http://daemons-hub.local:8080"),
            ("http://daemons-hub.local:4730/", "http://daemons-hub.local:4730"),
            ("Http://daemons-hub.local", "http://daemons-hub.local:4730"),
        ])
        func anAddressAsTyped(typed: String, url: String) {
            #expect(Screens.hubURL(typed)?.absoluteString == url)
        }

        @Test(arguments: ["", "   ", "two words", "ftp://daemons-hub.local", "http://"])
        func notAnAddress(typed: String) { #expect(Screens.hubURL(typed) == nil) }

        @Test func aForgottenKeyOnOpenReturnsToPairing() async {
            let keys = Keys("old")
            let s = screens(keys, Kept(address: "hub.test"), forgotten)
            #expect(s.door == .home && !s.loaded)
            await s.open()
            guard case .pairing(let said) = s.door else { Issue.record("\(s.door)"); return }
            #expect(said?.contains("outside") == true)
            #expect(keys.key == "old" && !s.loaded && s.paired)
            #expect(s.address == "hub.test")
            Stub.answer = hub()
            await s.open()
            #expect(s.door == .home && s.loaded)
        }

        @Test func aForgottenKeyFromWatching() async {
            let keys = Keys("k")
            let s = screens(keys, Kept(address: "hub.test"), hub())
            await s.open()
            Stub.answer = forgotten
            await s.toggleWatching("a")
            guard case .pairing = s.door else { Issue.record("\(s.door)"); return }
            #expect(keys.key == "k")
        }

        @Test func noHubFromWatchingIsLost() async {
            let keys = Keys("k")
            let s = screens(keys, Kept(address: "hub.test"), hub())
            await s.open()
            Stub.answer = down
            await s.toggleWatching("a")
            guard case .lost = s.door else { Issue.record("\(s.door)"); return }
            #expect(keys.key == "k")
        }

        /// a reload that finds the key forgotten, while `path` is asked for and then fails as unreachable
        private func lateFailure(of path: String, _ ask: @escaping @MainActor (Screens) async -> Void) async {
            let keys = Keys("k")
            let s = screens(keys, Kept(address: "hub.test"), hub(total: 3, page: 2))
            await s.open()
            let fine = hub(total: 3, page: 2)
            Stub.answer = { request in
                if request.url!.path == "/api/daevo/members" { return (403, #"{"error":"no"}"#) }
                if request.url!.path == path { throw URLError(.cannotConnectToHost) }
                return try fine(request)
            }
            Stub.holds = { $0.url?.path == "/api/daevo/members" || $0.url?.path == path }
            let reload = Task { await s.open() }
            await until { !Stub.held.isEmpty }
            let late = Task { await ask(s) }
            await until { Stub.held.count == 2 }
            Stub.release { $0.url?.path == "/api/daevo/members" }
            await reload.value
            let door = s.door
            Stub.release()
            await late.value
            guard case .pairing(let said) = door else { Issue.record("\(door)"); return }
            #expect(said?.contains("outside") == true)
            #expect(s.door == door)
            #expect(keys.key == "k")
        }

        @Test func aLateChoiceFailureDoesNotCoverTheForgottenWords() async {
            await lateFailure(of: "/api/daevo/watching") { await $0.toggleWatching("a") }
        }

        @Test func aLatePartFailureDoesNotCoverTheForgottenWords() async {
            await lateFailure(of: "/api/daevo/library") { s in await s.nearEnd(of: s.videos.last!) }
        }

        @Test func aForgottenKeyFromTheNextPart() async throws {
            let keys = Keys("k")
            let s = screens(keys, Kept(address: "hub.test"), hub(total: 3, page: 2))
            await s.open()
            Stub.answer = forgotten
            await s.nearEnd(of: try #require(s.videos.last))
            guard case .pairing = s.door else { Issue.record("\(s.door)"); return }
            #expect(keys.key == "k")
        }

        @Test func noHubIsLostAndOpenTriesAgain() async {
            let keys = Keys("k")
            let s = screens(keys, Kept(address: "hub.test"), down)
            await s.open()
            guard case .lost = s.door else { Issue.record("\(s.door)"); return }
            #expect(keys.key == "k" && !s.loading)
            Stub.answer = hub()
            await s.open()
            #expect(s.door == .home && s.loaded)
        }

        @Test func aBrokenHubIsLostInWords() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), { _ in (500, "") })
            await s.open()
            guard case .lost(let words) = s.door else { Issue.record("\(s.door)"); return }
            #expect(words.contains("500"))
        }

        @Test func pairingAgainFromLost() async {
            let keys = Keys("k")
            let s = screens(keys, Kept(address: "hub.test"), down)
            await s.open()
            s.pairAgain()
            #expect(s.door == .pairing(said: nil))
            #expect(keys.key == "k")
        }

        @Test func pairingAgainIsNotUndoneByALateAnswer() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            Stub.holds = { $0.url?.path == "/api/daevo/party" }
            let opening = Task { await s.open() }
            await until { s.loading && !Stub.held.isEmpty }
            s.pairAgain()
            #expect(!s.loading)
            Stub.holds = { _ in false }
            Stub.release()
            await opening.value
            #expect(s.door == .pairing(said: nil))
        }

        @Test func aKeyThatCannotBeKeptIsSaid() async {
            let keys = Keys()
            keys.broken = true
            let s = screens(keys, Kept(), hub())
            await s.pair(address: "hub.test", code: "123456")
            guard case .pairing(let said) = s.door else { Issue.record("\(s.door)"); return }
            #expect(said?.contains("keep") == true)
            #expect(!s.loaded && !s.loading)
            #expect(asked("/api/daevo/party").isEmpty)
        }

        @Test func openingWithNoKeyKeepsTheWordsAlreadyThere() async {
            let s = screens(Keys("old"), Kept(address: "hub.test"), forgotten)
            await s.open()
            let door = s.door
            await s.open()
            #expect(s.door == door && door != .pairing(said: nil))
        }

        @Test func typingClearsTheWords() async {
            let s = screens(Keys(), Kept(), { _ in (403, #"{"error":"that code is not right"}"#) })
            await s.pair(address: "hub.test", code: "1")
            s.typing()
            #expect(s.door == .pairing(said: nil))
        }

        @Test func aRefreshKeepsALibraryOfTheSameSize() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 600))
            await s.open()
            await s.nearEnd(of: try #require(s.videos.last))
            #expect(s.videos.count == 400)
            await s.refresh()
            #expect(s.door == .home && s.videos.count == 400)
            await s.nearEnd(of: try #require(s.videos.last))
            #expect(s.videos.count == 600)
        }

        @Test func aRefreshTakesALibraryThatChangedSize() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 600))
            await s.open()
            await s.nearEnd(of: try #require(s.videos.last))
            Stub.answer = hub(total: 601)
            await s.refresh()
            #expect(s.videos.count == 200 && s.total == 601)
        }

        @Test func aPartDroppedByARefreshIsAskedForAgain() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 600))
            await s.open()
            Stub.holds = { $0.url?.query == "from=200" }
            let last = try #require(s.videos.last)
            let part = Task { await s.nearEnd(of: last) }
            await until { !Stub.held.isEmpty }
            await s.refresh()
            Stub.holds = { _ in false }
            Stub.release()
            await part.value
            #expect(s.videos.count == 200)
            await s.nearEnd(of: last)
            #expect(s.videos.count == 400)
        }

        @Test func someoneRemovedOnAPhoneIsTakenOffQuietly() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            let fine = hub()
            Stub.answer = { request in
                switch request.url!.path {
                case "/api/daevo/watching": (400, #"{"error":"unknown member"}"#)
                case "/api/daevo/members": (200, #"{"members":[{"id":"b","name":"Bea"}],"watching":["b"],"me":null}"#)
                default: try fine(request)
                }
            }
            await s.toggleWatching("a")
            #expect(s.door == .home)
            #expect(s.people.map(\.name) == ["Bea"])
            #expect(s.watching == ["b"])
            #expect(watchingSent().count == 1)
        }

        @Test func aChoiceThatFailedBeforeAReloadIsSentAgainAfterIt() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            let fine = hub()
            Stub.answer = { request in
                if request.url!.path == "/api/daevo/watching" { throw URLError(.cannotConnectToHost) }
                return try fine(request)
            }
            Stub.holds = { $0.url?.path == "/api/daevo/watching" }
            let choice = Task { await s.toggleWatching("a") }
            await until { !Stub.held.isEmpty }
            await s.open()
            Stub.answer = fine
            Stub.holds = { _ in false }
            Stub.release()
            await choice.value
            #expect(s.door == .home)
            #expect(watchingSent() == [["b", "a"], ["b", "a"]])
        }

        @Test func askingForPartsStopsOncePairingAgainIsChosen() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 6, page: 2, bad: [0, 1, 2, 3]))
            Stub.holds = { $0.url?.query == "from=2" }
            let opening = Task { await s.open() }
            await until { !Stub.held.isEmpty }
            s.pairAgain()
            Stub.holds = { _ in false }
            Stub.release()
            await opening.value
            #expect(asked("/api/daevo/library").map(\.url?.query) == ["from=0", "from=2"])
        }

        @Test func anAddressTheSystemWillNotSendPlainHttpToIsSaid() async {
            let s = screens(Keys(), Kept(), { _ in throw URLError(.appTransportSecurityRequiresSecureConnection) })
            await s.pair(address: "hub.example", code: "123456")
            guard case .pairing(let said) = s.door else { Issue.record("\(s.door)"); return }
            #expect(said?.contains("home network only") == true)
        }

        @Test func withNoKeyThereIsNoHubToTryAgain() {
            #expect(!screens(Keys(), Kept(address: "hub.test"), hub()).paired)
            #expect(!screens(Keys("k"), Kept(), hub()).paired)
        }

        @Test func aReloadDoesNotUndoAChoiceMadeMeanwhile() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            Stub.holds = { $0.url?.path == "/api/daevo/members" }
            let reload = Task { await s.open() }
            await until { !Stub.held.isEmpty }
            await s.toggleWatching("a")
            Stub.release()
            await reload.value
            #expect(s.watching == ["b", "a"])
        }

        @Test func aReloadAskedWhileAChoiceIsStillBeingSentDoesNotUndoIt() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            Stub.holds = { $0.url?.path == "/api/daevo/watching" }
            let choice = Task { await s.toggleWatching("a") }
            await until { !Stub.held.isEmpty }
            await s.open()
            #expect(s.watching == ["b", "a"])
            Stub.release()
            await choice.value
        }

        @Test func choicesAreSentOneAtATime() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            Stub.holds = { $0.url?.path == "/api/daevo/watching" }
            let first = Task { await s.toggleWatching("a") }
            await until { !Stub.held.isEmpty }
            let second = Task { await s.toggleWatching("b") }
            await until { s.watching == ["a"] }
            try? await Task.sleep(for: .milliseconds(50))
            #expect(watchingSent() == [["b", "a"]])
            Stub.holds = { _ in false }
            Stub.release()
            await first.value
            await second.value
            #expect(watchingSent() == [["b", "a"], ["a"]])
        }

        @Test func aPartAskedDuringAReloadIsNotAddedToTheNewList() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 600))
            await s.open()
            await s.nearEnd(of: try #require(s.videos.last))
            #expect(s.videos.count == 400)
            let last = try #require(s.videos.last)
            Stub.holds = { $0.url?.path == "/api/daevo/members" || $0.url?.query == "from=400" }
            let reload = Task { await s.open() }
            await until { !Stub.held.isEmpty }
            let part = Task { await s.nearEnd(of: last) }
            await until { Stub.held.count == 2 }
            Stub.release { $0.url?.path == "/api/daevo/members" }
            await reload.value
            Stub.release()
            await part.value
            #expect(s.videos.count == 200)
        }

        @Test func aCancelledRequestChangesNothing() async {
            let keys = Keys("k")
            let s = screens(keys, Kept(address: "hub.test"), { _ in throw URLError(.cancelled) })
            await s.open()
            #expect(s.door == .home && !s.loaded && !s.loading)
            #expect(keys.key == "k")
        }

        @Test func togglingWhoIsWatching() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            await s.toggleWatching("a")
            #expect(s.watching == ["b", "a"])
            await s.toggleWatching("b")
            #expect(s.watching == ["a"])
            #expect(asked("/api/daevo/watching").count == 2)
        }

        @Test func nearTheEndTheNextPartIsAskedForOnce() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 201))
            await s.open()
            #expect(s.videos.count == 200)
            let last = try #require(s.videos.last)
            async let one: Void = s.nearEnd(of: last)
            async let two: Void = s.nearEnd(of: last)
            _ = await (one, two)
            await s.nearEnd(of: last)
            #expect(s.videos.count == 201 && s.total == 201)
            #expect(asked("/api/daevo/library").map { $0.url?.query } == ["from=0", "from=200"])
        }

        @Test func farFromTheEndNothingIsAsked() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 201))
            await s.open()
            await s.nearEnd(of: try #require(s.videos.first))
            #expect(asked("/api/daevo/library").count == 1)
        }

        @Test func theWholeLibraryAsksForNoMore() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 3))
            await s.open()
            await s.nearEnd(of: try #require(s.videos.last))
            #expect(asked("/api/daevo/library").count == 1)
        }

        private var froms: [String?] { asked("/api/daevo/library").map { $0.url?.query } }

        @Test func aVideoThatCannotBeReadIsPassedOver() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 3, bad: [1]))
            await s.open()
            #expect(s.door == .home && s.loaded)
            #expect(s.videos.map(\.id) == ["v0", "v2"])
        }

        @Test func theNextPartBeginsAfterAllTheHubSentNotAllThatWasRead() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 201, bad: [5]))
            await s.open()
            #expect(s.videos.count == 199)
            await s.nearEnd(of: try #require(s.videos.last))
            await s.nearEnd(of: try #require(s.videos.last))
            #expect(froms == ["from=0", "from=200"])
            #expect(s.videos.count == 200)
        }

        @Test func aPartWithNothingReadableIsStepedOver() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 6, page: 2, bad: [2, 3]))
            await s.open()
            await s.nearEnd(of: try #require(s.videos.last))
            #expect(froms == ["from=0", "from=2", "from=4"])
            #expect(s.videos.map(\.id) == ["v0", "v1", "v4", "v5"])
        }

        @Test func aLibraryWithNothingReadableEndsAndStillOpens() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 4, page: 2, bad: [0, 1, 2, 3]))
            await s.open()
            #expect(s.door == .home && s.videos.isEmpty)
            #expect(froms == ["from=0", "from=2"])
        }

        @Test func anEmptyPartEndsTheAsking() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(total: 2, page: 2))
            await s.open()
            // the hub says there are more than it will hand out
            let short = hub(total: 2, page: 2)
            Stub.answer = { request in
                let (status, text) = try short(request)
                return (status, text.replacingOccurrences(of: #""total":2"#, with: #""total":9"#))
            }
            await s.open()
            await s.nearEnd(of: try #require(s.videos.last))
            await s.nearEnd(of: try #require(s.videos.last))
            #expect(froms == ["from=0", "from=0", "from=2"])
        }

        @Test func aDaemonTheHubCannotNameKeepsItsPlaceAndTheLeadIsFirst() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(
                shown: #"[{"personality":101,"name":null,"species":null,"art":null},{"personality":102,"name":"D2","species":2,"art":"/art/party/1.png?p=102"}]"#,
                party: #"{"lead":102,"daemons":[101,102]}"#))
            await s.open()
            #expect(s.shown.map(\.personality) == [102, 101])
            #expect(s.shown.map(\.name) == ["D2", nil])
            #expect(s.artURL(s.shown[0])?.absoluteString == "http://hub.test:4730/art/party/1.png?p=102")
            #expect(s.artURL(s.shown[1]) == nil)
        }

        @Test func playingAFilmAndLeavingIt() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            let video = try #require(s.videos.first)
            s.play(video)
            #expect(s.playing?.video == video)
            s.stopPlaying()
            #expect(s.playing == nil && s.door == .home)
        }

        @Test func aKeyForgottenWhilePlayingReturnsToPairing() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            s.play(try #require(s.videos.first))
            Stub.answer = forgotten
            await s.playing?.open()
            #expect(s.playing == nil)
            guard case .pairing(let said) = s.door else { Issue.record("\(s.door)"); return }
            #expect(said != nil)
        }

        @Test func noHubWhilePlayingLeavesHomeAlone() async throws {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub())
            await s.open()
            s.play(try #require(s.videos.first))
            Stub.answer = down
            await s.playing?.open()
            guard case .failed = s.playing?.state else { Issue.record("no words"); return }
            #expect(s.door == .home)
        }

        @Test func anOlderHubStillSeatsTheParty() async {
            let s = screens(Keys("k"), Kept(address: "hub.test"), hub(shown: "[]", party: #"{"lead":null,"daemons":[101,102]}"#))
            await s.open()
            #expect(s.shown.map(\.personality) == [101, 102])
        }
    }
}
