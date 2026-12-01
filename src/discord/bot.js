// Discord bot: /setup builds the server, and the ticket buttons open
// private channels that ping the Moderator role.
// Runs inside the website's process when DISCORD_TOKEN is set.

const {
  ActionRowBuilder,
  AttachmentBuilder,
  ButtonBuilder,
  ButtonStyle,
  ChannelType,
  Client,
  EmbedBuilder,
  Events,
  GatewayIntentBits,
  ModalBuilder,
  OverwriteType,
  PermissionFlagsBits: P,
  SlashCommandBuilder,
  TextInputBuilder,
  TextInputStyle,
} = require("discord.js");
const config = require("../../config");
const L = require("./layout");

const setupCommand = new SlashCommandBuilder()
  .setName("setup")
  .setDescription("Build the server: channels, roles, messages and tickets")
  .addStringOption((o) =>
    o.setName("website").setDescription("Your website link, e.g. https://astra-hub.onrender.com").setRequired(false)
  )
  .setDefaultMemberPermissions(P.Administrator);

const applicationsCommand = new SlashCommandBuilder()
  .setName("applications")
  .setDescription("Open or close staff applications")
  .addSubcommand((s) => s.setName("open").setDescription("Let people apply for staff"))
  .addSubcommand((s) => s.setName("close").setDescription("Stop new staff applications"))
  .setDefaultMemberPermissions(P.Administrator);

// ---------------------------------------------------------------- helpers

const isCategory = (c) => c.type === ChannelType.GuildCategory;

function overwrites(guild, access, modRole, botId) {
  const everyone = { id: guild.roles.everyone.id, type: OverwriteType.Role };
  const mod = { id: modRole.id, type: OverwriteType.Role };
  const bot = {
    id: botId,
    type: OverwriteType.Member,
    allow: [P.ViewChannel, P.SendMessages, P.EmbedLinks, P.AttachFiles, P.ReadMessageHistory, P.ManageChannels],
  };
  if (access === "readonly") {
    return [
      { ...everyone, allow: [P.ViewChannel, P.ReadMessageHistory], deny: [P.SendMessages, P.SendMessagesInThreads, P.CreatePublicThreads, P.CreatePrivateThreads] },
      { ...mod, allow: [P.SendMessages] },
      bot,
    ];
  }
  if (access === "staff") {
    return [
      { ...everyone, deny: [P.ViewChannel] },
      { ...mod, allow: [P.ViewChannel, P.SendMessages, P.ReadMessageHistory, P.AttachFiles] },
      bot,
    ];
  }
  return [];
}

async function findOrCreateRole(guild, opts, report) {
  const found = guild.roles.cache.find((r) => r.name === opts.name);
  if (found) return found;
  report.created.push(`role @${opts.name}`);
  return guild.roles.create(opts);
}

async function findOrCreateChannel(guild, opts, report) {
  const wantCategory = opts.type === ChannelType.GuildCategory;
  const found = guild.channels.cache.find((c) => c.name === opts.name && isCategory(c) === wantCategory);
  if (found) return found;
  report.created.push(wantCategory ? `category ${opts.name}` : `#${opts.name}`);
  const { announcement, ...createOpts } = opts;
  if (announcement) {
    // Announcement channels need Community turned on; fall back to a normal channel.
    try {
      return await guild.channels.create({ ...createOpts, type: ChannelType.GuildAnnouncement });
    } catch {
      /* fall through */
    }
  }
  return guild.channels.create(createOpts);
}

/** Edit the bot's message in a channel, or post one if there isn't any. */
async function upsertMessage(channel, payload, botId) {
  const recent = await channel.messages.fetch({ limit: 20 });
  const mine = recent.find((m) => m.author.id === botId);
  if (mine) await mine.edit(payload);
  else await channel.send(payload);
}

const findChannel = (guild, name) => guild.channels.cache.find((c) => c.name === name && !isCategory(c));

async function findBotMessage(channel, botId) {
  const recent = await channel.messages.fetch({ limit: 20 });
  return recent.find((m) => m.author.id === botId) || null;
}

/** Applications are open unless the apply button is turned off. */
function panelIsOpen(message) {
  const button = message?.components?.[0]?.components?.[0];
  return !(button && button.disabled);
}

function hasRole(member, roleId) {
  const roles = member?.roles;
  return Array.isArray(roles) ? roles.includes(roleId) : Boolean(roles?.cache?.has(roleId));
}

function ticketOwnerId(channel) {
  const m = /id:(\d+)/.exec(channel.topic || "");
  return m ? m[1] : null;
}

// ---------------------------------------------------------------- /setup

async function runSetup(guild, base, botId) {
  const report = { created: [] };

  // Create the rank ladder (Owner, Co-Owner, Admin, Moderator), highest first.
  let modRole = null;
  let ownerRole = null;
  for (const r of L.STAFF_ROLES) {
    const role = await findOrCreateRole(
      guild,
      { name: r.name, color: r.color, hoist: true, mentionable: true, permissions: r.permissions },
      report
    );
    if (r.name === L.MOD_ROLE) modRole = role;
    if (r.name === L.OWNER_ROLE) ownerRole = role;
  }

  // Give the server owner the Owner rank so they stand out, not look like a normal member.
  try {
    const owner = await guild.members.fetch(guild.ownerId);
    if (ownerRole && owner && !hasRole(owner, ownerRole.id)) {
      await owner.roles.add(ownerRole, "Server owner");
      report.created.push("gave you the Owner rank");
    }
  } catch (err) {
    console.error(`[discord] Couldn't assign the Owner rank automatically: ${err.message}`);
  }

  const ch = {};
  for (const section of L.LAYOUT) {
    const category = await findOrCreateChannel(
      guild,
      { name: section.category, type: ChannelType.GuildCategory, permissionOverwrites: overwrites(guild, section.access, modRole, botId) },
      report
    );
    for (const c of section.channels) {
      ch[c.key] = await findOrCreateChannel(
        guild,
        {
          name: c.name,
          type: ChannelType.GuildText,
          announcement: c.announcement,
          parent: category.id,
          topic: c.topic,
          permissionOverwrites: overwrites(guild, c.access || section.access, modRole, botId),
        },
        report
      );
    }
  }
  await findOrCreateChannel(
    guild,
    { name: L.TICKET_CATEGORY, type: ChannelType.GuildCategory, permissionOverwrites: overwrites(guild, "staff", modRole, botId) },
    report
  );

  const panel = ch.apply ? await findBotMessage(ch.apply, botId) : null;
  const posts = L.messages({ base, ch, appsOpen: panel ? panelIsOpen(panel) : true });
  for (const [key, payload] of Object.entries(posts)) {
    if (ch[key]) await upsertMessage(ch[key], payload, botId);
  }
  return { report, modRole, ch };
}

async function onSetup(i) {
  if (!i.memberPermissions?.has(P.Administrator)) {
    return i.reply({ content: "Only admins can run /setup.", ephemeral: true });
  }
  const base = (i.options.getString("website") || process.env.BASE_URL || process.env.RENDER_EXTERNAL_URL || "").replace(/\/+$/, "");
  if (!/^https?:\/\/\S+$/.test(base)) {
    return i.reply({ content: "Add your website link: `/setup website:https://your-site.onrender.com`", ephemeral: true });
  }
  await i.deferReply({ ephemeral: true });
  const { report, modRole, ch } = await runSetup(i.guild, base, i.client.user.id);
  const made = report.created.length ? `Created ${report.created.length} things.` : "Everything already existed, so I refreshed the messages.";
  await i.editReply(
    `✅ Done! ${made}\n\n` +
      `**Ranks (highest to lowest):** Owner → Co-Owner → Admin → Moderator.\n` +
      `You've been given **Owner**. Give **Co-Owner** / **Admin** to people you fully trust (they have full control), and **Moderator** to regular helpers.\n` +
      `To hand out a rank: tap the person → **Roles** → pick the rank.\n\n` +
      `**Next:**\n` +
      `• ${modRole} gets pinged for tickets and staff applications.\n` +
      `• Check out ${ch.welcome}, ${ch.tickets} and ${ch.apply}.\n` +
      `• Turn staff applications on or off with \`/applications open\` or \`/applications close\`.\n` +
      `• Change names or messages in \`src/discord/layout.js\`, then run /setup again.`
  );
}

// ---------------------------------------------------------------- tickets

async function openTicket(i, typeId) {
  const type = L.TICKET_TYPES[typeId];
  if (!type) return;
  await i.deferReply({ ephemeral: true });
  const guild = i.guild;
  const user = i.user;

  const existing = guild.channels.cache.find((c) => c.parent?.name === L.TICKET_CATEGORY && ticketOwnerId(c) === user.id);
  if (existing) return i.editReply(`You already have a ticket open: ${existing}`);

  const modRole = guild.roles.cache.find((r) => r.name === L.MOD_ROLE);
  let category = guild.channels.cache.find((c) => isCategory(c) && c.name === L.TICKET_CATEGORY);
  if (!category) {
    if (!modRole) return i.editReply("Tickets aren't set up yet. Ask an admin to run /setup.");
    category = await guild.channels.create({
      name: L.TICKET_CATEGORY,
      type: ChannelType.GuildCategory,
      permissionOverwrites: overwrites(guild, "staff", modRole, i.client.user.id),
    });
  }

  const safeName = `${typeId}-${user.username}`.toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 90) || `${typeId}-ticket`;
  const perms = [
    { id: guild.roles.everyone.id, type: OverwriteType.Role, deny: [P.ViewChannel] },
    { id: user.id, type: OverwriteType.Member, allow: [P.ViewChannel, P.SendMessages, P.ReadMessageHistory, P.AttachFiles, P.EmbedLinks] },
    { id: i.client.user.id, type: OverwriteType.Member, allow: [P.ViewChannel, P.SendMessages, P.ReadMessageHistory, P.EmbedLinks, P.AttachFiles, P.ManageChannels] },
  ];
  if (modRole) {
    perms.push({ id: modRole.id, type: OverwriteType.Role, allow: [P.ViewChannel, P.SendMessages, P.ReadMessageHistory, P.AttachFiles, P.ManageMessages] });
  }

  const channel = await guild.channels.create({
    name: safeName,
    type: ChannelType.GuildText,
    parent: category.id,
    topic: `${type.label} ticket for ${user.username} | id:${user.id}`,
    permissionOverwrites: perms,
  });

  await channel.send({
    content: `${modRole ? `${modRole} ` : ""}New **${type.label}** ticket from ${user}`,
    embeds: [
      new EmbedBuilder()
        .setColor(type.color)
        .setTitle(`${type.emoji} ${type.label}`)
        .setDescription(`Hey ${user}, thanks for reaching out! A moderator will be with you soon.\n\n${type.intro}`)
        .setTimestamp(),
    ],
    components: [
      new ActionRowBuilder().addComponents(
        new ButtonBuilder().setCustomId("ticket:close").setLabel("Close Ticket").setEmoji("🔒").setStyle(ButtonStyle.Danger)
      ),
    ],
    allowedMentions: { users: [user.id], roles: modRole ? [modRole.id] : [] },
  });

  await i.editReply(`✅ Your ticket is open: ${channel}`);
}

async function askClose(i) {
  if (!ticketOwnerId(i.channel)) return i.reply({ content: "This isn't a ticket channel.", ephemeral: true });
  await i.reply({
    content: "Close this ticket? The channel will be deleted.",
    components: [
      new ActionRowBuilder().addComponents(
        new ButtonBuilder().setCustomId("ticket:confirm").setLabel("Yes, close it").setStyle(ButtonStyle.Danger)
      ),
    ],
    ephemeral: true,
  });
}

async function closeTicket(i) {
  const channel = i.channel;
  const ownerId = ticketOwnerId(channel);
  if (!ownerId) return i.reply({ content: "This isn't a ticket channel.", ephemeral: true });
  await i.update({ content: "Closing...", components: [] });

  const history = await channel.messages.fetch({ limit: 100 });
  const transcript = [...history.values()]
    .reverse()
    .map((m) => {
      const extras = [...m.attachments.values()].map((a) => a.url);
      if (m.embeds.length) extras.push("[embed]");
      return `[${m.createdAt.toISOString()}] ${m.author.username}: ${m.content}${extras.length ? " " + extras.join(" ") : ""}`;
    })
    .join("\n");

  await channel.send(`🔒 Ticket closed by ${i.user}. This channel will be deleted in 5 seconds.`);

  const logs = i.guild.channels.cache.find((c) => c.name === L.TICKET_LOGS);
  if (logs) {
    await logs
      .send({
        embeds: [
          new EmbedBuilder()
            .setColor(L.COLORS.red)
            .setTitle(`🔒 Ticket closed: #${channel.name}`)
            .addFields(
              { name: "Opened by", value: `<@${ownerId}>`, inline: true },
              { name: "Closed by", value: `${i.user}`, inline: true },
              { name: "Messages", value: String(history.size), inline: true }
            )
            .setTimestamp(),
        ],
        files: [new AttachmentBuilder(Buffer.from(transcript || "(empty)", "utf8"), { name: `${channel.name}.txt` })],
        allowedMentions: { parse: [] },
      })
      .catch((err) => console.error("[discord] Couldn't post ticket log:", err.message));
  }

  setTimeout(() => channel.delete("Ticket closed").catch((err) => console.error("[discord] Couldn't delete ticket:", err.message)), 5000);
}

// ---------------------------------------------------------------- staff applications

async function onApplications(i) {
  if (!i.memberPermissions?.has(P.Administrator)) {
    return i.reply({ content: "Only admins can open or close applications.", ephemeral: true });
  }
  const open = i.options.getSubcommand() === "open";
  await i.deferReply({ ephemeral: true });
  const channel = findChannel(i.guild, L.APPLY_CHANNEL);
  if (!channel) return i.editReply("There's no apply channel yet. Run /setup first.");
  await upsertMessage(channel, L.applyPanel(open), i.client.user.id);
  await i.editReply(
    open
      ? `🟢 Staff applications are **open**. People can apply in ${channel}.`
      : `🔴 Staff applications are **closed**. The button in ${channel} is turned off.`
  );
}

async function onApplyClick(i) {
  const modRole = i.guild.roles.cache.find((r) => r.name === L.MOD_ROLE);
  if (modRole && hasRole(i.member, modRole.id)) {
    return i.reply({ content: "You're already on the staff team! 🎉", ephemeral: true });
  }
  const modal = new ModalBuilder().setCustomId("app:submit").setTitle(`Apply for ${config.siteName} Staff`.slice(0, 45));
  modal.addComponents(
    ...L.APPLICATION_QUESTIONS.map((q) => {
      const input = new TextInputBuilder()
        .setCustomId(q.id)
        .setLabel(q.label)
        .setStyle(q.style === "paragraph" ? TextInputStyle.Paragraph : TextInputStyle.Short)
        .setRequired(!q.optional)
        .setMaxLength(q.max || 400);
      if (q.placeholder) input.setPlaceholder(q.placeholder);
      return new ActionRowBuilder().addComponents(input);
    })
  );
  await i.showModal(modal);
}

async function onApplySubmit(i) {
  await i.deferReply({ ephemeral: true });
  const botId = i.client.user.id;
  const applyChannel = findChannel(i.guild, L.APPLY_CHANNEL);
  const panel = applyChannel ? await findBotMessage(applyChannel, botId) : null;
  if (panel && !panelIsOpen(panel)) return i.editReply("Sorry, applications just closed. Check back later!");

  const reviewChannel = findChannel(i.guild, L.APPLICATIONS_CHANNEL);
  if (!reviewChannel) return i.editReply("Applications aren't set up yet. Ask an admin to run /setup.");

  const footer = `Applicant ID: ${i.user.id}`;
  const recent = await reviewChannel.messages.fetch({ limit: 100 });
  const waiting = recent.find((m) => m.author.id === botId && m.components.length && m.embeds[0]?.footer?.text === footer);
  if (waiting) return i.editReply("You already have an application waiting. The staff will get back to you soon!");

  const answers = L.APPLICATION_QUESTIONS.map((q) => ({
    name: q.label,
    value: (i.fields.getTextInputValue(q.id) || "").trim().slice(0, 1024) || "(no answer)",
  }));
  await reviewChannel.send({
    embeds: [
      new EmbedBuilder()
        .setColor(L.COLORS.blue)
        .setTitle(`📝 Staff application: ${i.user.username}`)
        .setDescription(`From ${i.user}`)
        .addFields(answers)
        .setFooter({ text: footer })
        .setTimestamp(),
    ],
    components: [
      new ActionRowBuilder().addComponents(
        new ButtonBuilder().setCustomId(`app:accept:${i.user.id}`).setLabel("Accept").setEmoji("✅").setStyle(ButtonStyle.Success),
        new ButtonBuilder().setCustomId(`app:deny:${i.user.id}`).setLabel("Deny").setEmoji("❌").setStyle(ButtonStyle.Danger)
      ),
    ],
    allowedMentions: { parse: [] },
  });
  await i.editReply("✅ Application sent! You'll get a DM when the staff decide.");
}

async function onDecision(i, accepted, userId) {
  if (!i.memberPermissions?.has(P.ManageRoles)) {
    return i.reply({ content: "Only admins can accept or deny applications.", ephemeral: true });
  }
  await i.deferUpdate();
  const guild = i.guild;
  const notes = [];
  const member = await guild.members.fetch(userId).catch(() => null);
  if (!member) notes.push("They're not in the server anymore.");

  if (accepted && member) {
    const modRole = guild.roles.cache.find((r) => r.name === L.MOD_ROLE);
    if (!modRole) notes.push("There's no Moderator role. Run /setup.");
    else {
      await member.roles
        .add(modRole, `Staff application accepted by ${i.user.username}`)
        .then(() => notes.push(`Gave them ${modRole}.`))
        .catch(() => notes.push("Couldn't give the role. In Server Settings → Roles, drag the bot's role above Moderator."));
    }
  }
  if (member) {
    const dm = accepted
      ? `🎉 Your staff application for **${guild.name}** was accepted! Welcome to the team.`
      : `Thanks for applying to **${guild.name}**. Your staff application wasn't accepted this time, but you can apply again later.`;
    await member
      .send(dm)
      .then(() => notes.push("They got a DM."))
      .catch(() => notes.push("Couldn't DM them (their DMs are closed)."));
  }

  const embed = EmbedBuilder.from(i.message.embeds[0])
    .setColor(accepted ? L.COLORS.green : L.COLORS.red)
    .addFields({ name: accepted ? "✅ Accepted" : "❌ Denied", value: `By ${i.user}\n${notes.join("\n")}`.slice(0, 1024) });
  await i.editReply({ embeds: [embed], components: [] });
}

// ---------------------------------------------------------------- startup

async function registerCommands(guild) {
  try {
    await guild.commands.set([setupCommand.toJSON(), applicationsCommand.toJSON()]);
  } catch (err) {
    console.error(`[discord] Couldn't add /setup in "${guild.name}". Re-invite the bot with the applications.commands scope. (${err.message})`);
  }
}

async function handleInteraction(i) {
  try {
    if (i.isChatInputCommand() && i.commandName === "setup") return await onSetup(i);
    if (i.isChatInputCommand() && i.commandName === "applications") return await onApplications(i);
    if (i.isModalSubmit() && i.customId === "app:submit") return await onApplySubmit(i);
    if (i.isButton() && i.customId.startsWith("app:")) {
      const [, action, userId] = i.customId.split(":");
      if (action === "apply") return await onApplyClick(i);
      if (action === "accept" || action === "deny") return await onDecision(i, action === "accept", userId);
    }
    if (i.isButton() && i.customId.startsWith("ticket:")) {
      const [, action, arg] = i.customId.split(":");
      if (action === "open") return await openTicket(i, arg);
      if (action === "close") return await askClose(i);
      if (action === "confirm") return await closeTicket(i);
    }
  } catch (err) {
    console.error("[discord]", err);
    const msg = "Something went wrong. Make sure the bot has the Administrator permission, then try again.";
    if (i.deferred || i.replied) await i.editReply({ content: msg, components: [] }).catch(() => {});
    else await i.reply({ content: msg, ephemeral: true }).catch(() => {});
  }
}

/**
 * Phones often paste tokens with invisible characters, spaces or line breaks,
 * which makes Discord reject the login ("invalid Authorization header").
 * Bot tokens only use letters, numbers, "." "_" and "-", so keep just those.
 */
function cleanToken(raw) {
  let token = String(raw || "");
  if (token.includes("=")) token = token.slice(token.lastIndexOf("=") + 1); // pasted "DISCORD_TOKEN=..."
  token = token.trim().replace(/^(bot|bearer)\s+/i, "");
  const cleaned = token.replace(/[^A-Za-z0-9._-]/g, "");
  const removed = token.length - cleaned.length;
  if (removed > 0) console.log(`[discord] Removed ${removed} hidden or extra character(s) from DISCORD_TOKEN.`);
  if (!/^[\w-]{20,}\.[\w-]{4,}\.[\w-]{20,}$/.test(cleaned)) {
    console.error(
      "[discord] DISCORD_TOKEN doesn't look like a bot token. On the Discord developer site open Bot, tap Reset Token, " +
        "then Copy. (The Client Secret, Application ID and Public Key are different things.)"
    );
  }
  return cleaned;
}

function start(rawToken) {
  const token = cleanToken(rawToken);
  const client = new Client({ intents: [GatewayIntentBits.Guilds] });
  client.once(Events.ClientReady, async (c) => {
    console.log(`Discord bot online as ${c.user.tag} in ${c.guilds.cache.size} server(s)`);
    for (const guild of c.guilds.cache.values()) await registerCommands(guild);
  });
  client.on(Events.GuildCreate, registerCommands);
  client.on(Events.InteractionCreate, handleInteraction);
  client.on(Events.Error, (err) => console.error("[discord]", err.message));
  client.login(token).catch((err) => console.error(`[discord] Login failed. Check DISCORD_TOKEN. (${err.message})`));
  return client;
}

module.exports = { start, cleanToken, runSetup, handleInteraction, setupCommand, applicationsCommand };
