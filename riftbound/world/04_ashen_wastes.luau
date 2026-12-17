-- World build step 4: Ashen Wastes (dangerous wasteland) + Rift Colossus arena.
-- Center (720, 0, 180), radius 450: mesas, canyons, lava rivers, wrecks.
-- Arena at (900, 0, 520), radius 85. Re-runnable (replaces itself).
local Lib = require(game.ServerStorage.WorldBuildLib)
local T = workspace.Terrain
local Z = Lib.Zone("ashen_wastes")
local rng = Lib.Rng(404)

local C = Vector3.new(720, 0, 180)
local R = 450
local ARENA = Vector3.new(900, 0, 520)
local ARENA_R = 85
local FRACTURE = Vector3.new(420, 0, -260) -- keep the PvP ring clear

local LAVA = Color3.fromRGB(255, 96, 20)
local EMBER = Color3.fromRGB(251, 146, 60)
local ROCK = Color3.fromRGB(92, 64, 52)
local ROCK2 = Color3.fromRGB(120, 84, 62)
local RUST = Color3.fromRGB(120, 70, 40)
local STEEL = Color3.fromRGB(70, 70, 78)

local markers = workspace.World:FindFirstChild("Markers")
if markers then
	for _, m in ipairs(markers:GetDescendants()) do
		if m:IsA("BasePart") and m:GetAttribute("Zone") == "ashen_wastes" then m:Destroy() end
	end
end

-- Terrain: sand, a cracked-lava heart, scattered ash and basalt.
T:FillCylinder(CFrame.new(C.X, -1, C.Z), 2, R + 20, Enum.Material.Sand)
T:FillCylinder(CFrame.new(C.X, -1, C.Z), 2, 230, Enum.Material.CrackedLava)
for _ = 1, 30 do
	local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(0, R - 30)
	local p = C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	T:FillCylinder(CFrame.new(p.X, -0.9, p.Z), 2.2, rng:NextNumber(14, 40), rng:NextNumber() < 0.5 and Enum.Material.Basalt or Enum.Material.Salt)
end

local function flat(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end
local function ok(p: Vector3, pad: number?): boolean
	local pd = pad or 0
	return flat(p, C) < R - 15 - pd and flat(p, ARENA) > ARENA_R + 12 + pd and flat(p, FRACTURE) > 95 + pd and flat(p, Vector3.zero) > 140
end
local function randomPoint(minR: number, maxR: number): Vector3
	local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(minR, maxR)
	return C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
end
local function tierAt(p: Vector3): number
	local d = flat(p, C)
	if flat(p, ARENA) < 200 then return 4 end
	if d < 170 then return 3 elseif d < 310 then return 2 end
	return 1
end

-- Mesas: layered terrain rock towers with flat tops.
local mesas = {}
for _ = 1, 60 do
	if #mesas >= 16 then break end
	local p = randomPoint(120, R - 40)
	local fine = ok(p, 30)
	for _, q in ipairs(mesas) do
		if flat(p, q) < 90 then fine = false end
	end
	if fine then
		table.insert(mesas, p)
		local h = rng:NextNumber(40, 95)
		local r = rng:NextNumber(22, 42)
		for layer = 0, 3 do
			local lr = r * (1 - layer * 0.12)
			local lh = h / 4
			T:FillCylinder(CFrame.new(p.X, lh * layer + lh / 2, p.Z), lh, lr, layer % 2 == 0 and Enum.Material.Sandstone or Enum.Material.Rock)
		end
	end
end

-- Canyon walls: two long rock ridges forming a canyon toward the arena.
for i = 0, 9 do
	local t = i / 9
	local mid = C:Lerp(ARENA, 0.25 + t * 0.55)
	local dir = (ARENA - C).Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	for _, s in ipairs({-1, 1}) do
		local p = mid + side * s * rng:NextNumber(28, 36)
		T:FillBlock(CFrame.lookAt(p + Vector3.new(0, 18, 0), p + Vector3.new(0, 18, 0) + dir) * CFrame.Angles(0, 0, math.rad(s * 8)),
			Vector3.new(14, rng:NextNumber(30, 46), 42), Enum.Material.Rock)
	end
end

-- Lava rivers: glowing neon channels winding out of the core.
local lava = Lib.Folder(Z, "Lava")
for river = 1, 4 do
	local a = river / 4 * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
	local p = C + Vector3.new(math.cos(a) * 30, 0, math.sin(a) * 30)
	local heading = a
	for _ = 1, 16 do
		heading += rng:NextNumber(-0.35, 0.35)
		local step = Vector3.new(math.cos(heading), 0, math.sin(heading)) * 20
		local q = p + step
		if not ok(q) then break end
		local mid = (p + q) / 2
		T:FillBlock(CFrame.lookAt(mid + Vector3.new(0, -1.5, 0), mid + Vector3.new(0, -1.5, 0) + step), Vector3.new(12, 3, 22), Enum.Material.Air)
		Lib.Part(lava, {Name = "LavaFlow", Size = Vector3.new(10, 0.6, 22), CFrame = CFrame.lookAt(mid + Vector3.new(0, -1.6, 0), mid + Vector3.new(0, -1.6, 0) + step),
			Color = LAVA, Material = Enum.Material.Neon, CastShadow = false, Light = {Color = LAVA, Brightness = 1.4, Range = 20}})
		Lib.Part(lava, {Name = "LavaCrust", Size = Vector3.new(12.5, 0.4, 22), CFrame = CFrame.lookAt(mid + Vector3.new(0, -2.2, 0), mid + Vector3.new(0, -2.2, 0) + step),
			Color = Color3.fromRGB(30, 20, 18), Material = Enum.Material.Basalt})
		p = q
	end
end

-- Spires and smoking vents
local rocks = Lib.Folder(Z, "Rocks")
for _ = 1, 70 do
	local p = randomPoint(40, R - 20)
	if ok(p) then
		local h = rng:NextNumber(6, 22)
		Lib.Part(rocks, {Name = "Spire", Class = "WedgePart", Size = Vector3.new(rng:NextNumber(4, 9), h, rng:NextNumber(4, 9)),
			CFrame = CFrame.new(p + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color = rng:NextNumber() < 0.5 and ROCK or ROCK2, Material = Enum.Material.Rock})
	end
end
for _ = 1, 14 do
	local p = randomPoint(30, 260)
	if ok(p) then
		local vent = Lib.Part(rocks, {Name = "Vent", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.5, 6, 6), CFrame = CFrame.new(p + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(40, 28, 24), Material = Enum.Material.Basalt})
		Lib.Neon(rocks, Vector3.new(0.2, 4, 4), CFrame.new(p + Vector3.new(0, 2.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), EMBER, true).Shape = Enum.PartType.Cylinder
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(60, 50, 50); smoke.Opacity = 0.15; smoke.RiseVelocity = 6; smoke.Size = 6
		smoke.Parent = vent
	end
end

-- Wrecks: crashed hover-freighters and buggies (Shelter volumes inside the big hulls).
local wrecks = Lib.Folder(Z, "Wrecks")
local function freighter(at: CFrame, idx: number)
	local m = Lib.Model(wrecks, "Freighter" .. idx)
	local hull = at * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-8, 8)))
	Lib.Part(m, {Name = "Keel", Size = Vector3.new(26, 2, 64), CFrame = hull * CFrame.new(0, 1, 0), Color = RUST, Material = Enum.Material.CorrodedMetal})
	for _, s in ipairs({-1, 1}) do
		Lib.Part(m, {Name = "Side", Size = Vector3.new(2, 18, 64), CFrame = hull * CFrame.new(s * 12, 10, 0), Color = STEEL, Material = Enum.Material.CorrodedMetal})
	end
	Lib.Part(m, {Name = "Roof", Size = Vector3.new(26, 2, 44), CFrame = hull * CFrame.new(0, 20, 10) * CFrame.Angles(math.rad(-4), 0, 0), Color = STEEL, Material = Enum.Material.DiamondPlate})
	Lib.Part(m, {Name = "Nose", Class = "WedgePart", Size = Vector3.new(26, 18, 16), CFrame = hull * CFrame.new(0, 10, -40) * CFrame.Angles(0, math.pi, 0), Color = RUST, Material = Enum.Material.CorrodedMetal})
	Lib.Part(m, {Name = "Engine", Shape = Enum.PartType.Cylinder, Size = Vector3.new(10, 9, 9), CFrame = hull * CFrame.new(0, 10, 36) * CFrame.Angles(0, math.rad(90), 0), Color = STEEL, Material = Enum.Material.Metal})
	Lib.Neon(m, Vector3.new(0.3, 6, 6), hull * CFrame.new(0, 10, 41) * CFrame.Angles(0, math.rad(90), 0), EMBER, true).Shape = Enum.PartType.Cylinder
	for i = 1, 6 do
		Lib.Part(m, {Name = "Scrap", Size = Vector3.new(rng:NextNumber(2, 6), rng:NextNumber(0.5, 2), rng:NextNumber(2, 6)),
			CFrame = hull * CFrame.new(rng:NextNumber(-30, 30), 0.6, rng:NextNumber(-40, 40)) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), rng:NextNumber(0, 1)),
			Color = i % 2 == 0 and RUST or STEEL, Material = Enum.Material.CorrodedMetal, Tags = {"Destructible"}, Attributes = {Health = 50, Debris = 3}})
	end
	Lib.Marker("Shelter", hull * CFrame.new(0, 10, 4), Vector3.new(22, 18, 48), {Zone = "ashen_wastes"})
	Lib.Marker("ChestSpawn", hull * CFrame.new(0, 3, 14), nil, {Zone = "ashen_wastes", Tier = 2 + (idx % 2)})
end
local fi = 0
for _ = 1, 40 do
	if fi >= 5 then break end
	local p = randomPoint(160, R - 60)
	if ok(p, 40) then
		fi += 1
		freighter(CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), fi)
	end
end
for i = 1, 12 do
	local p = randomPoint(60, R - 30)
	if ok(p) then
		local m = Lib.Model(wrecks, "Buggy")
		local cf = CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-25, 25)))
		Lib.Part(m, {Name = "Body", Size = Vector3.new(7, 3, 12), CFrame = cf * CFrame.new(0, 2.5, 0), Color = i % 2 == 0 and RUST or Color3.fromRGB(150, 110, 60), Material = Enum.Material.CorrodedMetal,
			Tags = {"Destructible"}, Attributes = {Health = 90, Debris = 6}})
		for _, w in ipairs({{-4, -4}, {4, -4}, {-4, 4}, {4, 4}}) do
			Lib.Part(m, {Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 3.4, 3.4), CFrame = cf * CFrame.new(w[1], 1.6, w[2]), Color = Color3.fromRGB(25, 25, 28), Material = Enum.Material.Rubber})
		end
	end
end

-- Resource nodes: ember cores in the lava field, scrap piles at the wrecks.
local res = Lib.Folder(Z, "Resources")
for i = 1, 24 do
	local ember = i % 2 == 0
	local p = ember and randomPoint(30, 230) or randomPoint(150, R - 30)
	if ok(p) then
		local col = ember and EMBER or Color3.fromRGB(150, 150, 160)
		local node = Lib.Part(res, {Name = ember and "EmberCore" or "ScrapPile", Shape = ember and Enum.PartType.Ball or Enum.PartType.Block,
			Size = ember and Vector3.new(3.2, 3.2, 3.2) or Vector3.new(5, 2.4, 4), CFrame = CFrame.new(p + Vector3.new(0, ember and 1.8 or 1.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
			Color = col, Material = ember and Enum.Material.Neon or Enum.Material.CorrodedMetal, Light = ember and {Color = col, Brightness = 1.4, Range = 14} or nil,
			Tags = {"ResourceNode"}, Attributes = {Material = ember and "ember_core" or "scrap", Zone = "ashen_wastes"}})
		node.CanQuery = true
	end
end

-- Enemy spawns + chests
local spawned = 0
for _ = 1, 160 do
	if spawned >= 38 then break end
	local p = randomPoint(40, R - 25)
	if ok(p, 8) then
		Lib.Marker("EnemySpawn", CFrame.new(p + Vector3.new(0, 3, 0)), nil, {Zone = "ashen_wastes", Tier = tierAt(p)})
		spawned += 1
	end
end
for _ = 1, 8 do
	local p = randomPoint(50, R - 30)
	if ok(p) then
		Lib.Marker("ChestSpawn", CFrame.new(p + Vector3.new(0, 2, 0)), nil, {Zone = "ashen_wastes", Tier = math.min(4, tierAt(p))})
	end
end

-- Secret: a sealed vault on top of the tallest mesa (reach it with Void Dash / Gravity Collapse).
if #mesas > 0 then
	local top = mesas[1]
	local h = 0
	local params = RaycastParams.new()
	local hit = workspace:Raycast(top + Vector3.new(0, 400, 0), Vector3.new(0, -500, 0), params)
	if hit then h = hit.Position.Y end
	local vault = Lib.Model(Z, "SkyVault")
	Lib.Part(vault, {Name = "VaultBase", Size = Vector3.new(10, 1, 10), CFrame = CFrame.new(top.X, h + 0.5, top.Z), Color = STEEL, Material = Enum.Material.DiamondPlate})
	Lib.Neon(vault, Vector3.new(10.2, 0.3, 10.2), CFrame.new(top.X, h + 1.1, top.Z), EMBER, true)
	Lib.Marker("SecretArea", CFrame.new(top.X, h + 4, top.Z), Vector3.new(12, 8, 12), {SecretId = "mesa_vault", Zone = "ashen_wastes"})
	Lib.Marker("ChestSpawn", CFrame.new(top.X + 2, h + 2, top.Z + 2), nil, {Zone = "ashen_wastes", Tier = 4})
end

-- === Rift Colossus arena: a basalt crater ringed by obsidian pillars ===
local arena = Lib.Folder(Z, "ColossusArena")
T:FillCylinder(CFrame.new(ARENA.X, -0.9, ARENA.Z), 2.2, ARENA_R + 6, Enum.Material.Basalt)
for ring = 0, 2 do
	T:FillCylinder(CFrame.new(ARENA.X, 2 + ring * 3, ARENA.Z), 3, ARENA_R + 26 - ring * 6, Enum.Material.Rock)
end
T:FillCylinder(CFrame.new(ARENA.X, 6, ARENA.Z), 14, ARENA_R + 4, Enum.Material.Air)
-- entrance cut toward the canyon
local entDir = (C - ARENA).Unit
T:FillBlock(CFrame.lookAt(ARENA + entDir * (ARENA_R + 16) + Vector3.new(0, 6, 0), ARENA + Vector3.new(0, 6, 0)), Vector3.new(26, 14, 40), Enum.Material.Air)
for i = 0, 11 do
	local a = i / 12 * math.pi * 2
	local p = ARENA + Vector3.new(math.cos(a) * (ARENA_R - 6), 0, math.sin(a) * (ARENA_R - 6))
	if (p - ARENA).Unit:Dot(entDir) < 0.9 then
		local h = rng:NextNumber(26, 44)
		Lib.Part(arena, {Name = "ObsidianPillar", Size = Vector3.new(6, h, 6), CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, a, math.rad(rng:NextNumber(-6, 6))),
			Color = Color3.fromRGB(24, 18, 26), Material = Enum.Material.Glass, Reflectance = 0.1})
		Lib.Neon(arena, Vector3.new(6.2, 1, 6.2), CFrame.new(p + Vector3.new(0, h * 0.7, 0)) * CFrame.Angles(0, a, 0), LAVA, i % 3 == 0)
	end
end
Lib.Part(arena, {Name = "MagmaSeal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 30, 30), CFrame = CFrame.new(ARENA + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
	Color = LAVA, Material = Enum.Material.Neon, Transparency = 0.4, CanCollide = false, Light = {Color = LAVA, Brightness = 2.5, Range = 50}})
Lib.Marker("BossArena", CFrame.new(ARENA + Vector3.new(0, 4, 0)), Vector3.new(8, 8, 8), {BossId = "rift_colossus", Radius = ARENA_R, Zone = "ashen_wastes"})

Lib.Marker("ZoneVolume", CFrame.new(C.X, 100, C.Z), Vector3.new(R * 2, 300, R * 2), {Zone = "ashen_wastes"})
return ("Ashen Wastes built: %d mesas, %d freighters, %d spawns"):format(#mesas, fi, spawned)
