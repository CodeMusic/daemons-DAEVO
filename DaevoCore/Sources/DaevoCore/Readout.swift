import Foundation

/// THE READOUT's words. A fact the hub does not state is left out with its separator.
public enum Readout {
    public static func file(_ facts: Facts) -> [String] {
        let v = facts.video
        let picture: [String?] = [
            spaced(codec(v.codec), v.profile),
            "\(v.width)x\(v.height)",
            v.fps.map { number($0, places: 3) },
            range(v),
            joined([v.primaries.map(colour), transfer(v)], by: " / "),
            facts.bitRate.flatMap(bitRate),
        ]
        return [joined(picture, by: " · ") ?? ""] + facts.audio.map(track)
    }

    /// What the player reports while it plays. A number it does not know comes as nil or below zero.
    public static func stream(observedBitRate: Double?, indicatedBitRate: Double?, stalls: Int?, droppedFrames: Int?) -> String? {
        func stated(_ bits: Double?) -> String? { bits.flatMap { $0.isFinite ? rate($0) : nil } }
        func count(_ n: Int?, _ one: String, _ many: String) -> String? {
            n.flatMap { $0 < 0 ? nil : "\($0) \($0 == 1 ? one : many)" }
        }
        return joined([
            stated(observedBitRate).map { "network \($0)" },   // DRAFT
            stated(indicatedBitRate).map { "stream \($0)" },   // DRAFT
            count(stalls, "stall", "stalls"),   // DRAFT
            count(droppedFrames, "dropped frame", "dropped frames"),   // DRAFT
        ], by: " · ")
    }

    /// In place of PLAY, from the hub's reason.
    public static func why(_ why: String?) -> String {
        switch why {
        case "not read yet": "Not ready to play: this file has not been read yet."   // DRAFT
        case "container": "Cannot be played yet: Apple TV does not open this kind of file."   // DRAFT
        case "video": "Cannot be played yet: Apple TV does not open this kind of picture."   // DRAFT
        case "audio": "Cannot be played yet: Apple TV does not open this kind of sound."   // DRAFT
        default: "This cannot be played yet."   // DRAFT
        }
    }

    /// for a tile: the size's usual name, and the range when it is more than SDR
    public static func tag(_ facts: Facts) -> String? {
        let v = facts.video
        let size: String? = if v.width >= 3800 || v.height >= 2100 { "4K" }   // DRAFT
            else if v.width >= 1900 || v.height >= 1000 { "1080p" }   // DRAFT
            else if v.width >= 1260 || v.height >= 700 { "720p" }   // DRAFT
            else { nil }
        return joined([size, v.hdr == "sdr" ? nil : v.hdr.map(rangeName)], by: " · ")
    }

    /// left out when the range has already said it
    private static func transfer(_ v: Facts.Video) -> String? {
        let name = v.transfer.map(colour)
        return name == v.hdr.map(rangeName) ? nil : name
    }

    private static func bitRate(_ bits: Double) -> String? {
        rate(bits).map { "\($0) avg" }   // DRAFT
    }

    private static func rate(_ bits: Double) -> String? {
        // from here a whole number of kilobits would read 1000
        if bits >= 999_500 { return "\(String(format: "%.1f", bits / 1_000_000)) Mb/s" }   // DRAFT
        let kilobits = (bits / 1000).rounded()
        return kilobits < 1 ? nil : "\(number(kilobits, places: 0)) kb/s"   // DRAFT
    }

    private static func track(_ a: Facts.Audio) -> String {
        // a DTS profile names the kind of DTS
        let name = a.codec == "dts" && a.profile?.hasPrefix("DTS") == true ? a.profile! : codec(a.codec)
        // "5.1(side)" is 5.1; a bare count says nothing of the layout
        let layout = a.layout.map { String($0.prefix { $0 != "(" }) } ?? a.channels.map { "\($0) ch" }   // DRAFT
        let lossless = a.lossless.map { $0 ? "lossless" : "lossy" }   // DRAFT
        return "audio: " + (joined([spaced(name, layout), lossless], by: " · ") ?? "")   // DRAFT
    }

    private static func range(_ v: Facts.Video) -> String? {
        guard let hdr = v.hdr else { return nil }
        var name = rangeName(hdr)
        if hdr == "dolby vision", let dv = v.dolbyVision { name += " profile \(dv.profile)" }   // DRAFT
        guard let m = v.mastering, hdr != "sdr" else { return name }
        return "\(name) (\(number(m.maxNits, places: 4)) / \(number(m.minNits, places: 4)) nits)"   // DRAFT
    }

    private static func rangeName(_ hdr: String) -> String {
        switch hdr {
        case "sdr": "SDR"   // DRAFT
        case "hdr10": "HDR10"   // DRAFT
        case "hdr10+": "HDR10+"   // DRAFT
        case "hlg": "HLG"   // DRAFT
        case "dolby vision": "Dolby Vision"   // DRAFT
        default: hdr
        }
    }

    private static func codec(_ raw: String) -> String {
        switch raw {
        case "truehd": "TrueHD"   // DRAFT
        case "ac3": "AC-3"   // DRAFT
        case "eac3": "E-AC-3"   // DRAFT
        case "opus": "Opus"   // DRAFT
        case "vorbis": "Vorbis"   // DRAFT
        case "mpeg2video": "MPEG-2"   // DRAFT
        default: raw.hasPrefix("pcm_") ? "PCM" : raw.uppercased()   // DRAFT
        }
    }

    private static func colour(_ raw: String) -> String {
        switch raw {
        case "smpte2084": "PQ"   // DRAFT
        case "arib-std-b67": "HLG"   // DRAFT
        case "bt2020": "BT.2020"   // DRAFT
        case "bt709": "BT.709"   // DRAFT
        default: raw
        }
    }

    /// at most `places` decimals, no trailing zeros
    private static func number(_ n: Double, places: Int) -> String {
        var s = String(format: "%.\(places)f", n)
        if s.contains(".") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s
    }

    private static func spaced(_ a: String, _ b: String?) -> String { b.map { "\(a) \($0)" } ?? a }

    private static func joined(_ parts: [String?], by separator: String) -> String? {
        let stated = parts.compactMap { $0 }
        return stated.isEmpty ? nil : stated.joined(separator: separator)
    }
}

extension Title {
    public var heading: String {
        switch self {
        case .film(let name, _): name
        case .episode(let show, _, _, _, _): show
        }
    }

    public var detail: String? {
        switch self {
        case .film(_, let year): return year.map { String($0) }
        case .episode(_, let season, let episode, let through, let name):
            let which = through.map { "episodes \(episode) to \($0)" } ?? "episode \(episode)"   // DRAFT
            let place = "Season \(season), \(which)"   // DRAFT
            return name.map { "\(place) · \($0)" } ?? place
        }
    }
}
