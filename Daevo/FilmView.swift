import DaevoCore
import SwiftUI

struct FilmView: View {
    let screens: Screens
    let video: Video
    @Environment(\.dismiss) private var dismiss
    @FocusState private var line: Int?

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text(video.title.heading).font(.largeTitle.bold()).id("top")
                    if let detail = video.title.detail {
                        Text(detail).font(.title3)
                    }
                    Text("Held on \(video.nodeName)").foregroundStyle(.secondary)   // DRAFT
                    if video.plays {
                        Button("Play", systemImage: "play.fill") { screens.play(video) }   // DRAFT
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .focusSection()
                    } else {
                        Text(Readout.why(video.why)).foregroundStyle(.secondary)
                    }
                    ReadoutLines(name: "FILE", lines: Readout.file(video.facts), line: $line)   // DRAFT
                    Button("Back") { dismiss() }   // DRAFT
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .focusSection()
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            // the title cannot be focused, so the first line brings it back into view
            .onChange(of: line) {
                if line == 0 { withAnimation { scroll.scrollTo("top", anchor: .top) } }
            }
        }
    }
}
