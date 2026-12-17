// Draws the tube and the connecting scene. Ported from LiquidView.swift, PourScene.swift and FrostTexture.swift.
import { vertex, homeShader, pourShader, uniformNames, storyNames } from './shaders.js';
import { TubeLayout, PourLayout } from './motion.js';

export class Picture {
  #gl; #home; #pour; #scale; #slow = 0; #frames = 0;
  constructor(canvas) {
    this.canvas = canvas;
    const gl = this.#gl = canvas.getContext('webgl2', { alpha: false, antialias: false, powerPreference: 'high-performance' });
    if (!gl) throw new Error('This browser has no WebGL 2.');
    this.#setUp();
    canvas.addEventListener('webglcontextlost', e => e.preventDefault());
    canvas.addEventListener('webglcontextrestored', () => this.#setUp());
  }
  #setUp() {
    const gl = this.#gl;
    this.#home = this.#program(homeShader, []); this.#pour = this.#program(pourShader, storyNames);
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    for (const k of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, k, gl.CLAMP_TO_EDGE);
    for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.LINEAR);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4));
    growFrost().then(c => gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, c));
  }
  #program(source, story) {
    const gl = this.#gl, p = gl.createProgram();
    for (const [kind, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, source]]) {
      const s = gl.createShader(kind); gl.shaderSource(s, text); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s));
      gl.attachShader(p, s);
    }
    gl.linkProgram(p);
    const at = (group, names) => names.map(n => gl.getUniformLocation(p, `${group}.${n}`));
    return { p, u: at('u', uniformNames), s: at('s', story) };
  }
  /** Slower phones get fewer pixels rather than fewer frames. If that doesn't help, something else is slow, and the sharpness comes back. */
  pace(dt) {
    if (dt > .1 || this.#settled) return;
    this.#slow += dt; if (++this.#frames < 60) return;
    const took = this.#slow / this.#frames; this.#slow = this.#frames = 0;
    if (this.#before && took > this.#before * .9) { this.quality /= .8; this.#settled = true; return; }
    this.#before = 0;
    if (took > 1 / 50 && this.canvas.width * .8 > this.width) { this.#before = took; this.quality *= .8; }
  }
  #before = 0; #settled = false; width = 0;
  quality = 1;

  draw(w, h, zoom, time, liquid, pour) {
    const gl = this.#gl, scale = Math.min((window.devicePixelRatio || 1) * zoom, 2) * this.quality, W = Math.round(w * scale), H = Math.round(h * scale);
    if (this.canvas.width !== W || this.canvas.height !== H) { this.canvas.width = W; this.canvas.height = H; }
    this.width = w * zoom; gl.viewport(0, 0, W, H);
    const tube = new TubeLayout(w, h), use = pour ? this.#pour : this.#home, level = tube.y(liquid.level);
    gl.useProgram(use.p);
    const values = [w, H / scale, scale, time % 3600, level, w / 2, tube.top, tube.bottom, tube.radius, liquid.tilt, liquid.ripple, liquid.ripplePhase,
      liquid.glow, liquid.flow, liquid.press, liquid.frost, liquid.heat, ...liquid.color];
    values.forEach((v, i) => gl.uniform1f(use.u[i], v));
    if (pour) {
      const s = new PourLayout(w, h, pour.lift), at = s.place(pour.shift, pour.swell), grown = s.scale(pour.swell);
      const floor = at.y + (Math.min(level, tube.bottom - 12) - s.homeY) * grown, slot = s.slotY;
      [s.acY, s.acW, s.acH, pour.power, pour.flap, slot + (floor - slot) * pour.tail, slot + (floor - slot) * pour.head, pour.head > 0 && pour.tail < 1 ? 1 : 0,
        at.x, at.y, grown, pour.angle * (1 - pour.lift), s.homeY, s.homeLength, pour.beam, pour.focus, 0, s.acY, pour.charge, pour.pulse]
        .forEach((v, i) => gl.uniform1f(use.s[i], v));
    }
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }
}

/** Frost ferns grown in from the edges. Red holds when each crystal appears, green how tall it is. Grown a little at a time so nothing stutters. */
async function growFrost() {
  const w = 600, h = 1300, canvas = Object.assign(document.createElement('canvas'), { width: w, height: h }), g = canvas.getContext('2d', { alpha: false });
  let seed = 41; const random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
  g.fillStyle = '#000'; g.fillRect(0, 0, w, h); g.setTransform(1, 0, 0, -1, 0, h); g.globalCompositeOperation = 'lighten'; g.lineCap = 'round';
  const stroke = (a, b, born, tall, width) => {
    g.strokeStyle = `rgb(${Math.round(Math.min(Math.max(1 - born, .03), 1) * 255)},${Math.round(tall * 255)},0)`;
    g.lineWidth = width; g.beginPath(); g.moveTo(a[0], a[1]); g.lineTo(b[0], b[1]); g.stroke();
  };
  const move = (p, angle, l) => [p[0] + Math.cos(angle) * l, p[1] + Math.sin(angle) * l], count = Math.floor((w + h) * 2 / 40);
  let rested = performance.now();
  for (let i = 0; i < count; i++) {
    let d = (i + random() * .9) / count * 2 * (w + h), p, angle;
    if (d < w) { p = [d, -4]; angle = Math.PI / 2; }
    else if (d < w + h) { p = [w + 4, d - w]; angle = Math.PI; }
    else if (d < 2 * w + h) { p = [d - w - h, h + 4]; angle = -Math.PI / 2; }
    else { p = [-4, d - 2 * w - h]; angle = 0; }
    angle += (random() - .5) * 1.5;
    const steps = 14 + Math.floor(random() ** 1.7 * 34), bend = (random() - .5) * .055, start = random() * .3, side = .95 + random() * .2;
    for (let k = 0; k < steps; k++) {
      const t = k / steps, born = start + k / 48 * .66;
      angle += bend + (random() - .5) * .05;
      const next = move(p, angle, 7.5);
      stroke(p, next, born, .95, 2.4 * (1 - t) + .8);
      const reach = (1 - t * .8) * (40 + random() * 40) * Math.min(1, k / 5 + .25), l = reach / 6;
      for (const s of [-1, 1]) {
        let b = next; const ba = angle + s * side;
        for (let j = 0; j < 6; j++) {
          const nb = move(b, ba, l), when = born + .02 + j * .03;
          stroke(b, nb, when, .8 - j * .08, 1.6 - j * .17);
          for (const z of [-1, 1]) stroke(nb, move(nb, ba + z * .95, l * (1 - j / 7) * 1.15), when + .03, .55, .9);
          b = nb;
        }
      }
      p = next;
      if (performance.now() - rested > 5) { await new Promise(r => setTimeout(r, 6)); rested = performance.now(); }
    }
  }
  return canvas;
}
