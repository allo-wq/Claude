"use strict";
// Every picture in the game is painted here, pixel by pixel, when the page loads.
const Art = (() => {
  const canvas = (w, h) => { const c = document.createElement("canvas"); c.width = w; c.height = h; return c; };
  const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map(v => (v + .5) / 16);
  const bayer = (x, y) => BAYER[(y & 3) * 4 + (x & 3)];
  function rng(seed) { let s = seed >>> 0; return () => { s = (s + 0x6D2B79F5) | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }

  const PAL = {
    k: "#120e1a", h: "#3b2430", H: "#7d3f3a", c: "#33283f", C: "#6a4a55", r: "#c98d3e", e: "#ffe9a8", b: "#2a1f26",
    m: "#57595f", M: "#8a8b86", o: "#ffb648", O: "#fff2c0", g: "#4a4438", G: "#7d725a"
  };
  function fromMap(rows, pal = PAL) {
    const c = canvas(rows[0].length, rows.length), g = c.getContext("2d");
    rows.forEach((row, y) => [...row].forEach((ch, x) => { if (pal[ch]) { g.fillStyle = pal[ch]; g.fillRect(x, y, 1, 1); } }));
    return c;
  }
  function tinted(src, color) {
    const c = canvas(src.width, src.height), g = c.getContext("2d");
    g.drawImage(src, 0, 0); g.globalCompositeOperation = "source-in"; g.fillStyle = color; g.fillRect(0, 0, c.width, c.height);
    return c;
  }

  const body = [
    ".....hh.....", "....hHHh....", "...hHHHHh...", "..hHHHHHHh..", "..hHkkkkHh..", "..hkekkekh..", "..hHkkkkHh..", "...hHHHHh...",
    "..cCrrrrCc..", ".cCCCrCCCCc.", ".cCCCrCCCCc.", ".cCCCrrCCCc.", ".cCCCCCCCCc.", "..cCCCCCCc..", "..ccCCCCcc.."];
  const keeper = [
    fromMap([...body, "...bb..bb...", "...bb..bb..."]),
    fromMap([...body, "...bb..bb...", "...bb......."]),
    fromMap([...body, "...bb..bb...", ".......bb..."])];
  const lantern = fromMap(["..k..", ".kkk.", "kOOOk", "kOoOk", "kOOOk", ".kkk."]);

  // Shades: ragged blobs of dusk. They only show their colours once light falls on them.
  function shade(w, h, seed, tones, opt = {}) {
    const frames = [];
    for (let f = 0; f < 4; f++) {
      const c = canvas(w, h), g = c.getContext("2d"), r = rng(seed), wob = [r() * 6, r() * 6, r() * 6];
      const cx = (w - 1) / 2, top = opt.top || 0;
      const inside = (x, y) => {
        const v = (y - top) / (h - 1 - top); if (v < 0) return false;
        const half = (w / 2 - 1) * (v < .5 ? Math.sqrt(1 - Math.pow(1 - v * 2, 2)) * .8 : .8 + (v - .5) * .4) + Math.sin(y * .9 + f * Math.PI / 2 + wob[0]) * .7;
        const ragged = h - 1 - Math.abs(Math.sin(x * 1.15 + f * Math.PI / 2 + wob[1])) * h * .22;
        return Math.abs(x - cx) <= half && y <= ragged;
      };
      for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
        if (!inside(x, y)) continue;
        const edge = !inside(x - 1, y) || !inside(x + 1, y) || !inside(x, y - 1) || !inside(x, y + 1);
        const lit = 1.15 - (y - top) / h - Math.abs(x - cx * .7) / w * .6;
        g.fillStyle = edge ? tones[0] : lit + (bayer(x, y) - .5) * .35 > .62 ? tones[3] : lit + (bayer(x, y) - .5) * .35 > .34 ? tones[2] : tones[1];
        g.fillRect(x, y, 1, 1);
      }
      if (opt.extra) opt.extra(g, f, cx, w, h);
      frames.push(c);
    }
    return { frames, white: frames.map(c => tinted(c, "#fff6dc")), w, h };
  }
  function line(g, x0, y0, x1, y1, t = 1) {
    const n = Math.max(1, Math.ceil(Math.hypot(x1 - x0, y1 - y0)));
    for (let i = 0; i <= n; i++) g.fillRect(Math.round(x0 + (x1 - x0) * i / n - t / 2 + .5), Math.round(y0 + (y1 - y0) * i / n - t / 2 + .5), t, t);
  }
  const antlers = size => (g, f, cx) => {
    g.fillStyle = "#c9b79c";
    for (const s of [-1, 1]) {
      const b = [cx + s * 4 * size, 13 * size], m = [cx + s * 9 * size, 7 * size], t = [cx + s * 8 * size, 1];
      line(g, ...b, ...m, 2); line(g, ...m, ...t, 1); line(g, ...m, cx + s * 14 * size, 3 * size, 1); line(g, (b[0] + m[0]) / 2, (b[1] + m[1]) / 2, cx + s * 4.5 * size, 4 * size, 1);
    }
  };
  const mothWing = (g, f, cx, w, h) => {
    const up = [5, 2, -1, 2][f]; g.fillStyle = "#b39a8c";
    for (const s of [-1, 1]) for (let i = 1; i < 6; i++) g.fillRect(Math.round(cx + s * (i + 1)), Math.round(h / 2 - up * i / 5 - 1), 1, 4 - (i >> 1));
  };
  const foes = {
    creeper: shade(16, 19, 3, ["#2a2140", "#4a3c6b", "#6c5a92", "#9585b8"]),
    moth: shade(14, 12, 9, ["#46343a", "#6b5154", "#92716c", "#c4a596"], { extra: mothWing }),
    spitter: shade(18, 22, 5, ["#14323a", "#22525a", "#357a7c", "#6fb3a6"]),
    brute: shade(32, 34, 7, ["#3a1a30", "#5e2c46", "#8a4560", "#bb7484"]),
    snuffer: shade(54, 62, 11, ["#1d1636", "#372a5c", "#574487", "#8a76b8"], { top: 13, extra: antlers(1) }),
    night: shade(78, 88, 13, ["#120f2a", "#272150", "#43397c", "#7466b0"], { top: 19, extra: antlers(1.45) })
  };

  function tree(seed) {
    const w = 78, h = 92, c = canvas(w, h), g = c.getContext("2d"), r = rng(seed);
    const grow = (x, y, a, len, t) => {
      const x2 = x + Math.cos(a) * len, y2 = y + Math.sin(a) * len;
      for (let i = 0; i <= len; i++) {
        const px = x + (x2 - x) * i / len + Math.sin(i * .5 + seed) * .6, py = y + (y2 - y) * i / len, tt = Math.max(1, Math.round(t * (1 - i / len * .35)));
        for (let k = 0; k < tt; k++) { g.fillStyle = k === 0 && tt > 1 ? "#8d7763" : k < tt * .6 ? "#5c4a45" : "#372c33"; g.fillRect(Math.round(px - tt / 2 + k), Math.round(py), 1, 1); }
      }
      if (t < 1.3 || len < 5) return;
      const n = t > 4 ? 3 : 2;
      for (let i = 0; i < n; i++) grow(x2, y2, a + (i - (n - 1) / 2) * (.75 + r() * .4) + (r() - .5) * .3, len * (.62 + r() * .2), t * .62);
    };
    for (const s of [-1, 1]) { g.fillStyle = "#4a3b3c"; line(g, w / 2, h - 7, w / 2 + s * 9, h - 2, 2); }
    grow(w / 2, h - 3, -Math.PI / 2 + (r() - .5) * .3, 27, 8);
    return c;
  }
  function grave(seed) {
    const r = rng(seed), w = 13, h = 17, c = canvas(w, h), g = c.getContext("2d"), cross = r() < .35;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const on = cross ? (Math.abs(x - 6) < 2 || (y > 3 && y < 8 && Math.abs(x - 6) < 5)) : Math.abs(x - 6) < 6 && (y > 5 || Math.hypot(x - 6, y - 6) < 6);
      if (!on) continue;
      const n = r();
      g.fillStyle = y > h - 4 && n < .6 ? "#4d5a45" : x < 4 ? "#a19d95" : n < .12 ? "#5d5b60" : x > 9 ? "#5d5b60" : "#7f7c7c"; g.fillRect(x, y, 1, 1);
    }
    if (!cross) { g.fillStyle = "#4c4a52"; g.fillRect(4, 6, 5, 1); g.fillRect(4, 9, 4, 1); }
    return c;
  }
  const brazier = fromMap([
    "kkkkkkkkkkkkkk", "kGGgGGGgGGGggk", ".kGgggggggggk.", "..kGggggggggk.", "...kkGGggkkk..", ".....kGgk.....", ".....kGgk.....", ".....kGgk.....", "....kGGggk....", "...kGGggggk...", "..kkkkkkkkkk.."]);

  // The clearing. One big painted floor with a worn path and a ring of flagstones in the middle.
  function ground(W, H) {
    const c = canvas(W, H), g = c.getContext("2d"), img = g.createImageData(W, H), d = img.data, r = rng(42);
    const N = 64, lat = Array.from({ length: N * N }, r);
    const noise = (x, y) => {
      const xi = Math.floor(x), yi = Math.floor(y), fx = x - xi, fy = y - yi, u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
      const L = (a, b) => lat[(b & 63) * N + (a & 63)];
      return (L(xi, yi) * (1 - u) + L(xi + 1, yi) * u) * (1 - v) + (L(xi, yi + 1) * (1 - u) + L(xi + 1, yi + 1) * u) * v;
    };
    const grass = [[52, 62, 52], [66, 80, 60], [84, 98, 68], [106, 118, 80], [132, 138, 96]];
    const dirt = [[70, 56, 54], [92, 74, 66], [116, 94, 78], [142, 118, 94], [164, 140, 112]];
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const n = noise(x / 46, y / 46) * .55 + noise(x / 15 + 9, y / 15) * .3 + noise(x / 4, y / 4 + 5) * .15;
      const wobble = (noise(x / 30 + 20, y / 30) - .5) * 60;
      const path = Math.min(Math.abs(y - H / 2 + Math.sin(x / 90) * 34 + wobble), Math.abs(x - W / 2 + Math.sin(y / 70) * 30 + wobble)) / 20;
      const cx = x - W / 2, cy = (y - H / 2) * 1.25, rad = Math.hypot(cx, cy);
      const b = (bayer(x, y) - .5) * .9;
      let col;
      if (rad < 64) {
        const ring = Math.floor(rad / 13), seg = Math.max(1, ring * 6), a = (Math.atan2(cy, cx) / Math.PI / 2 + 1) * seg + ring * .37;
        const gap = rad % 13 < 1.6 || (ring > 0 && (a % 1) * rad * 6.28 / seg < 1.6);
        const tone = .55 + lat[(ring * 17 + Math.floor(a) % seg) & 4095] * .3 + (n - .5) * .5;
        const v = gap ? 48 : 150 * tone + b * 14; col = [v, v * .95, v * .94];
        if (n > .6 && gap) col = grass[2];
      } else {
        const pal = path + b * .5 < 1 ? dirt : grass, i = Math.max(0, Math.min(4, Math.floor((n - .22) * 8 + b)));
        col = pal[i];
      }
      const o = (y * W + x) * 4; d[o] = col[0]; d[o + 1] = col[1]; d[o + 2] = col[2]; d[o + 3] = 255;
    }
    g.putImageData(img, 0, 0);
    for (let i = 0; i < 1500; i++) {
      const x = r() * W | 0, y = r() * H | 0; if (Math.hypot(x - W / 2, (y - H / 2) * 1.25) < 68) continue;
      const k = r();
      if (k < .72) { g.fillStyle = r() < .5 ? "#93a06c" : "#38443c"; g.fillRect(x, y, 1, 3); g.fillRect(x + 2, y + 1, 1, 2); g.fillRect(x - 2, y + 1, 1, 2); }
      else if (k < .9) { g.fillStyle = "#4b4a50"; g.fillRect(x, y + 1, 4, 2); g.fillStyle = "#98948d"; g.fillRect(x, y, 3, 1); }
      else { g.fillStyle = "#e0cfb0"; g.fillRect(x + 1, y + 2, 1, 2); g.fillStyle = "#b8503f"; g.fillRect(x, y, 3, 2); g.fillStyle = "#f0d9b8"; g.fillRect(x + 1, y, 1, 1); }
    }
    return c;
  }

  // Light pools, stepped and dithered so they look painted. Cached by radius and colour.
  const pools = new Map();
  function pool(radius, rgb, power = 1) {
    const R = Math.max(6, Math.round(radius / 2) * 2), key = R + rgb + power;
    let c = pools.get(key); if (c) return c;
    c = canvas(R * 2, R * 2); const g = c.getContext("2d"), img = g.createImageData(R * 2, R * 2), d = img.data, [cr, cg, cb] = rgb.split(",").map(Number);
    for (let y = 0; y < R * 2; y++) for (let x = 0; x < R * 2; x++) {
      const t = Math.hypot(x - R + .5, y - R + .5) / R; if (t >= 1) continue;
      const v = Math.min(1, Math.pow(1 - t, .75) * 1.25) * power, s = Math.min(1, Math.floor(v * 7 + bayer(x, y)) / 7), o = (y * R * 2 + x) * 4;
      d[o] = cr; d[o + 1] = cg; d[o + 2] = cb; d[o + 3] = s * 255;
    }
    g.putImageData(img, 0, 0);
    if (pools.size > 260) pools.delete(pools.keys().next().value);
    pools.set(key, c); return c;
  }

  // Upgrade icons, 12 by 12.
  const I = { a: "#ffb648", w: "#fff2c0", d: "#c2562d", p: "#9b62d6", s: "#8a8b86", t: "#5fae9f" };
  const icons = {
    wick: ["............", ".....a......", "....aa......", "....awa.....", "...awwa.....", "...awwda....", "....add.....", ".....s......", "...ssssss...", "...sddds....", "...sdddds...", "...ssssss..."],
    keen: ["..........ww", ".........wwa", "........wwa.", ".......wwa..", "......wwa...", ".....wwa....", "....wwa.....", ".d.wwa......", ".ddwa.......", "..dd........", ".d.dd.......", "d..........."],
    twin: ["............", "..a.....a...", "..aa....aa..", ".awa...awa..", ".awwa..awwa.", "awwwa.awwwa.", "awwwd.awwwd.", ".awd...awd..", "..d.....d...", "............", "..s.....s...", "............"],
    quick: [".......aa...", "......aa....", ".....aa.....", "....aa......", "...awwwwa...", "......aa....", ".....aa.....", "....aa......", "...aa.......", "..aa........", "..a.........", "............"],
    thrift: ["....ss......", "....ss......", "...ssss.....", "..s....s....", ".s......s...", ".s......s...", ".saaaaaas...", ".sawaaaas...", ".saaaaaas...", ".sddddds....", "..ssssss....", "............"],
    reach: ["............", ".aa......aa.", ".aa......aa.", ".ww......ww.", ".dd......dd.", ".dd......dd.", ".dd......dd.", ".ddd....ddd.", "..dddddddd..", "...dddddd...", "............", "............"],
    fleet: ["............", "...ssss.....", "...ssss.....", "w..ssss.....", "...ssss.....", "ww.sssss....", "...sssssss..", "www.sssssss.", "...dddddddd.", "............", "............", "............"],
    pierce: ["............", ".....pp.....", "....p..p....", "....p..p....", "............", "aaaaaaaaawa.", "aaaaaaaaawwa", "aaaaaaaaawa.", "............", "....p..p....", "....p..p....", ".....pp....."],
    sear: [".....a......", ".a...a...a..", "..a.....a...", "....aaa.....", "...awwwa....", "aa.awwwa.aa.", "...awwwa....", "....aaa.....", "..a.....a...", ".a...a...a..", ".....a......", "............"],
    ember: ["............", "......a.....", ".....aa.....", ".a...awa....", ".....aww....", "....awwwa...", "....awwda.a.", ".....add....", "..a.........", "........a...", "............", "............"],
    burst: ["w....a....w.", ".w...a...w..", "..a..a..a...", "...a...a....", "....www.....", "aaa.www.aaa.", "....www.....", "...a...a....", "..a..a..a...", ".w...a...w..", "w....a....w.", "............"],
    ghost: ["............", "....tttt....", "...tttttt...", "..tt.tt.tt..", "..tt.tt.tt..", "..tttttttt..", "..tttttttt..", "..tttttttt..", "..tttttttt..", "..t.tt.tt...", "............", "............"],
    stone: ["......a.....", ".....aa.....", "....awwa....", "...awwwda...", "ssssssssssss", ".sddddddds..", "..ssssssss..", "....ssss....", ".....ss.....", ".....ss.....", "....ssss....", "...ssssss..."],
    second: ["............", "..aa...aa...", ".aaaa.aaaa..", ".awwaaaaaa..", ".awaaaaaaa..", ".aaaaaaaaa..", "..aaaaaaa...", "...ddddd....", "....ddd.....", ".....d......", "............", "............"]
  };
  const icon = name => fromMap(icons[name].map(r => r.padEnd(12, ".").slice(0, 12)), I);

  return { keeper, keeperWhite: keeper.map(c => tinted(c, "#ff8a6a")), lantern, foes, tree, grave, brazier, ground, pool, icon, rng, canvas };
})();
