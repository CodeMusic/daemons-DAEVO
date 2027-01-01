import DaevoCore
import SwiftUI

struct FilmView: View {
    let video: Video
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            Text(video.title.heading).font(.largeTitle.bold())
            if let detail = video.title.detail {
                Text(detail).font(.title3)
            }
            Text("Held on \(video.nodeName)").foregroundStyle(.secondary)   // DRAFT
            VStack(alignment: .leading, spacing: 12) {
                Text("FILE").font(.headline)   // DRAFT
                ForEach(Array(Readout.file(video.facts).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.callout.monospaced())
                }
            }
            Text("Playing is not built yet.").foregroundStyle(.secondary)   // DRAFT
            Button("Back") { dismiss() }   // DRAFT
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
