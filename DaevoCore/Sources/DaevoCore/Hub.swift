import Foundation

public enum HubError: Error, Equatable, Sendable {
    case unreachable
    /// the system would not send plain http to this address
    case blocked
    /// the hub no longer takes this key
    case forgotten
    /// the hub's own words, and its reason where it gives one
    case refused(String, reason: String? = nil)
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

    public func play(_ id: String) async throws -> Ticket {
        struct Answer: Decodable { let urls: [String]; let until: Double }
        let a: Answer = try await ask("/api/daevo/play", body: ["id": id])
        let urls = a.urls.compactMap { text -> URL? in
            guard let url = URL(string: text), url.scheme?.lowercased() == "http", url.host()?.isEmpty == false,
                  url.user() == nil, url.password() == nil else { return nil }
            return url
        }
        return Ticket(urls: urls, until: Date(timeIntervalSince1970: a.until / 1000))
    }

    /// What came of looking for a film's file.
    public enum Reached: Equatable, Sendable {
        case found(URL)
        /// it may have the file, and cannot say just now
        case busy
        /// something answered, but not with this file
        case notTheFilm
        case noAnswer
    }

    /// The first of `urls` that answers for a file of exactly `size` bytes, given two seconds each. When none does, a busy
    /// one counts before one without the film. `.noAnswer` also when cancelled.
    public static func reach(_ urls: [URL], size: Int64, session: URLSession) async -> Reached {
        await reach(urls, size: size, session: session, limit: .seconds(2))
    }

    static func reach(_ urls: [URL], size: Int64, session: URLSession, limit: Duration) async -> Reached {
        var best = Reached.noAnswer
        for url in urls {
            if Task.isCancelled { break }
            // the request's own limit is only on idle time, so it is raced against a clock
            let answer = await withTaskGroup(of: Reached.self) { race in
                race.addTask { await answers(url, size: size, session: session) }
                race.addTask {
                    try? await Task.sleep(for: limit)
                    return .noAnswer
                }
                defer { race.cancelAll() }
                return await race.next() ?? .noAnswer
            }
            switch answer {
            case .found: return answer
            case .busy: best = .busy
            case .notTheFilm: if best == .noAnswer { best = .notTheFilm }
            case .noAnswer: break
            }
        }
        return best
    }

    private static func answers(_ url: URL, size: Int64, session: URLSession) async -> Reached {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 2)
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        // `bytes`, not `data`: a node that ignored the range would otherwise send the whole film
        guard let (body, response) = try? await session.bytes(for: request, delegate: Unmoved()) else { return .noAnswer }
        body.task.cancel()
        guard let http = response as? HTTPURLResponse else { return .noAnswer }
        if http.statusCode == 503 { return .busy }
        guard http.statusCode == 206, let range = http.value(forHTTPHeaderField: "Content-Range"), let slash = range.lastIndex(of: "/"),
              Int64(range[range.index(after: slash)...]) == size else { return .notTheFilm }
        return .found(url)
    }

    public func artURL(_ path: String) -> URL { url(path) }

    /// `path` may carry a query, and stays on the hub's host whatever it says.
    private func url(_ path: String) -> URL {
        var root = base.absoluteString
        while root.hasSuffix("/") { root.removeLast() }
        return URL(string: root + "/" + path.drop { $0 == "/" }) ?? base
    }

    private struct Refusal: Decodable { let error: String; let reason: String? }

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
                throw HubError.refused(refusal.error, reason: refusal.reason)
            }
            throw HubError.unexpected(status)
        }
        do { return try JSONDecoder().decode(Answer.self, from: data) }
        catch { throw HubError.unexpected(status) }
    }
}

/// Refuses to be redirected, so a redirect is itself the answer.
private final class Unmoved: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
