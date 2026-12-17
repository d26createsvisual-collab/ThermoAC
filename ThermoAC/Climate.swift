import Foundation
import Observation

/// What the AC has been asked to do, what it has confirmed, and the link that carries one to the other.
///
/// A change shows at once. If the AC doesn't answer, it goes back to the last confirmed setting.
@MainActor @Observable
final class Climate {
    static let range = 16...30

    enum Mode: String, CaseIterable, Identifiable {
        case cool, heat, auto, dry, fan
        var id: Self { self }
        var name: String { rawValue.capitalized }
        var symbol: String {
            switch self {
            case .cool: "snowflake"
            case .heat: "sun.max"
            case .auto: "arrow.trianglehead.2.clockwise"
            case .dry: "drop"
            case .fan: "fan"
            }
        }
    }

    enum Fan: String, CaseIterable, Identifiable {
        case auto, low, medium, high
        var id: Self { self }
        /// How fast the light moves inside the liquid.
        var strength: Double {
            switch self {
            case .auto: 0.45
            case .low: 0.2
            case .medium: 0.6
            case .high: 1
            }
        }
    }

    enum Preset: String, CaseIterable, Identifiable {
        case sleep, quickCool, eco
        var id: Self { self }
        var name: String { switch self { case .sleep: "Sleep"; case .quickCool: "Quick Cool"; case .eco: "Eco" } }
        var symbol: String { switch self { case .sleep: "moon"; case .quickCool: "bolt"; case .eco: "leaf" } }

        /// Sleep and Eco keep heating if that is what the AC was doing.
        func apply(to s: inout Settings) {
            s.isOn = true; s.preset = self
            if self == .quickCool || s.mode != .heat { s.mode = .cool }
            switch self {
            case .sleep: s.temperature = s.mode == .heat ? 19 : 25; s.fan = .low
            case .quickCool: s.temperature = 18; s.fan = .high
            case .eco: s.temperature = s.mode == .heat ? 20 : 26; s.fan = .auto
            }
        }
    }

    enum Link: Equatable { case connecting, connected, needsSetup, offline }
    enum Activity { case idle, cooling, heating, drying, blowing, holding }

    struct Settings: Equatable {
        var temperature = 24
        var isOn = true
        var mode = Mode.cool
        var fan = Fan.auto
        var offAt: Date?
        var timerLength: TimeInterval = 0
        var preset: Preset?

        mutating func setTimer(minutes: Int) {
            timerLength = Double(minutes) * 60
            offAt = minutes > 0 ? Date(timeIntervalSinceNow: timerLength) : nil
        }
        mutating func copy(_ parts: Set<Part>, from other: Settings) {
            for part in parts {
                switch part {
                case .temperature: temperature = other.temperature
                case .power: isOn = other.isOn
                case .mode: mode = other.mode
                case .fan: fan = other.fan
                case .timer: offAt = other.offAt; timerLength = other.timerLength
                case .preset: preset = other.preset
                }
            }
        }
    }
    enum Part { case temperature, power, mode, fan, timer, preset }
    private struct Missed { let asked: Settings; let parts: Set<Part> }

    private(set) var now = Settings()                  // what the screen shows
    private(set) var link = Link.connecting
    private(set) var room: Double?                     // the infrared box has no thermometer, so only the demo knows this
    private(set) var activity = Activity.idle
    private(set) var sending: Set<Part> = []           // on its way to the AC
    private(set) var failures = 0
    private(set) var address = UserDefaults.standard.string(forKey: "box") ?? ""
    private var unsent: Set<Part> = []                 // changed, waiting for the finger to settle
    private var missed: Missed?                        // the last change that didn't arrive

    var temperature: Int { now.temperature }
    var isOn: Bool { now.isOn }
    var mode: Mode { now.mode }
    var fan: Fan { now.fan }
    private(set) var isPaired = UserDefaults.standard.bool(forKey: "paired")     // the demo AC has been connected once
    var isDemo: Bool { address.isEmpty }
    var hasMissed: Bool { missed != nil }
    var isPending: Bool { !sending.isEmpty || !unsent.isEmpty }
    var canControl: Bool { link == .connected }
    var canSetTemperature: Bool { canControl && isOn && mode != .fan }

    @ObservationIgnored private var confirmed = Settings()
    @ObservationIgnored private var beforePreset = Settings()
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var session = 0        // replies from an earlier connection are ignored
    @ObservationIgnored private var silentPolls = 0
    private let simulated = SimulatedAC()

    init() { reconnect() }

    // MARK: Changes from the person

    func set(temperature value: Int) {
        let value = min(max(value, Self.range.lowerBound), Self.range.upperBound)
        guard value != temperature else { return }
        change([.temperature, .preset], after: .milliseconds(350)) { $0.temperature = value; $0.preset = nil }   // one command for a whole drag
    }
    func set(mode value: Mode) {
        guard value != mode else { return }
        change([.mode, .preset]) { $0.mode = value; $0.preset = nil }
    }
    func set(fan value: Fan) {
        guard value != fan else { return }
        change([.fan, .preset]) { $0.fan = value; $0.preset = nil }
    }
    func togglePower() {
        change([.power, .timer, .preset]) { $0.isOn.toggle(); $0.preset = nil; if !$0.isOn { $0.setTimer(minutes: 0) } }
    }
    func setTimer(minutes: Int) { change([.timer]) { $0.setTimer(minutes: minutes) } }

    /// A second tap puts back what was set before.
    func toggle(_ preset: Preset) {
        let wasSleeping = now.preset == .sleep, ends = now.preset == preset
        if now.preset == nil { beforePreset = now }
        let before = beforePreset
        var parts: Set<Part> = [.temperature, .power, .mode, .fan, .preset]
        if wasSleeping || preset == .sleep { parts.insert(.timer) }
        change(parts) { s in
            if wasSleeping {
                s.copy([.timer], from: before)
                if let end = s.offAt, end < .now { s.setTimer(minutes: 0) }
            }
            if ends { s.copy([.temperature, .mode, .fan], from: before); s.preset = nil }
            else {
                if s.preset != nil { s.mode = before.mode }
                preset.apply(to: &s)
                if preset == .sleep { s.setTimer(minutes: 480) }
            }
        }
    }

    func tryAgain() {
        guard let missed, canControl else { if link == .offline { reconnect() }; return }
        change(missed.parts) { $0.copy(missed.parts, from: missed.asked) }
    }

    // MARK: Sending

    private func change(_ parts: Set<Part>, after delay: Duration = .zero, _ edit: (inout Settings) -> Void) {
        guard canControl else { return }
        missed = nil
        edit(&now)
        unsent.formUnion(parts)
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(for: delay)
            while !Task.isCancelled, self?.sending.isEmpty == false { try? await Task.sleep(for: .milliseconds(40)) }
            if !Task.isCancelled { self?.sendNow() }
        }
    }

    private func sendNow() {
        let parts = unsent, asked = now, run = session
        unsent = []
        var same = confirmed
        same.copy(parts, from: asked)
        guard same != confirmed else { return }            // dragged away and back again
        sending = parts
        Task {
            let arrived = isDemo ? await simulated.receive() : await sendToBox(parts, asked)
            guard run == session else { return }
            sending = []
            if arrived { confirmed.copy(parts, from: asked) }
            else {
                now.copy(parts.subtracting(unsent), from: confirmed)
                missed = Missed(asked: asked, parts: parts)
                failures += 1
            }
        }
    }

    // MARK: Connection

    /// A newly connected AC starts at 24° and cooling.
    func pair() {
        isPaired = true
        UserDefaults.standard.set(true, forKey: "paired")
        demoSignal = .good
        reconnect()
        now = Settings(); confirmed = now
    }

    func reconnect() {
        session += 1; silentPolls = 0
        polling?.cancel(); waiting?.cancel()
        // Anything not confirmed is gone, so the screen doesn't claim it.
        unsent = []; sending = []; missed = nil; now = confirmed
        link = .connecting
        let isDemo = isDemo
        if !isDemo { room = nil; activity = .idle }
        polling = Task { [weak self] in
            if isDemo { try? await Task.sleep(for: .seconds(1.2)) }
            while !Task.isCancelled {
                if isDemo { self?.runDemo(0.5) } else { await self?.refresh() }
                try? await Task.sleep(for: .seconds(isDemo ? 0.5 : 2))
            }
        }
    }

    func connect(to text: String) {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "http://", with: "").trimmingCharacters(in: ["/"])
        guard !cleaned.isEmpty else { return }
        address = cleaned
        UserDefaults.standard.set(cleaned, forKey: "box")
        reconnect()
    }

    func disconnect() {
        UserDefaults.standard.removeObject(forKey: "box")
        address = ""
        reconnect()
    }

    // MARK: The demo

    var demoSignal: SimulatedAC.Signal {
        get { access(keyPath: \.demoSignal); return simulated.signal }
        set { withMutation(keyPath: \.demoSignal) { simulated.signal = newValue } }
    }

    private func runDemo(_ seconds: Double) {
        simulated.run(seconds, confirmed)
        if let end = confirmed.offAt, end <= .now {
            for path in [\Climate.now, \Climate.confirmed] { self[keyPath: path].isOn = false; self[keyPath: path].setTimer(minutes: 0); self[keyPath: path].preset = nil }
        }
        let next: Link = simulated.signal == .none ? .offline : .connected
        if next != link { link = next }
        guard next == .connected else { return }           // offline, the last reading stays
        let reading = (simulated.room * 2).rounded() / 2
        if reading != room { room = reading }
        if simulated.activity != activity { activity = simulated.activity }
    }

    // MARK: The infrared box

    private struct Reply: Decodable { let ready, power: Bool; let temp: Int; let mode, fan: String; let offIn: Int }

    private func request(_ path: String) -> URLRequest? {
        guard let url = URL(string: "http://\(address)/api/\(path)") else { return nil }
        return URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
    }

    private func sendToBox(_ parts: Set<Part>, _ s: Settings) async -> Bool {
        var values: [String: String] = [:]
        if parts.contains(.temperature) { values["temp"] = "\(s.temperature)" }
        if parts.contains(.power) { values["power"] = s.isOn ? "1" : "0" }
        if parts.contains(.mode) { values["mode"] = s.mode.rawValue }
        if parts.contains(.fan) { values["fan"] = s.fan.rawValue }
        if !values.isEmpty { guard await post("set", values) else { return false } }
        // The timer runs on the box, so it still fires when the phone is locked. Turning off clears it there.
        guard parts.contains(.timer), s.isOn else { return true }
        let minutes = s.offAt.map { max(1, Int(($0.timeIntervalSinceNow / 60).rounded())) } ?? 0
        return await post("timer", ["minutes": "\(minutes)"])
    }

    private func post(_ path: String, _ values: [String: String]) async -> Bool {
        guard var request = request(path) else { return false }
        request.httpMethod = "POST"
        request.setValue("1", forHTTPHeaderField: "X-Remote")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(values.map { "\($0)=\($1)" }.joined(separator: "&").utf8)
        let response = try? await URLSession.shared.data(for: request).1
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    private func refresh() async {
        guard unsent.isEmpty, sending.isEmpty else { return }
        let run = session
        var reply: Reply?
        if let request = request("state"), let data = try? await URLSession.shared.data(for: request).0 { reply = try? JSONDecoder().decode(Reply.self, from: data) }
        guard !Task.isCancelled, run == session else { return }
        guard let reply else {
            silentPolls += 1                               // one lost reply is normal on Wi-Fi
            if silentPolls > 1 || link == .connecting { link = .offline }
            return
        }
        silentPolls = 0
        let next: Link = reply.ready ? .connected : .needsSetup
        if next != link { link = next }
        guard reply.ready, unsent.isEmpty, sending.isEmpty else { return }   // never overwrite a change on its way out
        adopt(reply)
    }

    private func adopt(_ r: Reply) {
        var s = now
        s.temperature = r.temp; s.isOn = r.power
        s.mode = Mode(rawValue: r.mode) ?? .cool
        s.fan = Fan(rawValue: r.fan) ?? .auto
        if r.power, r.offIn > 0 {
            let end = Date(timeIntervalSinceNow: Double(r.offIn))
            if abs(end.timeIntervalSince(s.offAt ?? .distantPast)) > 3 { s.offAt = end; s.timerLength = max(s.timerLength, Double(r.offIn)) }
        } else { s.setTimer(minutes: 0) }
        // Someone used the old remote: the preset no longer describes what the AC is doing.
        if let preset = s.preset { var p = s; preset.apply(to: &p); if p != s { s.preset = nil } }
        confirmed = s
        if s != now { now = s }
    }
}
