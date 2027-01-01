import DaevoCore
import SwiftUI

struct FilmView: View {
    let video: Video
    @Environment(\.dismiss) private var dismiss
    @FocusState private var line: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text(video.title.heading).font(.largeTitle.bold())
                if let detail = video.title.detail {
                    Text(detail).font(.title3)
                }
                Text("Held on \(video.nodeName)").foregroundStyle(.secondary)   // DRAFT
                readout
                Text("Playing is not built yet.").foregroundStyle(.secondary)   // DRAFT
                Button("Back") { dismiss() }   // DRAFT
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .focusSection()
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    /// Each line takes the focus, which is what scrolls a long list on a TV.
    private var readout: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("FILE").font(.headline)   // DRAFT
            ForEach(Array(Readout.file(video.facts).enumerated()), id: \.offset) { n, text in
                Text(text)
                    .font(.callout.monospaced())
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.secondary.opacity(line == n ? 0.3 : 0), in: .rect(cornerRadius: 8))
                    .focusable()
                    .focused($line, equals: n)
            }
        }
        .focusSection()
    }
}
