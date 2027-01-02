import DaevoCore
import SwiftUI

/// Films, then shows, in the hub's order.
struct LibraryView: View {
    let screens: Screens
    private static let columns = 4

    var body: some View {
        if screens.videos.isEmpty {
            VStack(spacing: 40) {
                Text("The library is empty. Offer a folder of videos from a Mac.")   // DRAFT
                    .font(.title3)
                Button("Look again") { Task { await screens.open() } }   // DRAFT
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 48) {
                    section("Films", screens.videos.filter { !$0.isEpisode })   // DRAFT
                    section("Shows", screens.videos.filter(\.isEpisode))   // DRAFT
                }
            }
        }
    }

    @ViewBuilder private func section(_ name: String, _ videos: [Video]) -> some View {
        if !videos.isEmpty {
            VStack(alignment: .leading, spacing: 32) {
                Text(name).font(.title2.bold())
                LazyVStack(alignment: .leading, spacing: 48) {
                    ForEach(videos.rows(of: Self.columns), id: \.first?.id) { row($0) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// A full-width band, so a short row is reached from any column.
    private func row(_ videos: [Video]) -> some View {
        HStack(alignment: .top, spacing: 48) {
            ForEach(videos) { tile($0) }
            ForEach(videos.count..<Self.columns, id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
            }
        }
        .focusSection()
    }

    private func tile(_ video: Video) -> some View {
        NavigationLink {
            FilmView(screens: screens, video: video)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(video.title.heading).font(.headline).lineLimit(2)
                if let detail = video.title.detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let tag = Readout.tag(video.facts) {
                    Text(tag).font(.caption)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 220, alignment: .topLeading)
        }
        .buttonStyle(.card)
        .onAppear { Task { await screens.nearEnd(of: video) } }
    }
}

private extension Video {
    var isEpisode: Bool {
        if case .episode = title { true } else { false }
    }
}
