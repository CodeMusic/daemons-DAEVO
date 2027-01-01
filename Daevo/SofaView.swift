import DaevoCore
import SwiftUI

/// Home: the party on the sofa, who is watching, and the way into the library.
struct SofaView: View {
    let screens: Screens

    var body: some View {
        VStack(alignment: .leading, spacing: 56) {
            Text("On the sofa").font(.title2.bold())   // DRAFT
            if screens.shown.isEmpty {
                Text("No daemons on the sofa yet. Bring one to this TV from a paired phone.")   // DRAFT
                    .foregroundStyle(.secondary)
            } else {
                HStack(alignment: .top, spacing: 48) {
                    ForEach(screens.shown, id: \.personality) { daemon in
                        seat(daemon)
                    }
                }
            }

            Text("Who is watching").font(.title3.bold())   // DRAFT
            if screens.people.isEmpty {
                Text("Nobody is named yet. Name your household on a paired phone.")   // DRAFT
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 32) {
                        ForEach(screens.people) { person in
                            toggle(person)
                        }
                    }
                }
                .scrollClipDisabled()
                // full-width bands, so up and down work from anywhere in a row
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
            }

            NavigationLink("Library") { LibraryView(screens: screens) }   // DRAFT
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func seat(_ daemon: Shown) -> some View {
        VStack(spacing: 16) {
            AsyncImage(url: screens.artURL(daemon)) { phase in
                if let image = phase.image {
                    image.resizable().interpolation(.none).scaledToFit()
                } else {
                    PlainMark()
                }
            }
            .frame(width: 220, height: 220)
            Text(daemon.name ?? " ").font(.headline).lineLimit(1)
        }
        .frame(width: 240)
    }

    private func toggle(_ person: Person) -> some View {
        let watching = screens.watching.contains(person.id)
        return Button {
            Task { await screens.toggleWatching(person.id) }
        } label: {
            Label(person.name, systemImage: watching ? "checkmark.circle.fill" : "circle")
        }
        .accessibilityAddTraits(watching ? .isSelected : [])
    }
}

/// A daemon with no picture.
private struct PlainMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 48).stroke(.secondary, lineWidth: 6)
            Capsule().fill(.secondary).frame(width: 72, height: 14)
        }
        .padding(24)
    }
}
