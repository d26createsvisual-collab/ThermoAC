// The AC's beep, and the air that pours out of it. Both are made here, so there are no files to load.
let ctx, noise;
/** Browsers only allow sound after a tap, so this is called from one. */
export function wake() {
  const Audio = window.AudioContext || window.webkitAudioContext;
  if (!ctx && Audio) ctx = new Audio();
  if (ctx?.state === 'suspended') ctx.resume();
}
export function beep(c = ctx, at = c?.currentTime) {
  if (!c) return;
  const o = c.createOscillator(), g = c.createGain();
  o.frequency.value = 2700;
  g.gain.setValueAtTime(0, at); g.gain.linearRampToValueAtTime(.17, at + .006);
  g.gain.setValueAtTime(.17, at + .134); g.gain.linearRampToValueAtTime(0, at + .14);
  o.connect(g).connect(c.destination); o.start(at); o.stop(at + .15);
}
const loud = [[.33, 0], [.93, .16], [1.11, .28], [1.48, 1], [1.93, .74], [3.43, .62], [4.08, .55], [4.53, .16], [5.43, 0]];
const pitch = [[.33, 260], [1.03, 420], [1.48, 1500], [2.03, 950], [3.63, 1150], [4.23, 1500], [4.93, 600], [5.43, 300]];
function curve(points, t) {
  if (t <= points[0][0]) return points[0][1];
  for (let i = 1; i < points.length; i++) {
    const [a, x] = points[i - 1], [b, y] = points[i];
    if (t <= b) { let k = (t - a) / (b - a); k *= k * (3 - 2 * k); return x + (y - x) * k; }
  }
  return points[points.length - 1][1];
}
/** Timed to the pour, which starts the moment you say it beeped. */
export function whoosh(c = ctx, at = c?.currentTime) {
  if (!c) return;
  if (noise?.sampleRate !== c.sampleRate) {
    noise = c.createBuffer(2, c.sampleRate * 6, c.sampleRate);
    for (let k = 0; k < 2; k++) {
      const d = noise.getChannelData(k); let b0 = 0, b1 = 0, b2 = 0;
      for (let i = 0; i < d.length; i++) { const w = Math.random() * 2 - 1; b0 = .99765 * b0 + w * .099; b1 = .963 * b1 + w * .2965; b2 = .57 * b2 + w * 1.0527; d[i] = (b0 + b1 + b2 + w * .185) * .2; }
    }
  }
  const s = c.createBufferSource(), band = c.createBiquadFilter(), low = c.createBiquadFilter(), g = c.createGain(), n = 240, length = 5.5;
  const line = f => Float32Array.from({ length: n }, (_, i) => f(i / (n - 1) * length));
  s.buffer = noise; band.type = 'bandpass'; band.Q.value = .8; low.type = 'lowpass'; low.Q.value = .3;
  band.frequency.setValueCurveAtTime(line(t => curve(pitch, t) * (1 + .10 * Math.sin(5.65 * t))), at, length);
  low.frequency.setValueCurveAtTime(line(t => curve(pitch, t) * 2.2), at, length);
  g.gain.setValueCurveAtTime(line(t => curve(loud, t) * .62 * (1 + .10 * Math.sin(14.5 * t))), at, length);
  s.connect(band).connect(low).connect(g).connect(c.destination); s.start(at); s.stop(at + length);
}
