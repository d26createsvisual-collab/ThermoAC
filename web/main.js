import { Liquid, Pour, PourLayout, TubeLayout, clamp, lightOf } from './motion.js';
import { Climate, fanStrength } from './climate.js';
import { Picture } from './picture.js';
import { beep, wake, whoosh } from './sound.js';

const $ = id => document.getElementById(id), phone = $('phone'), homeUI = $('home'), pourUI = $('pour');
const svg = (paths, size = 24) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" aria-hidden="true">${paths}</svg>`;
const p = d => `<path d="${d}"/>`;
const icons = {
  cool: p('M12 2.5v19M3.8 7.2l16.4 9.6M20.2 7.2 3.8 16.8M9.5 4.2 12 6.6l2.500-2.400M9.5 19.800l2.500-2.400 2.500 2.400M4 10.800l3.300-.9-.8-3.300M20 13.200l-3.300.9.8 3.300M20 10.800l-3.300-.9.8-3.300M4 13.200l3.300.9-.8 3.300'),
  heat: '<circle cx="12" cy="12" r="4.200"/>' + p('M12 2.500v2M12 19.500v2M2.500 12h2M19.500 12h2M5.300 5.300l1.400 1.400M17.300 17.300l1.400 1.400M18.700 5.300l-1.400 1.400M6.700 17.300l-1.400 1.400'),
  auto: p('M4 12a8 8 0 0 1 13.800-5.500L20 8.800M20 4v4.800h-4.800M20 12a8 8 0 0 1-13.800 5.500L4 15.200M4 20v-4.800h4.800'),
  dry: p('M12 3c3.500 4.300 6 7.400 6 11a6 6 0 0 1-12 0c0-3.600 2.500-6.700 6-11z'),
  fan: '<circle cx="12" cy="12" r="1.600"/>' + p('M12 10.400c-2.700-2.400-2.600-7.200.7-7.200 3.200 0 3.100 4.300-.7 7.200zM13.600 12c2.400-2.700 7.200-2.600 7.200.7 0 3.200-4.300 3.100-7.200-.7zM12 13.600c2.700 2.400 2.600 7.200-.7 7.200-3.200 0-3.100-4.300.7-7.200zM10.400 12c-2.400 2.700-7.200 2.600-7.200-.7 0-3.200 4.300-3.100 7.200.7z'),
  wind: p('M2.500 9.500h11.700a2.900 2.900 0 1 0-2.700-3.900M2.500 13h16a2.800 2.800 0 1 0-2.600-3.800M4.500 16.500h8.200a2.400 2.400 0 1 1-2.200 3.300'),
  timer: p('M12 3.500a8.500 8.500 0 1 1-6.600 3.100M12 3.500v3.600M12 12 8 7.800'),
  power: p('M12 2.800v9M7.400 5.600a8.200 8.200 0 1 0 9.200 0'),
  sleep: p('M20 14.200A8.300 8.300 0 0 1 9.800 4a8.300 8.300 0 1 0 10.200 10.200z'),
  quickCool: p('M13.500 2.800 5.500 13.500h5.700l-.8 7.700 8.100-11h-5.800z'),
  eco: p('M4 5c1.500 1.800 4 1.300 7.500 1.500 5.500.3 8.500 3.300 8 8-.4 3.600-4 5-7.300 4.200C7.500 17.600 4.500 13 4 5zM9 10.500c2.500 3.200 6.500 5.500 12 8.500'),
  wifi: p('M2.500 9.300a14 14 0 0 1 19 0M5.800 12.800a9.200 9.200 0 0 1 12.400 0M9 16.200a4.400 4.400 0 0 1 6 0') + '<circle cx="12" cy="19" r=".9" fill="currentColor"/>',
  offline: p('M2.500 9.300a14 14 0 0 1 5-3M11 5.600a14 14 0 0 1 10.500 3.700M5.800 12.800a9.200 9.200 0 0 1 4.200-2.300M14.500 10.700a9.200 9.200 0 0 1 3.700 2.100M4 3l16 18') + '<circle cx="12" cy="19" r=".9" fill="currentColor"/>',
  close: p('M5 5l14 14M19 5 5 19'), plus: p('M12 4v16M4 12h16'), minus: p('M4 12h16')
};
const modes = { cool: 'Cool', heat: 'Heat', auto: 'Auto', dry: 'Dry', fan: 'Fan' };
const presets = { sleep: 'Sleep', quickCool: 'Quick Cool', eco: 'Eco' };

const climate = new Climate(), liquid = new Liquid();
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const buzz = ms => { if (navigator.userActivation?.hasBeenActive) navigator.vibrate?.(ms); };
let W = 402, H = 874, zoom = 1, tube, pour = null, dragStart = null, tray = null, picture;

// MARK: Layout

/** On a phone it fills the screen. On anything bigger it sits in the middle as a phone. */
function layout() {
  const w = innerWidth, h = innerHeight, full = w < 600 && h >= 560;
  if (w < 50 || h < 50) return;                                                           // some apps open pages before they have a size
  if (full) { W = w; H = h; zoom = 1; }
  else { W = 402; H = 874; zoom = Math.min((h - 40) / H, (w - 40) / W, 1.15); }
  phone.classList.toggle('framed', !full);
  Object.assign(phone.style, { width: W + 'px', height: H + 'px', transform: `scale(${zoom}) translate(-50%, -50%)` });
  tube = new TubeLayout(W, H); liquid.empty = Math.min(13.6, 16 - 62 / tube.perDegree);
  const line = tube.bottom + 68, side = 20 + (W - 70) / 8, put = (id, y, x) => { $(id).style.top = y + 'px'; if (x != null) $(id).style.left = x + 'px'; };
  put('reading', line); put('cooler', line, side); put('warmer', line, W - side);
  put('status', tube.bottom + 122); put('link', H * .088); put('presets', H - 157);
  $('glass').style.height = tube.bottom + 108 + 'px';
  const s = new PourLayout(W, H, 0);
  put('panel', s.acY); put('grab', s.handY); put('words', H * .765); put('answers', H * .85); put('close', Math.max(H * .13 - 30, 34));
  drawn = '';
}
addEventListener('resize', layout);

// MARK: Words that fade into each other

function say(box, html) {
  if (box.said === html) return;
  box.said = html;
  for (const old of box.children) { if (!old.classList.contains('off')) { old.classList.add('off'); old.ariaHidden = 'true'; setTimeout(() => old.remove(), 400); } }
  const next = document.createElement('span');
  next.innerHTML = html; next.className = box.said0 ? 'off' : ''; box.said0 = true; box.append(next);
  next.offsetWidth; next.classList.remove('off');
}

/** Digits roll up when it gets warmer and down when it gets cooler. */
function roll(text) {
  const box = $('reading'), before = box.said ?? '';
  if (before === text) return;
  box.said = text;
  const numeric = /^\d+$/.test(text);
  if (!numeric || !/^\d+$/.test(before)) { box.innerHTML = [...text].map(c => numeric ? `<span class="slot"><span>${c}</span></span>` : c).join('') + (numeric ? '<span class="degree">°</span>' : ''); return; }
  box.style.setProperty('--way', +text > +before ? 1 : -1);
  box.querySelectorAll('.slot').forEach((slot, i) => {
    if (text[i] === before[i]) return;
    slot.innerHTML = `<span class="old">${before[i]}</span><span class="new">${text[i]}</span>`;
    slot.firstChild.onanimationend = e => e.target.remove();
  });
}

// MARK: Home

const number = x => String(Math.round(x * 10) / 10);
function statusText() {
  const c = climate, t = c.now.temperature, gap = t - (c.room ?? t);
  if (c.link === 'offline') return "Can't reach the AC.";
  if (c.hasMissed) return "The AC didn't answer.";
  if (dragStart !== null && c.room !== null) return Math.abs(gap) < .5 ? 'Same as the room' : `${number(Math.abs(gap))}° ${gap < 0 ? 'cooler' : 'warmer'} than the room`;
  if (c.isPending) return 'Sending…';
  if (!c.now.isOn) return '';
  if (c.now.mode === 'fan') return 'Moving air, no target';
  if (c.activity === 'cooling') return 'Target, cooling the room';
  if (c.activity === 'heating') return 'Target, heating the room';
  if (c.activity === 'drying') return 'Target, drying the air';
  if (c.activity !== 'holding') return 'Target';
  if (c.now.mode === 'cool' && gap > 1) return 'Target, room is already cooler';
  if (c.now.mode === 'heat' && gap < -1) return 'Target, room is already warmer';
  return 'Target reached';
}
const clock = s => { s = Math.ceil(s); const two = n => String(n).padStart(2, '0'), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60; return h ? `${h}:${two(m)}:${two(s % 60)}` : `${m}:${two(s % 60)}`; };
const timeLeft = () => Math.max((climate.now.offAt - Date.now()) / 1000, 0);

function sync() {
  const c = climate, s = c.now;
  if (!pour) {
    if (dragStart === null) liquid.target = s.mode === 'fan' ? clamp(c.room ?? s.temperature, 16, 30) : s.temperature;
    liquid.isOn = s.isOn; liquid.mode = s.mode; liquid.isLive = c.link !== 'offline'; liquid.isDim = s.preset === 'sleep';
    liquid.fan = fanStrength[s.fan] * (c.activity === 'holding' ? .4 : 1);
  }
  liquid.calm = reduced.matches;
  const accent = lightOf(s.mode, s.temperature).map(v => Math.round((v * .6 + .4) * 255));
  phone.style.setProperty('--accent', `rgb(${accent})`); phone.style.setProperty('--light', accent.join(', '));

  roll(!s.isOn ? 'Off' : s.mode === 'fan' ? 'Fan' : String(s.temperature));
  $('reading').style.opacity = !c.canControl || !s.isOn ? .5 : c.sending.has('temperature') ? .7 : 1;
  const steps = s.isOn && s.mode !== 'fan';
  for (const [id, end] of [['cooler', 16], ['warmer', 30]]) {
    const b = $(id); b.disabled = !c.canSetTemperature; b.style.opacity = steps ? (c.canControl ? 1 : .4) : 0;
    b.firstChild.style.opacity = s.temperature === end ? .35 : 1;
  }
  const retry = c.link === 'offline' || c.hasMissed;
  $('status').classList.toggle('retry', retry); $('status').disabled = !retry;
  say($('status'), statusText() + (retry ? '&nbsp; <b>Try again</b>' : ''));

  const glass = $('glass'); glass.ariaValueNow = s.temperature; glass.ariaValueText = s.isOn ? `${s.temperature} degrees` : 'Off'; glass.ariaDisabled = String(!c.canSetTemperature);
  const link = $('link'); link.classList.toggle('busy', c.isPaired && c.link === 'connecting');
  const icon = c.link === 'offline' ? 'offline' : 'wifi';
  if (link.icon !== icon) { link.icon = icon; link.firstElementChild.innerHTML = svg(icons[icon], 21); }
  say(link.lastElementChild, c.isPaired ? `Demo AC · ${{ connecting: 'Connecting…', connected: 'Connected', offline: 'Offline' }[c.link]}` : 'Connect your AC');

  $('presets').style.opacity = c.canControl ? 1 : .4;
  for (const b of $('presets').children) { b.disabled = !c.canControl; b.ariaPressed = String(s.preset === b.dataset.id); }
  if (tray && !(c.canControl && s.isOn)) openTray(null);
  tiles();
  for (const b of $('signals').children) b.ariaChecked = String(b.dataset.id === c.signal);
}

const stack = (icon, title) => `<span class="stack"><span class="icon">${icon}</span><span>${title}</span></span>`;
function tiles() {
  const c = climate, s = c.now, can = c.canControl && s.isOn, left = timeLeft(), round = 2 * Math.PI * 10.5;
  const ring = `<svg class="ring" viewBox="0 0 25 25"><circle cx="12.5" cy="12.5" r="10.5" opacity=".22"/><circle cx="12.5" cy="12.5" r="10.5" stroke="var(--accent)" stroke-dasharray="${round * left / Math.max(s.timerLength, 1)} 99"/></svg>`;
  const now = {
    mode: [stack(svg(icons[s.mode], 25), modes[s.mode]), 'mode', can, `Mode, ${modes[s.mode]}`],
    fan: [stack(svg(icons.wind, 25), `Fan ${s.fan === 'medium' ? 'mid' : s.fan}`), 'fan', can, `Fan speed, ${s.fan}`],
    timer: [s.offAt ? stack(ring, clock(left)) : stack(svg(icons.timer, 25), 'Timer'), 'timer', can, s.offAt ? 'Off timer, set' : 'Off timer, not set'],
    power: [stack(svg(icons.power, 25), s.isOn ? 'Turn off' : 'Turn on'), 'isOn', c.canControl, s.isOn ? 'Turn off' : 'Turn on']
  };
  for (const b of $('tiles').children) {
    const [html, part, enabled, label] = now[b.dataset.id];
    if (b.html !== html) { b.html = html; b.innerHTML = html; }
    b.disabled = !enabled || !!tray; b.ariaLabel = label; b.style.opacity = enabled ? 1 : .35;
    b.classList.toggle('sending', c.sending.has(part));
  }
}

let closing, hiding;
function openTray(which) {
  tray = which; clearTimeout(closing);
  $('tiles').classList.toggle('shut', !!which); $('away').hidden = !which;
  const box = $('tray');
  if (which) { clearTimeout(hiding); fillTray(); box.hidden = false; box.classList.add('shut'); box.offsetWidth; box.classList.remove('shut'); buzz(6); }
  else { box.classList.add('shut'); hiding = setTimeout(() => { box.hidden = true; }, 260); }
  tiles();
}
function fillTray() {
  const s = climate.now, bars = n => `<span class="bars">${[1, 2, 3].map(i => `<i class="${i <= n ? 'lit' : ''}" style="height:${5 + i * 5}px"></i>`).join('')}</span>`;
  const choices = {
    mode: Object.keys(modes).map(m => [modes[m], svg(icons[m], 25), s.mode === m, () => climate.setMode(m)]),
    fan: ['auto', 'low', 'medium', 'high'].map((f, i) => [f[0].toUpperCase() + f.slice(1), i ? bars(i) : svg(icons.wind, 25), s.fan === f, () => climate.setFan(f)]),
    timer: [...(s.offAt ? [['Cancel', svg(icons.close, 18), false, () => climate.setTimer(0)]] : []),
      ...[30, 60, 120, 240, 480].map(m => [m < 60 ? 'min' : m === 60 ? 'hour' : 'hours', `<span class="number">${m < 60 ? 30 : m / 60}</span>`, !!s.offAt && s.timerLength === m * 60, () => climate.setTimer(m)])]
  }[tray];
  $('tray').replaceChildren(...choices.map(([title, icon, chosen, pick]) => {
    const b = document.createElement('button'); b.innerHTML = stack(icon, title); b.ariaPressed = String(chosen);
    b.onclick = () => {
      pick(); buzz(8); for (const o of $('tray').children) o.ariaPressed = String(o === b && title !== 'Cancel');
      clearTimeout(closing); closing = setTimeout(() => openTray(null), 400);           // stay just long enough to see it land
    };
    return b;
  }));
}

for (const id of ['mode', 'fan', 'timer', 'power']) {
  const b = document.createElement('button'); b.className = 'glass'; b.dataset.id = id; $('tiles').append(b);
  b.onclick = () => { if (id === 'power') { buzz(14); climate.togglePower(); } else openTray(id); };
}
for (const [id, name] of Object.entries(presets)) {
  const b = document.createElement('button'); b.dataset.id = id; b.innerHTML = svg(icons[id], 18) + name; $('presets').append(b);
  b.onclick = () => { buzz(10); climate.toggle(id); };
}
$('away').onclick = () => openTray(null);
$('status').onclick = () => climate.tryAgain();
$('cooler').innerHTML = svg(icons.minus, 23); $('warmer').innerHTML = svg(icons.plus, 23); $('close').innerHTML = svg(icons.close, 18);

function nudge(by) {
  if (!climate.canSetTemperature) return;
  const next = climate.now.temperature + by;
  if (next < 16 || next > 30) return buzz(22);
  climate.setTemperature(next); buzz(7);
}
for (const [id, by] of [['cooler', -1], ['warmer', 1]]) {
  const b = $(id); let timer;
  const stop = () => clearTimeout(timer);
  b.onpointerdown = e => { if (e.button) return; nudge(by); timer = setTimeout(function again() { nudge(by); timer = setTimeout(again, 110); }, 450); };
  b.onpointerup = b.onpointerleave = b.onpointercancel = stop;
  b.onclick = e => { if (e.detail === 0) nudge(by); };                                     // from the keyboard
}

// Relative drag: the liquid never jumps to a stray touch, and a thumb can start anywhere.
{
  const glass = $('glass'); let from = null, moved = false;
  glass.onpointerdown = e => { if (from !== null || e.button) return; from = e.clientY; moved = false; glass.setPointerCapture(e.pointerId); };
  glass.onpointermove = e => {
    if (from === null || !climate.canSetTemperature) return;
    const dy = (e.clientY - from) / zoom;
    if (!moved && Math.abs(dy) < 4) return;
    moved = true;
    if (dragStart === null) { dragStart = climate.now.temperature; liquid.isHeld = true; }
    const raw = dragStart - dy / tube.perDegree, over = raw < 16 ? raw - 16 : raw > 30 ? raw - 30 : 0, inside = clamp(raw, 16, 30);
    liquid.target = inside + over / (1 + Math.abs(over) * 1.4) * .7;                     // past either end the liquid pushes back
    const next = Math.round(inside);
    if (next !== climate.now.temperature) { climate.setTemperature(next); buzz(next === 16 || next === 30 ? 22 : 7); } else sync();
  };
  glass.onpointerup = glass.onpointercancel = () => { from = null; if (dragStart === null) return; dragStart = null; liquid.isHeld = false; sync(); };
  glass.onkeydown = e => { const by = { ArrowUp: 1, ArrowRight: 1, ArrowDown: -1, ArrowLeft: -1 }[e.key]; if (by) { e.preventDefault(); nudge(by); } };
}

// MARK: The scale beside the glass, and the room on the other side

const lines = $('scale').getContext('2d'), face = '"SF Pro Rounded", ui-rounded, Nunito, system-ui, sans-serif';
const shown = { drag: 0, can: .16, room: null, gap: 0, dim: .35, wait: 0 };
let drawn = '';
function drawScale(dt) {
  const ease = (v, to, rate) => Math.abs(to - v) < .002 ? to : v + (to - v) * (1 - Math.exp(-rate * dt)), c = climate, dragging = dragStart !== null;
  shown.wait = dragging ? .5 : Math.max(0, shown.wait - dt);
  shown.drag = ease(shown.drag, dragging ? 1 : shown.wait > 0 ? shown.drag : 0, dragging ? 16 : 6);
  shown.can = ease(shown.can, c.canSetTemperature ? .42 : .16, 8);
  if (c.room !== null) shown.room = shown.room === null ? c.room : ease(shown.room, c.room, 5);
  shown.gap = ease(shown.gap, c.canControl && ['cooling', 'heating', 'drying'].includes(c.activity) ? .5 : 0, 8);
  shown.dim = ease(shown.dim, c.canControl ? .9 : .35, 8);
  const canvas = $('scale'), scale = Math.min(devicePixelRatio * zoom, 3), key = [W, H, scale, liquid.level.toFixed(2), ...Object.values(shown).slice(0, 5), c.room].join();
  if (key === drawn) return;
  drawn = key;
  if (canvas.width !== Math.round(W * scale)) canvas.width = Math.round(W * scale);
  if (canvas.height !== Math.round(H * scale)) canvas.height = Math.round(H * scale);
  const g = lines; g.setTransform(scale, 0, 0, scale, 0, 0); g.clearRect(0, 0, W, H); g.lineCap = 'round'; g.textBaseline = 'middle';
  const mark = (t, swell, alpha) => {
    const start = W / 2 - tube.radius - 14 - 3 * swell, end = start - 9 - 13 * swell, y = tube.y(t);
    g.globalAlpha = alpha * (.65 + .35 * swell); g.strokeStyle = '#fff'; g.lineWidth = 1.2 + .8 * swell;
    g.beginPath(); g.moveTo(start, y); g.lineTo(end, y); g.stroke(); return end;
  };
  const text = (s, x, y, size, weight, alpha) => { g.globalAlpha = alpha; g.fillStyle = '#fff'; g.font = `${weight} ${size}px ${face}`; g.fillText(s, x, y); };
  g.textAlign = 'center';
  for (let t = 16; t <= 30; t++) {
    const rest = (1 - shown.drag) * shown.can, big = [16, 20, 25, 30].includes(t);
    if (rest > .003) { const x = mark(t, big ? .3 : 0, rest); if (big) text(t, x - 14, tube.y(t), 13, 400, rest); }
    if (shown.drag > .003) {
      const near = Math.exp(-(((t - liquid.level) / 1.2) ** 2)), x = mark(t, near, shown.drag);
      if (t % 2 === 0) text(t, x - 18 - 5 * near, tube.y(t), 15 + 7 * near, 400, shown.drag * (.6 + .4 * near));
    }
  }
  if (shown.room !== null) {
    const x = W / 2 + tube.radius + 14, y = tube.y(clamp(shown.room, 16, 30.5)), to = tube.y(clamp(liquid.level, 16, 30));
    if (Math.abs(y - to) > 8 && shown.gap > .003) {
      const fade = g.createLinearGradient(0, y, 0, to); fade.addColorStop(0, '#fff'); fade.addColorStop(1, '#ffffff1a');
      g.globalAlpha = shown.gap * shown.dim; g.strokeStyle = fade; g.lineWidth = 1.2; g.beginPath(); g.moveTo(x + 1, y); g.lineTo(x + 1, to); g.stroke();
    }
    g.globalAlpha = shown.dim; g.strokeStyle = '#fff'; g.lineWidth = 2; g.beginPath(); g.moveTo(x + 1, y); g.lineTo(x + 15, y); g.stroke();
    g.textAlign = 'left'; text('Room', x + 25, y - 11, 13, 500, shown.dim * .7); text(`${c.room}°`, x + 25, y + 8, 19, 500, shown.dim);
  }
  g.globalAlpha = 1;
}

// MARK: Connecting

let leaving = false, seen = {};
function startPour() {
  if (pour) return;
  wake(); openTray(null); dragStart = null; liquid.isHeld = false;
  pour = new Pour(); leaving = false; seen = {};
  pour.onArrive = () => { beep(); buzz([30, 40, 30]); };
  Object.assign(liquid, { isOn: false, mode: 'cool', isLive: true, isDim: false, fan: .45 });
  homeUI.classList.remove('back'); homeUI.classList.add('gone'); homeUI.inert = true;
  pourUI.hidden = false; $('words').said0 = false; $('words').said = null; $('words').replaceChildren(); $('words').classList.add('off'); $('words').offsetWidth;
  showPour();
}
function finishPour() {
  pour = null; leaving = false; sync();
  for (const id of ['panel', 'answers', 'close']) $(id).classList.remove('on');
  setTimeout(() => { if (pour) return; pourUI.hidden = true; homeUI.classList.add('back'); homeUI.classList.remove('gone'); homeUI.inert = false; }, 300);
}
/** Only touches the page when something about the story has changed. */
function showPour() {
  const s = pour, key = [s.stage, s.isLocked, s.isAiming, s.signal, s.ranOut, s.isClosing, s.hasArrived, leaving].join();
  if (s.ticks !== seen.ticks) { if (s.ticks > (seen.ticks ?? 0)) buzz(5 + s.ticks); seen.ticks = s.ticks; }
  if (key === seen.key) return;
  if (s.isAiming && !seen.aiming) buzz(8);
  seen.key = key; seen.aiming = s.isAiming;
  const ready = s.stage === 'ready';
  const title = ready ? (s.ranOut ? 'None of those worked' : s.signal > 1 ? "Let's try another one" : 'Connect your AC') : s.stage === 'asking' ? 'Did your AC beep?' : 'Connected';
  const hint = s.stage === 'asking' ? `Signal ${s.signal} of ${Pour.signals}` : !ready ? '&nbsp;' : s.isLocked ? 'Hold it there' : s.isAiming ? 'Aim for the blue light'
    : s.ranOut ? 'Point again to start from the first signal' : s.signal > 1 ? `Point again to send signal ${s.signal} of ${Pour.signals}` : 'Hold the remote and point it at the AC';
  say($('words'), `<b>${title}</b><i>${hint}</i>`);
  const gone = leaving || s.isClosing || s.stage === 'home';
  $('words').classList.toggle('off', gone);
  $('panel').classList.toggle('on', s.stage === 'waking' && !gone);
  $('answers').classList.toggle('on', s.stage === 'asking' && !s.isClosing);
  $('close').classList.toggle('on', s.hasArrived && !s.isClosing && (ready || s.stage === 'asking'));
  $('grab').hidden = !ready || s.isClosing;
}
$('yes').onclick = () => {
  if (pour?.stage !== 'asking' || pour.isClosing) return;
  wake(); pour.answer(true); climate.pair(); whoosh(); buzz(20);
  const mine = pour; setTimeout(() => { if (pour === mine) leaving = true; }, 4300);
};
$('no').onclick = () => { if (!pour?.isClosing) pour?.answer(false); };
$('close').onclick = () => pour?.close();
{
  const grab = $('grab'); let from = null;
  const release = () => { from = null; if (pour) pour.isHolding = false; };
  grab.onpointerdown = e => { if (!pour || e.button || from) return; wake(); from = { x: e.clientX, y: e.clientY }; pour.drag = { x: 0, y: 0 }; pour.isHolding = true; grab.setPointerCapture(e.pointerId); };
  grab.onpointermove = e => { if (from && pour) pour.drag = { x: (e.clientX - from.x) / zoom, y: (e.clientY - from.y) / zoom }; };
  grab.onpointerup = grab.onpointercancel = grab.onlostpointercapture = release;
  grab.onclick = e => { if (e.detail === 0) { wake(); pour?.sendAtOnce(); } };            // from the keyboard, where pointing is awkward
}

// MARK: Connection sheet

const sheet = $('sheet'), shade = Object.assign(document.createElement('div'), { id: 'shade' });
$('link').onclick = () => { if (!climate.isPaired) return startPour(); openTray(null); sheet.before(shade); sheet.show(); homeUI.inert = true; };
const closeSheet = () => { sheet.close(); shade.remove(); homeUI.inert = false; };
shade.onclick = $('done').onclick = closeSheet;
$('again').onclick = () => { wake(); closeSheet(); startPour(); };
addEventListener('keydown', e => { if (e.key === 'Escape') { if (sheet.open) closeSheet(); else if (tray) openTray(null); else pour?.close(); } });
for (const id of ['good', 'weak', 'none']) {
  const b = document.createElement('button'); b.role = 'radio'; b.dataset.id = id; b.textContent = id[0].toUpperCase() + id.slice(1); b.onclick = () => climate.setSignal(id); $('signals').append(b);
}

// MARK: Running

document.addEventListener('contextmenu', e => e.preventDefault());
// Android shares the phone's tilt freely, so the liquid leans with it. iPhones ask first, which isn't worth interrupting for.
if (typeof DeviceMotionEvent !== 'undefined' && !DeviceMotionEvent.requestPermission) {
  addEventListener('devicemotion', e => { const a = e.accelerationIncludingGravity; if (a?.x != null && a.y != null) liquid.lean = clamp(a.x / Math.max(Math.abs(a.y), 3.4), -1.1, 1.1); });
}
climate.onChange = sync; reduced.onchange = sync;
setInterval(() => { if (climate.now.offAt) tiles(); }, 1000);

// Add ?check to the address to see how the phone is drawing it.
const ask = new URLSearchParams(location.search), faults = [];
addEventListener('error', e => faults.push(e.message)); addEventListener('unhandledrejection', e => faults.push(String(e.reason)));
if (ask.has('check')) {
  const box = document.body.appendChild(Object.assign(document.createElement('pre'), { id: 'check' }));
  setInterval(() => { box.textContent = [`${picture?.kind || 'nothing'} · ${picture?.rate ?? 0} fps · quality ${(picture?.quality ?? 0).toFixed(2)}`, `${innerWidth} × ${innerHeight} @${devicePixelRatio} · reduced motion ${reduced.matches ? 'on' : 'off'}`,
    picture?.gpu, navigator.userAgent, picture?.trouble.trim(), ...faults].filter(Boolean).join('\n'); }, 500);
}

let last = performance.now(); const began = last;
function frame(now) {
  requestAnimationFrame(frame);
  const dt = Math.max(0, (now - last) / 1000); last = now;
  if (pour) { pour.step(dt, liquid, W, H); showPour(); }
  liquid.step(dt);
  picture.draw(W, H, zoom, Math.max(0, now - began) / 1000, liquid, pour);
  picture.pace(dt);
  if (!pour || !homeUI.classList.contains('gone') || pour.lift === 1) drawScale(dt);
  if (pour?.stage === 'home') finishPour();
}
try {
  tube = new TubeLayout(W, H); layout(); picture = new Picture($('scene'), ask.get('draw')); sync();
  document.fonts?.ready.then(() => { drawn = ''; });
  requestAnimationFrame(frame);
} catch (error) {
  console.error(error); faults.push(error.message);
  phone.innerHTML = '<p class="sorry">This browser can\'t draw Thermo. Please try the latest Chrome, Safari or Edge.</p>';
}
