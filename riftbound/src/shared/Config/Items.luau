--[[
	Config/Items
	Weapons, armor, trinkets, crafting materials and generic drop tables. Data only.

	Items.StarterWeapon        "rift_blade"
	Items.Defs[id]             every equippable item (Slot "Weapon" / "Armor" / "Trinket")
	Items.Weapons / Armor / Trinkets   ordered id lists per slot
	Items.Materials[id]        crafting materials (stored in profile.Materials)
	Items.MaterialList         ordered material ids
	Items.DropTables[id]       generic drop tables (enemies, chests, events, secrets)
	Items.Get(id)              equippable def or nil
	Items.GetMaterial(id)      material def or nil
	Items.GetDropTable(id)     drop table or nil (also resolves "boss_<bossId>" from Config.Bosses)
	Items.IsAllowedRarity(def, rarity) -> boolean

	Weapon model space: origin = the grip point in the palm, +Y runs along the blade/barrel,
	+Z is the "up" side of the weapon (bow limbs, scope), +X is the side. Visual part offsets
	are {x, y, z, rxDeg, ryDeg, rzDeg} (see Util.OffsetToCFrame). The weapon is welded with
	hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0) * GripOffset (RightHand for R15,
	"Right Arm" for R6). With the default GripOffset the blade points forward.
	Cylinder parts follow Roblox rules: the cylinder axis is the part's X axis.
	See docs/CONFIG_REFERENCE.md for every field.
]]

local Rarities = require(script.Parent:WaitForChild("Rarities"))

local Items = {}

Items.StarterWeapon = "rift_blade"

local DEFAULT_GRIP = { 0, 0, 0, -90, 0, 0 }

local function range(lo: string, hi: string): { string }
	return Rarities.Range(lo, hi)
end

local function part(name: string, shape: string, size: Vector3, offset: { number }, material: Enum.Material, role: string, transparency: number?)
	return {
		Name = name,
		Shape = shape,
		Size = size,
		Offset = offset,
		Material = material,
		Role = role,
		Transparency = transparency or 0,
	}
end

local function scaleParts(parts, s: number)
	if s == 1 then
		return parts
	end
	local out = {}
	for _, p in ipairs(parts) do
		local o = p.Offset
		table.insert(out, {
			Name = p.Name,
			Shape = p.Shape,
			Size = p.Size * s,
			Offset = { o[1] * s, o[2] * s, o[3] * s, o[4], o[5], o[6] },
			Material = p.Material,
			Role = p.Role,
			Transparency = p.Transparency,
		})
	end
	return out
end

local M = Enum.Material

-- Visual templates per weapon class. Each returns {Parts, Trail, Muzzle?}.
local Templates = {}

function Templates.Blade(s: number, extra)
	local parts = {
		part("Handle", "Block", Vector3.new(0.24, 1.1, 0.24), { 0, -0.1, 0, 0, 0, 0 }, M.Metal, "Accent"),
		part("Pommel", "Ball", Vector3.new(0.34, 0.34, 0.34), { 0, -0.7, 0, 0, 0, 0 }, M.Neon, "Glow"),
		part("Guard", "Block", Vector3.new(0.95, 0.16, 0.32), { 0, 0.5, 0, 0, 0, 0 }, M.Metal, "Accent"),
		part("Blade", "Block", Vector3.new(0.1, 3.1, 0.42), { 0, 2.1, 0, 0, 0, 0 }, M.Metal, "Primary"),
		part("Edge", "Block", Vector3.new(0.12, 2.9, 0.08), { 0, 2.05, 0.24, 0, 0, 0 }, M.Neon, "Glow"),
		part("Tip", "Wedge", Vector3.new(0.1, 0.5, 0.42), { 0, 3.9, 0, 0, 0, 0 }, M.Metal, "Primary"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 0.7 * s, 0 }, Top = { 0, 3.9 * s, 0 } },
	}
end

function Templates.Greatsword(s: number, extra)
	local parts = {
		part("Handle", "Block", Vector3.new(0.3, 1.8, 0.3), { 0, -0.35, 0, 0, 0, 0 }, M.Metal, "Accent"),
		part("Pommel", "Block", Vector3.new(0.45, 0.35, 0.45), { 0, -1.35, 0, 0, 45, 0 }, M.Neon, "Glow"),
		part("Guard", "Block", Vector3.new(1.7, 0.3, 0.5), { 0, 0.7, 0, 0, 0, 0 }, M.DiamondPlate, "Accent"),
		part("Blade", "Block", Vector3.new(0.2, 4.8, 0.95), { 0, 3.25, 0, 0, 0, 0 }, M.Metal, "Primary"),
		part("Fuller", "Block", Vector3.new(0.24, 4.0, 0.18), { 0, 3.1, 0, 0, 0, 0 }, M.Neon, "Glow"),
		part("Tip", "Wedge", Vector3.new(0.2, 0.9, 0.95), { 0, 6.1, 0, 0, 0, 0 }, M.Metal, "Primary"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 1.0 * s, 0 }, Top = { 0, 6.2 * s, 0 } },
	}
end

function Templates.Hammer(s: number, extra)
	local parts = {
		part("Shaft", "Cylinder", Vector3.new(4.4, 0.3, 0.3), { 0, 1.2, 0, 0, 0, 90 }, M.Metal, "Accent"),
		part("Grip", "Cylinder", Vector3.new(1.0, 0.36, 0.36), { 0, -0.2, 0, 0, 0, 90 }, M.Fabric, "Accent"),
		part("Head", "Block", Vector3.new(1.7, 1.15, 1.15), { 0, 3.45, 0, 0, 0, 0 }, M.Metal, "Primary"),
		part("CoreBand", "Block", Vector3.new(1.75, 0.25, 1.2), { 0, 3.45, 0, 0, 0, 0 }, M.Neon, "Glow"),
		part("FaceL", "Block", Vector3.new(0.2, 0.9, 0.9), { -0.95, 3.45, 0, 0, 0, 0 }, M.DiamondPlate, "Accent"),
		part("FaceR", "Block", Vector3.new(0.2, 0.9, 0.9), { 0.95, 3.45, 0, 0, 0, 0 }, M.DiamondPlate, "Accent"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 2.9 * s, 0 }, Top = { 0, 4.0 * s, 0 } },
	}
end

function Templates.Scythe(s: number, extra)
	local parts = {
		part("Shaft", "Cylinder", Vector3.new(5.6, 0.24, 0.24), { 0, 1.6, 0, 0, 0, 90 }, M.Wood, "Accent"),
		part("Collar", "Block", Vector3.new(0.4, 0.4, 0.4), { 0, 4.3, 0, 0, 0, 0 }, M.Metal, "Accent"),
		part("Blade", "Block", Vector3.new(0.12, 0.55, 3.0), { 0, 4.35, -1.45, 12, 0, 0 }, M.Metal, "Primary"),
		part("BladeTip", "Wedge", Vector3.new(0.12, 0.55, 0.9), { 0, 4.05, -3.3, 192, 0, 0 }, M.Metal, "Primary"),
		part("Edge", "Block", Vector3.new(0.14, 0.12, 3.0), { 0, 4.07, -1.45, 12, 0, 0 }, M.Neon, "Glow"),
		part("Counterweight", "Ball", Vector3.new(0.45, 0.45, 0.45), { 0, -1.2, 0, 0, 0, 0 }, M.Neon, "Glow"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 4.2 * s, -0.3 * s }, Top = { 0, 4.0 * s, -3.5 * s } },
	}
end

function Templates.Gauntlets(s: number, extra)
	local parts = {
		part("Fist", "Block", Vector3.new(0.95, 0.85, 1.05), { 0, 0.2, 0, 0, 0, 0 }, M.Metal, "Primary"),
		part("Knuckles", "Block", Vector3.new(1.0, 0.3, 0.35), { 0, 0.62, 0.15, 0, 0, 0 }, M.Neon, "Glow"),
		part("Cuff", "Block", Vector3.new(1.05, 0.7, 1.1), { 0, -0.55, 0, 0, 0, 0 }, M.DiamondPlate, "Accent"),
		part("Core", "Ball", Vector3.new(0.4, 0.4, 0.4), { 0, -0.5, 0.55, 0, 0, 0 }, M.Neon, "Glow"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 0.1 * s, 0 }, Top = { 0, 0.8 * s, 0 } },
	}
end

function Templates.Spear(s: number, extra)
	local parts = {
		part("Shaft", "Cylinder", Vector3.new(6.6, 0.22, 0.22), { 0, 1.5, 0, 0, 0, 90 }, M.Metal, "Accent"),
		part("Wrap", "Cylinder", Vector3.new(1.2, 0.28, 0.28), { 0, 0, 0, 0, 0, 90 }, M.Fabric, "Accent"),
		part("Socket", "Block", Vector3.new(0.38, 0.5, 0.38), { 0, 4.85, 0, 0, 45, 0 }, M.Metal, "Accent"),
		part("Head", "Block", Vector3.new(0.12, 1.4, 0.55), { 0, 5.75, 0, 0, 0, 0 }, M.Metal, "Primary"),
		part("HeadTip", "Wedge", Vector3.new(0.12, 0.6, 0.55), { 0, 6.75, 0, 0, 0, 0 }, M.Metal, "Primary"),
		part("Edge", "Block", Vector3.new(0.14, 1.2, 0.12), { 0, 5.7, 0, 0, 0, 0 }, M.Neon, "Glow"),
		part("Butt", "Ball", Vector3.new(0.34, 0.34, 0.34), { 0, -1.85, 0, 0, 0, 0 }, M.Neon, "Glow"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 5.0 * s, 0 }, Top = { 0, 7.0 * s, 0 } },
	}
end

function Templates.PulseRifle(s: number, extra)
	local parts = {
		part("Grip", "Block", Vector3.new(0.3, 0.3, 0.8), { 0, 0, -0.3, -15, 0, 0 }, M.Metal, "Accent"),
		part("Body", "Block", Vector3.new(0.45, 2.4, 0.65), { 0, 0.75, 0.25, 0, 0, 0 }, M.Metal, "Primary"),
		part("Stock", "Block", Vector3.new(0.35, 1.2, 0.55), { 0, -0.95, 0.2, 0, 0, 0 }, M.Metal, "Accent"),
		part("Barrel", "Cylinder", Vector3.new(1.6, 0.26, 0.26), { 0, 2.6, 0.3, 0, 0, 90 }, M.Metal, "Accent"),
		part("CoilA", "Cylinder", Vector3.new(0.14, 0.4, 0.4), { 0, 2.2, 0.3, 0, 0, 90 }, M.Neon, "Glow"),
		part("CoilB", "Cylinder", Vector3.new(0.14, 0.4, 0.4), { 0, 2.7, 0.3, 0, 0, 90 }, M.Neon, "Glow"),
		part("Strip", "Block", Vector3.new(0.48, 1.6, 0.08), { 0, 0.75, 0.6, 0, 0, 0 }, M.Neon, "Glow"),
		part("Scope", "Cylinder", Vector3.new(0.8, 0.22, 0.22), { 0, 1.0, 0.75, 0, 0, 90 }, M.Glass, "Accent"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 0, 0.3 * s }, Top = { 0, 3.3 * s, 0.3 * s } },
		Muzzle = { 0, 3.45 * s, 0.3 * s },
	}
end

function Templates.RiftBow(s: number, extra)
	local parts = {
		part("Grip", "Block", Vector3.new(0.25, 0.3, 0.8), { 0, 0, 0, 0, 0, 0 }, M.Fabric, "Accent"),
		part("UpperLimb", "Block", Vector3.new(0.18, 0.32, 2.4), { 0, 0.25, 1.55, -14, 0, 0 }, M.Wood, "Primary"),
		part("LowerLimb", "Block", Vector3.new(0.18, 0.32, 2.4), { 0, 0.25, -1.55, 14, 0, 0 }, M.Wood, "Primary"),
		part("UpperTip", "Ball", Vector3.new(0.3, 0.3, 0.3), { 0, 0.55, 2.75, 0, 0, 0 }, M.Neon, "Glow"),
		part("LowerTip", "Ball", Vector3.new(0.3, 0.3, 0.3), { 0, 0.55, -2.75, 0, 0, 0 }, M.Neon, "Glow"),
		part("String", "Block", Vector3.new(0.05, 0.05, 5.4), { 0, -0.35, 0, 0, 0, 0 }, M.Neon, "Glow", 0.2),
		part("RiftGem", "Ball", Vector3.new(0.36, 0.36, 0.36), { 0, 0.22, 0, 0, 0, 0 }, M.Neon, "Glow"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 0.5 * s, -2.7 * s }, Top = { 0, 0.5 * s, 2.7 * s } },
		Muzzle = { 0, 0.7 * s, 0 },
	}
end

function Templates.VoidCannon(s: number, extra)
	local parts = {
		part("Grip", "Block", Vector3.new(0.32, 0.32, 0.9), { 0, 0, -0.35, -10, 0, 0 }, M.Metal, "Accent"),
		part("Barrel", "Cylinder", Vector3.new(3.2, 1.05, 1.05), { 0, 1.2, 0.55, 0, 0, 90 }, M.Metal, "Primary"),
		part("Muzzle", "Cylinder", Vector3.new(0.5, 1.35, 1.35), { 0, 2.85, 0.55, 0, 0, 90 }, M.DiamondPlate, "Accent"),
		part("RingA", "Cylinder", Vector3.new(0.18, 1.2, 1.2), { 0, 0.4, 0.55, 0, 0, 90 }, M.Neon, "Glow"),
		part("RingB", "Cylinder", Vector3.new(0.18, 1.2, 1.2), { 0, 1.6, 0.55, 0, 0, 90 }, M.Neon, "Glow"),
		part("Core", "Ball", Vector3.new(0.8, 0.8, 0.8), { 0, -0.4, 0.55, 0, 0, 0 }, M.Neon, "Glow"),
		part("Brace", "Block", Vector3.new(0.4, 1.6, 0.35), { 0, -0.6, 0.0, 0, 0, 0 }, M.Metal, "Accent"),
	}
	if extra then
		for _, p in ipairs(extra) do
			table.insert(parts, p)
		end
	end
	return {
		Parts = scaleParts(parts, s),
		Trail = { Bottom = { 0, 0, 0.55 * s }, Top = { 0, 3.1 * s, 0.55 * s } },
		Muzzle = { 0, 3.15 * s, 0.55 * s },
	}
end

Items.VisualTemplates = Templates

-- Class-level defaults (copied into each weapon, weapon fields override).
Items.WeaponClasses = {
	Blade = { Type = "Melee", Arc = 110, HitboxDepth = 6, Dual = false, Light = { 1.0, 1.1, 1.25, 1.6 }, Heavy = { Multiplier = 2.2, ChargeTime = 0.45, MaxCharge = 1.0, MaxChargeBonus = 0.4, Knockback = 38, Radius = 0 } },
	Greatsword = { Type = "Melee", Arc = 140, HitboxDepth = 8.5, Dual = false, Light = { 1.0, 1.2, 1.75 }, Heavy = { Multiplier = 2.8, ChargeTime = 0.8, MaxCharge = 1.6, MaxChargeBonus = 0.6, Knockback = 60, Radius = 0 } },
	Hammer = { Type = "Melee", Arc = 120, HitboxDepth = 7, Dual = false, Light = { 1.0, 1.15, 1.9 }, Heavy = { Multiplier = 3.1, ChargeTime = 0.9, MaxCharge = 1.8, MaxChargeBonus = 0.7, Knockback = 75, Radius = 9 } },
	Scythe = { Type = "Melee", Arc = 200, HitboxDepth = 8, Dual = false, Light = { 1.0, 1.0, 1.2, 1.5 }, Heavy = { Multiplier = 2.4, ChargeTime = 0.6, MaxCharge = 1.2, MaxChargeBonus = 0.5, Knockback = 30, Radius = 10 } },
	Gauntlets = { Type = "Melee", Arc = 80, HitboxDepth = 4.5, Dual = true, Light = { 1.0, 1.0, 1.1, 1.1, 1.3, 1.8 }, Heavy = { Multiplier = 2.0, ChargeTime = 0.35, MaxCharge = 0.8, MaxChargeBonus = 0.5, Knockback = 50, Radius = 0 } },
	Spear = { Type = "Melee", Arc = 45, HitboxDepth = 11, Dual = false, Light = { 1.0, 1.1, 1.45 }, Heavy = { Multiplier = 2.5, ChargeTime = 0.55, MaxCharge = 1.2, MaxChargeBonus = 0.5, Knockback = 45, Radius = 0 } },
	PulseRifle = { Type = "Ranged", Arc = 0, HitboxDepth = 0, Dual = false, Light = { 1.0 }, Heavy = { Multiplier = 3.0, ChargeTime = 0.7, MaxCharge = 1.4, MaxChargeBonus = 0.5, Knockback = 20, Radius = 0 } },
	RiftBow = { Type = "Ranged", Arc = 0, HitboxDepth = 0, Dual = false, Light = { 1.0 }, Heavy = { Multiplier = 2.6, ChargeTime = 0.9, MaxCharge = 1.5, MaxChargeBonus = 0.8, Knockback = 25, Radius = 0 } },
	VoidCannon = { Type = "Ranged", Arc = 0, HitboxDepth = 0, Dual = false, Light = { 1.0 }, Heavy = { Multiplier = 2.2, ChargeTime = 1.1, MaxCharge = 2.0, MaxChargeBonus = 0.8, Knockback = 70, Radius = 12 } },
}

export type VisualPart = {
	Name: string,
	Shape: string,
	Size: Vector3,
	Offset: { number },
	Material: Enum.Material,
	Role: string,
	Transparency: number,
}

local function weapon(def)
	local class = Items.WeaponClasses[def.Class]
	def.Slot = "Weapon"
	def.Type = class.Type
	def.Arc = def.Arc or class.Arc
	def.HitboxDepth = def.HitboxDepth or class.HitboxDepth
	def.Dual = class.Dual
	def.CritChance = def.CritChance or 0.05
	def.CritMultiplier = def.CritMultiplier or 1.5
	def.GripOffset = def.GripOffset or DEFAULT_GRIP
	local heavy = class.Heavy
	def.Combo = def.Combo
		or {
			Light = class.Light,
			Heavy = {
				Multiplier = heavy.Multiplier,
				ChargeTime = heavy.ChargeTime,
				MaxCharge = heavy.MaxCharge,
				MaxChargeBonus = heavy.MaxChargeBonus,
				Knockback = heavy.Knockback,
				Radius = heavy.Radius,
			},
		}
	def.Visual = Templates[def.Class](def.VisualScale or 1, def.VisualExtra)
	def.VisualScale = nil
	def.VisualExtra = nil
	return def
end

Items.Defs = {}
Items.Weapons = {}
Items.Armor = {}
Items.Trinkets = {}

local function add(def)
	Items.Defs[def.Id] = def
	if def.Slot == "Weapon" then
		table.insert(Items.Weapons, def.Id)
	elseif def.Slot == "Armor" then
		table.insert(Items.Armor, def.Id)
	else
		table.insert(Items.Trinkets, def.Id)
	end
end

------------------------------------------------------------------------------------------
-- WEAPONS
------------------------------------------------------------------------------------------

-- Blades ------------------------------------------------------------------------------
add(weapon({
	Id = "rift_blade",
	Name = "Rift Blade",
	Class = "Blade",
	Description = "A survivor's blade forged from a shard of the first rift. Fast, reliable, and humming with faint violet light.",
	MinLevel = 1,
	Rarities = range("Common", "Legendary"),
	BaseDamage = 12,
	AttackSpeed = 2.2,
	Range = 7,
	CritChance = 0.06,
	CritMultiplier = 1.6,
	Knockback = 10,
	Colors = { Primary = Color3.fromRGB(70, 70, 90), Accent = Color3.fromRGB(40, 40, 52), Glow = Color3.fromRGB(139, 92, 246) },
	Special = { Id = "rift_slash", Name = "Rift Slash", Kind = "Wave", Description = "Launch a crescent of rift energy that cuts through enemies in a line.", DamageMultiplier = 2.4, Range = 30, Radius = 4, Cooldown = 6, StaminaCost = 20, EnergyCost = 0 },
}))

add(weapon({
	Id = "neon_katana",
	Name = "Neon Katana",
	Class = "Blade",
	Description = "A monomolecular edge salvaged from the Neon Ruins' corporate guard. Strikes leave streaks of pink light.",
	MinLevel = 8,
	Rarities = range("Uncommon", "Legendary"),
	BaseDamage = 19,
	AttackSpeed = 2.5,
	Range = 7.5,
	CritChance = 0.1,
	CritMultiplier = 1.7,
	Knockback = 8,
	Colors = { Primary = Color3.fromRGB(30, 30, 40), Accent = Color3.fromRGB(236, 72, 153), Glow = Color3.fromRGB(244, 114, 182) },
	VisualScale = 1.08,
	Special = { Id = "neon_iaido", Name = "Neon Iaido", Kind = "Lunge", Description = "Dash forward in a blur, slicing everything along the path.", DamageMultiplier = 2.8, Range = 22, Radius = 5, Cooldown = 7, StaminaCost = 22, EnergyCost = 0 },
}))

add(weapon({
	Id = "ember_saber",
	Name = "Ember Saber",
	Class = "Blade",
	Description = "Its edge is a sliver of the Ashen Wastes' molten core. Every third strike sets foes ablaze.",
	MinLevel = 22,
	Rarities = range("Rare", "Mythic"),
	BaseDamage = 34,
	AttackSpeed = 2.3,
	Range = 7.5,
	CritChance = 0.08,
	CritMultiplier = 1.75,
	Knockback = 12,
	Colors = { Primary = Color3.fromRGB(60, 30, 20), Accent = Color3.fromRGB(120, 53, 15), Glow = Color3.fromRGB(249, 115, 22) },
	VisualScale = 1.05,
	OnHit = { Kind = "Burn", Chance = 0.33, DamagePercent = 0.15, Duration = 3 },
	Special = { Id = "flame_whirl", Name = "Flame Whirl", Kind = "Whirlwind", Description = "Spin in a ring of fire, striking all nearby enemies four times.", DamageMultiplier = 0.9, Hits = 4, Radius = 11, Duration = 1.2, Cooldown = 8, StaminaCost = 25, EnergyCost = 0 },
}))

add(weapon({
	Id = "void_edge",
	Name = "Void Edge",
	Class = "Blade",
	Description = "A blade that is less metal than absence. Wounds it leaves keep tearing for a moment after the strike.",
	MinLevel = 40,
	Rarities = range("Epic", "Cosmic"),
	BaseDamage = 55,
	AttackSpeed = 2.4,
	Range = 8,
	CritChance = 0.12,
	CritMultiplier = 1.9,
	Knockback = 14,
	Colors = { Primary = Color3.fromRGB(15, 10, 30), Accent = Color3.fromRGB(76, 29, 149), Glow = Color3.fromRGB(167, 139, 250) },
	VisualScale = 1.12,
	OnHit = { Kind = "Rend", Chance = 0.25, DamagePercent = 0.3, Duration = 2 },
	Special = { Id = "void_rend", Name = "Void Rend", Kind = "Wave", Description = "Tear a rift in a line ahead; it lingers and detonates after a beat.", DamageMultiplier = 4.0, Range = 40, Radius = 5, Cooldown = 7, StaminaCost = 25, EnergyCost = 10 },
}))

-- Greatswords ------------------------------------------------------------------------
add(weapon({
	Id = "scrap_cleaver",
	Name = "Scrap Cleaver",
	Class = "Greatsword",
	Description = "Welded from wreckage and stubbornness. Slow, heavy, and it never stops cutting.",
	MinLevel = 5,
	Rarities = range("Common", "Epic"),
	BaseDamage = 26,
	AttackSpeed = 1.1,
	Range = 9,
	CritChance = 0.04,
	CritMultiplier = 1.6,
	Knockback = 30,
	Colors = { Primary = Color3.fromRGB(110, 100, 90), Accent = Color3.fromRGB(70, 55, 45), Glow = Color3.fromRGB(250, 204, 21) },
	Special = { Id = "cleave", Name = "Wrecking Cleave", Kind = "Cleave", Description = "A colossal overhead swing that cleaves a wide arc and staggers everything hit.", DamageMultiplier = 3.2, Range = 11, Radius = 11, Angle = 160, Stun = 1.0, Cooldown = 8, StaminaCost = 30, EnergyCost = 0 },
}))

add(weapon({
	Id = "titan_greatsword",
	Name = "Titan Greatsword",
	Class = "Greatsword",
	Description = "Wielded by Haven's first wardens. Its weight alone breaks guards.",
	MinLevel = 20,
	Rarities = range("Uncommon", "Mythic"),
	BaseDamage = 44,
	AttackSpeed = 1.05,
	Range = 9.5,
	CritChance = 0.05,
	CritMultiplier = 1.7,
	Knockback = 40,
	Colors = { Primary = Color3.fromRGB(148, 163, 184), Accent = Color3.fromRGB(30, 58, 138), Glow = Color3.fromRGB(59, 130, 246) },
	VisualScale = 1.08,
	Special = { Id = "titan_quake", Name = "Titan Quake", Kind = "GroundSlam", Description = "Drive the blade into the ground, sending a shockwave that launches enemies.", DamageMultiplier = 3.6, Radius = 16, Knockback = 80, Stun = 0.8, Cooldown = 10, StaminaCost = 35, EnergyCost = 0 },
}))

add(weapon({
	Id = "eclipse_greatblade",
	Name = "Eclipse Greatblade",
	Class = "Greatsword",
	Description = "Half of it is always in shadow. Swings tear light from the air.",
	MinLevel = 38,
	Rarities = range("Rare", "Cosmic"),
	BaseDamage = 72,
	AttackSpeed = 1.0,
	Range = 10,
	CritChance = 0.07,
	CritMultiplier = 1.85,
	Knockback = 45,
	Colors = { Primary = Color3.fromRGB(20, 20, 28), Accent = Color3.fromRGB(234, 179, 8), Glow = Color3.fromRGB(253, 224, 71) },
	VisualScale = 1.15,
	Special = { Id = "eclipse_cleave", Name = "Total Eclipse", Kind = "Cleave", Description = "A 360 degree sweep of darkened light that pulls enemies in before striking.", DamageMultiplier = 4.2, Range = 14, Radius = 14, Angle = 360, Pull = 25, Stun = 0.6, Cooldown = 11, StaminaCost = 35, EnergyCost = 10 },
}))

-- Hammers ----------------------------------------------------------------------------
add(weapon({
	Id = "shockmaul",
	Name = "Shockmaul",
	Class = "Hammer",
	Description = "A construction maul retrofitted with a capacitor. Heavy hits arc lightning to a nearby foe.",
	MinLevel = 6,
	Rarities = range("Common", "Epic"),
	BaseDamage = 29,
	AttackSpeed = 0.95,
	Range = 8,
	CritChance = 0.04,
	CritMultiplier = 1.5,
	Knockback = 45,
	Colors = { Primary = Color3.fromRGB(71, 85, 105), Accent = Color3.fromRGB(51, 65, 85), Glow = Color3.fromRGB(56, 189, 248) },
	OnHit = { Kind = "Chain", Chance = 0.3, DamagePercent = 0.4, Radius = 12, Targets = 2 },
	Special = { Id = "thunderclap", Name = "Thunderclap", Kind = "GroundSlam", Description = "Slam the ground, releasing a ring of lightning that stuns.", DamageMultiplier = 3.0, Radius = 14, Knockback = 50, Stun = 1.2, Cooldown = 9, StaminaCost = 30, EnergyCost = 0 },
}))

add(weapon({
	Id = "magma_crusher",
	Name = "Magma Crusher",
	Class = "Hammer",
	Description = "Its head is a cooling lump of ember core. Slams leave burning ground behind.",
	MinLevel = 24,
	Rarities = range("Uncommon", "Mythic"),
	BaseDamage = 52,
	AttackSpeed = 0.9,
	Range = 8.5,
	CritChance = 0.05,
	CritMultiplier = 1.6,
	Knockback = 55,
	Colors = { Primary = Color3.fromRGB(41, 37, 36), Accent = Color3.fromRGB(87, 83, 78), Glow = Color3.fromRGB(239, 68, 68) },
	VisualScale = 1.1,
	OnHit = { Kind = "Burn", Chance = 0.25, DamagePercent = 0.2, Duration = 3 },
	Special = { Id = "eruption", Name = "Eruption", Kind = "GroundSlam", Description = "Crack the earth; magma pools erupt three times beneath enemies.", DamageMultiplier = 1.6, Hits = 3, Radius = 15, Duration = 2.4, Knockback = 40, Cooldown = 11, StaminaCost = 35, EnergyCost = 0 },
}))

add(weapon({
	Id = "gravity_hammer",
	Name = "Gravity Hammer",
	Class = "Hammer",
	Description = "Holds a collapsed star the size of a fist. The world bends toward each swing.",
	MinLevel = 42,
	Rarities = range("Rare", "Cosmic"),
	BaseDamage = 85,
	AttackSpeed = 0.85,
	Range = 9,
	CritChance = 0.06,
	CritMultiplier = 1.7,
	Knockback = 65,
	Colors = { Primary = Color3.fromRGB(30, 27, 75), Accent = Color3.fromRGB(67, 56, 202), Glow = Color3.fromRGB(129, 140, 248) },
	VisualScale = 1.18,
	Special = { Id = "event_horizon", Name = "Event Horizon", Kind = "Singularity", Description = "Create a gravity well that drags enemies together, then crushes them.", DamageMultiplier = 5.0, Radius = 20, Pull = 45, Duration = 1.5, Cooldown = 12, StaminaCost = 35, EnergyCost = 15 },
}))

-- Scythes ----------------------------------------------------------------------------
add(weapon({
	Id = "thornreaper",
	Name = "Thornreaper",
	Class = "Scythe",
	Description = "Grown, not forged, from Whisperwood bramble. Each kill feeds it.",
	MinLevel = 12,
	Rarities = range("Uncommon", "Legendary"),
	BaseDamage = 27,
	AttackSpeed = 1.5,
	Range = 9,
	CritChance = 0.07,
	CritMultiplier = 1.7,
	Knockback = 15,
	Colors = { Primary = Color3.fromRGB(63, 98, 18), Accent = Color3.fromRGB(68, 44, 26), Glow = Color3.fromRGB(163, 230, 53) },
	OnHit = { Kind = "Heal", Chance = 0.2, DamagePercent = 0.1 },
	Special = { Id = "harvest", Name = "Harvest", Kind = "Reap", Description = "A full reaping circle. Heals for a share of damage dealt.", DamageMultiplier = 2.6, Radius = 12, HealPercent = 0.15, Cooldown = 8, StaminaCost = 25, EnergyCost = 0 },
}))

add(weapon({
	Id = "voidreaper",
	Name = "Voidreaper",
	Class = "Scythe",
	Description = "The blade passes through armor as if it were a memory.",
	MinLevel = 35,
	Rarities = range("Rare", "Cosmic"),
	BaseDamage = 58,
	AttackSpeed = 1.45,
	Range = 10,
	CritChance = 0.1,
	CritMultiplier = 1.85,
	Knockback = 18,
	ArmorPierce = 0.25,
	Colors = { Primary = Color3.fromRGB(24, 24, 27), Accent = Color3.fromRGB(88, 28, 135), Glow = Color3.fromRGB(192, 132, 252) },
	VisualScale = 1.1,
	Special = { Id = "soul_reap", Name = "Soul Reap", Kind = "Reap", Description = "Two reaping spirals; enemies below 20% health are executed.", DamageMultiplier = 2.2, Hits = 2, Radius = 14, ExecuteThreshold = 0.2, HealPercent = 0.1, Cooldown = 10, StaminaCost = 30, EnergyCost = 10 },
}))

-- Gauntlets --------------------------------------------------------------------------
add(weapon({
	Id = "pulse_knuckles",
	Name = "Pulse Knuckles",
	Class = "Gauntlets",
	Description = "Kinetic gloves that hum with every punch. Builds into a devastating finisher.",
	MinLevel = 3,
	Rarities = range("Common", "Epic"),
	BaseDamage = 9,
	AttackSpeed = 3.2,
	Range = 5,
	CritChance = 0.08,
	CritMultiplier = 1.5,
	Knockback = 6,
	GripOffset = { 0, 0.35, 0, 0, 0, 0 },
	Colors = { Primary = Color3.fromRGB(71, 85, 105), Accent = Color3.fromRGB(30, 41, 59), Glow = Color3.fromRGB(34, 211, 238) },
	Special = { Id = "pulse_flurry", Name = "Pulse Flurry", Kind = "Flurry", Description = "A blistering 8-hit combo ending in a launching uppercut.", DamageMultiplier = 0.55, Hits = 8, Range = 6, Radius = 6, Duration = 1.0, Knockback = 60, Cooldown = 7, StaminaCost = 25, EnergyCost = 0 },
}))

add(weapon({
	Id = "ember_fists",
	Name = "Ember Fists",
	Class = "Gauntlets",
	Description = "Molten-core knuckles that turn every flurry into a bonfire.",
	MinLevel = 18,
	Rarities = range("Uncommon", "Mythic"),
	BaseDamage = 16,
	AttackSpeed = 3.3,
	Range = 5,
	CritChance = 0.09,
	CritMultiplier = 1.6,
	Knockback = 8,
	GripOffset = { 0, 0.35, 0, 0, 0, 0 },
	Colors = { Primary = Color3.fromRGB(68, 64, 60), Accent = Color3.fromRGB(28, 25, 23), Glow = Color3.fromRGB(251, 146, 60) },
	VisualScale = 1.05,
	OnHit = { Kind = "Burn", Chance = 0.15, DamagePercent = 0.12, Duration = 3 },
	Special = { Id = "meteor_fist", Name = "Meteor Fist", Kind = "Lunge", Description = "Rocket forward fist-first and detonate on impact.", DamageMultiplier = 3.4, Range = 18, Radius = 9, Knockback = 70, Cooldown = 8, StaminaCost = 25, EnergyCost = 0 },
}))

add(weapon({
	Id = "chrono_gauntlets",
	Name = "Chrono Gauntlets",
	Class = "Gauntlets",
	Description = "Each punch lands twice: once now, once a heartbeat later.",
	MinLevel = 36,
	Rarities = range("Rare", "Cosmic"),
	BaseDamage = 27,
	AttackSpeed = 3.4,
	Range = 5.5,
	CritChance = 0.11,
	CritMultiplier = 1.7,
	Knockback = 10,
	GripOffset = { 0, 0.35, 0, 0, 0, 0 },
	Colors = { Primary = Color3.fromRGB(226, 232, 240), Accent = Color3.fromRGB(120, 113, 108), Glow = Color3.fromRGB(45, 212, 191) },
	VisualScale = 1.08,
	OnHit = { Kind = "Echo", Chance = 0.35, DamagePercent = 0.5, Delay = 0.4 },
	Special = { Id = "time_barrage", Name = "Time Barrage", Kind = "Flurry", Description = "Twelve punches folded into a single second.", DamageMultiplier = 0.6, Hits = 12, Range = 6.5, Radius = 7, Duration = 1.0, Knockback = 45, Cooldown = 8, StaminaCost = 28, EnergyCost = 10 },
}))

-- Spears -----------------------------------------------------------------------------
add(weapon({
	Id = "neon_pike",
	Name = "Neon Pike",
	Class = "Spear",
	Description = "A street-patrol pike with a lit tip. Long reach keeps threats at bay.",
	MinLevel = 7,
	Rarities = range("Common", "Epic"),
	BaseDamage = 18,
	AttackSpeed = 1.7,
	Range = 11,
	CritChance = 0.07,
	CritMultiplier = 1.6,
	Knockback = 18,
	Colors = { Primary = Color3.fromRGB(100, 116, 139), Accent = Color3.fromRGB(51, 65, 85), Glow = Color3.fromRGB(232, 121, 249) },
	Special = { Id = "skewer", Name = "Skewer", Kind = "Impale", Description = "A lunging thrust that pierces every enemy in a long line.", DamageMultiplier = 2.8, Range = 18, Radius = 3, Cooldown = 6, StaminaCost = 20, EnergyCost = 0 },
}))

add(weapon({
	Id = "helix_lance",
	Name = "Helix Lance",
	Class = "Spear",
	Description = "Prototype riot lance from Helix Labs. The tip injects an unstable serum.",
	MinLevel = 26,
	Rarities = range("Uncommon", "Mythic"),
	BaseDamage = 36,
	AttackSpeed = 1.65,
	Range = 12,
	CritChance = 0.08,
	CritMultiplier = 1.7,
	Knockback = 20,
	Colors = { Primary = Color3.fromRGB(241, 245, 249), Accent = Color3.fromRGB(21, 128, 61), Glow = Color3.fromRGB(74, 222, 128) },
	VisualScale = 1.05,
	OnHit = { Kind = "Poison", Chance = 0.3, DamagePercent = 0.18, Duration = 4 },
	Special = { Id = "serum_burst", Name = "Serum Burst", Kind = "Impale", Description = "Impale a target and detonate a toxic cloud around it.", DamageMultiplier = 3.0, Range = 16, Radius = 10, Duration = 3, Cooldown = 9, StaminaCost = 25, EnergyCost = 0 },
}))

add(weapon({
	Id = "starfall_spear",
	Name = "Starfall Spear",
	Class = "Spear",
	Description = "Forged from a fallen meteor's heart. Thrown, it returns as a falling star.",
	MinLevel = 44,
	Rarities = range("Rare", "Cosmic"),
	BaseDamage = 60,
	AttackSpeed = 1.6,
	Range = 12.5,
	CritChance = 0.1,
	CritMultiplier = 1.8,
	Knockback = 22,
	Colors = { Primary = Color3.fromRGB(30, 41, 59), Accent = Color3.fromRGB(202, 138, 4), Glow = Color3.fromRGB(254, 240, 138) },
	VisualScale = 1.1,
	Special = { Id = "starfall", Name = "Starfall", Kind = "Volley", Description = "Call five falling stars onto the aimed area.", DamageMultiplier = 1.8, Hits = 5, Range = 45, Radius = 9, Duration = 1.5, Cooldown = 11, StaminaCost = 25, EnergyCost = 15 },
}))

-- Pulse rifles -----------------------------------------------------------------------
add(weapon({
	Id = "pulse_carbine",
	Name = "Pulse Carbine",
	Class = "PulseRifle",
	Description = "Standard-issue energy carbine. Fast bolts, forgiving spread.",
	MinLevel = 4,
	Rarities = range("Common", "Epic"),
	BaseDamage = 8,
	AttackSpeed = 4.0,
	Range = 120,
	CritChance = 0.05,
	CritMultiplier = 1.6,
	Knockback = 3,
	Colors = { Primary = Color3.fromRGB(51, 65, 85), Accent = Color3.fromRGB(30, 41, 59), Glow = Color3.fromRGB(59, 130, 246) },
	Projectile = { Speed = 220, Gravity = 0, Pierce = 0, Spread = 1.6, Count = 1, Lifetime = 0.8, Radius = 0.6, Explode = 0, Homing = 0, Size = 0.35 },
	Special = { Id = "overcharge", Name = "Overcharge", Kind = "Overcharge", Description = "For 4 seconds, fire rate doubles and bolts pierce one enemy.", DamageMultiplier = 1.0, Duration = 4, FireRateMultiplier = 2, ExtraPierce = 1, Cooldown = 12, StaminaCost = 0, EnergyCost = 15 },
}))

add(weapon({
	Id = "storm_rifle",
	Name = "Storm Rifle",
	Class = "PulseRifle",
	Description = "Bolts arc between targets like a crawling thunderhead.",
	MinLevel = 16,
	Rarities = range("Uncommon", "Legendary"),
	BaseDamage = 12,
	AttackSpeed = 3.8,
	Range = 130,
	CritChance = 0.06,
	CritMultiplier = 1.6,
	Knockback = 3,
	Colors = { Primary = Color3.fromRGB(39, 39, 42), Accent = Color3.fromRGB(63, 63, 70), Glow = Color3.fromRGB(125, 211, 252) },
	VisualScale = 1.05,
	OnHit = { Kind = "Chain", Chance = 0.2, DamagePercent = 0.5, Radius = 14, Targets = 2 },
	Projectile = { Speed = 240, Gravity = 0, Pierce = 0, Spread = 1.4, Count = 1, Lifetime = 0.8, Radius = 0.6, Explode = 0, Homing = 0, Size = 0.35 },
	Special = { Id = "storm_burst", Name = "Storm Burst", Kind = "Beam", Description = "Channel a continuous lightning beam for 1.5 seconds.", DamageMultiplier = 0.5, Hits = 10, Range = 70, Radius = 2.5, Duration = 1.5, Cooldown = 10, StaminaCost = 0, EnergyCost = 15 },
}))

add(weapon({
	Id = "helix_repeater",
	Name = "Helix Repeater",
	Class = "PulseRifle",
	Description = "Lab-grade suppressor. Bolts weaken targets, increasing all damage they take.",
	MinLevel = 28,
	Rarities = range("Rare", "Mythic"),
	BaseDamage = 17,
	AttackSpeed = 4.2,
	Range = 140,
	CritChance = 0.07,
	CritMultiplier = 1.7,
	Knockback = 4,
	Colors = { Primary = Color3.fromRGB(241, 245, 249), Accent = Color3.fromRGB(100, 116, 139), Glow = Color3.fromRGB(52, 211, 153) },
	VisualScale = 1.08,
	OnHit = { Kind = "Weaken", Chance = 0.2, Amount = 0.1, Duration = 4 },
	Projectile = { Speed = 260, Gravity = 0, Pierce = 1, Spread = 1.2, Count = 1, Lifetime = 0.8, Radius = 0.6, Explode = 0, Homing = 0, Size = 0.35 },
	Special = { Id = "helix_spread", Name = "Helix Spread", Kind = "Volley", Description = "Fire a spiralling fan of 9 piercing bolts.", DamageMultiplier = 1.2, Hits = 9, Range = 90, Radius = 2, Cooldown = 9, StaminaCost = 0, EnergyCost = 15 },
}))

-- Rift bows --------------------------------------------------------------------------
add(weapon({
	Id = "rift_longbow",
	Name = "Rift Longbow",
	Class = "RiftBow",
	Description = "The string is a stretched sliver of rift. Charged arrows punch through enemies.",
	MinLevel = 10,
	Rarities = range("Common", "Legendary"),
	BaseDamage = 22,
	AttackSpeed = 1.2,
	Range = 180,
	CritChance = 0.1,
	CritMultiplier = 1.9,
	Knockback = 8,
	Colors = { Primary = Color3.fromRGB(68, 44, 26), Accent = Color3.fromRGB(41, 37, 36), Glow = Color3.fromRGB(167, 139, 250) },
	Projectile = { Speed = 200, Gravity = 30, Pierce = 1, Spread = 0.4, Count = 1, Lifetime = 2.0, Radius = 0.7, Explode = 0, Homing = 0, Size = 0.25 },
	Special = { Id = "rift_rain", Name = "Rift Rain", Kind = "Volley", Description = "Loose an arrow skyward that splits into a rain of 12 arrows.", DamageMultiplier = 0.9, Hits = 12, Range = 80, Radius = 12, Duration = 1.6, Cooldown = 10, StaminaCost = 15, EnergyCost = 0 },
}))

add(weapon({
	Id = "whisper_bow",
	Name = "Whisper Bow",
	Class = "RiftBow",
	Description = "Arrows from this Whisperwood bow seek the nearest heartbeat.",
	MinLevel = 30,
	Rarities = range("Uncommon", "Mythic"),
	BaseDamage = 41,
	AttackSpeed = 1.25,
	Range = 190,
	CritChance = 0.12,
	CritMultiplier = 2.0,
	Knockback = 8,
	Colors = { Primary = Color3.fromRGB(54, 83, 20), Accent = Color3.fromRGB(28, 25, 23), Glow = Color3.fromRGB(190, 242, 100) },
	VisualScale = 1.05,
	Projectile = { Speed = 190, Gravity = 20, Pierce = 0, Spread = 0.3, Count = 1, Lifetime = 2.2, Radius = 0.8, Explode = 0, Homing = 0.35, Size = 0.25 },
	Special = { Id = "spirit_volley", Name = "Spirit Volley", Kind = "Volley", Description = "Release six homing spirit arrows that each pick a different target.", DamageMultiplier = 1.4, Hits = 6, Range = 120, Radius = 2, Homing = 1, Cooldown = 9, StaminaCost = 15, EnergyCost = 0 },
}))

add(weapon({
	Id = "starshot_bow",
	Name = "Starshot",
	Class = "RiftBow",
	Description = "Every arrow is a captured star. Fully charged shots detonate.",
	MinLevel = 45,
	Rarities = range("Rare", "Cosmic"),
	BaseDamage = 66,
	AttackSpeed = 1.2,
	Range = 200,
	CritChance = 0.13,
	CritMultiplier = 2.1,
	Knockback = 12,
	Colors = { Primary = Color3.fromRGB(15, 23, 42), Accent = Color3.fromRGB(161, 98, 7), Glow = Color3.fromRGB(253, 230, 138) },
	VisualScale = 1.12,
	Projectile = { Speed = 230, Gravity = 15, Pierce = 2, Spread = 0.3, Count = 1, Lifetime = 2.0, Radius = 0.8, Explode = 6, Homing = 0, Size = 0.3 },
	Special = { Id = "supernova_arrow", Name = "Supernova Arrow", Kind = "Beam", Description = "A charged arrow of pure starlight that pierces everything in a line.", DamageMultiplier = 5.0, Hits = 1, Range = 150, Radius = 4, Cooldown = 12, StaminaCost = 15, EnergyCost = 15 },
}))

-- Void cannons -----------------------------------------------------------------------
add(weapon({
	Id = "scrap_launcher",
	Name = "Scrap Launcher",
	Class = "VoidCannon",
	Description = "Fires lumps of compressed scrap that burst on impact. Satisfyingly loud.",
	MinLevel = 14,
	Rarities = range("Common", "Legendary"),
	BaseDamage = 38,
	AttackSpeed = 0.65,
	Range = 110,
	CritChance = 0.04,
	CritMultiplier = 1.5,
	Knockback = 40,
	Colors = { Primary = Color3.fromRGB(87, 83, 78), Accent = Color3.fromRGB(41, 37, 36), Glow = Color3.fromRGB(250, 204, 21) },
	Projectile = { Speed = 120, Gravity = 60, Pierce = 0, Spread = 1.0, Count = 1, Lifetime = 2.5, Radius = 1.2, Explode = 10, Homing = 0, Size = 1.0 },
	Special = { Id = "cluster_shot", Name = "Cluster Shot", Kind = "Volley", Description = "A shell that splits into five explosive bomblets.", DamageMultiplier = 1.3, Hits = 5, Range = 70, Radius = 9, Cooldown = 10, StaminaCost = 0, EnergyCost = 15 },
}))

add(weapon({
	Id = "void_annihilator",
	Name = "Void Annihilator",
	Class = "VoidCannon",
	Description = "Fires a miniature singularity. What it touches, it keeps.",
	MinLevel = 46,
	Rarities = range("Epic", "Cosmic"),
	BaseDamage = 95,
	AttackSpeed = 0.6,
	Range = 130,
	CritChance = 0.06,
	CritMultiplier = 1.7,
	Knockback = 30,
	Colors = { Primary = Color3.fromRGB(17, 12, 32), Accent = Color3.fromRGB(91, 33, 182), Glow = Color3.fromRGB(196, 181, 253) },
	VisualScale = 1.15,
	Projectile = { Speed = 110, Gravity = 0, Pierce = 0, Spread = 0.5, Count = 1, Lifetime = 2.5, Radius = 1.4, Explode = 14, Homing = 0, Size = 1.4, Pull = 20 },
	Special = { Id = "collapse_beam", Name = "Collapse Beam", Kind = "Beam", Description = "Channel a beam of collapsing space for 2 seconds.", DamageMultiplier = 0.7, Hits = 12, Range = 90, Radius = 3.5, Duration = 2, Cooldown = 12, StaminaCost = 0, EnergyCost = 20 },
}))

------------------------------------------------------------------------------------------
-- ARMOR  (Visual.Parts attach to body parts by R15 name; R6 fallback in CONFIG_REFERENCE)
------------------------------------------------------------------------------------------

local function armorPart(attach: string, shape: string, size: Vector3, offset: { number }, material: Enum.Material, role: string)
	return { Attach = attach, Shape = shape, Size = size, Offset = offset, Material = material, Role = role, Transparency = 0 }
end

local function shoulders(size: Vector3, material: Enum.Material)
	return {
		armorPart("LeftUpperArm", "Block", size, { 0, 0.35, 0, 0, 0, 12 }, material, "Primary"),
		armorPart("RightUpperArm", "Block", size, { 0, 0.35, 0, 0, 0, -12 }, material, "Primary"),
	}
end

local function armor(def)
	def.Slot = "Armor"
	return def
end

local function withParts(base, more)
	for _, p in ipairs(more) do
		table.insert(base, p)
	end
	return base
end

add(armor({
	Id = "scavenger_vest",
	Name = "Scavenger Vest",
	Description = "Patched layers of scrap and canvas. Better than nothing, barely.",
	MinLevel = 1,
	Rarities = range("Common", "Rare"),
	MaxHealth = 25,
	Defense = 4,
	Bonus = { MaxStamina = 5 },
	Visual = {
		Tint = Color3.fromRGB(120, 100, 80),
		Accent = Color3.fromRGB(70, 60, 50),
		Glow = Color3.fromRGB(250, 204, 21),
		Material = M.Fabric,
		Parts = {
			armorPart("UpperTorso", "Block", Vector3.new(2.1, 1.5, 1.2), { 0, 0.1, 0, 0, 0, 0 }, M.Fabric, "Primary"),
			armorPart("UpperTorso", "Block", Vector3.new(0.4, 1.4, 1.25), { 0.5, 0.1, 0, 0, 0, 0 }, M.Metal, "Accent"),
		},
	},
}))

add(armor({
	Id = "neon_plating",
	Name = "Neon Plating",
	Description = "Corporate security plates with glowing trim. Light and surprisingly sturdy.",
	MinLevel = 6,
	Rarities = range("Common", "Epic"),
	MaxHealth = 45,
	Defense = 8,
	Bonus = { MoveSpeed = 0.03 },
	Visual = {
		Tint = Color3.fromRGB(51, 65, 85),
		Accent = Color3.fromRGB(30, 41, 59),
		Glow = Color3.fromRGB(236, 72, 153),
		Material = M.Metal,
		Parts = withParts({
			armorPart("UpperTorso", "Block", Vector3.new(2.15, 1.6, 1.25), { 0, 0.1, 0, 0, 0, 0 }, M.Metal, "Primary"),
			armorPart("UpperTorso", "Block", Vector3.new(1.6, 0.12, 1.28), { 0, 0.55, 0, 0, 0, 0 }, M.Neon, "Glow"),
		}, shoulders(Vector3.new(1.1, 0.4, 1.2), M.Metal)),
	},
}))

add(armor({
	Id = "thornweave_mantle",
	Name = "Thornweave Mantle",
	Description = "Living bark woven into a cloak. Attackers bleed for their trouble.",
	MinLevel = 10,
	Rarities = range("Uncommon", "Legendary"),
	MaxHealth = 70,
	Defense = 11,
	Bonus = { Thorns = 0.12, StaminaRegen = 2 },
	Visual = {
		Tint = Color3.fromRGB(63, 98, 18),
		Accent = Color3.fromRGB(68, 44, 26),
		Glow = Color3.fromRGB(163, 230, 53),
		Material = M.Grass,
		Parts = withParts({
			armorPart("UpperTorso", "Block", Vector3.new(2.15, 1.6, 1.25), { 0, 0.1, 0, 0, 0, 0 }, M.Grass, "Primary"),
			armorPart("UpperTorso", "Wedge", Vector3.new(2.2, 2.2, 0.3), { 0, -0.6, 0.7, 0, 0, 0 }, M.Wood, "Accent"),
		}, shoulders(Vector3.new(1.0, 0.5, 1.1), M.Wood)),
	},
}))

add(armor({
	Id = "arcanist_robes",
	Name = "Arcanist Robes",
	Description = "Rift-silk robes stitched with conduction thread. Energy flows faster.",
	MinLevel = 15,
	Rarities = range("Uncommon", "Mythic"),
	MaxHealth = 60,
	Defense = 9,
	Bonus = { MaxEnergy = 20, EnergyRegen = 1.5, AbilityPower = 0.08 },
	Visual = {
		Tint = Color3.fromRGB(46, 16, 101),
		Accent = Color3.fromRGB(30, 27, 75),
		Glow = Color3.fromRGB(139, 92, 246),
		Material = M.Fabric,
		Parts = {
			armorPart("UpperTorso", "Block", Vector3.new(2.15, 1.6, 1.25), { 0, 0.1, 0, 0, 0, 0 }, M.Fabric, "Primary"),
			armorPart("LowerTorso", "Block", Vector3.new(2.15, 1.6, 1.25), { 0, -0.5, 0, 0, 0, 0 }, M.Fabric, "Primary"),
			armorPart("UpperTorso", "Block", Vector3.new(0.2, 1.6, 1.28), { 0, 0.1, 0, 0, 0, 0 }, M.Neon, "Glow"),
			armorPart("Head", "Block", Vector3.new(1.4, 0.3, 1.4), { 0, 0.55, 0.1, 0, 0, 0 }, M.Fabric, "Accent"),
		},
	},
}))

add(armor({
	Id = "phantom_shroud",
	Name = "Phantom Shroud",
	Description = "A smoke-weave coat that blurs your outline. Favoured by assassins.",
	MinLevel = 18,
	Rarities = range("Uncommon", "Mythic"),
	MaxHealth = 65,
	Defense = 10,
	Bonus = { CritChance = 0.04, MoveSpeed = 0.05, DodgeCostReduction = 0.15 },
	Visual = {
		Tint = Color3.fromRGB(24, 24, 27),
		Accent = Color3.fromRGB(63, 63, 70),
		Glow = Color3.fromRGB(34, 211, 238),
		Material = M.Fabric,
		Parts = {
			armorPart("UpperTorso", "Block", Vector3.new(2.15, 1.6, 1.25), { 0, 0.1, 0, 0, 0, 0 }, M.Fabric, "Primary"),
			armorPart("Head", "Block", Vector3.new(1.35, 1.3, 1.35), { 0, 0.2, 0.08, 0, 0, 0 }, M.Fabric, "Accent"),
			armorPart("Head", "Block", Vector3.new(1.0, 0.12, 0.1), { 0, 0.05, -0.68, 0, 0, 0 }, M.Neon, "Glow"),
		},
	},
}))

add(armor({
	Id = "helix_hazard_suit",
	Name = "Helix Hazard Suit",
	Description = "Sealed lab suit rated for gene-storm exposure. Resists damage over time.",
	MinLevel = 20,
	Rarities = range("Uncommon", "Mythic"),
	MaxHealth = 95,
	Defense = 15,
	Bonus = { DotResist = 0.3, MaxHealth = 10 },
	Visual = {
		Tint = Color3.fromRGB(234, 179, 8),
		Accent = Color3.fromRGB(41, 37, 36),
		Glow = Color3.fromRGB(74, 222, 128),
		Material = M.SmoothPlastic,
		Parts = withParts({
			armorPart("UpperTorso", "Block", Vector3.new(2.2, 1.65, 1.3), { 0, 0.1, 0, 0, 0, 0 }, M.SmoothPlastic, "Primary"),
			armorPart("UpperTorso", "Cylinder", Vector3.new(1.4, 0.6, 0.6), { 0, 0.1, 0.85, 0, 0, 90 }, M.Metal, "Accent"),
			armorPart("Head", "Ball", Vector3.new(1.7, 1.7, 1.7), { 0, 0.1, 0, 0, 0, 0 }, M.Glass, "Glow"),
		}, shoulders(Vector3.new(1.0, 0.35, 1.1), M.SmoothPlastic)),
	},
}))

add(armor({
	Id = "ashen_warplate",
	Name = "Ashen Warplate",
	Description = "Raider plate hammered from wreck hulls. Heavy, hot, and nearly impenetrable.",
	MinLevel = 24,
	Rarities = range("Uncommon", "Mythic"),
	MaxHealth = 130,
	Defense = 22,
	Bonus = { BlockReduction = 0.08, MoveSpeed = -0.03 },
	Visual = {
		Tint = Color3.fromRGB(87, 83, 78),
		Accent = Color3.fromRGB(41, 37, 36),
		Glow = Color3.fromRGB(249, 115, 22),
		Material = M.CorrodedMetal,
		Parts = withParts({
			armorPart("UpperTorso", "Block", Vector3.new(2.3, 1.75, 1.4), { 0, 0.1, 0, 0, 0, 0 }, M.CorrodedMetal, "Primary"),
			armorPart("UpperTorso", "Block", Vector3.new(0.5, 0.5, 0.15), { 0, 0.2, -0.75, 0, 0, 45 }, M.Neon, "Glow"),
			armorPart("Head", "Block", Vector3.new(1.4, 1.3, 1.4), { 0, 0.15, 0, 0, 0, 0 }, M.CorrodedMetal, "Accent"),
		}, shoulders(Vector3.new(1.4, 0.6, 1.4), M.CorrodedMetal)),
	},
}))

add(armor({
	Id = "chrono_carapace",
	Name = "Chrono Carapace",
	Description = "A shell that remembers being unbroken. Slowly mends its wearer.",
	MinLevel = 34,
	Rarities = range("Rare", "Cosmic"),
	MaxHealth = 170,
	Defense = 27,
	Bonus = { HealthRegen = 2.5, CooldownReduction = 0.05 },
	Visual = {
		Tint = Color3.fromRGB(226, 232, 240),
		Accent = Color3.fromRGB(71, 85, 105),
		Glow = Color3.fromRGB(45, 212, 191),
		Material = M.Glass,
		Parts = withParts({
			armorPart("UpperTorso", "Block", Vector3.new(2.25, 1.7, 1.35), { 0, 0.1, 0, 0, 0, 0 }, M.SmoothPlastic, "Primary"),
			armorPart("UpperTorso", "Cylinder", Vector3.new(0.15, 0.9, 0.9), { 0, 0.15, -0.7, 0, 90, 0 }, M.Neon, "Glow"),
		}, shoulders(Vector3.new(1.15, 0.45, 1.2), M.Glass)),
	},
}))

add(armor({
	Id = "titanforge_bulwark",
	Name = "Titanforge Bulwark",
	Description = "Forged in the Colossus's own furnace. Stand your ground; nothing moves you.",
	MinLevel = 40,
	Rarities = range("Rare", "Cosmic"),
	MaxHealth = 240,
	Defense = 36,
	Bonus = { KnockbackResist = 0.6, BlockReduction = 0.1, MoveSpeed = -0.04 },
	Visual = {
		Tint = Color3.fromRGB(120, 113, 108),
		Accent = Color3.fromRGB(28, 25, 23),
		Glow = Color3.fromRGB(239, 68, 68),
		Material = M.DiamondPlate,
		Parts = withParts({
			armorPart("UpperTorso", "Block", Vector3.new(2.4, 1.85, 1.5), { 0, 0.1, 0, 0, 0, 0 }, M.DiamondPlate, "Primary"),
			armorPart("UpperTorso", "Ball", Vector3.new(0.6, 0.6, 0.6), { 0, 0.2, -0.75, 0, 0, 0 }, M.Neon, "Glow"),
			armorPart("Head", "Block", Vector3.new(1.45, 1.35, 1.45), { 0, 0.15, 0, 0, 0, 0 }, M.DiamondPlate, "Accent"),
			armorPart("Head", "Block", Vector3.new(1.0, 0.15, 0.1), { 0, 0.1, -0.74, 0, 0, 0 }, M.Neon, "Glow"),
		}, shoulders(Vector3.new(1.6, 0.7, 1.6), M.DiamondPlate)),
	},
}))

add(armor({
	Id = "void_sovereign_aegis",
	Name = "Aegis of the Void Sovereign",
	Description = "Torn from the Sovereign's own mantle. The void itself flinches from you.",
	MinLevel = 45,
	Rarities = range("Epic", "Cosmic"),
	MaxHealth = 280,
	Defense = 40,
	Bonus = { Damage = 0.08, AbilityPower = 0.1, LifeSteal = 0.02, VoidResist = 0.5 },
	Visual = {
		Tint = Color3.fromRGB(17, 12, 32),
		Accent = Color3.fromRGB(76, 29, 149),
		Glow = Color3.fromRGB(196, 181, 253),
		Material = M.Glass,
		Parts = withParts({
			armorPart("UpperTorso", "Block", Vector3.new(2.35, 1.8, 1.45), { 0, 0.1, 0, 0, 0, 0 }, M.Glass, "Primary"),
			armorPart("UpperTorso", "Wedge", Vector3.new(2.6, 2.8, 0.25), { 0, -0.9, 0.8, 0, 0, 0 }, M.Neon, "Glow"),
			armorPart("Head", "Block", Vector3.new(1.6, 0.5, 0.25), { 0, 0.9, 0, 0, 0, 0 }, M.Neon, "Glow"),
		}, shoulders(Vector3.new(1.5, 0.6, 1.5), M.Glass)),
	},
}))

------------------------------------------------------------------------------------------
-- TRINKETS
------------------------------------------------------------------------------------------

local function trinket(def)
	def.Slot = "Trinket"
	return def
end

add(trinket({
	Id = "vampiric_chip",
	Name = "Vampiric Chip",
	Description = "A neural implant that siphons vitality from every strike.",
	MinLevel = 5,
	Rarities = range("Uncommon", "Mythic"),
	Passives = { LifeSteal = 0.04 },
	Visual = { Color = Color3.fromRGB(220, 38, 38), Shape = "Block" },
}))

add(trinket({
	Id = "chrono_cog",
	Name = "Chrono Cog",
	Description = "A gear that ticks slightly faster than time. Abilities recover sooner.",
	MinLevel = 12,
	Rarities = range("Uncommon", "Cosmic"),
	Passives = { CooldownReduction = 0.1 },
	Visual = { Color = Color3.fromRGB(45, 212, 191), Shape = "Cylinder" },
}))

add(trinket({
	Id = "flux_capacitor",
	Name = "Flux Capacitor",
	Description = "Stores stray rift energy and feeds it back into you.",
	MinLevel = 8,
	Rarities = range("Common", "Legendary"),
	Passives = { EnergyRegen = 2, MaxEnergy = 15 },
	Visual = { Color = Color3.fromRGB(59, 130, 246), Shape = "Block" },
}))

add(trinket({
	Id = "predator_lens",
	Name = "Predator Lens",
	Description = "A targeting monocle that highlights weak points.",
	MinLevel = 10,
	Rarities = range("Uncommon", "Mythic"),
	Passives = { CritChance = 0.06, CritMultiplier = 0.15 },
	Visual = { Color = Color3.fromRGB(239, 68, 68), Shape = "Ball" },
}))

add(trinket({
	Id = "titan_heart",
	Name = "Titan Heart",
	Description = "A still-beating ember from the Rift Colossus. Hardens flesh.",
	MinLevel = 30,
	Rarities = range("Rare", "Cosmic"),
	Passives = { MaxHealth = 80, Defense = 6, HealthRegen = 1.5 },
	Visual = { Color = Color3.fromRGB(249, 115, 22), Shape = "Ball" },
}))

add(trinket({
	Id = "static_charm",
	Name = "Static Charm",
	Description = "Crackles constantly. Your legs feel lighter, your lungs deeper.",
	MinLevel = 3,
	Rarities = range("Common", "Epic"),
	Passives = { MoveSpeed = 0.06, StaminaRegen = 4, MaxStamina = 10 },
	Visual = { Color = Color3.fromRGB(125, 211, 252), Shape = "Block" },
}))

add(trinket({
	Id = "rift_compass",
	Name = "Rift Compass",
	Description = "Points toward whatever is worth the most. Finds better loot.",
	MinLevel = 15,
	Rarities = range("Rare", "Cosmic"),
	Passives = { LootLuck = 0.15, ShardBonus = 0.1, XPBonus = 0.05 },
	Visual = { Color = Color3.fromRGB(250, 204, 21), Shape = "Cylinder" },
}))

add(trinket({
	Id = "ember_sigil",
	Name = "Ember Sigil",
	Description = "A brand of living flame. Your hits sometimes ignite.",
	MinLevel = 20,
	Rarities = range("Uncommon", "Mythic"),
	Passives = { Damage = 0.06 },
	Proc = { Kind = "Burn", Chance = 0.12, DamagePercent = 0.15, Duration = 3 },
	Visual = { Color = Color3.fromRGB(251, 146, 60), Shape = "Wedge" },
}))

add(trinket({
	Id = "void_lantern",
	Name = "Void Lantern",
	Description = "A lantern that burns shadow. Abilities hit harder in its gloom.",
	MinLevel = 35,
	Rarities = range("Rare", "Cosmic"),
	Passives = { AbilityPower = 0.15, MaxEnergy = 20 },
	Visual = { Color = Color3.fromRGB(167, 139, 250), Shape = "Ball" },
}))

------------------------------------------------------------------------------------------
-- MATERIALS
------------------------------------------------------------------------------------------

Items.MaterialList = {
	"scrap",
	"rift_crystal",
	"bio_spore",
	"ember_core",
	"void_essence",
	"chrono_fragment",
	"cosmic_dust",
	"titan_spark",
	"chrono_core",
	"void_heart",
}

Items.Materials = {
	scrap = { Id = "scrap", Name = "Scrap", Description = "Twisted metal from the ruins. Used in nearly every upgrade.", Rarity = "Common", Color = Color3.fromRGB(148, 163, 184), Icon = "⚙", ShardValue = 1, MaxStack = 99999 },
	rift_crystal = { Id = "rift_crystal", Name = "Rift Crystal", Description = "A crystallised shard of rift energy. Glows violet and hums.", Rarity = "Uncommon", Color = Color3.fromRGB(139, 92, 246), Icon = "◆", ShardValue = 4, MaxStack = 99999 },
	bio_spore = { Id = "bio_spore", Name = "Bio Spore", Description = "A pulsing spore pod from Whisperwood. Alive, probably.", Rarity = "Uncommon", Color = Color3.fromRGB(163, 230, 53), Icon = "✿", ShardValue = 4, MaxStack = 99999 },
	ember_core = { Id = "ember_core", Name = "Ember Core", Description = "A molten heart pulled from Ashen Wastes creatures. Warm to the touch.", Rarity = "Rare", Color = Color3.fromRGB(249, 115, 22), Icon = "✹", ShardValue = 10, MaxStack = 99999 },
	void_essence = { Id = "void_essence", Name = "Void Essence", Description = "Liquid nothingness, bottled. Swirls even when still.", Rarity = "Epic", Color = Color3.fromRGB(91, 33, 182), Icon = "◉", ShardValue = 25, MaxStack = 99999 },
	chrono_fragment = { Id = "chrono_fragment", Name = "Chrono Fragment", Description = "A splinter of frozen time from Helix Labs' failed experiments.", Rarity = "Epic", Color = Color3.fromRGB(45, 212, 191), Icon = "⧗", ShardValue = 25, MaxStack = 99999 },
	cosmic_dust = { Id = "cosmic_dust", Name = "Cosmic Dust", Description = "Starlight with mass. Falls only during meteor showers and from the mightiest foes.", Rarity = "Legendary", Color = Color3.fromRGB(34, 211, 238), Icon = "✦", ShardValue = 80, MaxStack = 99999 },
	titan_spark = { Id = "titan_spark", Name = "Titan Spark", Description = "The last ember of a fallen Colossus. Grants the Cosmic Titan transformation when claimed.", Rarity = "Mythic", Color = Color3.fromRGB(251, 191, 36), Icon = "✺", ShardValue = 500, MaxStack = 99, UnlocksTransformation = "cosmic_titan" },
	chrono_core = { Id = "chrono_core", Name = "Chrono Core", Description = "Prototype Omega's heart, still ticking backwards. Grants the Chrono Wraith transformation.", Rarity = "Mythic", Color = Color3.fromRGB(45, 212, 191), Icon = "⌛", ShardValue = 500, MaxStack = 99, UnlocksTransformation = "chrono_wraith" },
	void_heart = { Id = "void_heart", Name = "Void Heart", Description = "The Void Sovereign's crown jewel. Grants the Void Ascendant transformation.", Rarity = "Cosmic", Color = Color3.fromRGB(196, 181, 253), Icon = "♛", ShardValue = 1500, MaxStack = 99, UnlocksTransformation = "void_ascendant" },
}

------------------------------------------------------------------------------------------
-- DROP TABLES
------------------------------------------------------------------------------------------

local function pool(ids: { string }, weight: number?)
	local out = {}
	for _, id in ipairs(ids) do
		table.insert(out, { Id = id, Weight = weight or 10 })
	end
	return out
end

local NEON_POOL = pool({ "rift_blade", "neon_katana", "scrap_cleaver", "shockmaul", "pulse_knuckles", "neon_pike", "pulse_carbine", "scavenger_vest", "neon_plating", "static_charm", "flux_capacitor", "vampiric_chip" })
local FOREST_POOL = pool({ "neon_katana", "thornreaper", "rift_longbow", "neon_pike", "scrap_launcher", "thornweave_mantle", "arcanist_robes", "phantom_shroud", "predator_lens", "chrono_cog", "rift_compass", "vampiric_chip" })
local WASTES_POOL = pool({ "ember_saber", "titan_greatsword", "magma_crusher", "ember_fists", "storm_rifle", "scrap_launcher", "ashen_warplate", "phantom_shroud", "ember_sigil", "rift_compass", "titan_heart" })
local LABS_POOL = pool({ "helix_lance", "helix_repeater", "ember_fists", "whisper_bow", "titan_greatsword", "helix_hazard_suit", "chrono_carapace", "chrono_cog", "predator_lens", "ember_sigil" })
local RIFT_POOL = pool({ "void_edge", "eclipse_greatblade", "gravity_hammer", "voidreaper", "chrono_gauntlets", "starfall_spear", "starshot_bow", "void_annihilator", "titanforge_bulwark", "chrono_carapace", "void_lantern", "titan_heart" })

Items.DropTables = {
	neon_common = { Rolls = 1, ItemChance = 0.08, Pool = NEON_POOL, MinRarity = "Common", MaxRarity = "Epic", Luck = 0, Shards = { Min = 2, Max = 6 }, Materials = { { Id = "scrap", Chance = 0.6, Min = 1, Max = 3 }, { Id = "rift_crystal", Chance = 0.08, Min = 1, Max = 1 } } },
	neon_elite = { Rolls = 1, ItemChance = 0.35, Pool = NEON_POOL, MinRarity = "Common", MaxRarity = "Legendary", Luck = 0.15, Shards = { Min = 10, Max = 22 }, Cores = { Chance = 0.05, Min = 1, Max = 1 }, Materials = { { Id = "scrap", Chance = 1, Min = 3, Max = 6 }, { Id = "rift_crystal", Chance = 0.35, Min = 1, Max = 2 } } },
	forest_common = { Rolls = 1, ItemChance = 0.09, Pool = FOREST_POOL, MinRarity = "Common", MaxRarity = "Epic", Luck = 0.05, Shards = { Min = 3, Max = 8 }, Materials = { { Id = "bio_spore", Chance = 0.5, Min = 1, Max = 2 }, { Id = "scrap", Chance = 0.25, Min = 1, Max = 2 } } },
	forest_elite = { Rolls = 1, ItemChance = 0.38, Pool = FOREST_POOL, MinRarity = "Uncommon", MaxRarity = "Legendary", Luck = 0.2, Shards = { Min = 14, Max = 30 }, Cores = { Chance = 0.08, Min = 1, Max = 1 }, Materials = { { Id = "bio_spore", Chance = 1, Min = 2, Max = 4 }, { Id = "rift_crystal", Chance = 0.35, Min = 1, Max = 2 } } },
	wastes_common = { Rolls = 1, ItemChance = 0.1, Pool = WASTES_POOL, MinRarity = "Common", MaxRarity = "Legendary", Luck = 0.1, Shards = { Min = 6, Max = 14 }, Materials = { { Id = "ember_core", Chance = 0.3, Min = 1, Max = 1 }, { Id = "scrap", Chance = 0.5, Min = 2, Max = 4 } } },
	wastes_elite = { Rolls = 1, ItemChance = 0.42, Pool = WASTES_POOL, MinRarity = "Uncommon", MaxRarity = "Mythic", Luck = 0.25, Shards = { Min = 25, Max = 50 }, Cores = { Chance = 0.12, Min = 1, Max = 2 }, Materials = { { Id = "ember_core", Chance = 1, Min = 1, Max = 3 }, { Id = "void_essence", Chance = 0.1, Min = 1, Max = 1 } } },
	labs_common = { Rolls = 1, ItemChance = 0.11, Pool = LABS_POOL, MinRarity = "Uncommon", MaxRarity = "Legendary", Luck = 0.12, Shards = { Min = 8, Max = 18 }, Materials = { { Id = "chrono_fragment", Chance = 0.2, Min = 1, Max = 1 }, { Id = "scrap", Chance = 0.6, Min = 2, Max = 5 }, { Id = "bio_spore", Chance = 0.25, Min = 1, Max = 2 } } },
	labs_elite = { Rolls = 1, ItemChance = 0.45, Pool = LABS_POOL, MinRarity = "Rare", MaxRarity = "Mythic", Luck = 0.3, Shards = { Min = 30, Max = 60 }, Cores = { Chance = 0.15, Min = 1, Max = 2 }, Materials = { { Id = "chrono_fragment", Chance = 1, Min = 1, Max = 2 }, { Id = "void_essence", Chance = 0.15, Min = 1, Max = 1 } } },
	rift_common = { Rolls = 1, ItemChance = 0.14, Pool = RIFT_POOL, MinRarity = "Uncommon", MaxRarity = "Mythic", Luck = 0.2, Shards = { Min = 10, Max = 24 }, Materials = { { Id = "rift_crystal", Chance = 0.6, Min = 1, Max = 3 }, { Id = "void_essence", Chance = 0.12, Min = 1, Max = 1 } } },
	rift_elite = { Rolls = 2, ItemChance = 0.5, Pool = RIFT_POOL, MinRarity = "Rare", MaxRarity = "Cosmic", Luck = 0.4, Shards = { Min = 40, Max = 80 }, Cores = { Chance = 0.3, Min = 1, Max = 3 }, Materials = { { Id = "void_essence", Chance = 0.6, Min = 1, Max = 2 }, { Id = "cosmic_dust", Chance = 0.08, Min = 1, Max = 1 } } },
	void_wisp = { Rolls = 1, ItemChance = 0.05, Pool = RIFT_POOL, MinRarity = "Rare", MaxRarity = "Mythic", Luck = 0.3, Shards = { Min = 6, Max = 12 }, Materials = { { Id = "void_essence", Chance = 0.35, Min = 1, Max = 1 } } },

	chest_1 = { Rolls = 1, ItemChance = 0.6, Pool = NEON_POOL, MinRarity = "Common", MaxRarity = "Epic", Luck = 0.1, Shards = { Min = 15, Max = 35 }, Materials = { { Id = "scrap", Chance = 1, Min = 3, Max = 8 }, { Id = "rift_crystal", Chance = 0.4, Min = 1, Max = 2 } } },
	chest_2 = { Rolls = 1, ItemChance = 0.85, Pool = FOREST_POOL, MinRarity = "Uncommon", MaxRarity = "Legendary", Luck = 0.25, Shards = { Min = 40, Max = 80 }, Cores = { Chance = 0.15, Min = 1, Max = 1 }, Materials = { { Id = "bio_spore", Chance = 0.8, Min = 2, Max = 4 }, { Id = "rift_crystal", Chance = 0.6, Min = 1, Max = 3 } } },
	chest_3 = { Rolls = 2, ItemChance = 0.8, Pool = WASTES_POOL, MinRarity = "Rare", MaxRarity = "Mythic", Luck = 0.4, Shards = { Min = 90, Max = 160 }, Cores = { Chance = 0.4, Min = 1, Max = 2 }, Materials = { { Id = "ember_core", Chance = 0.8, Min = 1, Max = 3 }, { Id = "chrono_fragment", Chance = 0.35, Min = 1, Max = 2 }, { Id = "void_essence", Chance = 0.2, Min = 1, Max = 1 } } },
	chest_4 = { Rolls = 2, ItemChance = 1, Pool = RIFT_POOL, MinRarity = "Epic", MaxRarity = "Cosmic", Luck = 0.6, Shards = { Min = 200, Max = 350 }, Cores = { Chance = 1, Min = 2, Max = 4 }, Materials = { { Id = "void_essence", Chance = 0.8, Min = 1, Max = 3 }, { Id = "cosmic_dust", Chance = 0.25, Min = 1, Max = 2 } } },

	meteor_shard = { Rolls = 1, ItemChance = 0.03, Pool = RIFT_POOL, MinRarity = "Rare", MaxRarity = "Legendary", Luck = 0.2, Shards = { Min = 15, Max = 40 }, Materials = { { Id = "cosmic_dust", Chance = 0.35, Min = 1, Max = 2 }, { Id = "ember_core", Chance = 0.4, Min = 1, Max = 2 } } },
	secret = { Rolls = 1, ItemChance = 1, Pool = RIFT_POOL, MinRarity = "Rare", MaxRarity = "Mythic", Luck = 0.5, Shards = { Min = 150, Max = 250 }, Cores = { Chance = 1, Min = 2, Max = 3 }, Materials = { { Id = "rift_crystal", Chance = 1, Min = 3, Max = 6 }, { Id = "cosmic_dust", Chance = 0.3, Min = 1, Max = 1 } } },
	event_reward = { Rolls = 1, ItemChance = 0.25, Pool = RIFT_POOL, MinRarity = "Uncommon", MaxRarity = "Legendary", Luck = 0.2, Shards = { Min = 0, Max = 0 }, Materials = { { Id = "rift_crystal", Chance = 0.6, Min = 1, Max = 3 } } },
}

------------------------------------------------------------------------------------------
-- Lookups
------------------------------------------------------------------------------------------

function Items.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Items.Defs[id]
end

function Items.GetMaterial(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Items.Materials[id]
end

function Items.IsAllowedRarity(def, rarity: string): boolean
	if not def or not def.Rarities then
		return false
	end
	return table.find(def.Rarities, rarity) ~= nil
end

-- Resolves generic tables and "boss_<bossId>" (from Config.Bosses Drops).
function Items.GetDropTable(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	local t = Items.DropTables[id]
	if t then
		return t
	end
	if string.sub(id, 1, 5) == "boss_" then
		local bossesModule = script.Parent:FindFirstChild("Bosses")
		if bossesModule and bossesModule:IsA("ModuleScript") then
			local Bosses = require(bossesModule) :: any
			local def = Bosses.Defs[string.sub(id, 6)]
			return def and def.Drops
		end
	end
	return nil
end

return Items
