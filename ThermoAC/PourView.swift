import AVFoundation
import SwiftUI

/// Connecting an AC. Point the little remote at it, say whether it beeped, and watch the cool air fill it up.
struct PourView: View {
    let pour: Pour
    @Environment(Liquid.self) private var liquid
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beep = Beep()

    var body: some View {
        GeometryReader { space in
            let layout = PourLayout(size: space.size, lift: 0), middle = space.size.width / 2
            ZStack {
                PourScene(pour: pour, liquid: liquid).accessibilityHidden(true)

                // The AC shows its temperature through the casing, as real ones do.
                Text("24").font(.system(size: 46, weight: .light, design: .rounded)).foregroundStyle(.white)
                    .shadow(color: .cyan.opacity(0.8), radius: 12)
                    .opacity(pour.stage == .waking && !leaving ? 0.95 : 0)
                    .animation(.easeOut(duration: leaving ? 0.2 : 0.5).delay(leaving ? 0 : 0.3), value: pour.stage)
                    .animation(.easeOut(duration: 0.25), value: leaving)
                    .position(x: middle, y: layout.eye.y)
                    .accessibilityHidden(true)

                words.position(x: middle, y: space.size.height * 0.765)

                if pour.stage == .ready { remote.position(x: middle, y: layout.handY) }

                ZStack {
                    if pour.stage == .asking { answers.transition(.opacity.combined(with: .scale(scale: 0.94))) }
                }
                .animation(.smooth(duration: 0.35), value: pour.stage)
                .opacity(pour.isClosing ? 0 : 1).animation(.easeOut(duration: 0.25), value: pour.isClosing)
                .position(x: middle, y: space.size.height * 0.850)

                Button { pour.close() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .medium)).foregroundStyle(.white)
                        .frame(width: 44, height: 44).contentShape(.circle).glassEffect(.clear.interactive(), in: .circle)
                }
                .buttonStyle(.plain).accessibilityLabel("Close")
                .opacity(canClose ? 1 : 0).disabled(!canClose).animation(.easeOut(duration: 0.3), value: canClose)
                .position(x: 38, y: space.size.height * 0.130 - 30)
            }
        }
        .ignoresSafeArea()
        .sensoryFeedback(.impact(weight: .heavy), trigger: pour.arrivals)
        .sensoryFeedback(trigger: pour.isAiming) { _, new in new ? .impact(weight: .light) : nil }
        .sensoryFeedback(trigger: pour.ticks) { old, new in tick(old, new) }
        .sensoryFeedback(trigger: pour.stage) { _, new in new == .waking ? .success : nil }
        .onAppear { liquid.isOn = false; liquid.mode = .cool; liquid.isLive = true; liquid.isDim = false; liquid.fan = 0.45; liquid.calm = reduceMotion }
        .onChange(of: pour.arrivals) { beep.play() }
        .onChange(of: pour.isClosing) { leaving = true }
        .task(id: pour.stage) {
            leaving = pour.stage == .home || pour.isClosing
            guard pour.stage == .waking else { return }
            try? await Task.sleep(for: .seconds(4.3))
            if !Task.isCancelled { leaving = true }
        }
    }

    /// True once the AC starts to leave the screen.
    @State private var leaving = false

    /// Firmer and firmer as the signal goes through.
    private func tick(_ old: Int, _ new: Int) -> SensoryFeedback? {
        guard new > old else { return nil }
        let strength: Double = 0.4 + Double(new) * 0.08
        return .impact(weight: .light, intensity: strength)
    }

    private var canClose: Bool { pour.hasArrived && !pour.isClosing && (pour.stage == .ready || pour.stage == .asking) }

    private var words: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 26, weight: .medium, design: .rounded))
            Text(hint).font(.system(size: 16, design: .rounded)).foregroundStyle(.white.opacity(0.72)).monospacedDigit()
        }
        .foregroundStyle(.white).multilineTextAlignment(.center)
        .id(title + hint).transition(.opacity)
        .animation(.smooth(duration: 0.35), value: title + hint)
        .opacity(leaving ? 0 : 1).animation(.easeOut(duration: 0.3), value: leaving)
    }
    private var title: String {
        switch pour.stage {
        case .ready: pour.ranOut ? "None of those worked" : pour.signal > 1 ? "Let's try another one" : "Connect your AC"
        case .asking: "Did your AC beep?"
        case .waking, .home: "Connected"
        }
    }
    private var hint: String {
        switch pour.stage {
        case .ready where pour.isLocked: "Hold it there"
        case .ready where pour.isAiming: "Aim for the blue light"
        case .ready where pour.ranOut: "Point again to start from the first signal"
        case .ready where pour.signal > 1: "Point again to send signal \(pour.signal) of \(Pour.signals)"
        case .ready: "Hold the remote and point it at the AC"
        case .asking: "Signal \(pour.signal) of \(Pour.signals)"
        case .waking, .home: " "
        }
    }

    /// The little remote is drawn in the scene. This is the part you can grab.
    private var remote: some View {
        Color.clear.frame(width: 240, height: 270).contentShape(.rect)
            .onLongPressGesture(minimumDuration: .infinity, maximumDistance: .infinity) {} onPressingChanged: { down in
                if down { pour.drag = .zero }
                pour.isHolding = down
            }
            .simultaneousGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { pour.drag = $0.translation })
            .onDisappear { pour.isHolding = false }
            .accessibilityElement().accessibilityLabel("Point the remote at the AC").accessibilityAddTraits(.isButton)
            .accessibilityAction { pour.sendAtOnce() }
    }

    private var answers: some View {
        HStack(spacing: 12) {
            Button { pour.answer(beeped: false) } label: { choice("No") }
            Button { pour.answer(beeped: true) } label: { choice("Yes, it beeped") }
        }
        .buttonStyle(.plain).foregroundStyle(.white)
    }
    private func choice(_ text: String) -> some View {
        Text(text).font(.system(size: 17, weight: .semibold, design: .rounded))
            .padding(.horizontal, 28).frame(height: 58).contentShape(.capsule)
            .glassEffect(.clear.interactive(), in: .capsule)
    }
}

/// Stands in for the real AC's beep while the AC is simulated.
@MainActor private final class Beep {
    private let player: AVAudioPlayer?

    init() {
        let rate = 44_100, count = rate * 14 / 100
        var wav = Data()
        func put(_ text: String) { wav.append(contentsOf: text.utf8) }
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { wav.append(contentsOf: $0) } }
        put("RIFF"); put(UInt32(36 + count * 2)); put("WAVEfmt "); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16)); put("data"); put(UInt32(count * 2))
        for i in 0..<count {
            let t = Double(i) / Double(rate), edge = min(1, min(t, 0.14 - t) / 0.006)
            put(Int16(sin(t * 2 * .pi * 2_700) * 5_200 * max(edge, 0)))
        }
        player = try? AVAudioPlayer(data: wav)
        player?.prepareToPlay()
    }
    func play() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player?.play()
    }
}
