--[[
	Config/Rarities
	Item rarity tiers, lowest to highest. Data only.

	Rarities.List            ordered ids, index = tier order (1 = Common)
	Rarities.Defs[id]        definition (see docs/CONFIG_REFERENCE.md)
	Rarities.Get(id)         def or nil
	Rarities.Index(id)       order number (1..7), 0 if unknown
	Rarities.Clamp(id, minId, maxId) -> id clamped into the range
]]

export type RarityDef = {
	Id: string,
	Name: string,
	Order: number,
	Color: Color3,
	Glow: Color3,
	StatMultiplier: number,
	DropWeight: number,
	SalvageShards: number,
	UpgradeCostMultiplier: number,
	MaxUpgrade: number,
	NotifySound: boolean,
	Announce: boolean,
	ParticleRate: number,
	ParticleSize: number,
	LightBrightness: number,
	LightRange: number,
	BeamEffect: boolean,
}

local Rarities = {}

Rarities.List = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Cosmic" }

Rarities.Defs = {
	Common = {
		Id = "Common",
		Name = "Common",
		Order = 1,
		Color = Color3.fromRGB(176, 184, 196),
		Glow = Color3.fromRGB(210, 216, 226),
		StatMultiplier = 1.0,
		DropWeight = 1000,
		SalvageShards = 4,
		UpgradeCostMultiplier = 1.0,
		MaxUpgrade = 5,
		NotifySound = false,
		Announce = false,
		ParticleRate = 0,
		ParticleSize = 0,
		LightBrightness = 0,
		LightRange = 0,
		BeamEffect = false,
	},
	Uncommon = {
		Id = "Uncommon",
		Name = "Uncommon",
		Order = 2,
		Color = Color3.fromRGB(74, 222, 128),
		Glow = Color3.fromRGB(134, 239, 172),
		StatMultiplier = 1.15,
		DropWeight = 420,
		SalvageShards = 10,
		UpgradeCostMultiplier = 1.25,
		MaxUpgrade = 6,
		NotifySound = false,
		Announce = false,
		ParticleRate = 0,
		ParticleSize = 0,
		LightBrightness = 0.4,
		LightRange = 4,
		BeamEffect = false,
	},
	Rare = {
		Id = "Rare",
		Name = "Rare",
		Order = 3,
		Color = Color3.fromRGB(59, 130, 246),
		Glow = Color3.fromRGB(96, 165, 250),
		StatMultiplier = 1.35,
		DropWeight = 150,
		SalvageShards = 25,
		UpgradeCostMultiplier = 1.6,
		MaxUpgrade = 7,
		NotifySound = true,
		Announce = false,
		ParticleRate = 2,
		ParticleSize = 0.15,
		LightBrightness = 0.8,
		LightRange = 6,
		BeamEffect = false,
	},
	Epic = {
		Id = "Epic",
		Name = "Epic",
		Order = 4,
		Color = Color3.fromRGB(168, 85, 247),
		Glow = Color3.fromRGB(196, 132, 252),
		StatMultiplier = 1.6,
		DropWeight = 45,
		SalvageShards = 60,
		UpgradeCostMultiplier = 2.2,
		MaxUpgrade = 8,
		NotifySound = true,
		Announce = false,
		ParticleRate = 5,
		ParticleSize = 0.2,
		LightBrightness = 1.2,
		LightRange = 8,
		BeamEffect = false,
	},
	Legendary = {
		Id = "Legendary",
		Name = "Legendary",
		Order = 5,
		Color = Color3.fromRGB(251, 191, 36),
		Glow = Color3.fromRGB(253, 224, 71),
		StatMultiplier = 1.95,
		DropWeight = 10,
		SalvageShards = 160,
		UpgradeCostMultiplier = 3.0,
		MaxUpgrade = 9,
		NotifySound = true,
		Announce = true,
		ParticleRate = 9,
		ParticleSize = 0.25,
		LightBrightness = 1.8,
		LightRange = 10,
		BeamEffect = true,
	},
	Mythic = {
		Id = "Mythic",
		Name = "Mythic",
		Order = 6,
		Color = Color3.fromRGB(244, 63, 94),
		Glow = Color3.fromRGB(251, 113, 133),
		StatMultiplier = 2.4,
		DropWeight = 2,
		SalvageShards = 420,
		UpgradeCostMultiplier = 4.2,
		MaxUpgrade = 10,
		NotifySound = true,
		Announce = true,
		ParticleRate = 14,
		ParticleSize = 0.3,
		LightBrightness = 2.4,
		LightRange = 12,
		BeamEffect = true,
	},
	Cosmic = {
		Id = "Cosmic",
		Name = "Cosmic",
		Order = 7,
		Color = Color3.fromRGB(34, 211, 238),
		Glow = Color3.fromRGB(165, 243, 252),
		StatMultiplier = 3.0,
		DropWeight = 0.35,
		SalvageShards = 1000,
		UpgradeCostMultiplier = 6.0,
		MaxUpgrade = 12,
		NotifySound = true,
		Announce = true,
		ParticleRate = 22,
		ParticleSize = 0.35,
		LightBrightness = 3.2,
		LightRange = 14,
		BeamEffect = true,
	},
} :: { [string]: RarityDef }

function Rarities.Get(id: string?): RarityDef?
	if type(id) ~= "string" then
		return nil
	end
	return Rarities.Defs[id]
end

function Rarities.Index(id: string?): number
	local def = Rarities.Get(id)
	return if def then def.Order else 0
end

-- Clamp a rarity id into [minId, maxId] (either bound may be nil).
function Rarities.Clamp(id: string, minId: string?, maxId: string?): string
	local idx = Rarities.Index(id)
	if idx == 0 then
		idx = 1
	end
	local lo = if minId then math.max(1, Rarities.Index(minId)) else 1
	local hi = if maxId and Rarities.Index(maxId) > 0 then Rarities.Index(maxId) else #Rarities.List
	return Rarities.List[math.clamp(idx, lo, math.max(lo, hi))]
end

-- Ids from minId to maxId inclusive.
function Rarities.Range(minId: string, maxId: string): { string }
	local out = {}
	local lo, hi = Rarities.Index(minId), Rarities.Index(maxId)
	for i = math.max(1, lo), math.min(#Rarities.List, hi) do
		table.insert(out, Rarities.List[i])
	end
	return out
end

return Rarities
