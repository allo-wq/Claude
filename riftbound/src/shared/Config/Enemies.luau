--[[
	Config/Enemies
	Every regular enemy type. Data only.

	Enemies.Defs[id]        definition (see docs/CONFIG_REFERENCE.md)
	Enemies.ByZone[zoneId]  {[tier] = {enemyIds}} built from Defs (zone ids from Config.Zones,
	                        plus "invasion" for Monster Invasion and "void_storm" for Void Storm)
	Enemies.Get(id)         def or nil

	Health / Damage / XP are the values at BaseLevel. Use Formulas.EnemyStats(def, level, players)
	for any other level. Attack DamageMultiplier multiplies the scaled Damage.

	Rig spec (Visual): every part offset {x, y, z, rxDeg, ryDeg, rzDeg} is relative to the
	HumanoidRootPart (HRP, size 2 x 2 x 1, invisible) before Visual.Scale is applied (scale
	multiplies sizes and offset positions). Parts with the same Group are welded together;
	the first part of each Group (other than "Root") gets a Motor6D from the HRP named after
	the Group so AI code can tween it (Torso, Head, LeftArm, RightArm, LeftLeg, RightLeg,
	Tail, Wings, Core). Visual.HipHeight (already scaled by Scale by the builder) goes on the
	Humanoid. Eyes are Neon balls welded into the Head group.
]]

local Enemies = {}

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

-- Humanoid biped: torso centred on HRP, legs below (ground at y = -3 => HipHeight 2).
local function biped(o)
	local bulk = o.Bulk or 1
	local body, limb, accent, glow = o.Body, o.Limb or o.Body, o.Accent or o.Body, o.Glow
	local mat = o.Material or M.SmoothPlastic
	local parts = {
		p("Torso", "Torso", "Block", Vector3.new(2 * bulk, 2, 1.1 * bulk), { 0, 0, 0, 0, 0, 0 }, body, mat),
		p("Core", "Torso", "Block", Vector3.new(0.6, 0.6, 0.15), { 0, 0.3, -0.56 * bulk, 0, 0, 0 }, glow, M.Neon),
		p("Head", "Head", o.HeadShape or "Block", Vector3.new(1.2, 1.2, 1.2), { 0, 1.65, 0, 0, 0, 0 }, accent, mat),
		p("LeftArm", "LeftArm", "Block", Vector3.new(0.9 * bulk, 2, 0.9 * bulk), { -(1 * bulk + 0.5), 0, 0, 0, 0, 0 }, limb, mat),
		p("RightArm", "RightArm", "Block", Vector3.new(0.9 * bulk, 2, 0.9 * bulk), { 1 * bulk + 0.5, 0, 0, 0, 0, 0 }, limb, mat),
		p("LeftLeg", "LeftLeg", "Block", Vector3.new(0.95, 2, 0.95), { -0.5, -2, 0, 0, 0, 0 }, limb, mat),
		p("RightLeg", "RightLeg", "Block", Vector3.new(0.95, 2, 0.95), { 0.5, -2, 0, 0, 0, 0 }, limb, mat),
	}
	if o.Extra then
		for _, e in ipairs(o.Extra) do
			table.insert(parts, e)
		end
	end
	return {
		Body = "Biped",
		Scale = o.Scale or 1,
		HipHeight = 2,
		Parts = parts,
		Eyes = { Color = o.EyeColor or glow, Size = 0.22, Positions = o.Eyes or { { -0.28, 1.75, -0.6 }, { 0.28, 1.75, -0.6 } } },
		Light = { Color = glow, Range = 8, Brightness = 1 },
		Particles = o.Particles,
	}
end

-- Four-legged beast: body along -Z (forward), legs below (ground at y = -2.5 => HipHeight 1.5).
local function quadruped(o)
	local body, limb, accent, glow = o.Body, o.Limb or o.Body, o.Accent or o.Body, o.Glow
	local mat = o.Material or M.SmoothPlastic
	local parts = {
		p("Body", "Torso", "Block", Vector3.new(1.8, 1.4, 3.6), { 0, 0, 0, 0, 0, 0 }, body, mat),
		p("Head", "Head", "Block", Vector3.new(1.3, 1.1, 1.5), { 0, 0.45, -2.35, 0, 0, 0 }, accent, mat),
		p("Jaw", "Head", "Wedge", Vector3.new(1.1, 0.4, 1.2), { 0, -0.2, -2.55, 180, 0, 0 }, limb, mat),
		p("FrontLeftLeg", "LeftArm", "Block", Vector3.new(0.5, 1.8, 0.5), { -0.65, -1.4, -1.3, 0, 0, 0 }, limb, mat),
		p("FrontRightLeg", "RightArm", "Block", Vector3.new(0.5, 1.8, 0.5), { 0.65, -1.4, -1.3, 0, 0, 0 }, limb, mat),
		p("BackLeftLeg", "LeftLeg", "Block", Vector3.new(0.55, 1.8, 0.55), { -0.65, -1.4, 1.3, 0, 0, 0 }, limb, mat),
		p("BackRightLeg", "RightLeg", "Block", Vector3.new(0.55, 1.8, 0.55), { 0.65, -1.4, 1.3, 0, 0, 0 }, limb, mat),
		p("Tail", "Tail", "Block", Vector3.new(0.3, 0.3, 1.8), { 0, 0.4, 2.5, -20, 0, 0 }, accent, mat),
		p("Spine", "Torso", "Block", Vector3.new(0.3, 0.25, 3.0), { 0, 0.75, 0, 0, 0, 0 }, glow, M.Neon),
	}
	if o.Extra then
		for _, e in ipairs(o.Extra) do
			table.insert(parts, e)
		end
	end
	return {
		Body = "Quadruped",
		Scale = o.Scale or 1,
		HipHeight = 1.5,
		Parts = parts,
		Eyes = { Color = o.EyeColor or glow, Size = 0.2, Positions = o.Eyes or { { -0.35, 0.65, -3.05 }, { 0.35, 0.65, -3.05 } } },
		Light = { Color = glow, Range = 8, Brightness = 1 },
		Particles = o.Particles,
	}
end

-- Hovering construct / spirit (HipHeight keeps it floating).
local function floater(o)
	local body, accent, glow = o.Body, o.Accent or o.Body, o.Glow
	local mat = o.Material or M.SmoothPlastic
	local parts = {
		p("Core", "Core", o.CoreShape or "Ball", o.CoreSize or Vector3.new(2, 2, 2), { 0, 0, 0, 0, 0, 0 }, body, mat, o.CoreTransparency),
		p("Head", "Head", "Ball", Vector3.new(1, 1, 1), { 0, 0, -0.75, 0, 0, 0 }, glow, M.Neon, 0.1),
		p("RingL", "Wings", "Block", Vector3.new(1.6, 0.2, 0.6), { -1.6, 0, 0, 0, 0, 20 }, accent, mat),
		p("RingR", "Wings", "Block", Vector3.new(1.6, 0.2, 0.6), { 1.6, 0, 0, 0, 0, -20 }, accent, mat),
	}
	if o.Extra then
		for _, e in ipairs(o.Extra) do
			table.insert(parts, e)
		end
	end
	return {
		Body = "Floating",
		Scale = o.Scale or 1,
		HipHeight = o.HipHeight or 4,
		Parts = parts,
		Eyes = { Color = o.EyeColor or glow, Size = 0.25, Positions = o.Eyes or { { 0, 0.05, -1.2 } } },
		Light = { Color = glow, Range = 12, Brightness = 1.5 },
		Particles = o.Particles,
	}
end

local function rgb(r: number, g: number, b: number)
	return Color3.fromRGB(r, g, b)
end

Enemies.Defs = {
	------------------------------------------------------------------ Neon Ruins
	scrap_drone = {
		Id = "scrap_drone",
		Name = "Scrap Drone",
		Zones = { "neon_city" },
		Tier = 1,
		BaseLevel = 1,
		Health = 50,
		Damage = 6,
		Defense = 0,
		WalkSpeed = 14,
		AggroRange = 55,
		LeashRange = 120,
		AttackRange = 32,
		PreferredRange = 22,
		Behavior = "Ranged",
		KnockbackResist = 0,
		Attacks = {
			{ Id = "zap", Name = "Zap Bolt", Shape = "Projectile", Windup = 0.6, DamageMultiplier = 1.0, Range = 40, Radius = 1, Speed = 70, Count = 1, Spread = 0, Cooldown = 1.8, Weight = 3, Knockback = 5 },
			{ Id = "ram", Name = "Ram", Shape = "Charge", Windup = 0.7, DamageMultiplier = 1.4, Range = 20, Radius = 3, Cooldown = 4, Weight = 1, Knockback = 25 },
		},
		XP = 14,
		DropTable = "neon_common",
		Visual = floater({ Body = rgb(100, 116, 139), Accent = rgb(71, 85, 105), Glow = rgb(56, 189, 248), Material = M.Metal, CoreShape = "Block", CoreSize = Vector3.new(1.8, 1.2, 1.8), HipHeight = 5, Scale = 0.8 }),
	},
	neon_stalker = {
		Id = "neon_stalker",
		Name = "Neon Stalker",
		Zones = { "neon_city" },
		Tier = 1,
		BaseLevel = 3,
		Health = 70,
		Damage = 8,
		Defense = 2,
		WalkSpeed = 18,
		AggroRange = 50,
		LeashRange = 110,
		AttackRange = 6,
		Behavior = "Melee",
		KnockbackResist = 0,
		Attacks = {
			{ Id = "slash", Name = "Claw Slash", Shape = "Melee", Windup = 0.45, DamageMultiplier = 1.0, Range = 7, Angle = 100, Cooldown = 1.3, Weight = 3, Knockback = 10 },
			{ Id = "pounce", Name = "Pounce", Shape = "Charge", Windup = 0.6, DamageMultiplier = 1.5, Range = 18, Radius = 3.5, Cooldown = 5, Weight = 1, Knockback = 30 },
		},
		XP = 16,
		DropTable = "neon_common",
		Visual = biped({ Body = rgb(30, 30, 40), Limb = rgb(20, 20, 28), Accent = rgb(40, 40, 52), Glow = rgb(236, 72, 153), Material = M.SmoothPlastic, Bulk = 0.85, Extra = {
			p("ClawL", "LeftArm", "Wedge", Vector3.new(0.3, 0.9, 0.6), { -1.35, -1.3, -0.2, 180, 0, 0 }, rgb(244, 114, 182), M.Neon),
			p("ClawR", "RightArm", "Wedge", Vector3.new(0.3, 0.9, 0.6), { 1.35, -1.3, -0.2, 180, 0, 0 }, rgb(244, 114, 182), M.Neon),
		} }),
	},
	rogue_sentry = {
		Id = "rogue_sentry",
		Name = "Rogue Sentry",
		Zones = { "neon_city" },
		Tier = 2,
		BaseLevel = 8,
		Health = 255,
		Damage = 16,
		Defense = 6,
		WalkSpeed = 11,
		AggroRange = 70,
		LeashRange = 120,
		AttackRange = 45,
		PreferredRange = 30,
		Behavior = "Ranged",
		KnockbackResist = 0.4,
		Attacks = {
			{ Id = "burst", Name = "Burst Fire", Shape = "Projectile", Windup = 0.8, DamageMultiplier = 0.55, Range = 60, Radius = 1, Speed = 90, Count = 3, Spread = 6, Cooldown = 2.2, Weight = 3, Knockback = 4 },
			{ Id = "mortar", Name = "Mortar Shell", Shape = "Circle", AtTarget = true, Windup = 1.4, DamageMultiplier = 1.8, Range = 55, Radius = 9, Cooldown = 6, Weight = 1, Knockback = 35 },
		},
		XP = 37,
		DropTable = "neon_common",
		Visual = biped({ Body = rgb(71, 85, 105), Limb = rgb(51, 65, 85), Accent = rgb(30, 41, 59), Glow = rgb(239, 68, 68), Material = M.Metal, Bulk = 1.1, HeadShape = "Block", Eyes = { { 0, 1.7, -0.62 } }, Extra = {
			p("Cannon", "RightArm", "Cylinder", Vector3.new(2.2, 0.6, 0.6), { 1.6, -0.3, -0.9, 0, 90, 0 }, rgb(30, 41, 59), M.Metal),
			p("Antenna", "Head", "Block", Vector3.new(0.1, 1.0, 0.1), { 0.4, 2.6, 0, 0, 0, 0 }, rgb(239, 68, 68), M.Neon),
		} }),
	},
	chrome_brute = {
		Id = "chrome_brute",
		Name = "Chrome Brute",
		Zones = { "neon_city" },
		Tier = 3,
		BaseLevel = 12,
		Health = 736,
		Damage = 29,
		Defense = 12,
		WalkSpeed = 13,
		AggroRange = 55,
		LeashRange = 110,
		AttackRange = 9,
		Behavior = "Melee",
		KnockbackResist = 0.75,
		Attacks = {
			{ Id = "smash", Name = "Piston Smash", Shape = "Melee", Windup = 0.75, DamageMultiplier = 1.0, Range = 9, Angle = 110, Cooldown = 1.8, Weight = 3, Knockback = 40 },
			{ Id = "quake", Name = "Ground Quake", Shape = "Circle", Windup = 1.2, DamageMultiplier = 1.6, Radius = 13, Cooldown = 7, Weight = 1, Knockback = 55, Stun = 0.6 },
			{ Id = "rush", Name = "Shoulder Rush", Shape = "Charge", Windup = 1.0, DamageMultiplier = 1.4, Range = 28, Radius = 4.5, Cooldown = 8, Weight = 1, Knockback = 60 },
		},
		XP = 81,
		DropTable = "neon_elite",
		Visual = biped({ Body = rgb(203, 213, 225), Limb = rgb(148, 163, 184), Accent = rgb(100, 116, 139), Glow = rgb(250, 204, 21), Material = M.Metal, Bulk = 1.5, Scale = 1.45, Extra = {
			p("ShoulderL", "LeftArm", "Block", Vector3.new(1.6, 0.7, 1.6), { -2.0, 1.1, 0, 0, 0, 15 }, rgb(100, 116, 139), M.DiamondPlate),
			p("ShoulderR", "RightArm", "Block", Vector3.new(1.6, 0.7, 1.6), { 2.0, 1.1, 0, 0, 0, -15 }, rgb(100, 116, 139), M.DiamondPlate),
			p("FistL", "LeftArm", "Block", Vector3.new(1.5, 1.2, 1.5), { -2.0, -1.3, 0, 0, 0, 0 }, rgb(71, 85, 105), M.Metal),
			p("FistR", "RightArm", "Block", Vector3.new(1.5, 1.2, 1.5), { 2.0, -1.3, 0, 0, 0, 0 }, rgb(71, 85, 105), M.Metal),
		} }),
	},

	------------------------------------------------------------------ Whisperwood
	spore_crawler = {
		Id = "spore_crawler",
		Name = "Spore Crawler",
		Zones = { "whisperwood" },
		Tier = 1,
		BaseLevel = 6,
		Health = 90,
		Damage = 10,
		Defense = 1,
		WalkSpeed = 15,
		AggroRange = 45,
		LeashRange = 100,
		AttackRange = 6,
		Behavior = "Swarm",
		KnockbackResist = 0,
		Attacks = {
			{ Id = "bite", Name = "Bite", Shape = "Melee", Windup = 0.4, DamageMultiplier = 1.0, Range = 6, Angle = 90, Cooldown = 1.2, Weight = 3, Knockback = 6 },
			{ Id = "spore_puff", Name = "Spore Puff", Shape = "Circle", Windup = 0.9, DamageMultiplier = 0.6, Radius = 9, Cooldown = 6, Weight = 1, Knockback = 0, Dot = { DamagePercent = 0.2, Duration = 3 } },
		},
		XP = 20,
		DropTable = "forest_common",
		Visual = quadruped({ Body = rgb(77, 124, 15), Limb = rgb(54, 83, 20), Accent = rgb(101, 163, 13), Glow = rgb(190, 242, 100), Material = M.Grass, Scale = 0.8, Extra = {
			p("SporeSac", "Torso", "Ball", Vector3.new(1.6, 1.4, 1.6), { 0, 1.0, 0.6, 0, 0, 0 }, rgb(190, 242, 100), M.Neon, 0.25),
		} }),
	},
	thorn_wolf = {
		Id = "thorn_wolf",
		Name = "Thorn Wolf",
		Zones = { "whisperwood" },
		Tier = 2,
		BaseLevel = 10,
		Health = 300,
		Damage = 18,
		Defense = 4,
		WalkSpeed = 22,
		AggroRange = 60,
		LeashRange = 120,
		AttackRange = 7,
		Behavior = "Charger",
		KnockbackResist = 0.2,
		Attacks = {
			{ Id = "maul", Name = "Maul", Shape = "Melee", Windup = 0.45, DamageMultiplier = 1.0, Range = 7, Angle = 90, Cooldown = 1.2, Weight = 3, Knockback = 12 },
			{ Id = "lunge", Name = "Thorn Lunge", Shape = "Charge", Windup = 0.75, DamageMultiplier = 1.6, Range = 26, Radius = 3.5, Cooldown = 5, Weight = 2, Knockback = 35 },
			{ Id = "howl", Name = "Thorn Burst", Shape = "Circle", Windup = 1.0, DamageMultiplier = 1.2, Radius = 10, Cooldown = 9, Weight = 1, Knockback = 25 },
		},
		XP = 43,
		DropTable = "forest_common",
		Visual = quadruped({ Body = rgb(68, 44, 26), Limb = rgb(41, 37, 36), Accent = rgb(87, 83, 78), Glow = rgb(163, 230, 53), Material = M.Wood, Scale = 1.15, Extra = {
			p("ThornA", "Torso", "Wedge", Vector3.new(0.2, 0.8, 0.6), { 0, 1.1, -0.8, 0, 0, 0 }, rgb(163, 230, 53), M.Neon),
			p("ThornB", "Torso", "Wedge", Vector3.new(0.2, 0.9, 0.6), { 0, 1.15, 0.2, 0, 0, 0 }, rgb(163, 230, 53), M.Neon),
			p("ThornC", "Torso", "Wedge", Vector3.new(0.2, 0.7, 0.6), { 0, 1.05, 1.1, 0, 0, 0 }, rgb(163, 230, 53), M.Neon),
		} }),
	},
	blight_shaman = {
		Id = "blight_shaman",
		Name = "Blight Shaman",
		Zones = { "whisperwood" },
		Tier = 3,
		BaseLevel = 15,
		Health = 942,
		Damage = 36,
		Defense = 8,
		WalkSpeed = 12,
		AggroRange = 65,
		LeashRange = 110,
		AttackRange = 40,
		PreferredRange = 26,
		Behavior = "Caster",
		KnockbackResist = 0.3,
		Attacks = {
			{ Id = "blight_orb", Name = "Blight Orb", Shape = "Projectile", Windup = 0.8, DamageMultiplier = 0.8, Range = 50, Radius = 1.6, Speed = 55, Count = 1, Spread = 0, Homing = 0.4, Cooldown = 2.0, Weight = 3, Knockback = 8 },
			{ Id = "root_snare", Name = "Root Snare", Shape = "Circle", AtTarget = true, Windup = 1.3, DamageMultiplier = 1.2, Radius = 8, Cooldown = 7, Weight = 2, Knockback = 0, Root = 1.5 },
			{ Id = "summon_crawlers", Name = "Call the Swarm", Shape = "Summon", Windup = 1.5, DamageMultiplier = 0, Summon = { EnemyId = "spore_crawler", Count = 2 }, Cooldown = 18, Weight = 1 },
		},
		XP = 100,
		DropTable = "forest_elite",
		Visual = biped({ Body = rgb(54, 83, 20), Limb = rgb(68, 44, 26), Accent = rgb(41, 37, 36), Glow = rgb(132, 204, 22), Material = M.Fabric, HeadShape = "Ball", Scale = 1.1, Particles = { Color = rgb(190, 242, 100), Rate = 6 }, Extra = {
			p("Staff", "RightArm", "Cylinder", Vector3.new(5, 0.25, 0.25), { 1.6, 0.4, -0.4, 0, 0, 90 }, rgb(68, 44, 26), M.Wood),
			p("StaffOrb", "RightArm", "Ball", Vector3.new(0.8, 0.8, 0.8), { 1.6, 3.0, -0.4, 0, 0, 0 }, rgb(132, 204, 22), M.Neon),
			p("Antler", "Head", "Wedge", Vector3.new(0.2, 1.2, 0.8), { 0.5, 2.6, 0, 0, 0, -25 }, rgb(120, 113, 108), M.Wood),
			p("Antler2", "Head", "Wedge", Vector3.new(0.2, 1.2, 0.8), { -0.5, 2.6, 0, 0, 0, 25 }, rgb(120, 113, 108), M.Wood),
		} }),
	},
	hollow_treant = {
		Id = "hollow_treant",
		Name = "Hollow Treant",
		Zones = { "whisperwood" },
		Tier = 4,
		BaseLevel = 19,
		Health = 3650,
		Damage = 71,
		Defense = 18,
		WalkSpeed = 10,
		AggroRange = 60,
		LeashRange = 100,
		AttackRange = 12,
		Behavior = "Melee",
		KnockbackResist = 1,
		Elite = true,
		Attacks = {
			{ Id = "branch_sweep", Name = "Branch Sweep", Shape = "Cone", Windup = 0.9, DamageMultiplier = 1.0, Range = 14, Angle = 150, Cooldown = 2.4, Weight = 3, Knockback = 45 },
			{ Id = "root_eruption", Name = "Root Eruption", Shape = "Circle", Windup = 1.5, DamageMultiplier = 1.5, Radius = 18, Cooldown = 9, Weight = 1, Knockback = 50, Stun = 0.8 },
			{ Id = "seed_barrage", Name = "Seed Barrage", Shape = "Projectile", Windup = 1.1, DamageMultiplier = 0.45, Range = 50, Radius = 1.2, Speed = 65, Count = 6, Spread = 25, Cooldown = 6, Weight = 2, Knockback = 8 },
		},
		XP = 257,
		DropTable = "forest_elite",
		Visual = biped({ Body = rgb(68, 44, 26), Limb = rgb(41, 37, 36), Accent = rgb(87, 83, 78), Glow = rgb(132, 204, 22), Material = M.Wood, Bulk = 1.6, Scale = 2.2, Extra = {
			p("CanopyA", "Head", "Ball", Vector3.new(3.0, 2.2, 3.0), { 0, 2.9, 0.2, 0, 0, 0 }, rgb(54, 83, 20), M.Grass),
			p("CanopyB", "Head", "Ball", Vector3.new(2.2, 1.8, 2.2), { 1.2, 2.5, 0.4, 0, 0, 0 }, rgb(63, 98, 18), M.Grass),
			p("Hollow", "Torso", "Ball", Vector3.new(1.2, 1.2, 0.3), { 0, 0.2, -0.85, 0, 0, 0 }, rgb(132, 204, 22), M.Neon),
		} }),
	},

	------------------------------------------------------------------ Ashen Wastes
	ash_raider = {
		Id = "ash_raider",
		Name = "Ash Raider",
		Zones = { "ashen_wastes" },
		Tier = 1,
		BaseLevel = 16,
		Health = 204,
		Damage = 19,
		Defense = 6,
		WalkSpeed = 17,
		AggroRange = 55,
		LeashRange = 120,
		AttackRange = 7,
		Behavior = "Melee",
		KnockbackResist = 0.1,
		Attacks = {
			{ Id = "hack", Name = "Wreck Blade", Shape = "Melee", Windup = 0.5, DamageMultiplier = 1.0, Range = 7.5, Angle = 100, Cooldown = 1.3, Weight = 3, Knockback = 12 },
			{ Id = "firebomb", Name = "Firebomb", Shape = "Circle", AtTarget = true, Windup = 1.1, DamageMultiplier = 1.3, Range = 35, Radius = 7, Cooldown = 7, Weight = 1, Knockback = 20, Dot = { DamagePercent = 0.2, Duration = 3 } },
		},
		XP = 41,
		DropTable = "wastes_common",
		Visual = biped({ Body = rgb(120, 53, 15), Limb = rgb(68, 64, 60), Accent = rgb(41, 37, 36), Glow = rgb(249, 115, 22), Material = M.Fabric, Extra = {
			p("Mask", "Head", "Block", Vector3.new(1.25, 0.6, 0.2), { 0, 1.5, -0.65, 0, 0, 0 }, rgb(87, 83, 78), M.CorrodedMetal),
			p("Blade", "RightArm", "Block", Vector3.new(0.15, 2.6, 0.5), { 1.5, -1.6, -0.7, -60, 0, 0 }, rgb(120, 113, 108), M.CorrodedMetal),
		} }),
	},
	magma_hound = {
		Id = "magma_hound",
		Name = "Magma Hound",
		Zones = { "ashen_wastes" },
		Tier = 2,
		BaseLevel = 20,
		Health = 680,
		Damage = 35,
		Defense = 10,
		WalkSpeed = 23,
		AggroRange = 65,
		LeashRange = 130,
		AttackRange = 7,
		Behavior = "Charger",
		KnockbackResist = 0.3,
		Attacks = {
			{ Id = "bite", Name = "Searing Bite", Shape = "Melee", Windup = 0.45, DamageMultiplier = 1.0, Range = 7, Angle = 90, Cooldown = 1.2, Weight = 3, Knockback = 12, Dot = { DamagePercent = 0.15, Duration = 2 } },
			{ Id = "flame_breath", Name = "Flame Breath", Shape = "Cone", Windup = 0.9, DamageMultiplier = 1.4, Range = 16, Angle = 50, Cooldown = 6, Weight = 2, Knockback = 10, Dot = { DamagePercent = 0.25, Duration = 3 } },
			{ Id = "magma_charge", Name = "Magma Charge", Shape = "Charge", Windup = 0.8, DamageMultiplier = 1.7, Range = 30, Radius = 4, Cooldown = 7, Weight = 1, Knockback = 45 },
		},
		XP = 88,
		DropTable = "wastes_common",
		Visual = quadruped({ Body = rgb(41, 37, 36), Limb = rgb(28, 25, 23), Accent = rgb(68, 64, 60), Glow = rgb(239, 68, 68), Material = M.Basalt, Scale = 1.25, Particles = { Color = rgb(249, 115, 22), Rate = 8 }, Extra = {
			p("MagmaCrackA", "Torso", "Block", Vector3.new(1.85, 0.15, 2.4), { 0, 0.2, 0, 0, 0, 0 }, rgb(249, 115, 22), M.Neon),
		} }),
	},
	ember_wraith = {
		Id = "ember_wraith",
		Name = "Ember Wraith",
		Zones = { "ashen_wastes" },
		Tier = 3,
		BaseLevel = 25,
		Health = 2130,
		Damage = 71,
		Defense = 12,
		WalkSpeed = 15,
		AggroRange = 70,
		LeashRange = 120,
		AttackRange = 42,
		PreferredRange = 24,
		Behavior = "Caster",
		KnockbackResist = 0.5,
		Attacks = {
			{ Id = "ember_volley", Name = "Ember Volley", Shape = "Projectile", Windup = 0.9, DamageMultiplier = 0.4, Range = 55, Radius = 1.2, Speed = 70, Count = 5, Spread = 30, Cooldown = 3, Weight = 3, Knockback = 6 },
			{ Id = "inferno_pillar", Name = "Inferno Pillar", Shape = "Circle", AtTarget = true, Windup = 1.4, DamageMultiplier = 1.5, Range = 50, Radius = 8, Cooldown = 6, Weight = 2, Knockback = 30, Dot = { DamagePercent = 0.2, Duration = 3 } },
			{ Id = "ash_blink", Name = "Ash Blink", Shape = "Blink", Windup = 0.5, DamageMultiplier = 0.8, Range = 30, Radius = 8, Cooldown = 10, Weight = 1, Knockback = 25 },
		},
		XP = 206,
		DropTable = "wastes_elite",
		Visual = floater({ Body = rgb(28, 25, 23), Accent = rgb(120, 53, 15), Glow = rgb(251, 146, 60), Material = M.Basalt, CoreSize = Vector3.new(2.2, 3.2, 2.2), HipHeight = 3.5, Scale = 1.3, Particles = { Color = rgb(251, 146, 60), Rate = 14 }, Extra = {
			p("Hood", "Head", "Wedge", Vector3.new(1.6, 1.4, 1.6), { 0, 1.9, 0, 0, 180, 0 }, rgb(28, 25, 23), M.Fabric),
			p("Tatters", "Core", "Wedge", Vector3.new(2.2, 2.0, 1.0), { 0, -2.4, 0, 180, 0, 0 }, rgb(68, 64, 60), M.Fabric, 0.2),
		} }),
	},
	dune_behemoth = {
		Id = "dune_behemoth",
		Name = "Dune Behemoth",
		Zones = { "ashen_wastes" },
		Tier = 4,
		BaseLevel = 32,
		Health = 10600,
		Damage = 171,
		Defense = 28,
		WalkSpeed = 12,
		AggroRange = 70,
		LeashRange = 120,
		AttackRange = 14,
		Behavior = "Melee",
		KnockbackResist = 1,
		Elite = true,
		Attacks = {
			{ Id = "stomp", Name = "Stomp", Shape = "Circle", Windup = 1.1, DamageMultiplier = 0.9, Radius = 14, Cooldown = 3, Weight = 3, Knockback = 50, Stun = 0.5 },
			{ Id = "tusk_charge", Name = "Tusk Charge", Shape = "Charge", Windup = 1.3, DamageMultiplier = 1.4, Range = 45, Radius = 6, Cooldown = 9, Weight = 2, Knockback = 80 },
			{ Id = "sand_spit", Name = "Sand Torrent", Shape = "Cone", Windup = 1.2, DamageMultiplier = 1.1, Range = 26, Angle = 60, Cooldown = 7, Weight = 1, Knockback = 20 },
		},
		XP = 660,
		DropTable = "wastes_elite",
		Visual = quadruped({ Body = rgb(168, 162, 158), Limb = rgb(120, 113, 108), Accent = rgb(87, 83, 78), Glow = rgb(250, 204, 21), Material = M.Sandstone, Scale = 3.2, Extra = {
			p("Shell", "Torso", "Ball", Vector3.new(2.4, 1.6, 3.8), { 0, 0.8, 0.1, 0, 0, 0 }, rgb(120, 113, 108), M.Slate),
			p("TuskL", "Head", "Wedge", Vector3.new(0.3, 0.4, 1.4), { -0.55, -0.1, -3.3, 0, 0, 0 }, rgb(231, 229, 228), M.Marble),
			p("TuskR", "Head", "Wedge", Vector3.new(0.3, 0.4, 1.4), { 0.55, -0.1, -3.3, 0, 0, 0 }, rgb(231, 229, 228), M.Marble),
		} }),
	},

	------------------------------------------------------------------ Helix Labs
	lab_mutant = {
		Id = "lab_mutant",
		Name = "Lab Mutant",
		Zones = { "helix_labs" },
		Tier = 1,
		BaseLevel = 21,
		Health = 307,
		Damage = 27,
		Defense = 6,
		WalkSpeed = 17,
		AggroRange = 45,
		LeashRange = 90,
		AttackRange = 7,
		Behavior = "Swarm",
		KnockbackResist = 0.1,
		Attacks = {
			{ Id = "claw", Name = "Mutated Claw", Shape = "Melee", Windup = 0.45, DamageMultiplier = 1.0, Range = 7, Angle = 100, Cooldown = 1.2, Weight = 3, Knockback = 10 },
			{ Id = "acid_spit", Name = "Acid Spit", Shape = "Projectile", Windup = 0.7, DamageMultiplier = 0.8, Range = 35, Radius = 1.2, Speed = 60, Count = 1, Spread = 0, Cooldown = 4, Weight = 1, Knockback = 4, Dot = { DamagePercent = 0.2, Duration = 3 } },
		},
		XP = 60,
		DropTable = "labs_common",
		Visual = biped({ Body = rgb(134, 239, 172), Limb = rgb(74, 222, 128), Accent = rgb(220, 252, 231), Glow = rgb(34, 197, 94), Material = M.SmoothPlastic, Bulk = 1.1, HeadShape = "Ball", Extra = {
			p("Growth", "Torso", "Ball", Vector3.new(1.4, 1.4, 1.4), { 0.8, 0.8, 0.3, 0, 0, 0 }, rgb(34, 197, 94), M.Neon, 0.2),
			p("ArmBig", "RightArm", "Block", Vector3.new(1.3, 2.4, 1.3), { 1.6, -0.3, 0, 0, 0, 0 }, rgb(74, 222, 128), M.SmoothPlastic),
		} }),
	},
	security_mech = {
		Id = "security_mech",
		Name = "Security Mech",
		Zones = { "helix_labs" },
		Tier = 2,
		BaseLevel = 26,
		Health = 1110,
		Damage = 53,
		Defense = 18,
		WalkSpeed = 12,
		AggroRange = 70,
		LeashRange = 100,
		AttackRange = 50,
		PreferredRange = 28,
		Behavior = "Ranged",
		KnockbackResist = 0.6,
		Attacks = {
			{ Id = "laser", Name = "Tracking Laser", Shape = "Projectile", Windup = 1.0, DamageMultiplier = 0.9, Range = 60, Radius = 1, Speed = 130, Count = 1, Spread = 0, Cooldown = 1.8, Weight = 3, Knockback = 6 },
			{ Id = "missiles", Name = "Missile Pod", Shape = "Circle", AtTarget = true, Windup = 1.5, DamageMultiplier = 1.6, Range = 60, Radius = 10, Cooldown = 7, Weight = 2, Knockback = 40 },
			{ Id = "stomp", Name = "Hydraulic Stomp", Shape = "Circle", Windup = 0.9, DamageMultiplier = 1.2, Radius = 10, Cooldown = 6, Weight = 1, Knockback = 50 },
		},
		XP = 137,
		DropTable = "labs_common",
		Visual = biped({ Body = rgb(241, 245, 249), Limb = rgb(100, 116, 139), Accent = rgb(30, 41, 59), Glow = rgb(239, 68, 68), Material = M.Metal, Bulk = 1.4, Scale = 1.35, Eyes = { { 0, 1.7, -0.62 } }, Extra = {
			p("Pod", "LeftArm", "Block", Vector3.new(1.2, 1.0, 1.4), { -2.0, 1.2, 0, 0, 0, 0 }, rgb(30, 41, 59), M.Metal),
			p("Gun", "RightArm", "Cylinder", Vector3.new(2.4, 0.7, 0.7), { 1.95, -0.6, -0.9, 0, 90, 0 }, rgb(30, 41, 59), M.Metal),
			p("Stripe", "Torso", "Block", Vector3.new(2.85, 0.25, 1.6), { 0, -0.6, 0, 0, 0, 0 }, rgb(234, 179, 8), M.SmoothPlastic),
		} }),
	},
	gene_horror = {
		Id = "gene_horror",
		Name = "Gene Horror",
		Zones = { "helix_labs" },
		Tier = 3,
		BaseLevel = 33,
		Health = 4110,
		Damage = 122,
		Defense = 20,
		WalkSpeed = 15,
		AggroRange = 55,
		LeashRange = 90,
		AttackRange = 10,
		Behavior = "Melee",
		KnockbackResist = 0.8,
		Elite = true,
		Attacks = {
			{ Id = "tendril", Name = "Tendril Lash", Shape = "Cone", Windup = 0.7, DamageMultiplier = 0.9, Range = 14, Angle = 120, Cooldown = 1.8, Weight = 3, Knockback = 30 },
			{ Id = "bile_nova", Name = "Bile Nova", Shape = "Circle", Windup = 1.3, DamageMultiplier = 1.4, Radius = 15, Cooldown = 8, Weight = 2, Knockback = 35, Dot = { DamagePercent = 0.25, Duration = 4 } },
			{ Id = "split", Name = "Mitosis", Shape = "Summon", Windup = 1.5, DamageMultiplier = 0, Summon = { EnemyId = "lab_mutant", Count = 2 }, Cooldown = 20, Weight = 1 },
		},
		XP = 368,
		DropTable = "labs_elite",
		Visual = quadruped({ Body = rgb(190, 24, 93), Limb = rgb(131, 24, 67), Accent = rgb(244, 114, 182), Glow = rgb(74, 222, 128), Material = M.SmoothPlastic, Scale = 1.9, Eyes = { { -0.45, 0.7, -3.05 }, { 0.45, 0.7, -3.05 }, { 0, 0.95, -3.05 } }, Extra = {
			p("Mass", "Torso", "Ball", Vector3.new(2.6, 2.2, 2.8), { 0, 0.9, 0.2, 0, 0, 0 }, rgb(219, 39, 119), M.SmoothPlastic),
			p("Vat", "Torso", "Cylinder", Vector3.new(1.4, 1.0, 1.0), { 0, 1.9, 0.6, 0, 0, 90 }, rgb(74, 222, 128), M.Glass, 0.3),
		} }),
	},

	------------------------------------------------------------------ Rift (invasion & crater)
	rift_spawn = {
		Id = "rift_spawn",
		Name = "Rift Spawn",
		Zones = { "invasion", "rift_crater" },
		Tier = 1,
		BaseLevel = 1,
		ScalesToPlayer = true,
		Health = 55,
		Damage = 7,
		Defense = 0,
		WalkSpeed = 19,
		AggroRange = 80,
		LeashRange = 200,
		AttackRange = 6,
		Behavior = "Swarm",
		KnockbackResist = 0,
		Attacks = {
			{ Id = "rend", Name = "Rend", Shape = "Melee", Windup = 0.4, DamageMultiplier = 1.0, Range = 6, Angle = 100, Cooldown = 1.1, Weight = 3, Knockback = 8 },
			{ Id = "leap", Name = "Rift Leap", Shape = "Charge", Windup = 0.6, DamageMultiplier = 1.3, Range = 18, Radius = 3, Cooldown = 5, Weight = 1, Knockback = 20 },
		},
		XP = 14,
		DropTable = "rift_common",
		Visual = biped({ Body = rgb(46, 16, 101), Limb = rgb(30, 27, 75), Accent = rgb(76, 29, 149), Glow = rgb(244, 63, 94), Material = M.Glass, Bulk = 0.8, Scale = 0.9, HeadShape = "Ball", Particles = { Color = rgb(139, 92, 246), Rate = 4 } }),
	},
	rift_ravager = {
		Id = "rift_ravager",
		Name = "Rift Ravager",
		Zones = { "invasion", "rift_crater" },
		Tier = 2,
		BaseLevel = 1,
		ScalesToPlayer = true,
		Health = 135,
		Damage = 11,
		Defense = 2,
		WalkSpeed = 21,
		AggroRange = 90,
		LeashRange = 200,
		AttackRange = 7,
		Behavior = "Charger",
		KnockbackResist = 0.3,
		Attacks = {
			{ Id = "gore", Name = "Gore", Shape = "Melee", Windup = 0.5, DamageMultiplier = 1.0, Range = 7, Angle = 90, Cooldown = 1.3, Weight = 3, Knockback = 15 },
			{ Id = "rift_charge", Name = "Rift Charge", Shape = "Charge", Windup = 0.8, DamageMultiplier = 1.6, Range = 30, Radius = 4, Cooldown = 6, Weight = 2, Knockback = 45 },
		},
		XP = 22,
		DropTable = "rift_common",
		Visual = quadruped({ Body = rgb(30, 27, 75), Limb = rgb(17, 12, 32), Accent = rgb(76, 29, 149), Glow = rgb(244, 63, 94), Material = M.Glass, Scale = 1.3, Particles = { Color = rgb(244, 63, 94), Rate = 5 }, Extra = {
			p("Horn", "Head", "Wedge", Vector3.new(0.3, 0.9, 0.9), { 0, 1.2, -2.2, 0, 0, 0 }, rgb(244, 63, 94), M.Neon),
		} }),
	},
	rift_warden = {
		Id = "rift_warden",
		Name = "Rift Warden",
		Zones = { "invasion", "rift_crater" },
		Tier = 3,
		BaseLevel = 1,
		ScalesToPlayer = true,
		Health = 340,
		Damage = 16,
		Defense = 4,
		WalkSpeed = 14,
		AggroRange = 90,
		LeashRange = 200,
		AttackRange = 35,
		PreferredRange = 18,
		Behavior = "Caster",
		KnockbackResist = 0.6,
		Elite = true,
		Attacks = {
			{ Id = "rift_bolt", Name = "Rift Bolt", Shape = "Projectile", Windup = 0.8, DamageMultiplier = 0.8, Range = 45, Radius = 1.4, Speed = 75, Count = 3, Spread = 15, Cooldown = 2.4, Weight = 3, Knockback = 8 },
			{ Id = "collapse", Name = "Collapse", Shape = "Circle", AtTarget = true, Windup = 1.4, DamageMultiplier = 1.8, Range = 45, Radius = 10, Cooldown = 7, Weight = 2, Knockback = 40 },
			{ Id = "open_rift", Name = "Open Rift", Shape = "Summon", Windup = 1.6, DamageMultiplier = 0, Summon = { EnemyId = "rift_spawn", Count = 3 }, Cooldown = 16, Weight = 1 },
		},
		XP = 36,
		DropTable = "rift_elite",
		Visual = biped({ Body = rgb(17, 12, 32), Limb = rgb(30, 27, 75), Accent = rgb(76, 29, 149), Glow = rgb(196, 181, 253), Material = M.Glass, Bulk = 1.2, Scale = 1.5, HeadShape = "Ball", Particles = { Color = rgb(196, 181, 253), Rate = 8 }, Extra = {
			p("Halo", "Head", "Cylinder", Vector3.new(0.15, 2.0, 2.0), { 0, 2.6, 0, 0, 0, 90 }, rgb(196, 181, 253), M.Neon, 0.2),
			p("ShardL", "LeftArm", "Wedge", Vector3.new(0.4, 1.6, 0.6), { -1.8, 1.4, 0, 0, 0, 20 }, rgb(139, 92, 246), M.Neon),
			p("ShardR", "RightArm", "Wedge", Vector3.new(0.4, 1.6, 0.6), { 1.8, 1.4, 0, 0, 0, -20 }, rgb(139, 92, 246), M.Neon),
		} }),
	},
	void_wisp = {
		Id = "void_wisp",
		Name = "Void Wisp",
		Zones = { "void_storm" },
		Tier = 1,
		BaseLevel = 1,
		ScalesToPlayer = true,
		Health = 45,
		Damage = 8,
		Defense = 0,
		WalkSpeed = 20,
		AggroRange = 90,
		LeashRange = 250,
		AttackRange = 5,
		Behavior = "Swarm",
		KnockbackResist = 0,
		Attacks = {
			{ Id = "drain", Name = "Void Touch", Shape = "Melee", Windup = 0.35, DamageMultiplier = 1.0, Range = 5, Angle = 120, Cooldown = 1.0, Weight = 3, Knockback = 0, Lifesteal = 0.5 },
			{ Id = "burst", Name = "Void Burst", Shape = "Circle", Windup = 0.8, DamageMultiplier = 2.0, Radius = 8, Cooldown = 99, Weight = 1, Knockback = 25, SelfDestruct = true },
		},
		XP = 12,
		DropTable = "void_wisp",
		Visual = floater({ Body = rgb(17, 12, 32), Accent = rgb(76, 29, 149), Glow = rgb(167, 139, 250), Material = M.Neon, CoreSize = Vector3.new(1.4, 1.4, 1.4), CoreTransparency = 0.3, HipHeight = 3, Scale = 0.75, Particles = { Color = rgb(167, 139, 250), Rate = 12 } }),
	},
}

-- Build zone lookup.
Enemies.ByZone = {}
for id, def in pairs(Enemies.Defs) do
	def.Id = id
	for _, zone in ipairs(def.Zones) do
		local byTier = Enemies.ByZone[zone]
		if not byTier then
			byTier = { [1] = {}, [2] = {}, [3] = {}, [4] = {} }
			Enemies.ByZone[zone] = byTier
		end
		table.insert(byTier[def.Tier], id)
	end
end
for _, byTier in pairs(Enemies.ByZone) do
	for _, list in pairs(byTier) do
		table.sort(list)
	end
end

function Enemies.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Enemies.Defs[id]
end

-- Picks the enemy list for a zone/tier, falling back to lower tiers if a tier is empty.
function Enemies.ForZoneTier(zone: string, tier: number): { string }
	local byTier = Enemies.ByZone[zone]
	if not byTier then
		return {}
	end
	for t = math.clamp(tier, 1, 4), 1, -1 do
		if #byTier[t] > 0 then
			return byTier[t]
		end
	end
	return {}
end

return Enemies
