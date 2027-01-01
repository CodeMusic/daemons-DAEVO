/// A video as the hub's library lists it.
public struct Video: Decodable, Identifiable, Equatable, Sendable {
    public let id: String
    public let node: String
    public let nodeName: String
    public let path: String
    public let size: Int
    public let title: Title
    public let facts: Facts

    public init(id: String, node: String, nodeName: String, path: String, size: Int, title: Title, facts: Facts) {
        (self.id, self.node, self.nodeName, self.path) = (id, node, nodeName, path)
        (self.size, self.title, self.facts) = (size, title, facts)
    }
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
