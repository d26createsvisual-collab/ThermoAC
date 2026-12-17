/// Compiled when the app starts, so the project builds without Xcode's separate Metal toolchain.
let liquidShader = """
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
  float w, h, scale, time;
  float levelY, cx, top, bottom;
  float radius, tilt, ripple, ripplePhase;
  float glow, flow, press, frost;
  float heat, red, green, blue;
};
struct V { float4 p [[position]]; };
vertex V vs(uint i [[vertex_id]]) { float2 q = float2((i << 1) & 2, i & 2); V o; o.p = float4(q * 2 - 1, 0, 1); return o; }

static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static float noise(float2 p) {
  float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
  return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}
static float fbm(float2 p) { float v = 0, a = .5; for (int i = 0; i < 4; i++) { v += a * noise(p); p = float2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 7.1; a *= .5; } return v / .9375; }
static float capsule(float2 p, float top, float bottom, float r) { p.y -= clamp(p.y, min(top + r, bottom - r), bottom - r); return length(p) - r; }

// The room: a still, even glow, lit only by the liquid.
static float3 room(float2 p, constant Uniforms &u, float3 c) {
  float d = max(capsule(p, u.levelY, u.bottom, 22), 0.);
  float g = exp(-d / 150) * .48 + exp(-d / 46) * .31;
  return mix(c * c, c, .42) * g * (.94 + .16 * u.press);
}

// How much crystal shows at this spot once the frost has grown this far, plus the light on its edges.
static float3 crystal(texture2d<float> ice, float2 uv, float grown, float3 under) {
  constexpr sampler smp(filter::linear, address::clamp_to_edge);
  float2 px = 1.3 / float2(600, 1300); float4 f = ice.sample(smp, uv);
  float vis = smoothstep(0., .10, grown - (1 - f.r)) * step(.02, f.r);
  float gx = ice.sample(smp, uv + float2(px.x, 0)).g - ice.sample(smp, uv - float2(px.x, 0)).g;
  float gy = ice.sample(smp, uv + float2(0, px.y)).g - ice.sample(smp, uv - float2(0, px.y)).g;
  float3 c = mix(under, under * .6 + float3(.50, .74, .86) * .55, vis * f.g * .72);
  return c + float3(.75, .93, 1) * vis * max(dot(float2(gx, gy), float2(-.6, -.8)), 0.) * .85;
}

fragment float4 fs(V in [[stage_in]], constant Uniforms &u [[buffer(0)]], texture2d<float> ice [[texture(0)]]) {
  float2 p = in.p.xy / u.scale; p.x -= u.cx;
  float2 screen = in.p.xy / u.scale;
  p.x += sin(p.y / 13 - u.time * 5) * u.heat * .55 * smoothstep(u.bottom, u.top, p.y);     // hot air wobbles
  float3 c = float3(u.red, u.green, u.blue), lightC = mix(mix(c, float3(1), .80), float3(1, .80, .46), u.heat * .85);
  float3 grey = float3(.30, .34, .38);
  float3 col = room(p, u, c) * u.glow + grey * .035;

  float r = u.radius, ri = r - 8, hh = u.bottom - u.top;
  float d = capsule(p, u.top, u.bottom, r);
  float surface = u.levelY + u.tilt * p.x + u.ripple * sin(p.x / 8 + u.ripplePhase) * .55;

  if (d < 1.5) {
    float2 n = float2(capsule(p + float2(1, 0), u.top, u.bottom, r) - capsule(p - float2(1, 0), u.top, u.bottom, r),
                      capsule(p + float2(0, 1), u.top, u.bottom, r) - capsule(p - float2(0, 1), u.top, u.bottom, r)) * .5;
    float edge = smoothstep(-13., 0., d), yy = (p.y - u.top) / hh;
    float3 tube = mix(grey, c, u.glow);
    float3 g = room(p + n * edge * 46, u, c) * u.glow * .75 + tube * mix(.085, .25, u.glow);      // glass bends the room behind it

    float di = capsule(p, u.top + 8, u.bottom - 8, ri), x = p.x / ri, cyl = sqrt(max(1 - x * x, 0.));
    float inside = smoothstep(.6, -.6, di), below = smoothstep(-.7, .7, p.y - surface);
    g *= 1 - .20 * inside * (1 - below);

    // Streaks of light climbing through the liquid.
    float bend = fbm(float2(p.x / 17, p.y / 70 + u.flow)) - .5;
    float s1 = fbm(float2(p.x / 6.5 + bend * 5.0, p.y / 88 + u.flow * 1.2));
    float s2 = noise(float2(p.x / 3.2 + bend * 8.0, p.y / 120 + u.flow * 1.9));
    float streak = smoothstep(.36, .74, s1) * .85 + smoothstep(.62, .95, s2) * .45;
    float3 body = mix(c, float3(1, .42, .10), u.heat * .75);
    float3 liq = body * (.55 + .75 * cyl) + lightC * (streak * (.25 + 1.65 * cyl) + .34 * pow(cyl, 4.));
    liq *= mix(.42, 1., smoothstep(0., .6, cyl));
    float depth = p.y - surface;
    liq += lightC * .35 * exp(-max(depth, 0.) / 16) * cyl;

    // Bubbles, only when it is running hot.
    for (int k = 0; k < 3; k++) { float sz = 13 + float(k) * 6; float col_ = floor((p.x + float(k) * 4.3) / sz);
      float lane = hash(float2(col_, float(k) * 7 + 3)); float2 q = float2((p.x + float(k) * 4.3) / sz, (p.y + u.flow * (46 + lane * 74)) / sz + lane * 9);
      float rnd = hash(floor(q) + float(k) * 31), rad = .9 + fract(rnd * 57) * (1.3 + float(k) * .6);
      float b = length(fract(q) - float2(.5 + .22 * sin(u.time * 2.3 + rnd * 40), .3 + .4 * fract(rnd * 91))) * sz;
      float on = step(1 - u.heat * .13, rnd) * smoothstep(2., 14., depth);
      liq += lightC * on * (smoothstep(rad + .7, rad, b) * .35 + smoothstep(.9, 0., abs(b - rad)) * 1.1); }

    float3 inner = mix(g, liq * 1.06, below * inside);
    // The surface seen slightly from above.
    float sy = (p.y - (u.levelY + u.tilt * p.x)) / (ri * .17 + u.ripple * .35);
    float disc = smoothstep(1.08, .92, length(float2(x, sy))) * inside * u.glow;
    inner = mix(inner, mix(body, lightC, .60 + .25 * x) * 1.35, disc * .85);
    g = inner + c * exp(-max(di, 0.) / 5) * below * .40 * u.glow * (1 - inside);

    // Glass on top: a bright rim, one long highlight and a soft one opposite.
    float3 shine = mix(float3(.75, .82, .88), mix(c, float3(1), .62), u.glow);
    float ends = smoothstep(0., .05, yy) * smoothstep(1., .95, yy);
    g += shine * pow(edge, 3.) * (.20 + .26 * max(dot(n, normalize(float2(-.6, -.8))), 0.) + .10 * max(dot(n, normalize(float2(.7, .6))), 0.));
    g += shine * exp(-pow((p.x + r * .60) / 1.9, 2.)) * ends * .42;
    g += shine * exp(-pow((p.x - r * .66) / 3.6, 2.)) * ends * .10;

    if (u.frost > .004) {
      // Ferns creep in from both sides of the glass but stop short of the middle, so the level stays readable.
      float2 uv = float2(p.x < 0 ? (p.x + r) * 1.7 / u.w : 1 - (r - p.x) * 1.7 / u.w, .12 + yy * .76);
      float clear = 1 - .62 * exp(-pow(p.x / (r * .52), 2.));
      g = mix(g, g * .72 + float3(.50, .72, .82) * .24, u.frost * edge * .8);
      g = crystal(ice, uv, u.frost * .66 * clear, g);
    }
    col = mix(col, g, smoothstep(.8, -.8, d));
  }

  col *= mix(.55, 1., smoothstep(0., .16, screen.y / u.h)) * mix(.35, 1., smoothstep(1.02, .80, screen.y / u.h));
  col = 1 - exp(-col * 1.5);
  col += (hash(screen + fract(u.time)) - .5) / 128;
  return float4(col, 1);
}
"""
