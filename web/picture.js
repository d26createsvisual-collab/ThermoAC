// Draws the tube and the connecting scene. Ported from LiquidView.swift, PourScene.swift and FrostTexture.swift.
import { vertex, homeShader, pourShader, uniformNames, storyNames } from './shaders.js';
import { TubeLayout, PourLayout } from './motion.js';
import { Simple } from './simple.js';

const older = source => source.replace('#version 300 es\n', '').replace('precision highp sampler2D;\n', '').replace('out vec4 color;\n', '')
  .replace('in vec2 q;', 'attribute vec2 q;').replace(/\btexture\(/g, 'texture2D(').replace(/\bcolor = /g, 'gl_FragColor = ');

/** Uses the best drawing the phone has: WebGL 2, then WebGL 1, then a simpler picture that needs no graphics chip at all. */
export class Picture {
  kind = ''; gpu = ''; trouble = ''; quality = 1; rate = 0;
  #gl; #home; #pour; #simple = null; #frost = null; #lost = false;

  constructor(canvas, wanted) {
    this.canvas = canvas;
    for (const kind of ['webgl2', 'webgl']) {
      if (wanted && wanted !== kind) continue;
      try {
        const options = { alpha: false, antialias: false, depth: false, powerPreference: 'high-performance' };
        const gl = this.canvas.getContext(kind, options) || (kind === 'webgl' && this.canvas.getContext('experimental-webgl', options));
        if (!gl) throw new Error(`no ${kind}`);
        this.#gl = gl; this.kind = kind; this.#setUp(); this.#watch(this.canvas);
        const info = gl.getExtension('WEBGL_debug_renderer_info');
        this.gpu = gl.getParameter(info ? info.UNMASKED_RENDERER_WEBGL : gl.RENDERER);
        return;
      } catch (error) { this.trouble += `${error.message || error}\n`; this.#fresh(); }
    }
    this.#simplify();
  }
  /** A canvas can only ever be used one way, so trying another needs a new one. */
  #fresh() { const next = this.canvas.cloneNode(); this.canvas.replaceWith(next); this.canvas = next; }
  #simplify() { if (this.#simple) return; this.#fresh(); this.kind = 'simple'; this.#simple = new Simple(this.canvas); }

  #watch(canvas) {
    canvas.addEventListener('webglcontextlost', e => {
      e.preventDefault(); this.#lost = true;
      setTimeout(() => { if (this.#lost) { this.trouble += 'graphics lost\n'; this.#simplify(); } }, 2500);
    });
    canvas.addEventListener('webglcontextrestored', () => { this.#lost = false; if (!this.#simple) this.#setUp(); });
  }
  #setUp() {
    const gl = this.#gl;
    this.#home = this.#program(homeShader, []); this.#pour = this.#program(pourShader, storyNames);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    for (const k of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, k, gl.CLAMP_TO_EDGE);
    for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.LINEAR);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4));
    (this.#frost ??= growFrost()).then(c => { if (!this.#simple) gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, c); });
  }
  #program(source, story) {
    const gl = this.#gl, p = gl.createProgram(), fit = this.kind === 'webgl' ? older : s => s;
    for (const [kind, text] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, source]]) {
      const s = gl.createShader(kind); gl.shaderSource(s, fit(text)); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(`${this.kind} shader: ${gl.getShaderInfoLog(s)}`);
      gl.attachShader(p, s);
    }
    gl.bindAttribLocation(p, 0, 'q'); gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(`${this.kind} link: ${gl.getProgramInfoLog(p)}`);
    const at = (group, names) => names.map(n => gl.getUniformLocation(p, `${group}.${n}`));
    return { p, u: at('u', uniformNames), s: at('s', story) };
  }

  /** Slower phones get fewer pixels rather than fewer frames, and the simple picture if even that is too much. */
  pace(dt) {
    if (dt > 1) { this.#time = this.#frames = 0; return; }                      // it was in the background
    this.#time += dt; this.#frames++;
    if (this.#time < (this.#checks < 4 ? .5 : 1)) return;
    const took = this.#time / this.#frames; this.#time = this.#frames = 0; this.rate = Math.round(1 / took);
    if (this.#simple || this.#checks++ === 0) return;                            // the first moments are always slow
    if (this.#before) {
      const helped = took < this.#before * .9; this.#before = 0;
      if (!helped) {
        if (took > 1 / 20) return this.#tooSlow();
        this.quality = this.#was; this.#settled = true; return;                  // something else sets the pace, such as battery saver
      }
      this.#settled = false;
    }
    this.#bad = took > 1 / 20 ? this.#bad + 1 : 0;
    if (took < 1 / 48 || (this.#settled && took < 1 / 27)) return;
    const least = Math.min(1, .6 / this.#sharpness);
    if (this.quality > least + .01) { this.#before = took; this.#was = this.quality; this.quality = Math.max(least, this.quality * Math.max(.5, Math.sqrt(1 / 60 / took))); }
    else if (this.#bad >= 2) this.#tooSlow();
  }
  #tooSlow() { this.trouble += `only ${this.rate} frames a second\n`; this.#simplify(); }
  #time = 0; #frames = 0; #checks = 0; #before = 0; #was = 1; #settled = false; #bad = 0; #sharpness = 1;

  draw(w, h, zoom, time, liquid, pour) {
    if (this.#simple) return this.#simple.draw(w, h, zoom, time, liquid, pour);
    if (this.#lost) return;
    const gl = this.#gl; this.#sharpness = Math.min((window.devicePixelRatio || 1) * zoom, 2);
    const scale = this.#sharpness * this.quality, W = Math.max(1, Math.round(w * scale)), H = Math.max(1, Math.round(h * scale));
    if (this.canvas.width !== W || this.canvas.height !== H) { this.canvas.width = W; this.canvas.height = H; }
    gl.viewport(0, 0, W, H);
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
