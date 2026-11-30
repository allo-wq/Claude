# Astra Hub: Script Hub + Key System

A script hub website with a key system for Delta and other Roblox executors.

- **Homepage**: shows your hub name, the loader script with a Copy button, how it works, supported games, and your Discord.
- **Get Key page**: players finish checkpoints (a timer, or your ad links) and get a key that lasts 24 hours.
- **Key window in Roblox**: the loader opens a window where players paste their key. The key is saved on their device.
- **Device lock**: a key locks to the first device that uses it, so people can't share keys.
- **Protected scripts**: your real scripts are only sent to players with a valid key. Each game can have its own script.
- **Admin panel** (`/admin`): make premium or lifetime keys, delete keys, and reset device locks.

## 1. Customize it

Open **`config.js`** and change:

| Setting | What it does |
|---|---|
| `siteName` | Your hub's name (website + Roblox key window) |
| `discordInvite` | Your Discord invite link |
| `keyPrefix` | Start of every key, e.g. `ASTRA-XXXX-...` |
| `keyDurationHours` | How long free keys last |
| `checkpoints` | How many checkpoints, and your ad links (optional) |
| `games` | Games your hub supports and which script runs in each |

Put your scripts in **`scripts/games/`**. `universal.lua` runs in any game that isn't listed in `config.js`.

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
- Render's free plan sleeps when nobody visits it, so the first load after a break can take up to about 50 seconds. A paid plan, or Railway, keeps it awake.
- Keys are saved in `data/keys.json`. On free hosting this file can reset when the server restarts. That's fine for 24h free keys, but lifetime keys could be lost. To keep them, add a persistent disk and set `DATA_DIR` to its path.

## Earning money from checkpoints (optional)

1. Make an ad link on Linkvertise, Lootlabs, Work.ink, etc.
2. Set its destination to `https://YOUR-SITE/getkey/next`.
3. Paste the ad link into a checkpoint's `url` in `config.js`.

Players who finish a checkpoint too quickly are sent back to do it again (`checkpointMinSeconds`).

## Settings you can set on the server

| Variable | Default | Meaning |
|---|---|---|
| `ADMIN_PASSWORD` | *(none: admin off)* | Password for `/admin` |
| `PORT` | `3000` | Port to run on (hosts set this for you) |
| `BASE_URL` | auto | Your site's address, if auto-detect gets it wrong |
| `DATA_DIR` | `./data` | Where keys are saved |

## How it works

```
Player runs loader  ──►  /loader.lua           (key window)
Get Key button      ──►  /getkey               (checkpoints → key)
Check Key button    ──►  /api/verify?key&hwid  (valid? lock to device)
Key OK              ──►  /api/script?key&hwid&place  (sends that game's script)
```
