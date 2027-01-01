import Foundation
import Testing
@testable import DaevoCore

/// answers each request from `answer`, and keeps what was asked
final class Stub: URLProtocol {
    nonisolated(unsafe) static var answer: @Sendable (URLRequest) throws -> (Int, String) = { _ in (200, "{}") }
    /// answers to these wait, already made, until released
    nonisolated(unsafe) static var holds: @Sendable (URLRequest) -> Bool = { _ in false }

    // written on the loading thread, read by the tests
    private static let lock = NSLock()
    nonisolated(unsafe) private static var log: [(request: URLRequest, body: Data)] = []
    nonisolated(unsafe) private static var waiting: [(URLRequest, DispatchSemaphore)] = []

    static var asked: [URLRequest] { lock.withLock { log.map(\.request) } }
    static var bodies: [Data] { lock.withLock { log.map(\.body) } }
    static var held: [URLRequest] { lock.withLock { waiting.map(\.0) } }

    static func release(_ which: (URLRequest) -> Bool = { _ in true }) {
        lock.withLock {
            for (request, gate) in waiting where which(request) { gate.signal() }
            waiting.removeAll { which($0.0) }
        }
    }

    static func session(_ answer: @escaping @Sendable (URLRequest) throws -> (Int, String)) -> URLSession {
        self.answer = answer
        lock.withLock { log = [] }
        release()
        holds = { _ in false }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Stub.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                body.append(contentsOf: buffer[0..<n])
            }
            stream.close()
        }
        Stub.lock.withLock { Stub.log.append((request, body)) }
        let answer = Result { try Stub.answer(request) }
        guard Stub.holds(request) else { return deliver(answer) }
        let gate = DispatchSemaphore(value: 0)
        Stub.lock.withLock { Stub.waiting.append((request, gate)) }
        nonisolated(unsafe) let me = self
        DispatchQueue.global().async {
            gate.wait()
            me.deliver(answer)
        }
    }

    private func deliver(_ answer: Result<(Int, String), any Error>) {
        do {
            let (status, text) = try answer.get()
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(text.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

private let base = URL(string: "http://hub.test:8080")!
private let down: @Sendable (URLRequest) throws -> (Int, String) = { _ in throw URLError(.cannotConnectToHost) }

private func sent() throws -> [String: Any] {
    let body = try #require(Stub.bodies.last)
    let object = try JSONSerialization.jsonObject(with: body)
    return try #require(object as? [String: Any])
}

@Suite(.serialized) struct HubTests {
    @Test func pairingPostsTheCodeAndReturnsTheKey() async throws {
        let session = Stub.session { _ in (200, #"{"token":"a-key","name":"Den"}"#) }
        let key = try await Hub.pair(base: base, code: "123456", name: "Den", device: "tv-1", session: session)
        #expect(key == "a-key")
        let asked = try #require(Stub.asked.last)
        #expect(asked.httpMethod == "POST")
        #expect(asked.url?.absoluteString == "http://hub.test:8080/api/pair")
        #expect(asked.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(asked.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(try sent() as NSDictionary == ["code": "123456", "name": "Den", "only": "tv", "device": "tv-1"])
    }

    @Test func aRefusedCodeSaysTheHubsWords() async {
        let session = Stub.session { _ in (403, #"{"error":"that code is not one"}"#) }
        await #expect(throws: HubError.refused("that code is not one")) {
            try await Hub.pair(base: base, code: "0", name: "Den", device: "tv-1", session: session)
        }
    }

    @Test(arguments: [401, 403]) func aForgottenKey(status: Int) async {
        let hub = Hub(base: base, key: "old", session: Stub.session { _ in (status, #"{"error":"no"}"#) })
        await #expect(throws: HubError.forgotten) { try await hub.members() }
    }

    @Test func noHub() async {
        let hub = Hub(base: base, key: "k", session: Stub.session(down))
        await #expect(throws: HubError.unreachable) { try await hub.party() }
        await #expect(throws: HubError.unreachable) { try await hub.watch([]) }
        await #expect(throws: HubError.unreachable) {
            try await Hub.pair(base: base, code: "1", name: "Den", device: "tv-1", session: Stub.session(down))
        }
    }

    @Test func aCancelledRequest() async {
        let hub = Hub(base: base, key: "k", session: Stub.session { _ in throw URLError(.cancelled) })
        await #expect(throws: CancellationError.self) { try await hub.members() }
        let waiting = Hub(base: base, key: "k", session: Stub.session { _ in (200, #"{"members":[],"watching":[]}"#) })
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await waiting.members()
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func otherFailures() async {
        let refused = Hub(base: base, key: "k", session: Stub.session { _ in (400, #"{"error":"unknown member"}"#) })
        await #expect(throws: HubError.refused("unknown member")) { try await refused.watch(["x"]) }
        let broken = Hub(base: base, key: "k", session: Stub.session { _ in (500, #"{"error":"SQLITE_BUSY"}"#) })
        await #expect(throws: HubError.unexpected(500)) { try await broken.members() }
        let other = Hub(base: base, key: "k", session: Stub.session { _ in (200, "<html>") })
        await #expect(throws: HubError.unexpected(200)) { try await other.members() }
        let empty = Hub(base: base, key: "k", session: Stub.session { _ in (404, "") })
        await #expect(throws: HubError.unexpected(404)) { try await empty.members() }
    }

    @Test func theLibraryFromAPlace() async throws {
        let one = videoJSON(title: #"{"kind":"film","name":"Lanterns","year":null}"#, facts: bareFacts)
        let hub = Hub(base: base, key: "a-key", session: Stub.session { _ in (200, #"{"videos":[\#(one)],"total":201,"from":200}"#) })
        let page = try await hub.library(from: 200)
        #expect(page.total == 201)
        #expect(page.videos.map(\.title) == [.film(name: "Lanterns", year: nil)])
        let asked = try #require(Stub.asked.last)
        #expect(asked.url?.absoluteString == "http://hub.test:8080/api/daevo/library?from=200")
        #expect(asked.value(forHTTPHeaderField: "Authorization") == "Bearer a-key")
    }

    @Test func theParty() async throws {
        let hub = Hub(base: base, key: "k", session: Stub.session { _ in
            (200, #"{"party":{"lead":101,"daemons":[101,102]},"most":6,"shown":[{"personality":101,"name":"D1","species":1,"art":"/art/a.png"},{"personality":102,"name":null,"species":null,"art":null}]}"#)
        })
        let (party, shown, most) = try await hub.party()
        #expect(party == Party(lead: 101, daemons: [101, 102]))
        #expect(shown.map(\.name) == ["D1", nil])
        #expect(most == 6)
        #expect(Stub.asked.last?.url?.path == "/api/daevo/party")
    }

    @Test func anOlderHubShowsNobody() async throws {
        let hub = Hub(base: base, key: "k", session: Stub.session { _ in (200, #"{"party":{"lead":null,"daemons":[]},"most":6}"#) })
        let (party, shown, _) = try await hub.party()
        #expect(party.lead == nil)
        #expect(shown.isEmpty)
    }

    @Test func thePeopleAndWhoIsWatching() async throws {
        let hub = Hub(base: base, key: "k", session: Stub.session { _ in
            (200, #"{"members":[{"id":"a","name":"Ada"},{"id":"b","name":"Bea"}],"watching":["b"],"me":null}"#)
        })
        let (people, watching) = try await hub.members()
        #expect(people == [Person(id: "a", name: "Ada"), Person(id: "b", name: "Bea")])
        #expect(watching == ["b"])

        let post = Hub(base: base, key: "k", session: Stub.session { _ in (200, #"{"watching":["a"]}"#) })
        try await post.watch(["a"])
        #expect(Stub.asked.last?.httpMethod == "POST")
        #expect(Stub.asked.last?.url?.path == "/api/daevo/watching")
        #expect(try sent() as NSDictionary == ["members": ["a"]])
    }

    @Test func artIsOnTheHub() {
        let hub = Hub(base: URL(string: "http://hub.test:8080/")!, key: nil)
        #expect(hub.artURL("/art/front/1.png?v=2").absoluteString == "http://hub.test:8080/art/front/1.png?v=2")
        #expect(hub.artURL("art/1.png").absoluteString == "http://hub.test:8080/art/1.png")
    }
}
