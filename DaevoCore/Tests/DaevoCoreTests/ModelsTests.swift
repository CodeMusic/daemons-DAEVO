import Foundation
import Testing
@testable import DaevoCore

func decoded<T: Decodable>(_ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

/// facts as the hub writes them for its HDR10 film
let filmFacts = """
{"container":"matroska,webm","seconds":7200.5,"bitRate":62400000,
 "video":{"codec":"hevc","profile":"Main 10","width":3840,"height":2160,"fps":23.976,"bitDepth":10,"chroma":"4:2:0",
   "primaries":"bt2020","transfer":"smpte2084","matrix":"bt2020nc","hdr":"hdr10","dolbyVision":null,
   "mastering":{"maxNits":1000,"minNits":0.005},"light":{"maxCll":1000,"maxFall":400}},
 "audio":[{"codec":"truehd","profile":null,"channels":8,"layout":"7.1","language":"eng","title":"Main","lossless":true,"first":true}],
 "subs":[{"codec":"hdmv_pgs_subtitle","language":"eng","title":null,"text":false,"forced":true,"first":false}]}
"""

/// nothing stated below the codec and the size
let bareFacts = """
{"container":null,"seconds":null,"bitRate":null,
 "video":{"codec":"h264","profile":null,"width":1920,"height":1080,"fps":null,"bitDepth":null,"chroma":null,
   "primaries":null,"transfer":null,"matrix":null,"hdr":null,"dolbyVision":null,"mastering":null,"light":null},
 "audio":[],"subs":[]}
"""

func videoJSON(title: String, facts: String) -> String {
    """
    {"id":"0123456789abcdef","node":"den","nodeName":"Den","path":"Films/The Long Tide (1999).mkv","size":1000,
     "title":\(title),"facts":\(facts),"added":1,"seen":2}
    """
}

@Suite struct ModelsTests {
    @Test func aFilm() throws {
        let v: Video = try decoded(videoJSON(title: #"{"kind":"film","name":"The Long Tide","year":1999}"#, facts: filmFacts))
        #expect(v.id == "0123456789abcdef")
        #expect(v.nodeName == "Den")
        #expect(v.size == 1000)
        #expect(v.title == .film(name: "The Long Tide", year: 1999))
        #expect(v.facts.bitRate == 62_400_000)
        #expect(v.facts.video.fps == 23.976)
        #expect(v.facts.video.mastering == .init(maxNits: 1000, minNits: 0.005))
        #expect(v.facts.video.light == .init(maxCll: 1000, maxFall: 400))
        #expect(v.facts.audio.first?.channels == 8)
        #expect(v.facts.audio.first?.lossless == true)
        #expect(v.facts.subs.first?.forced == true)
    }

    private func film(_ extra: String) throws -> Video {
        try decoded(videoJSON(title: #"{"kind":"film","name":"Example","year":2001}"#, facts: bareFacts)
            .replacingOccurrences(of: #""added":1"#, with: extra + #""added":1"#))
    }

    @Test func whetherItPlays() throws {
        let yes = try film(#""plays":true,"#)
        #expect(yes.plays && yes.why == nil)
        let no = try film(#""plays":false,"why":"container","#)
        #expect(!no.plays && no.why == "container")
    }

    @Test(arguments: ["", #""plays":null,"#, #""plays":"yes","why":7,"#])
    func aHubThatDoesNotSayItPlaysIsReadAsNo(extra: String) throws {
        let v = try film(extra)
        #expect(!v.plays && v.why == nil)
    }

    @Test func aFilmWithNoYear() throws {
        let t: Title = try decoded(#"{"kind":"film","name":"Harbour Lights","year":null}"#)
        #expect(t == .film(name: "Harbour Lights", year: nil))
    }

    @Test func anEpisodeThatRunsThrough() throws {
        let t: Title = try decoded(#"{"kind":"episode","show":"Lanterns","season":1,"episode":1,"through":2,"name":"The Ferry"}"#)
        #expect(t == .episode(show: "Lanterns", season: 1, episode: 1, through: 2, name: "The Ferry"))
    }

    @Test func anEpisodeFromAnOlderHub() throws {
        let t: Title = try decoded(#"{"kind":"episode","show":"Lanterns","season":2,"episode":4,"name":null}"#)
        #expect(t == .episode(show: "Lanterns", season: 2, episode: 4, through: nil, name: nil))
    }

    @Test func factsAllNull() throws {
        let f: Facts = try decoded(bareFacts)
        #expect(f.container == nil && f.seconds == nil && f.bitRate == nil)
        #expect(f.video.codec == "h264" && f.video.width == 1920 && f.video.height == 1080)
        #expect(f.video.profile == nil && f.video.hdr == nil && f.video.mastering == nil && f.video.dolbyVision == nil)
        #expect(f.audio.isEmpty && f.subs.isEmpty)
    }

    @Test func aTrackThatDoesNotSayIfItIsFirstOrForced() throws {
        let f: Facts = try decoded(bareFacts.replacingOccurrences(of: #""audio":[],"subs":[]"#,
            with: #""audio":[{"codec":"aac","first":null}],"subs":[{"codec":"subrip"}]"#))
        #expect(f.audio.map(\.first) == [nil])
        #expect(f.subs.map(\.forced) == [nil])
        #expect(f.subs.map(\.first) == [nil])
    }

    @Test func sizesThatAreNotWholeNumbers() throws {
        let f: Facts = try decoded(bareFacts.replacingOccurrences(of: #""width":1920,"height":1080"#,
                                                                  with: #""width":1920.0,"height":1079.6"#))
        #expect(f.video.width == 1920 && f.video.height == 1080)
    }

    @Test func aTrackThatCannotBeReadIsDroppedAndNotTheVideo() throws {
        let f: Facts = try decoded(bareFacts.replacingOccurrences(of: #""audio":[],"subs":[]"#, with: """
            "audio":[{"channels":2},{"codec":"aac","channels":"two","lossless":1}],"subs":[{},{"codec":"subrip","forced":"no"}]
            """))
        #expect(f.audio == [.init(codec: "aac")])
        #expect(f.subs == [.init(codec: "subrip")])
    }

    @Test func aBlockThatCannotBeReadIsNotStated() throws {
        let f: Facts = try decoded("""
            {"seconds":"long","video":{"codec":"hevc","width":3840,"height":2160,"fps":"24","hdr":"hdr10",
             "dolbyVision":{"profile":"8"},"mastering":{"maxNits":1000},"light":7}}
            """)
        #expect(f.seconds == nil && f.video.fps == nil && f.video.hdr == "hdr10")
        #expect(f.video.dolbyVision == nil && f.video.mastering == nil && f.video.light == nil)
        #expect(f.audio.isEmpty && f.subs.isEmpty)
    }

    @Test func aPartyDaemonTheHubCannotName() throws {
        let s: Shown = try decoded(#"{"personality":101,"name":null,"species":null,"art":null}"#)
        #expect(s == Shown(personality: 101, name: nil, species: nil, art: nil))
    }
}
