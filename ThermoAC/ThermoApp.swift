import SwiftUI

@main
struct ThermoApp: App {
    @State private var climate = Climate()
    @State private var liquid = Liquid()

    var body: some Scene {
        WindowGroup {
            Group {
                // The "The Handover" scheme opens the connecting screen. Normally the app opens on the home screen.
                if UserDefaults.standard.string(forKey: "screen") == "handover" { HandoverPreview() } else { RemoteView() }
            }
            .environment(climate)
            .environment(liquid)
        }
    }
}
