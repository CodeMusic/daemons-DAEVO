import Foundation

public enum HubError: Error, Equatable, Sendable {
    case unreachable
    /// the system would not send plain http to this address
    case blocked
    /// the hub no longer takes this key
    case forgotten
    /// the hub's own words
    case refused(String)
    case unexpected(Int)
}

/// The hub, as a TV asks it. A cancelled request throws `CancellationError`, every other failure a `HubError`.
public struct Hub: Sendable {
    private let base: URL
    private let key: String?
    private let session: URLSession

    public init(base: URL, key: String?, session: URLSession = .shared) {
        (self.base, self.key, self.session) = (base, key, session)
    }

    /// Returns the TV's key.
    public static func pair(base: URL, code: String, name: String, device: String,
                            session: URLSession = .shared) async throws -> String {
        struct Answer: Decodable { let token: String }
        let hub = Hub(base: base, key: nil, session: session)
        let body = ["code": code, "name": name, "only": "tv", "device": device]
        let answer: Answer = try await hub.ask("/api/pair", body: body)
        return answer.token
    }

    public func party() async throws -> (Party, [Shown], most: Int) {
        struct Answer: Decodable { let party: Party; let most: Int; let shown: [Shown]? }
        let a: Answer = try await ask("/api/daevo/party")
        return (a.party, a.shown ?? [], a.most)
    }

    public func members() async throws -> (people: [Person], watching: [String]) {
        struct Answer: Decodable { let members: [Person]; let watching: [String] }
        let a: Answer = try await ask("/api/daevo/members")
        return (a.members, a.watching)
    }

    public func watch(_ ids: [String]) async throws {
        struct Answer: Decodable { let watching: [String] }
        let _: Answer = try await ask("/api/daevo/watching", body: ["members": ids])
    }

    /// `sent`: how many the hub sent, including any that could not be read.
    public func library(from: Int) async throws -> (videos: [Video], total: Int, sent: Int) {
        struct Answer: Decodable { let videos: [Lossy<Video>]; let total: Int }
        let a: Answer = try await ask("/api/daevo/library?from=\(from)")
        return (a.videos.compactMap(\.value), a.total, a.videos.count)
    }

    public func artURL(_ path: String) -> URL { url(path) }

    /// `path` may carry a query, and stays on the hub's host whatever it says.
    private func url(_ path: String) -> URL {
        var root = base.absoluteString
        while root.hasSuffix("/") { root.removeLast() }
        return URL(string: root + "/" + path.drop { $0 == "/" }) ?? base
    }

    private struct Refusal: Decodable { let error: String }

    /// A GET, or a POST of `body`.
    private func ask<Answer: Decodable>(_ path: String, body: (some Encodable)? = String?.none) async throws -> Answer {
        var request = URLRequest(url: url(path), timeoutInterval: 10)
        if let key { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error where error is CancellationError || (error as? URLError)?.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError where error.code == .appTransportSecurityRequiresSecureConnection {
            throw HubError.blocked
        } catch {
            throw HubError.unreachable
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if key != nil && (status == 401 || status == 403) { throw HubError.forgotten }
            if (400..<500).contains(status), let refusal = try? JSONDecoder().decode(Refusal.self, from: data) {
                throw HubError.refused(refusal.error)
            }
            throw HubError.unexpected(status)
        }
        do { return try JSONDecoder().decode(Answer.self, from: data) }
        catch { throw HubError.unexpected(status) }
    }
}
