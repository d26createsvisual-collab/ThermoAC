import SwiftUI

/// Where the AC is reached, and how well the simulated one hears you.
struct ConnectionSheet: View {
    var connectAgain: (() -> Void)?
    @Environment(Climate.self) private var climate
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""

    var body: some View {
        @Bindable var climate = climate
        NavigationStack {
            Form {
                if climate.isDemo {
                    Section {
                        Picker("Signal", selection: $climate.demoSignal) {
                            ForEach(SimulatedAC.Signal.allCases) { Text($0.rawValue.capitalized).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        if let connectAgain { Button("Connect again") { dismiss(); Task { try? await Task.sleep(for: .seconds(0.45)); connectAgain() } } }
                    } header: { Text("Demo AC signal") } footer: { Text("Weak loses every other change. None takes the AC offline. The demo room warms and cools faster than a real one.") }
                }
                Section {
                    TextField("acremote.local", text: $address).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Connect") { climate.connect(to: address.isEmpty ? "acremote.local" : address) }
                } header: { Text("Your AC, through the infrared box") } footer: { Text(message) }
                if !climate.isDemo { Button("Go back to the demo", role: .destructive) { climate.disconnect(); address = "" } }
            }
            .navigationTitle("Connection").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(.white)
        .presentationDetents([.medium, .large])
        .onAppear { address = climate.address }
    }

    private var message: String {
        if climate.isDemo { return "In the demo nothing is sent to a real AC. Connect to the box on your home Wi-Fi to control yours." }
        return switch climate.link {
        case .connecting: "Looking for the box…"
        case .connected: "Connected. Changes now go to your AC."
        case .needsSetup: "Found the box, but it doesn't know your AC yet. Open http://\(climate.address) in Safari to finish setup."
        case .offline: "Can't reach it. Check that the box is plugged in and this phone is on the same Wi-Fi."
        }
    }
}
