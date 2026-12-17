import Foundation

/// Stands in for a real AC and the room it is in. It only acts on commands that reached it.
@MainActor
final class SimulatedAC {
    enum Signal: String, CaseIterable, Identifiable {
        case good, weak, none
        var id: Self { self }
    }

    var signal = Signal.good { didSet { missesNext = true } }
    private(set) var room = 28.5
    private(set) var activity = Climate.Activity.idle

    private var missesNext = true
    private static let outside = 30.0

    /// Carries one command. Returns whether the AC answered.
    func receive() async -> Bool {
        guard signal != .none else { try? await Task.sleep(for: .seconds(1.6)); return false }
        // A weak signal loses every other command, so a second try gets through.
        if signal == .weak {
            defer { missesNext.toggle() }
            if missesNext { try? await Task.sleep(for: .seconds(1.6)); return false }
        }
        try? await Task.sleep(for: .milliseconds(Int.random(in: 450...850)))
        return true
    }

    /// Moves the room along. A minute here stands for roughly an hour in a real room.
    func run(_ seconds: Double, _ s: Climate.Settings) {
        let power = switch s.fan { case .low: 0.6; case .auto, .medium: 1.0; case .high: 1.6 }
        let goal = Double(s.temperature), drift = (Self.outside - room) * 0.004
        var change = drift
        activity = .idle
        if s.isOn {
            switch s.mode {
            case .fan:
                activity = .blowing
            case .dry:
                activity = .drying
                if room > goal { change = -0.03 }
            case .cool, .heat, .auto:
                // Like a real one, it rests at the target and starts again once the room has drifted away.
                let slack = resting ? 0.6 : 0.05
                if s.mode != .heat, room > goal + slack { change = -0.09 * power; activity = .cooling; resting = false }
                else if s.mode != .cool, room < goal - slack { change = 0.09 * power; activity = .heating; resting = false }
                else { resting = true; activity = .holding }
            }
        }
        room = min(max(room + change * seconds, 15), 32)
    }
    private var resting = false
}
