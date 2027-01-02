import Foundation
import Observation

/// Where the TV's key is kept.
public protocol KeyStore {
    func get() -> String?
    /// false when the key could not be kept
    func set(_ key: String) -> Bool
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
    public var loading: Bool { underway != nil }
    /// home has something to show; until then it is not an empty house
    public private(set) var loaded = false
    /// the film on screen
    public private(set) var playing: Playing?

    /// a hub has taken this TV before, so it can be tried again without a code
    public var paired: Bool { keys.get() != nil && notes.address.flatMap(Self.hubURL) != nil }

    /// as last typed; remembered for next time only once a hub there has taken a code
    public private(set) var address: String?

    private let keys: any KeyStore
    private let notes: any Notes
    private let name: String
    private let session: URLSession
    private let places: Places
    private var hub: Hub?
    /// answers to requests made before the latest opening are dropped
    private var opening = 0
    /// where the next part of the library begins, counted in what the hub sends
    private var next = 0
    /// where the part of the library already asked for begins
    private var askedFrom: Int?
    /// how many times the list of videos has been replaced
    private var shelf = 0
    private var underway: Int?
    private var begun = 0
    /// how many times who is watching has been chosen here
    private var choices = 0
    /// the one request at a time that tells the hub who is watching
    private var sending: Task<Void, Never>?
    private var sender = 0

    /// how close to the last loaded video the next part is asked for
    private static let near = 24

    public init(keys: some KeyStore, notes: some Notes, name: String = "Apple TV",   // DRAFT
                session: URLSession = .shared, places: Places = Places(defaults: .standard)) {
        (self.keys, self.notes, self.name, self.session) = (keys, notes, name, session)
        self.places = places
        address = notes.address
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
        let work = begin()
        defer { end(work) }
        self.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let base = Self.hubURL(address) else {
            door = .pairing(said: "That is not an address. Type the hub's name or number.")   // DRAFT
            return
        }
        let device = notes.device ?? "tv-" + UUID().uuidString.lowercased()
        notes.device = device
        do {
            let key = try await Hub.pair(base: base, code: code.trimmingCharacters(in: .whitespaces),
                                         name: name, device: device, session: session)
            notes.address = self.address
            guard keys.set(key) else {
                door = .pairing(said: "This TV could not keep the hub's key, so it is not paired. Try again.")   // DRAFT
                return
            }
            loaded = false
            await load(Hub(base: base, key: key, session: session))
        } catch is CancellationError {
        } catch {
            door = .pairing(said: Self.words(error))
        }
    }

    /// What a phone may have changed meanwhile. The library already loaded is kept unless its size changed.
    public func refresh() async { await open(keeping: true) }

    /// Also tries again after `.lost`, and after `.pairing` with the key still held.
    public func open() async { await open(keeping: false) }

    private func open(keeping: Bool) async {
        guard !loading else { return }
        guard let key = keys.get(), let base = notes.address.flatMap(Self.hubURL) else {
            // words already there say why
            if case .pairing = door { return }
            door = .pairing(said: nil)
            return
        }
        let work = begin()
        defer { end(work) }
        await load(Hub(base: base, key: key, session: session), keeping: keeping)
    }

    /// The words about the last try are stale once the person types.
    public func typing() {
        if case .pairing = door { door = .pairing(said: nil) }
    }

    public func pairAgain() {
        opening += 1
        underway = nil
        dropSender()
        hub = nil
        door = .pairing(said: nil)
    }

    public func toggleWatching(_ id: String) async {
        guard hub != nil else { return }
        choices += 1
        watching = watching.contains(id) ? watching.filter { $0 != id } : watching + [id]
        if let sending { return await sending.value }
        let task = Task { await send() }
        sending = task
        await task.value
    }

    /// Posts the whole list, again while it has changed since the last post.
    private func send() async {
        let mine = sender
        var sent: [String]?
        defer { if mine == sender { sending = nil } }
        while mine == sender, sent != watching, let hub {
            let now = opening, list = watching
            do {
                try await hub.watch(list)
                sent = list
            } catch is CancellationError {
                return
            } catch HubError.refused(_) where now == opening {
                // someone chosen here was removed on a phone: take the hub's people, and its list unless a choice was made meanwhile
                let before = choices
                guard let (people, theirs) = await members(of: hub, since: now) else { return }
                self.people = people
                if choices == before {
                    (watching, sent) = (theirs, theirs)
                } else {
                    watching = watching.filter { id in people.contains { $0.id == id } }
                }
            } catch {
                // a failure from before a reload is tried again with the reloaded hub
                if now == opening { return failed(error, since: now) }
            }
        }
    }

    private func members(of hub: Hub, since now: Int) async -> (people: [Person], watching: [String])? {
        do {
            let answer = try await hub.members()
            return now == opening ? answer : nil
        } catch {
            failed(error, since: now)
            return nil
        }
    }

    public func nearEnd(of video: Video) async {
        let from = next
        guard let hub, from < total, askedFrom != from,
              let place = videos.firstIndex(where: { $0.id == video.id }), place >= videos.count - Self.near else { return }
        askedFrom = from
        let now = opening, asked = shelf
        do {
            let more = try await part(of: hub, from: from, beyond: Set(videos.map(\.id))) { now == self.opening && asked == self.shelf }
            guard now == opening, asked == shelf else { return }
            videos += more.videos
            (total, next) = (more.total, more.next)
        } catch {
            if now == opening { askedFrom = nil }
            failed(error, since: now)
        }
    }

    /// Asks from `from` until a part holds a video not yet held, or there are no more, or it is no longer `wanted`.
    private func part(of hub: Hub, from: Int, beyond held: Set<String>,
                      while wanted: () -> Bool) async throws -> (videos: [Video], total: Int, next: Int) {
        var from = from
        while true {
            let page = try await hub.library(from: from)
            guard wanted() else { throw CancellationError() }
            let new = page.videos.filter { !held.contains($0.id) }
            // an empty part is the end, whatever total says
            let next = page.sent == 0 ? page.total : from + page.sent
            if !new.isEmpty || next >= page.total { return (new, page.total, next) }
            from = next
        }
    }

    public func artURL(_ daemon: Shown) -> URL? {
        guard let hub, let art = daemon.art else { return nil }
        return hub.artURL(art)
    }

    public func play(_ video: Video) {
        guard let hub else { return }
        playing = Playing(video, places: places, session: session) { [weak self] in
            do {
                return try await hub.play(video.id)
            } catch HubError.forgotten {
                if let self {
                    playing = nil
                    failed(HubError.forgotten, since: opening)
                }
                throw HubError.forgotten
            }
        }
    }

    public func stopPlaying() { playing = nil }

    private func load(_ hub: Hub, keeping: Bool = false) async {
        opening += 1
        let now = opening
        self.hub = hub
        do {
            let (party, answered, _) = try await hub.party()
            // a choice made here is newer than what the hub answers while it is being made or sent
            let settled = sending == nil, before = choices
            let (people, watching) = try await hub.members()
            let library = try await part(of: hub, from: 0, beyond: []) { now == self.opening }
            guard now == opening else { return }
            self.party = party
            let seats = party.daemons.filter { $0 == party.lead } + party.daemons.filter { $0 != party.lead }
            shown = seats.map { p in
                answered.first { $0.personality == p } ?? Shown(personality: p, name: nil, species: nil, art: nil)
            }
            self.people = people
            if settled && choices == before { self.watching = watching }
            // a part asked for before this load was dropped, so it may be asked for again
            askedFrom = nil
            if !(keeping && loaded && library.total == total) {
                (videos, total, next) = (library.videos, library.total, library.next)
                shelf += 1
            }
            loaded = true
            door = .home
        } catch {
            failed(error, since: now)
        }
    }

    private func failed(_ error: any Error, since: Int) {
        guard since == opening, !(error is CancellationError) else { return }
        if error as? HubError == .forgotten {
            // the key is kept: from outside the house the hub says the same, and it is replaced only by a new pairing
            // anything still in flight must not report over these words
            opening += 1
            dropSender()
            hub = nil
            loaded = false
            door = .pairing(said: Self.words(error))
        } else {
            door = .lost(Self.words(error))
        }
    }

    private func begin() -> Int {
        begun += 1
        underway = begun
        return begun
    }

    /// An abandoned load does not end the one that followed it.
    private func end(_ work: Int) {
        if underway == work { underway = nil }
    }

    private func dropSender() {
        sender += 1
        sending = nil
    }

    static func words(_ error: any Error) -> String {
        switch error as? HubError {
        case .unreachable:
            "No hub answered. See that it is on, that this TV is on the home network, that the address is right, and that DAEVO is allowed on the local network in Settings."   // DRAFT
        case .blocked:
            "This TV talks to a hub on the home network only. Type the hub's .local name or its number."   // DRAFT
        case .forgotten:
            "The hub no longer takes this TV's key, or this TV reached it from outside the house. Check the address, then type a new code."   // DRAFT
        case .refused(let said): said
        case .unexpected(let status): "The hub's answer could not be read (\(status))."   // DRAFT
        case nil: "Something went wrong."   // DRAFT
        }
    }
}
