import SwiftUI

/// At rest there is a faint row of marks with a few numbers. Touch the glass and all of them swell beside the liquid.
struct ScaleView: View {
    let tube: TubeLayout
    let isDragging: Bool
    @Environment(Liquid.self) private var liquid
    @Environment(Climate.self) private var climate

    var body: some View {
        let level = liquid.level
        ZStack {
            Canvas { context, size in
                for t in Climate.range {
                    let isLabelled = [16, 20, 25, 30].contains(t)
                    let x = mark(context, size, at: Double(t), swell: isLabelled ? 0.3 : 0)
                    if isLabelled { context.draw(Text("\(t)").font(.system(size: 13, design: .rounded)).foregroundStyle(.white), at: CGPoint(x: x - 14, y: tube.y(Double(t)))) }
                }
            }
            .opacity(isDragging ? 0 : climate.canSetTemperature ? 0.42 : 0.16)
            Canvas { context, size in
                for t in Climate.range {
                    let near = exp(-pow((Double(t) - level) / 1.2, 2))
                    let x = mark(context, size, at: Double(t), swell: near)
                    guard t.isMultiple(of: 2) else { continue }
                    context.draw(Text("\(t)").font(.system(size: 15 + 7 * near, weight: .regular, design: .rounded)).foregroundStyle(.white.opacity(0.6 + 0.4 * near)),
                                 at: CGPoint(x: x - 18 - 5 * near, y: tube.y(Double(t))))
                }
            }
            .opacity(isDragging ? 1 : 0)
        }
        .animation(isDragging ? .easeOut(duration: 0.18) : .easeInOut(duration: 0.7).delay(0.5), value: isDragging)
        .animation(.easeOut(duration: 0.4), value: climate.canSetTemperature)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Draws one mark and returns where it ends.
    @discardableResult
    private func mark(_ context: GraphicsContext, _ size: CGSize, at t: Double, swell: Double) -> CGFloat {
        let start = size.width / 2 - tube.radius - 14 - 3 * swell, end = start - 9 - 13 * swell, y = tube.y(t)
        var line = Path()
        line.move(to: CGPoint(x: start, y: y)); line.addLine(to: CGPoint(x: end, y: y))
        context.stroke(line, with: .color(.white.opacity(0.65 + 0.35 * swell)), style: StrokeStyle(lineWidth: 1.2 + 0.8 * swell, lineCap: .round))
        return end
    }
}

/// The room's temperature, on the other side of the glass from the scale. A fine line shows how far it still has to go.
struct RoomMark: View {
    let tube: TubeLayout
    @Environment(Liquid.self) private var liquid
    @Environment(Climate.self) private var climate

    var body: some View {
        if let room = climate.room {
            let x = tube.size.width / 2 + tube.radius + 14, y = tube.y(min(max(room, 16), 30.5))
            let isWorking = climate.canControl && [.cooling, .heating, .drying].contains(climate.activity)
            ZStack(alignment: .topLeading) {
                Gap(from: y, to: tube.y(min(max(liquid.level, 16), 30)), x: x + 1)
                    .opacity(isWorking ? 0.5 : 0)
                    .animation(.easeOut(duration: 0.4), value: isWorking)
                HStack(spacing: 9) {
                    Capsule().frame(width: 16, height: 2)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Room").font(.system(size: 13, weight: .medium, design: .rounded)).opacity(0.7)
                        Text(room.formatted(.number.precision(.fractionLength(0...1))) + "°")
                            .font(.system(size: 19, weight: .medium, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText(value: room))
                    }
                }
                .foregroundStyle(.white)
                .frame(height: 44)
                .offset(x: x, y: y - 22)
                .animation(.smooth(duration: 0.8), value: room)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .opacity(climate.canControl ? 0.9 : 0.35)
            .animation(.easeOut(duration: 0.4), value: climate.canControl)
            .allowsHitTesting(false)
            .accessibilityElement().accessibilityLabel("Room temperature").accessibilityValue("\(room.formatted()) degrees")
        }
    }
}

private struct Gap: View {
    let from, to, x: CGFloat
    var body: some View {
        Canvas { context, _ in
            guard abs(from - to) > 8 else { return }
            var line = Path()
            line.move(to: CGPoint(x: x, y: from)); line.addLine(to: CGPoint(x: x, y: to))
            context.stroke(line, with: .linearGradient(Gradient(colors: [.white, .white.opacity(0.1)]), startPoint: CGPoint(x: x, y: from), endPoint: CGPoint(x: x, y: to)),
                           style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
    }
}
