// The same scene drawn plainly, for phones without working WebGL or too slow for it.
import { TubeLayout, PourLayout, clamp } from './motion.js';
const rgba = (c, a) => `rgba(${c.map(v => Math.round(clamp(v, 0, 1) * 255)).join()},${clamp(a, 0, 1)})`;
const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), white = [1, 1, 1], icy = [.5, .86, 1];

export class Simple {
  constructor(canvas) { this.canvas = canvas; this.g = canvas.getContext('2d', { alpha: false }); }

  #round(x, y, w, h, r) { const g = this.g; g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
  #down(y0, y1, stops) { const f = this.g.createLinearGradient(0, y0, 0, y1); stops.forEach(([p, c]) => f.addColorStop(p, c)); return f; }
  #across(x0, x1, stops) { const f = this.g.createLinearGradient(x0, 0, x1, 0); stops.forEach(([p, c]) => f.addColorStop(p, c)); return f; }
  #glow(x, y, r, c, a, squash = 1) {
    if (a < .004) return;
    const g = this.g, f = g.createRadialGradient(0, 0, 0, 0, 0, r);
    f.addColorStop(0, rgba(c, a)); f.addColorStop(.35, rgba(c, a * .42)); f.addColorStop(.7, rgba(c, a * .1)); f.addColorStop(1, rgba(c, 0));
    g.save(); g.translate(x, y); g.scale(1, squash); g.fillStyle = f; g.fillRect(-r, -r, 2 * r, 2 * r); g.restore();
  }

  draw(w, h, zoom, time, liquid, pour) {
    const g = this.g, scale = Math.min((window.devicePixelRatio || 1) * zoom, 1.5), W = Math.max(1, Math.round(w * scale)), H = Math.max(1, Math.round(h * scale));
    if (this.canvas.width !== W || this.canvas.height !== H) { this.canvas.width = W; this.canvas.height = H; }
    g.setTransform(scale, 0, 0, scale, 0, 0); g.globalCompositeOperation = 'source-over'; g.fillStyle = '#020303'; g.fillRect(0, 0, w, h);
    g.translate(w / 2, 0);
    const tube = new TubeLayout(w, h), level = tube.y(liquid.level), s = new PourLayout(w, h, pour ? pour.lift : 1);
    const at = pour ? s.place(pour.shift, pour.swell) : { x: 0, y: s.homeY }, size = pour ? s.scale(pour.swell) : 1, angle = pour ? pour.angle * (1 - pour.lift) : 0;
    const full = Math.max(tube.bottom - level, 30), middle = at.y + ((level + tube.bottom) / 2 - s.homeY) * size;
    g.globalCompositeOperation = 'lighter';
    this.#glow(at.x, middle, (260 + full * .35) * Math.sqrt(size), liquid.color, liquid.glow * .75, 1 + full / 500);
    g.globalCompositeOperation = 'source-over';
    if (pour) this.#story(pour, s, at, size, angle, level, time, liquid, h);
    g.save(); g.translate(at.x, at.y); g.rotate(angle); g.scale(size, size); g.translate(0, -s.homeY);
    this.#tube(tube, level, liquid, time); g.restore();
    g.fillStyle = this.#down(0, h, [[0, 'rgba(0,0,0,.5)'], [.16, 'rgba(0,0,0,0)'], [.8, 'rgba(0,0,0,0)'], [1, 'rgba(0,0,0,.65)']]); g.fillRect(-w / 2, 0, w, h);
  }

  #tube(tube, level, liquid, time) {
    const g = this.g, r = tube.radius, ri = r - 8, top = tube.top, long = tube.bottom - top, glow = liquid.glow, c = liquid.color, grey = [.3, .34, .38], glass = mix(grey, c, glow);
    this.#round(-r, top, 2 * r, long, r);
    g.fillStyle = this.#across(-r, r, [[0, rgba(glass, .42)], [.16, rgba(glass, .17)], [.5, rgba(glass, .12)], [.84, rgba(glass, .17)], [1, rgba(glass, .42)]]); g.fill();
    // The liquid, with streaks of light climbing through it
    g.save(); this.#round(-ri, top + 8, 2 * ri, long - 16, ri); g.clip();
    const hot = liquid.heat, body = mix(c, [1, .55, .2], hot * .75), light = mix(mix(c, white, .8), [1, .86, .55], hot * .85), bottom = tube.bottom;
    const edge = x => level + liquid.tilt * x + liquid.ripple * Math.sin(x / 8 + liquid.ripplePhase) * .55;
    if (level < bottom - 8) {
      g.beginPath(); g.moveTo(-ri, edge(-ri)); for (let x = -ri; x <= ri; x += 5) g.lineTo(x, edge(x)); g.lineTo(ri, bottom); g.lineTo(-ri, bottom); g.closePath();
      g.fillStyle = this.#across(-ri, ri, [[0, rgba(mix(body, [0, 0, 0], .45), 1)], [.3, rgba(mix(body, light, .3), 1)], [.55, rgba(mix(body, light, .55), 1)], [.8, rgba(mix(body, light, .25), 1)], [1, rgba(mix(body, [0, 0, 0], .45), 1)]]);
      g.fill(); g.save(); g.clip(); g.lineCap = 'round';
      for (let i = 0; i < 6; i++) {
        const x0 = -ri * .72 + i * ri * .29; g.strokeStyle = rgba(light, .30 + .22 * Math.sin(i * 2.4 + liquid.flow * 3)); g.lineWidth = 2.5 + (i * 7 % 4) * 1.7; g.beginPath();
        for (let y = level - 10; y <= bottom; y += 12) { const x = x0 + Math.sin(y / 46 + liquid.flow * 5 + i * 1.9) * 4.5 + Math.sin(y / 19 + liquid.flow * 8 + i) * 1.4; y === level - 10 ? g.moveTo(x, y) : g.lineTo(x, y); }
        g.stroke();
      }
      if (hot > .05) for (let i = 0; i < 12; i++) {
        const y = bottom - (liquid.flow * (50 + i * 9 % 40) + i * 71) % (bottom - level + 1), x = Math.sin(i * 4.7 + time * 1.5) * ri * .7;
        g.strokeStyle = rgba(light, hot * .9); g.lineWidth = 1; g.beginPath(); g.arc(x, y, 1.6 + i % 3 * .7, 0, 7); g.stroke();
      }
      g.restore();
      g.fillStyle = rgba(mix(body, light, .7), glow); g.beginPath(); g.ellipse(0, level, ri, ri * .13 + liquid.ripple * .3, Math.atan(liquid.tilt), 0, 7); g.fill();
    }
    g.restore();
    if (liquid.frost > .01) {
      this.#round(-r, top, 2 * r, long, r);
      g.fillStyle = this.#across(-r, r, [[0, rgba([.75, .9, 1], .5 * liquid.frost)], [.4, rgba([.7, .88, 1], .06 * liquid.frost)], [.6, rgba([.7, .88, 1], .06 * liquid.frost)], [1, rgba([.75, .9, 1], .5 * liquid.frost)]]); g.fill();
    }
    const shine = mix([.75, .82, .88], mix(c, white, .62), glow);
    this.#round(-r + .7, top + .7, 2 * r - 1.4, long - 1.4, r - .7); g.lineWidth = 1.4; g.strokeStyle = rgba(shine, .42); g.stroke();
    g.fillStyle = this.#across(-r * .6 - 3, -r * .6 + 3, [[0, rgba(shine, 0)], [.5, rgba(shine, .5)], [1, rgba(shine, 0)]]); g.fillRect(-r * .6 - 3, top + r * .7, 6, long - r * 1.4);
  }

  #story(p, s, at, size, angle, level, time, liquid, h) {
    const g = this.g, cool = mix(icy, liquid.color, .55 * liquid.glow), w2 = s.acW, h2 = s.acH, y = s.acY, r = h2 * .62, half = s.homeLength / 2 * size;
    g.globalCompositeOperation = 'lighter';
    // Light from the open flap, and the air gathering into the remote
    const open = p.flap * p.power;
    if (open > .01) { g.save(); g.beginPath(); g.rect(-2000, s.slotY, 4000, h); g.clip(); this.#glow(0, s.slotY, w2 * 1.5, cool, .5 * open, .75); g.restore(); }
    if (p.head > 0 && p.tail < 1) {
      const mouth = at.y - half, floor = at.y + (Math.min(level, s.home.bottom - 12) - s.homeY) * size, from = s.slotY + (floor - s.slotY) * p.tail, to = s.slotY + (floor - s.slotY) * p.head;
      const wide = v => { const k = clamp((v - s.slotY) / (mouth + 14 - s.slotY), 0, 1); return 9.5 * size / .58 + (w2 * .7 - 9.5 * size / .58) * (1 - k) ** 1.9; };
      for (let i = -4; i <= 4; i++) {
        g.beginPath(); for (let v = from; v <= to; v += 8) { const x = at.x * clamp((v - s.slotY) / (mouth - s.slotY), 0, 1) + (i / 4.6 + Math.sin(v / 60 - time * 5 + i) * .05) * wide(v); v === from ? g.moveTo(x, v) : g.lineTo(x, v); }
        g.lineWidth = 5 + 2 * Math.cos(i); g.lineCap = 'round'; g.strokeStyle = this.#down(from, to + 1, [[0, rgba(mix(cool, white, .6), .12)], [.5, rgba(mix(cool, white, .7), .34)], [1, rgba(mix(cool, white, .8), .55)]]); g.stroke();
      }
      this.#glow(at.x, to, 40, mix(cool, white, .6), .6);
    }
    // The beam
    const tip = { x: at.x + Math.sin(angle) * half, y: at.y - Math.cos(angle) * half }, reach = (tip.y - y) / Math.max(Math.cos(angle), .3), spot = { x: tip.x + Math.sin(angle) * reach, y };
    if (p.beam > .01) {
      const l = reach * p.beam, spread = (4 + l * .155) * (1 - p.focus) + (3 + l * .03) * p.focus;
      g.save(); g.translate(tip.x, tip.y); g.rotate(angle);
      for (const k of [1.5, 1, .55]) { g.beginPath(); g.moveTo(-3, 0); g.lineTo(-spread * k, -l); g.lineTo(spread * k, -l); g.lineTo(3, 0); g.closePath(); g.fillStyle = this.#down(0, -l, [[0, rgba(mix(icy, white, .6), .30 + .2 * p.focus)], [1, rgba(icy, .07 + .1 * p.focus)]]); g.fill(); }
      g.restore(); this.#glow(tip.x, tip.y, 46, mix(icy, white, .5), .8 * p.beam); this.#glow(spot.x, spot.y, 150, icy, .22 * p.beam);
    }
    for (const late of [0, .16]) { const t = p.pulse - late; if (t < 0 || t > 1.8) continue; const o = t * 190; this.#round(-w2 - o, y - h2 - o, 2 * (w2 + o), 2 * (h2 + o), r + o); g.lineWidth = 4 + o * .05; g.strokeStyle = rgba(icy, Math.exp(-t * 2.3) * (late ? .45 : .8)); g.stroke(); }
    g.globalCompositeOperation = 'source-over';
    if (y < -h2) return;
    // The AC
    g.save(); this.#round(-w2, y - h2, 2 * w2, 2 * h2, r); g.fillStyle = this.#down(y - h2, y + h2, [[0, '#14171c'], [.6, '#07080a'], [1, '#050607']]); g.fill(); g.clip();
    const lit = clamp((p.beam - .85) / .15, 0, 1);
    if (lit > 0 || p.pulse < 1 || p.power > 0) {
      const fins = this.#across(spot.x - 95, spot.x + 95, [[0, rgba(icy, 0)], [.5, rgba(mix(icy, white, .3), Math.max(lit * .75, Math.exp(-p.pulse * 3) * .8))], [1, rgba(icy, 0)]]);
      g.lineWidth = 2.6; g.strokeStyle = p.power > .5 ? rgba(cool, .10) : fins; g.beginPath();
      for (let x = -w2 + 6; x < w2; x += 5.5) { g.moveTo(x, y - h2 * .78); g.lineTo(x, y + h2 * .08); } g.stroke();
      if (p.power < .5) { g.lineWidth = 6; g.beginPath(); for (let x = -w2 - 20; x < w2; x += 20) { g.moveTo(x, y + h2 * .78); g.lineTo(x + 18, y + h2 * .22); } g.stroke(); }
    }
    if (p.power > 0) {
      g.fillStyle = this.#down(y - h2, y + h2, [[0, rgba(cool, 0)], [.45, rgba(cool, .05 * p.power)], [1, rgba(cool, .42 * p.power)]]); g.fillRect(-w2, y - h2, 2 * w2, 2 * h2);
      const bar = w2 * .8 * Math.max(p.flap, .05); this.#glow(0, y + h2 - 5, bar, cool, .7 * open, .18); g.fillStyle = this.#across(-bar, bar, [[0, rgba(cool, 0)], [.15, rgba(cool, open)], [.5, rgba(mix(cool, white, .8), open)], [.85, rgba(cool, open)], [1, rgba(cool, 0)]]); g.fillRect(-bar, y + h2 - 7, 2 * bar, 4);
    }
    g.restore();
    const rim = mix([.75, .82, .88], mix(cool, white, .62), p.power);
    this.#round(-w2 + .7, y - h2 + .7, 2 * w2 - 1.4, 2 * h2 - 1.4, r - .7); g.lineWidth = 1.5; g.strokeStyle = this.#down(y - h2, y + h2, [[0, rgba(rim, .55)], [.5, rgba(rim, .2)], [1, rgba(rim, .32)]]); g.stroke();
    g.fillStyle = this.#across(-w2 + 20, w2 - 20, [[0, rgba(rim, 0)], [.2, rgba(rim, .34)], [.8, rgba(rim, .34)], [1, rgba(rim, 0)]]); g.fillRect(-w2 + 20, y - h2 * .74, 2 * w2 - 40, 1.6);
    const gone = 1 - p.power, wait = Math.max(.62 + .26 * Math.sin(time * 2.6), p.focus);
    if (gone > 0) {
      this.#glow(0, y, 34, icy, .6 * wait * gone); g.fillStyle = rgba(mix(icy, white, .3 + .5 * p.focus), gone * (.4 + wait * .6)); g.beginPath(); g.arc(0, y, 3.4, 0, 7); g.fill();
      if (p.focus > .02) { g.lineWidth = 2.4; g.lineCap = 'round'; g.strokeStyle = rgba(icy, .22 * p.focus); g.beginPath(); g.arc(0, y, 19, 0, 7); g.stroke(); }
      if (p.charge > .002) { g.strokeStyle = rgba(mix(icy, white, .6), 1); g.beginPath(); g.arc(0, y, 19, -Math.PI / 2, -Math.PI / 2 + p.charge * 2 * Math.PI); g.stroke(); }
    }
  }
}
