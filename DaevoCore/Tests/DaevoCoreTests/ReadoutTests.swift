import Testing
@testable import DaevoCore

func video(codec: String = "h264", profile: String? = nil, fps: Double? = nil, primaries: String? = nil, transfer: String? = nil,
           hdr: String? = nil, dolbyVision: Facts.DolbyVision? = nil, mastering: Facts.Mastering? = nil) -> Facts.Video {
    Facts.Video(codec: codec, profile: profile, width: 1920, height: 1080, fps: fps, primaries: primaries, transfer: transfer,
                hdr: hdr, dolbyVision: dolbyVision, mastering: mastering)
}

func audio(_ codec: String, profile: String? = nil, channels: Int? = nil, layout: String? = nil, lossless: Bool? = nil) -> Facts.Audio {
    Facts.Audio(codec: codec, profile: profile, channels: channels, layout: layout, lossless: lossless, first: false)
}

@Suite struct ReadoutTests {
    @Test func theSpecsLine() throws {
        let facts: Facts = try decoded(filmFacts)
        #expect(Readout.file(facts) == [
            "HEVC Main 10 · 3840x2160 · 23.976 · HDR10 (1000 / 0.005 nits) · BT.2020 / PQ · 62.4 Mb/s avg",
            "audio: TrueHD 7.1 · lossless",
        ])
    }

    @Test func nothingStated() throws {
        let facts: Facts = try decoded(bareFacts)
        #expect(Readout.file(facts) == ["H264 · 1920x1080"])
    }

    @Test func dolbyVisionNamesItsProfile() {
        let v = video(hdr: "dolby vision", dolbyVision: .init(profile: 8, level: 6, compatibility: 1))
        #expect(Readout.file(Facts(video: v)) == ["H264 · 1920x1080 · Dolby Vision profile 8"])
    }

    @Test func theHdrKindsAndCurves() {
        #expect(Readout.file(Facts(video: video(transfer: "arib-std-b67", hdr: "hlg"))) == ["H264 · 1920x1080 · HLG"])
        #expect(Readout.file(Facts(video: video(primaries: "bt2020", transfer: "arib-std-b67", hdr: "hlg"))) == ["H264 · 1920x1080 · HLG · BT.2020"])
        let dv = video(primaries: "bt2020", transfer: "arib-std-b67", hdr: "dolby vision", dolbyVision: .init(profile: 8, level: 6, compatibility: 4))
        #expect(Readout.file(Facts(video: dv)) == ["H264 · 1920x1080 · Dolby Vision profile 8 · BT.2020 / HLG"])
        #expect(Readout.file(Facts(video: video(hdr: "hdr10+"))) == ["H264 · 1920x1080 · HDR10+"])
        #expect(Readout.file(Facts(video: video(primaries: "bt709", transfer: "bt709", hdr: "sdr"))) == ["H264 · 1920x1080 · SDR · BT.709 / BT.709"])
        #expect(Readout.file(Facts(video: video(primaries: "smpte432"))) == ["H264 · 1920x1080 · smpte432"])
    }

    @Test func wholeFrameRatesAndNoMinimum() {
        let v = video(fps: 24, hdr: "hdr10", mastering: .init(maxNits: 4000, minNits: 0))
        #expect(Readout.file(Facts(video: v)) == ["H264 · 1920x1080 · 24 · HDR10 (4000 / 0 nits)"])
    }

    @Test func aTrackNotKnownToBeLosslessSaysNothingOfIt() {
        #expect(Readout.file(Facts(video: video(), audio: [audio("wavpack", layout: "stereo")]))
                == ["H264 · 1920x1080", "audio: WAVPACK stereo"])
    }

    @Test(arguments: [
        (8_700_000, "8.7 Mb/s avg"), (640_000, "640 kb/s avg"), (999_000, "999 kb/s avg"),
        (999_499, "999 kb/s avg"), (999_500, "1.0 Mb/s avg"), (999_999, "1.0 Mb/s avg"), (1_000_000, "1.0 Mb/s avg"),
        (2_000_000, "2.0 Mb/s avg"), (15_700_000, "15.7 Mb/s avg"),
    ])
    func theBitRate(rate: Double, said: String) {
        let facts = Facts(bitRate: rate, video: .init(codec: "h264", width: 640, height: 480))
        #expect(Readout.file(facts) == ["H264 · 640x480 · " + said])
    }

    @Test(arguments: [0, -1, 400]) func aBitRateThatSaysNothingIsLeftOut(rate: Double) {
        let facts = Facts(bitRate: rate, video: .init(codec: "h264", width: 640, height: 480))
        #expect(Readout.file(facts) == ["H264 · 640x480"])
    }

    @Test func oneLineATrack() {
        let tracks = [
            audio("dts", profile: "DTS-HD MA", channels: 6, layout: "5.1(side)", lossless: true),
            audio("ac3", channels: 6, lossless: false),
            audio("pcm_s24le", lossless: true),
        ]
        #expect(Readout.file(Facts(video: video(), audio: tracks)).dropFirst() == [
            "audio: DTS-HD MA 5.1 · lossless", "audio: AC-3 6 ch · lossy", "audio: PCM · lossless",
        ])
    }
}

@Suite struct TileWordsTests {
    private func facts(_ width: Int, _ height: Int, hdr: String? = nil) -> Facts {
        Facts(video: .init(codec: "hevc", width: width, height: height, hdr: hdr))
    }

    @Test func theShortTag() {
        #expect(Readout.tag(facts(3840, 1600, hdr: "dolby vision")) == "4K · Dolby Vision")
        #expect(Readout.tag(facts(1920, 800, hdr: "hdr10")) == "1080p · HDR10")
        #expect(Readout.tag(facts(1280, 720, hdr: "sdr")) == "720p")
        #expect(Readout.tag(facts(720, 480)) == nil)
    }

    @Test func aTitlesWords() {
        #expect(Title.film(name: "Lanterns", year: 1999).heading == "Lanterns")
        #expect(Title.film(name: "Lanterns", year: 1999).detail == "1999")
        #expect(Title.film(name: "Lanterns", year: nil).detail == nil)
        let one = Title.episode(show: "Harbour Lights", season: 1, episode: 2, through: nil, name: nil)
        #expect(one.heading == "Harbour Lights")
        #expect(one.detail == "Season 1, episode 2")
        let two = Title.episode(show: "Harbour Lights", season: 1, episode: 1, through: 2, name: "The Ferry")
        #expect(two.detail == "Season 1, episodes 1 to 2 · The Ferry")
    }
}

@Suite struct StreamWordsTests {
    @Test func allKnown() {
        #expect(Readout.stream(observedBitRate: 84_200_000, indicatedBitRate: 62_400_000, stalls: 0, droppedFrames: 12)
                == "network 84.2 Mb/s · stream 62.4 Mb/s · 0 stalls · 12 dropped frames")
        #expect(Readout.stream(observedBitRate: 640_000, indicatedBitRate: nil, stalls: 1, droppedFrames: 1)
                == "network 640 kb/s · 1 stall · 1 dropped frame")
    }

    @Test(arguments: [nil, -1, Double.nan, Double.infinity, 0] as [Double?])
    func aRateThatIsNotKnownIsLeftOut(rate: Double?) {
        #expect(Readout.stream(observedBitRate: rate, indicatedBitRate: rate, stalls: 2, droppedFrames: nil) == "2 stalls")
    }

    @Test func aCountThatIsNotKnownIsLeftOut() {
        #expect(Readout.stream(observedBitRate: 2_000_000, indicatedBitRate: -1, stalls: -1, droppedFrames: -1) == "network 2.0 Mb/s")
    }

    @Test func nothingKnown() {
        #expect(Readout.stream(observedBitRate: nil, indicatedBitRate: nil, stalls: nil, droppedFrames: nil) == nil)
        #expect(Readout.stream(observedBitRate: .nan, indicatedBitRate: -1, stalls: -1, droppedFrames: -1) == nil)
    }

    @Test func whyItCannotBePlayed() {
        let words = ["not read yet", "container", "video", "audio", "something new"].map(Readout.why)
        #expect(Set(words).count == 5)
        #expect(!words.contains(""))
        #expect(Readout.why(nil) == Readout.why("something new"))
        #expect(Readout.why("container") == "Cannot be played yet: Apple TV does not open this kind of file.")
    }
}
