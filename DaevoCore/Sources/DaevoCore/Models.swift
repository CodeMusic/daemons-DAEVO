import Foundation

/// A value that may fail to decode without failing the list it is in.
struct Lossy<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) { value = try? Value(from: decoder) }
}

private extension KeyedDecodingContainer {
    /// nil when missing or of the wrong kind
    func lenient<Value: Decodable>(_ key: Key) -> Value? { try? decode(Value.self, forKey: key) }
}

/// A video as the hub's library lists it.
public struct Video: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let node: String
    public let nodeName: String
    public let path: String
    public let size: Int
    public let title: Title
    public let facts: Facts
    /// false from a hub that does not say
    public let plays: Bool
    /// the hub's reason when it does not play
    public let why: String?

    public init(id: String, node: String, nodeName: String, path: String, size: Int, title: Title, facts: Facts,
                plays: Bool = false, why: String? = nil) {
        (self.id, self.node, self.nodeName, self.path) = (id, node, nodeName, path)
        (self.size, self.title, self.facts) = (size, title, facts)
        (self.plays, self.why) = (plays, why)
    }

    private enum Key: String, CodingKey { case id, node, nodeName, path, size, title, facts, plays, why }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        self.init(id: try c.decode(String.self, forKey: .id), node: try c.decode(String.self, forKey: .node),
                  nodeName: try c.decode(String.self, forKey: .nodeName), path: try c.decode(String.self, forKey: .path),
                  size: try c.decode(Int.self, forKey: .size), title: try c.decode(Title.self, forKey: .title),
                  facts: try c.decode(Facts.self, forKey: .facts),
                  plays: c.lenient(.plays) ?? false, why: c.lenient(.why))
    }
}

/// Leave to play one film for a while. Its URLs carry the ticket, so they are never logged.
public struct Ticket: Equatable, Sendable {
    public let urls: [URL]
    public let until: Date

    public init(urls: [URL], until: Date) { (self.urls, self.until) = (urls, until) }
}

public enum Title: Decodable, Equatable, Sendable {
    case film(name: String, year: Int?)
    /// `through`: the last episode of a file that holds several in a row
    case episode(show: String, season: Int, episode: Int, through: Int?, name: String?)

    private enum Key: String, CodingKey { case kind, name, year, show, season, episode, through }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        switch try c.decode(String.self, forKey: .kind) {
        case "film":
            self = .film(name: try c.decode(String.self, forKey: .name), year: try c.decodeIfPresent(Int.self, forKey: .year))
        case "episode":
            self = .episode(show: try c.decode(String.self, forKey: .show),
                            season: try c.decode(Int.self, forKey: .season),
                            episode: try c.decode(Int.self, forKey: .episode),
                            through: try c.decodeIfPresent(Int.self, forKey: .through),
                            name: try c.decodeIfPresent(String.self, forKey: .name))
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "neither a film nor an episode")
        }
    }
}

/// What the hub read from a file. A fact the file does not state is nil.
public struct Facts: Decodable, Equatable, Sendable {
    public struct Video: Decodable, Equatable, Sendable {
        public let codec: String
        public let profile: String?
        public let width: Int
        public let height: Int
        public let fps: Double?
        public let bitDepth: Int?
        public let chroma: String?
        public let primaries: String?
        public let transfer: String?
        public let matrix: String?
        /// "sdr", "hdr10", "hdr10+", "hlg" or "dolby vision"
        public let hdr: String?
        public let dolbyVision: DolbyVision?
        public let mastering: Mastering?
        public let light: Light?

        public init(codec: String, profile: String? = nil, width: Int, height: Int, fps: Double? = nil, bitDepth: Int? = nil,
                    chroma: String? = nil, primaries: String? = nil, transfer: String? = nil, matrix: String? = nil,
                    hdr: String? = nil, dolbyVision: DolbyVision? = nil, mastering: Mastering? = nil, light: Light? = nil) {
            (self.codec, self.profile, self.width, self.height) = (codec, profile, width, height)
            (self.fps, self.bitDepth, self.chroma) = (fps, bitDepth, chroma)
            (self.primaries, self.transfer, self.matrix) = (primaries, transfer, matrix)
            (self.hdr, self.dolbyVision, self.mastering, self.light) = (hdr, dolbyVision, mastering, light)
        }

        private enum Key: String, CodingKey {
            case codec, profile, width, height, fps, bitDepth, chroma, primaries, transfer, matrix, hdr, dolbyVision, mastering, light
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            // the hub promises a positive number, not a whole one
            func pixels(_ key: Key) throws -> Int {
                guard let n = Int(exactly: try c.decode(Double.self, forKey: key).rounded()) else {
                    throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: "not a size")
                }
                return n
            }
            self.init(codec: try c.decode(String.self, forKey: .codec), profile: c.lenient(.profile),
                      width: try pixels(.width), height: try pixels(.height), fps: c.lenient(.fps),
                      bitDepth: c.lenient(.bitDepth), chroma: c.lenient(.chroma), primaries: c.lenient(.primaries),
                      transfer: c.lenient(.transfer), matrix: c.lenient(.matrix), hdr: c.lenient(.hdr),
                      dolbyVision: c.lenient(.dolbyVision), mastering: c.lenient(.mastering), light: c.lenient(.light))
        }
    }

    public struct DolbyVision: Decodable, Equatable, Sendable {
        public let profile: Int
        public let level: Int
        public let compatibility: Int

        public init(profile: Int, level: Int, compatibility: Int) {
            (self.profile, self.level, self.compatibility) = (profile, level, compatibility)
        }
    }

    public struct Mastering: Decodable, Equatable, Sendable {
        public let maxNits: Double
        public let minNits: Double

        public init(maxNits: Double, minNits: Double) { (self.maxNits, self.minNits) = (maxNits, minNits) }
    }

    public struct Light: Decodable, Equatable, Sendable {
        public let maxCll: Double
        public let maxFall: Double

        public init(maxCll: Double, maxFall: Double) { (self.maxCll, self.maxFall) = (maxCll, maxFall) }
    }

    public struct Audio: Decodable, Equatable, Sendable {
        public let codec: String
        public let profile: String?
        public let channels: Int?
        public let layout: String?
        public let language: String?
        public let title: String?
        public let lossless: Bool?
        public let first: Bool?

        public init(codec: String, profile: String? = nil, channels: Int? = nil, layout: String? = nil,
                    language: String? = nil, title: String? = nil, lossless: Bool? = nil, first: Bool? = nil) {
            (self.codec, self.profile, self.channels, self.layout) = (codec, profile, channels, layout)
            (self.language, self.title, self.lossless, self.first) = (language, title, lossless, first)
        }

        private enum Key: String, CodingKey { case codec, profile, channels, layout, language, title, lossless, first }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            self.init(codec: try c.decode(String.self, forKey: .codec), profile: c.lenient(.profile),
                      channels: c.lenient(.channels), layout: c.lenient(.layout), language: c.lenient(.language),
                      title: c.lenient(.title), lossless: c.lenient(.lossless), first: c.lenient(.first))
        }
    }

    public struct Sub: Decodable, Equatable, Sendable {
        public let codec: String
        public let language: String?
        public let title: String?
        public let text: Bool?
        public let forced: Bool?
        public let first: Bool?

        public init(codec: String, language: String? = nil, title: String? = nil, text: Bool? = nil, forced: Bool? = nil, first: Bool? = nil) {
            (self.codec, self.language, self.title) = (codec, language, title)
            (self.text, self.forced, self.first) = (text, forced, first)
        }

        private enum Key: String, CodingKey { case codec, language, title, text, forced, first }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            self.init(codec: try c.decode(String.self, forKey: .codec), language: c.lenient(.language),
                      title: c.lenient(.title), text: c.lenient(.text), forced: c.lenient(.forced), first: c.lenient(.first))
        }
    }

    public let container: String?
    public let seconds: Double?
    public let bitRate: Double?
    public let video: Video
    public let audio: [Audio]
    public let subs: [Sub]

    public init(container: String? = nil, seconds: Double? = nil, bitRate: Double? = nil,
                video: Video, audio: [Audio] = [], subs: [Sub] = []) {
        (self.container, self.seconds, self.bitRate) = (container, seconds, bitRate)
        (self.video, self.audio, self.subs) = (video, audio, subs)
    }

    private enum Key: String, CodingKey { case container, seconds, bitRate, video, audio, subs }

    /// a track that cannot be read is dropped
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let audio: [Lossy<Audio>]? = c.lenient(.audio)
        let subs: [Lossy<Sub>]? = c.lenient(.subs)
        self.init(container: c.lenient(.container), seconds: c.lenient(.seconds), bitRate: c.lenient(.bitRate),
                  video: try c.decode(Video.self, forKey: .video),
                  audio: (audio ?? []).compactMap(\.value), subs: (subs ?? []).compactMap(\.value))
    }
}

/// The daemons at a TV, by personality.
public struct Party: Decodable, Equatable, Sendable {
    public let lead: Int?
    public let daemons: [Int]

    public init(lead: Int?, daemons: [Int]) { (self.lead, self.daemons) = (lead, daemons) }
}

/// Who a party daemon is. All but the personality is nil when the hub cannot read the save.
public struct Shown: Decodable, Equatable, Sendable {
    public let personality: Int
    public let name: String?
    public let species: Int?
    public let art: String?

    public init(personality: Int, name: String?, species: Int?, art: String?) {
        (self.personality, self.name, self.species, self.art) = (personality, name, species, art)
    }
}

public struct Person: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) { (self.id, self.name) = (id, name) }
}
