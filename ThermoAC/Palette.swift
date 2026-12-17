import SwiftUI
import simd

/// Each mode has its own light, and the temperature moves it. Cool runs the whole way from ice to red.
extension Climate.Mode {
    func light(at t: Double) -> SIMD3<Double> {
        func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ from: Double, _ to: Double) -> SIMD3<Double> {
            let x = min(max((t - from) / (to - from), 0), 1)
            return a + (b - a) * (x * x * (3 - 2 * x))
        }
        switch self {
        case .cool:
            let ice = mix([0.50, 0.86, 1.0], [0.08, 0.44, 1.0], 16, 19.5)
            let teal = mix(ice, [0.04, 0.74, 0.70], 19.5, 23.6)
            let gold = mix(teal, [0.95, 0.70, 0.20], 23.8, 25.6)
            let orange = mix(gold, [1.0, 0.36, 0.07], 25.6, 27.6)
            return mix(orange, [0.96, 0.11, 0.05], 27.6, 30)
        case .heat:
            let amber = mix([1.0, 0.70, 0.22], [1.0, 0.38, 0.07], 16, 24)
            return mix(amber, [0.96, 0.11, 0.05], 24, 30)
        case .auto: return mix([0.08, 0.62, 0.44], [0.24, 0.70, 0.34], 18, 29)
        case .dry: return mix([0.30, 0.34, 1.0], [0.56, 0.34, 0.96], 18, 29)
        case .fan: return [0.58, 0.68, 0.78]
        }
    }

    /// The same light, softened for symbols and fills.
    func accent(at t: Double) -> Color {
        let c = light(at: t) * 0.6 + SIMD3(repeating: 0.4)
        return Color(red: c.x, green: c.y, blue: c.z)
    }
}
