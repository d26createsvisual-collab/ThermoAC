import MetalKit
import SwiftUI

/// The home screen's own picture of the tube, drawn at any size and angle, with the AC, the beam and the stream around it.
/// Reusing that source means the glass here can never drift from the glass on the home screen.
private let pourShader = liquidShader
    .replacingOccurrences(
        of: "fragment float4 fs(V in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d<float> ice [[texture(0)]]) {",
        with: "static float4 tubeScene(V in, constant Uniforms &u, texture2d<float> ice, float2 at) {")
    .replacingOccurrences(of: "float2 p = in.p.xy / u.scale; p.x -= u.cx;\n  float2 screen", with: "float2 p = at;\n  float2 screen") + """

struct Story {
  float acY, acW, acH, power;
  float flap, streamTop, streamBottom, stream;
  float x, y, size, angle;              // the remote
  float homeY, homeLength, beam, focus;
  float eyeX, eyeY, charge, pulse;
};
static float box(float2 p, float2 b, float r) { float2 q = abs(p) - b + r; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r; }

fragment float4 pourFs(V in [[stage_in]], constant Uniforms &u [[buffer(0)]], constant Story &s [[buffer(1)]], texture2d<float> ice [[texture(0)]]) {
  float2 p = in.p.xy / u.scale; p.x -= u.cx;
  float2 hand = float2(s.x, s.y), up = float2(sin(s.angle), -cos(s.angle)), side = float2(cos(s.angle), sin(s.angle));
  float2 q = p - hand;
  float2 at = float2(dot(q, side), -dot(q, up)) / s.size + float2(0, s.homeY);
  float3 col = tubeScene(in, u, ice, at).rgb;

  float3 c = float3(u.red, u.green, u.blue), icy = float3(.50, .86, 1.0), cool = mix(icy, c, .55 * u.glow), bright = mix(cool, float3(1), .72);
  float3 light = float3(0);
  float2 a = p - float2(0, s.acY), eye = float2(s.eyeX, s.eyeY);
  float slotY = s.acY + s.acH - 2, mouth = hand.y - s.homeLength * .5 * s.size, level = hand.y + (u.levelY - s.homeY) * s.size;
  float here = smoothstep(-s.acH, s.acH * .4, s.acY);

  // The beam: light with dust in it, fanning out from the tip and drawing together once it is on the sensor.
  float2 tip = hand + up * (s.homeLength * .5 * s.size), b = p - tip;
  float along = dot(b, up), across = dot(b, side), reach = (tip.y - s.eyeY) / max(cos(s.angle), .3);
  float2 spot = tip + up * reach;
  float wide = mix(4 + max(along, 0.) * .155, 3 + max(along, 0.) * .030, s.focus);
  if (s.beam > .002) {
    float body = exp(-pow(across / wide, 2.)) * smoothstep(-2., 10., along) * smoothstep(reach * s.beam + 6, reach * s.beam - 40, along);
    float dust = .55 + .75 * fbm(float2(across / 26 + 3, along / 60 - u.time * .9));
    float beat = .72 + .5 * pow(.5 + .5 * sin(along / 15 - u.time * 26), 3.) * (.45 + s.focus);
    float3 ray = mix(icy, float3(1), .30 + .45 * s.focus);
    light += ray * body * dust * beat * mix(.62, 1.25, s.focus) * mix(1., .55, saturate(along / reach)) * saturate(s.beam * 1.4);
    light += mix(icy, float3(1), .7) * exp(-length(b) / 7) * 1.5 * s.beam + icy * exp(-length(b) / 34) * .35 * s.beam;
    light += icy * exp(-length(p - spot) / 80) * .20 * smoothstep(.7, 1., s.beam);                           // and on the wall behind
  }

  // Cool air pouring out of the AC, gathering into the mouth of the little remote.
  if (s.stream > .001 && p.y > slotY - 6) {
    float k = clamp((p.y - slotY) / (mouth + 14 - slotY), 0., 1.), w = mix(s.acW * .70, 9.5 * s.size / .58, 1 - pow(1 - k, 1.9));
    float cx = s.x * k, x = (p.x - cx) / w, ends = smoothstep(s.streamTop - 26, s.streamTop + 10, p.y) * smoothstep(s.streamBottom + 4, s.streamBottom - 34, p.y);
    float threads = fbm(float2(x * 3.4 + 9, p.y / 95 - u.time * 2.3)) * .7 + noise(float2(x * 9, p.y / 150 - u.time * 3.4)) * .5;
    float body = exp(-pow(abs(x), 2.6) * 1.5) * mix(.30, 1.25, k * k);
    light += (bright * body * smoothstep(.28, .95, threads) * 1.5 + cool * body * .55 + cool * exp(-abs(p.x - cx) / (w + 30)) * .18 * smoothstep(0., 90., p.y - slotY)) * ends * s.stream;
    float2 hit = p - float2(cx, min(s.streamBottom, level));
    light += bright * exp(-length(hit / float2(1.4, 1)) / 10) * 1.0 * s.stream * smoothstep(mouth + 8, mouth + 34, s.streamBottom);
  }

  // Light spilling into the room from the open flap.
  float2 spill = float2(max(abs(p.x) - s.acW * .78, 0.), p.y - slotY);
  if (spill.y > 0) light += cool * exp(-length(spill * float2(1.4, 1)) / 105) * .46 * smoothstep(.1, 1.5, spill.y / (spill.x + 8)) * s.flap * s.power * here;

  // The moment the signal gets through, the AC's outline echoes outwards.
  float2 half_ = float2(s.acW, s.acH); float round_ = s.acH * .62, dAC = box(a, half_, round_);
  light += float3(.40, .52, .62) * exp(-max(dAC, 0.) / 46) * .055 * here;                                       // lifts it off the wall
  for (int i = 0; i < 2; i++) {
    float t = s.pulse - float(i) * .16; if (t < 0) continue;
    float ring = t * 190;
    light += icy * exp(-pow((dAC - ring) / (2.6 + ring * .09), 2.)) * exp(-t * 2.3) * (i == 0 ? 1.1 : .6) * step(0., dAC);
  }

  col = 1 - (1 - col) * exp(-light * 1.5);

  // The AC itself: smoked glass, a sibling of the remote. Its insides only show where light falls.
  if (dAC < 2) {
    float yy = a.y / s.acH, on = s.power, body = smoothstep(.7, -.7, dAC) * here;
    float2 n = float2(box(a + float2(1, 0), half_, round_) - box(a - float2(1, 0), half_, round_),
                      box(a + float2(0, 1), half_, round_) - box(a - float2(0, 1), half_, round_)) * .5;
    float edge = smoothstep(-13., 0., dAC), within = smoothstep(-6., -9., dAC);
    float lit = smoothstep(.85, 1., s.beam) * exp(-pow(length((p - spot) * float2(1, 1.1)) / mix(66, 46, s.focus), 2.));
    float wave = exp(-s.pulse * 2.4) * exp(-pow((length(p - eye) - s.pulse * 420) / 26, 2.));

    float3 shell = mix(float3(.046, .052, .062), float3(.014, .016, .021), smoothstep(-1., .7, yy));
    shell += float3(.026, .032, .040) * smoothstep(-.1, -.9, yy + .22 * a.x / s.acW);                         // a soft reflection of the room

    // Behind the glass: fine metal fins above, and the long fan that moves the air below.
    float fin = smoothstep(.10, .42, abs(fract(a.x / 5.5) - .5)), pipes = .55 + .45 * cos((yy + .30) * 17);
    float3 coil = mix(float3(.26, .34, .40), float3(.62, .76, .84), pipes) * (.22 + .78 * fin) * smoothstep(.16, .06, yy);
    float fy = (yy - .50) / .36, round = sqrt(max(1 - fy * fy, 0.));
    float vane = smoothstep(.12, .48, abs(fract((a.x * .5 + fy * 7) / 10 + u.time * 2.4 * on) - .5));
    vane = mix(vane, .42, on * .92);                                                                         // spinning, the blades blur together
    float3 fan = mix(float3(.16, .24, .30), float3(.66, .84, .94), vane * round) * round;
    float3 inner = (coil + fan * step(abs(fy), 1.)) * within;
    shell += inner * mix(icy, float3(1), .35) * (lit * mix(.95, 1.2, s.focus) + wave * 1.1);
    shell += inner * mix(cool, icy, .4) * on * (.07 + .22 * smoothstep(-.1, .9, yy) * s.flap);
    shell += icy * lit * .11;

    // Awake, cold air turns over inside and sinks towards the outlet.
    float2 w = a / float2(96, 58) + float2(0, -u.time * .22);
    w += .55 * float2(noise(w * 1.7 + float2(0, u.time * .16)), noise(w * 1.7 + float2(5.2, -u.time * .12)));
    float mist = smoothstep(.22, .92, noise(w * 1.6) * .62 + noise(w * 3.3 + 4.1) * .38);
    shell += mix(cool, mix(icy, float3(1), .45), mist * .7) * (.16 + mist) * on * within * mix(.02, .40, smoothstep(-.8, 1., yy)) * mix(.4, 1., s.flap);

    // Glass on top, lit exactly like the remote: a bright rim, one long highlight and a faint one opposite.
    float3 shine = mix(float3(.75, .82, .88), mix(cool, float3(1), .62), on);
    float ends = smoothstep(s.acW - 12, s.acW - 58, abs(a.x));
    shell += shine * pow(edge, 3.) * (.17 + .34 * max(dot(n, normalize(float2(-.45, -.9))), 0.) + .12 * max(dot(n, normalize(float2(.6, .7))), 0.));
    shell += shine * exp(-pow((dAC + 8) / 1.0, 2.)) * .07;
    shell += shine * exp(-pow((a.y + s.acH * .72) / 1.5, 2.)) * ends * .30;
    shell += shine * exp(-pow((a.y - s.acH * .74) / 3.0, 2.)) * ends * .05;

    // The outlet: a slit along the bottom that fills with light.
    float gap = box(a - float2(0, s.acH - 4.5), float2(s.acW * .80, 1.0 + 1.5 * s.flap), 1.0 + 1.5 * s.flap), far = abs(a.x) / (s.acW * .80), open = s.flap * on;
    float3 slit = mix(float3(.006), mix(cool, bright, 1.1 - far) * (1.15 - .75 * far * far), open);
    shell = mix(shell, slit, smoothstep(.7, -.7, gap) * mix(smoothstep(1., .9, far), 1., open));
    shell += cool * (exp(-max(gap, 0.) / 5) * .55 + exp(-max(gap, 0.) / 18) * .28) * (1 - .6 * far * far) * open * smoothstep(1.25, .85, far);

    // The sensor sits in the middle, breathing while it waits. A ring closes around it as the signal goes through.
    float2 e = p - eye; float re = length(e), wait = .62 + .26 * sin(u.time * 2.6), live = max(wait, s.focus), gone = 1 - on;
    shell = mix(shell, float3(.006, .009, .012), smoothstep(10.6, 9.2, re) * gone * .9);
    shell += (mix(icy, float3(1), .3 + .5 * s.focus) * smoothstep(4.0, 2.4, re) * (.3 + live) + icy * exp(-re / 10) * .50 * live) * gone;
    float turn = atan2(e.x, -e.y) / 6.2832; turn = turn < 0 ? turn + 1 : turn;
    float arc = smoothstep(1.7, .6, abs(re - 19));
    shell += icy * arc * .18 * s.focus + mix(icy, float3(1), .6) * arc * step(turn, s.charge) * 1.2 * step(.002, s.charge);
    shell = mix(shell, shell * .35, exp(-pow(length(a / float2(46, 27)), 4.)) * on);                          // calm behind the temperature

    shell += icy * wave * .35 + icy * exp(-s.pulse * 3.0) * .28 * smoothstep(-30., 0., dAC);
    col = mix(col, shell, body);
  }

  // The blade that steers the air. It rests against the slit, then swings down out of the body.
  if (here > 0) {
    float2 f = a - float2(0, s.acH - 4.5 + 12.5 * s.flap);
    float blade = box(f, float2(s.acW * (.80 - .05 * s.flap), .9 + .5 * s.flap), .9 + .5 * s.flap), tips = smoothstep(s.acW * .80, s.acW * .52, abs(a.x));
    float3 metal = mix(float3(.065, .072, .084), mix(cool, bright, .6) * mix(.40, .95, tips), s.flap * s.power);
    col = mix(col, metal, smoothstep(.7, -.7, blade) * here * mix(tips, .35 + .6 * tips, s.flap));
  }
  return float4(col, 1);
}
"""

struct PourScene: UIViewRepresentable {
    let pour: Pour
    let liquid: Liquid

    func makeCoordinator() -> Renderer { Renderer(pour: pour, liquid: liquid) }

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
        private let pour: Pour, liquid: Liquid
        private var queue: MTLCommandQueue?
        private var pipeline: MTLRenderPipelineState?
        private var noFrost: MTLTexture?
        private var last = CACurrentMediaTime()
        private let began = CACurrentMediaTime()

        init(pour: Pour, liquid: Liquid) { self.pour = pour; self.liquid = liquid }

        func prepare(_ view: MTKView) {
            guard let device else { return }
            queue = device.makeCommandQueue()
            let blank = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            noFrost = device.makeTexture(descriptor: blank)
            noFrost?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8](repeating: 0, count: 4), bytesPerRow: 4)
            do {
                let library = try device.makeLibrary(source: pourShader, options: nil)
                let description = MTLRenderPipelineDescriptor()
                description.vertexFunction = library.makeFunction(name: "vs")
                description.fragmentFunction = library.makeFunction(name: "pourFs")
                description.colorAttachments[0].pixelFormat = view.colorPixelFormat
                pipeline = try device.makeRenderPipelineState(descriptor: description)
            } catch { assertionFailure("Shader failed: \(error)") }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let size = view.bounds.size, scale = min(view.traitCollection.displayScale, 2)
            guard size.width > 0 else { return }
            // Once the home screen is up, it moves the liquid itself.
            if pour.stage != .home { pour.step(now - last, liquid, size); liquid.step(now - last) }
            last = now
            let pixels = CGSize(width: size.width * scale, height: size.height * scale)
            if view.drawableSize != pixels { view.drawableSize = pixels }
            guard let pipeline, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let commands = queue?.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            let s = PourLayout(size: size, lift: pour.lift), tube = TubeLayout(size: size), level = s.level(liquid.level)
            let place = s.place(pour.shift, swell: pour.swell), grown = s.scale(swell: pour.swell), eye = s.eye
            var first = liquid.uniforms(size: size, scale: scale, time: (now - began).truncatingRemainder(dividingBy: 3600),
                                        levelY: level, top: tube.top, bottom: tube.bottom, radius: tube.radius)
            let slot = s.slotY, floor = place.y + (min(level, tube.bottom - 12) - s.homeY) * grown
            let story: [Double] = [
                s.acY, s.acHalf.width, s.acHalf.height, pour.power,
                pour.flap, slot + (floor - slot) * pour.tail, slot + (floor - slot) * pour.head, pour.head > 0 && pour.tail < 1 ? 1 : 0,
                place.x, place.y, grown, pour.angle * (1 - pour.lift),
                s.homeY, s.homeLength, pour.beam, pour.focus,
                eye.x, eye.y, pour.charge, pour.pulse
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
