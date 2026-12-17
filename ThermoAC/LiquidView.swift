import MetalKit
import SwiftUI

/// Where the tube sits on screen. The shader, the scale and the drag all share this.
struct TubeLayout: Equatable {
    let size: CGSize
    var radius: CGFloat { 33 }
    var top: CGFloat { size.height * 0.125 }
    var bottom: CGFloat { min(size.height * 0.635, size.height - 319) }     // short phones keep room for the controls
    private var hottest: CGFloat { top + radius + 10 }
    private var coldest: CGFloat { bottom - radius - 12 }
    var pointsPerDegree: CGFloat { (coldest - hottest) / 14 }
    func y(_ celsius: Double) -> CGFloat { coldest - CGFloat(celsius - 16) * pointsPerDegree }
}

struct LiquidView: UIViewRepresentable {
    let liquid: Liquid

    func makeCoordinator() -> Renderer { Renderer(liquid: liquid) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 120
        view.autoResizeDrawable = false                // two pixels per point is plenty for soft light
        view.isUserInteractionEnabled = false
        view.backgroundColor = .black
        context.coordinator.prepare(view)
        return view
    }
    func updateUIView(_ view: MTKView, context: Context) {}

    @MainActor final class Renderer: NSObject, MTKViewDelegate {
        let device = MTLCreateSystemDefaultDevice()
        private let liquid: Liquid
        private var queue: MTLCommandQueue?
        private var pipeline: MTLRenderPipelineState?
        private var frost: MTLTexture?
        private var last = CACurrentMediaTime()
        private let began = CACurrentMediaTime()

        init(liquid: Liquid) { self.liquid = liquid }

        func prepare(_ view: MTKView) {
            guard let device else { return }
            queue = device.makeCommandQueue()
            let blank = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            frost = device.makeTexture(descriptor: blank)
            frost?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8](repeating: 0, count: 4), bytesPerRow: 4)
            Task { [weak self] in if let grown = await FrostTexture.make(device) { self?.frost = grown } }
            do {
                let library = try device.makeLibrary(source: liquidShader, options: nil)
                let description = MTLRenderPipelineDescriptor()
                description.vertexFunction = library.makeFunction(name: "vs")
                description.fragmentFunction = library.makeFunction(name: "fs")
                description.colorAttachments[0].pixelFormat = view.colorPixelFormat
                pipeline = try device.makeRenderPipelineState(descriptor: description)
            } catch { assertionFailure("Shader failed: \(error)") }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            liquid.step(now - last); last = now
            let size = view.bounds.size, scale = min(view.traitCollection.displayScale, 2)
            guard size.width > 0 else { return }
            let pixels = CGSize(width: size.width * scale, height: size.height * scale)
            if view.drawableSize != pixels { view.drawableSize = pixels }
            guard let pipeline, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let commands = queue?.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            let tube = TubeLayout(size: size)
            var uniforms = liquid.uniforms(size: size, scale: scale, time: (now - began).truncatingRemainder(dividingBy: 3600),
                                           levelY: tube.y(liquid.level), top: tube.top, bottom: tube.bottom, radius: tube.radius)
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&uniforms, length: uniforms.count * MemoryLayout<Float>.stride, index: 0)
            encoder.setFragmentTexture(frost, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            commands.present(drawable); commands.commit()
        }
    }
}
