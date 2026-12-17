import MetalKit
import SwiftUI

/// The home screen's own picture of the tube, with the old remote and the infrared box drawn around it.
/// Reusing that source means the glass here can never drift from the glass on the home screen.
private let handoverShader = liquidShader.replacingOccurrences(
    of: "fragment float4 fs(V in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d<float> ice [[texture(0)]]) {",
    with: "static float4 tubeScene(V in, constant Uniforms &u, texture2d<float> ice) {") + """

struct Story { float bodyY, bodyW, bodyH, bodyR, morph, displayY, boxY, press, light, waiting; };
static float box(float2 p, float2 b, float r) { float2 q = abs(p) - b + r; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r; }

fragment float4 handoverFs(V in [[stage_in]], constant Uniforms &u [[buffer(0)]], constant Story &s [[buffer(1)]], texture2d<float> ice [[texture(0)]]) {
  float3 col = tubeScene(in, u, ice).rgb, icy = float3(.50, .86, 1.0), light = float3(0);
  float2 p = in.p.xy / u.scale; p.x -= u.cx;
  float solid = 1 - smoothstep(.02, .34, s.morph);

  // The old remote: pale plastic under a soft light from the top left.
  float2 b = p - float2(0, s.bodyY);
  float dB = box(b, float2(s.bodyW, s.bodyH), s.bodyR), dT = capsule(p, u.top, u.bottom, u.radius);
  if (dB < 2 && solid > 0) {
    float yy = b.y / s.bodyH, edge = smoothstep(-30., 0., dB);
    float3 shell = float3(.76, .765, .755) * (1.0 - .22 * yy - .05 * b.x / s.bodyW);
    shell *= 1 - .24 * edge * edge;
    shell += .12 * smoothstep(-5., -1., dB) * smoothstep(.3, -1., yy + .25 * b.x / s.bodyW);
    shell += (hash(floor(in.p.xy)) - .5) * .012;
    shell *= 1 - .42 * exp(-max(dT, 0.) / 3.2);                                            // the + / - button sits in a groove
    shell *= 1 - .22 * exp(-pow((b.y - (s.bodyH - 46)) / .8, 2.)) * smoothstep(s.bodyW - 16, s.bodyW - 20, abs(b.x));

    float2 l = p - float2(0, s.displayY);
    float dL = box(l, float2(74, 41), 13);
    shell = mix(shell, float3(.10, .105, .11), smoothstep(4.2, 3.2, dL));
    float3 lcd = mix(float3(.40, .455, .42), float3(.62, .93, .97), s.light) * (1.04 - .12 * l.y / 41) * (1 - .30 * exp(-max(l.y + 41, 0.) / 7) * (1 - s.light));
    shell = mix(shell, lcd, smoothstep(.7, -.7, dL));
    shell += icy * exp(-max(dL, 0.) / 16) * .20 * s.light * step(0., dL);

    // The window the signal leaves from.
    float eye = box(b - float2(0, -s.bodyH + 3), float2(25, 5), 4);
    float3 eyeC = mix(float3(.09, .07, .10), icy * 1.3, exp(-s.press * 4.));
    shell = mix(shell, eyeC, smoothstep(.7, -.7, eye));
    col = mix(col, shell, smoothstep(.7, -.7, dB) * solid * smoothstep(-.7, .7, dT));
  }
  // Once the plastic has gone, its outline keeps growing until it meets the edge of the phone.
  float outline = smoothstep(.02, .20, s.morph) * (1 - smoothstep(.62, .95, s.morph));
  light += icy * (exp(-pow(dB / 1.5, 2.)) * .75 + exp(-abs(dB) / 16) * .16) * outline;

  // The infrared box, breathing while it listens.
  float2 a = p - float2(0, s.boxY);
  float dX = box(a, float2(21, 21), 9), gone = 1 - smoothstep(.0, .28, s.morph);
  float breath = fract(u.time / 2.4), reach = breath * 30;
  light += icy * exp(-pow((dX - reach) / 1.8, 2.)) * pow(1 - breath, 2.) * .42 * s.waiting * step(0., dX);

  // Three pulses from the remote to the box, then the box answers.
  float2 v = p - float2(0, s.bodyY - s.bodyH); float L = length(v), gap = s.bodyY - s.bodyH - s.boxY - 21;
  float cone = smoothstep(.62, .84, -v.y / max(L, .01)) * smoothstep(gap + 2, gap - 8, L);
  for (int k = 0; k < 3; k++) { float r = (s.press - float(k) * .11) * 165;
    if (r > 0) light += icy * exp(-pow((L - r) / 1.9, 2.)) * cone * 1.25; }
  float got = s.press - .40;
  if (got > 0) light += icy * (exp(-pow((dX - got * 84) / (2. + got * 9), 2.)) * exp(-got * 3.) * .9 + exp(-max(dX, 0.) / 20) * .30 * exp(-got * .8)) * step(0., dX) * gone;

  col = 1 - (1 - col) * exp(-light * 1.5);

  if (dX < 2) {
    float yy = a.y / 21, on = smoothstep(0., .12, got);
    float3 shell = float3(.135, .143, .155) * (1.15 - .42 * yy) + float3(.20, .23, .26) * smoothstep(-4., 0., dX) * smoothstep(.4, -1., yy) * .75;
    float led = length(a), idle = .30 + .25 * sin(u.time * 2.6);
    shell += icy * (smoothstep(3.6, 2.2, led) * mix(idle, 1.5, on) + exp(-led / 6) * mix(.10, .65, on));
    col = mix(col, shell, smoothstep(.7, -.7, dX) * gone);
  }
  return float4(col, 1);
}
"""

struct HandoverScene: UIViewRepresentable {
    let handover: Handover
    let liquid: Liquid

    func makeCoordinator() -> Renderer { Renderer(handover: handover, liquid: liquid) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 120
        view.autoResizeDrawable = false
        view.isUserInteractionEnabled = false
        view.backgroundColor = .black
        context.coordinator.prepare(view)
        return view
    }
    func updateUIView(_ view: MTKView, context: Context) {}

    @MainActor final class Renderer: NSObject, MTKViewDelegate {
        let device = MTLCreateSystemDefaultDevice()
        private let handover: Handover, liquid: Liquid
        private var queue: MTLCommandQueue?
        private var pipeline: MTLRenderPipelineState?
        private var noFrost: MTLTexture?
        private var last = CACurrentMediaTime()
        private let began = CACurrentMediaTime()

        init(handover: Handover, liquid: Liquid) { self.handover = handover; self.liquid = liquid }

        func prepare(_ view: MTKView) {
            guard let device else { return }
            queue = device.makeCommandQueue()
            let blank = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            noFrost = device.makeTexture(descriptor: blank)
            noFrost?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8](repeating: 0, count: 4), bytesPerRow: 4)
            do {
                let library = try device.makeLibrary(source: handoverShader, options: nil)
                let description = MTLRenderPipelineDescriptor()
                description.vertexFunction = library.makeFunction(name: "vs")
                description.fragmentFunction = library.makeFunction(name: "handoverFs")
                description.colorAttachments[0].pixelFormat = view.colorPixelFormat
                pipeline = try device.makeRenderPipelineState(descriptor: description)
            } catch { assertionFailure("Shader failed: \(error)") }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            // Once the home screen is up, it moves the liquid itself.
            if handover.stage != .home { handover.step(now - last, liquid); liquid.step(now - last) }
            last = now
            let size = view.bounds.size, scale = min(view.traitCollection.displayScale, 2)
            guard size.width > 0 else { return }
            let pixels = CGSize(width: size.width * scale, height: size.height * scale)
            if view.drawableSize != pixels { view.drawableSize = pixels }
            guard let pipeline, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let commands = queue?.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            let s = HandoverLayout(size: size, morph: handover.morph)
            var first = liquid.uniforms(size: size, scale: scale, time: (now - began).truncatingRemainder(dividingBy: 3600),
                                        levelY: s.y(liquid.level), top: s.tubeTop, bottom: s.tubeBottom, radius: s.tubeRadius)
            let story: [Double] = [
                s.bodyY, s.bodyHalf.width, s.bodyHalf.height, s.bodyRadius,
                handover.morph, s.displayY, s.boxY, handover.sincePress,
                handover.light, handover.stage == .listening ? 1 : 0
            ]
            var second = story.map(Float.init)
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&first, length: first.count * MemoryLayout<Float>.stride, index: 0)
            encoder.setFragmentBytes(&second, length: second.count * MemoryLayout<Float>.stride, index: 1)
            encoder.setFragmentTexture(noFrost, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            commands.present(drawable); commands.commit()
        }
    }
}
