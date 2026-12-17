import SwiftUI

struct ContentView: View {
    /// Plays The Pour. Without it, the connection line opens the settings.
    var connect: (() -> Void)?
    @Environment(Climate.self) private var climate
    @Environment(Liquid.self) private var liquid
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var dragStart: Double?
    @State private var hitEnd = 0
    @State private var showsConnection = false
    @State private var openTray: Controls.Tray?

    var body: some View {
        GeometryReader { space in screen(TubeLayout(size: space.size)) }
            .ignoresSafeArea()
            .background(.black)
            .modifier(Haptics(hitEnd: hitEnd))
            .sheet(isPresented: $showsConnection) { ConnectionSheet(connectAgain: connect) }
            .onAppear(perform: sync)
            .onChange(of: climate.now) { sync() }
            .onChange(of: climate.room) { sync() }
            .onChange(of: climate.activity) { sync() }
            .onChange(of: climate.link) { if !climate.canControl { openTray = nil }; sync() }
            .onChange(of: reduceMotion) { sync() }
            .onChange(of: scenePhase, initial: true) { _, phase in if phase == .active { liquid.start() } else { liquid.stop() } }
    }

    private func screen(_ tube: TubeLayout) -> some View {
        let width = tube.size.width, height = tube.size.height, middle = width / 2, line = tube.bottom + 68
        let side = 20 + (width - 70) / 8                   // the middle of an outer tile, so the buttons line up with them
        return ZStack {
            LiquidView(liquid: liquid)
            ScaleView(tube: tube, isDragging: dragStart != nil)
            RoomMark(tube: tube)
            touchArea(tube)
            reading.position(x: middle, y: line)
            step("minus", -1).position(x: side, y: line)
            step("plus", 1).position(x: width - side, y: line)
            status.position(x: middle, y: tube.bottom + 122)
            connection.position(x: middle, y: height * 0.088)
            Presets().position(x: middle, y: height - 157)
            if openTray != nil { Color.clear.contentShape(.rect).onTapGesture { openTray = nil }.accessibilityHidden(true) }
            Controls(open: $openTray).padding(.horizontal, 20).padding(.bottom, 44).frame(maxHeight: .infinity, alignment: .bottom)
        }
    }

    private func touchArea(_ tube: TubeLayout) -> some View {
        Color.clear.contentShape(.rect)
            .frame(height: tube.bottom + 108).frame(maxHeight: .infinity, alignment: .top)
            .gesture(drag(tube))
            .accessibilityElement()
            .accessibilityLabel("Target temperature")
            .accessibilityValue(climate.isOn ? "\(climate.temperature) degrees" : "Off")
            .accessibilityAdjustableAction { nudge($0 == .increment ? 1 : -1) }
    }

    private func sync() {
        // With only the fan running there is no target, so the liquid rests at the room's own temperature.
        if dragStart == nil { liquid.target = climate.mode == .fan ? min(max(climate.room ?? Double(climate.temperature), 16), 30) : Double(climate.temperature) }
        liquid.isOn = climate.isOn; liquid.mode = climate.mode; liquid.calm = reduceMotion
        liquid.fan = climate.fan.strength * (climate.activity == .holding ? 0.4 : 1)
        liquid.isLive = climate.link != .offline; liquid.isDim = climate.now.preset == .sleep
    }

    // MARK: The target

    private var reading: some View {
        Group {
            if !climate.isOn { Text("Off") }
            else if climate.mode == .fan { Text("Fan") }
            else {
                // The degree sign hangs outside, so the digits stay centred under the tube.
                Text("\(climate.temperature)").contentTransition(.numericText(value: Double(climate.temperature)))
                    .overlay(alignment: .topTrailing) { Text("°").font(.system(size: 52, weight: .light, design: .rounded)).fixedSize().offset(x: 24, y: 6) }
            }
        }
        .font(.system(size: 92, weight: .light, design: .rounded)).monospacedDigit()
        .foregroundStyle(.white.opacity(!climate.canControl || !climate.isOn ? 0.5 : climate.sending.contains(.temperature) ? 0.7 : 1))
        .animation(.snappy(duration: 0.28), value: climate.temperature)
        .animation(.smooth, value: climate.now)
        .animation(.smooth, value: climate.sending)
        .animation(.smooth, value: climate.link)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func step(_ symbol: String, _ amount: Int) -> some View {
        let atEnd = climate.temperature == (amount > 0 ? Climate.range.upperBound : Climate.range.lowerBound)
        let shows = climate.isOn && climate.mode != .fan
        return Button { nudge(amount) } label: {
            Image(systemName: symbol).font(.system(size: 21, weight: .medium)).foregroundStyle(.white.opacity(atEnd ? 0.35 : 1))
                .frame(width: 56, height: 56).contentShape(.circle).glassEffect(.clear.interactive(), in: .circle)
        }
        .buttonStyle(.plain).buttonRepeatBehavior(.enabled)
        .disabled(!climate.canSetTemperature)
        .opacity(!shows ? 0 : climate.canControl ? 1 : 0.4)
        .animation(.smooth, value: shows).animation(.smooth, value: climate.canControl)
        .accessibilityLabel(amount > 0 ? "Warmer" : "Cooler").accessibilityHidden(!shows)
    }

    private func nudge(_ amount: Int) {
        guard climate.canSetTemperature else { return }
        let next = climate.temperature + amount
        if Climate.range.contains(next) { climate.set(temperature: next) } else { hitEnd += 1 }
    }

    // MARK: What is happening

    private var status: some View {
        let needsRetry = climate.link == .offline || climate.hasMissed
        return Group {
            if needsRetry {
                Button { climate.tryAgain() } label: {
                    (Text(statusText + "  ") + Text("Try again").bold()).padding(.horizontal, 12).frame(height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                Text(statusText).opacity(0.72)
            }
        }
        .font(.system(size: 15, weight: .medium, design: .rounded)).foregroundStyle(.white)
        .id(statusText).transition(.opacity)
        .animation(.easeInOut(duration: 0.22), value: statusText)
    }

    private var statusText: String {
        if climate.link == .offline { return "Can't reach the AC." }
        if climate.hasMissed { return "The AC didn't answer." }
        let room = climate.room ?? Double(climate.temperature), gap = Double(climate.temperature) - room
        if dragStart != nil, climate.room != nil {
            return abs(gap) < 0.5 ? "Same as the room" : "\(abs(gap).formatted())° \(gap < 0 ? "cooler" : "warmer") than the room"
        }
        if climate.isPending { return "Sending…" }
        if !climate.isOn { return "" }
        if climate.mode == .fan { return "Moving air, no target" }
        return switch climate.activity {
        case .cooling: "Target, cooling the room"
        case .heating: "Target, heating the room"
        case .drying: "Target, drying the air"
        case .holding where climate.mode == .cool && gap > 1: "Target, room is already cooler"
        case .holding where climate.mode == .heat && gap < -1: "Target, room is already warmer"
        case .holding: "Target reached"
        case .idle, .blowing: "Target"
        }
    }

    private var connection: some View {
        Button { if isNew, let connect { connect() } else { showsConnection = true } } label: {
            Label { Text(connectionText).contentTransition(.opacity) } icon: {
                Image(systemName: climate.link == .offline ? "wifi.slash" : "wifi")
                    .symbolEffect(.variableColor.iterative, isActive: climate.link == .connecting)
                    .contentTransition(.symbolEffect(.replace))
            }
            .font(.system(size: 15, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.8))
            .padding(.horizontal, 14).frame(height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.smooth, value: climate.link)
        .accessibilityHint(isNew ? "" : "Opens connection settings")
    }
    private var isNew: Bool { climate.isDemo && !climate.isPaired }
    private var connectionText: String {
        if isNew { return "Connect your AC" }
        let state = switch climate.link {
        case .connecting: "Connecting…"
        case .connected: "Connected"
        case .needsSetup: "Finish setting up your AC"
        case .offline: "Offline"
        }
        return climate.isDemo ? "Demo AC · \(state)" : state
    }

    /// Relative drag: the liquid never jumps to a stray touch, and a thumb can start anywhere.
    private func drag(_ tube: TubeLayout) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard climate.canSetTemperature else { return }
                let start = dragStart ?? Double(climate.temperature)
                if dragStart == nil { dragStart = start; liquid.isHeld = true }
                let raw = start - value.translation.height / tube.pointsPerDegree
                let low = 16.0, high = 30.0, over = raw < low ? raw - low : raw > high ? raw - high : 0
                // Past either end the liquid pushes back.
                liquid.target = min(max(raw, low), high) + over / (1 + abs(over) * 1.4) * 0.7
                let next = Int(min(max(raw, low), high).rounded())
                if next != climate.temperature { climate.set(temperature: next); if next == 16 || next == 30 { hitEnd += 1 } }
            }
            .onEnded { _ in dragStart = nil; liquid.isHeld = false; sync() }
    }
}

private struct Haptics: ViewModifier {
    let hitEnd: Int
    @Environment(Climate.self) private var climate

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.7), trigger: climate.temperature)
            .sensoryFeedback(.impact(weight: .heavy), trigger: hitEnd)
            .sensoryFeedback(trigger: climate.isOn) { _, on in on ? .start : .stop }
            .sensoryFeedback(.error, trigger: climate.failures)
            .sensoryFeedback(trigger: climate.link) { old, new in
                if new == .offline { return .warning }
                return old == .connecting && new == .connected ? .success : nil
            }
    }
}
