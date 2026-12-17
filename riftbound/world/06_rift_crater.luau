-- World build step 6: The Rift Crater (world boss) — Void Sovereign arena.
-- Crater centred (0, 0, 900), radius 160. Re-runnable (replaces itself).
local Lib = require(game.ServerStorage.WorldBuildLib)
local T = workspace.Terrain
local Z = Lib.Zone("rift_crater")
local rng = Lib.Rng(606)

local C = Vector3.new(0, 0, 900)
local R = 160
local VOID = Color3.fromRGB(124, 58, 237)
local VOID2 = Color3.fromRGB(192, 132, 252)
local CYAN = Color3.fromRGB(34, 211, 238)
local OBSIDIAN = Color3.fromRGB(20, 16, 30)

local markers = workspace.World:FindFirstChild("Markers")
if markers then
	for _, m in ipairs(markers:GetDescendants()) do
		if m:IsA("BasePart") and m:GetAttribute("Zone") == "rift_crater" then m:Destroy() end
	end
end

-- Crater bowl: raised basalt rim, then the floor dug 16 studs down in terraces.
T:FillCylinder(CFrame.new(C.X, 6, C.Z), 16, R + 60, Enum.Material.Basalt)
T:FillCylinder(CFrame.new(C.X, 10, C.Z), 24, R + 30, Enum.Material.Rock)
for step = 0, 3 do
	local r = R + 20 - step * 10
	T:FillCylinder(CFrame.new(C.X, 12 - step * 4 + 6, C.Z), 40, r, Enum.Material.Air)
end
T:FillCylinder(CFrame.new(C.X, -14, C.Z), 4, R, Enum.Material.Basalt)
T:FillCylinder(CFrame.new(C.X, -13.5, C.Z), 1.2, R - 30, Enum.Material.Glacier)
-- ramp in from Haven: a cut through the rim from ground level (r = R + 60) down to the floor (r = R)
for k = 0, 7 do
	local z = C.Z - (R + 60) + k * 8.6
	local top = -12 * k / 7
	T:FillBlock(CFrame.new(C.X, top + 25, z), Vector3.new(40, 50, 10), Enum.Material.Air)
	T:FillBlock(CFrame.new(C.X, top - 2, z), Vector3.new(40, 4, 10), Enum.Material.Basalt)
end
local FLOOR = -12

-- The Rift: a vertical tear above the centre.
local rift = Lib.Folder(Z, "Rift")
for k = 0, 9 do
	local h = 40 + k * 14
	local w = 26 - math.abs(k - 4.5) * 4
	Lib.Part(rift, {Name = "Tear", Size = Vector3.new(w, 14, 1), CFrame = CFrame.new(C + Vector3.new(rng:NextNumber(-4, 4), h, 0)) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-10, 10))),
		Color = k % 2 == 0 and VOID or VOID2, Material = Enum.Material.Neon, Transparency = 0.15, CanCollide = false, CastShadow = false})
end
Lib.Part(rift, {Name = "RiftGlow", Shape = Enum.PartType.Ball, Size = Vector3.new(30, 30, 30), CFrame = CFrame.new(C + Vector3.new(0, 90, 0)), Color = VOID, Material = Enum.Material.ForceField,
	Transparency = 0.4, CanCollide = false, CastShadow = false, Light = {Color = VOID2, Brightness = 5, Range = 60}})

-- Floating rock islands orbiting the tear (decorative, high up)
local islands = Lib.Folder(Z, "Islands")
for k = 1, 14 do
	local a = k / 14 * math.pi * 2
	local r = rng:NextNumber(60, R + 40)
	local p = C + Vector3.new(math.cos(a) * r, rng:NextNumber(50, 120), math.sin(a) * r)
	local s = rng:NextNumber(8, 22)
	Lib.Part(islands, {Name = "Island", Class = "WedgePart", Size = Vector3.new(s, s * 0.8, s), CFrame = CFrame.new(p) * CFrame.Angles(math.pi, rng:NextNumber(0, 6), 0), Color = OBSIDIAN, Material = Enum.Material.Basalt, CanCollide = false})
	Lib.Part(islands, {Name = "IslandTop", Size = Vector3.new(s, 1.4, s), CFrame = CFrame.new(p + Vector3.new(0, s * 0.4 + 0.7, 0)), Color = Color3.fromRGB(40, 30, 60), Material = Enum.Material.Slate, CanCollide = false})
	if k % 3 == 0 then
		Lib.Neon(islands, Vector3.new(1.5, 4, 1.5), CFrame.new(p + Vector3.new(0, s * 0.4 + 3, 0)) * CFrame.Angles(0, 0, math.rad(15)), CYAN, true)
	end
end

-- Void crystal clusters on the crater floor + broken pillars (cover)
local floor = Lib.Folder(Z, "Floor")
for k = 1, 26 do
	local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(40, R - 15)
	local p = C + Vector3.new(math.cos(a) * r, FLOOR, math.sin(a) * r)
	if k % 2 == 0 then
		for c = 1, 3 do
			local h = rng:NextNumber(5, 14)
			Lib.Part(floor, {Name = "VoidCrystal", Size = Vector3.new(2, h, 2), CFrame = CFrame.new(p + Vector3.new(rng:NextNumber(-3, 3), h / 2 - 1, rng:NextNumber(-3, 3))) * CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), rng:NextNumber(0, 6), math.rad(rng:NextNumber(-25, 25))),
				Color = c == 1 and VOID2 or VOID, Material = Enum.Material.Neon, Transparency = 0.1, CastShadow = false, Light = c == 1 and {Color = VOID, Brightness = 1.5, Range = 16} or nil,
				Tags = {"Destructible"}, Attributes = {Health = 80, Debris = 4}})
		end
	else
		local h = rng:NextNumber(10, 26)
		Lib.Part(floor, {Name = "BrokenPillar", Size = Vector3.new(6, h, 6), CFrame = CFrame.new(p + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), rng:NextNumber(0, 6), 0),
			Color = Color3.fromRGB(60, 54, 74), Material = Enum.Material.Slate})
	end
end

-- Resource nodes: void essence + cosmic dust on the rim
local res = Lib.Folder(Z, "Resources")
for k = 1, 12 do
	local a = k / 12 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
	local r = R + rng:NextNumber(14, 36)
	local p = C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	local params = RaycastParams.new()
	local hit = workspace:Raycast(p + Vector3.new(0, 200, 0), Vector3.new(0, -300, 0), params)
	local y = hit and hit.Position.Y or 10
	local dust = k % 4 == 0
	local col = dust and Color3.fromRGB(250, 232, 255) or VOID
	local node = Lib.Part(res, {Name = dust and "CosmicDust" or "VoidEssence", Shape = Enum.PartType.Ball, Size = dust and Vector3.new(2.6, 2.6, 2.6) or Vector3.new(3.4, 4.4, 3.4),
		CFrame = CFrame.new(p.X, y + 2, p.Z), Color = col, Material = Enum.Material.Neon, Transparency = 0.15, Light = {Color = col, Brightness = 1.5, Range = 14},
		Tags = {"ResourceNode"}, Attributes = {Material = dust and "cosmic_dust" or "void_essence", Zone = "rift_crater"}})
	node.CanQuery = true
end

-- Shelters: two obsidian bunkers on the rim (safe from Void Storm / Meteor Shower)
local bunkers = Lib.Folder(Z, "Bunkers")
for k, a in ipairs({math.rad(200), math.rad(340)}) do
	local p = C + Vector3.new(math.cos(a) * (R + 50), 0, math.sin(a) * (R + 50))
	local params = RaycastParams.new()
	local hit = workspace:Raycast(p + Vector3.new(0, 200, 0), Vector3.new(0, -300, 0), params)
	local y = hit and hit.Position.Y or 10
	local cf = CFrame.lookAt(Vector3.new(p.X, y, p.Z), Vector3.new(C.X, y, C.Z))
	Lib.Part(bunkers, {Name = "BunkerRoof", Size = Vector3.new(24, 2, 20), CFrame = cf * CFrame.new(0, 13, 0), Color = OBSIDIAN, Material = Enum.Material.Basalt})
	for _, s in ipairs({-1, 1}) do
		Lib.Part(bunkers, {Name = "BunkerWall", Size = Vector3.new(2, 12, 20), CFrame = cf * CFrame.new(s * 11, 6, 0), Color = OBSIDIAN, Material = Enum.Material.Basalt})
	end
	Lib.Part(bunkers, {Name = "BunkerBack", Size = Vector3.new(24, 12, 2), CFrame = cf * CFrame.new(0, 6, 9), Color = OBSIDIAN, Material = Enum.Material.Basalt})
	Lib.Neon(bunkers, Vector3.new(24.2, 0.4, 0.4), cf * CFrame.new(0, 12, -10), CYAN, true)
	Lib.Marker("Shelter", cf * CFrame.new(0, 6, 0), Vector3.new(20, 12, 18), {Zone = "rift_crater"})
	Lib.Marker("ChestSpawn", cf * CFrame.new(0, 2, 5), nil, {Zone = "rift_crater", Tier = 3 + (k % 2)})
end

-- Enemy spawns on the rim and slopes (rift creatures, tiers rise toward the centre)
local spawned = 0
for k = 1, 24 do
	local a = k / 24 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
	local inner = k % 3 == 0
	local r = inner and rng:NextNumber(70, R - 25) or R + rng:NextNumber(20, 50)
	local p = C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	local params = RaycastParams.new()
	local hit = workspace:Raycast(p + Vector3.new(0, 200, 0), Vector3.new(0, -300, 0), params)
	local y = hit and hit.Position.Y or 0
	Lib.Marker("EnemySpawn", CFrame.new(p.X, y + 3, p.Z), nil, {Zone = "rift_crater", Tier = inner and 3 or (k % 2 == 0 and 2 or 1)})
	spawned += 1
end

-- Secret: a ledge inside the tear (reach it during Gravity Collapse)
Lib.Part(rift, {Name = "RiftLedge", Size = Vector3.new(10, 1, 10), CFrame = CFrame.new(C + Vector3.new(0, 70, 14)), Color = OBSIDIAN, Material = Enum.Material.Basalt})
Lib.Marker("SecretArea", CFrame.new(C + Vector3.new(0, 74, 14)), Vector3.new(12, 8, 12), {SecretId = "rift_ledge", Zone = "rift_crater"})
Lib.Marker("ChestSpawn", CFrame.new(C + Vector3.new(2, 72, 16)), nil, {Zone = "rift_crater", Tier = 4})

Lib.Marker("BossArena", CFrame.new(C.X, FLOOR + 4, C.Z), Vector3.new(8, 8, 8), {BossId = "void_sovereign", Radius = 150, Zone = "rift_crater"})
Lib.Marker("ZoneVolume", CFrame.new(C.X, 80, C.Z), Vector3.new((R + 60) * 2, 220, (R + 60) * 2), {Zone = "rift_crater"})
return ("Rift Crater built: %d spawns"):format(spawned)
