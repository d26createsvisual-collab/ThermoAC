// The physics: a level on a spring, a surface that sloshes, and the story of connecting. Ported from Liquid.swift, Pour.swift and Palette.swift.
export const clamp = (x, a, b) => Math.min(Math.max(x, a), b);
const smooth = x => { const t = clamp(x, 0, 1); return t * t * (3 - 2 * t); };
const blend = (a, b, t, from, to) => { const x = smooth((t - from) / (to - from)); return a.map((v, i) => v + (b[i] - v) * x); };

export function lightOf(mode, t) {
  switch (mode) {
    case 'cool': {
      let c = blend([.50, .86, 1], [.08, .44, 1], t, 16, 19.5);
      c = blend(c, [.04, .74, .70], t, 19.5, 23.6);
      c = blend(c, [.95, .70, .20], t, 23.8, 25.6);
      c = blend(c, [1, .36, .07], t, 25.6, 27.6);
      return blend(c, [.96, .11, .05], t, 27.6, 30);
    }
    case 'heat': return blend(blend([1, .70, .22], [1, .38, .07], t, 16, 24), [.96, .11, .05], t, 24, 30);
    case 'auto': return blend([.08, .62, .44], [.24, .70, .34], t, 18, 29);
    case 'dry': return blend([.30, .34, 1], [.56, .34, .96], t, 18, 29);
    default: return [.58, .68, .78];
  }
}

/** Where the tube sits on screen. */
export class TubeLayout {
  constructor(w, h) {
    this.w = w; this.h = h; this.radius = 33;
    this.top = h * .125; this.bottom = Math.min(h * .635, h - 319);
    this.coldest = this.bottom - this.radius - 12;
    this.perDegree = (this.coldest - (this.top + this.radius + 10)) / 14;
  }
  y(celsius) { return this.coldest - (celsius - 16) * this.perDegree; }
}

export class Liquid {
  level = 15; target = 24; isHeld = false; isOn = true; fan = .45; calm = false; mode = 'cool'; isLive = true; isDim = false;
  empty = 13.6;                              // low enough that the tube looks drained
  lean = 0;                                  // gravity, from the phone itself
  tilt = 0; ripple = 0; ripplePhase = 0; flow = 0; glow = 0; press = 0; frost = 0; heat = 0; color = lightOf('cool', 24);
  #tint = 24; #speed = 0; #tiltSpeed = 0; #fanNow = .45;

  step(elapsed) {
    const total = Math.min(elapsed, 1 / 15), count = Math.max(1, Math.ceil(total * 240)), dt = total / count;
    const goal = this.isOn ? this.target : this.empty;
    for (let i = 0; i < count; i++) {
      const stiff = this.isHeld ? 900 : this.isOn ? 120 : 26, damp = this.isHeld ? 52 : this.isOn ? 13 : 9;
      this.#speed += ((goal - this.level) * stiff - this.#speed * damp) * dt;
      this.level += this.#speed * dt;
      const fast = Math.abs(this.#speed), stir = this.calm ? 0 : Math.sin(this.ripplePhase * .7) * this.#speed * .9;
      this.#tiltSpeed += ((this.lean - this.tilt) * 85 - this.#tiltSpeed * 4.2 + stir) * dt;
      this.tilt = clamp(this.tilt + this.#tiltSpeed * dt, -1.2, 1.2);
      this.ripple += (Math.min(fast * .35, 5) + .5 - this.ripple) * Math.min(1, dt * (fast > 4 ? 14 : 2.2));
      this.ripplePhase += dt * (4 + Math.min(fast, 30) * .25);
    }
    const ease = (v, to, rate) => v + (to - v) * (1 - Math.exp(-rate * total));
    this.glow = ease(this.glow, this.isOn ? (this.isDim ? .5 : 1) * (this.isLive ? 1 : .6) : 0, this.isOn ? 3.2 : 2.2);
    this.press = ease(this.press, this.isHeld ? 1 : 0, 12);
    this.#fanNow = ease(this.#fanNow, this.fan, 3);
    if (this.isOn) this.#tint = ease(this.#tint, clamp(this.target, 16, 30), 7);
    const tint = this.#tint, light = this.isLive ? lightOf(this.mode, tint) : [.36, .40, .45];
    this.color = this.color.map((v, i) => ease(v, light[i], 4));
    const live = this.isOn && this.isLive;
    this.frost = ease(this.frost, live && this.mode === 'cool' ? clamp((19.4 - tint) / 3.2, 0, 1) : 0, 1.1);
    const warmth = this.mode === 'heat' ? (tint - 17) / 11 : this.mode === 'cool' ? (tint - 26.2) / 3.4 : 0;
    this.heat = ease(this.heat, live ? clamp(warmth, 0, 1) : 0, 2);
    this.flow += total * (this.calm || !this.isLive ? .25 : 1) * (.07 + this.#fanNow ** 2 * .5 + this.heat * .45 + Math.min(Math.abs(this.#speed), 20) * .05);
  }
}

/** Where everything is while connecting. Across, 0 is the middle of the screen. */
export class PourLayout {
  constructor(w, h, lift) {
    const home = new TubeLayout(w, h);
    this.home = home; this.lift = lift;
    this.homeY = (home.top + home.bottom) / 2; this.homeLength = home.bottom - home.top;
    this.handY = h * .595;
    this.acW = Math.min(w / 2 - 36, 200); this.acH = Math.min(h * .063, 56);
    this.acY = h * .238 - lift * (h * .238 + this.acH + 70);
    this.slotY = this.acY + this.acH - 5;
  }
  scale(swell) { const s = .44 + .14 * swell; return s + (1 - s) * this.lift; }
  place(shift, swell) {
    const hand = this.handY + shift.y - this.homeLength * .5 * .14 * swell - 10 * swell;      // it grows upwards, away from the words
    return { x: shift.x * (1 - this.lift), y: hand * (1 - this.lift) + this.homeY * this.lift };
  }
}

/** The remote shrinks into your hand, you point it at the AC, and the AC's cool air fills it until it is full size again. */
export class Pour {
  static signals = 9;
  stage = 'ready'; signal = 1; ranOut = false; isClosing = false; isAiming = false; hasArrived = false; isLocked = false; ticks = 0;
  isHolding = false; drag = { x: 0, y: 0 };
  shift = { x: 0, y: 0 }; angle = 0; swell = 0; lift = 1; beam = 0; focus = 0; charge = 0;
  pulse = 9; power = 0; flap = 0; head = 0; tail = 0;
  onArrive = () => {};
  #v = { x: 0, y: 0 }; #angleSpeed = 0; #glide = -.45; #age = 0; #clock = 0;

  answer(beeped) {
    if (this.stage !== 'asking') return;
    if (beeped) { this.stage = 'waking'; this.#clock = 0; return; }
    this.ranOut = this.signal === Pour.signals;
    this.signal = this.ranOut ? 1 : this.signal + 1;
    this.isHolding = false; this.drag = { x: 0, y: 0 }; this.stage = 'ready';
  }
  close() {
    if (this.isClosing || !['ready', 'asking'].includes(this.stage)) return;
    this.isHolding = false; this.isClosing = true; this.#glide = 1 - this.lift;
  }
  sendAtOnce() { if (this.stage === 'ready' && !this.isClosing) this.#arrive(); }
  #arrive() {
    this.stage = 'asking'; this.pulse = 0; this.charge = 0; this.ranOut = false; this.isAiming = this.isLocked = false;
    this.onArrive();
  }

  step(elapsed, liquid, w, h) {
    const dt = Math.min(elapsed, 1 / 15), ease = (v, to, rate) => v + (to - v) * (1 - Math.exp(-rate * dt));
    const part = (from, to) => smooth((this.#clock - from) / (to - from));
    this.pulse += dt; this.#age += dt;
    const layout = new PourLayout(w, h, 0);
    this.#hold(dt, layout, liquid.calm);

    if (this.isClosing) {
      this.beam = ease(this.beam, 0, 16); this.charge = ease(this.charge, 0, 10);
      this.#glide = Math.max(0, this.#glide - dt / .6); this.lift = 1 - smooth(this.#glide);
      if (this.#glide === 0) this.stage = 'home';
      return;
    }
    if (this.stage === 'ready' && this.#glide < 1) { this.#glide = Math.min(1, this.#glide + dt / .95); this.lift = 1 - smooth(this.#glide); }
    if (this.#glide >= 1) this.hasArrived = true;

    if (this.stage === 'ready') {
      liquid.isOn = false;
      this.isAiming = this.isHolding && this.lift < .05;
      const aimX = this.shift.x + Math.tan(this.angle) * (layout.handY + this.shift.y - layout.acY);
      this.isLocked = this.isAiming && this.beam > .9 && Math.abs(aimX) < 24;
      this.beam = this.isAiming ? Math.min(1, this.beam + dt / .22) : ease(this.beam, 0, 12);
      this.focus = ease(this.focus, this.isLocked ? 1 : 0, 9);
      this.charge = clamp(this.charge + (this.isLocked ? dt / 1.05 : -dt * 1.6), 0, 1);
      this.ticks = Math.floor(this.charge * 7);
      if (this.charge >= 1) this.#arrive();
    } else if (this.stage === 'asking') {
      this.beam = ease(this.beam, 0, 12); this.focus = ease(this.focus, 0, 6);
    } else if (this.stage === 'waking') {
      const before = this.#clock, c = this.#clock += dt;
      this.beam = 0; this.power = part(0, .5); this.flap = part(.35, 1.15);
      this.head = clamp((c - .95) / .6, 0, 1) ** 1.7; this.tail = clamp((c - 4) / .55, 0, 1) ** 1.7;
      if (before < 1.5 && c >= 1.5 && !liquid.calm) this.#v.y += 230;       // the air lands, and the hand gives a little
      if (c > 1.5) { liquid.isOn = true; liquid.target = liquid.empty + (24 - liquid.empty) * part(1.5, 4.3); }
      this.swell = part(1.6, 4.4); this.lift = part(4.5, 5.8);
      if (c > 5.85) this.stage = 'home';
    }
  }

  /** The remote follows the finger on springs, and leans towards whatever it is pointed at. */
  #hold(dt, layout, calm) {
    const held = this.isHolding && this.stage === 'ready' && !this.isClosing;
    const stretch = (x, most) => most * Math.tanh(x / most);
    const to = held ? { x: stretch(this.drag.x * .5, 80), y: stretch(this.drag.y * .4, 46) - 12 } : { x: 0, y: 0 };
    let lean = 0;
    if (this.stage === 'ready') {
      const rest = -.30 + (calm || held ? 0 : Math.sin(this.#age * 1.5) * .045), reach = layout.handY - layout.acY;
      if (held) {
        let aim = clamp(Math.tan(rest) * reach + this.drag.x * 2.1, -layout.acW, layout.acW);
        if (Math.abs(aim) < 52) aim *= .12;                                  // the sensor pulls it in
        lean = Math.atan2(aim - this.shift.x, reach + this.shift.y);
      } else lean = rest;
    }
    const count = Math.max(1, Math.ceil(dt * 240)), h = dt / count, stiff = held ? 260 : 120, damp = held ? 26 : 13;
    for (let i = 0; i < count; i++) {
      for (const k of ['x', 'y']) { this.#v[k] += ((to[k] - this.shift[k]) * stiff - this.#v[k] * damp) * h; this.shift[k] += this.#v[k] * h; }
      this.#angleSpeed += ((lean - this.angle) * 190 - this.#angleSpeed * (held ? 20 : 13)) * h;
      this.angle += this.#angleSpeed * h;
    }
  }
}
