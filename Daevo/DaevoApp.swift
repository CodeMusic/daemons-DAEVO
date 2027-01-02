import DaevoCore
import SwiftUI

@main struct DaevoApp: App {
    @State private var screens = AppModel.screens()

    var body: some Scene {
        WindowGroup { RootView(screens: screens) }
    }
}

private struct RootView: View {
    let screens: Screens
    @Environment(\.scenePhase) private var phase

    var body: some View {
        // a container of its own, so the task runs once whatever door is shown
        ZStack { content }
            .task { await screens.open() }
            // the party may have changed on a phone meanwhile
            .onChange(of: phase) { _, new in
                if new == .active, screens.door == .home, screens.playing == nil { Task { await screens.refresh() } }
            }
            // over every door, so a film outlasts what changes beneath it
            .fullScreenCover(item: Binding(get: { screens.playing }, set: { if $0 == nil { screens.stopPlaying() } })) {
                PlayerView(playing: $0)
            }
    }

    @ViewBuilder private var content: some View {
        switch screens.door {
        case .pairing(let said):
            PairView(screens: screens, said: said)
        case .lost(let words):
            TroubleView(screens: screens, words: words)
        case .home:
            if screens.loaded {
                NavigationStack { SofaView(screens: screens) }
            } else {
                TroubleView(screens: screens, words: "Looking for your hub…")   // DRAFT
            }
        }
    }
}

/// The hub has not answered, or has not answered yet: words, and the ways on.
private struct TroubleView: View {
    let screens: Screens
    let words: String

    var body: some View {
        VStack(spacing: 40) {
            Text(words).font(.title3).multilineTextAlignment(.center).frame(maxWidth: 1200)
            if screens.loading {
                ProgressView()
            }
            HStack(spacing: 40) {
                Button("Try again") { Task { await screens.open() } }   // DRAFT
                Button("Pair again") { screens.pairAgain() }   // DRAFT
            }
            .frame(maxWidth: .infinity)
            .focusSection()
        }
    }
}
