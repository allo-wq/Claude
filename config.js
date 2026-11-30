// =====================================================================
//  EDIT THIS FILE to customize your script hub.
//  After changing it, restart the server (or redeploy).
// =====================================================================

module.exports = {
  // Your hub's name. Shows on the website AND in the Roblox key window.
  siteName: "Astra Hub",

  // One line under the name on the homepage.
  tagline: "Fast, clean scripts for Delta and every major executor. Get a free key in under a minute.",

  // Your Discord invite link (make it "never expire" in Discord's invite settings).
  discordInvite: "https://discord.gg/your-invite-here",

  // ---------------- Key system ----------------

  // Keys look like ASTRA-ABCD-EFGH-JKLM-NPQR
  keyPrefix: "ASTRA",

  // How long a free key lasts.
  keyDurationHours: 24,

  // Checkpoints users go through before they get a key.
  //  - Leave `url` empty for a simple wait timer (works out of the box).
  //  - To earn money, paste a Linkvertise link in `url`. In Linkvertise, set that
  //    link's TARGET URL to:  https://YOUR-SITE/getkey/next
  //  - Anti-bypass: turn on "Anti Bypassing" in Linkvertise and put the token it
  //    gives you in the LINKVERTISE_TOKEN setting on your server (NOT in this file).
  //    Then every checkpoint with a `url` is checked with Linkvertise, so bypassers
  //    get sent back. Add `antiBypass: false` to a checkpoint that isn't Linkvertise.
  //  - Add or remove entries to change how many checkpoints there are.
  //    Use an empty list [] to hand out keys instantly.
  checkpoints: [
    { name: "Checkpoint 1", url: "" },
    { name: "Checkpoint 2", url: "" },
  ],

  // Minimum seconds a checkpoint must take (stops people skipping them).
  checkpointMinSeconds: 10,

  // File the loader saves the key to on the player's device,
  // so they don't need to paste it again until it expires.
  keyFileName: "AstraHub_Key.txt",

  // ---------------- Homepage lists ----------------

  // Executors shown on the homepage.
  executors: ["Delta", "Codex", "Arceus X", "Fluxus", "Hydrogen", "Wave"],

  // Games your hub supports.
  //  - `placeId`: the number in the game's Roblox URL (roblox.com/games/<placeId>/...).
  //    Use a list like [111, 222] if one game has several places.
  //  - `file`: the script inside scripts/games/ that runs in that game.
  //  - `status`: "Working", "Updating" or "Patched".
  //  - The entry with `universal: true` runs in any game that isn't listed.
  games: [
    { name: "Universal", universal: true, file: "universal.lua", status: "Working" },
    { name: "Example Game", placeId: 1234567890, file: "example-game.lua", status: "Updating" },
  ],
};
