--[[
	Config/Bosses
	The four bosses. Data only.

	Bosses.List          ordered ids
	Bosses.Defs[id]      definition (see docs/CONFIG_REFERENCE.md)
	Bosses.Get(id)       def or nil

	Phases are ordered from full health downward; a phase is active while
	health / maxHealth <= Threshold (phase 1 has Threshold 1). Attack ids in a phase reference
	Defs[id].Attacks. Drops uses the shared DropTable shape (Config/Items) and is also
	reachable as Items.GetDropTable("boss_<id>"). Visual uses the enemy rig spec
	(Config/Enemies header) with HipHeight before scale.
]]

local Bosses = {}

local M = Enum.Material

local function p(name: string, group: string, shape: string, size: Vector3, offset: { number }, color: Color3, material: Enum.Material?, transparency: number?)
	return {
		Name = name,
		Group = group,
		Shape = shape,
		Size = size,
		Offset = offset,
		Color = color,
		Material = material or M.SmoothPlastic,
		Transparency = transparency or 0,
	}
end

local function rgb(r: number, g: number, b: number)
	return Color3.fromRGB(r, g, b)
end

Bosses.List = { "hollow_matriarch", "rift_colossus", "prototype_omega", "void_sovereign" }

Bosses.Defs = {
	hollow_matriarch = {
		Id = "hollow_matriarch",
		Name = "The Hollow Matriarch",
		Title = "Mother of the Blighted Wood",
		Level = 20,
		Zone = "whisperwood",
		Arena = "hollow_matriarch",
		ServerWide = false,
		MaxHealth = 14000,
		HealthPerExtraPlayer = 0.6,
		Damage = 55,
		Defense = 15,
		WalkSpeed = 14,
		AggroRadius = 70,
		LeashRadius = 110,
		RespawnTime = 300,
		KnockbackImmune = true,
		Music = "BossRoar",
		RoarSound = "BossRoar",
		Attacks = {
			vine_lash = { Name = "Vine Lash", Shape = "Cone", Windup = 0.9, DamageMultiplier = 1.0, Range = 22, Angle = 100, Knockback = 40, Description = "A wide sweep of thorned vines in front of her." },
			thorn_barrage = { Name = "Thorn Barrage", Shape = "Projectile", Windup = 1.0, DamageMultiplier = 0.45, Range = 70, Radius = 1.4, Speed = 70, Count = 10, Spread = 60, Knockback = 6, Description = "A fan of thorns fired at the nearest players." },
			spore_field = { Name = "Spore Field", Shape = "Barrage", Windup = 1.4, DamageMultiplier = 0.9, Range = 50, Radius = 8, Count = 6, Interval = 0.25, AtTarget = true, Dot = { DamagePercent = 0.15, Duration = 3 }, Description = "Spore pods burst under several players in sequence." },
			root_prison = { Name = "Root Prison", Shape = "Circle", Windup = 1.6, DamageMultiplier = 1.3, Range = 60, Radius = 10, AtTarget = true, Root = 2, Knockback = 0, Description = "Roots erupt under a target, rooting everyone inside." },
			brood_call = { Name = "Brood Call", Shape = "Summon", Windup = 2.0, DamageMultiplier = 0, Summon = { { EnemyId = "spore_crawler", Count = 3 }, { EnemyId = "thorn_wolf", Count = 1 } }, Description = "Summons her brood." },
			canopy_crash = { Name = "Canopy Crash", Shape = "Leap", Windup = 1.5, DamageMultiplier = 1.8, Range = 50, Radius = 16, Knockback = 70, Stun = 0.8, Description = "Leaps onto a player and crashes down." },
		},
		Phases = {
			{ Threshold = 1.0, Name = "Awakened", Attacks = { { Id = "vine_lash", Weight = 4 }, { Id = "thorn_barrage", Weight = 3 }, { Id = "root_prison", Weight = 1 } }, AttackInterval = { Min = 2.2, Max = 3.2 }, SpeedMultiplier = 1, DamageMultiplier = 1 },
			{ Threshold = 0.65, Name = "Blooming Rage", Attacks = { { Id = "vine_lash", Weight = 3 }, { Id = "thorn_barrage", Weight = 2 }, { Id = "spore_field", Weight = 3 }, { Id = "root_prison", Weight = 2 }, { Id = "brood_call", Weight = 1 } }, AttackInterval = { Min = 1.8, Max = 2.8 }, SpeedMultiplier = 1.1, DamageMultiplier = 1.1, OnEnter = { Text = "The Matriarch's blossoms burst open!", Summon = { { EnemyId = "spore_crawler", Count = 4 } }, Roar = true } },
			{ Threshold = 0.3, Name = "Withering Fury", Attacks = { { Id = "vine_lash", Weight = 2 }, { Id = "spore_field", Weight = 3 }, { Id = "canopy_crash", Weight = 3 }, { Id = "thorn_barrage", Weight = 2 }, { Id = "brood_call", Weight = 1 } }, AttackInterval = { Min = 1.4, Max = 2.2 }, SpeedMultiplier = 1.25, DamageMultiplier = 1.25, OnEnter = { Text = "The forest itself screams!", Summon = { { EnemyId = "thorn_wolf", Count = 2 } }, Roar = true } },
		},
		Enrage = { Time = 300, DamageMultiplier = 1.8, SpeedMultiplier = 1.3, AttackIntervalMultiplier = 0.6, Text = "The Hollow Matriarch is ENRAGED!" },
		Minions = { "spore_crawler", "thorn_wolf" },
		Rewards = { XP = 2500, Shards = 600, Cores = 3 },
		Drops = {
			Rolls = 2,
			ItemChance = 1,
			Pool = { { Id = "thornreaper", Weight = 10 }, { Id = "thornweave_mantle", Weight = 10 }, { Id = "whisper_bow", Weight = 6 }, { Id = "predator_lens", Weight = 6 }, { Id = "arcanist_robes", Weight = 6 } },
			MinRarity = "Uncommon",
			MaxRarity = "Legendary",
			Luck = 0.35,
			Shards = { Min = 150, Max = 300 },
			Cores = { Chance = 1, Min = 1, Max = 2 },
			Materials = { { Id = "bio_spore", Chance = 1, Min = 6, Max = 12 }, { Id = "rift_crystal", Chance = 0.8, Min = 3, Max = 6 } },
			Guaranteed = {},
			Rare = {
				{ Id = "thornreaper", Rarity = "Legendary", Chance = 0.06 },
				{ Id = "whisper_bow", Rarity = "Mythic", Chance = 0.015 },
				{ Id = "thornweave_mantle", Rarity = "Legendary", Chance = 0.05 },
			},
		},
		Visual = {
			Body = "Biped",
			Scale = 3.2,
			HipHeight = 2,
			Parts = {
				p("Torso", "Torso", "Block", Vector3.new(2.4, 2.4, 1.4), { 0, 0, 0, 0, 0, 0 }, rgb(54, 83, 20), M.Wood),
				p("Heart", "Torso", "Ball", Vector3.new(1.0, 1.0, 0.5), { 0, 0.3, -0.7, 0, 0, 0 }, rgb(163, 230, 53), M.Neon),
				p("Skirt", "Torso", "Wedge", Vector3.new(3.4, 2.6, 2.4), { 0, -2.1, 0, 0, 0, 0 }, rgb(63, 98, 18), M.Grass),
				p("Head", "Head", "Ball", Vector3.new(1.5, 1.7, 1.5), { 0, 2.1, 0, 0, 0, 0 }, rgb(120, 113, 108), M.Wood),
				p("Crown1", "Head", "Wedge", Vector3.new(0.3, 1.8, 0.8), { -0.6, 3.4, 0, 0, 0, 20 }, rgb(68, 44, 26), M.Wood),
				p("Crown2", "Head", "Wedge", Vector3.new(0.3, 2.2, 0.8), { 0, 3.6, 0, 0, 0, 0 }, rgb(68, 44, 26), M.Wood),
				p("Crown3", "Head", "Wedge", Vector3.new(0.3, 1.8, 0.8), { 0.6, 3.4, 0, 0, 0, -20 }, rgb(68, 44, 26), M.Wood),
				p("LeftArm", "LeftArm", "Block", Vector3.new(0.8, 3.2, 0.8), { -1.8, -0.4, 0, 0, 0, 10 }, rgb(68, 44, 26), M.Wood),
				p("RightArm", "RightArm", "Block", Vector3.new(0.8, 3.2, 0.8), { 1.8, -0.4, 0, 0, 0, -10 }, rgb(68, 44, 26), M.Wood),
				p("ClawL", "LeftArm", "Wedge", Vector3.new(0.4, 1.4, 1.0), { -2.1, -2.4, -0.2, 180, 0, 0 }, rgb(163, 230, 53), M.Neon),
				p("ClawR", "RightArm", "Wedge", Vector3.new(0.4, 1.4, 1.0), { 2.1, -2.4, -0.2, 180, 0, 0 }, rgb(163, 230, 53), M.Neon),
				p("LeftLeg", "LeftLeg", "Block", Vector3.new(0.9, 2, 0.9), { -0.6, -2, 0, 0, 0, 0 }, rgb(41, 37, 36), M.Wood),
				p("RightLeg", "RightLeg", "Block", Vector3.new(0.9, 2, 0.9), { 0.6, -2, 0, 0, 0, 0 }, rgb(41, 37, 36), M.Wood),
				p("Vines", "Wings", "Block", Vector3.new(5.5, 3.5, 0.2), { 0, 1.0, 0.9, 0, 0, 0 }, rgb(77, 124, 15), M.Grass, 0.15),
			},
			Eyes = { Color = rgb(190, 242, 100), Size = 0.3, Positions = { { -0.35, 2.25, -0.7 }, { 0.35, 2.25, -0.7 }, { 0, 2.6, -0.65 } } },
			Light = { Color = rgb(163, 230, 53), Range = 30, Brightness = 2 },
			Particles = { Color = rgb(190, 242, 100), Rate = 20 },
		},
	},

	rift_colossus = {
		Id = "rift_colossus",
		Name = "Rift Colossus",
		Title = "Titan of the Ashen Wastes",
		Level = 32,
		Zone = "ashen_wastes",
		Arena = "rift_colossus",
		ServerWide = false,
		MaxHealth = 32000,
		HealthPerExtraPlayer = 0.6,
		Damage = 120,
		Defense = 30,
		WalkSpeed = 12,
		AggroRadius = 80,
		LeashRadius = 130,
		RespawnTime = 420,
		KnockbackImmune = true,
		Music = "BossRoar",
		RoarSound = "BossRoar",
		Attacks = {
			fist_slam = { Name = "Fist Slam", Shape = "Circle", Windup = 1.2, DamageMultiplier = 1.0, Range = 20, Radius = 12, AtTarget = true, Knockback = 60, Stun = 0.5, Description = "Slams a fist where a player stands." },
			magma_sweep = { Name = "Magma Sweep", Shape = "Cone", Windup = 1.3, DamageMultiplier = 1.1, Range = 30, Angle = 140, Knockback = 55, Dot = { DamagePercent = 0.15, Duration = 3 }, Description = "A sweeping arm drags molten rock across the arena." },
			quake_rings = { Name = "Quake Rings", Shape = "Ring", Windup = 1.0, DamageMultiplier = 0.9, Radius = 45, Width = 6, Count = 3, Interval = 0.9, Speed = 30, Knockback = 40, Description = "Expanding shockwave rings; jump or dodge through them." },
			meteor_call = { Name = "Meteor Call", Shape = "Barrage", Windup = 1.6, DamageMultiplier = 1.2, Range = 60, Radius = 9, Count = 10, Interval = 0.3, AtTarget = false, Knockback = 35, Description = "Rains meteors across the arena; telegraphs appear first." },
			core_beam = { Name = "Core Beam", Shape = "Beam", Windup = 1.8, DamageMultiplier = 0.35, Range = 80, Width = 6, Duration = 3, SweepAngle = 120, TickRate = 0.25, Knockback = 10, Description = "A sweeping beam from the Colossus's chest core." },
			ember_spawn = { Name = "Ember Brood", Shape = "Summon", Windup = 2.0, DamageMultiplier = 0, Summon = { { EnemyId = "magma_hound", Count = 2 } }, Description = "Shakes molten hounds from its back." },
		},
		Phases = {
			{ Threshold = 1.0, Name = "Stirring", Attacks = { { Id = "fist_slam", Weight = 4 }, { Id = "magma_sweep", Weight = 3 }, { Id = "quake_rings", Weight = 2 } }, AttackInterval = { Min = 2.4, Max = 3.4 }, SpeedMultiplier = 1, DamageMultiplier = 1 },
			{ Threshold = 0.6, Name = "Molten Core", Attacks = { { Id = "fist_slam", Weight = 3 }, { Id = "magma_sweep", Weight = 2 }, { Id = "quake_rings", Weight = 2 }, { Id = "meteor_call", Weight = 3 }, { Id = "ember_spawn", Weight = 1 } }, AttackInterval = { Min = 2.0, Max = 3.0 }, SpeedMultiplier = 1.1, DamageMultiplier = 1.15, OnEnter = { Text = "The Colossus's core ignites!", Summon = { { EnemyId = "magma_hound", Count = 2 } }, Roar = true } },
			{ Threshold = 0.25, Name = "Meltdown", Attacks = { { Id = "core_beam", Weight = 3 }, { Id = "meteor_call", Weight = 3 }, { Id = "quake_rings", Weight = 2 }, { Id = "fist_slam", Weight = 2 } }, AttackInterval = { Min = 1.6, Max = 2.4 }, SpeedMultiplier = 1.2, DamageMultiplier = 1.3, OnEnter = { Text = "MELTDOWN! The Colossus is coming apart!", Summon = {}, Roar = true } },
		},
		Enrage = { Time = 360, DamageMultiplier = 2.0, SpeedMultiplier = 1.3, AttackIntervalMultiplier = 0.55, Text = "The Rift Colossus is ENRAGED!" },
		Minions = { "magma_hound", "ash_raider" },
		Rewards = { XP = 7000, Shards = 1500, Cores = 6 },
		Drops = {
			Rolls = 2,
			ItemChance = 1,
			Pool = { { Id = "titan_greatsword", Weight = 10 }, { Id = "magma_crusher", Weight = 10 }, { Id = "ember_saber", Weight = 8 }, { Id = "ashen_warplate", Weight = 8 }, { Id = "titan_heart", Weight = 5 }, { Id = "ember_fists", Weight = 6 } },
			MinRarity = "Rare",
			MaxRarity = "Mythic",
			Luck = 0.3,
			Shards = { Min = 400, Max = 700 },
			Cores = { Chance = 1, Min = 2, Max = 4 },
			Materials = { { Id = "ember_core", Chance = 1, Min = 6, Max = 12 }, { Id = "void_essence", Chance = 0.5, Min = 1, Max = 3 }, { Id = "titan_spark", Chance = 0.05, Min = 1, Max = 1 } },
			Guaranteed = { { Id = "titan_greatsword" } },
			Rare = {
				{ Id = "titan_heart", Rarity = "Legendary", Chance = 0.07 },
				{ Id = "magma_crusher", Rarity = "Mythic", Chance = 0.02 },
				{ Id = "titanforge_bulwark", Rarity = "Mythic", Chance = 0.015 },
				{ Id = "gravity_hammer", Rarity = "Cosmic", Chance = 0.003 },
			},
		},
		Visual = {
			Body = "Biped",
			Scale = 5,
			HipHeight = 2,
			Parts = {
				p("Torso", "Torso", "Block", Vector3.new(3.2, 2.6, 2.0), { 0, 0.2, 0, 0, 0, 0 }, rgb(41, 37, 36), M.Basalt),
				p("Core", "Torso", "Ball", Vector3.new(1.3, 1.3, 1.3), { 0, 0.4, -0.85, 0, 0, 0 }, rgb(249, 115, 22), M.Neon),
				p("CrackA", "Torso", "Block", Vector3.new(3.25, 0.15, 2.05), { 0, -0.4, 0, 0, 0, 12 }, rgb(239, 68, 68), M.Neon),
				p("Head", "Head", "Block", Vector3.new(1.4, 1.2, 1.4), { 0, 2.1, -0.2, 0, 0, 0 }, rgb(68, 64, 60), M.Basalt),
				p("HornL", "Head", "Wedge", Vector3.new(0.4, 1.2, 0.6), { -0.8, 2.9, -0.2, 0, 0, 30 }, rgb(28, 25, 23), M.Slate),
				p("HornR", "Head", "Wedge", Vector3.new(0.4, 1.2, 0.6), { 0.8, 2.9, -0.2, 0, 0, -30 }, rgb(28, 25, 23), M.Slate),
				p("ShoulderL", "LeftArm", "Block", Vector3.new(1.8, 1.4, 1.8), { -2.4, 1.1, 0, 0, 0, 10 }, rgb(87, 83, 78), M.Basalt),
				p("LeftArm", "LeftArm", "Block", Vector3.new(1.3, 3.0, 1.3), { -2.4, -0.8, 0, 0, 0, 0 }, rgb(41, 37, 36), M.Basalt),
				p("FistL", "LeftArm", "Block", Vector3.new(1.8, 1.6, 1.8), { -2.4, -2.8, 0, 0, 0, 0 }, rgb(68, 64, 60), M.Basalt),
				p("ShoulderR", "RightArm", "Block", Vector3.new(1.8, 1.4, 1.8), { 2.4, 1.1, 0, 0, 0, -10 }, rgb(87, 83, 78), M.Basalt),
				p("RightArm", "RightArm", "Block", Vector3.new(1.3, 3.0, 1.3), { 2.4, -0.8, 0, 0, 0, 0 }, rgb(41, 37, 36), M.Basalt),
				p("FistR", "RightArm", "Block", Vector3.new(1.8, 1.6, 1.8), { 2.4, -2.8, 0, 0, 0, 0 }, rgb(68, 64, 60), M.Basalt),
				p("LeftLeg", "LeftLeg", "Block", Vector3.new(1.3, 2.2, 1.3), { -0.8, -2.1, 0, 0, 0, 0 }, rgb(41, 37, 36), M.Basalt),
				p("RightLeg", "RightLeg", "Block", Vector3.new(1.3, 2.2, 1.3), { 0.8, -2.1, 0, 0, 0, 0 }, rgb(41, 37, 36), M.Basalt),
				p("BackRiftA", "Wings", "Wedge", Vector3.new(0.4, 2.2, 1.0), { -0.7, 1.8, 1.1, -20, 0, 0 }, rgb(139, 92, 246), M.Neon),
				p("BackRiftB", "Wings", "Wedge", Vector3.new(0.4, 2.6, 1.0), { 0.7, 1.9, 1.1, -20, 0, 0 }, rgb(139, 92, 246), M.Neon),
			},
			Eyes = { Color = rgb(253, 186, 116), Size = 0.28, Positions = { { -0.35, 2.2, -0.92 }, { 0.35, 2.2, -0.92 } } },
			Light = { Color = rgb(249, 115, 22), Range = 40, Brightness = 3 },
			Particles = { Color = rgb(251, 146, 60), Rate = 25 },
		},
	},

	prototype_omega = {
		Id = "prototype_omega",
		Name = "Prototype Omega",
		Title = "Helix Labs' Final Experiment",
		Level = 38,
		Zone = "helix_labs",
		Arena = "prototype_omega",
		ServerWide = false,
		MaxHealth = 46000,
		HealthPerExtraPlayer = 0.6,
		Damage = 150,
		Defense = 34,
		WalkSpeed = 16,
		AggroRadius = 60,
		LeashRadius = 90,
		RespawnTime = 480,
		KnockbackImmune = true,
		Music = "BossRoar",
		RoarSound = "Glitch",
		Attacks = {
			plasma_blade = { Name = "Plasma Blade", Shape = "Cone", Windup = 0.8, DamageMultiplier = 1.0, Range = 18, Angle = 120, Knockback = 35, Description = "A quick arc of plasma." },
			missile_swarm = { Name = "Missile Swarm", Shape = "Barrage", Windup = 1.4, DamageMultiplier = 0.8, Range = 60, Radius = 7, Count = 12, Interval = 0.15, AtTarget = true, Knockback = 25, Description = "Missiles track every player in range." },
			time_lock = { Name = "Chrono Lock", Shape = "Circle", Windup = 1.8, DamageMultiplier = 1.2, Radius = 20, Knockback = 0, Slow = 0.6, SlowDuration = 3, Description = "Time slows around Omega; get out or be slowed." },
			blink_strike = { Name = "Blink Strike", Shape = "Blink", Windup = 0.6, DamageMultiplier = 1.4, Range = 50, Radius = 10, Count = 3, Interval = 0.6, Knockback = 45, Description = "Teleports behind players three times, striking each time." },
			laser_grid = { Name = "Laser Grid", Shape = "Beam", Windup = 2.0, DamageMultiplier = 0.4, Range = 70, Width = 4, Duration = 4, SweepAngle = 360, TickRate = 0.25, Count = 4, Knockback = 10, Description = "Four rotating lasers sweep the arena." },
			deploy_mechs = { Name = "Deploy Security", Shape = "Summon", Windup = 2.0, DamageMultiplier = 0, Summon = { { EnemyId = "security_mech", Count = 1 }, { EnemyId = "lab_mutant", Count = 3 } }, Description = "Calls lab security." },
		},
		Phases = {
			{ Threshold = 1.0, Name = "Online", Attacks = { { Id = "plasma_blade", Weight = 4 }, { Id = "missile_swarm", Weight = 3 }, { Id = "blink_strike", Weight = 2 } }, AttackInterval = { Min = 2.0, Max = 3.0 }, SpeedMultiplier = 1, DamageMultiplier = 1 },
			{ Threshold = 0.66, Name = "Overclocked", Attacks = { { Id = "plasma_blade", Weight = 3 }, { Id = "missile_swarm", Weight = 2 }, { Id = "blink_strike", Weight = 3 }, { Id = "time_lock", Weight = 2 }, { Id = "deploy_mechs", Weight = 1 } }, AttackInterval = { Min = 1.7, Max = 2.6 }, SpeedMultiplier = 1.15, DamageMultiplier = 1.15, OnEnter = { Text = "WARNING: Omega safety limiters disabled.", Summon = { { EnemyId = "lab_mutant", Count = 4 } }, Roar = true } },
			{ Threshold = 0.33, Name = "Temporal Collapse", Attacks = { { Id = "laser_grid", Weight = 3 }, { Id = "blink_strike", Weight = 3 }, { Id = "time_lock", Weight = 2 }, { Id = "missile_swarm", Weight = 2 } }, AttackInterval = { Min = 1.4, Max = 2.2 }, SpeedMultiplier = 1.3, DamageMultiplier = 1.3, OnEnter = { Text = "Omega's chrono core destabilises!", Summon = { { EnemyId = "security_mech", Count = 2 } }, Roar = true } },
		},
		Enrage = { Time = 360, DamageMultiplier = 2.0, SpeedMultiplier = 1.35, AttackIntervalMultiplier = 0.55, Text = "Prototype Omega: TERMINATION PROTOCOL." },
		Minions = { "lab_mutant", "security_mech" },
		Rewards = { XP = 11000, Shards = 2200, Cores = 8 },
		Drops = {
			Rolls = 2,
			ItemChance = 1,
			Pool = { { Id = "helix_lance", Weight = 10 }, { Id = "helix_repeater", Weight = 10 }, { Id = "chrono_gauntlets", Weight = 6 }, { Id = "helix_hazard_suit", Weight = 8 }, { Id = "chrono_carapace", Weight = 6 }, { Id = "chrono_cog", Weight = 6 } },
			MinRarity = "Rare",
			MaxRarity = "Mythic",
			Luck = 0.32,
			Shards = { Min = 600, Max = 1000 },
			Cores = { Chance = 1, Min = 3, Max = 5 },
			Materials = { { Id = "chrono_fragment", Chance = 1, Min = 4, Max = 8 }, { Id = "void_essence", Chance = 0.6, Min = 1, Max = 3 }, { Id = "chrono_core", Chance = 0.05, Min = 1, Max = 1 } },
			Guaranteed = { { Id = "helix_repeater" } },
			Rare = {
				{ Id = "chrono_gauntlets", Rarity = "Legendary", Chance = 0.06 },
				{ Id = "chrono_carapace", Rarity = "Mythic", Chance = 0.02 },
				{ Id = "chrono_cog", Rarity = "Mythic", Chance = 0.02 },
				{ Id = "chrono_gauntlets", Rarity = "Cosmic", Chance = 0.003 },
			},
		},
		Visual = {
			Body = "Biped",
			Scale = 3,
			HipHeight = 2,
			Parts = {
				p("Torso", "Torso", "Block", Vector3.new(2.6, 2.4, 1.5), { 0, 0, 0, 0, 0, 0 }, rgb(241, 245, 249), M.Metal),
				p("Reactor", "Torso", "Cylinder", Vector3.new(0.4, 1.2, 1.2), { 0, 0.3, -0.75, 0, 90, 0 }, rgb(45, 212, 191), M.Neon),
				p("Spine", "Torso", "Block", Vector3.new(0.6, 2.6, 0.6), { 0, 0.2, 0.9, 0, 0, 0 }, rgb(30, 41, 59), M.Metal),
				p("Head", "Head", "Block", Vector3.new(1.1, 0.9, 1.3), { 0, 1.75, 0, 0, 0, 0 }, rgb(30, 41, 59), M.Metal),
				p("Visor", "Head", "Block", Vector3.new(1.0, 0.25, 0.1), { 0, 1.8, -0.66, 0, 0, 0 }, rgb(239, 68, 68), M.Neon),
				p("LeftArm", "LeftArm", "Block", Vector3.new(0.9, 2.6, 0.9), { -1.8, -0.2, 0, 0, 0, 0 }, rgb(148, 163, 184), M.Metal),
				p("BladeL", "LeftArm", "Block", Vector3.new(0.15, 3.6, 0.7), { -1.8, -2.8, -0.4, 0, 0, 0 }, rgb(45, 212, 191), M.Neon),
				p("RightArm", "RightArm", "Block", Vector3.new(0.9, 2.6, 0.9), { 1.8, -0.2, 0, 0, 0, 0 }, rgb(148, 163, 184), M.Metal),
				p("Launcher", "RightArm", "Block", Vector3.new(1.4, 1.2, 1.8), { 1.95, 1.3, 0, 0, 0, 0 }, rgb(30, 41, 59), M.Metal),
				p("LeftLeg", "LeftLeg", "Block", Vector3.new(1.0, 2.0, 1.0), { -0.65, -2, 0, 0, 0, 0 }, rgb(100, 116, 139), M.Metal),
				p("RightLeg", "RightLeg", "Block", Vector3.new(1.0, 2.0, 1.0), { 0.65, -2, 0, 0, 0, 0 }, rgb(100, 116, 139), M.Metal),
				p("HaloRing", "Wings", "Cylinder", Vector3.new(0.15, 3.4, 3.4), { 0, 0.4, 1.4, 0, 90, 0 }, rgb(45, 212, 191), M.Neon, 0.3),
			},
			Eyes = { Color = rgb(239, 68, 68), Size = 0.2, Positions = { { -0.25, 1.8, -0.7 }, { 0.25, 1.8, -0.7 } } },
			Light = { Color = rgb(45, 212, 191), Range = 30, Brightness = 2.5 },
			Particles = { Color = rgb(45, 212, 191), Rate = 12 },
		},
	},

	void_sovereign = {
		Id = "void_sovereign",
		Name = "The Void Sovereign",
		Title = "Crowned in the Collapse",
		Level = 50,
		Zone = "rift_crater",
		Arena = "void_sovereign",
		ServerWide = true,
		SpawnInterval = { Min = 1200, Max = 1500 },
		AnnounceWarning = 60,
		MaxHealth = 160000,
		HealthPerExtraPlayer = 0.75,
		Damage = 210,
		Defense = 45,
		WalkSpeed = 15,
		AggroRadius = 160,
		LeashRadius = 200,
		RespawnTime = 1200,
		KnockbackImmune = true,
		Music = "BossRoar",
		RoarSound = "BossRoar",
		Attacks = {
			void_cleave = { Name = "Void Cleave", Shape = "Cone", Windup = 1.0, DamageMultiplier = 1.0, Range = 30, Angle = 140, Knockback = 50, Description = "A sweeping strike of the Sovereign's void blade." },
			collapse_star = { Name = "Collapsing Star", Shape = "Circle", Windup = 2.2, DamageMultiplier = 2.2, Radius = 26, AtTarget = true, Range = 120, Pull = 30, Knockback = 80, Description = "A black star forms over a player, pulls everything in, then implodes." },
			rift_rain = { Name = "Rift Rain", Shape = "Barrage", Windup = 1.5, DamageMultiplier = 0.9, Range = 140, Radius = 10, Count = 18, Interval = 0.2, AtTarget = false, Knockback = 30, Description = "Rifts tear open across the crater." },
			sovereign_beam = { Name = "Sovereign's Gaze", Shape = "Beam", Windup = 2.0, DamageMultiplier = 0.45, Range = 140, Width = 8, Duration = 4, SweepAngle = 200, TickRate = 0.25, Knockback = 15, Description = "A sweeping gaze of annihilation." },
			void_nova = { Name = "Void Nova", Shape = "Ring", Windup = 1.4, DamageMultiplier = 1.1, Radius = 120, Width = 8, Count = 4, Interval = 1.0, Speed = 40, Knockback = 45, Description = "Expanding void rings; dodge through them." },
			summon_court = { Name = "Summon the Court", Shape = "Summon", Windup = 2.5, DamageMultiplier = 0, Summon = { { EnemyId = "rift_warden", Count = 2 }, { EnemyId = "rift_ravager", Count = 4 } }, Description = "Calls the court of the void." },
			gravity_inversion = { Name = "Gravity Inversion", Shape = "Circle", Windup = 2.0, DamageMultiplier = 0.8, Radius = 160, Lift = 40, Knockback = 0, Description = "Flips gravity across the crater; everyone is lifted then dropped." },
		},
		Phases = {
			{ Threshold = 1.0, Name = "Descent", Attacks = { { Id = "void_cleave", Weight = 4 }, { Id = "rift_rain", Weight = 2 }, { Id = "void_nova", Weight = 2 } }, AttackInterval = { Min = 2.2, Max = 3.2 }, SpeedMultiplier = 1, DamageMultiplier = 1 },
			{ Threshold = 0.75, Name = "Court of Ruin", Attacks = { { Id = "void_cleave", Weight = 3 }, { Id = "rift_rain", Weight = 3 }, { Id = "collapse_star", Weight = 2 }, { Id = "summon_court", Weight = 1 }, { Id = "void_nova", Weight = 2 } }, AttackInterval = { Min = 2.0, Max = 2.8 }, SpeedMultiplier = 1.1, DamageMultiplier = 1.1, OnEnter = { Text = "The Sovereign calls its court!", Summon = { { EnemyId = "rift_warden", Count = 2 } }, Roar = true } },
			{ Threshold = 0.45, Name = "Unmaking", Attacks = { { Id = "sovereign_beam", Weight = 3 }, { Id = "collapse_star", Weight = 3 }, { Id = "gravity_inversion", Weight = 1 }, { Id = "rift_rain", Weight = 2 }, { Id = "void_cleave", Weight = 2 } }, AttackInterval = { Min = 1.8, Max = 2.6 }, SpeedMultiplier = 1.2, DamageMultiplier = 1.2, OnEnter = { Text = "Reality unravels around the Sovereign!", Summon = { { EnemyId = "rift_ravager", Count = 6 } }, Roar = true } },
			{ Threshold = 0.15, Name = "Last Light", Attacks = { { Id = "sovereign_beam", Weight = 3 }, { Id = "void_nova", Weight = 3 }, { Id = "collapse_star", Weight = 3 }, { Id = "rift_rain", Weight = 2 } }, AttackInterval = { Min = 1.3, Max = 2.0 }, SpeedMultiplier = 1.35, DamageMultiplier = 1.4, OnEnter = { Text = "THE SOVEREIGN REFUSES TO FALL!", Summon = { { EnemyId = "rift_warden", Count = 3 } }, Roar = true } },
		},
		Enrage = { Time = 600, DamageMultiplier = 2.5, SpeedMultiplier = 1.4, AttackIntervalMultiplier = 0.5, Text = "The Void Sovereign consumes the light. ENRAGED!" },
		Minions = { "rift_spawn", "rift_ravager", "rift_warden" },
		Rewards = { XP = 25000, Shards = 5000, Cores = 20 },
		Drops = {
			Rolls = 2,
			ItemChance = 1,
			Pool = { { Id = "void_edge", Weight = 8 }, { Id = "voidreaper", Weight = 8 }, { Id = "void_annihilator", Weight = 6 }, { Id = "eclipse_greatblade", Weight = 6 }, { Id = "starfall_spear", Weight = 6 }, { Id = "starshot_bow", Weight = 6 }, { Id = "void_lantern", Weight = 6 }, { Id = "void_sovereign_aegis", Weight = 4 } },
			MinRarity = "Epic",
			MaxRarity = "Cosmic",
			Luck = 0.35,
			Shards = { Min = 1500, Max = 2500 },
			Cores = { Chance = 1, Min = 6, Max = 10 },
			Materials = { { Id = "void_essence", Chance = 1, Min = 6, Max = 12 }, { Id = "cosmic_dust", Chance = 1, Min = 2, Max = 5 }, { Id = "void_heart", Chance = 0.04, Min = 1, Max = 1 } },
			Guaranteed = { { Id = "void_sovereign_aegis", Rarity = "Epic" } },
			Rare = {
				{ Id = "void_sovereign_aegis", Rarity = "Legendary", Chance = 0.08 },
				{ Id = "void_sovereign_aegis", Rarity = "Mythic", Chance = 0.025 },
				{ Id = "void_edge", Rarity = "Mythic", Chance = 0.03 },
				{ Id = "void_edge", Rarity = "Cosmic", Chance = 0.006 },
				{ Id = "void_annihilator", Rarity = "Cosmic", Chance = 0.004 },
				{ Id = "void_sovereign_aegis", Rarity = "Cosmic", Chance = 0.003 },
			},
		},
		Visual = {
			Body = "Floating",
			Scale = 6,
			HipHeight = 3,
			Parts = {
				p("Core", "Core", "Block", Vector3.new(2.6, 3.4, 1.4), { 0, 0, 0, 0, 0, 0 }, rgb(17, 12, 32), M.Glass),
				p("Heart", "Core", "Ball", Vector3.new(1.0, 1.0, 1.0), { 0, 0.4, -0.7, 0, 0, 0 }, rgb(196, 181, 253), M.Neon),
				p("Robe", "Core", "Wedge", Vector3.new(3.4, 3.4, 2.4), { 0, -3.2, 0, 0, 180, 0 }, rgb(30, 27, 75), M.Fabric, 0.1),
				p("Head", "Head", "Block", Vector3.new(1.2, 1.4, 1.2), { 0, 2.5, 0, 0, 0, 0 }, rgb(24, 24, 27), M.Glass),
				p("CrownBand", "Head", "Cylinder", Vector3.new(0.3, 1.6, 1.6), { 0, 3.3, 0, 0, 0, 90 }, rgb(196, 181, 253), M.Neon),
				p("CrownSpikeA", "Head", "Wedge", Vector3.new(0.25, 1.4, 0.5), { -0.5, 4.1, 0, 0, 0, 15 }, rgb(196, 181, 253), M.Neon),
				p("CrownSpikeB", "Head", "Wedge", Vector3.new(0.25, 1.8, 0.5), { 0, 4.3, 0, 0, 0, 0 }, rgb(196, 181, 253), M.Neon),
				p("CrownSpikeC", "Head", "Wedge", Vector3.new(0.25, 1.4, 0.5), { 0.5, 4.1, 0, 0, 0, -15 }, rgb(196, 181, 253), M.Neon),
				p("LeftArm", "LeftArm", "Block", Vector3.new(0.9, 3.4, 0.9), { -2.0, -0.2, 0, 0, 0, 12 }, rgb(30, 27, 75), M.Glass),
				p("RightArm", "RightArm", "Block", Vector3.new(0.9, 3.4, 0.9), { 2.0, -0.2, 0, 0, 0, -12 }, rgb(30, 27, 75), M.Glass),
				p("VoidBlade", "RightArm", "Block", Vector3.new(0.2, 6.0, 1.0), { 2.4, -3.6, -1.2, -30, 0, 0 }, rgb(167, 139, 250), M.Neon),
				p("WingL", "Wings", "Wedge", Vector3.new(0.3, 5.0, 3.5), { -2.6, 1.6, 1.4, 0, -30, 30 }, rgb(76, 29, 149), M.Neon, 0.35),
				p("WingR", "Wings", "Wedge", Vector3.new(0.3, 5.0, 3.5), { 2.6, 1.6, 1.4, 0, 30, -30 }, rgb(76, 29, 149), M.Neon, 0.35),
			},
			Eyes = { Color = rgb(244, 63, 94), Size = 0.25, Positions = { { -0.3, 2.6, -0.62 }, { 0.3, 2.6, -0.62 } } },
			Light = { Color = rgb(139, 92, 246), Range = 60, Brightness = 4 },
			Particles = { Color = rgb(167, 139, 250), Rate = 40 },
		},
	},
}

function Bosses.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Bosses.Defs[id]
end

-- Returns the phase index (1-based) for a health fraction.
function Bosses.PhaseFor(id: string, healthFraction: number): number
	local def = Bosses.Defs[id]
	if not def then
		return 1
	end
	local phase = 1
	for i, ph in ipairs(def.Phases) do
		if healthFraction <= ph.Threshold then
			phase = i
		end
	end
	return phase
end

return Bosses
