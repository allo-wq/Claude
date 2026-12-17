--[[
	Config/Zones
	Zones, boss arenas and world coordinates from ARCHITECTURE §6. Data only.

	Zones.List                ordered zone ids (UI / discovery order)
	Zones.Defs[id]            zone definition (see docs/CONFIG_REFERENCE.md)
	Zones.Arenas[bossId]      boss arena {Zone, Center, Radius}
	Zones.Get(id)             def or nil
	Zones.FromPosition(pos)   geometric zone id guess (no instances) -> id ("wilds" if none)
	Zones.LevelForTier(zoneId, tier) -> {Min, Max} level range for a spawn tier

	Ground plane is Y = 0; helix_labs floor is Y = -140. Shape "Circle" uses Radius on XZ;
	"Box" uses Size (X, Y, Z) centred on Center. Prefer the `ZoneVolume` markers at runtime;
	FromPosition is the fallback when markers are not streamed in or missing.
]]

local Zones = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Zones.List = { "haven", "neon_city", "whisperwood", "ashen_wastes", "helix_labs", "rift_crater", "fracture_ring" }

Zones.WorldBounds = 1300 -- world fits in +-1300 on X/Z

Zones.Defs = {
	haven = {
		Id = "haven",
		Name = "Haven Outpost",
		Subtitle = "The last safe light",
		Description = "A fortified survivor camp built around a stabilised rift anchor. No enemies, no PvP. Shop terminal and quest board.",
		Center = Vector3.new(0, 0, 0),
		Shape = "Circle",
		Radius = 90,
		Size = Vector3.new(180, 80, 180),
		Color = rgb(34, 211, 238),
		Safe = true,
		PvP = false,
		EnemyLevel = nil,
		RecommendedLevel = { Min = 1, Max = 100 },
		TierLevels = {},
		Ambient = { Sound = "RiftHum", Volume = 0.15 },
		Lighting = { Ambient = rgb(70, 75, 100), OutdoorAmbient = rgb(110, 115, 150), FogColor = rgb(40, 45, 70), FogEnd = 1400, Tint = rgb(235, 240, 255), Saturation = 0.05, Contrast = 0.05 },
		MusicMood = "Calm",
		Discoverable = false,
	},
	neon_city = {
		Id = "neon_city",
		Name = "Neon Ruins",
		Subtitle = "The city that never powered down",
		Description = "An abandoned futuristic metropolis. Flickering signs, collapsed skyscrapers and rogue machines patrolling empty streets.",
		Center = Vector3.new(0, 0, -650),
		Shape = "Box",
		Radius = 450,
		Size = Vector3.new(900, 400, 600),
		Color = rgb(236, 72, 153),
		Safe = false,
		PvP = false,
		EnemyLevel = { Min = 1, Max = 15 },
		RecommendedLevel = { Min = 1, Max = 15 },
		TierLevels = { [1] = { Min = 1, Max = 6 }, [2] = { Min = 6, Max = 11 }, [3] = { Min = 10, Max = 15 }, [4] = { Min = 13, Max = 16 } },
		Ambient = { Sound = "Wind", Volume = 0.12 },
		Lighting = { Ambient = rgb(60, 40, 80), OutdoorAmbient = rgb(90, 60, 120), FogColor = rgb(50, 20, 70), FogEnd = 900, Tint = rgb(255, 225, 245), Saturation = 0.15, Contrast = 0.1 },
		MusicMood = "Tense",
		Discoverable = true,
	},
	whisperwood = {
		Id = "whisperwood",
		Name = "Whisperwood",
		Subtitle = "Where the trees remember",
		Description = "A corrupted forest of giant hollow trees and glowing spores. Things move between the trunks.",
		Center = Vector3.new(-700, 0, 150),
		Shape = "Circle",
		Radius = 420,
		Size = Vector3.new(840, 300, 840),
		Color = rgb(132, 204, 22),
		Safe = false,
		PvP = false,
		EnemyLevel = { Min = 5, Max = 20 },
		RecommendedLevel = { Min = 6, Max = 20 },
		TierLevels = { [1] = { Min = 5, Max = 10 }, [2] = { Min = 9, Max = 14 }, [3] = { Min = 13, Max = 18 }, [4] = { Min = 17, Max = 20 } },
		Ambient = { Sound = "Wind", Volume = 0.1 },
		Lighting = { Ambient = rgb(40, 60, 35), OutdoorAmbient = rgb(70, 95, 60), FogColor = rgb(35, 55, 35), FogEnd = 520, Tint = rgb(230, 255, 225), Saturation = 0.1, Contrast = 0.08 },
		MusicMood = "Eerie",
		Discoverable = true,
	},
	ashen_wastes = {
		Id = "ashen_wastes",
		Name = "Ashen Wastes",
		Subtitle = "Nothing here survives twice",
		Description = "A scorched wasteland of canyons, burning wrecks and raider camps under an ember sky.",
		Center = Vector3.new(720, 0, 180),
		Shape = "Circle",
		Radius = 450,
		Size = Vector3.new(900, 300, 900),
		Color = rgb(249, 115, 22),
		Safe = false,
		PvP = false,
		EnemyLevel = { Min = 15, Max = 35 },
		RecommendedLevel = { Min = 15, Max = 35 },
		TierLevels = { [1] = { Min = 15, Max = 21 }, [2] = { Min = 20, Max = 26 }, [3] = { Min = 25, Max = 31 }, [4] = { Min = 30, Max = 35 } },
		Ambient = { Sound = "FireCrackle", Volume = 0.12 },
		Lighting = { Ambient = rgb(90, 50, 30), OutdoorAmbient = rgb(140, 80, 50), FogColor = rgb(90, 45, 25), FogEnd = 700, Tint = rgb(255, 230, 205), Saturation = 0.05, Contrast = 0.12 },
		MusicMood = "Danger",
		Discoverable = true,
	},
	helix_labs = {
		Id = "helix_labs",
		Name = "Helix Labs",
		Subtitle = "Containment has failed",
		Description = "Underground laboratories beneath the Neon Ruins. Sterile corridors, broken vats and the things that crawled out of them.",
		Center = Vector3.new(250, -140, -700),
		Shape = "Box",
		Radius = 160,
		Size = Vector3.new(320, 60, 320),
		FloorY = -140,
		Entrance = Vector3.new(250, 0, -480),
		Color = rgb(74, 222, 128),
		Safe = false,
		PvP = false,
		EnemyLevel = { Min = 20, Max = 40 },
		RecommendedLevel = { Min = 22, Max = 40 },
		TierLevels = { [1] = { Min = 20, Max = 27 }, [2] = { Min = 26, Max = 32 }, [3] = { Min = 31, Max = 37 }, [4] = { Min = 36, Max = 40 } },
		Ambient = { Sound = "LabHum", Volume = 0.15 },
		Lighting = { Ambient = rgb(55, 75, 70), OutdoorAmbient = rgb(55, 75, 70), FogColor = rgb(15, 30, 25), FogEnd = 260, Tint = rgb(225, 255, 235), Saturation = -0.1, Contrast = 0.15 },
		MusicMood = "Eerie",
		Discoverable = true,
		Underground = true,
	},
	rift_crater = {
		Id = "rift_crater",
		Name = "The Rift Crater",
		Subtitle = "Ground zero of the Collapse",
		Description = "The crater where the first rift tore open. The Void Sovereign descends here for the whole server to fight.",
		Center = Vector3.new(0, 0, 900),
		Shape = "Circle",
		Radius = 160,
		Size = Vector3.new(320, 300, 320),
		Color = rgb(139, 92, 246),
		Safe = false,
		PvP = false,
		EnemyLevel = { Min = 40, Max = 60 },
		RecommendedLevel = { Min = 40, Max = 100 },
		TierLevels = { [1] = { Min = 40, Max = 45 }, [2] = { Min = 43, Max = 50 }, [3] = { Min = 48, Max = 55 }, [4] = { Min = 52, Max = 60 } },
		Ambient = { Sound = "RiftHum", Volume = 0.25 },
		Lighting = { Ambient = rgb(60, 35, 100), OutdoorAmbient = rgb(90, 55, 140), FogColor = rgb(35, 15, 60), FogEnd = 600, Tint = rgb(235, 220, 255), Saturation = 0.1, Contrast = 0.18 },
		MusicMood = "Boss",
		Discoverable = true,
	},
	fracture_ring = {
		Id = "fracture_ring",
		Name = "Fracture Ring",
		Subtitle = "Settle it in the ring",
		Description = "A shattered arena where survivors duel. Inside the ring, PvP is always on.",
		Center = Vector3.new(420, 0, -260),
		Shape = "Circle",
		Radius = 70,
		Size = Vector3.new(140, 60, 140),
		Color = rgb(239, 68, 68),
		Safe = false,
		PvP = true,
		EnemyLevel = nil,
		RecommendedLevel = { Min = 5, Max = 100 },
		TierLevels = {},
		Ambient = { Sound = "Wind", Volume = 0.1 },
		Lighting = { Ambient = rgb(80, 40, 40), OutdoorAmbient = rgb(120, 60, 60), FogColor = rgb(60, 20, 20), FogEnd = 900, Tint = rgb(255, 230, 230), Saturation = 0.1, Contrast = 0.12 },
		MusicMood = "Danger",
		Discoverable = true,
	},
}

-- Boss arenas (BossArena markers carry BossId and Radius attributes; these are the defaults).
Zones.Arenas = {
	rift_colossus = { BossId = "rift_colossus", Zone = "ashen_wastes", Center = Vector3.new(900, 0, 520), Radius = 85 },
	hollow_matriarch = { BossId = "hollow_matriarch", Zone = "whisperwood", Center = Vector3.new(-930, 0, 380), Radius = 75 },
	prototype_omega = { BossId = "prototype_omega", Zone = "helix_labs", Center = Vector3.new(330, -140, -820), Radius = 55 },
	void_sovereign = { BossId = "void_sovereign", Zone = "rift_crater", Center = Vector3.new(0, 0, 900), Radius = 150 },
}

Zones.Haven = {
	Center = Vector3.new(0, 0, 0),
	Radius = 90,
	Spawn = Vector3.new(0, 3, 20),
}

function Zones.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Zones.Defs[id]
end

local function inside(def, pos: Vector3): boolean
	local c = def.Center
	if def.Shape == "Circle" then
		local dx, dz = pos.X - c.X, pos.Z - c.Z
		if dx * dx + dz * dz > def.Radius * def.Radius then
			return false
		end
		return math.abs(pos.Y - c.Y) <= def.Size.Y / 2
	end
	local half = def.Size / 2
	return math.abs(pos.X - c.X) <= half.X and math.abs(pos.Y - c.Y) <= half.Y and math.abs(pos.Z - c.Z) <= half.Z
end

-- Priority order: small/special volumes first so they win over the big zones around them.
local CHECK_ORDER = { "haven", "fracture_ring", "helix_labs", "rift_crater", "neon_city", "whisperwood", "ashen_wastes" }

function Zones.FromPosition(pos: Vector3): string
	for _, id in ipairs(CHECK_ORDER) do
		local def = Zones.Defs[id]
		if def and inside(def, pos) then
			return id
		end
	end
	return "wilds"
end

function Zones.LevelForTier(zoneId: string, tier: number): { Min: number, Max: number }
	local def = Zones.Defs[zoneId]
	if not def or not def.TierLevels then
		return { Min = 1, Max = 1 }
	end
	local t = math.clamp(math.floor(tonumber(tier) or 1), 1, 4)
	for i = t, 1, -1 do
		local r = def.TierLevels[i]
		if r then
			return r
		end
	end
	if def.EnemyLevel then
		return def.EnemyLevel
	end
	return { Min = 1, Max = 1 }
end

return Zones
