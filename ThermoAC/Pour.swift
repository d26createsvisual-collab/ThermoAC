import Observation
import SwiftUI

/// The story of connecting: the remote shrinks into your hand, you point it at the AC, and the AC's cool air fills it until it is full size again.
///
/// The AC here is simulated. Nothing is sent to a real one yet.
@MainActor @Observable
final class Pour {
    enum Stage { case ready, asking, waking, home }

    static let signals = 9                                    // how many the infrared box knows

    private(set) var stage = Stage.ready
    private(set) var signal = 1
    private(set) var ranOut = false
    private(set) var arrivals = 0
    private(set) var isClosing = false
    private(set) var isAiming = false
    private(set) var hasArrived = false                       // the AC is in place
    private(set) var isLocked = false                         // the beam is on the AC's sensor
    private(set) var ticks = 0                                // counts up while the signal goes through

    @ObservationIgnored var isHolding = false
    @ObservationIgnored var drag = CGSize.zero

    // The remote in your hand
    @ObservationIgnored private(set) var shift = CGPoint.zero
    @ObservationIgnored private(set) var angle = 0.0          // 0 is upright, positive leans right
    @ObservationIgnored private(set) var swell = 0.0          // grows a little while it fills
    @ObservationIgnored private(set) var lift = 1.0           // 0 while connecting, 1 where the remote has the tube
    @ObservationIgnored private var shiftSpeed = CGPoint.zero
    @ObservationIgnored private var angleSpeed = 0.0
    @ObservationIgnored private var glide = -0.45             // starts after the remote's controls have faded
    @ObservationIgnored private var age = 0.0

    // Its beam
    @ObservationIgnored private(set) var beam = 0.0           // how far it has shot out
    @ObservationIgnored private(set) var focus = 0.0          // narrow and bright once it is on the sensor
    @ObservationIgnored private(set) var charge = 0.0

    // The AC
    @ObservationIgnored private(set) var pulse = 9.0          // seconds since the signal got through
    @ObservationIgnored private(set) var power = 0.0
    @ObservationIgnored private(set) var flap = 0.0
    @ObservationIgnored private(set) var head = 0.0           // front of the stream, 0 at the AC, 1 at the liquid
    @ObservationIgnored private(set) var tail = 0.0           // and its end
    @ObservationIgnored private var clock = 0.0

    func answer(beeped: Bool) {
        guard stage == .asking else { return }
        if beeped { stage = .waking; clock = 0; return }
        ranOut = signal == Self.signals
        signal = ranOut ? 1 : signal + 1
        isHolding = false; drag = .zero
        stage = .ready
    }

    /// Backs out: the tube goes back up to the remote.
    func close() {
        guard !isClosing, stage == .ready || stage == .asking else { return }
        isHolding = false; isClosing = true; glide = 1 - lift
    }

    /// For VoiceOver, where pointing is awkward.
    func sendAtOnce() { if stage == .ready { arrive() } }

    private func arrive() {
        stage = .asking; arrivals += 1
        pulse = 0; charge = 0; ranOut = false
        isAiming = false; isLocked = false
    }

    func step(_ elapsed: Double, _ liquid: Liquid, _ size: CGSize) {
        let dt = min(elapsed, 1 / 15)
        func ease(_ value: inout Double, _ to: Double, _ rate: Double) { value += (to - value) * (1 - exp(-rate * dt)) }
        func smooth(_ x: Double) -> Double { let t = min(max(x, 0), 1); return t * t * (3 - 2 * t) }
        func part(_ from: Double, _ to: Double) -> Double { smooth((clock - from) / (to - from)) }
        pulse += dt; age += dt
        let layout = PourLayout(size: size, lift: 0)

        hold(dt, layout, calm: liquid.calm)

        if isClosing {
            ease(&beam, 0, 16); ease(&charge, 0, 10)
            glide = max(0, glide - dt / 0.6); lift = 1 - smooth(glide)
            if glide == 0, stage != .home { stage = .home }
            return
        }
        if stage == .ready, glide < 1 { glide = min(1, glide + dt / 0.95); lift = 1 - smooth(glide) }

        if glide >= 1, !hasArrived { hasArrived = true }

        switch stage {
        case .ready:
            liquid.isOn = false
            let aiming = isHolding && lift < 0.05
            let aimX = shift.x + tan(angle) * (layout.handY + shift.y - layout.eye.y)
            let onSensor = aiming && beam > 0.9 && abs(aimX - layout.eye.x) < 24
            if aiming != isAiming { isAiming = aiming }
            if onSensor != isLocked { isLocked = onSensor }
            if aiming { beam = min(1, beam + dt / 0.22) } else { ease(&beam, 0, 12) }
            ease(&focus, onSensor ? 1 : 0, 9)
            charge = min(1, max(0, charge + (onSensor ? dt / 1.05 : -dt * 1.6)))
            let tick = Int(charge * 7)
            if tick != ticks { ticks = tick }
            if charge >= 1 { arrive() }
        case .asking:
            ease(&beam, 0, 12); ease(&focus, 0, 6)
        case .waking:
            let before = clock
            clock += dt
            beam = 0
            power = part(0, 0.5); flap = part(0.35, 1.15)
            head = pow(min(max((clock - 0.95) / 0.6, 0), 1), 1.7)
            tail = pow(min(max((clock - 4.0) / 0.55, 0), 1), 1.7)
            if before < 1.5, clock >= 1.5 { shiftSpeed.y += liquid.calm ? 0 : 230 }       // the air lands, and the hand gives a little
            if clock > 1.5 { liquid.isOn = true; liquid.target = 13.6 + (24 - 13.6) * part(1.5, 4.3) }
            swell = part(1.6, 4.4)
            lift = part(4.5, 5.8)
            if clock > 5.85 { stage = .home }
        case .home:
            break
        }
    }

    /// The remote follows the finger on springs, and leans towards whatever it is pointed at.
    private func hold(_ dt: Double, _ layout: PourLayout, calm: Bool) {
        let held = isHolding && stage == .ready && !isClosing
        var place = CGPoint.zero, lean = 0.0
        if held {
            func stretch(_ x: Double, _ most: Double) -> Double { most * tanh(x / most) }
            place = CGPoint(x: stretch(drag.width * 0.5, 80), y: stretch(drag.height * 0.4, 46) - 12)
        }
        if stage == .ready {
            let rest = -0.30 + (calm || held ? 0 : sin(age * 1.5) * 0.045)
            let reach = layout.handY - layout.eye.y
            if held {
                var aim = tan(rest) * reach + drag.width * 2.1
                aim = min(max(aim, -layout.acHalf.width), layout.acHalf.width)
                let miss = aim - layout.eye.x
                if abs(miss) < 52 { aim = layout.eye.x + miss * 0.12 }                    // the sensor pulls it in
                lean = atan2(aim - shift.x, reach + shift.y)
            } else { lean = rest }
        }
        let count = max(1, Int((dt * 240).rounded(.up))), h = dt / Double(count)
        let stiff = held ? 260.0 : 120, damp = held ? 26.0 : 13
        for _ in 0..<count {
            shiftSpeed.x += ((place.x - shift.x) * stiff - shiftSpeed.x * damp) * h
            shiftSpeed.y += ((place.y - shift.y) * stiff - shiftSpeed.y * damp) * h
            shift.x += shiftSpeed.x * h; shift.y += shiftSpeed.y * h
            angleSpeed += ((lean - angle) * 190 - angleSpeed * (held ? 20 : 13)) * h
            angle += angleSpeed * h
        }
    }
}

/// Where everything is while connecting. Across, 0 is the middle of the screen.
struct PourLayout {
    let size: CGSize
    let lift: Double
    private var home: TubeLayout { TubeLayout(size: size) }

    static let small = 0.44                                    // the remote in your hand, against the one on the home screen
    var homeY: CGFloat { (home.top + home.bottom) / 2 }
    var homeLength: CGFloat { home.bottom - home.top }
    var handY: CGFloat { size.height * 0.595 }

    var acHalf: CGSize { CGSize(width: min(size.width / 2 - 36, 200), height: min(size.height * 0.063, 56)) }
    var acY: CGFloat { size.height * 0.238 - lift * (size.height * 0.238 + acHalf.height + 70) }
    /// The AC's sensor, in the middle of its face.
    var eye: CGPoint { CGPoint(x: 0, y: acY) }
    var slotY: CGFloat { acY + acHalf.height - 5 }

    func scale(swell: Double) -> Double { let s = Self.small + 0.14 * swell; return s + (1 - s) * lift }
    func place(_ shift: CGPoint, swell: Double) -> CGPoint {
        // It grows upwards, away from the words below it.
        let hand = handY + shift.y - homeLength * 0.5 * 0.14 * swell - 10 * swell
        return CGPoint(x: shift.x * (1 - lift), y: hand * (1 - lift) + homeY * lift)
    }
    /// The home screen's level, so it lands exactly where it will stay.
    func level(_ celsius: Double) -> CGFloat { home.y(celsius) }
}
