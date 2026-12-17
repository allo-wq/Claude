-- World build step 3: Whisperwood (corrupted forest) + Hollow Matriarch arena.
-- Center (-700, 0, 150), radius 420. Arena at (-930, 0, 380), radius 75.
-- Run in Studio edit mode after ServerStorage.WorldBuildLib exists. Re-runnable (replaces itself).
local Lib = require(game.ServerStorage.WorldBuildLib)
local T = workspace.Terrain
local Z = Lib.Zone("whisperwood")
local rng = Lib.Rng(303)

local C = Vector3.new(-700, 0, 150)
local R = 420
local ARENA = Vector3.new(-930, 0, 380)
local ARENA_R = 75

local BARK = Color3.fromRGB(46, 36, 44)
local BARK2 = Color3.fromRGB(60, 44, 58)
local LEAF = Color3.fromRGB(52, 30, 78)
local LEAF2 = Color3.fromRGB(34, 58, 52)
local GLOW = Color3.fromRGB(168, 85, 247)
local SPORE = Color3.fromRGB(74, 222, 128)
local MOSS = Color3.fromRGB(40, 60, 44)

-- Clear the previous markers that belong to this zone.
local markers = workspace.World:FindFirstChild("Markers")
if markers then
	for _, m in ipairs(markers:GetDescendants()) do
		if m:IsA("BasePart") and m:GetAttribute("Zone") == "whisperwood" then m:Destroy() end
	end
end

-- Terrain: grassy floor, darker mud patches, a few ponds.
T:FillCylinder(CFrame.new(C.X, -1, C.Z), 2, R + 20, Enum.Material.LeafyGrass)
for _ = 1, 26 do
	local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, R - 40)
	local p = C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	T:FillCylinder(CFrame.new(p.X, -0.9, p.Z), 2.2, rng:NextNumber(12, 34), rng:NextNumber() < 0.5 and Enum.Material.Mud or Enum.Material.Ground)
end

local function inRange(p: Vector3, minFromArena: number?): boolean
	local d = Vector3.new(p.X - C.X, 0, p.Z - C.Z).Magnitude
	if d > R - 10 then return false end
	if (Vector3.new(p.X, 0, p.Z) - Vector3.new(ARENA.X, 0, ARENA.Z)).Magnitude < (minFromArena or ARENA_R + 8) then return false end
	-- keep a clear path corridor toward Haven (east edge)
	return true
end

local function randomPoint(minR: number, maxR: number): Vector3
	local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(minR, maxR)
	return C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
end

-- Tier by distance from Haven: the east edge is easiest, the far west / arena side hardest.
local function tierAt(p: Vector3): number
	local d = Vector3.new(p.X, 0, p.Z).Magnitude
	if d < 420 then return 1 elseif d < 640 then return 2 elseif d < 860 then return 3 end
	return 4
end

-- Ponds (glowing water)
local ponds = Lib.Folder(Z, "Ponds")
for _ = 1, 6 do
	local p = randomPoint(60, R - 60)
	if inRange(p) then
		local r = rng:NextNumber(14, 26)
		T:FillCylinder(CFrame.new(p.X, -1.5, p.Z), 3, r, Enum.Material.Water)
		Lib.Part(ponds, {Name = "PondGlow", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, r * 1.6, r * 1.6), CFrame = CFrame.new(p.X, -0.6, p.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = SPORE, Material = Enum.Material.Neon, Transparency = 0.82, CanCollide = false, CastShadow = false, Light = {Color = SPORE, Brightness = 1.2, Range = 24}})
	end
end

-- Trees
local trees = Lib.Folder(Z, "Trees")
local function tree(base: Vector3, scale: number, corrupted: boolean)
	local m = Lib.Model(trees, corrupted and "CorruptedTree" or "Tree")
	local h = 26 * scale
	local tw = 3.2 * scale
	local lean = CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-6, 6)))
	local cf = CFrame.new(base) * lean
	Lib.Part(m, {Name = "Trunk", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, tw, tw), CFrame = cf * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = corrupted and BARK2 or BARK, Material = Enum.Material.Wood})
	-- roots
	for i = 1, 4 do
		local a = i * math.pi / 2 + rng:NextNumber(-0.3, 0.3)
		Lib.Part(m, {Name = "Root", Size = Vector3.new(tw * 0.5, tw * 0.45, tw * 2.2), CFrame = cf * CFrame.Angles(0, a, 0) * CFrame.new(0, tw * 0.15, -tw * 1.1) * CFrame.Angles(math.rad(18), 0, 0),
			Color = BARK, Material = Enum.Material.Wood})
	end
	-- branches + canopy
	local top = cf * CFrame.new(0, h, 0)
	local leaf = corrupted and LEAF or LEAF2
	Lib.Part(m, {Name = "Canopy", Shape = Enum.PartType.Ball, Size = Vector3.new(16, 12, 16) * scale, CFrame = top, Color = leaf, Material = Enum.Material.Grass})
	for i = 1, 3 do
		local a = i * 2.1 + rng:NextNumber(-0.4, 0.4)
		local off = CFrame.Angles(0, a, 0) * CFrame.new(0, rng:NextNumber(-4, 0) * scale, -6 * scale)
		Lib.Part(m, {Name = "Branch", Size = Vector3.new(1.2, 1.2, 8) * scale, CFrame = top * CFrame.Angles(0, a, 0) * CFrame.new(0, -5 * scale, -3.5 * scale) * CFrame.Angles(math.rad(25), 0, 0),
			Color = BARK, Material = Enum.Material.Wood})
		Lib.Part(m, {Name = "Canopy", Shape = Enum.PartType.Ball, Size = Vector3.new(11, 8, 11) * scale, CFrame = top * off, Color = leaf:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.25)), Material = Enum.Material.Grass})
	end
	if corrupted then
		-- glowing veins and hanging spore lights
		Lib.Neon(m, Vector3.new(0.35, h * 0.7, 0.35), cf * CFrame.new(tw * 0.48, h * 0.4, 0), GLOW, false)
		Lib.Part(m, {Name = "SporeLamp", Shape = Enum.PartType.Ball, Size = Vector3.new(1.4, 1.4, 1.4), CFrame = top * CFrame.new(3 * scale, -7 * scale, 2 * scale),
			Color = GLOW, Material = Enum.Material.Neon, CanCollide = false, CastShadow = false, Light = {Color = GLOW, Brightness = 1.6, Range = 18}, Tags = {"NeonFlicker"}})
	end
end

local placed = {}
local function farFromOthers(p: Vector3, minD: number): boolean
	for _, q in ipairs(placed) do
		if (q - p).Magnitude < minD then return false end
	end
	return true
end

local treeCount = 0
for _ = 1, 260 do
	if treeCount >= 150 then break end
	local p = randomPoint(10, R - 15)
	if inRange(p) and farFromOthers(p, 22) then
		table.insert(placed, p)
		tree(p, rng:NextNumber(0.8, 1.5), rng:NextNumber() < 0.45)
		treeCount += 1
	end
end

-- Giant mushrooms, bushes, fallen logs
local flora = Lib.Folder(Z, "Flora")
for _ = 1, 50 do
	local p = randomPoint(10, R - 15)
	if inRange(p) and farFromOthers(p, 10) then
		local s = rng:NextNumber(0.8, 2.2)
		local m = Lib.Model(flora, "Mushroom")
		Lib.Part(m, {Name = "Stem", Shape = Enum.PartType.Cylinder, Size = Vector3.new(5 * s, 1.4 * s, 1.4 * s), CFrame = CFrame.new(p + Vector3.new(0, 2.5 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(220, 210, 230), Material = Enum.Material.SmoothPlastic})
		Lib.Part(m, {Name = "Cap", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 2.4, 6) * s, CFrame = CFrame.new(p + Vector3.new(0, 5 * s, 0)),
			Color = rng:NextNumber() < 0.5 and GLOW or SPORE, Material = Enum.Material.Neon, Transparency = 0.15, CastShadow = false, Light = {Brightness = 1, Range = 10 * s}})
	end
end
for _ = 1, 40 do
	local p = randomPoint(10, R - 15)
	if inRange(p) then
		local s = rng:NextNumber(3, 6)
		Lib.Part(flora, {Name = "Bush", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 1.4, s, s * 1.4), CFrame = CFrame.new(p + Vector3.new(0, s * 0.3, 0)),
			Color = rng:NextNumber() < 0.5 and LEAF or MOSS, Material = Enum.Material.Grass, CanCollide = false})
	end
end
for _ = 1, 16 do
	local p = randomPoint(30, R - 30)
	if inRange(p) and farFromOthers(p, 14) then
		local len = rng:NextNumber(18, 30)
		Lib.Part(flora, {Name = "FallenLog", Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, 3.2, 3.2),
			CFrame = CFrame.new(p + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color = BARK, Material = Enum.Material.Wood,
			Tags = {"Destructible"}, Attributes = {Health = 120, Debris = 5}})
	end
end

-- Ancient shrine ruins (Shelter volumes during storms / meteors)
local ruins = Lib.Folder(Z, "Ruins")
local STONE = Color3.fromRGB(90, 86, 100)
local function shrine(center: Vector3, idx: number)
	local m = Lib.Model(ruins, "Shrine" .. idx)
	Lib.Part(m, {Name = "Floor", Size = Vector3.new(30, 1, 30), CFrame = CFrame.new(center + Vector3.new(0, 0.5, 0)), Color = STONE, Material = Enum.Material.Cobblestone})
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			local h = rng:NextNumber() < 0.3 and rng:NextNumber(6, 10) or 16
			Lib.Part(m, {Name = "Pillar", Size = Vector3.new(3, h, 3), CFrame = CFrame.new(center + Vector3.new(sx * 12, h / 2 + 1, sz * 12)), Color = STONE, Material = Enum.Material.Slate})
		end
	end
	Lib.Part(m, {Name = "Roof", Size = Vector3.new(30, 2, 30), CFrame = CFrame.new(center + Vector3.new(0, 18, 0)), Color = STONE:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Slate})
	Lib.Part(m, {Name = "Moss", Size = Vector3.new(30.4, 0.4, 30.4), CFrame = CFrame.new(center + Vector3.new(0, 19.1, 0)), Color = MOSS, Material = Enum.Material.Grass, CanCollide = false})
	Lib.Part(m, {Name = "Rune", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 9, 9), CFrame = CFrame.new(center + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = GLOW, Material = Enum.Material.Neon, CanCollide = false, Light = {Color = GLOW, Brightness = 1.5, Range = 20}})
	Lib.Marker("Shelter", CFrame.new(center + Vector3.new(0, 9, 0)), Vector3.new(26, 17, 26), {Zone = "whisperwood"})
end
local shrineSpots = {C + Vector3.new(220, 0, -60), C + Vector3.new(-40, 0, 210), C + Vector3.new(60, 0, -250), C + Vector3.new(-250, 0, -90)}
for i, p in ipairs(shrineSpots) do shrine(p, i) end

-- Resource nodes: bio spore pods + rift crystals
local res = Lib.Folder(Z, "Resources")
for i = 1, 22 do
	local p = randomPoint(25, R - 25)
	if inRange(p) then
		local spore = i % 3 ~= 0
		local mat = spore and "bio_spore" or "rift_crystal"
		local col = spore and SPORE or GLOW
		local node = Lib.Part(res, {Name = spore and "SporePod" or "RiftCrystal", Shape = spore and Enum.PartType.Ball or Enum.PartType.Block,
			Size = spore and Vector3.new(3.4, 4, 3.4) or Vector3.new(2.2, 5, 2.2),
			CFrame = CFrame.new(p + Vector3.new(0, 2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-15, 15)), rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-15, 15))),
			Color = col, Material = spore and Enum.Material.Neon or Enum.Material.Glass, Transparency = spore and 0.1 or 0.2,
			Light = {Color = col, Brightness = 1.2, Range = 12}, Tags = {"ResourceNode"}, Attributes = {Material = mat, Zone = "whisperwood"}})
		node.CanQuery = true
	end
end

-- Enemy spawns + chests
local spawned = 0
for _ = 1, 120 do
	if spawned >= 34 then break end
	local p = randomPoint(30, R - 20)
	if inRange(p, ARENA_R + 25) then
		Lib.Marker("EnemySpawn", CFrame.new(p + Vector3.new(0, 3, 0)), nil, {Zone = "whisperwood", Tier = tierAt(p)})
		spawned += 1
	end
end
for _ = 1, 9 do
	local p = randomPoint(40, R - 30)
	if inRange(p) then
		Lib.Marker("ChestSpawn", CFrame.new(p + Vector3.new(0, 2, 0)), nil, {Zone = "whisperwood", Tier = math.min(4, tierAt(p) + (rng:NextNumber() < 0.2 and 1 or 0))})
	end
end

-- Secret: the Heartwood, a hollow giant tree on the north rim.
local hw = C + Vector3.new(-120, 0, -330)
local heart = Lib.Model(Z, "Heartwood")
for i = 0, 9 do
	local a = i / 10 * math.pi * 2
	Lib.Part(heart, {Name = "Bark", Size = Vector3.new(7, 60, 3), CFrame = CFrame.new(hw) * CFrame.Angles(0, a, 0) * CFrame.new(0, 30, -11),
		Color = BARK2, Material = Enum.Material.Wood})
end
Lib.Part(heart, {Name = "Crown", Shape = Enum.PartType.Ball, Size = Vector3.new(60, 34, 60), CFrame = CFrame.new(hw + Vector3.new(0, 66, 0)), Color = LEAF, Material = Enum.Material.Grass})
Lib.Part(heart, {Name = "HeartCore", Shape = Enum.PartType.Ball, Size = Vector3.new(4, 4, 4), CFrame = CFrame.new(hw + Vector3.new(0, 6, 0)), Color = SPORE, Material = Enum.Material.Neon,
	CanCollide = false, Light = {Color = SPORE, Brightness = 3, Range = 30}})
-- doorway: remove one bark plank so players can walk in
local planks = heart:GetChildren()
for _, pl in ipairs(planks) do
	if pl.Name == "Bark" and (pl.Position - (hw + Vector3.new(0, 30, 11))).Magnitude < 4 then pl:Destroy() end
end
Lib.Marker("SecretArea", CFrame.new(hw + Vector3.new(0, 4, 0)), Vector3.new(12, 8, 12), {SecretId = "heartwood", Zone = "whisperwood"})
Lib.Marker("ChestSpawn", CFrame.new(hw + Vector3.new(3, 2, -3)), nil, {Zone = "whisperwood", Tier = 3})

-- === Hollow Matriarch arena: thorn-walled clearing ===
local arena = Lib.Folder(Z, "MatriarchArena")
T:FillCylinder(CFrame.new(ARENA.X, -0.9, ARENA.Z), 2.2, ARENA_R, Enum.Material.Mud)
Lib.Part(arena, {Name = "RootCircle", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, ARENA_R * 2 - 6, ARENA_R * 2 - 6),
	CFrame = CFrame.new(ARENA.X, 0.05, ARENA.Z) * CFrame.Angles(0, 0, math.rad(90)), Color = GLOW, Material = Enum.Material.Neon, Transparency = 0.92, CanCollide = false, CastShadow = false})
for i = 0, 27 do
	local a = i / 28 * math.pi * 2
	local gap = (i == 3 or i == 4) -- entrance toward the forest centre
	if not gap then
		local h = rng:NextNumber(30, 52)
		local cf = CFrame.new(ARENA) * CFrame.Angles(0, a, 0) * CFrame.new(0, h / 2 - 2, -(ARENA_R + 4))
		Lib.Part(arena, {Name = "ThornWall", Size = Vector3.new(14, h, 6), CFrame = cf * CFrame.Angles(math.rad(rng:NextNumber(-10, 5)), 0, math.rad(rng:NextNumber(-8, 8))),
			Color = BARK2, Material = Enum.Material.Wood})
		Lib.Part(arena, {Name = "Thorn", Class = "WedgePart", Size = Vector3.new(2, 6, 5), CFrame = cf * CFrame.new(0, rng:NextNumber(-h / 3, h / 3), 4),
			Color = GLOW, Material = Enum.Material.Neon, CanCollide = false})
	end
end
-- the brood heart at the centre
Lib.Part(arena, {Name = "BroodHeart", Shape = Enum.PartType.Ball, Size = Vector3.new(10, 8, 10), CFrame = CFrame.new(ARENA + Vector3.new(-28, 3, -28)), Color = Color3.fromRGB(120, 30, 90),
	Material = Enum.Material.Neon, Transparency = 0.3, Light = {Color = Color3.fromRGB(236, 72, 153), Brightness = 2, Range = 40}})
for i = 1, 6 do
	local a = i / 6 * math.pi * 2
	Lib.Part(arena, {Name = "Pod", Shape = Enum.PartType.Ball, Size = Vector3.new(4, 5, 4), CFrame = CFrame.new(ARENA + Vector3.new(math.cos(a) * 52, 2.4, math.sin(a) * 52)),
		Color = SPORE, Material = Enum.Material.Neon, Transparency = 0.25, Tags = {"Destructible"}, Attributes = {Health = 40, Debris = 3}})
end
Lib.Marker("BossArena", CFrame.new(ARENA + Vector3.new(0, 4, 0)), Vector3.new(8, 8, 8), {BossId = "hollow_matriarch", Radius = ARENA_R, Zone = "whisperwood"})

-- Path markers from Haven: glowing stones along the road west.
local path = Lib.Folder(Z, "Path")
for i = 0, 14 do
	local t = i / 14
	local p = Vector3.new(-110, 0, 20):Lerp(C + Vector3.new(R - 20, 0, -10), t)
	Lib.Part(path, {Name = "WayStone", Size = Vector3.new(1.2, 3, 1.2), CFrame = CFrame.new(p + Vector3.new(0, 1.5, 9)), Color = STONE, Material = Enum.Material.Slate})
	Lib.Neon(path, Vector3.new(0.5, 0.5, 0.5), CFrame.new(p + Vector3.new(0, 3.3, 9)), GLOW, i % 3 == 0)
end

Lib.Marker("ZoneVolume", CFrame.new(C.X, 100, C.Z), Vector3.new(R * 2, 300, R * 2), {Zone = "whisperwood"})
return ("Whisperwood built: %d trees, %d spawns"):format(treeCount, spawned)
