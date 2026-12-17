// What the AC has been asked to do, what it has confirmed, and a pretend AC in a pretend room. Ported from Climate.swift and SimulatedAC.swift.
import { clamp } from './motion.js';
const fresh = () => ({ temperature: 24, isOn: true, mode: 'cool', fan: 'auto', offAt: 0, timerLength: 0, preset: null });
const setTimer = (s, minutes) => { s.timerLength = minutes * 60; s.offAt = minutes ? Date.now() + minutes * 60e3 : 0; };
const copy = (to, parts, from) => { for (const p of parts) if (p === 'timer') { to.offAt = from.offAt; to.timerLength = from.timerLength; } else to[p] = from[p]; };
const wait = ms => new Promise(r => setTimeout(r, ms));
export const fanStrength = { auto: .45, low: .2, medium: .6, high: 1 };

export class Climate {
  now = fresh(); link = 'connecting'; room = null; activity = 'idle'; isPaired = false; signal = 'good'; failures = 0;
  sending = new Set(); missed = null; onChange = () => {};
  #unsent = new Set(); #confirmed = fresh(); #before = fresh(); #run = 0; #session = 0; #air = 28.5; #resting = false; #missesNext = true;

  constructor() { this.reconnect(); setInterval(() => this.#tick(.5), 500); }
  get hasMissed() { return !!this.missed; }
  get isPending() { return this.sending.size + this.#unsent.size > 0; }
  get canControl() { return this.link === 'connected'; }
  get canSetTemperature() { return this.canControl && this.now.isOn && this.now.mode !== 'fan'; }

  setTemperature(t) {
    t = clamp(t, 16, 30);
    if (t !== this.now.temperature) this.#change(['temperature', 'preset'], s => { s.temperature = t; s.preset = null; }, 350);   // one command for a whole drag
  }
  setMode(m) { if (m !== this.now.mode) this.#change(['mode', 'preset'], s => { s.mode = m; s.preset = null; }); }
  setFan(f) { if (f !== this.now.fan) this.#change(['fan', 'preset'], s => { s.fan = f; s.preset = null; }); }
  setTimer(minutes) { this.#change(['timer'], s => setTimer(s, minutes)); }
  togglePower() { this.#change(['isOn', 'timer', 'preset'], s => { s.isOn = !s.isOn; s.preset = null; if (!s.isOn) setTimer(s, 0); }); }

  /** A second tap puts back what was set before. */
  toggle(preset) {
    const slept = this.now.preset === 'sleep', ends = this.now.preset === preset;
    if (!this.now.preset) this.#before = { ...this.now };
    const before = this.#before, parts = ['temperature', 'isOn', 'mode', 'fan', 'preset'];
    if (slept || preset === 'sleep') parts.push('timer');
    this.#change(parts, s => {
      if (slept) { copy(s, ['timer'], before); if (s.offAt && s.offAt < Date.now()) setTimer(s, 0); }
      if (ends) { copy(s, ['temperature', 'mode', 'fan'], before); s.preset = null; return; }
      if (s.preset) s.mode = before.mode;
      s.isOn = true; s.preset = preset;
      if (preset === 'quickCool' || s.mode !== 'heat') s.mode = 'cool';
      const heat = s.mode === 'heat';
      if (preset === 'sleep') { s.temperature = heat ? 19 : 25; s.fan = 'low'; setTimer(s, 480); }
      if (preset === 'quickCool') { s.temperature = 18; s.fan = 'high'; }
      if (preset === 'eco') { s.temperature = heat ? 20 : 26; s.fan = 'auto'; }
    });
  }
  tryAgain() {
    if (this.missed && this.canControl) { const m = this.missed; this.#change(m.parts, s => copy(s, m.parts, m.asked)); }
    else if (this.link === 'offline') this.reconnect();
  }
  setSignal(s) { this.signal = s; this.#missesNext = true; this.onChange(); }

  /** A newly connected AC starts at 24° and cooling. */
  pair() { this.isPaired = true; this.signal = 'good'; this.reconnect(); this.now = fresh(); this.#confirmed = fresh(); this.onChange(); }
  reconnect() {
    this.#session++; this.#run++; this.#unsent.clear(); this.sending = new Set(); this.missed = null;
    this.now = { ...this.#confirmed }; this.link = 'connecting'; this.readyAt = performance.now() + 1200; this.onChange();
  }

  async #change(parts, edit, delay = 0) {
    if (!this.canControl) return;
    this.missed = null; edit(this.now); parts.forEach(p => this.#unsent.add(p)); this.onChange();
    const run = ++this.#run, session = this.#session;
    await wait(delay);
    while (run === this.#run && this.sending.size) await wait(40);
    if (run !== this.#run) return;
    const sent = [...this.#unsent], asked = { ...this.now }, same = { ...this.#confirmed };
    this.#unsent.clear(); copy(same, sent, asked);
    if (JSON.stringify(same) === JSON.stringify(this.#confirmed)) return this.onChange();      // dragged away and back again
    this.sending = new Set(sent); this.onChange();
    const arrived = await this.#receive();
    if (session !== this.#session) return;
    this.sending = new Set();
    if (arrived) copy(this.#confirmed, sent, asked);
    else { copy(this.now, sent.filter(p => !this.#unsent.has(p)), this.#confirmed); this.missed = { asked, parts: sent }; this.failures++; }
    this.onChange();
  }
  async #receive() {
    if (this.signal === 'none') { await wait(1600); return false; }
    if (this.signal === 'weak') { const miss = this.#missesNext; this.#missesNext = !miss; if (miss) { await wait(1600); return false; } }
    await wait(450 + Math.random() * 400); return true;
  }

  #tick(seconds) {
    if (performance.now() < this.readyAt) return;
    const s = this.#confirmed, power = { low: .6, high: 1.6 }[s.fan] ?? 1, before = [this.link, this.room, this.activity, this.now.isOn].join();
    let change = (30 - this.#air) * .004, activity = 'idle';
    if (s.isOn) {
      if (s.mode === 'fan') activity = 'blowing';
      else if (s.mode === 'dry') { activity = 'drying'; if (this.#air > s.temperature) change = -.03; }
      else {
        const slack = this.#resting ? .6 : .05;
        if (s.mode !== 'heat' && this.#air > s.temperature + slack) { change = -.09 * power; activity = 'cooling'; this.#resting = false; }
        else if (s.mode !== 'cool' && this.#air < s.temperature - slack) { change = .09 * power; activity = 'heating'; this.#resting = false; }
        else { this.#resting = true; activity = 'holding'; }
      }
    }
    this.#air = clamp(this.#air + change * seconds, 15, 32);
    if (s.offAt && s.offAt <= Date.now()) for (const x of [this.now, s]) { x.isOn = false; x.preset = null; setTimer(x, 0); }
    this.link = this.signal === 'none' ? 'offline' : 'connected';
    if (this.link === 'connected') { this.room = Math.round(this.#air * 2) / 2; this.activity = activity; }
    if (before !== [this.link, this.room, this.activity, this.now.isOn].join()) this.onChange();
  }
}
