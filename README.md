# Astra Hub: Script Hub + Key System

A script hub website with a key system for Delta and other Roblox executors.

- **Homepage**: shows your hub name, the loader script with a Copy button, how it works, supported games, and your Discord.
- **Get Key page**: players finish checkpoints (a timer, or your ad links) and get a key that lasts 24 hours.
- **Key window in Roblox**: the loader opens a window where players paste their key. The key is saved on their device.
- **Script picker**: after the key check, players pick a game, then the kind of script they want (e.g. Auto Farm or ESP). The game they're in shows first.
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
- Render's free plan sleeps when nobody visits it, so the first load after a break can take up to about 50 seconds. A paid plan, or Railway, keeps it awake.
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

## Settings you can set on the server

| Variable | Default | Meaning |
|---|---|---|
| `ADMIN_PASSWORD` | *(none: admin off)* | Password for `/admin` |
| `PORT` | `3000` | Port to run on (hosts set this for you) |
| `BASE_URL` | auto | Your site's address, if auto-detect gets it wrong |
| `DATA_DIR` | `./data` | Where keys are saved |
| `LINKVERTISE_TOKEN` | *(none: check off)* | Your Linkvertise Anti Bypassing token |

## How it works

```
Player runs loader  ──►  /loader.lua           (key window)
Get Key button      ──►  /getkey               (checkpoints → key)
Linkvertise done    ──►  /getkey/next?hash=…   (hash confirmed with Linkvertise)
Check Key button    ──►  /api/verify?key&hwid  (valid? lock to device)
Key OK              ──►  /api/scripts?key&hwid&place (game + script list for the picker)
Player picks one    ──►  /api/script?key&hwid&game&script  (sends that script)
```
