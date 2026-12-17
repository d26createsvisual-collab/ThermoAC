import SwiftUI

/// Connecting an AC. Press any button on the old remote, and it becomes this one.
struct HandoverView: View {
    let handover: Handover
    /// The picture and tiles fade to show home. The number stays, because home has the same one in the same place.
    let isLeaving: Bool
    @Environment(Liquid.self) private var liquid
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let glow = Color(red: 0.55, green: 0.9, blue: 1)

    var body: some View {
        GeometryReader { space in
            let layout = HandoverLayout(size: space.size, morph: handover.morph)
            ZStack {
                HandoverScene(handover: handover, liquid: liquid).opacity(isLeaving ? 0 : 1).accessibilityHidden(true)
                digits.scaleEffect(layout.digitScale).position(layout.digits)
                rocker(layout)
                ForEach(Handover.Part.allCases, id: \.self) { part in button(part, layout) }.opacity(isLeaving ? 0 : 1)
                words.position(x: space.size.width / 2, y: space.size.height * 0.785)
            }
        }
        .ignoresSafeArea()
        .sensoryFeedback(.impact(weight: .medium), trigger: handover.stage) { _, new in new == .heard }
        .sensoryFeedback(.selection, trigger: handover.learned) { _, new in new > 0 }
        .sensoryFeedback(.success, trigger: handover.stage) { _, new in new == .home }
        .onAppear { liquid.isOn = false; liquid.mode = .cool; liquid.isLive = true; liquid.isDim = false; liquid.calm = reduceMotion }
    }

    private var digits: some View {
        let t = HandoverLayout.ease(handover.morph * 1.6)
        return Text("24")
            .overlay(alignment: .topTrailing) { Text("°").font(.system(size: 52, weight: .light, design: .rounded)).fixedSize().offset(x: 24, y: 6) }
            .font(.system(size: 92, weight: .light, design: .rounded)).monospacedDigit()
            .foregroundStyle(Color(white: 0.08 + 0.92 * t))
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Plus and minus. The button under them is the glass tube itself, still small.
    private func rocker(_ layout: HandoverLayout) -> some View {
        let gap = layout.tubeBottom - layout.tubeTop
        return VStack {
            Image(systemName: "plus"); Spacer(); Image(systemName: "minus").frame(height: 20)
        }
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(handover.learned > 2 ? Self.glow : .white.opacity(0.75))
        .padding(.vertical, 24).frame(width: 54, height: gap).contentShape(.capsule)
        .opacity(1 - min(handover.morph * 5, 1))
        .onTapGesture { handover.hear(nil) }
        .position(x: layout.size.width / 2, y: layout.tubeTop + gap / 2)
        .animation(.easeOut(duration: 0.2), value: handover.learned)
        .accessibilityElement().accessibilityLabel("Temperature").accessibilityAddTraits(.isButton)
        .accessibilityAction { handover.hear(nil) }.accessibilityHidden(handover.stage != .listening)
    }

    private func button(_ part: Handover.Part, _ layout: HandoverLayout) -> some View {
        let t = layout.progress(part), frame = layout.frame(part)
        let isLit = handover.learned > [0, 1, 3, 4][part.rawValue] && t < 0.5
        let (symbol, title) = switch part {
        case .mode: ("snowflake", "Cool")
        case .fan: ("wind", "Fan auto")
        case .timer: ("timer", "Timer")
        case .power: ("power", "Turn off")
        }
        let shape = RoundedRectangle(cornerRadius: 17 + 7 * t, style: .continuous)
        return Button { handover.hear(part) } label: {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 22)).frame(height: 26).offset(y: 11.5 * (1 - t))
                Text(title).font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1).fixedSize().opacity(max(0, t * 2.5 - 1.5))
            }
            .foregroundStyle(t < 0.5 && !isLit ? Color(white: 0.2 + 1.6 * t) : .white)
            .frame(width: frame.width, height: frame.height)
            .background {
                // Plastic to begin with, glass by the end.
                shape.fill(LinearGradient(colors: [Color(white: 0.9), Color(white: 0.76)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .opacity(isLit ? 0 : max(0, 1 - t * 4))
                shape.fill(Color(red: 0.12, green: 0.5, blue: 0.62)).shadow(color: Self.glow.opacity(0.8), radius: 9)
                    .opacity(isLit ? max(0, 1 - t * 2) : 0)
                shape.fill(.white.opacity(0.09)).opacity(t)
                shape.strokeBorder(.white.opacity(0.16), lineWidth: 0.7).opacity(t)
            }
            .contentShape(shape)
        }
        .buttonStyle(RemoteButton())
        .animation(.easeOut(duration: 0.2), value: isLit)
        .disabled(handover.stage != .listening)
        .accessibilityLabel(title)
        .position(x: frame.midX, y: frame.midY)
    }

    private var words: some View {
        VStack(spacing: 6) {
            Text(!handover.reachedBox ? "Point your old remote at the box" : "Got it")
                .font(.system(size: 22, weight: .medium, design: .rounded))
            Text(hint).font(.system(size: 16, design: .rounded)).foregroundStyle(.white.opacity(0.72))
        }
        .foregroundStyle(.white).multilineTextAlignment(.center)
        .id(hint).transition(.opacity)
        .animation(.smooth(duration: 0.3), value: hint)
        .opacity(1 - min(handover.morph * 7, 1))
    }
    private var hint: String {
        if handover.reachedBox { return "Your phone is the remote now" }
        return handover.isSlow ? "Nothing heard yet. Move closer and press again" : "Then press any button on it"
    }
}

private struct RemoteButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.92 : 1).brightness(configuration.isPressed ? -0.08 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The connecting screen on its own, ending on the real home screen. Only for trying the concept.
struct HandoverPreview: View {
    @Environment(Liquid.self) private var liquid
    @State private var handover = Handover()
    @State private var fading = false
    @State private var settled = false

    var body: some View {
        ZStack {
            // Home waits underneath, then the connecting scene fades off the top of it. Everything is already in place, so nothing jumps.
            if handover.stage == .home { ContentView() }
            if !settled {
                HandoverView(handover: handover, isLeaving: fading).id(ObjectIdentifier(handover))
                    .allowsHitTesting(handover.stage != .home)
            }
            if fading {
                Button { replay() } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 17, weight: .medium)).foregroundStyle(.white)
                        .frame(width: 44, height: 44).glassEffect(.clear.interactive(), in: .circle)
                }
                .buttonStyle(.plain).accessibilityLabel("Play the connection again")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 18).padding(.top, 8)
                .transition(.opacity)
            }
        }
        .background(.black)
        .task(id: handover.stage) {
            guard handover.stage == .home else { return }
            try? await Task.sleep(for: .seconds(0.25))
            withAnimation(.easeInOut(duration: 0.5)) { fading = true }
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { settled = true }
        }
    }

    private func replay() { liquid.isOn = false; fading = false; settled = false; handover = Handover() }
}
