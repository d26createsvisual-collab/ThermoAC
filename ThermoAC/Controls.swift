import SwiftUI

/// Four glass tiles. Mode, Fan and Timer open into their choices in the same spot, then close again.
struct Controls: View {
    enum Tray { case mode, fan, timer }
    @Binding var open: Tray?
    @Environment(Climate.self) private var climate
    @Namespace private var glass
    @State private var closing: Task<Void, Never>?

    private var accent: Color { climate.mode.accent(at: Double(climate.temperature)) }

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            if let open { tray(open) } else { tiles }
        }
        .foregroundStyle(.white).buttonStyle(.plain)
        .animation(.smooth(duration: 0.35), value: open)
        .animation(.smooth, value: climate.now)
        .sensoryFeedback(.selection, trigger: climate.mode)
        .sensoryFeedback(.selection, trigger: climate.fan)
        .sensoryFeedback(.selection, trigger: climate.now.timerLength)
        .sensoryFeedback(.impact(weight: .light), trigger: open) { _, new in new != nil }
    }

    // MARK: Closed

    private var tiles: some View {
        HStack(spacing: 10) {
            opener(.mode, climate.mode.name, "Mode", climate.mode.name, part: .mode) { Image(systemName: climate.mode.symbol).font(.system(size: 22)).contentTransition(.symbolEffect(.replace)) }
            opener(.fan, "Fan \(climate.fan == .medium ? "mid" : climate.fan.rawValue)", "Fan speed", climate.fan.rawValue, part: .fan) { Image(systemName: "wind").font(.system(size: 22)) }
            timerTile
            Button { climate.togglePower() } label: {
                tile(climate.isOn ? "Turn off" : "Turn on", part: .power) { Image(systemName: "power").font(.system(size: 22)) }
            }
            .glassEffectID("power", in: glass)
            .disabled(!climate.canControl)
        }
    }

    private func opener(_ tray: Tray, _ title: String, _ label: String, _ value: String, part: Climate.Part, @ViewBuilder icon: () -> some View) -> some View {
        Button { open = tray } label: { tile(title, part: part, icon: icon) }
            .glassEffectID(tray, in: glass)
            .disabled(!canAdjust)
            .accessibilityLabel(label).accessibilityValue(value)
    }
    private var canAdjust: Bool { climate.canControl && climate.isOn }

    private func tile(_ title: String, part: Climate.Part, @ViewBuilder icon: () -> some View) -> some View {
        stack(icon: icon) { Text(title).lineLimit(1).minimumScaleFactor(0.8) }
            .symbolEffect(.pulse, options: .repeating, isActive: climate.sending.contains(part))
            .opacity(part == .power ? (climate.canControl ? 1 : 0.35) : canAdjust ? 1 : 0.35)        // glass ignores opacity set outside it
            .frame(maxWidth: .infinity).frame(height: 78).contentShape(.rect(cornerRadius: 24))
            .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 24))
    }

    private func stack(@ViewBuilder icon: () -> some View, @ViewBuilder title: () -> some View) -> some View {
        VStack(spacing: 7) {
            icon().frame(height: 26)
            title().font(.system(size: 13, weight: .semibold, design: .rounded))
        }
    }

    /// Counts down to the second, with a ring that empties as it goes.
    private var timerTile: some View {
        let end = climate.now.offAt, length = max(climate.now.timerLength, 1)
        return Button { open = .timer } label: {
            TimelineView(.periodic(from: .now, by: 1)) { time in
                let left = max(end?.timeIntervalSince(time.date) ?? 0, 0)
                tile(end == nil ? "Timer" : Self.clock(left), part: .timer) {
                    if end == nil { Image(systemName: "timer").font(.system(size: 22)) } else {
                        Circle().stroke(.white.opacity(0.22), lineWidth: 2.5)
                            .overlay { Circle().trim(from: 0, to: left / length).stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90)) }
                            .frame(width: 22, height: 22)
                    }
                }
                .monospacedDigit()
            }
        }
        .glassEffectID(Tray.timer, in: glass)
        .disabled(!canAdjust)
        .accessibilityLabel("Off timer").accessibilityValue(end.map { "Turns off at \($0.formatted(date: .omitted, time: .shortened))" } ?? "Not set")
    }
    private static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Open

    private func tray(_ tray: Tray) -> some View {
        HStack(spacing: 2) {
            switch tray {
            case .mode:
                ForEach(Climate.Mode.allCases) { mode in
                    choice(mode.name, isChosen: climate.mode == mode) { climate.set(mode: mode) } icon: { Image(systemName: mode.symbol).font(.system(size: 22)) }
                }
            case .fan:
                ForEach(Climate.Fan.allCases) { fan in
                    choice(fan.rawValue.capitalized, isChosen: climate.fan == fan) { climate.set(fan: fan) } icon: {
                        if fan == .auto { Image(systemName: "wind").font(.system(size: 22)) } else { bars(fan) }
                    }
                }
            case .timer:
                if climate.now.offAt != nil {
                    choice("Cancel", isChosen: false) { climate.setTimer(minutes: 0) } icon: { Image(systemName: "xmark").font(.system(size: 18, weight: .medium)) }
                }
                ForEach([30, 60, 120, 240, 480], id: \.self) { minutes in
                    let hours = minutes / 60
                    choice(hours == 0 ? "min" : hours == 1 ? "hour" : "hours", isChosen: climate.now.offAt != nil && climate.now.timerLength == Double(minutes) * 60) { climate.setTimer(minutes: minutes) } icon: {
                        Text(hours == 0 ? "30" : "\(hours)").font(.system(size: 23, weight: .regular, design: .rounded))
                    }
                    .accessibilityLabel(hours == 0 ? "Turn off in 30 minutes" : "Turn off in \(hours) hour\(hours == 1 ? "" : "s")")
                }
            }
        }
        .padding(5).frame(height: 78)
        .glassEffect(.clear, in: .rect(cornerRadius: 24))
        .glassEffectID(tray, in: glass)
        .accessibilityAction(.escape) { open = nil }
    }

    private func choice(_ title: String, isChosen: Bool, pick: @escaping () -> Void, @ViewBuilder icon: () -> some View) -> some View {
        Button {
            pick()
            // Stay open just long enough to see the choice land.
            closing?.cancel()
            closing = Task { try? await Task.sleep(for: .seconds(0.4)); if !Task.isCancelled { open = nil } }
        } label: {
            stack(icon: icon) { Text(title).lineLimit(1).minimumScaleFactor(0.8) }
                .opacity(isChosen ? 1 : 0.75)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { if isChosen { RoundedRectangle(cornerRadius: 19, style: .continuous).fill(accent.opacity(0.34)).matchedGeometryEffect(id: "chosen", in: glass) } }
                .contentShape(.rect)
        }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func bars(_ fan: Climate.Fan) -> some View {
        let lit = [.low: 1, .medium: 2, .high: 3][fan] ?? 0
        return HStack(alignment: .bottom, spacing: 3.5) {
            ForEach(1...3, id: \.self) { i in Capsule().frame(width: 4, height: 5 + CGFloat(i) * 5).opacity(i <= lit ? 1 : 0.28) }
        }
    }
}

/// One tap sets everything. A second tap puts back what was there before.
struct Presets: View {
    @Environment(Climate.self) private var climate

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Climate.Preset.allCases) { preset in
                let isChosen = climate.now.preset == preset
                Button { climate.toggle(preset) } label: {
                    Label(preset.name, systemImage: preset.symbol).symbolVariant(isChosen ? .fill : .none)
                        .labelIconToTitleSpacing(6)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(isChosen ? 1 : 0.68))
                        .padding(.horizontal, 14).frame(height: 36)
                        .glassEffect(isChosen ? .clear.tint(climate.mode.accent(at: Double(climate.temperature)).opacity(0.35)) : .identity, in: .capsule)
                        .padding(.vertical, 4).contentShape(.rect)
                }
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
        .disabled(!climate.canControl).opacity(climate.canControl ? 1 : 0.4)
        .animation(.smooth, value: climate.now.preset)
        .animation(.smooth, value: climate.canControl)
        .sensoryFeedback(.impact(weight: .medium), trigger: climate.now.preset)
    }
}
