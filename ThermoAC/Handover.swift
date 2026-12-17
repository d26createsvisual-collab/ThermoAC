import Observation
import SwiftUI

/// The story of connecting: the box hears one press of the old remote, and the remote turns into this app.
///
/// This is the concept only. A tap on the drawn remote stands in for a press on the real one.
@MainActor @Observable
final class Handover {
    enum Stage { case listening, heard, home }
    /// The remote's buttons, in the order the home screen shows them.
    enum Part: Int, CaseIterable { case mode, fan, timer, power }

    private(set) var stage = Stage.listening
    private(set) var pressed: Part?
    private(set) var learned = 0                    // how many parts have lit up so far
    private(set) var morph = 0.0                    // 0 the old remote, 1 the home screen
    private(set) var isSlow = false                 // nothing heard for a while
    private(set) var reachedBox = false

    @ObservationIgnored private(set) var sincePress = 99.0
    @ObservationIgnored private(set) var light = 0.0   // the remote's display waking up
    @ObservationIgnored private var waited = 0.0

    func hear(_ part: Part?) {
        guard stage == .listening else { return }
        pressed = part; sincePress = 0; isSlow = false
        stage = .heard
    }

    func step(_ elapsed: Double, _ liquid: Liquid) {
        let dt = min(elapsed, 1 / 15)
        switch stage {
        case .listening:
            liquid.isOn = false
            waited += dt
            if waited > 12, !isSlow { isSlow = true }
        case .heard:
            sincePress += dt
            func part(_ from: Double, _ to: Double) -> Double { let x = min(max((sincePress - from) / (to - from), 0), 1); return x * x * (3 - 2 * x) }
            light = part(0.4, 0.8)
            if sincePress > 0.4, !reachedBox { reachedBox = true }
            let count = min(max(Int((sincePress - 0.55) / 0.14), 0), Part.allCases.count + 1)
            if count != learned { learned = count }
            let next = min(max((sincePress - 1.75) / 1.5, 0), 1)
            if next != morph { morph = next }
            if sincePress > 2.85 { liquid.isOn = true; liquid.target = 13.6 + (24 - 13.6) * part(2.85, 4.1) }
            if sincePress > 4.3 { stage = .home }
        case .home:
            break
        }
    }
}

/// Where every part sits on the old remote, where it ends up on the home screen, and everywhere in between.
struct HandoverLayout {
    let size: CGSize
    let morph: Double

    private var home: TubeLayout { TubeLayout(size: size) }
    private var middle: CGFloat { size.width / 2 }
    private var remoteTop: CGFloat { size.height * 0.232 }
    private let remote = CGSize(width: 202, height: 388)

    static func ease(_ x: Double) -> Double { let t = min(max(x, 0), 1); return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
    private func mix(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * t }
    private var all: Double { Self.ease(morph) }

    // The body grows until it is the phone itself.
    var bodyY: CGFloat { mix(remoteTop + remote.height / 2, size.height / 2, all) }
    var bodyHalf: CGSize { CGSize(width: mix(remote.width / 2, middle, all), height: mix(remote.height / 2, size.height / 2, all)) }
    var bodyRadius: CGFloat { mix(38, 60, all) }
    var boxY: CGFloat { size.height * 0.145 }
    var displayY: CGFloat { remoteTop + 66 }

    // The + / - button stretches into the glass tube.
    var tubeTop: CGFloat { mix(remoteTop + 132, home.top, all) }
    var tubeBottom: CGFloat { mix(remoteTop + 304, home.bottom, all) }
    var tubeRadius: CGFloat { mix(27, home.radius, all) }
    func y(_ celsius: Double) -> CGFloat {
        let hottest = tubeTop + tubeRadius + 10, coldest = tubeBottom - tubeRadius - 12
        return coldest - CGFloat(celsius - 16) * (coldest - hottest) / 14 + 60 * (1 - all)
    }

    // The display's digits become the big number.
    var digits: CGPoint { CGPoint(x: middle, y: mix(displayY, home.bottom + 68, all)) }
    var digitScale: CGFloat { mix(0.53, 1, all) }

    /// The lower two buttons set off first, so nothing on its way down runs into them.
    func progress(_ part: Handover.Part) -> Double {
        let wait = switch part { case .fan: 0.0; case .timer: 0.04; case .mode: 0.2; case .power: 0.24 }
        return Self.ease((morph - wait) / 0.76)
    }
    func frame(_ part: Handover.Part) -> CGRect {
        let t = progress(part), i = CGFloat(part.rawValue)
        let left = part == .mode || part == .fan, upper = part == .mode || part == .power
        let from = CGPoint(x: middle + (left ? -60.5 : 60.5), y: remoteTop + (upper ? 170 : 266))
        let width = (size.width - 40 - 30) / 4
        let to = CGPoint(x: 20 + width / 2 + i * (width + 10), y: size.height - 44 - 39)
        let w = mix(49, width, t), h = mix(49, 78, t)
        let aside = (left ? -26 : 26) * (upper ? sin(.pi * min(all * 1.25, 1)) : 0)      // steps aside for the falling number
        return CGRect(x: mix(from.x, to.x, t) + aside - w / 2, y: mix(from.y, to.y, t) - h / 2, width: w, height: h)
    }
}
