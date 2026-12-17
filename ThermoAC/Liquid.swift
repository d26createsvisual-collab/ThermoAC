import CoreMotion
import Observation
import QuartzCore
import simd

/// The physics: a level on a spring, a surface that sloshes, and gravity from the phone itself.
@MainActor @Observable
final class Liquid {
    /// Temperature the liquid is showing right now. The scale follows it.
    private(set) var level = 15.0

    @ObservationIgnored var target = 24.0          // what the finger or the AC asks for
    @ObservationIgnored var isHeld = false
    @ObservationIgnored var isOn = true
    @ObservationIgnored var fan = 0.45
    @ObservationIgnored var calm = false
    @ObservationIgnored var mode = Climate.Mode.cool
    @ObservationIgnored var isLive = true           // false while the AC can't be reached: the colour drains away
    @ObservationIgnored var isDim = false           // a darker room for sleeping

    @ObservationIgnored private(set) var tilt = 0.0       // slope of the surface
    @ObservationIgnored private(set) var ripple = 0.0     // height of the waves
    @ObservationIgnored private(set) var ripplePhase = 0.0
    @ObservationIgnored private(set) var flow = 0.0       // travel of the streaks inside, faster with the fan
    @ObservationIgnored private(set) var glow = 0.0
    @ObservationIgnored private(set) var press = 0.0
    @ObservationIgnored private(set) var frost = 0.0
    @ObservationIgnored private(set) var heat = 0.0
    @ObservationIgnored private(set) var color = Climate.Mode.cool.light(at: 24)
    @ObservationIgnored private var tint = 24.0
    @ObservationIgnored private var position = 15.0
    @ObservationIgnored private var speed = 0.0
    @ObservationIgnored private var tiltSpeed = 0.0
    @ObservationIgnored private var fanNow = 0.45
    @ObservationIgnored private let motion = CMMotionManager()

    static let empty = 13.6                        // below the scale, where the tube looks drained

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates()
    }
    func stop() { motion.stopDeviceMotionUpdates() }

    func step(_ elapsed: Double) {
        // Small fixed steps keep the springs stable when a frame arrives late.
        let total = min(elapsed, 1 / 15), count = max(1, Int((total * 240).rounded(.up))), dt = total / Double(count)
        let goal = isOn ? target : Self.empty
        for _ in 0..<count {
            let stiffness = isHeld ? 900.0 : isOn ? 120 : 26
            let damping = isHeld ? 52.0 : isOn ? 13 : 9
            speed += ((goal - position) * stiffness - speed * damping) * dt
            position += speed * dt

            var rest = 0.0
            if let g = motion.deviceMotion?.gravity { rest = min(max(-g.x / max(abs(g.y), 0.35), -1.1), 1.1) }
            let stir = calm ? 0 : sin(ripplePhase * 0.7) * speed * 0.9
            tiltSpeed += ((rest - tilt) * 85 - tiltSpeed * 4.2 + stir) * dt
            tilt = min(max(tilt + tiltSpeed * dt, -1.2), 1.2)
            ripple += (min(abs(speed) * 0.35, 5) + 0.5 - ripple) * min(1, dt * (abs(speed) > 4 ? 14 : 2.2))
            ripplePhase += dt * (4 + min(abs(speed), 30) * 0.25)
        }
        func ease(_ value: inout Double, _ to: Double, _ rate: Double) { value += (to - value) * (1 - exp(-rate * total)) }
        ease(&glow, isOn ? (isDim ? 0.5 : 1) * (isLive ? 1 : 0.6) : 0, isOn ? 3.2 : 2.2)
        ease(&press, isHeld ? 1 : 0, 12)
        ease(&fanNow, fan, 3)
        if isOn { ease(&tint, min(max(target, 16), 30), 7) }
        let light = isLive ? mode.light(at: tint) : SIMD3(0.36, 0.40, 0.45)
        color += (light - color) * (1 - exp(-4 * total))
        ease(&frost, isOn && isLive && mode == .cool ? min(max((19.4 - tint) / 3.2, 0), 1) : 0, 1.1)
        let warmth = switch mode { case .heat: (tint - 17) / 11; case .cool: (tint - 26.2) / 3.4; default: 0.0 }
        ease(&heat, isOn && isLive ? min(max(warmth, 0), 1) : 0, 2)
        let pace = calm || !isLive ? 0.25 : 1
        flow += total * pace * (0.07 + fanNow * fanNow * 0.5 + heat * 0.45 + min(abs(speed), 20) * 0.05)
        if abs(level - position) > 0.002 { level = position }
    }

    /// The numbers behind one frame, in the order the shader's `Uniforms` expects them.
    func uniforms(size: CGSize, scale: CGFloat, time: Double, levelY: CGFloat, top: CGFloat, bottom: CGFloat, radius: CGFloat) -> [Float] {
        let values: [Double] = [
            size.width, size.height, scale, time,
            levelY, size.width / 2, top, bottom,
            radius, tilt, ripple, ripplePhase,
            glow, flow, press, frost,
            heat, color.x, color.y, color.z
        ]
        return values.map(Float.init)
    }
}
