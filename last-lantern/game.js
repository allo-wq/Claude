"use strict";
(() => {
const $ = id => document.getElementById(id);
const view = $("view"), ctx = view.getContext("2d", { alpha: false });
const world = Art.canvas(480, 270), w = world.getContext("2d"), dark = Art.canvas(480, 270), l = dark.getContext("2d");
const W = 1000, H = 760, EDGE = 46, TAU = Math.PI * 2;
const TEST = location.hash === "#test";
const rand = (a, b) => a + Math.random() * (b - a), clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y), pick = a => a[Math.random() * a.length | 0];

// ---------- the clearing ----------
const ground = Art.ground(W, H), trees = [1, 2, 3, 4, 5].map(i => Art.tree(i * 17)), graves = [1, 2, 3, 4, 5, 6].map(i => Art.grave(i * 5));
const props = [];
{
  const r = Art.rng(77), far = (x, y, d) => props.every(p => Math.hypot(p.x - x, p.y - y) > d);
  for (let x = 14; x < W; x += 34) { props.push({ x: x + r() * 12, y: 26 + r() * 16, img: trees[r() * 5 | 0], rad: 0 }); props.push({ x: x + r() * 12, y: H - 10 + r() * 14, img: trees[r() * 5 | 0], rad: 0 }); }
  for (let y = 60; y < H - 20; y += 38) { props.push({ x: 14 + r() * 14, y: y + r() * 10, img: trees[r() * 5 | 0], rad: 0 }); props.push({ x: W - 14 - r() * 14, y: y + r() * 10, img: trees[r() * 5 | 0], rad: 0 }); }
  for (let i = 0; i < 260; i++) {
    const x = 90 + r() * (W - 180), y = 110 + r() * (H - 190); if (Math.hypot(x - W / 2, y - H / 2) < 105) continue;
    const t = r() < .4; if (props.length < 150 && far(x, y, t ? 78 : 34)) props.push({ x, y, img: t ? trees[r() * 5 | 0] : graves[r() * 6 | 0], rad: t ? 7 : 6 });
  }
}
const BRAZIERS = [[250, 200], [750, 200], [250, 570], [750, 570]];
for (const [x, y] of BRAZIERS) for (let i = props.length - 1; i >= 0; i--) if (props[i].rad && Math.hypot(props[i].x - x, props[i].y - y) < 46) props.splice(i, 1);

// ---------- settings and best run ----------
const store = { get(k, d) { try { return JSON.parse(localStorage.getItem("ll:" + k)) ?? d; } catch { return d; } }, set(k, v) { try { localStorage.setItem("ll:" + k, JSON.stringify(v)); } catch {} } };
const settings = Object.assign({ sfx: 7, music: 6, shake: 7 }, store.get("settings", {}));
function applySettings() { Sound.vol.sfx = settings.sfx / 10; Sound.vol.music = settings.music / 10; Sound.apply(); }
applySettings();

// ---------- rules ----------
const FOES = {
  creeper: { hp: 20, speed: 31, hurt: 11, r: 7, score: 10, embers: 1, eye: "#ffd0f0", eyes: [[-3, -12], [2, -12]] },
  moth: { hp: 9, speed: 66, hurt: 6, r: 6, score: 15, embers: 1, eye: "#ff7a5a", eyes: [[-2, -7], [1, -7]], flies: 1 },
  spitter: { hp: 32, speed: 27, hurt: 9, r: 8, score: 25, embers: 2, eye: "#8affdc", eyes: [[-4, -14], [-1, -16], [2, -14]] },
  brute: { hp: 120, speed: 24, hurt: 24, r: 14, score: 60, embers: 5, eye: "#ff5a6a", eyes: [[-7, -22], [4, -22]], big: 2 },
  snuffer: { hp: 540, speed: 27, hurt: 26, r: 21, score: 600, embers: 14, eye: "#d8a8ff", eyes: [[-10, -34], [6, -34]], big: 4, boss: "The Snuffer" },
  night: { hp: 1700, speed: 30, hurt: 32, r: 29, score: 2000, embers: 24, eye: "#ff9ad8", eyes: [[-14, -48], [-5, -54], [2, -54], [10, -48]], big: 4, boss: "The Long Night" }
};
const GIFTS = [
  ["wick", "Wider Wick", "Hold 25 more light, and fill 25 now", 4, s => { s.max += 25; s.light += 25; }],
  ["keen", "Keen Spark", "Sparks hit 35% harder", 5, s => { s.dmg *= 1.35; }],
  ["twin", "Twin Flame", "Throw one more spark, each throw costs a little more", 3, s => { s.count++; s.cost += .35; }],
  ["quick", "Quick Hands", "Throw sparks 22% faster", 4, s => { s.rate *= 1.22; }],
  ["thrift", "Thrifty Oil", "Sparks cost 25% less light", 4, s => { s.cost *= .75; }],
  ["reach", "Long Reach", "Embers fly to you from much further", 2, s => { s.magnet *= 1.8; }],
  ["fleet", "Fleet Foot", "Walk 14% faster", 3, s => { s.speed *= 1.14; }],
  ["pierce", "Threading Spark", "Sparks pass through one more shade", 3, s => { s.pierce++; }],
  ["sear", "Searing Light", "Shades inside your light burn", 4, s => { s.sear += 6; }],
  ["ember", "Rich Embers", "Embers give 30% more light", 3, s => { s.rich *= 1.3; }],
  ["burst", "Sunburst", "Flares reach further and hit 50% harder", 3, s => { s.flareR *= 1.25; s.flareD *= 1.5; }],
  ["ghost", "Ghost Step", "Dash sooner, and leave fire behind you", 2, s => { s.dashCd *= .72; s.trail++; }],
  ["stone", "Kind Stones", "Braziers cost half as much and burn longer", 2, s => { s.brCost *= .5; s.brTime *= 1.5; }],
  ["second", "Second Flame", "Once, when your light dies, it catches again", 1, s => { s.second++; }]
];
const NAMES = ["", "First Dark", "Wings", "The Hungry Path", "Ink", "The Snuffer", "Heavy Steps", "A Sky of Moths", "No Moon", "The Last Hour", "The Long Night"];
const LAST = 10;

// ---------- state ----------
let G, state = "title", clock = 0, VW = 480, VH = 270, S = 4;
const cam = { x: W / 2, y: H / 2, shake: 0 };
const aim = { x: 60, y: 0 };      // reticle, relative to the screen's middle, in game pixels
let device = "keys";

function fresh() {
  return {
    p: { x: W / 2, y: H / 2 + 20, vx: 0, vy: 0, inv: 0, dash: 0, dashT: 0, dx: 1, dy: 0, face: 1, step: 0, fire: 0, flare: 0 },
    s: { max: 100, light: 80, dmg: 10, count: 1, cost: 1.1, rate: 5, magnet: 34, speed: 78, pierce: 0, sear: 0, rich: 1, flareR: 92, flareD: 34, dashCd: 1.5, trail: 0, brCost: 14, brTime: 16, second: 0 },
    foes: [], sparks: [], blots: [], embers: [], bits: [], fires: [], rings: [], texts: [],
    br: BRAZIERS.map(([x, y]) => ({ x, y, t: 0 })),
    wave: 0, queue: [], qt: 0, calm: 0, endless: false, score: 0, kills: 0, time: 0, got: {}, dawn: 0, stop: 0, dying: 0, ghost: 80, tip: 0
  };
}
const reach = () => 24 + 86 * Math.pow(Math.max(0, G.s.light) / 100, .8);
const FLOOR = 6;   // attacks never spend the last of your light

function planWave(n) {
  const q = [], add = (k, c) => { for (let i = 0; i < c; i++) q.push(k); }, e = Math.max(0, n - LAST);
  add("creeper", 7 + n * 3 + Math.max(0, n - 5) * 2 + e * 3);
  if (n >= 2) add("moth", (n === 2 || n === 7 ? 10 : 2) + n + (n === 7 ? 10 : 0) + e * 2);
  if (n >= 4) add("spitter", n - 2 + e);
  if (n >= 6) add("brute", n - 4 + e);
  if (n === 3) add("creeper", 6);
  for (let i = q.length - 1; i > 0; i--) { const j = Math.random() * (i + 1) | 0; [q[i], q[j]] = [q[j], q[i]]; }
  if (n === 5) { q.length = 12; q.unshift("snuffer"); }
  if (n === 10) { q.length = 26; q.unshift("night"); }
  if (e && e % 5 === 0) q.unshift(e % 10 ? "snuffer" : "night");
  return q;
}
function startWave() {
  G.wave++; G.queue = planWave(G.wave); G.qt = 1.6; G.calm = 0; state = "play";
  banner(G.wave <= LAST ? NAMES[G.wave] : "Night " + G.wave); Sound.play("wave"); Sound.mood.fight = G.wave % 5 === 0 ? 2 : 1;
}
function spawn(kind, x, y) {
  const F = FOES[kind], scale = 1 + Math.max(0, G.wave - 1) * .05 + Math.max(0, G.wave - 5) * .07 + Math.max(0, G.wave - LAST) * .12;
  if (x === undefined) {
    const a = rand(0, TAU), d = Math.max(VW, VH * 1.5) * .5 + rand(0, 40);
    x = G.p.x + Math.cos(a) * d; y = G.p.y + Math.sin(a) * d;
    if (x < 10 || x > W - 10) x = G.p.x - Math.cos(a) * d;
    if (y < 10 || y > H - 10) y = G.p.y - Math.sin(a) * d;
    x = clamp(x, 10, W - 10); y = clamp(y, 20, H - 10);
  }
  const hp = F.hp * (F.boss ? 1 + Math.max(0, G.wave - LAST) * .1 : scale);
  const f = { kind, F, x, y, hp, max: hp, kx: 0, ky: 0, t: rand(0, 9), flash: 0, act: rand(1.5, 3), burn: 0, mode: "", born: .5 };
  G.foes.push(f); if (F.boss) { Sound.play("roar"); shake(6); } return f;
}

// ---------- effects ----------
const shake = n => { cam.shake = Math.min(12, cam.shake + n); };
function bits(x, y, n, color, sp = 70, glow = false, life = .5) { for (let i = 0; i < n && G.bits.length < 500; i++) { const a = rand(0, TAU), v = rand(.2, 1) * sp; G.bits.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, t: rand(.5, 1) * life, color, glow, s: Math.random() < .3 ? 2 : 1 }); } }
let bannerT = 0;
function banner(t) { $("banner").textContent = t; $("banner").classList.add("on"); bannerT = 2.2; }
function rumble(ms, a) { const p = pad(); p?.vibrationActuator?.playEffect?.("dual-rumble", { duration: ms, strongMagnitude: a, weakMagnitude: a * .6 })?.catch?.(() => {}); }

// ---------- combat ----------
function harm(f, d, kx = 0, ky = 0) {
  if (f.hp <= 0) return;
  f.hp -= d; f.flash = .09; const m = f.F.big ? 1 / (f.F.big * 2) : 1; f.kx += kx * m; f.ky += ky * m;
  // bosses shed embers as they are hurt, or no lantern could hold enough light to fell one
  if (f.F.boss) for (f.shed = (f.shed || 0) + d; f.shed >= 38 && f.hp > 0; f.shed -= 38) { const a = rand(0, TAU); G.embers.push({ x: f.x, y: f.y - 8, vx: Math.cos(a) * 190, vy: Math.sin(a) * 190, t: 12, v: 3.6 }); }
  if (f.hp > 0) { Sound.play("hit"); return; }
  G.kills++; G.score += f.F.score * (1 + (G.wave - 1) * .1) | 0; Sound.play("die");
  const c = f.F.big || 1; bits(f.x, f.y - 6, 12 * c, "#8f7fc0", 60 + c * 15); bits(f.x, f.y - 6, 5 * c, f.F.eye, 90, true);
  G.rings.push({ x: f.x, y: f.y - 6, r: 3, max: 6 + c * 7, t: .18, life: .18 });
  if (c > 1) { shake(c * 2); G.stop = .05 * c; }
  for (let i = 0; i < f.F.embers; i++) G.embers.push({ x: f.x, y: f.y - 4, vx: rand(-50, 50) * Math.sqrt(c), vy: rand(-50, 50) * Math.sqrt(c), t: 14, v: 3.6 });
  if (f.F.boss) { for (const o of G.foes) if (o !== f && o.hp > 0) harm(o, 9999); G.queue.length = 0; Sound.play("roar"); }
}
function wound(d, from) {
  const p = G.p; if (p.inv > 0 || G.dying || G.dawn) return;
  G.s.light -= d; p.inv = .8; shake(3 + d * .15); G.stop = .06; rumble(140, .7); Sound.play("hurt");
  const a = Math.atan2(p.y - from.y, p.x - from.x); p.vx += Math.cos(a) * 170; p.vy += Math.sin(a) * 170;
  bits(p.x, p.y - 8, 14, "#ffb648", 110, true); hurtFlash = .25;
  if (G.s.light > 0) return;
  if (G.s.second > 0) { G.s.second--; G.s.light = 45; p.inv = 2; blast(120, 60); banner("Second Flame"); return; }
  G.s.light = 0; G.dying = 1.8; Sound.play("out"); Sound.mood.fight = 0; Sound.mood.low = false;
}
let hurtFlash = 0;
function blast(R, D) {
  const p = G.p; Sound.play("flare"); shake(7); rumble(200, .9);
  G.rings.push({ x: p.x, y: p.y - 6, r: 8, max: R, t: .4, life: .4, hot: 1 }); bits(p.x, p.y - 8, 46, "#ffd98a", R * 2.1, true, .6);
  for (const f of G.foes) { const d = Math.hypot(f.x - p.x, f.y - p.y); if (d < R + f.F.r) { const a = Math.atan2(f.y - p.y, f.x - p.x); harm(f, D, Math.cos(a) * 260, Math.sin(a) * 260); } }
  G.blots = G.blots.filter(b => dist(b, p) > R);
}
function shoot(a) {
  const { s, p } = G; if (s.light - s.cost < FLOOR) { Sound.play("fizzle"); bits(p.x + p.face * 7, p.y - 7, 3, "#8a8b86", 25); return; }
  s.light -= s.cost; Sound.play("spark");
  for (let i = 0; i < s.count; i++) { const b = a + (i - (s.count - 1) / 2) * .13 + rand(-.02, .02); G.sparks.push({ x: p.x + Math.cos(a) * 9, y: p.y - 7 + Math.sin(a) * 8, vx: Math.cos(b) * 270, vy: Math.sin(b) * 270, t: .85, left: s.pierce, hit: new Set }); }
  p.vx -= Math.cos(a) * 7; p.vy -= Math.sin(a) * 7;
}

// ---------- input: devices feed actions, the game reads only actions ----------
const keys = new Set, tapped = new Set; let mouseFire = false, locked = false, wantLock = false, padHeld = [], padTap = [];
const KEYNAMES = { keys: { flare: "Right click", dash: "Space", brazier: "E" }, pad: { flare: "Left trigger", dash: "Bottom button", brazier: "Left button" }, touch: { flare: "Button:", dash: "Button:", brazier: "Tap Kindle" } };
const HELP = [["Move", "W A S D", "Left stick", "Drag, left side"], ["Aim", "Mouse", "Right stick", "Drag, right side"], ["Throw sparks", "Left click, hold", "Right trigger", "Drag, right side"], ["Flare", "Right click or Q", "Left trigger", "Flare button"], ["Dash", "Space", "Bottom button", "Dash button"], ["Light a brazier", "E", "Left button", "Kindle button"], ["Pause", "Esc or P", "Right middle button", "Pause button"]];
function setDevice(d) {
  if (d === device && $("keys").innerHTML) return; device = d;
  $("keys").innerHTML = $("keys2").innerHTML = HELP.map(h => `<span>${h[0]}</span><b>${d === "pad" ? h[2] : d === "touch" ? h[3] : h[1]}</b>`).join("");
  document.body.classList.toggle("touch", d === "touch");
  document.querySelectorAll("[data-key]").forEach(b => b.textContent = KEYNAMES[d][b.dataset.key]);
}
const pad = () => { try { return [...navigator.getGamepads()].find(p => p && p.connected && p.mapping === "standard"); } catch { return null; } };
const stick = (x, y) => { const m = Math.hypot(x, y); if (m < .15) return [0, 0, 0]; const k = Math.min(1, (m - .15) / .85); return [x / m * k, y / m * k, k]; };
function lock() { if (TEST || device !== "keys" || document.pointerLockElement) return; try { view.requestPointerLock()?.catch?.(() => {}); } catch {} }
function unlock() { wantLock = false; if (document.pointerLockElement) document.exitPointerLock(); }

addEventListener("keydown", e => {
  Sound.wake(); setDevice("keys"); if (["Space", "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Tab"].includes(e.code)) e.preventDefault();
  if (e.repeat) return; keys.add(e.code); tapped.add(e.code);
  if (state === "play") { if (e.code === "Escape" || e.code === "KeyP") pause(); return; }
  const m = { ArrowUp: [0, -1], KeyW: [0, -1], ArrowDown: [0, 1], KeyS: [0, 1], ArrowLeft: [-1, 0], KeyA: [-1, 0], ArrowRight: [1, 0], KeyD: [1, 0] }[e.code];
  if (m) nav(...m); else if (e.code === "Enter" || e.code === "Space") { e.preventDefault(); press(); } else if (e.code === "Escape" || e.code === "KeyP") goBack();
});
addEventListener("keyup", e => keys.delete(e.code));
addEventListener("mousedown", e => { if (performance.now() - touched < 900) return; Sound.wake(); setDevice("keys"); if (state !== "play") return; if (!document.pointerLockElement) lock(); if (e.button === 0) mouseFire = true; if (e.button === 2) tapped.add("flare"); });
addEventListener("mouseup", e => { if (e.button === 0) mouseFire = false; });
addEventListener("contextmenu", e => e.preventDefault());
addEventListener("mousemove", e => {
  if (performance.now() - touched < 900) return;
  const k = devicePixelRatio / S;
  if (document.pointerLockElement) { aim.x += e.movementX * k; aim.y += e.movementY * k; } else { aim.x = e.clientX * k - VW / 2; aim.y = e.clientY * k - VH / 2; }
  aim.x = clamp(aim.x, -VW / 2 + 4, VW / 2 - 4); aim.y = clamp(aim.y, -VH / 2 + 4, VH / 2 - 4);
  if (Math.abs(e.movementX) + Math.abs(e.movementY) > 2) setDevice("keys");
});
document.addEventListener("pointerlockchange", () => { const now = !!document.pointerLockElement; if (locked && !now && state === "play") pause(); locked = now; });
addEventListener("blur", () => { keys.clear(); mouseFire = false; if (state === "play" && !TEST) pause(); });
document.addEventListener("visibilitychange", () => { if (document.hidden && state === "play") pause(); });

// touch: the left half of the screen is a move stick, the right half aims and throws
let touched = -1e9; const T = { L: null, R: null };
const axis = t => { const d = Math.hypot(t.x - t.x0, t.y - t.y0), m = 46; return d < 6 ? [0, 0, 0] : [(t.x - t.x0) / d * Math.min(1, d / m), (t.y - t.y0) / d * Math.min(1, d / m), Math.min(1, d / m)]; };
addEventListener("touchstart", e => {
  touched = performance.now(); Sound.wake(); setDevice("touch"); const b = e.target.closest?.("[data-tap]");
  if (b) { e.preventDefault(); if (state !== "play") return; if (b.dataset.tap === "pause") pause(); else tapped.add(b.dataset.tap); return; }
  if (state !== "play" || e.target.closest?.("button, input")) return; e.preventDefault();
  for (const t of e.changedTouches) T[t.clientX < innerWidth / 2 ? "L" : "R"] = { id: t.identifier, x0: t.clientX, y0: t.clientY, x: t.clientX, y: t.clientY };
}, { passive: false });
addEventListener("touchmove", e => { touched = performance.now(); for (const t of e.changedTouches) for (const k of ["L", "R"]) if (T[k]?.id === t.identifier) { T[k].x = t.clientX; T[k].y = t.clientY; } }, { passive: true });
for (const n of ["touchend", "touchcancel"]) addEventListener(n, e => { touched = performance.now(); for (const t of e.changedTouches) for (const k of ["L", "R"]) if (T[k]?.id === t.identifier) T[k] = null; });

let padNav = 0;
function readPad(dt) {
  const p = pad(); padTap = []; if (!p) { padHeld = []; return null; }
  const now = p.buttons.map(b => b.pressed || b.value > .4); padTap = now.map((v, i) => v && !padHeld[i]); padHeld = now;
  const L = stick(p.axes[0], p.axes[1]), R = stick(p.axes[2], p.axes[3]);
  if (padTap.some(Boolean) || L[2] > .5 || R[2] > .5) { setDevice("pad"); if (padTap.some(Boolean)) Sound.wake(); }
  if (state !== "play") {
    padNav -= dt; const dx = (now[15] ? 1 : 0) - (now[14] ? 1 : 0) || (Math.abs(L[0]) > .5 ? Math.sign(L[0]) : 0), dy = (now[13] ? 1 : 0) - (now[12] ? 1 : 0) || (Math.abs(L[1]) > .5 ? Math.sign(L[1]) : 0);
    if (!dx && !dy) padNav = 0; else if (padNav <= 0) { nav(dx, dy); padNav = .22; }
    if (padTap[0]) press(); else if (padTap[1]) goBack(); else if (padTap[9] && state === "pause") resume();
    padTap = [];
  } else if (padTap[9]) { pause(); padTap = []; }
  return { L, R, fire: now[7] };
}
let bot = null;
function actions(pd) {
  if (bot) return bot(G);
  const on = (...k) => k.some(c => keys.has(c)) ? 1 : 0;
  let mx = on("KeyD", "ArrowRight") - on("KeyA", "ArrowLeft"), my = on("KeyS", "ArrowDown") - on("KeyW", "ArrowUp");
  const m = Math.hypot(mx, my); if (m) { mx /= m; my /= m; }
  if (pd && pd.L[2]) { mx = pd.L[0]; my = pd.L[1]; }
  if (pd && pd.R[2]) { const a = Math.atan2(pd.R[1], pd.R[0]); aim.x = G.p.x - cam.x + Math.cos(a) * 80; aim.y = G.p.y - 7 - cam.y + Math.sin(a) * 80; }
  let touchFire = false;
  if (T.L) [mx, my] = axis(T.L);
  if (T.R) { const q = axis(T.R); if (q[2] > .2) { touchFire = true; aim.x = G.p.x - cam.x + q[0] / q[2] * 70; aim.y = G.p.y - 7 - cam.y + q[1] / q[2] * 70; } }
  else if (device === "touch" && (mx || my)) { const m = Math.hypot(mx, my); aim.x = G.p.x - cam.x + mx / m * 50; aim.y = G.p.y - 7 - cam.y + my / m * 50; }
  const act = { mx, my, a: Math.atan2(cam.y + aim.y - (G.p.y - 7), cam.x + aim.x - G.p.x), fire: mouseFire || touchFire || pd?.fire, flare: tapped.has("flare") || tapped.has("KeyQ") || padTap[6] || padTap[4], dash: tapped.has("Space") || tapped.has("dash") || padTap[0], use: tapped.has("KeyE") || tapped.has("use") || padTap[2] };
  return act;
}

// ---------- update ----------
function update(dt, act) {
  const { p, s } = G; G.time += dt;
  if (G.dying) { G.dying -= dt; stepBits(dt); if (G.dying <= 0) finish(false); return; }
  if (G.dawn) { G.dawn += dt; stepBits(dt); pullEmbers(dt, true); if (Math.random() < .4) G.bits.push({ x: p.x + rand(-200, 200), y: p.y + rand(-110, 110), vx: 4, vy: -16, t: 1.4, color: "#ffe39a", glow: true, s: 1 }); if (G.dawn > 5.5) finish(true); return; }

  // the keeper
  p.inv -= dt; p.dash -= dt; p.fire -= dt; p.flare -= dt;
  if (act.dash && p.dash <= 0) { const m = Math.hypot(act.mx, act.my); p.dx = m ? act.mx / m : Math.cos(act.a); p.dy = m ? act.my / m : Math.sin(act.a); p.dashT = .17; p.dash = s.dashCd; p.inv = Math.max(p.inv, .27); Sound.play("dash"); }
  if (p.dashT > 0) {
    p.dashT -= dt; p.x += p.dx * 330 * dt; p.y += p.dy * 330 * dt; G.bits.push({ x: p.x, y: p.y - 7, vx: 0, vy: 0, t: .22, color: "#ffb648", glow: true, s: 2 });
    if (s.trail && (!G.fires.length || dist(G.fires[G.fires.length - 1], p) > 9)) G.fires.push({ x: p.x, y: p.y, t: 1.1 + s.trail * .6 });
  }
  p.x += (act.mx * s.speed + p.vx) * dt; p.y += (act.my * s.speed + p.vy) * dt; p.vx *= Math.exp(-7 * dt); p.vy *= Math.exp(-7 * dt);
  p.step = act.mx || act.my ? p.step + dt * 9 : 0; p.face = Math.cos(act.a) >= 0 ? 1 : -1; p.a = act.a;
  for (const o of props) if (o.rad) push(p, o, o.rad + 4);
  for (const b of G.br) push(p, b, 11);
  p.x = clamp(p.x, EDGE, W - EDGE); p.y = clamp(p.y, EDGE + 22, H - EDGE);
  if (act.fire && p.fire <= 0) { p.fire = 1 / s.rate; shoot(act.a); }
  if (act.flare && p.flare <= 0) { if (s.light - 16 >= FLOOR) { s.light -= 16; p.flare = 1.2; blast(s.flareR, s.flareD); } else Sound.play("fizzle"); }
  if (s.light < 28) s.light = Math.min(28, s.light + 2.2 * dt);
  s.light = Math.min(s.max, s.light); Sound.mood.low = s.light < 25;

  // braziers
  let near = null;
  for (const b of G.br) { if (b.t > 0) b.t -= dt; if (Math.hypot(b.x - p.x, b.y - p.y) < 30) near = b; }
  if (near && near.t <= 0) {
    const ok = s.light - s.brCost >= FLOOR; prompt = ok ? `${KEYNAMES[device].brazier}: give ${Math.ceil(s.brCost)} light` : "Not enough light to share";
    if (act.use && ok) { s.light -= s.brCost; near.t = s.brTime; Sound.play("kindle"); bits(near.x, near.y - 12, 30, "#ffb648", 90, true, .8); G.rings.push({ x: near.x, y: near.y - 6, r: 5, max: 74, t: .45, life: .45, hot: 1 }); }
  } else prompt = "";

  // arrivals
  if (G.queue.length) {
    G.qt -= dt; const cap = 16 + G.wave * 3;
    if (G.qt <= 0 && G.foes.length < cap) { const n = Math.min(G.queue.length, 1 + (Math.random() * (1 + G.wave / 4) | 0)); for (let i = 0; i < n; i++) spawn(G.queue.shift()); G.qt = Math.max(.35, 1.5 - G.wave * .1) * n * rand(.7, 1.3); }
  }

  // shades
  const R = reach();
  for (const f of G.foes) {
    f.t += dt; f.flash -= dt; f.born -= dt; const F = f.F, d = Math.hypot(f.x - p.x, f.y - p.y) || 1, a = Math.atan2(p.y - f.y, p.x - f.x);
    let inBr = null; for (const b of G.br) if (b.t > 0 && Math.hypot(b.x - f.x, b.y - f.y) < 70) inBr = b;
    f.lit = d < R || !!inBr;
    let sp = F.speed * (1 + G.wave * .022) * (F.flies || F.boss ? 1 : f.lit ? .62 : 1.45), ma = a;
    f.burn += dt; if (f.burn > .3) { const dps = (d < R ? s.sear : 0) + (inBr ? 16 : 0) + (G.fires.some(q => Math.hypot(q.x - f.x, q.y - f.y) < 11 + F.r) ? 40 : 0); if (dps) { harm(f, dps * f.burn); bits(f.x, f.y - 8, 1, "#ffb648", 20, true); } f.burn = 0; if (f.hp <= 0) continue; }
    if (f.kind === "moth") { ma += Math.sin(f.t * 5) * .9; if (f.act > 0) f.act -= dt; else f.act = 0; }
    if (f.kind === "spitter") { if (d < 95) ma += Math.PI; else if (d < 130) ma += Math.PI / 2; f.act -= dt; if (f.act <= 0 && d < 210) { f.act = rand(2.2, 3.4); spit(f, a, 74); } }
    if (F.boss) sp = boss(f, dt, d, a, sp);
    f.x += (Math.cos(f.ma ?? ma) * sp + f.kx) * dt; f.y += (Math.sin(f.ma ?? ma) * sp + f.ky) * dt; f.kx *= Math.exp(-8 * dt); f.ky *= Math.exp(-8 * dt);
    if (F.boss) { f.x = clamp(f.x, 40, W - 40); f.y = clamp(f.y, 60, H - 30); }
    if (d < F.r + 4 && Math.abs(f.y - p.y) < F.r + 3 && f.born < 0) { if (f.kind === "moth" && p.inv <= 0) f.kx = -Math.cos(a) * 200, f.ky = -Math.sin(a) * 200; wound(F.hurt, f); }
  }
  // keep them from stacking up
  for (let i = 0; i < G.foes.length; i++) for (let j = i + 1; j < G.foes.length; j++) { const A = G.foes[i], B = G.foes[j], m = (A.F.r + B.F.r) * .85, dx = B.x - A.x, dy = B.y - A.y; if (Math.abs(dx) < m && Math.abs(dy) < m) { const q = Math.hypot(dx, dy) || 1; if (q < m) { const k = (m - q) / q * .5, wa = (B.F.big || 1) / ((A.F.big || 1) + (B.F.big || 1)); A.x -= dx * k * wa; A.y -= dy * k * wa; B.x += dx * k * (1 - wa); B.y += dy * k * (1 - wa); } } }

  // sparks
  for (const b of G.sparks) {
    b.t -= dt; b.x += b.vx * dt; b.y += b.vy * dt; if (Math.random() < .5) G.bits.push({ x: b.x, y: b.y, vx: rand(-8, 8), vy: rand(-8, 8), t: .22, color: "#d9702b", glow: true, s: 1 });
    for (const f of G.foes) if (f.hp > 0 && !b.hit.has(f) && Math.abs(b.x - f.x) < f.F.r + 2 && b.y < f.y + 4 && b.y > f.y - Art.foes[f.kind].h - 1) { b.hit.add(f); harm(f, s.dmg, b.vx * .3, b.vy * .3); bits(b.x, b.y, 4, "#fff2c0", 60, true, .25); if (b.left-- <= 0) { b.t = 0; break; } }
    if (b.t > 0) for (const q of G.blots) if (dist(b, q) < 7) { q.t = 0; b.t = 0; bits(q.x, q.y, 6, "#6fb3a6", 50); break; }
  }
  for (const q of G.blots) { q.t -= dt; q.x += q.vx * dt; q.y += q.vy * dt; if (q.t > 0 && Math.hypot(q.x - p.x, q.y - p.y + 7) < 8 && p.inv <= 0) { q.t = 0; wound(q.d, q); } }
  for (const q of G.fires) { q.t -= dt; if (Math.random() < .25) G.bits.push({ x: q.x + rand(-3, 3), y: q.y, vx: 0, vy: -26, t: .35, color: "#ffb648", glow: true, s: 1 }); }
  pullEmbers(dt, G.calm > 0); stepBits(dt);
  G.foes = G.foes.filter(f => f.hp > 0); G.sparks = G.sparks.filter(b => b.t > 0); G.blots = G.blots.filter(b => b.t > 0); G.fires = G.fires.filter(b => b.t > 0);

  // the end of a wave
  if (!G.foes.length && !G.queue.length && !G.dying) {
    if (!G.calm) {
      G.calm = .001; G.blots = []; Sound.mood.fight = 0;
      if (G.wave === LAST && !G.endless) { G.dawn = .001; Sound.mood.dawn = true; Sound.mood.low = false; banner("Dawn"); Sound.play("clear"); return; }
      Sound.play("clear"); banner("The dark draws back");
    }
    G.calm += dt; if (G.calm > 2) { s.light = Math.min(s.max, s.light + 12); choose(); }
  }
}
function push(p, o, m) { const dx = p.x - o.x, dy = p.y - o.y, d = Math.hypot(dx, dy); if (d < m && d > 0) { p.x = o.x + dx / d * m; p.y = o.y + dy / d * m; } }
function spit(f, a, v, d = 10) { G.blots.push({ x: f.x, y: f.y - f.F.r, vx: Math.cos(a) * v, vy: Math.sin(a) * v, t: 4.5, d }); Sound.play("spit"); }
function boss(f, dt, d, a, sp) {
  f.act -= dt; const rage = f.hp < f.max * .5, night = f.kind === "night";
  if (f.mode === "wind") { if (f.act <= 0) { f.mode = "charge"; f.ma = a; f.act = night ? .95 : .8; Sound.play("dash"); } return 0; }
  if (f.mode === "charge") { if (f.act <= 0) { f.mode = ""; f.ma = undefined; f.act = rage ? 1.2 : 2; } return night ? 235 : 205; }
  if (f.act <= 0) {
    const k = Math.random();
    if (k < .4) { f.mode = "wind"; f.act = rage ? .55 : .8; Sound.play("roar"); }
    else if (k < .78 || G.foes.length > 14) { const n = (night ? 14 : 10) + (rage ? 4 : 0), o = rand(0, TAU); for (let i = 0; i < n; i++) spit(f, o + i / n * TAU, 66, 9); if (night && rage) for (let i = -1; i < 2; i++) spit(f, a + i * .2, 105, 9); shake(3); f.act = rage ? 1.7 : 2.6; }
    else { for (let i = 0; i < (night ? 5 : 3); i++) { const q = rand(0, TAU); spawn(night && i > 2 ? "moth" : "creeper", clamp(f.x + Math.cos(q) * 34, 20, W - 20), clamp(f.y + Math.sin(q) * 34, 30, H - 20)); } f.act = 2.4; }
  }
  return sp;
}
function pullEmbers(dt, all) {
  const { p, s } = G;
  for (const e of G.embers) {
    e.t -= dt; const d = Math.hypot(e.x - p.x, e.y - p.y + 6) || 1; e.vx *= Math.exp(-4 * dt); e.vy *= Math.exp(-4 * dt);
    if (d < s.magnet || all) { const v = all ? 420 : 200; e.x += (p.x - e.x) / d * v * dt; e.y += (p.y - 6 - e.y) / d * v * dt; if (all) e.t = Math.max(e.t, 1); }
    e.x = clamp(e.x + e.vx * dt, EDGE, W - EDGE); e.y = clamp(e.y + e.vy * dt, EDGE + 16, H - EDGE);
    if (d < 9) { e.t = 0; s.light = Math.min(s.max, s.light + e.v * s.rich); Sound.play("ember"); bits(p.x, p.y - 8, 3, "#ffe39a", 40, true, .3); }
  }
  G.embers = G.embers.filter(e => e.t > 0);
}
function stepBits(dt) {
  for (const b of G.bits) { b.t -= dt; b.x += b.vx * dt; b.y += b.vy * dt; b.vx *= 1 - 3 * dt; b.vy *= 1 - 3 * dt; }
  G.bits = G.bits.filter(b => b.t > 0); for (const r of G.rings) r.t -= dt; G.rings = G.rings.filter(r => r.t > 0);
}

// ---------- drawing ----------
function resize() {
  const dw = Math.round(innerWidth * devicePixelRatio), dh = Math.round(innerHeight * devicePixelRatio);
  S = Math.max(1, Math.round(Math.min(dh / 270, dw / 400))); VW = Math.ceil(dw / S / 2) * 2; VH = Math.ceil(dh / S / 2) * 2;
  view.width = dw; view.height = dh; for (const c of [world, dark]) { c.width = VW; c.height = VH; }
}
addEventListener("resize", resize); resize();

const glow = (g, x, y, r, rgb, power) => { const c = Art.pool(r, rgb, power); g.drawImage(c, Math.round(x - c.width / 2), Math.round(y - c.height / 2)); };
function ringPx(g, x, y, r, color, dash) { g.fillStyle = color; const n = Math.max(12, r * 6 | 0); for (let i = 0; i < n; i++) { if (dash && (i / n * r * TAU + clock * 5) % 9 > 3) continue; g.fillRect(Math.round(x + Math.cos(i / n * TAU) * r), Math.round(y + Math.sin(i / n * TAU) * r), 1, 1); } }

function draw() {
  const { p, s } = G, amp = settings.shake / 7 * cam.shake;
  const ox = Math.round(VW / 2 - cam.x + rand(-amp, amp) * .5), oy = Math.round(VH / 2 - cam.y + rand(-amp, amp) * .5), X = v => Math.round(v + ox), Y = v => Math.round(v + oy);
  w.globalCompositeOperation = "source-over"; w.fillStyle = "#1a1c22"; w.fillRect(0, 0, VW, VH); w.drawImage(ground, ox, oy);
  const list = []; const seen = (x, y, m) => x + ox > -m && x + ox < VW + m && y + oy > -8 && y + oy < VH + 96;
  for (const o of props) if (seen(o.x, o.y, 44)) list.push([o.y, () => w.drawImage(o.img, X(o.x - o.img.width / 2), Y(o.y - o.img.height + 2))]);
  for (const b of G.br) list.push([b.y, () => { shadow(b.x, b.y, 8); w.drawImage(Art.brazier, X(b.x - 7), Y(b.y - 11)); }]);
  for (const f of G.foes) if (seen(f.x, f.y, 50)) list.push([f.y, () => {
    const A = Art.foes[f.kind], i = Math.floor(f.t * (f.kind === "moth" ? 14 : 6)) & 3, up = f.F.flies ? 6 + Math.sin(f.t * 6) * 3 : 0, jit = f.mode === "wind" ? rand(-1.5, 1.5) : 0;
    shadow(f.x, f.y, f.F.r); w.drawImage((f.flash > 0 ? A.white : A.frames)[i], X(f.x - A.w / 2 + jit), Y(f.y - A.h + 2 - up));
  }]);
  list.push([p.y, () => {
    const i = p.step ? 1 + (Math.floor(p.step) & 1) : 0, img = (hurtFlash > .1 ? Art.keeperWhite : Art.keeper)[i], bob = p.step ? Math.floor(p.step) & 1 : Math.sin(clock * 2) > .6 ? 1 : 0;
    if (p.inv > 0 && p.dashT <= 0 && hurtFlash <= .1 && Math.floor(clock * 18) % 2 && !G.dying && !G.dawn) return;
    shadow(p.x, p.y, 5); w.save(); w.translate(X(p.x), Y(p.y - 16 + bob)); w.scale(p.face, 1); w.drawImage(img, -6, 0); w.restore(); w.drawImage(Art.lantern, X(p.x + p.face * 7 - 2), Y(p.y - 10 + bob));
  }]);
  list.sort((a, b) => a[0] - b[0]); for (const q of list) q[1]();
  for (const b of G.bits) if (!b.glow) { w.fillStyle = b.color; w.fillRect(X(b.x), Y(b.y), b.s, b.s); }

  // night falls over everything, then light is cut out of it
  const dawn = Math.min(1, G.dawn / 4), deep = Math.min(1, G.wave / 10), mix = (a, b) => Math.round(a + (b - a) * dawn), amb = [mix(30 - deep * 8, 255), mix(32 - deep * 9, 226), mix(60 - deep * 12, 196)];
  l.globalCompositeOperation = "source-over"; l.fillStyle = `rgb(${amb})`; l.fillRect(0, 0, VW, VH); l.globalCompositeOperation = "lighter";
  const fl = Math.sin(clock * 9) * 1.2 + Math.sin(clock * 23) * .8, R = G.dying ? reach() * Math.max(0, G.dying / 1.8) : reach();
  if (dawn < 1) {
    if (R > 4) { const q = Math.round((R * 1.28 + fl) / 4) * 4; glow(l, X(p.x), Y(p.y - 6), q, "255,196,120", 1); glow(l, X(p.x + p.face * 7), Y(p.y - 6), q * .45, "110,70,30", 1); }
    for (const b of G.br) if (b.t > 0) glow(l, X(b.x), Y(b.y - 10), Math.round((84 * Math.min(1, b.t / 2 + .3) + fl) / 4) * 4, "255,150,70", 1);
    for (const b of G.sparks) glow(l, X(b.x), Y(b.y), 26, "255,170,80", .7);
    for (const e of G.embers) glow(l, X(e.x), Y(e.y), 14, "230,120,50", .7);
    for (const q of G.fires) glow(l, X(q.x), Y(q.y), 24, "255,130,50", .7);
    for (const q of G.blots) glow(l, X(q.x), Y(q.y), 14, "40,120,110", .8);
    for (const r of G.rings) if (r.hot) glow(l, X(r.x), Y(r.y), Math.round(r.max * 1.3 / 8) * 8, "255,220,150", Math.ceil(r.t / r.life * 5) / 5);
  }
  w.globalCompositeOperation = "multiply"; w.drawImage(dark, 0, 0); w.globalCompositeOperation = "source-over";

  // things that glow on their own
  if (state !== "title" && !G.dying && !G.dawn) ringPx(w, X(p.x), Y(p.y - 4), R, "rgba(255,190,110,.38)", true);
  for (const b of G.br) if (b.t > 0) { ringPx(w, X(b.x), Y(b.y - 4), 70, "rgba(255,150,70,.3)", true); for (let i = 0; i < 9; i++) { const k = (clock * 2.2 + i * .37) % 1; w.fillStyle = k < .3 ? "#fff2c0" : k < .65 ? "#ffb648" : "#c2562d"; w.fillRect(X(b.x + Math.sin(i * 2.4 + clock * 3) * 5 * (1 - k)), Y(b.y - 11 - k * 13), 2, 2); } }
  else { w.fillStyle = Math.sin(clock * 2 + b.x) > 0 ? "#8a4a30" : "#5e3328"; w.fillRect(X(b.x - 2), Y(b.y - 11), 3, 1); }
  if (!G.dying) { w.fillStyle = Math.sin(clock * 17) > 0 ? "#fff2c0" : "#ffe39a"; w.fillRect(X(p.x + p.face * 7 - 1), Y(p.y - 8), 3, 2); }
  for (const f of G.foes) {
    if (Math.sin(f.t * 1.7) > .985 || f.flash > 0) continue; const up = f.F.flies ? 6 + Math.sin(f.t * 6) * 3 : 0, big = f.F.boss ? 4 : f.F.big ? 3 : 2; w.fillStyle = f.mode === "wind" && Math.floor(clock * 16) % 2 ? "#ffffff" : f.F.eye;
    const lx = clamp((p.x - f.x) / 60, -1, 1); for (const [ex, ey] of f.F.eyes) w.fillRect(X(f.x + ex + lx), Y(f.y + ey - up), big, f.F.boss ? 3 : 2);
  }
  for (const e of G.embers) { if (e.t < 3 && Math.floor(e.t * 8) % 2) continue; const b = Math.sin(clock * 6 + e.x) > 0 ? 1 : 0; w.fillStyle = "#d9702b"; w.fillRect(X(e.x - 2), Y(e.y - 1 - b), 4, 3); w.fillStyle = "#ffe39a"; w.fillRect(X(e.x - 1), Y(e.y - 2 - b), 2, 3); }
  for (const b of G.sparks) { const n = Math.hypot(b.vx, b.vy); for (let i = 0; i < 4; i++) { w.fillStyle = ["#fff2c0", "#ffe39a", "#ffb648", "#c2562d"][i]; w.fillRect(X(b.x - b.vx / n * i * 2.4 - 1), Y(b.y - b.vy / n * i * 2.4 - 1), i < 2 ? 3 : 2, i < 2 ? 3 : 2); } }
  for (const q of G.blots) { w.fillStyle = "#0c1f24"; w.fillRect(X(q.x - 3), Y(q.y - 3), 7, 7); w.fillStyle = "#6fe0c4"; w.fillRect(X(q.x - 2), Y(q.y - 2), 4, 4); w.fillStyle = "#dafff4"; w.fillRect(X(q.x - 1), Y(q.y - 2), 2, 1); }
  for (const b of G.bits) if (b.glow) { w.fillStyle = b.color; w.fillRect(X(b.x), Y(b.y), b.s, b.s); }
  for (const r of G.rings) { const k = 1 - r.t / r.life, rr = r.r + (r.max - r.r) * (1 - (1 - k) ** 2); ringPx(w, X(r.x), Y(r.y), rr, r.hot ? "#fff2c0" : "#b9a8e0"); if (r.hot) ringPx(w, X(r.x), Y(r.y), rr - 2, "#ffb648"); }
  if (hurtFlash > 0) { w.fillStyle = `rgba(200,40,40,${hurtFlash})`; w.fillRect(0, 0, VW, VH); }
  if (state === "play" && !G.dying && !G.dawn) { const x = Math.round(VW / 2 + aim.x), y = Math.round(VH / 2 + aim.y); for (const c of ["#120e1a", G.s.light - G.s.cost < FLOOR ? "#e8503a" : "#fff2c0"]) { const o = c === "#120e1a" ? 1 : 0; w.fillStyle = c; w.fillRect(x - 6, y + o, 4, 1); w.fillRect(x + 3, y + o, 4, 1); w.fillRect(x, y - 6 + o, 1, 4); w.fillRect(x, y + 3 + o, 1, 4); w.fillRect(x, y + o, 1, 1); } }
  ctx.imageSmoothingEnabled = false; ctx.drawImage(world, 0, 0, VW * S, VH * S);
}
function shadow(x, y, r) { const q = Math.round(r); w.fillStyle = "rgba(10,8,18,.45)"; const ox = Math.round(VW / 2 - cam.x), oy = Math.round(VH / 2 - cam.y); w.fillRect(Math.round(x + ox) - q, Math.round(y + oy) - 1, q * 2, 3); w.fillRect(Math.round(x + ox) - q + 2, Math.round(y + oy) - 2, q * 2 - 4, 5); }

// ---------- HUD ----------
let prompt = ""; const shown = {};
const put = (id, v) => { if (shown[id] !== v) { shown[id] = v; $(id).textContent = v; } };
function hud(dt) {
  const { s, p } = G; G.ghost += (s.light - G.ghost) * Math.min(1, dt * (G.ghost > s.light ? 3 : 30));
  $("lightbox").style.width = 17 * Math.sqrt(s.max / 100) + "em"; $("lightfill").style.transform = `scaleX(${clamp(s.light / s.max, 0, 1)})`; $("lightghost").style.transform = `scaleX(${clamp(G.ghost / s.max, 0, 1)})`;
  $("lightbox").classList.toggle("low", s.light < 25); put("lightnum", `${Math.ceil(s.light)} / ${s.max}`); put("scorebox", G.score.toLocaleString("en"));
  put("wavename", G.wave ? G.wave <= LAST ? `Wave ${G.wave} of ${LAST}` : `Night ${G.wave}` : ""); const left = G.foes.length + G.queue.length; put("waveleft", left ? `${left} shade${left > 1 ? "s" : ""} left` : "");
  $("sk-flare").classList.toggle("off", p.flare > 0 || s.light - 16 < FLOOR); $("sk-dash").classList.toggle("off", p.dash > 0);
  const b = G.foes.find(f => f.F.boss); $("bossbox").hidden = !b; if (b) { put("bossname", b.F.boss); $("bossfill").style.transform = `scaleX(${Math.max(0, b.hp / b.max)})`; }
  if (G.wave === 1 && !prompt && state === "play") { const tips = [[1, 6, "Throwing sparks spends your light"], [6.5, 12, "Pick up embers to win it back"], [12.5, 18, "Shades run in the dark and crawl in your light"]]; put("prompt", tips.find(t => G.time > t[0] && G.time < t[1])?.[2] || ""); } else put("prompt", prompt);
  if (bannerT > 0 && (bannerT -= dt) <= 0) $("banner").classList.remove("on");
}

// ---------- screens ----------
let lit = 0, before = "title";
const SCREENS = { title: "s-title", how: "s-how", choose: "s-choose", pause: "s-pause", over: "s-over" };
function show(st) {
  state = st; for (const k in SCREENS) $(SCREENS[k]).hidden = k !== st; $("hud").hidden = st === "title" || st === "how" || st === "over";
  document.body.classList.toggle("playing", st === "play"); if (st !== "play") { unlock(); mouseFire = false; $("banner").classList.remove("on"); } tapped.clear(); keys.clear(); T.L = T.R = null; light(0);
  if (st === "title") { const b = store.get("best", null); $("best").textContent = b ? `Best: ${b.score.toLocaleString("en")} points, wave ${b.wave}${b.won ? ", saw the dawn" : ""}` : ""; }
}
const items = () => SCREENS[state] ? [...$(SCREENS[state]).querySelectorAll("button, .slide")].filter(b => !b.hidden) : [];
function light(i) { const it = items(); lit = it.length ? (i + it.length) % it.length : 0; it.forEach((b, k) => b.classList.toggle("lit", k === lit)); }
function nav(dx, dy) { const it = items()[lit], r = it?.querySelector("input"); if (r && dx) { r.value = +r.value + dx; r.dispatchEvent(new Event("input", { bubbles: true })); return; } light(lit + (dx || dy)); Sound.play("move"); }
function press() { const b = items()[lit]; if (b && b.tagName === "BUTTON") b.click(); }
function goBack() { if (state === "how") show(before); else if (state === "pause") resume(); }
document.addEventListener("mouseover", e => { const b = e.target.closest?.("button, .slide"); if (b) light(items().indexOf(b)); });
document.addEventListener("click", e => {
  const b = e.target.closest?.("button"); if (!b) return; b.blur(); Sound.wake(); Sound.mood.on = true; Sound.play("pick"); const a = b.dataset.act;
  if (a === "start" || a === "restart") { G = fresh(); Sound.mood.dawn = false; show("play"); lock(); startWave(); }
  if (a === "how") { before = "title"; show("how"); } if (a === "back") goBack(); if (a === "resume") resume();
  if (a === "quit") { Sound.mood.fight = 0; Sound.mood.dawn = Sound.mood.low = false; attract(); }
  if (a === "endless") { G.endless = true; G.dawn = 0; G.calm = 0; Sound.mood.dawn = false; choose(); }
  if (b.dataset.gift) { const g = GIFTS.find(q => q[0] === b.dataset.gift); g[4](G.s); G.s.light = Math.min(G.s.light, G.s.max); G.got[g[0]] = (G.got[g[0]] || 0) + 1; show("play"); lock(); startWave(); }
});
document.addEventListener("input", e => { const k = e.target.dataset?.set; if (!k) return; settings[k] = +e.target.value; store.set("settings", settings); applySettings(); Sound.play("move"); });
function pause() { if (state !== "play" || G.dying) return; document.querySelectorAll("[data-set]").forEach(i => i.value = settings[i.dataset.set]); Sound.mood.on = false; show("pause"); }
function resume() { Sound.mood.on = true; show("play"); lock(); }
function choose() {
  const pool = GIFTS.filter(g => (G.got[g[0]] || 0) < g[3]), three = []; while (three.length < 3 && pool.length) three.push(pool.splice(Math.random() * pool.length | 0, 1)[0]);
  $("choosetitle").textContent = G.wave > LAST || G.endless ? `Night ${G.wave} survived` : `Wave ${G.wave} survived`; $("cards").innerHTML = "";
  for (const g of three) { const b = document.createElement("button"), n = G.got[g[0]] || 0; b.dataset.gift = g[0]; b.append(Art.icon(g[0])); b.insertAdjacentHTML("beforeend", `<strong>${g[1]}</strong><span>${g[2]}</span><small>${n ? `You have ${n}` : "New"}</small>`); $("cards").append(b); }
  show("choose"); if (!three.length) { show("play"); startWave(); }
}
function finish(won) {
  const t = Math.floor(G.time), prev = store.get("best", null), run = { score: G.score, wave: G.wave, won: won || G.endless }, best = !prev || G.score > prev.score; if (best) store.set("best", run);
  $("overtitle").textContent = won ? "The sun came up" : "The lantern went out"; $("overtag").textContent = won ? "You carried the last light through ten waves of night." : G.endless ? "You had already seen the dawn. You stayed anyway." : `The dark took you on wave ${G.wave} of ${LAST}.`;
  $("stats").innerHTML = [["Score", G.score.toLocaleString("en") + (best ? " (best)" : "")], ["Shades slain", G.kills], ["Time", `${t / 60 | 0}:${String(t % 60).padStart(2, "0")}`]].map(r => `<span>${r[0]}</span><b>${r[1]}</b>`).join("");
  $("endless").hidden = !won; show("over");
}

// The title screen plays behind itself: the keeper stands still while eyes circle the light.
function attract() {
  G = fresh(); G.s.light = 72; show("title"); cam.x = W / 2; cam.y = H / 2 + 6;
  ["creeper", "creeper", "spitter", "brute", "creeper", "moth", "creeper", "moth", "creeper"].forEach((k, i, a) => { const f = spawn(k, 0, 0); f.orbit = [i / a.length * TAU, rand(118, 190)]; });
}
function idle(dt) { for (const f of G.foes) { f.t += dt; f.orbit[0] += dt * .05 * (f.F.flies ? 5 : 1); const r = f.orbit[1] + Math.sin(f.t * .7) * 12; f.x = G.p.x + Math.cos(f.orbit[0]) * r * 1.15; f.y = G.p.y + Math.sin(f.orbit[0]) * r * .62; } G.p.face = Math.sin(clock * .3) > 0 ? 1 : -1; }

// ---------- loop ----------
let prev = performance.now(), acc = 0;
const STEP = 1 / 60;
function tick(dt, act) {
  if (G.stop > 0) { G.stop -= dt; return; } update(dt, act);
  hurtFlash = Math.max(0, hurtFlash - dt); cam.shake = Math.max(0, cam.shake - cam.shake * 9 * dt - dt);
  const k = 1 - Math.exp(-7 * dt), hx = clamp(G.p.x + aim.x * .22, VW / 2 - 20, Math.max(VW / 2 - 20, W - VW / 2 + 20)), hy = clamp(G.p.y - 6 + aim.y * .22, VH / 2 - 20, Math.max(VH / 2 - 20, H - VH / 2 + 20)); cam.x += (hx - cam.x) * k; cam.y += (hy - cam.y) * k;
}
function frame(now) {
  const dt = Math.min(.1, (now - prev) / 1000); prev = now; clock += dt; const pd = readPad(dt);
  if (state === "play") {
    acc += dt; let first = true;
    while (acc >= STEP && state === "play") { const act = actions(pd); if (!first) act.dash = act.flare = act.use = false; tick(STEP, act); if (first) { tapped.clear(); padTap = []; } first = false; acc -= STEP; }
  } else { acc = 0; if (state === "title" || state === "how") idle(dt); }
  draw(); if (state !== "title" && state !== "how") hud(dt); requestAnimationFrame(frame);
}
setDevice("keys"); attract(); requestAnimationFrame(frame);
if (TEST) window.__ll = { get G() { return G; }, get state() { return state; }, tick, spawn, startWave, choose, aim, cam, GIFTS, set bot(b) { bot = b; } };
})();
