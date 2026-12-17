// Converted from Shader.swift and PourScene.swift, so the glass here matches the app.
const tube = `#version 300 es
precision highp float;
precision highp sampler2D;
struct Uniforms {
  float w, h, scale, time;
  float levelY, cx, top, bottom;
  float radius, tilt, ripple, ripplePhase;
  float glow, flow, press, frost;
  float heat, red, green, blue;
};
uniform Uniforms u;
uniform sampler2D ice;
out vec4 color;
float sq(float x) { return x * x; }
float sat(float x) { return clamp(x, 0., 1.); }
float ramp(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0., 1.); return t * t * (3. - 2. * t); }
vec2 place() { return vec2(gl_FragCoord.x, u.h * u.scale - gl_FragCoord.y) / u.scale; }
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x), mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0., a = .5; for (int i = 0; i < 4; i++) { v += a * noise(p); p = vec2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 7.1; a *= .5; } return v / .9375; }
float capsule(vec2 p, float top, float bottom, float r) { p.y -= clamp(p.y, min(top + r, bottom - r), bottom - r); return length(p) - r; }

// The room: a still, even glow, lit only by the liquid.
vec3 room(vec2 p, vec3 c) {
  float d = max(capsule(p, u.levelY, u.bottom, 22.), 0.);
  float g = exp(-d / 150.) * .48 + exp(-d / 46.) * .31;
  return mix(c * c, c, .42) * g * (.94 + .16 * u.press);
}

// How much crystal shows at this spot once the frost has grown this far, plus the light on its edges.
vec3 crystal(vec2 uv, float grown, vec3 under) {
  vec2 px = 1.3 / vec2(600., 1300.); vec4 f = texture(ice, uv);
  float vis = ramp(0., .10, grown - (1. - f.r)) * step(.02, f.r);
  float gx = texture(ice, uv + vec2(px.x, 0.)).g - texture(ice, uv - vec2(px.x, 0.)).g;
  float gy = texture(ice, uv + vec2(0., px.y)).g - texture(ice, uv - vec2(0., px.y)).g;
  vec3 c = mix(under, under * .6 + vec3(.50, .74, .86) * .55, vis * f.g * .72);
  return c + vec3(.75, .93, 1.) * vis * max(dot(vec2(gx, gy), vec2(-.6, -.8)), 0.) * .85;
}

vec4 tubeScene(vec2 at, vec2 screen) {
  vec2 p = at;
  p.x += sin(p.y / 13. - u.time * 5.) * u.heat * .55 * ramp(u.bottom, u.top, p.y);     // hot air wobbles
  vec3 c = vec3(u.red, u.green, u.blue), lightC = mix(mix(c, vec3(1.), .80), vec3(1., .80, .46), u.heat * .85);
  vec3 grey = vec3(.30, .34, .38);
  vec3 col = room(p, c) * u.glow + grey * .035;

  float r = u.radius, ri = r - 8., hh = u.bottom - u.top;
  float d = capsule(p, u.top, u.bottom, r);
  float surface = u.levelY + u.tilt * p.x + u.ripple * sin(p.x / 8. + u.ripplePhase) * .55;

  if (d < 1.5) {
    vec2 n = vec2(capsule(p + vec2(1., 0.), u.top, u.bottom, r) - capsule(p - vec2(1., 0.), u.top, u.bottom, r),
                      capsule(p + vec2(0., 1.), u.top, u.bottom, r) - capsule(p - vec2(0., 1.), u.top, u.bottom, r)) * .5;
    float edge = ramp(-13., 0., d), yy = (p.y - u.top) / hh;
    vec3 tube = mix(grey, c, u.glow);
    vec3 g = room(p + n * edge * 46., c) * u.glow * .75 + tube * mix(.085, .25, u.glow);      // glass bends the room behind it

    float di = capsule(p, u.top + 8., u.bottom - 8., ri), x = p.x / ri, cyl = sqrt(max(1. - x * x, 0.));
    float inside = ramp(.6, -.6, di), below = ramp(-.7, .7, p.y - surface);
    g *= 1. - .20 * inside * (1. - below);

    // Streaks of light climbing through the liquid.
    float bend = fbm(vec2(p.x / 17., p.y / 70. + u.flow)) - .5;
    float s1 = fbm(vec2(p.x / 6.5 + bend * 5.0, p.y / 88. + u.flow * 1.2));
    float s2 = noise(vec2(p.x / 3.2 + bend * 8.0, p.y / 120. + u.flow * 1.9));
    float streak = ramp(.36, .74, s1) * .85 + ramp(.62, .95, s2) * .45;
    vec3 body = mix(c, vec3(1., .42, .10), u.heat * .75);
    vec3 liq = body * (.55 + .75 * cyl) + lightC * (streak * (.25 + 1.65 * cyl) + .34 * pow(cyl, 4.));
    liq *= mix(.42, 1., ramp(0., .6, cyl));
    float depth = p.y - surface;
    liq += lightC * .35 * exp(-max(depth, 0.) / 16.) * cyl;

    // Bubbles, only when it is running hot.
    for (int k = 0; k < 3; k++) { float sz = 13. + float(k) * 6.; float col_ = floor((p.x + float(k) * 4.3) / sz);
      float lane = hash(vec2(col_, float(k) * 7. + 3.)); vec2 q = vec2((p.x + float(k) * 4.3) / sz, (p.y + u.flow * (46. + lane * 74.)) / sz + lane * 9.);
      float rnd = hash(floor(q) + float(k) * 31.), rad = .9 + fract(rnd * 57.) * (1.3 + float(k) * .6);
      float b = length(fract(q) - vec2(.5 + .22 * sin(u.time * 2.3 + rnd * 40.), .3 + .4 * fract(rnd * 91.))) * sz;
      float on = step(1. - u.heat * .13, rnd) * ramp(2., 14., depth);
      liq += lightC * on * (ramp(rad + .7, rad, b) * .35 + ramp(.9, 0., abs(b - rad)) * 1.1); }

    vec3 inner = mix(g, liq * 1.06, below * inside);
    // The surface seen slightly from above.
    float sy = (p.y - (u.levelY + u.tilt * p.x)) / (ri * .17 + u.ripple * .35);
    float disc = ramp(1.08, .92, length(vec2(x, sy))) * inside * u.glow;
    inner = mix(inner, mix(body, lightC, .60 + .25 * x) * 1.35, disc * .85);
    g = inner + c * exp(-max(di, 0.) / 5.) * below * .40 * u.glow * (1. - inside);

    // Glass on top: a bright rim, one long highlight and a soft one opposite.
    vec3 shine = mix(vec3(.75, .82, .88), mix(c, vec3(1.), .62), u.glow);
    float ends = ramp(0., .05, yy) * ramp(1., .95, yy);
    g += shine * pow(edge, 3.) * (.20 + .26 * max(dot(n, normalize(vec2(-.6, -.8))), 0.) + .10 * max(dot(n, normalize(vec2(.7, .6))), 0.));
    g += shine * exp(-sq((p.x + r * .60) / 1.9)) * ends * .42;
    g += shine * exp(-sq((p.x - r * .66) / 3.6)) * ends * .10;

    if (u.frost > .004) {
      // Ferns creep in from both sides of the glass but stop short of the middle, so the level stays readable.
      vec2 uv = vec2(p.x < 0. ? (p.x + r) * 1.7 / u.w : 1. - (r - p.x) * 1.7 / u.w, .12 + yy * .76);
      float clear = 1. - .62 * exp(-sq(p.x / (r * .52)));
      g = mix(g, g * .72 + vec3(.50, .72, .82) * .24, u.frost * edge * .8);
      g = crystal(uv, u.frost * .66 * clear, g);
    }
    col = mix(col, g, ramp(.8, -.8, d));
  }

  col *= mix(.55, 1., ramp(0., .16, screen.y / u.h)) * mix(.35, 1., ramp(1.02, .80, screen.y / u.h));
  col = 1. - exp(-col * 1.5);
  col += (hash(screen + fract(u.time)) - .5) / 128.;
  return vec4(col, 1.);
}
`;

export const vertex = `#version 300 es
in vec2 q;
void main() { gl_Position = vec4(q, 0., 1.); }`;
export const homeShader = tube + `
void main() { vec2 p = place(); color = tubeScene(p - vec2(u.cx, 0.), p); }`;
export const pourShader = tube + `
struct Story {
  float acY, acW, acH, power;
  float flap, streamTop, streamBottom, stream;
  float x, y, size, angle;              // the remote
  float homeY, homeLength, beam, focus;
  float eyeX, eyeY, charge, pulse;
};
uniform Story s;
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r; }

void main() {
  vec2 screen = place(), p = screen; p.x -= u.cx;
  vec2 hand = vec2(s.x, s.y), up = vec2(sin(s.angle), -cos(s.angle)), side = vec2(cos(s.angle), sin(s.angle));
  vec2 q = p - hand;
  vec2 at = vec2(dot(q, side), -dot(q, up)) / s.size + vec2(0., s.homeY);
  vec3 col = tubeScene(at, screen).rgb;

  vec3 c = vec3(u.red, u.green, u.blue), icy = vec3(.50, .86, 1.0), cool = mix(icy, c, .55 * u.glow), bright = mix(cool, vec3(1.), .72);
  vec3 light = vec3(0.);
  vec2 a = p - vec2(0., s.acY), eye = vec2(s.eyeX, s.eyeY);
  float slotY = s.acY + s.acH - 2., mouth = hand.y - s.homeLength * .5 * s.size, level = hand.y + (u.levelY - s.homeY) * s.size;
  float here = ramp(-s.acH, s.acH * .4, s.acY);

  // The beam: light with dust in it, fanning out from the tip and drawing together once it is on the sensor.
  vec2 tip = hand + up * (s.homeLength * .5 * s.size), b = p - tip;
  float along = dot(b, up), across = dot(b, side), reach = (tip.y - s.eyeY) / max(cos(s.angle), .3);
  vec2 spot = tip + up * reach;
  float wide = mix(4. + max(along, 0.) * .155, 3. + max(along, 0.) * .030, s.focus);
  if (s.beam > .002) {
    float body = exp(-sq(across / wide)) * ramp(-2., 10., along) * ramp(reach * s.beam + 6., reach * s.beam - 40., along);
    float dust = .55; if (body > .002) dust += .75 * fbm(vec2(across / 26. + 3., along / 60. - u.time * .9));
    float beat = .72 + .5 * pow(.5 + .5 * sin(along / 15. - u.time * 26.), 3.) * (.45 + s.focus);
    vec3 ray = mix(icy, vec3(1.), .30 + .45 * s.focus);
    light += ray * body * dust * beat * mix(.62, 1.25, s.focus) * mix(1., .55, sat(along / reach)) * sat(s.beam * 1.4);
    light += mix(icy, vec3(1.), .7) * exp(-length(b) / 7.) * 1.5 * s.beam + icy * exp(-length(b) / 34.) * .35 * s.beam;
    light += icy * exp(-length(p - spot) / 80.) * .20 * ramp(.7, 1., s.beam);                           // and on the wall behind
  }

  // Cool air pouring out of the AC, gathering into the mouth of the little remote.
  if (s.stream > .001 && p.y > slotY - 6.) {
    float k = clamp((p.y - slotY) / (mouth + 14. - slotY), 0., 1.), w = mix(s.acW * .70, 9.5 * s.size / .58, 1. - pow(1. - k, 1.9));
    float cx = s.x * k, x = (p.x - cx) / w, ends = ramp(s.streamTop - 26., s.streamTop + 10., p.y) * ramp(s.streamBottom + 4., s.streamBottom - 34., p.y);
    float threads = 0.; if (abs(x) < 2.4) threads = fbm(vec2(x * 3.4 + 9., p.y / 95. - u.time * 2.3)) * .7 + noise(vec2(x * 9., p.y / 150. - u.time * 3.4)) * .5;
    float body = exp(-pow(abs(x), 2.6) * 1.5) * mix(.30, 1.25, k * k);
    light += (bright * body * ramp(.28, .95, threads) * 1.5 + cool * body * .55 + cool * exp(-abs(p.x - cx) / (w + 30.)) * .18 * ramp(0., 90., p.y - slotY)) * ends * s.stream;
    vec2 hit = p - vec2(cx, min(s.streamBottom, level));
    light += bright * exp(-length(hit / vec2(1.4, 1.)) / 10.) * 1.0 * s.stream * ramp(mouth + 8., mouth + 34., s.streamBottom);
  }

  // Light spilling into the room from the open flap.
  vec2 spill = vec2(max(abs(p.x) - s.acW * .78, 0.), p.y - slotY);
  if (spill.y > 0.) light += cool * exp(-length(spill * vec2(1.4, 1.)) / 105.) * .46 * ramp(.1, 1.5, spill.y / (spill.x + 8.)) * s.flap * s.power * here;

  // The moment the signal gets through, the AC's outline echoes outwards.
  vec2 half_ = vec2(s.acW, s.acH); float round_ = s.acH * .62, dAC = box(a, half_, round_);
  light += vec3(.40, .52, .62) * exp(-max(dAC, 0.) / 46.) * .055 * here;                                       // lifts it off the wall
  for (int i = 0; i < 2; i++) {
    float t = s.pulse - float(i) * .16; if (t < 0.) continue;
    float ring = t * 190.;
    light += icy * exp(-sq((dAC - ring) / (2.6 + ring * .09))) * exp(-t * 2.3) * (i == 0 ? 1.1 : .6) * step(0., dAC);
  }

  col = 1. - (1. - col) * exp(-light * 1.5);

  // The AC itself: smoked glass, a sibling of the remote. Its insides only show where light falls.
  if (dAC < 2.) {
    float yy = a.y / s.acH, on = s.power, body = ramp(.7, -.7, dAC) * here;
    vec2 n = vec2(box(a + vec2(1., 0.), half_, round_) - box(a - vec2(1., 0.), half_, round_),
                      box(a + vec2(0., 1.), half_, round_) - box(a - vec2(0., 1.), half_, round_)) * .5;
    float edge = ramp(-13., 0., dAC), within = ramp(-6., -9., dAC);
    float lit = ramp(.85, 1., s.beam) * exp(-sq(length((p - spot) * vec2(1., 1.1)) / mix(66., 46., s.focus)));
    float wave = exp(-s.pulse * 2.4) * exp(-sq((length(p - eye) - s.pulse * 420.) / 26.));

    vec3 shell = mix(vec3(.046, .052, .062), vec3(.014, .016, .021), ramp(-1., .7, yy));
    shell += vec3(.026, .032, .040) * ramp(-.1, -.9, yy + .22 * a.x / s.acW);                         // a soft reflection of the room

    // Behind the glass: fine metal fins above, and the long fan that moves the air below.
    float fin = ramp(.10, .42, abs(fract(a.x / 5.5) - .5)), pipes = .55 + .45 * cos((yy + .30) * 17.);
    vec3 coil = mix(vec3(.26, .34, .40), vec3(.62, .76, .84), pipes) * (.22 + .78 * fin) * ramp(.16, .06, yy);
    float fy = (yy - .50) / .36, round = sqrt(max(1. - fy * fy, 0.));
    float vane = ramp(.12, .48, abs(fract((a.x * .5 + fy * 7.) / 10. + u.time * 2.4 * on) - .5));
    vane = mix(vane, .42, on * .92);                                                                         // spinning, the blades blur together
    vec3 fan = mix(vec3(.16, .24, .30), vec3(.66, .84, .94), vane * round) * round;
    vec3 inner = (coil + fan * step(abs(fy), 1.)) * within;
    shell += inner * mix(icy, vec3(1.), .35) * (lit * mix(.95, 1.2, s.focus) + wave * 1.1);
    shell += inner * mix(cool, icy, .4) * on * (.07 + .22 * ramp(-.1, .9, yy) * s.flap);
    shell += icy * lit * .11;

    // Awake, cold air turns over inside and sinks towards the outlet.
    vec2 w = a / vec2(96., 58.) + vec2(0., -u.time * .22);
    w += .55 * vec2(noise(w * 1.7 + vec2(0., u.time * .16)), noise(w * 1.7 + vec2(5.2, -u.time * .12)));
    float mist = ramp(.22, .92, noise(w * 1.6) * .62 + noise(w * 3.3 + 4.1) * .38);
    shell += mix(cool, mix(icy, vec3(1.), .45), mist * .7) * (.16 + mist) * on * within * mix(.02, .40, ramp(-.8, 1., yy)) * mix(.4, 1., s.flap);

    // Glass on top, lit exactly like the remote: a bright rim, one long highlight and a faint one opposite.
    vec3 shine = mix(vec3(.75, .82, .88), mix(cool, vec3(1.), .62), on);
    float ends = ramp(s.acW - 12., s.acW - 58., abs(a.x));
    shell += shine * pow(edge, 3.) * (.17 + .34 * max(dot(n, normalize(vec2(-.45, -.9))), 0.) + .12 * max(dot(n, normalize(vec2(.6, .7))), 0.));
    shell += shine * exp(-sq((dAC + 8.) / 1.0)) * .07;
    shell += shine * exp(-sq((a.y + s.acH * .72) / 1.5)) * ends * .30;
    shell += shine * exp(-sq((a.y - s.acH * .74) / 3.0)) * ends * .05;

    // The outlet: a slit along the bottom that fills with light.
    float gap = box(a - vec2(0., s.acH - 4.5), vec2(s.acW * .80, 1.0 + 1.5 * s.flap), 1.0 + 1.5 * s.flap), far = abs(a.x) / (s.acW * .80), open = s.flap * on;
    vec3 slit = mix(vec3(.006), mix(cool, bright, 1.1 - far) * (1.15 - .75 * far * far), open);
    shell = mix(shell, slit, ramp(.7, -.7, gap) * mix(ramp(1., .9, far), 1., open));
    shell += cool * (exp(-max(gap, 0.) / 5.) * .55 + exp(-max(gap, 0.) / 18.) * .28) * (1. - .6 * far * far) * open * ramp(1.25, .85, far);

    // The sensor sits in the middle, breathing while it waits. A ring closes around it as the signal goes through.
    vec2 e = p - eye; float re = length(e), wait = .62 + .26 * sin(u.time * 2.6), live = max(wait, s.focus), gone = 1. - on;
    shell = mix(shell, vec3(.006, .009, .012), ramp(10.6, 9.2, re) * gone * .9);
    shell += (mix(icy, vec3(1.), .3 + .5 * s.focus) * ramp(4.0, 2.4, re) * (.3 + live) + icy * exp(-re / 10.) * .50 * live) * gone;
    float turn = atan(e.x, -e.y) / 6.2832; turn = turn < 0. ? turn + 1. : turn;
    float arc = ramp(1.7, .6, abs(re - 19.));
    shell += icy * arc * .18 * s.focus + mix(icy, vec3(1.), .6) * arc * step(turn, s.charge) * 1.2 * step(.002, s.charge);
    shell = mix(shell, shell * .35, exp(-pow(length(a / vec2(46., 27.)), 4.)) * on);                          // calm behind the temperature

    shell += icy * wave * .35 + icy * exp(-s.pulse * 3.0) * .28 * ramp(-30., 0., dAC);
    col = mix(col, shell, body);
  }

  // The blade that steers the air. It rests against the slit, then swings down out of the body.
  if (here > 0.) {
    vec2 f = a - vec2(0., s.acH - 4.5 + 12.5 * s.flap);
    float blade = box(f, vec2(s.acW * (.80 - .05 * s.flap), .9 + .5 * s.flap), .9 + .5 * s.flap), tips = ramp(s.acW * .80, s.acW * .52, abs(a.x));
    vec3 metal = mix(vec3(.065, .072, .084), mix(cool, bright, .6) * mix(.40, .95, tips), s.flap * s.power);
    col = mix(col, metal, ramp(.7, -.7, blade) * here * mix(tips, .35 + .6 * tips, s.flap));
  }
  color = vec4(col, 1.);
}
`;
export const uniformNames = ['w', 'h', 'scale', 'time', 'levelY', 'cx', 'top', 'bottom', 'radius', 'tilt', 'ripple', 'ripplePhase', 'glow', 'flow', 'press', 'frost', 'heat', 'red', 'green', 'blue'];
export const storyNames = ['acY', 'acW', 'acH', 'power', 'flap', 'streamTop', 'streamBottom', 'stream', 'x', 'y', 'size', 'angle', 'homeY', 'homeLength', 'beam', 'focus', 'eyeX', 'eyeY', 'charge', 'pulse'];
