import Foundation
import Observation

/// Where the TV's key is kept.
public protocol KeyStore {
    func get() -> String?
    func set(_ key: String)
    func clear()
}

/// What else the TV remembers, none of it secret.
public protocol Notes: AnyObject {
    var address: String? { get set }
    var device: String? { get set }
}

/// What the screens show, and what the person can do on them.
@MainActor @Observable public final class Screens {
    public enum Door: Equatable, Sendable {
        case pairing(said: String?)
        case home
        case lost(String)
    }

    public private(set) var door: Door
    public private(set) var party = Party(lead: nil, daemons: [])
    /// the party as it sits: lead first, one for each daemon whether or not the hub can name it
    public private(set) var shown: [Shown] = []
    public private(set) var people: [Person] = []
    public private(set) var watching: [String] = []
    public private(set) var videos: [Video] = []
    public private(set) var total = 0
    /// a pairing or an opening is under way
    public private(set) var loading = false
    /// home has something to show; until then it is not an empty house
    public private(set) var loaded = false

    public var address: String? { notes.address }

    private let keys: any KeyStore
    private let notes: any Notes
    private let name: String
    private let session: URLSession
    private var hub: Hub?
    /// answers to requests made before the latest opening are dropped
    private var opening = 0
    /// where the part of the library already asked for begins
    private var askedFrom: Int?

    /// how close to the last loaded video the next part is asked for
    private static let near = 24

    public init(keys: some KeyStore, notes: some Notes, name: String = "Apple TV",   // DRAFT
                session: URLSession = .shared) {
        (self.keys, self.notes, self.name, self.session) = (keys, notes, name, session)
        door = keys.get() != nil && notes.address != nil ? .home : .pairing(said: nil)
    }

    /// `name-or-ip`, with or without `http://` and a port
    nonisolated public static func hubURL(_ typed: String) -> URL? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.contains(where: \.isWhitespace),
              var parts = URLComponents(string: text.contains("://") ? text : "http://" + text),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty else { return nil }
        parts.scheme = scheme
        parts.port = parts.port ?? 4730
        (parts.path, parts.query, parts.fragment) = ("", nil, nil)
        return parts.url
    }

    public func pair(address: String, code: String) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        guard let base = Self.hubURL(address) else {
            door = .pairing(said: "That is not an address. Type the hub's name or number.")   // DRAFT
            return
        }
        notes.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let device = notes.device ?? "tv-" + UUID().uuidString.lowercased()
        notes.device = device
        do {
            let key = try await Hub.pair(base: base, code: code.trimmingCharacters(in: .whitespaces),
                                         name: name, device: device, session: session)
            keys.set(key)
            loaded = false
            await load(Hub(base: base, key: key, session: session))
        } catch is CancellationError {
        } catch {
            door = .pairing(said: Self.words(error))
        }
    }

    /// Also tries again after `.lost`.
    public func open() async {
        guard !loading else { return }
        guard let key = keys.get(), let base = notes.address.flatMap(Self.hubURL) else {
            door = .pairing(said: nil)
            return
        }
        loading = true
        defer { loading = false }
        await load(Hub(base: base, key: key, session: session))
    }

    public func pairAgain() {
        opening += 1
        door = .pairing(said: nil)
    }

    public func toggleWatching(_ id: String) async {
        guard let hub else { return }
        let now = opening
        watching = watching.contains(id) ? watching.filter { $0 != id } : watching + [id]
        do { try await hub.watch(watching) }
        catch { failed(error, since: now) }
    }

    public func nearEnd(of video: Video) async {
        let from = videos.count
        guard let hub, from < total, askedFrom != from,
              let place = videos.firstIndex(where: { $0.id == video.id }), place >= from - Self.near else { return }
        askedFrom = from
        let now = opening
        do {
            let next = try await hub.library(from: from)
            guard now == opening else { return }
            let held = Set(videos.map(\.id))
            videos += next.videos.filter { !held.contains($0.id) }
            total = next.videos.isEmpty ? videos.count : next.total
        } catch {
            if now == opening { askedFrom = nil }
            failed(error, since: now)
        }
    }

    public func artURL(_ daemon: Shown) -> URL? {
        guard let hub, let art = daemon.art else { return nil }
        return hub.artURL(art)
    }

    private func load(_ hub: Hub) async {
        opening += 1
        let now = opening
        self.hub = hub
        do {
            let (party, answered, _) = try await hub.party()
            let (people, watching) = try await hub.members()
            let library = try await hub.library(from: 0)
            guard now == opening else { return }
            self.party = party
            let seats = party.daemons.filter { $0 == party.lead } + party.daemons.filter { $0 != party.lead }
            shown = seats.map { p in
                answered.first { $0.personality == p } ?? Shown(personality: p, name: nil, species: nil, art: nil)
            }
            (self.people, self.watching) = (people, watching)
            (videos, total, askedFrom) = (library.videos, library.total, nil)
            loaded = true
            door = .home
        } catch {
            failed(error, since: now)
        }
    }

    private func failed(_ error: any Error, since: Int) {
        guard since == opening, !(error is CancellationError) else { return }
        if error as? HubError == .forgotten {
            keys.clear()
            hub = nil
            loaded = false
            door = .pairing(said: Self.words(error))
        } else {
            door = .lost(Self.words(error))
        }
    }

    private static func words(_ error: any Error) -> String {
        switch error as? HubError {
        case .unreachable:
            "No hub answered. See that it is on, that this TV is on the home network, and that the address is right."   // DRAFT
        case .forgotten:
            "The hub no longer takes this TV's key, or this TV reached it from outside the house. Check the address, then type a new code."   // DRAFT
        case .refused(let said): said
        case .unexpected(let status): "The hub's answer could not be read (\(status))."   // DRAFT
        case nil: "Something went wrong."   // DRAFT
        }
    }
}
