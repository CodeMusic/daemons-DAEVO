import DaevoCore
import SwiftUI

struct PairView: View {
    let screens: Screens
    let said: String?
    @State private var address: String
    @State private var code = ""

    init(screens: Screens, said: String?) {
        (self.screens, self.said) = (screens, said)
        _address = State(initialValue: screens.address ?? "")
    }

    var body: some View {
        VStack(spacing: 32) {
            Text("DAEVO").font(.largeTitle.bold())   // DRAFT
            Text("Show a pairing code on your hub's own screen, then type it here.")   // DRAFT
                .foregroundStyle(.secondary)
            if let said {
                Text(said).foregroundStyle(.yellow).multilineTextAlignment(.center)
            }
            TextField("Hub address, such as daemons-hub.local", text: $address)   // DRAFT
                .font(.title3)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focusSection()
            TextField("Six-figure code", text: $code)   // DRAFT
                .font(.title3)
                .keyboardType(.numberPad)
                .focusSection()
            Button(screens.loading ? "One moment…" : "Pair this TV") {   // DRAFT
                Task { await screens.pair(address: address, code: code) }
            }
            .disabled(screens.loading || address.isEmpty || code.isEmpty)
            .frame(maxWidth: .infinity)
            .focusSection()
            if screens.paired {
                Button("Try the hub again") { Task { await screens.open() } }   // DRAFT
                    .disabled(screens.loading)
                    .frame(maxWidth: .infinity)
                    .focusSection()
            }
        }
        .onChange(of: address) { screens.typing() }
        .onChange(of: code) { screens.typing() }
        .frame(maxWidth: 1000)
    }
}
