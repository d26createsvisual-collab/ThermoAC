import SwiftUI

/// The remote, and The Pour when you connect an AC. Their tubes line up at both ends, so only the things around it come and go.
struct RemoteView: View {
    @Environment(Climate.self) private var climate
    @State private var pour: Pour?
    @State private var covers = false                  // The Pour is fully in front
    @State private var opacity = 0.0

    var body: some View {
        ZStack {
            if !covers { ContentView(connect: start) }
            if let pour { PourView(pour: pour).opacity(opacity).allowsHitTesting(covers) }
        }
        .background(.black)
        .onChange(of: pour?.stage) { _, stage in
            if stage == .waking { climate.pair() }
            if stage == .home { finish() }
        }
    }

    private func start() {
        guard pour == nil else { return }
        pour = Pour()
        Task {
            withAnimation(.easeInOut(duration: 0.35)) { opacity = 1 }
            try? await Task.sleep(for: .seconds(0.4))
            covers = true
        }
    }

    private func finish() {
        covers = false
        Task {
            try? await Task.sleep(for: .seconds(0.3))      // the remote settles underneath first
            withAnimation(.easeInOut(duration: 0.7)) { opacity = 0 }
            try? await Task.sleep(for: .seconds(0.75))
            pour = nil
        }
    }
}
