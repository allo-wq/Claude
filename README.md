# Astra Hub: Script Hub + Key System

A script hub website with a key system for Delta and other Roblox executors.

- **Homepage**: shows your hub name, the loader script with a Copy button, how it works, supported games, and your Discord.
- **Get Key page**: players finish checkpoints (a timer, or your ad links) and get a key that lasts 24 hours.
- **Key window in Roblox**: the loader opens a window where players paste their key. The key is saved on their device.
- **Script picker**: after the key check, players pick a game, then the kind of script they want (e.g. Auto Farm or ESP). The game they're in shows first.
- **Device lock**: a key locks to the first device that uses it, so people can't share keys.
- **Protected scripts**: your real scripts are only sent to players with a valid key. Each game can have its own script.
- **Admin panel** (`/admin`): make premium or lifetime keys, delete keys, and reset device locks.
- **Discord bot**: type `/setup` once and it builds your whole server (channels, roles, messages) plus a ticket system that pings your moderators.

## 1. Customize it

Open **`config.js`** and change:

| Setting | What it does |
|---|---|
| `siteName` | Your hub's name (website + Roblox key window) |
| `discordInvite` | Your Discord invite link |
| `keyPrefix` | Start of every key, e.g. `ASTRA-XXXX-...` |
| `keyDurationHours` | How long free keys last |
| `checkpoints` | How many checkpoints, and your ad links (optional) |
| `games` | Games in the picker, and the kinds of script for each |

Put your scripts in **`scripts/games/`**, then list them under a game in `config.js`:

```js
{
  name: "My Game",
  placeId: 1234567890,          // from roblox.com/games/1234567890/...
  status: "Working",            // "Working", "Updating" or "Patched"
  scripts: [
    { name: "Auto Farm", file: "my-game-autofarm.lua" },
    { name: "ESP", file: "my-game-esp.lua" },
  ],
},
```

If a game has only one script, it runs as soon as the player picks the game.

## 2. Run it on your computer (to test)

You need [Node.js](https://nodejs.org) 18 or newer.

```bash
npm install
ADMIN_PASSWORD=pick-a-password npm start
```

Open http://localhost:3000.

## 3. Put it online (free)

**Render.com** (easiest):

1. Push this project to GitHub.
2. On [render.com](https://render.com), click **New → Web Service** and pick your repo.
3. Build command: `npm install`. Start command: `npm start`.
4. Under **Environment**, add `ADMIN_PASSWORD` with a strong password.
5. Deploy. Your site will be at `https://your-name.onrender.com`.

The loader script on your homepage uses your site's address automatically.

**Notes on free hosting**
- Render's free plan sleeps when nobody visits it. The site visits itself every 10 minutes to stay awake (see "Keep it awake" below).
- Keys are saved in `data/keys.json`. On free hosting this file can reset when the server restarts. That's fine for 24h free keys, but lifetime keys could be lost. To keep them, add a persistent disk and set `DATA_DIR` to its path.

## Linkvertise checkpoints with anti-bypass

1. **Make your links.** In the Linkvertise dashboard, create one link per checkpoint.
   Set each link's **target URL** to `https://YOUR-SITE/getkey/next`.
2. **Turn on Anti Bypassing** in your Linkvertise settings and copy the token it gives you.
   This applies to all of your Linkvertise links.
3. **Add the token to your server.** On Render: **Environment → Add variable**,
   name `LINKVERTISE_TOKEN`, value = the token. Don't put it in `config.js` or GitHub.
4. **Add the links to the site.** Paste each Linkvertise link into a checkpoint's `url` in `config.js`.
5. **Deploy.** Your server log should say `Linkvertise anti-bypass: ON`.

How it stops bypassers: when someone really finishes a Linkvertise link, Linkvertise adds a
secret `?hash=` to the target URL. The server sends it back to Linkvertise to confirm it.
Each hash works once and only for about 10 seconds. Bypass sites, fake hashes and reused
hashes are rejected, and the player is told to do the checkpoint again.

If players keep getting "couldn't check your checkpoint", look at your server logs.
`Token rejected` means `LINKVERTISE_TOKEN` is wrong.

## Discord server + ticket bot

The bot runs inside the website, so it's online whenever your site is.

**1. Make an empty server.** In Discord: **+ → Create My Own → For a club or community**.
(Optional: **Server Settings → Enable Community** so #announcements becomes a real announcement channel.)

**2. Make the bot.**
1. Go to https://discord.com/developers/applications → **New Application** → name it after your hub.
2. **Bot** tab → **Reset Token** → copy it. Treat it like a password.
3. **Installation** tab → under **Guild Install**, add scopes `bot` and `applications.commands`, and the permission `Administrator`.
   Open the **Install Link**, pick your server, and click **Authorize**.

**3. Give the token to your website.** On Render: **Environment → Add variable**, name `DISCORD_TOKEN`, value = the token.
Save. The site restarts and the log should say `Discord bot online as ...`.

**4. Build the server.** In any channel of your server, type `/setup` (add `website:https://your-site.onrender.com` the first time if it asks).
The bot creates everything below and posts a message in each channel:

| Category | Channels |
|---|---|
| ✦ START HERE | 👋┃welcome, 📜┃rules, 📣┃announcements, 🆕┃updates, 📝┃apply (read-only) |
| ✦ SCRIPT | 📥┃get-script, 🔑┃get-key, 🎮┃games (read-only) |
| ✦ COMMUNITY | 💬┃general, 📸┃media, 💡┃suggestions |
| ✦ SUPPORT | 🙋┃help, 🐛┃bug-reports, 🎫┃tickets |
| ✦ STAFF | 🔒┃staff-chat, 📁┃ticket-logs, 📥┃applications (staff only) |

**5. Pick your mods.** Give helpers the **Moderator** role. They can see tickets and get pinged for new ones.

**Tickets:** in 🎫┃tickets, players tap **Get Help**, **Report a Bug** or **Something Else**. A private channel opens
for that player and the staff, and the Moderator role gets pinged. **Close Ticket** deletes it and saves a transcript in 📁┃ticket-logs.
One open ticket per player.

**Ranks:** `/setup` creates a rank ladder — **Owner → Co-Owner → Admin → Moderator** — each hoisted with its own color.
Owner/Co-Owner/Admin have full control (Administrator); Moderator is the safe rank for regular helpers. The server owner
is given the **Owner** rank automatically. Hand out a rank by tapping a member → **Roles** → the rank.

**Staff applications:** in 📝┃apply, players tap **Apply for Staff** and fill in a 5-question form.
It lands in 📥┃applications with **✅ Accept** and **❌ Deny** buttons (admins only). Accepting gives them the
Moderator role, and the bot DMs them either way. One waiting application per player.
Type `/applications close` to turn the button off and `/applications open` to turn it back on.
Change the questions in `APPLICATION_QUESTIONS` in `src/discord/layout.js`.

**Changing it:** edit names and messages in `src/discord/layout.js`, push, then run `/setup` again. It reuses existing channels
and updates its own messages instead of making duplicates. Run it again after changing `games` in `config.js` to refresh 🎮┃games.

### Keep it awake
Free Render servers sleep after 15 minutes with no visitors, which turns the bot off and makes the script slow to load.
The site keeps itself awake by visiting its own `/health` page every 10 minutes (Render tells it its own address).
There's nothing to set up. If the bot still goes offline, add a free monitor on https://uptimerobot.com
that visits `https://your-site.onrender.com/health` every 5 minutes.

## Protecting your script code

Three things keep people from stealing your scripts:

1. **Keys gate the code.** The real scripts are only sent to someone with a valid key, and keys lock to one device.
2. **Scrambling (obfuscation).** Everything the website serves (the loader and your scripts) is scrambled before it's sent, so opening a URL or dumping the response shows an unreadable blob. It's on by default; set `obfuscate: false` in `config.js` only while testing.
3. **Watermark.** Each script the server sends secretly carries the key that requested it. If a script ever leaks in plain text, you can read the key off it and delete that key in `/admin`.

**Honest limit:** anyone who can *run* your script in an executor can also *capture* it with a dumper. No key system fully stops this, not even the big paid ones. The point is to stop casual theft and to catch whoever leaks. The watermark is your evidence.

**Close the biggest hole: make your GitHub private.** While the repo is public, anyone can read your scripts on github.com with no key at all. Making it private fixes that. On github.com → your repo → **Settings** → **Danger Zone** → **Change visibility** → **Make private**. After that, Render needs to connect through your GitHub account (not the public URL), so do this once you can log into GitHub.

## Settings you can set on the server

| Variable | Default | Meaning |
|---|---|---|
| `ADMIN_PASSWORD` | *(none: admin off)* | Password for `/admin` |
| `PORT` | `3000` | Port to run on (hosts set this for you) |
| `BASE_URL` | auto | Your site's address, if auto-detect gets it wrong |
| `DATA_DIR` | `./data` | Where keys are saved |
| `LINKVERTISE_TOKEN` | *(none: check off)* | Your Linkvertise Anti Bypassing token |
| `DISCORD_TOKEN` | *(none: bot off)* | Your Discord bot token |
| `KEEP_AWAKE` | on | Set to `off` to stop the site visiting itself every 10 minutes |

## How it works

```
Player runs loader  ──►  /loader.lua           (key window)
Get Key button      ──►  /getkey               (checkpoints → key)
Linkvertise done    ──►  /getkey/next?hash=…   (hash confirmed with Linkvertise)
Check Key button    ──►  /api/verify?key&hwid  (valid? lock to device)
Key OK              ──►  /api/scripts?key&hwid&place (game + script list for the picker)
Player picks one    ──►  /api/script?key&hwid&game&script  (sends that script)
```
