// =====================================================================
//  YOUR DISCORD SERVER LAYOUT
//  Edit names and messages here, push to GitHub, then run /setup again.
//  /setup reuses channels that already exist (matched by name) and
//  updates the bot's messages instead of posting duplicates.
// =====================================================================

const {
  ActionRowBuilder,
  ButtonBuilder,
  ButtonStyle,
  EmbedBuilder,
  PermissionFlagsBits: P,
} = require("discord.js");
const config = require("../../config");

const MOD_ROLE = "Moderator";
const TICKET_CATEGORY = "🎫 OPEN TICKETS";
const TICKET_LOGS = "📁┃ticket-logs";

// What each role can do.
const MOD_PERMISSIONS = [P.ManageMessages, P.ModerateMembers, P.KickMembers, P.ManageThreads, P.ViewAuditLog];

// access: "readonly" = everyone reads, only staff post
//         "public"   = everyone can talk
//         "staff"    = only Moderators (and admins) can see it
const LAYOUT = [
  {
    category: "✦ START HERE",
    access: "readonly",
    channels: [
      { key: "welcome", name: "👋┃welcome", topic: "Start here!" },
      { key: "rules", name: "📜┃rules", topic: "Read these before you chat." },
      { key: "announcements", name: "📣┃announcements", topic: "Big news. Turn on notifications!", announcement: true },
      { key: "updates", name: "🆕┃updates", topic: "Every change to the hub and scripts." },
    ],
  },
  {
    category: "✦ SCRIPT",
    access: "readonly",
    channels: [
      { key: "getScript", name: "📥┃get-script", topic: "Copy the loader and run it in your executor." },
      { key: "getKey", name: "🔑┃get-key", topic: "How to get your free key." },
      { key: "games", name: "🎮┃games", topic: "Supported games and their status." },
    ],
  },
  {
    category: "✦ COMMUNITY",
    access: "public",
    channels: [
      { key: "general", name: "💬┃general", topic: "Chat about anything." },
      { key: "media", name: "📸┃media", topic: "Screenshots and clips." },
      { key: "suggestions", name: "💡┃suggestions", topic: "Ideas for new scripts and features." },
    ],
  },
  {
    category: "✦ SUPPORT",
    access: "public",
    channels: [
      { key: "help", name: "🙋┃help", topic: "Ask for help with the script or key." },
      { key: "bugReports", name: "🐛┃bug-reports", topic: "Something broken? Report it here." },
      { key: "tickets", name: "🎫┃tickets", topic: "Open a private ticket with the staff.", access: "readonly" },
    ],
  },
  {
    category: "✦ STAFF",
    access: "staff",
    channels: [
      { key: "staffChat", name: "🔒┃staff-chat", topic: "Staff only." },
      { key: "ticketLogs", name: TICKET_LOGS, topic: "Closed tickets and their transcripts." },
    ],
  },
];

const COLORS = {
  purple: 0x8b5cf6,
  cyan: 0x22d3ee,
  green: 0x4ade80,
  amber: 0xfbbf24,
  red: 0xf87171,
  blue: 0x60a5fa,
  orange: 0xfb923c,
};

// Ticket buttons. Each opens a private channel and pings the Moderator role.
const TICKET_TYPES = {
  help: {
    label: "Get Help",
    emoji: "🙋",
    style: ButtonStyle.Primary,
    color: COLORS.blue,
    intro: "Tell us what's wrong:\n• Which **executor** you use\n• Which **game** and **script**\n• What happens (error message or screenshot)",
  },
  bug: {
    label: "Report a Bug",
    emoji: "🐛",
    style: ButtonStyle.Secondary,
    color: COLORS.orange,
    intro: "Fill this in so we can fix it fast:\n```\nExecutor:\nGame:\nScript:\nWhat happened:\n```\nA screenshot or video helps a lot.",
  },
  other: {
    label: "Something Else",
    emoji: "💬",
    style: ButtonStyle.Secondary,
    color: COLORS.purple,
    intro: "Tell us what you need and a moderator will help you.",
  },
};

const link = (label, url, emoji) => new ButtonBuilder().setStyle(ButtonStyle.Link).setLabel(label).setURL(url).setEmoji(emoji);
const row = (...buttons) => new ActionRowBuilder().addComponents(...buttons);

const STATUS_DOT = { working: "🟢", updating: "🟡", patched: "🔴" };

/**
 * The message the bot posts in each channel.
 * @param {{ base: string, ch: Record<string, { id: string }> }} ctx
 */
function messages({ base, ch }) {
  const site = config.siteName;
  const at = (key) => (ch[key] ? `<#${ch[key].id}>` : `#${key}`);
  const loader = `loadstring(game:HttpGet("${base}/loader.lua"))()`;

  return {
    welcome: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.purple)
          .setTitle(`👋 Welcome to ${site}!`)
          .setDescription(
            `${config.tagline}\n\n` +
              `**Start here**\n` +
              `> 📜 Read the rules in ${at("rules")}\n` +
              `> 📥 Grab the script in ${at("getScript")}\n` +
              `> 🔑 Get your free key in ${at("getKey")}\n` +
              `> 🎫 Need staff? Open a ticket in ${at("tickets")}`
          )
          .setFooter({ text: `${site} • Not affiliated with Roblox` }),
      ],
      components: [row(link("Website", base, "🌐"), link("Get Key", `${base}/getkey`, "🔑"))],
    },

    rules: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.red)
          .setTitle("📜 Server Rules")
          .setDescription(
            [
              "**1. Be respectful.** No harassment, hate speech or threats.",
              "**2. No spam.** No flooding, mass pings or copy-paste walls.",
              "**3. No advertising.** No other hubs, servers or links without permission.",
              "**4. Don't share or sell keys.** Keys lock to one device anyway.",
              "**5. Keep it clean.** No NSFW or gore.",
              "**6. No scams.** No fake links, account selling or trading.",
              "**7. Use the right channel.** Script problems go in Support.",
              "**8. Follow Discord's rules:** https://discord.com/terms",
            ].join("\n\n")
          )
          .setFooter({ text: "Breaking the rules can get you muted, kicked or banned." }),
      ],
    },

    announcements: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.cyan)
          .setTitle(`📣 ${site} is live!`)
          .setDescription(
            `The website is up and the key system is running.\n\n` +
              `**Get started:** ${at("getScript")}\n\n` +
              `🔔 Turn on notifications for this channel so you never miss a drop.`
          )
          .setTimestamp(),
      ],
    },

    updates: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.green)
          .setTitle("🆕 v1.0: Launch")
          .addFields(
            { name: "✅ Added", value: "• Free 24h keys with checkpoints\n• Game and script picker\n• Universal script" },
            { name: "🔧 Coming soon", value: "• More games\n• More script options" }
          )
          .setTimestamp(),
      ],
    },

    getScript: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.purple)
          .setTitle("📥 Get the Script")
          .setDescription(
            `Copy this and run it in your executor:\n\`\`\`lua\n${loader}\n\`\`\`\n` +
              `**Works on:** ${config.executors.join(", ")}\n\n` +
              `No key yet? Check ${at("getKey")}.`
          ),
      ],
      components: [row(link("Open Website", base, "🌐"))],
    },

    getKey: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.amber)
          .setTitle("🔑 How to Get a Key")
          .setDescription(
            [
              "**1.** Run the script. The key window pops up.",
              "**2.** Tap **Get Key**. The link is copied.",
              "**3.** Open it in your browser and finish the checkpoints.",
              "**4.** Copy your key and paste it in the key window.",
              "**5.** Tap **Check Key**, pick your game and script. Done!",
            ].join("\n") +
              `\n\n⏰ Free keys last **${config.keyDurationHours} hours** and lock to your device.\n` +
              `🚫 Bypassers get sent back. Just do the checkpoints.`
          ),
      ],
      components: [row(link("Get Key", `${base}/getkey`, "🔑"))],
    },

    games: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.cyan)
          .setTitle("🎮 Supported Games")
          .setDescription("🟢 Working  •  🟡 Updating  •  🔴 Patched")
          .addFields(
            config.games.slice(0, 25).map((g) => {
              const scripts = (Array.isArray(g.scripts) && g.scripts.length ? g.scripts : [{ name: "Main Script" }]).map((s) => s.name);
              const dot = STATUS_DOT[String(g.status).toLowerCase()] || "🟡";
              return { name: `${dot} ${g.name}`, value: scripts.map((s) => `• ${s}`).join("\n"), inline: true };
            })
          )
          .setFooter({ text: "Last updated" })
          .setTimestamp(),
      ],
    },

    help: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.blue)
          .setTitle("🙋 Need Help?")
          .setDescription(
            `Ask here and the community will help.\n\n` +
              `**Before you ask:**\n` +
              `• Make sure your executor is up to date\n` +
              `• Get a fresh key if yours expired\n` +
              `• Check ${at("games")} to see if your game is patched\n\n` +
              `Need a moderator? Open a ticket in ${at("tickets")}.`
          ),
      ],
    },

    bugReports: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.orange)
          .setTitle("🐛 Reporting a Bug")
          .setDescription(
            "Use this format so we can fix it fast:\n```\nExecutor:\nGame:\nScript:\nWhat happened:\n```\nAdd a screenshot or video if you can."
          ),
      ],
    },

    tickets: {
      embeds: [
        new EmbedBuilder()
          .setColor(COLORS.purple)
          .setTitle("🎫 Support Tickets")
          .setDescription(
            "Need a moderator? Tap a button and a **private channel** opens for just you and the staff.\n\n" +
              Object.values(TICKET_TYPES)
                .map((t) => `${t.emoji} **${t.label}**`)
                .join("\n")
          ),
      ],
      components: [
        row(
          ...Object.entries(TICKET_TYPES).map(([id, t]) =>
            new ButtonBuilder().setCustomId(`ticket:open:${id}`).setLabel(t.label).setEmoji(t.emoji).setStyle(t.style)
          )
        ),
      ],
    },
  };
}

module.exports = { LAYOUT, MOD_ROLE, MOD_PERMISSIONS, TICKET_CATEGORY, TICKET_LOGS, TICKET_TYPES, COLORS, messages };
