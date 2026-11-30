// HTML pages. Text and colors live here and in public/style.css.
const config = require("../config");

const h = (s) =>
  String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);

const site = h(config.siteName);
const discord = h(config.discordInvite);

// ---------------------------------------------------------------- icons

const icon = {
  key: `<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="7.5" cy="15.5" r="4.5"/><path d="m10.7 12.3 9.8-9.8M17 6l3 3M14.5 8.5l2 2"/></svg>`,
  copy: `<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>`,
  check: `<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"/></svg>`,
  clock: `<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>`,
  shield: `<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/><path d="m9 12 2 2 4-4"/></svg>`,
  discord: `<svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor" aria-hidden="true"><path d="M20.317 4.37a19.79 19.79 0 0 0-4.885-1.515.074.074 0 0 0-.079.037c-.21.375-.444.865-.608 1.25a18.27 18.27 0 0 0-5.487 0 12.64 12.64 0 0 0-.617-1.25.077.077 0 0 0-.079-.037A19.74 19.74 0 0 0 3.677 4.37a.07.07 0 0 0-.032.027C.533 9.046-.32 13.58.099 18.057a.082.082 0 0 0 .031.057 19.9 19.9 0 0 0 5.993 3.03.078.078 0 0 0 .084-.028c.462-.63.874-1.295 1.226-1.994a.076.076 0 0 0-.041-.106 13.1 13.1 0 0 1-1.872-.892.077.077 0 0 1-.008-.128c.126-.094.252-.192.372-.291a.074.074 0 0 1 .078-.01c3.928 1.793 8.18 1.793 12.062 0a.074.074 0 0 1 .078.01c.12.098.246.198.373.292a.077.077 0 0 1-.006.127 12.3 12.3 0 0 1-1.873.892.077.077 0 0 0-.041.107c.36.698.772 1.362 1.225 1.993a.076.076 0 0 0 .084.028 19.84 19.84 0 0 0 6.002-3.03.077.077 0 0 0 .032-.054c.5-5.177-.838-9.674-3.549-13.66a.061.061 0 0 0-.031-.03zM8.02 15.33c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.956-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.956 2.418-2.157 2.418zm7.975 0c-1.183 0-2.157-1.085-2.157-2.419 0-1.333.955-2.419 2.157-2.419 1.21 0 2.176 1.096 2.157 2.42 0 1.333-.946 2.418-2.157 2.418z"/></svg>`,
  play: `<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m7 4 13 8-13 8z"/></svg>`,
};

// ---------------------------------------------------------------- layout

function layout({ title, body, narrow = false }) {
  const initial = h(config.siteName.trim().charAt(0).toUpperCase() || "S");
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title ? `${h(title)} · ${site}` : site}</title>
<meta name="description" content="${h(config.tagline)}">
<meta name="theme-color" content="#0a0a12">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=JetBrains+Mono:wght@500;600&display=swap" rel="stylesheet">
<link rel="stylesheet" href="/style.css">
<link rel="icon" href="data:image/svg+xml,${encodeURIComponent(
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#8b5cf6"/><stop offset="1" stop-color="#22d3ee"/></linearGradient></defs><rect width="64" height="64" rx="16" fill="url(#g)"/><text x="32" y="44" font-family="Arial,sans-serif" font-weight="800" font-size="34" text-anchor="middle" fill="#fff">${initial}</text></svg>`
  )}">
</head>
<body>
<div class="glow" aria-hidden="true"></div>
<header class="nav wrap">
  <a class="brand" href="/"><span class="logo">${initial}</span><span>${site}</span></a>
  <nav>
    <a class="nav-link hide-sm" href="/#games">Games</a>
    <a class="nav-link" href="/getkey">Get Key</a>
    <a class="btn btn-discord sm" href="${discord}" target="_blank" rel="noopener">${icon.discord}<span class="hide-xs">Discord</span></a>
  </nav>
</header>
<main class="wrap${narrow ? " narrow" : ""}">
${body}
</main>
<footer class="wrap footer">
  <span>© ${new Date().getFullYear()} ${site}</span>
  <span class="muted">Not affiliated with Roblox Corporation.</span>
</footer>
<script src="/app.js" defer></script>
</body>
</html>`;
}

const loaderLine = (base) => `loadstring(game:HttpGet("${base}/loader.lua"))()`;

function scriptBox(base, id = "loader") {
  return `<div class="codebox">
    <pre><code id="${id}">${h(loaderLine(base))}</code></pre>
    <button class="btn btn-primary sm copy-btn" data-copy="#${id}">${icon.copy}<span>Copy</span></button>
  </div>`;
}

function scriptNames(g) {
  const names = (Array.isArray(g.scripts) && g.scripts.length ? g.scripts : g.file ? [{ name: "Main Script" }] : []).map((x) => x.name);
  return (g.universal ? "Any game · " : "") + names.join(" · ");
}

function statusClass(status) {
  const s = String(status).toLowerCase();
  return s === "working" ? "good" : s === "patched" ? "bad" : "warn";
}

// ---------------------------------------------------------------- homepage

function home({ base }) {
  const games = config.games
    .map(
      (g) => `<div class="game card">
        <div class="game-icon">${h(g.name.charAt(0).toUpperCase())}</div>
        <div class="game-info">
          <strong>${h(g.name)}</strong>
          <span class="muted small">${h(scriptNames(g))}</span>
        </div>
        <span class="status ${statusClass(g.status)}">${h(g.status)}</span>
      </div>`
    )
    .join("");

  const steps = [
    [icon.copy, "Copy the script", "Copy the loader below and paste it into Delta or any supported executor."],
    [icon.play, "Execute it", "Run it in game. The " + site + " key window pops up."],
    [icon.key, "Get a free key", `Tap <b>Get Key</b>, open the link and finish the checkpoints. Keys last ${config.keyDurationHours} hours.`],
    [icon.shield, "Pick &amp; play", "Paste your key and tap <b>Check Key</b>, then pick your game and the script you want. Your key is saved until it expires."],
  ]
    .map(
      ([ic, t, d], i) => `<div class="step card">
        <div class="step-top"><span class="step-icon">${ic}</span><span class="step-num">0${i + 1}</span></div>
        <h3>${t}</h3><p class="muted">${d}</p>
      </div>`
    )
    .join("");

  const body = `
<section class="hero">
  <div class="pill"><span class="dot"></span>Online · ${config.games.length} game${config.games.length === 1 ? "" : "s"} supported</div>
  <h1><span class="grad-text">${site}</span></h1>
  <p class="lead">${h(config.tagline)}</p>
  <div class="actions">
    <a class="btn btn-primary lg" href="/getkey">${icon.key}<span>Get Key</span></a>
    <a class="btn btn-discord lg" href="${discord}" target="_blank" rel="noopener">${icon.discord}<span>Join Discord</span></a>
  </div>
</section>

<section class="card script-card" id="script">
  <div class="card-head">
    <div>
      <h2>Script</h2>
      <p class="muted">Paste this into your executor and run it.</p>
    </div>
  </div>
  ${scriptBox(base)}
  <div class="chips">
    <span class="muted small">Works on</span>
    ${config.executors.map((e) => `<span class="chip">${h(e)}</span>`).join("")}
  </div>
</section>

<section id="how">
  <h2 class="section-title">How it works</h2>
  <div class="steps">${steps}</div>
</section>

<section id="games">
  <h2 class="section-title">Supported games</h2>
  <div class="games">${games}</div>
</section>

<section class="card cta">
  <div>
    <h2>Join the community</h2>
    <p class="muted">Updates, new scripts, giveaways and support, all in our Discord.</p>
  </div>
  <a class="btn btn-discord lg" href="${discord}" target="_blank" rel="noopener">${icon.discord}<span>Join Discord</span></a>
</section>`;
  return layout({ body });
}

// ---------------------------------------------------------------- key flow

function progress(current) {
  const labels = [...config.checkpoints.map((c) => c.name), "Key"];
  return `<ol class="progress" aria-label="Progress">${labels
    .map((label, i) => {
      const state = i < current ? "done" : i === current ? "current" : "";
      return `<li class="${state}"><span class="bubble">${i < current ? icon.check : i + 1}</span><span class="label">${h(label)}</span></li>`;
    })
    .join("")}</ol>`;
}

const ERRORS = {
  start: "Start the checkpoint from this page by tapping Continue.",
  fast: "That checkpoint wasn't completed. Please try again.",
  bypass: "We couldn't confirm you finished the Linkvertise checkpoint. Please do it again without a bypasser.",
  lvdown: "We couldn't check your checkpoint with Linkvertise right now. Please try again in a minute.",
};

function checkpoint({ step, error }) {
  const total = config.checkpoints.length;
  const body = `
${progress(step)}
<section class="card center key-card">
  <div class="icon-circle">${icon.key}</div>
  <h1 class="h2">Checkpoint ${step + 1} of ${total}</h1>
  <p class="muted">Finish ${total === 1 ? "the checkpoint" : "each checkpoint"} to get your free key. Keys last ${config.keyDurationHours} hours.</p>
  ${error && ERRORS[error] ? `<div class="alert" role="alert">${ERRORS[error]}</div>` : ""}
  <a class="btn btn-primary lg block" href="/getkey/go">Continue</a>
  ${config.checkpoints[step] && config.checkpoints[step].url ? `<p class="small muted">You'll go to an ad page. Finish it and you'll come right back here.</p>` : ""}
  <p class="small muted">Having trouble? Ask in our <a href="${discord}" target="_blank" rel="noopener">Discord</a>.</p>
</section>`;
  return layout({ title: "Get Key", body, narrow: true });
}

function waiting({ step, seconds }) {
  const total = config.checkpoints.length;
  const body = `
${progress(step)}
<section class="card center key-card">
  <div class="ring" style="--total:${seconds}" data-countdown="${seconds}" data-target="#next-btn">
    <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="track" cx="50" cy="50" r="44"/><circle class="bar" cx="50" cy="50" r="44"/></svg>
    <span class="ring-num">${seconds}</span>
  </div>
  <h1 class="h2">Checkpoint ${step + 1} of ${total}</h1>
  <p class="muted">Hang tight, your checkpoint is almost done.</p>
  <a class="btn btn-primary lg block is-disabled" id="next-btn" href="/getkey/next" aria-disabled="true" data-ready-text="Continue">Please wait…</a>
</section>`;
  return layout({ title: "Get Key", body, narrow: true });
}

function timeLeft(ms) {
  if (ms === null) return "never";
  const mins = Math.max(0, Math.round(ms / 60000));
  const d = Math.floor(mins / 1440);
  const hh = mins >= 2880 ? Math.floor((mins % 1440) / 60) : Math.floor(mins / 60);
  const mm = mins % 60;
  return mins >= 2880 ? `${d}d ${hh}h` : hh ? `${hh}h ${mm}m` : `${mm}m`;
}

function keyReady({ rec, base }) {
  const body = `
${progress(config.checkpoints.length + 1)}
<section class="card center key-card">
  <div class="icon-circle good">${icon.check}</div>
  <h1 class="h2">Your key is ready</h1>
  <p class="muted">Paste it into the ${site} window in your executor.</p>
  <div class="keybox"><code id="key">${h(rec.key)}</code></div>
  <button class="btn btn-primary lg block" data-copy="#key">${icon.copy}<span>Copy Key</span></button>
  <p class="small muted">Expires in <strong>${timeLeft(rec.expiresAt === null ? null : rec.expiresAt - Date.now())}</strong> · Locks to the first device that uses it.</p>
</section>
<section class="card">
  <h2 class="h3">Don't have the script yet?</h2>
  <p class="muted small">Copy this and run it in your executor.</p>
  ${scriptBox(base)}
</section>`;
  return layout({ title: "Your Key", body, narrow: true });
}

// ---------------------------------------------------------------- admin

function adminDisabled() {
  const body = `<section class="card center key-card">
    <div class="icon-circle">${icon.shield}</div>
    <h1 class="h2">Admin panel is off</h1>
    <p class="muted">Set the <code>ADMIN_PASSWORD</code> environment variable on your server and restart it to turn on the admin panel.</p>
  </section>`;
  return layout({ title: "Admin", body, narrow: true });
}

function adminLogin({ error }) {
  const msg = error === "limit" ? "Too many tries. Wait 15 minutes." : error ? "Wrong password." : "";
  const body = `<section class="card center key-card">
    <div class="icon-circle">${icon.shield}</div>
    <h1 class="h2">Admin login</h1>
    ${msg ? `<div class="alert" role="alert">${msg}</div>` : ""}
    <form method="post" action="/admin/login" class="stack">
      <label class="sr-only" for="pw">Password</label>
      <input id="pw" class="input" type="password" name="password" placeholder="Password" autocomplete="current-password" required autofocus>
      <button class="btn btn-primary lg block" type="submit">Log in</button>
    </form>
  </section>`;
  return layout({ title: "Admin", body, narrow: true });
}

function adminDashboard({ list, created }) {
  const now = Date.now();
  const bound = list.filter((k) => k.hwid).length;
  const paid = list.filter((k) => k.type !== "free").length;
  const rows = list
    .slice(0, 300)
    .map(
      (k) => `<tr>
      <td><code class="mono">${h(k.key)}</code>${k.note ? `<div class="muted small">${h(k.note)}</div>` : ""}</td>
      <td><span class="status ${k.type === "free" ? "" : "good"}">${h(k.type)}</span></td>
      <td>${k.hwid ? "Locked" : `<span class="muted">Not used</span>`}</td>
      <td>${k.expiresAt === null ? "Never" : timeLeft(k.expiresAt - now)}</td>
      <td><div class="row-actions">
        <form method="post" action="/admin/keys/reset"><input type="hidden" name="key" value="${h(k.key)}"><button class="btn btn-ghost xs" ${k.hwid ? "" : "disabled"}>Reset HWID</button></form>
        <form method="post" action="/admin/keys/delete" data-confirm="Delete this key?"><input type="hidden" name="key" value="${h(k.key)}"><button class="btn btn-danger xs">Delete</button></form>
      </div></td>
    </tr>`
    )
    .join("");

  const body = `
<div class="admin-head">
  <h1 class="h2">Admin</h1>
  <form method="post" action="/admin/logout"><button class="btn btn-ghost sm">Log out</button></form>
</div>

<div class="stats">
  <div class="card stat"><span class="muted small">Active keys</span><strong>${list.length}</strong></div>
  <div class="card stat"><span class="muted small">In use</span><strong>${bound}</strong></div>
  <div class="card stat"><span class="muted small">Premium / lifetime</span><strong>${paid}</strong></div>
</div>

<section class="card">
  <h2 class="h3">Make a key</h2>
  <p class="muted small">For giveaways, boosters or buyers. Send it to them on Discord.</p>
  ${
    created
      ? `<div class="created"><div class="keybox"><code id="new-key">${h(created.key)}</code></div><button class="btn btn-primary sm" data-copy="#new-key">${icon.copy}<span>Copy</span></button></div>`
      : ""
  }
  <form method="post" action="/admin/keys/create" class="create-form">
    <label><span class="small muted">Lasts</span>
      <select class="input" name="hours">
        <option value="24">1 day</option>
        <option value="168">7 days</option>
        <option value="720" selected>30 days</option>
        <option value="0">Lifetime</option>
      </select>
    </label>
    <label class="grow"><span class="small muted">Note (who is it for?)</span>
      <input class="input" name="note" maxlength="100" placeholder="e.g. discord username">
    </label>
    <button class="btn btn-primary" type="submit">${icon.key}<span>Create key</span></button>
  </form>
</section>

<section class="card">
  <h2 class="h3">Keys</h2>
  ${
    list.length
      ? `<div class="table-wrap"><table><thead><tr><th>Key</th><th>Type</th><th>Device</th><th>Expires in</th><th></th></tr></thead><tbody>${rows}</tbody></table></div>`
      : `<p class="muted">No active keys yet.</p>`
  }
</section>`;
  return layout({ title: "Admin", body });
}

function notFound() {
  const body = `<section class="card center key-card">
    <h1 class="h2">Page not found</h1>
    <p class="muted">That page doesn't exist.</p>
    <a class="btn btn-primary lg block" href="/">Go home</a>
  </section>`;
  return layout({ title: "Not found", body, narrow: true });
}

module.exports = { home, checkpoint, waiting, keyReady, adminDisabled, adminLogin, adminDashboard, notFound };
