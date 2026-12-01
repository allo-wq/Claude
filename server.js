const express = require("express");
const path = require("path");
const fs = require("fs");
const crypto = require("crypto");
const config = require("./config");
const keys = require("./src/keys");
const views = require("./src/views");
const { obfuscate } = require("./src/obfuscate");

// Scramble served Lua unless config turns it off. Never crash a response over it.
const SCRAMBLE = config.obfuscate !== false;
function protect(lua, watermark) {
  if (!SCRAMBLE) return lua;
  try {
    return obfuscate(lua, { watermark });
  } catch (err) {
    console.error(`[obfuscate] ${err.message}`);
    return lua;
  }
}
const linkvertise = require("./src/linkvertise");

const PORT = Number(process.env.PORT) || 3000;
const ADMIN_PASSWORD = process.env.ADMIN_PASSWORD || "";
const SCRIPTS_DIR = path.join(__dirname, "scripts");
const KEY_MS = config.keyDurationHours * 3600_000;

const app = express();
app.set("trust proxy", true);
app.disable("x-powered-by");
app.use(express.urlencoded({ extended: false, limit: "10kb" }));
app.use(express.static(path.join(__dirname, "public"), { maxAge: "1h" }));
app.use((req, res, next) => {
  res.set("X-Content-Type-Options", "nosniff");
  next();
});

// ---------------------------------------------------------------- helpers

function parseCookies(req) {
  const out = {};
  for (const part of (req.headers.cookie || "").split(";")) {
    const i = part.indexOf("=");
    if (i > 0) out[part.slice(0, i).trim()] = decodeURIComponent(part.slice(i + 1).trim());
  }
  return out;
}

function setCookie(req, res, name, value, { maxAgeMs, sameSite = "Lax", path: p = "/" } = {}) {
  let c = `${name}=${encodeURIComponent(value)}; Path=${p}; HttpOnly; SameSite=${sameSite}`;
  if (maxAgeMs !== undefined) c += `; Max-Age=${Math.floor(maxAgeMs / 1000)}`;
  if (req.secure) c += "; Secure";
  res.append("Set-Cookie", c);
}

function baseUrl(req) {
  return (process.env.BASE_URL || `${req.protocol}://${req.get("host")}`).replace(/\/+$/, "");
}

/** Quote a JS string as a Lua string literal. */
function luaStr(s) {
  return '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\r/g, "\\r").replace(/\n/g, "\\n") + '"';
}

/** Lua code that just shows an error to the player. */
function luaError(msg) {
  return `pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", {Title = ${luaStr(
    config.siteName
  )}, Text = ${luaStr(msg)}, Duration = 8}) end)\nwarn(${luaStr(`[${config.siteName}] ${msg}`)})\n`;
}

function rateLimit(max, windowMs, onLimit) {
  const hits = new Map();
  setInterval(() => hits.clear(), windowMs).unref();
  return (req, res, next) => {
    const n = (hits.get(req.ip) || 0) + 1;
    hits.set(req.ip, n);
    if (n > max) return onLimit(req, res);
    next();
  };
}

// ---------------------------------------------------------------- key sessions
// Each browser gets a random session id cookie that tracks checkpoint progress.

const sessions = new Map(); // sid -> { step, clickedAt, seenAt }

function getSession(req, res) {
  let sid = parseCookies(req).sid;
  if (!sid || !/^[a-f0-9]{48}$/.test(sid)) {
    sid = crypto.randomBytes(24).toString("hex");
    setCookie(req, res, "sid", sid, { maxAgeMs: KEY_MS });
  }
  let s = sessions.get(sid);
  if (!s) {
    s = { sid, step: 0, clickedAt: 0 };
    sessions.set(sid, s);
  }
  s.seenAt = Date.now();
  return s;
}

setInterval(() => {
  const cutoff = Date.now() - KEY_MS;
  for (const [sid, s] of sessions) if (s.seenAt < cutoff) sessions.delete(sid);
}, 10 * 60_000).unref();

const needsLinkvertiseCheck = (cp) => Boolean(cp.url) && cp.antiBypass !== false && linkvertise.enabled();

// ---------------------------------------------------------------- pages

app.get("/", (req, res) => {
  res.send(views.home({ base: baseUrl(req) }));
});

app.get("/getkey", (req, res) => {
  const s = getSession(req, res);
  let rec = keys.findBySid(s.sid);
  const total = config.checkpoints.length;
  if (!rec && total === 0) rec = keys.create({ sid: s.sid });
  if (rec) return res.send(views.keyReady({ rec, base: baseUrl(req) }));
  res.send(views.checkpoint({ step: Math.min(s.step, total - 1), error: req.query.error }));
});

// User pressed "Continue" on a checkpoint: start its timer, then send them to the ad link (or the wait page).
app.get("/getkey/go", (req, res) => {
  const s = getSession(req, res);
  const cp = config.checkpoints[s.step];
  if (keys.findBySid(s.sid) || !cp) return res.redirect("/getkey");
  s.clickedAt = Date.now();
  if (cp.url) return res.redirect(cp.url);
  res.send(views.waiting({ step: s.step, seconds: config.checkpointMinSeconds }));
});

// Where the ad link (or the wait page) sends the user after finishing a checkpoint.
// With Linkvertise anti-bypass on, Linkvertise adds ?hash=... here and we confirm it with them.
app.get("/getkey/next", async (req, res) => {
  const s = getSession(req, res);
  if (keys.findBySid(s.sid)) return res.redirect("/getkey");
  const cp = config.checkpoints[s.step];
  if (!cp || !s.clickedAt) return res.redirect("/getkey?error=start");
  const elapsed = (Date.now() - s.clickedAt) / 1000;
  s.clickedAt = 0; // one try per Continue click
  if (elapsed < config.checkpointMinSeconds) return res.redirect("/getkey?error=fast");
  if (needsLinkvertiseCheck(cp)) {
    const result = await linkvertise.verifyHash(req.query.hash);
    if (result !== "ok") return res.redirect(`/getkey?error=${result === "error" ? "lvdown" : "bypass"}`);
  }
  s.step++;
  if (s.step >= config.checkpoints.length) {
    keys.create({ sid: s.sid });
    s.step = 0;
  }
  res.redirect("/getkey");
});

// ---------------------------------------------------------------- Roblox loader + API

app.get(["/loader.lua", "/loader"], (req, res) => {
  const src = fs
    .readFileSync(path.join(SCRIPTS_DIR, "loader.lua"), "utf8")
    .replace(/__BASE_URL__/g, () => luaStr(baseUrl(req)))
    .replace(/__HUB_NAME__/g, () => luaStr(config.siteName))
    .replace(/__DISCORD__/g, () => luaStr(config.discordInvite))
    .replace(/__KEY_FILE__/g, () => luaStr(config.keyFileName));
  res.type("text/plain").set("Cache-Control", "no-store").send(protect(src));
});

const apiLimit = rateLimit(60, 60_000, (req, res) =>
  req.path === "/script"
    ? res.type("text/plain").send(luaError("Too many requests. Wait a minute and try again."))
    : res.json({ valid: false, message: "Too many requests. Wait a minute and try again." })
);
app.use("/api", apiLimit, (req, res, next) => {
  res.set("Cache-Control", "no-store");
  next();
});

// Always answers 200 so every executor's HttpGet can read the message.
app.get("/api/verify", (req, res) => {
  res.json(keys.verify(req.query.key, req.query.hwid));
});

// A game can list several scripts ("kinds"), or just one `file`.
function scriptsOf(g) {
  if (Array.isArray(g.scripts) && g.scripts.length) return g.scripts;
  return g.file ? [{ name: "Main Script", file: g.file }] : [];
}

/** Index of the game whose placeId matches exactly, or -1. */
function exactGameIndex(placeId) {
  const id = Number(placeId);
  return config.games.findIndex((g) => [].concat(g.placeId ?? []).map(Number).includes(id));
}

/** The game for this place: exact match, else the universal one, else -1. */
function gameIndexForPlace(placeId) {
  const i = exactGameIndex(placeId);
  return i >= 0 ? i : config.games.findIndex((g) => g.universal);
}

// The list of games and scripts the loader shows in its picker.
app.get("/api/scripts", (req, res) => {
  const result = keys.verify(req.query.key, req.query.hwid);
  if (!result.valid) return res.json(result);
  const here = exactGameIndex(req.query.place);
  const games = config.games
    .map((g, id) => ({
      id,
      name: g.name,
      status: g.status || "Working",
      here: id === here,
      universal: Boolean(g.universal),
      scripts: scriptsOf(g).map((s, sid) => ({ id: sid, name: s.name })),
    }))
    .filter((g) => g.scripts.length)
    .sort((a, b) => Number(b.here) - Number(a.here));
  res.json({ valid: true, message: result.message, games });
});

// Returns one protected script, but only for a valid key.
// ?game=<id>&script=<id> picks it; without them, it uses the game you're in.
app.get("/api/script", (req, res) => {
  res.type("text/plain");
  const result = keys.verify(req.query.key, req.query.hwid);
  if (!result.valid) return res.send(luaError(result.message));
  const gi = req.query.game !== undefined ? Number(req.query.game) : gameIndexForPlace(req.query.place);
  const g = Number.isInteger(gi) ? config.games[gi] : undefined;
  if (!g) return res.send(luaError("This game isn't supported yet. Check our Discord!"));
  if (String(g.status).toLowerCase() === "patched") {
    return res.send(luaError(`${g.name} is patched right now. Check our Discord for updates.`));
  }
  const si = req.query.script !== undefined ? Number(req.query.script) : 0;
  const script = Number.isInteger(si) ? scriptsOf(g)[si] : undefined;
  if (!script) return res.send(luaError("That script doesn't exist."));
  let src;
  try {
    src = fs.readFileSync(path.join(SCRIPTS_DIR, "games", path.basename(script.file)), "utf8");
  } catch {
    return res.send(luaError(`The ${script.name} file for ${g.name} is missing.`));
  }
  const header =
    `local Hub = { Name = ${luaStr(config.siteName)}, Discord = ${luaStr(config.discordInvite)}, ` +
    `Game = ${luaStr(g.name)}, Script = ${luaStr(script.name)}, ` +
    `ExpiresAt = ${result.expiresAt ? Math.floor(result.expiresAt / 1000) : "nil"} }\n`;
  // Watermark the delivered script with the key, so a leaked dump points to the leaker.
  const stamp = `${config.siteName} | key ${result.key || req.query.key} | ${new Date().toISOString().slice(0, 10)}`;
  res.send(protect(header + src, stamp));
});

// ---------------------------------------------------------------- admin panel

const adminTokens = new Map(); // token -> expiresAt
const ADMIN_MS = 12 * 3600_000;

function isAdmin(req) {
  const t = parseCookies(req).admin;
  const exp = t && adminTokens.get(t);
  return Boolean(exp && exp > Date.now());
}

function requireAdmin(req, res, next) {
  if (!ADMIN_PASSWORD || !isAdmin(req)) return res.redirect("/admin");
  next();
}

function passwordMatches(input) {
  const a = crypto.createHash("sha256").update(String(input || "")).digest();
  const b = crypto.createHash("sha256").update(ADMIN_PASSWORD).digest();
  return crypto.timingSafeEqual(a, b);
}

app.get("/admin", (req, res) => {
  if (!ADMIN_PASSWORD) return res.send(views.adminDisabled());
  if (!isAdmin(req)) return res.send(views.adminLogin({ error: req.query.error }));
  res.send(views.adminDashboard({ list: keys.list(), created: req.query.created ? keys.get(req.query.created) : null }));
});

app.post(
  "/admin/login",
  rateLimit(10, 15 * 60_000, (req, res) => res.redirect("/admin?error=limit")),
  (req, res) => {
    if (!ADMIN_PASSWORD || !passwordMatches(req.body.password)) return res.redirect("/admin?error=wrong");
    const token = crypto.randomBytes(32).toString("hex");
    adminTokens.set(token, Date.now() + ADMIN_MS);
    setCookie(req, res, "admin", token, { maxAgeMs: ADMIN_MS, sameSite: "Strict" });
    res.redirect("/admin");
  }
);

app.post("/admin/logout", (req, res) => {
  adminTokens.delete(parseCookies(req).admin);
  setCookie(req, res, "admin", "", { maxAgeMs: 0, sameSite: "Strict" });
  res.redirect("/admin");
});

app.post("/admin/keys/create", requireAdmin, (req, res) => {
  const hours = Math.max(0, Math.min(87600, Number(req.body.hours) || 0));
  const rec = keys.create({ hours, type: hours === 0 ? "lifetime" : "premium", note: req.body.note || "" });
  res.redirect("/admin?created=" + encodeURIComponent(rec.key));
});

app.post("/admin/keys/delete", requireAdmin, (req, res) => {
  keys.remove(req.body.key);
  res.redirect("/admin");
});

app.post("/admin/keys/reset", requireAdmin, (req, res) => {
  keys.resetHwid(req.body.key);
  res.redirect("/admin");
});

// ---------------------------------------------------------------- misc

// For an uptime pinger (keeps the free server and the Discord bot awake).
app.get("/health", (req, res) => res.type("text/plain").send("ok"));

app.use((req, res) => res.status(404).send(views.notFound()));

const server = app.listen(PORT, () => {
  console.log(`${config.siteName} running on http://localhost:${PORT}`);
  if (!ADMIN_PASSWORD) console.log("Admin panel disabled. Set ADMIN_PASSWORD to turn it on.");
  const adLinks = config.checkpoints.filter((c) => c.url).length;
  if (linkvertise.enabled()) console.log("Linkvertise anti-bypass: ON");
  else if (adLinks) console.log("WARNING: ad links are set but LINKVERTISE_TOKEN is not, so bypassers can skip them.");
});

if (process.env.DISCORD_TOKEN) require("./src/discord/bot").start(process.env.DISCORD_TOKEN);

// Free Render servers sleep after 15 minutes without visitors, which also turns the
// Discord bot off. Visiting our own /health every 10 minutes keeps it awake.
// Render sets RENDER_EXTERNAL_URL by itself. Set KEEP_AWAKE=off to stop it.
const selfUrl = (process.env.RENDER_EXTERNAL_URL || process.env.BASE_URL || "").replace(/\/+$/, "");
if (selfUrl && process.env.KEEP_AWAKE !== "off") {
  const minutes = Number(process.env.KEEP_AWAKE_MINUTES) || 10;
  setInterval(() => {
    fetch(`${selfUrl}/health`, { signal: AbortSignal.timeout(15000) }).catch((err) =>
      console.error(`[keep-awake] ${err.message}`)
    );
  }, minutes * 60_000).unref();
  console.log(`Keep-awake: visiting ${selfUrl}/health every ${minutes} minutes`);
}

for (const sig of ["SIGINT", "SIGTERM"]) {
  process.on(sig, () => {
    keys.flush();
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(0), 2000).unref();
  });
}
