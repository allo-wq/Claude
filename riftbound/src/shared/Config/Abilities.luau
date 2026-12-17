--[[
	Config/Abilities
	The six rift abilities. Data only.

	Abilities.List         ordered ids (UI order)
	Abilities.Defs[id]     definition (see docs/CONFIG_REFERENCE.md)
	Abilities.Get(id)      def or nil
	Abilities.RankValue(id, rank, key) -> number?  per-rank value, falling back to the top-level field

	Damage values in Ranks are flat damage at player level 1. The server scales them with
	Formulas.AbilityDamage(baseDamage, level, abilityPower). Cooldown / EnergyCost in a rank
	entry override the top-level value for that rank.
	AbilityFX.Phase values per ability are listed in FX.Phases (fired in that order).
]]

local Abilities = {}

Abilities.List = { "void_dash", "energy_shield", "rift_explosion", "gravity_control", "shadow_clone", "time_freeze" }

Abilities.Defs = {
	void_dash = {
		Id = "void_dash",
		Name = "Void Dash",
		Description = "Blink through the void in the aimed direction, becoming untouchable and slicing every enemy you pass through.",
		Icon = "»",
		Color = Color3.fromRGB(139, 92, 246),
		SecondaryColor = Color3.fromRGB(34, 211, 238),
		Targeting = "Direction",
		EnergyCost = 15,
		Cooldown = 5,
		Range = 24,
		MaxRank = 5,
		UnlockLevel = 1,
		UnlockCost = { Shards = 0, Cores = 0, Materials = {} },
		UpgradeCosts = {
			[2] = { Level = 5, Shards = 150, Cores = 0, Materials = { rift_crystal = 3 } },
			[3] = { Level = 12, Shards = 600, Cores = 1, Materials = { rift_crystal = 8 } },
			[4] = { Level = 22, Shards = 1800, Cores = 3, Materials = { rift_crystal = 15, void_essence = 2 } },
			[5] = { Level = 35, Shards = 5000, Cores = 6, Materials = { void_essence = 6, cosmic_dust = 1 } },
		},
		Ranks = {
			{ Distance = 24, Damage = 14, Radius = 4.5, IFrames = 0.3, Cooldown = 5.0, EnergyCost = 15, AfterimageCount = 3 },
			{ Distance = 28, Damage = 22, Radius = 5.0, IFrames = 0.34, Cooldown = 4.6, EnergyCost = 15, AfterimageCount = 4 },
			{ Distance = 32, Damage = 32, Radius = 5.5, IFrames = 0.38, Cooldown = 4.2, EnergyCost = 14, AfterimageCount = 4 },
			{ Distance = 36, Damage = 44, Radius = 6.0, IFrames = 0.42, Cooldown = 3.8, EnergyCost = 13, AfterimageCount = 5 },
			{ Distance = 40, Damage = 60, Radius = 6.5, IFrames = 0.5, Cooldown = 3.4, EnergyCost = 12, AfterimageCount = 6, Charges = 2 },
		},
		FX = {
			Kind = "Dash",
			Phases = { "Start", "End" },
			Description = "Start: violet burst and ground ring at origin, character turns translucent; a 0.25 s Beam from origin to destination with cyan core, AfterimageCount ghost copies (Highlight + transparent parts) fading along the path. End: small implosion sparkle at destination, hit sparks on each enemy passed.",
			StartSound = "AbilityDash",
			EndSound = "Whoosh",
			HitSound = "HitFlesh",
			Duration = 0.25,
			Shake = 0.15,
		},
	},

	energy_shield = {
		Id = "energy_shield",
		Name = "Energy Shield",
		Description = "Wrap yourself in a hexagonal rift barrier that absorbs damage. At higher ranks it reflects damage and detonates when it breaks or expires.",
		Icon = "⬡",
		Color = Color3.fromRGB(34, 211, 238),
		SecondaryColor = Color3.fromRGB(59, 130, 246),
		Targeting = "Self",
		EnergyCost = 30,
		Cooldown = 16,
		Range = 0,
		MaxRank = 5,
		UnlockLevel = 5,
		UnlockCost = { Shards = 250, Cores = 0, Materials = { scrap = 15 } },
		UpgradeCosts = {
			[2] = { Level = 10, Shards = 400, Cores = 0, Materials = { rift_crystal = 5 } },
			[3] = { Level = 18, Shards = 1200, Cores = 2, Materials = { rift_crystal = 10, chrono_fragment = 1 } },
			[4] = { Level = 28, Shards = 3000, Cores = 4, Materials = { chrono_fragment = 4, void_essence = 2 } },
			[5] = { Level = 40, Shards = 7000, Cores = 8, Materials = { void_essence = 6, cosmic_dust = 2 } },
		},
		Ranks = {
			{ ShieldFlat = 40, ShieldPercent = 0.15, Duration = 5, Reflect = 0, BreakDamage = 0, Radius = 10, Cooldown = 16, EnergyCost = 30 },
			{ ShieldFlat = 60, ShieldPercent = 0.2, Duration = 5.5, Reflect = 0.1, BreakDamage = 0, Radius = 10, Cooldown = 15, EnergyCost = 30 },
			{ ShieldFlat = 85, ShieldPercent = 0.25, Duration = 6, Reflect = 0.15, BreakDamage = 30, Radius = 11, Cooldown = 14, EnergyCost = 28 },
			{ ShieldFlat = 115, ShieldPercent = 0.3, Duration = 6.5, Reflect = 0.2, BreakDamage = 55, Radius = 12, Cooldown = 13, EnergyCost = 26 },
			{ ShieldFlat = 150, ShieldPercent = 0.35, Duration = 7, Reflect = 0.3, BreakDamage = 90, Radius = 14, Cooldown = 12, EnergyCost = 25, HealOnExpire = 0.25 },
		},
		FX = {
			Kind = "Shield",
			Phases = { "Start", "Hit", "End" },
			Description = "Start: a ForceField-material sphere (size 7, Transparency 0.6, Color) welded to the HRP fades in with a scale tween, cyan PointLight, slow hex sparkle ParticleEmitter. Hit: sphere flashes white for 0.1 s and pulses scale. End: sphere shatters into 10 small neon shards flung outward (Debris 1 s); if BreakDamage > 0, a ring shockwave of Radius.",
			StartSound = "ShieldUp",
			HitSound = "Block",
			EndSound = "Glitch",
			Duration = 0,
			Shake = 0.1,
		},
	},

	rift_explosion = {
		Id = "rift_explosion",
		Name = "Rift Explosion",
		Description = "Tear open a rift at the target point. After a brief build-up it detonates, blasting enemies away and leaving unstable ground that burns.",
		Icon = "✸",
		Color = Color3.fromRGB(244, 63, 94),
		SecondaryColor = Color3.fromRGB(139, 92, 246),
		Targeting = "Point",
		EnergyCost = 35,
		Cooldown = 10,
		Range = 60,
		MaxRank = 5,
		UnlockLevel = 8,
		UnlockCost = { Shards = 500, Cores = 1, Materials = { rift_crystal = 5 } },
		UpgradeCosts = {
			[2] = { Level = 12, Shards = 700, Cores = 1, Materials = { rift_crystal = 8 } },
			[3] = { Level = 20, Shards = 1800, Cores = 2, Materials = { rift_crystal = 12, ember_core = 3 } },
			[4] = { Level = 30, Shards = 4200, Cores = 5, Materials = { ember_core = 6, void_essence = 3 } },
			[5] = { Level = 42, Shards = 9000, Cores = 10, Materials = { void_essence = 8, cosmic_dust = 3 } },
		},
		Ranks = {
			{ Damage = 40, Radius = 12, Delay = 0.7, Knockback = 55, BurnDps = 0, BurnDuration = 0, Cooldown = 10, EnergyCost = 35 },
			{ Damage = 62, Radius = 13, Delay = 0.65, Knockback = 60, BurnDps = 4, BurnDuration = 3, Cooldown = 9.5, EnergyCost = 35 },
			{ Damage = 90, Radius = 14.5, Delay = 0.6, Knockback = 65, BurnDps = 7, BurnDuration = 3, Cooldown = 9, EnergyCost = 34 },
			{ Damage = 125, Radius = 16, Delay = 0.55, Knockback = 70, BurnDps = 11, BurnDuration = 4, Cooldown = 8.5, EnergyCost = 33 },
			{ Damage = 170, Radius = 18, Delay = 0.5, Knockback = 80, BurnDps = 16, BurnDuration = 4, Cooldown = 8, EnergyCost = 32, Aftershocks = 2 },
		},
		FX = {
			Kind = "Explosion",
			Phases = { "Charge", "Detonate" },
			Description = "Charge: a flat neon ring of Radius on the ground (telegraph, pulsing red-violet) and a vertical crack of light rising, swirling particles inward for Delay seconds. Detonate: expanding neon sphere (0 to Radius*2 in 0.25 s, fading), white flash PointLight (Brightness 8 to 0), 24 debris chunks flung up with Debris 1.5 s, scorched dark ring decal part that fades over BurnDuration, strong camera shake within 60 studs.",
			StartSound = "Charge",
			EndSound = "Explosion",
			Duration = 0.7,
			Shake = 0.6,
		},
	},

	gravity_control = {
		Id = "gravity_control",
		Name = "Gravity Control",
		Description = "Seize gravity at the target point: enemies are dragged into a crushing well, lifted helplessly into the air, then slammed down.",
		Icon = "◎",
		Color = Color3.fromRGB(99, 102, 241),
		SecondaryColor = Color3.fromRGB(196, 181, 253),
		Targeting = "Point",
		EnergyCost = 40,
		Cooldown = 14,
		Range = 55,
		MaxRank = 5,
		UnlockLevel = 15,
		UnlockCost = { Shards = 1200, Cores = 2, Materials = { rift_crystal = 10, bio_spore = 5 } },
		UpgradeCosts = {
			[2] = { Level = 19, Shards = 1500, Cores = 2, Materials = { rift_crystal = 12 } },
			[3] = { Level = 26, Shards = 3200, Cores = 4, Materials = { rift_crystal = 15, chrono_fragment = 3 } },
			[4] = { Level = 34, Shards = 6000, Cores = 6, Materials = { chrono_fragment = 6, void_essence = 4 } },
			[5] = { Level = 45, Shards = 12000, Cores = 12, Materials = { void_essence = 10, cosmic_dust = 4 } },
		},
		Ranks = {
			{ Radius = 14, PullStrength = 40, Duration = 1.6, LiftHeight = 10, Damage = 30, SlamDamage = 35, Slow = 0.3, Cooldown = 14, EnergyCost = 40 },
			{ Radius = 15, PullStrength = 45, Duration = 1.8, LiftHeight = 12, Damage = 42, SlamDamage = 50, Slow = 0.35, Cooldown = 13.5, EnergyCost = 40 },
			{ Radius = 16.5, PullStrength = 50, Duration = 2.0, LiftHeight = 14, Damage = 58, SlamDamage = 70, Slow = 0.4, Cooldown = 13, EnergyCost = 38 },
			{ Radius = 18, PullStrength = 55, Duration = 2.2, LiftHeight = 16, Damage = 78, SlamDamage = 95, Slow = 0.45, Cooldown = 12, EnergyCost = 36 },
			{ Radius = 20, PullStrength = 60, Duration = 2.5, LiftHeight = 18, Damage = 100, SlamDamage = 130, Slow = 0.5, Cooldown = 11, EnergyCost = 35, AffectsBosses = true },
		},
		FX = {
			Kind = "Gravity",
			Phases = { "Pull", "Lift", "Slam" },
			Description = "Pull: a dark indigo sphere core (size 3, Neon) at the point with two counter-rotating translucent rings of Radius, particles streaming inward, Beams from core to each caught enemy. Lift: rings tilt vertical, enemies float with a soft glow (Highlight), debris rocks float up. Slam: core collapses (scale to 0) and an expanding ground shockwave ring with dust burst; heavy camera shake.",
			StartSound = "GravityPulse",
			EndSound = "Slam",
			Duration = 2.0,
			Shake = 0.5,
		},
	},

	shadow_clone = {
		Id = "shadow_clone",
		Name = "Shadow Clone",
		Description = "Split your shadow from the timeline. Clones taunt nearby enemies and fight alongside you with a share of your damage.",
		Icon = "⧉",
		Color = Color3.fromRGB(71, 85, 105),
		SecondaryColor = Color3.fromRGB(139, 92, 246),
		Targeting = "Self",
		EnergyCost = 45,
		Cooldown = 22,
		Range = 0,
		MaxRank = 5,
		UnlockLevel = 22,
		UnlockCost = { Shards = 2500, Cores = 3, Materials = { void_essence = 2, rift_crystal = 12 } },
		UpgradeCosts = {
			[2] = { Level = 26, Shards = 3000, Cores = 3, Materials = { void_essence = 3 } },
			[3] = { Level = 32, Shards = 5500, Cores = 5, Materials = { void_essence = 5, chrono_fragment = 3 } },
			[4] = { Level = 40, Shards = 9000, Cores = 8, Materials = { void_essence = 8 } },
			[5] = { Level = 50, Shards = 16000, Cores = 14, Materials = { void_essence = 12, cosmic_dust = 5 } },
		},
		Ranks = {
			{ Clones = 1, Duration = 8, DamagePercent = 0.35, HealthPercent = 0.3, TauntRadius = 20, ExplodeDamage = 0, Cooldown = 22, EnergyCost = 45 },
			{ Clones = 1, Duration = 10, DamagePercent = 0.45, HealthPercent = 0.4, TauntRadius = 22, ExplodeDamage = 0, Cooldown = 21, EnergyCost = 45 },
			{ Clones = 2, Duration = 10, DamagePercent = 0.45, HealthPercent = 0.4, TauntRadius = 24, ExplodeDamage = 40, Cooldown = 20, EnergyCost = 44 },
			{ Clones = 2, Duration = 12, DamagePercent = 0.55, HealthPercent = 0.5, TauntRadius = 26, ExplodeDamage = 70, Cooldown = 19, EnergyCost = 42 },
			{ Clones = 3, Duration = 14, DamagePercent = 0.6, HealthPercent = 0.55, TauntRadius = 30, ExplodeDamage = 110, Cooldown = 18, EnergyCost = 40 },
		},
		FX = {
			Kind = "Clone",
			Phases = { "Spawn", "Attack", "Expire" },
			Description = "Spawn: caster flashes, dark smoke burst; each clone is a copy of the character's parts with Color black-violet, Material ForceField or Neon at 0.35 transparency, Highlight outline in SecondaryColor, faint trail. Attack: clone swing arcs (purple slash part). Expire: clone dissolves upward into particles; if ExplodeDamage > 0 a small violet blast of radius 8.",
			StartSound = "CloneSpawn",
			EndSound = "Glitch",
			Duration = 0,
			Shake = 0.05,
		},
	},

	time_freeze = {
		Id = "time_freeze",
		Name = "Time Freeze",
		Description = "Halt time in a sphere around you. Frozen enemies cannot act and take extra damage; when time resumes, all stored damage shatters outward.",
		Icon = "❄",
		Color = Color3.fromRGB(45, 212, 191),
		SecondaryColor = Color3.fromRGB(224, 242, 254),
		Targeting = "Self",
		EnergyCost = 60,
		Cooldown = 32,
		Range = 0,
		MaxRank = 5,
		UnlockLevel = 30,
		UnlockCost = { Shards = 5000, Cores = 6, Materials = { chrono_fragment = 6, void_essence = 3 } },
		UpgradeCosts = {
			[2] = { Level = 34, Shards = 6000, Cores = 6, Materials = { chrono_fragment = 6 } },
			[3] = { Level = 40, Shards = 9000, Cores = 9, Materials = { chrono_fragment = 10, void_essence = 4 } },
			[4] = { Level = 46, Shards = 14000, Cores = 12, Materials = { chrono_fragment = 14, cosmic_dust = 2 } },
			[5] = { Level = 55, Shards = 22000, Cores = 18, Materials = { chrono_fragment = 20, cosmic_dust = 6 } },
		},
		Ranks = {
			{ Radius = 18, Duration = 2.5, DamageAmp = 0.2, ShatterPercent = 0.25, BossSlow = 0.3, Cooldown = 32, EnergyCost = 60 },
			{ Radius = 20, Duration = 2.8, DamageAmp = 0.25, ShatterPercent = 0.3, BossSlow = 0.35, Cooldown = 30, EnergyCost = 58 },
			{ Radius = 22, Duration = 3.2, DamageAmp = 0.3, ShatterPercent = 0.35, BossSlow = 0.4, Cooldown = 28, EnergyCost = 56 },
			{ Radius = 25, Duration = 3.6, DamageAmp = 0.35, ShatterPercent = 0.4, BossSlow = 0.45, Cooldown = 26, EnergyCost = 54 },
			{ Radius = 28, Duration = 4.0, DamageAmp = 0.4, ShatterPercent = 0.5, BossSlow = 0.5, Cooldown = 24, EnergyCost = 50, FreezesProjectiles = true },
		},
		FX = {
			Kind = "Freeze",
			Phases = { "Start", "End" },
			Description = "Start: a teal-white translucent sphere expands from the caster to Radius (0.3 s), ColorCorrection desaturation for players inside, frozen enemies get an ice-blue Highlight and Ice-material shell parts, floating clock-hand particles. End: the sphere implodes then everything inside shatters; glass shard parts burst from each frozen enemy with GlassBreak sound.",
			StartSound = "Freeze",
			EndSound = "Shatter",
			Duration = 0,
			Shake = 0.3,
		},
	},
}

function Abilities.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Abilities.Defs[id]
end

function Abilities.RankValue(id: string, rank: number, key: string): any
	local def = Abilities.Defs[id]
	if not def then
		return nil
	end
	local r = math.clamp(math.floor(tonumber(rank) or 1), 1, def.MaxRank)
	local entry = def.Ranks[r]
	if entry and entry[key] ~= nil then
		return entry[key]
	end
	return (def :: any)[key]
end

return Abilities
