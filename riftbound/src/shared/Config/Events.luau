--[[
	Config/Events
	Dimension events (ARCHITECTURE §7). Data only.

	Events.Schedule           timer settings for EventService
	Events.List               ordered ids
	Events.Defs[id]           definition (see docs/CONFIG_REFERENCE.md)
	Events.Get(id)            def or nil

	Params holds the server gameplay numbers for each event (EventService reads them);
	Lighting/Visual/Sounds are for the client event controller. Percent damage values are a
	fraction of the victim's MaxHealth per second unless the name says otherwise.
	Lighting values are targets to tween to from the zone/default lighting over
	Lighting.TransitionTime and back when the event ends.
]]

local Events = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Events.Schedule = {
	FirstDelay = 180, -- seconds after server start
	Interval = { Min = 360, Max = 540 }, -- between the end of one event and the next warning
	WarnTime = 20, -- seconds of "Warn" phase before "Start"
	NoRepeat = true, -- never pick the same event twice in a row
	MinPlayers = 1,
}

Events.List = { "gravity_collapse", "monster_invasion", "frozen_dimension", "reality_corruption", "meteor_shower", "void_storm" }

Events.Defs = {
	gravity_collapse = {
		Id = "gravity_collapse",
		Name = "Gravity Collapse",
		Description = "The rift loosens gravity's grip. Leap across rooftops, but beware the gravity pulses that hurl everything skyward.",
		Icon = "⇡",
		Color = rgb(167, 139, 250),
		Duration = { Min = 90, Max = 150 },
		Weight = 10,
		WarnText = "Gravity is destabilising... a Gravity Collapse is coming!",
		StartText = "GRAVITY COLLAPSE! The world feels weightless.",
		EndText = "Gravity returns to normal.",
		Params = {
			Gravity = 45,
			NormalGravity = 196.2,
			PulseInterval = { Min = 9, Max = 15 },
			PulseWarn = 1.5, -- seconds of warning (CombatFX Kind "GravityPulseWarn") before a pulse
			PulseUpVelocity = 95, -- studs/s added upward to players and enemies
			PulseRandomHorizontal = 25, -- random horizontal studs/s
			PulseAffectsEnemies = true,
			FallDamage = false,
			JumpPowerMultiplier = 1.0,
		},
		Rewards = { XP = 350, XPPerLevel = 30, Shards = 120, ShardsPerLevel = 6, Cores = 0, DropTable = "event_reward" },
		Lighting = {
			TransitionTime = 4,
			Ambient = rgb(90, 70, 140),
			OutdoorAmbient = rgb(130, 100, 190),
			FogColor = rgb(70, 45, 120),
			FogEnd = 1100,
			Brightness = 2.2,
			ColorCorrection = { TintColor = rgb(225, 210, 255), Saturation = 0.15, Contrast = 0.08, Brightness = 0.02 },
			Atmosphere = { Density = 0.32, Color = rgb(170, 140, 230), Decay = rgb(90, 60, 160), Haze = 1.6, Glare = 0.4, Offset = 0.1 },
			SkyTint = rgb(150, 110, 230),
			Bloom = { Intensity = 1.1, Size = 30, Threshold = 0.9 },
		},
		Visual = {
			Particles = "FloatingDebris",
			ParticleColor = rgb(196, 181, 253),
			CameraSway = 0.6,
			ScreenEffect = "None",
		},
		Sounds = { Warn = "EventWarn", Start = "GravityShift", End = "EventEnd", Loop = "RiftHum", Pulse = "GravityPulse" },
	},

	monster_invasion = {
		Id = "monster_invasion",
		Name = "Monster Invasion",
		Description = "Rifts tear open across the world and spawn hordes hunting every survivor. Kill fast: every kill grants bonus XP.",
		Icon = "☠",
		Color = rgb(244, 63, 94),
		Duration = { Min = 100, Max = 150 },
		Weight = 12,
		WarnText = "Rift portals are forming... a Monster Invasion is imminent!",
		StartText = "MONSTER INVASION! Defend yourselves!",
		EndText = "The invasion rifts collapse.",
		Params = {
			XPMultiplier = 1.5,
			WaveInterval = 22,
			WaveSize = { Min = 3, Max = 6 }, -- per player
			MaxPerPlayer = 9,
			MaxEnemies = 45,
			SpawnRadius = { Min = 28, Max = 48 },
			PortalTime = 2.5, -- portal opens (EnemyFX Spawn) this long before enemies emerge
			EnemyPool = { { Id = "rift_spawn", Weight = 6 }, { Id = "rift_ravager", Weight = 3 }, { Id = "rift_warden", Weight = 1 } },
			LevelOffset = { Min = -1, Max = 2 }, -- relative to the targeted player
			BonusShardsPerKill = 3,
			ExcludeSafeZones = true,
			DespawnOnEnd = true,
		},
		Rewards = { XP = 450, XPPerLevel = 35, Shards = 160, ShardsPerLevel = 7, Cores = 1, DropTable = "event_reward" },
		Lighting = {
			TransitionTime = 3,
			Ambient = rgb(110, 40, 50),
			OutdoorAmbient = rgb(150, 60, 70),
			FogColor = rgb(110, 20, 35),
			FogEnd = 650,
			Brightness = 1.8,
			ColorCorrection = { TintColor = rgb(255, 205, 210), Saturation = 0.2, Contrast = 0.15, Brightness = -0.02 },
			Atmosphere = { Density = 0.42, Color = rgb(200, 70, 90), Decay = rgb(120, 20, 40), Haze = 2.2, Glare = 0.2, Offset = 0.05 },
			SkyTint = rgb(200, 50, 70),
			Bloom = { Intensity = 1.2, Size = 28, Threshold = 0.9 },
		},
		Visual = {
			Particles = "Embers",
			ParticleColor = rgb(244, 63, 94),
			CameraSway = 0,
			ScreenEffect = "RedVignette",
		},
		Sounds = { Warn = "EventWarn", Start = "BossRoar", End = "EventEnd", Loop = "Wind", Portal = "Portal" },
	},

	frozen_dimension = {
		Id = "frozen_dimension",
		Name = "Frozen Dimension",
		Description = "A frozen reality bleeds through. The ground turns to ice and standing still lets the frost take you. Keep moving or find warmth.",
		Icon = "❄",
		Color = rgb(125, 211, 252),
		Duration = { Min = 90, Max = 140 },
		Weight = 10,
		WarnText = "The temperature is plummeting... a Frozen Dimension approaches!",
		StartText = "FROZEN DIMENSION! Keep moving or find warmth!",
		EndText = "The frost recedes.",
		Params = {
			WalkSpeedMultiplier = 0.75,
			Friction = 0.04,
			FrictionWeight = 100,
			Elasticity = 0,
			Density = 0.7,
			StillTime = 2.5, -- seconds standing still (moved < MoveThreshold) before frost damage
			MoveThreshold = 2.5, -- studs per check
			CheckInterval = 1,
			FrostDamagePercent = 0.035, -- of MaxHealth per tick while frozen
			FrostSlowStacks = 3,
			WarmthSources = { Count = 10, Radius = 18, SpawnNearPlayers = true, MinSpacing = 60 },
			HavenIsWarm = true,
			EnemySpeedMultiplier = 0.85,
		},
		Rewards = { XP = 350, XPPerLevel = 30, Shards = 120, ShardsPerLevel = 6, Cores = 0, DropTable = "event_reward" },
		Lighting = {
			TransitionTime = 5,
			Ambient = rgb(150, 175, 205),
			OutdoorAmbient = rgb(190, 215, 240),
			FogColor = rgb(205, 225, 245),
			FogEnd = 480,
			Brightness = 2.6,
			ColorCorrection = { TintColor = rgb(215, 235, 255), Saturation = -0.35, Contrast = 0.1, Brightness = 0.04 },
			Atmosphere = { Density = 0.48, Color = rgb(215, 235, 255), Decay = rgb(160, 195, 230), Haze = 2.5, Glare = 0.6, Offset = 0.2 },
			SkyTint = rgb(200, 225, 255),
			Bloom = { Intensity = 1.4, Size = 34, Threshold = 0.85 },
		},
		Visual = {
			Particles = "Snow",
			ParticleColor = rgb(240, 248, 255),
			CameraSway = 0,
			ScreenEffect = "FrostVignette",
		},
		Sounds = { Warn = "EventWarn", Start = "Freeze", End = "EventEnd", Loop = "StormWind", Frost = "FrostTick" },
	},

	reality_corruption = {
		Id = "reality_corruption",
		Name = "Reality Corruption",
		Description = "Reality glitches. Corrupted zones drain life, enemies hit harder and blink unpredictably.",
		Icon = "▓",
		Color = rgb(34, 211, 238),
		Duration = { Min = 90, Max = 140 },
		Weight = 9,
		WarnText = "Reality is fracturing... Reality Corruption detected!",
		StartText = "REALITY CORRUPTION! Avoid the glitched zones!",
		EndText = "Reality stabilises.",
		Params = {
			ZoneCount = 5, -- corrupted zones active at once (placed near players)
			ZoneRadius = 20,
			ZoneLifetime = 18,
			ZoneTelegraph = 2,
			ZonePlacementRadius = { Min = 10, Max = 70 },
			DrainPercent = 0.04, -- of MaxHealth per second inside a zone
			EnemyDamageMultiplier = 1.3,
			GlitchInterval = { Min = 4, Max = 8 },
			GlitchChance = 0.35, -- per enemy in combat each interval
			GlitchDistance = { Min = 8, Max = 16 },
			CorruptedLootBonus = 0.15, -- extra item chance on kills during the event
		},
		Rewards = { XP = 400, XPPerLevel = 32, Shards = 140, ShardsPerLevel = 7, Cores = 1, DropTable = "event_reward" },
		Lighting = {
			TransitionTime = 2,
			Ambient = rgb(40, 90, 100),
			OutdoorAmbient = rgb(70, 140, 160),
			FogColor = rgb(20, 60, 70),
			FogEnd = 800,
			Brightness = 2,
			ColorCorrection = { TintColor = rgb(210, 255, 250), Saturation = 0.45, Contrast = 0.25, Brightness = 0 },
			Atmosphere = { Density = 0.35, Color = rgb(80, 200, 220), Decay = rgb(150, 50, 200), Haze = 1.8, Glare = 0.3, Offset = 0.1 },
			SkyTint = rgb(60, 220, 230),
			Bloom = { Intensity = 1.3, Size = 24, Threshold = 0.85 },
		},
		Visual = {
			Particles = "Static",
			ParticleColor = rgb(34, 211, 238),
			CameraSway = 0.2,
			ScreenEffect = "Glitch",
			GlitchInterval = { Min = 2, Max = 5 },
		},
		Sounds = { Warn = "EventWarn", Start = "Glitch", End = "EventEnd", Loop = "RiftHum", Glitch = "Corruption" },
	},

	meteor_shower = {
		Id = "meteor_shower",
		Name = "Meteor Shower",
		Description = "Burning fragments of a shattered world rain down. Dodge the impact markers or hide in a shelter, then grab the shards they leave behind.",
		Icon = "☄",
		Color = rgb(251, 146, 60),
		Duration = { Min = 90, Max = 130 },
		Weight = 10,
		WarnText = "Something is burning in the sky... a Meteor Shower is incoming!",
		StartText = "METEOR SHOWER! Watch the sky and seek shelter!",
		EndText = "The meteor shower passes.",
		Params = {
			Interval = { Min = 1.2, Max = 2.2 }, -- per player: seconds between meteors targeted near them
			TargetRadius = 45, -- meteors land within this of a random player
			DirectHitChance = 0.2, -- chance the meteor targets the player's exact position
			ImpactRadius = 12,
			TelegraphTime = 1.8,
			FallHeight = 240,
			DamagePercent = 0.22, -- of victim MaxHealth
			EnemyDamagePercent = 0.3,
			Knockback = 55,
			ShelterProtects = true,
			HavenProtected = true,
			MaxActive = 30,
			LootChance = 0.35, -- an impact leaves a glowing meteor shard
			LootDropTable = "meteor_shard",
			LootLifetime = 25,
		},
		Rewards = { XP = 380, XPPerLevel = 30, Shards = 130, ShardsPerLevel = 6, Cores = 0, DropTable = "event_reward" },
		Lighting = {
			TransitionTime = 4,
			Ambient = rgb(120, 70, 40),
			OutdoorAmbient = rgb(170, 100, 60),
			FogColor = rgb(140, 60, 30),
			FogEnd = 900,
			Brightness = 2.4,
			ColorCorrection = { TintColor = rgb(255, 220, 190), Saturation = 0.2, Contrast = 0.12, Brightness = 0.02 },
			Atmosphere = { Density = 0.38, Color = rgb(240, 140, 80), Decay = rgb(160, 60, 30), Haze = 2, Glare = 0.8, Offset = 0.15 },
			SkyTint = rgb(255, 130, 60),
			Bloom = { Intensity = 1.5, Size = 32, Threshold = 0.8 },
		},
		Visual = {
			Particles = "Ash",
			ParticleColor = rgb(253, 186, 116),
			CameraSway = 0,
			ScreenEffect = "HeatHaze",
		},
		Sounds = { Warn = "EventWarn", Start = "Meteor", End = "EventEnd", Loop = "FireCrackle", Fall = "Meteor", Impact = "MeteorImpact" },
	},

	void_storm = {
		Id = "void_storm",
		Name = "Void Storm",
		Description = "The void itself sweeps across the world. Exposure burns, lightning strikes and void wisps hunt in the dark. Get to a shelter or Haven.",
		Icon = "⚡",
		Color = rgb(124, 58, 237),
		Duration = { Min = 90, Max = 120 },
		Weight = 8,
		WarnText = "The sky is turning black... a Void Storm is coming! Find shelter!",
		StartText = "VOID STORM! Exposure is lethal. Get to shelter!",
		EndText = "The Void Storm dissipates.",
		Params = {
			DamagePercent = 0.025, -- of MaxHealth per tick outside Shelter/Haven
			TickInterval = 1,
			VoidResistApplies = true, -- VoidResist stat reduces this damage
			SafeTags = { "Shelter" },
			HavenSafe = true,
			LightningInterval = { Min = 3, Max = 7 },
			LightningTelegraph = 1.2,
			LightningRadius = 9,
			LightningDamagePercent = 0.15,
			WispInterval = 12,
			WispsPerPlayer = { Min = 1, Max = 3 },
			MaxWisps = 30,
			WispSpawnRadius = { Min = 25, Max = 50 },
			WispEnemyId = "void_wisp",
			DespawnWispsOnEnd = true,
		},
		Rewards = { XP = 500, XPPerLevel = 38, Shards = 180, ShardsPerLevel = 8, Cores = 1, DropTable = "event_reward" },
		Lighting = {
			TransitionTime = 5,
			Ambient = rgb(25, 15, 45),
			OutdoorAmbient = rgb(40, 25, 70),
			FogColor = rgb(10, 5, 20),
			FogEnd = 160,
			Brightness = 0.6,
			ColorCorrection = { TintColor = rgb(200, 180, 255), Saturation = -0.2, Contrast = 0.25, Brightness = -0.06 },
			Atmosphere = { Density = 0.62, Color = rgb(40, 20, 80), Decay = rgb(10, 5, 25), Haze = 3, Glare = 0, Offset = 0 },
			SkyTint = rgb(30, 10, 60),
			Bloom = { Intensity = 1.6, Size = 36, Threshold = 0.75 },
		},
		Visual = {
			Particles = "VoidWind",
			ParticleColor = rgb(124, 58, 237),
			CameraSway = 0.35,
			ScreenEffect = "VoidVignette",
			LightningColor = rgb(192, 132, 252),
		},
		Sounds = { Warn = "EventWarn", Start = "Thunder", End = "EventEnd", Loop = "StormWind", Lightning = "Thunder" },
	},
}

function Events.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Events.Defs[id]
end

return Events
