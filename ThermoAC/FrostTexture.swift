import CoreGraphics
import MetalKit

/// Frost ferns grown in from the edges. Red holds when each crystal appears, green how tall it is,
/// so the shader can make the frost grow and melt by moving one number.
enum FrostTexture {
    static let width = 600, height = 1300

    static func pixels() -> [UInt8] {
        var data = [UInt8](repeating: 0, count: width * height * 4)
        var seed: UInt64 = 41
        func random() -> Double { seed = (seed &* 16807) % 2_147_483_647; return Double(seed) / 2_147_483_647 }
        let w = Double(width), h = Double(height)
        data.withUnsafeMutableBytes { raw in
            guard let g = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            g.setFillColor(red: 0, green: 0, blue: 0, alpha: 1); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            g.setBlendMode(.lighten); g.setLineCap(.round)
            func stroke(_ a: CGPoint, _ b: CGPoint, born: Double, tall: Double, width: Double) {
                g.setStrokeColor(red: min(max(1 - born, 0.03), 1), green: tall, blue: 0, alpha: 1)
                g.setLineWidth(width); g.move(to: a); g.addLine(to: b); g.strokePath()
            }
            func move(_ p: CGPoint, _ angle: Double, _ length: Double) -> CGPoint { CGPoint(x: p.x + cos(angle) * length, y: p.y + sin(angle) * length) }

            let count = Int((w + h) * 2 / 40)
            for i in 0..<count {
                var d = (Double(i) + random() * 0.9) / Double(count) * 2 * (w + h)
                var p: CGPoint, angle: Double
                if d < w { p = CGPoint(x: d, y: -4); angle = .pi / 2 }
                else if d < w + h { d -= w; p = CGPoint(x: w + 4, y: d); angle = .pi }
                else if d < 2 * w + h { d -= w + h; p = CGPoint(x: d, y: h + 4); angle = -.pi / 2 }
                else { d -= 2 * w + h; p = CGPoint(x: -4, y: d); angle = 0 }
                angle += (random() - 0.5) * 1.5
                let steps = 14 + Int(pow(random(), 1.7) * 34), bend = (random() - 0.5) * 0.055, start = random() * 0.3, side = 0.95 + random() * 0.2
                for k in 0..<steps {
                    let t = Double(k) / Double(steps), born = start + Double(k) / 48 * 0.66
                    angle += bend + (random() - 0.5) * 0.05
                    let next = move(p, angle, 7.5)
                    stroke(p, next, born: born, tall: 0.95, width: 2.4 * (1 - t) + 0.8)
                    let reach = (1 - t * 0.8) * (40 + random() * 40) * min(1, Double(k) / 5 + 0.25)
                    for s in [-1.0, 1] {
                        var b = next; let ba = angle + s * side
                        for j in 0..<6 {
                            let jj = Double(j), l = reach / 6, nb = move(b, ba, l), when = born + 0.02 + jj * 0.03
                            stroke(b, nb, born: when, tall: 0.8 - jj * 0.08, width: 1.6 - jj * 0.17)
                            for z in [-1.0, 1] { stroke(nb, move(nb, ba + z * 0.95, l * (1 - jj / 7) * 1.15), born: when + 0.03, tall: 0.55, width: 0.9) }
                            b = nb
                        }
                    }
                    p = next
                }
            }
        }
        return data
    }

    @MainActor static func make(_ device: MTLDevice) async -> MTLTexture? {
        let data = await Task.detached(priority: .userInitiated) { pixels() }.value
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        d.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: d) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
        return texture
    }
}
