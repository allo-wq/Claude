-- World build step 5b: Helix Labs ROOMS (props, lights, markers). Run right after 05a.
-- Adds into workspace.World.Zones.helix_labs without clearing the shell.
local Lib = require(game.ServerStorage.WorldBuildLib)
local zones = workspace.World:WaitForChild("Zones")
local Z = zones:WaitForChild("helix_labs")
local old = Z:FindFirstChild("Rooms")
if old then old:Destroy() end
local rooms = Lib.Folder(Z, "Rooms")
local rng = Lib.Rng(506)

local FLOOR_Y = -140
local CEIL_Y = -108
local CX, CZ = 250, -700
local CELL = 64
local N = 5
local X0 = CX - CELL * N / 2
local Z0 = CZ - CELL * N / 2
local ARENA = Vector3.new(330, FLOOR_Y, -820)
local ARENA_R = 55

local TRIM = Color3.fromRGB(34, 211, 238)
local TOXIC = Color3.fromRGB(132, 204, 22)
local ALERT = Color3.fromRGB(244, 63, 94)
local STEEL = Color3.fromRGB(90, 96, 110)
local DESK = Color3.fromRGB(220, 224, 232)

local function inArena(p: Vector3, pad: number): boolean
	return Vector3.new(p.X - ARENA.X, 0, p.Z - ARENA.Z).Magnitude < ARENA_R + pad
end

local THEMES = {"Specimen", "Server", "Office", "Reactor", "Storage"}

local function tank(parent: Instance, at: Vector3, color: Color3)
	local m = Lib.Model(parent, "SpecimenTank")
	Lib.Part(m, {Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 8, 8), CFrame = CFrame.new(at + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = STEEL, Material = Enum.Material.Metal})
	Lib.Part(m, {Name = "Glass", Shape = Enum.PartType.Cylinder, Size = Vector3.new(12, 7, 7), CFrame = CFrame.new(at + Vector3.new(0, 8, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color, Material = Enum.Material.Glass, Transparency = 0.55, Tags = {"Destructible"}, Attributes = {Health = 70, Debris = 6}})
	Lib.Part(m, {Name = "Fluid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(10, 6.4, 6.4), CFrame = CFrame.new(at + Vector3.new(0, 7.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color, Material = Enum.Material.Neon, Transparency = 0.7, CanCollide = false, CastShadow = false, Light = {Color = color, Brightness = 1.2, Range = 14}})
	Lib.Part(m, {Name = "Specimen", Shape = Enum.PartType.Ball, Size = Vector3.new(2.4, 3.2, 2.4), CFrame = CFrame.new(at + Vector3.new(0, 7.5, 0)), Color = Color3.fromRGB(70, 40, 60), Material = Enum.Material.SmoothPlastic, CanCollide = false})
	Lib.Part(m, {Name = "Cap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 8, 8), CFrame = CFrame.new(at + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = STEEL, Material = Enum.Material.Metal})
end

local function serverRack(parent: Instance, cf: CFrame)
	Lib.Part(parent, {Name = "Rack", Size = Vector3.new(4, 12, 3), CFrame = cf * CFrame.new(0, 6, 0), Color = Color3.fromRGB(28, 30, 38), Material = Enum.Material.Metal})
	for k = 0, 4 do
		Lib.Neon(parent, Vector3.new(3, 0.25, 0.1), cf * CFrame.new(0, 2 + k * 2, -1.55), (k % 2 == 0) and TRIM or Color3.fromRGB(34, 197, 94), false)
	end
end

local function desk(parent: Instance, cf: CFrame)
	Lib.Part(parent, {Name = "Desk", Size = Vector3.new(8, 0.6, 4), CFrame = cf * CFrame.new(0, 3, 0), Color = DESK, Material = Enum.Material.SmoothPlastic})
	for _, s in ipairs({-3.6, 3.6}) do
		Lib.Part(parent, {Name = "Leg", Size = Vector3.new(0.4, 3, 3.6), CFrame = cf * CFrame.new(s, 1.5, 0), Color = STEEL, Material = Enum.Material.Metal})
	end
	local screen = Lib.Part(parent, {Name = "Monitor", Size = Vector3.new(3.2, 2, 0.3), CFrame = cf * CFrame.new(0, 4.4, 1.2) * CFrame.Angles(math.rad(-8), 0, 0),
		Color = TRIM, Material = Enum.Material.Neon, Transparency = 0.2, Tags = {"Destructible", "NeonFlicker"}, Attributes = {Health = 15, Debris = 2}})
	screen.CastShadow = false
end

local function crate(parent: Instance, cf: CFrame)
	local s = rng:NextNumber(3, 5)
	Lib.Part(parent, {Name = "Crate", Size = Vector3.new(s, s, s), CFrame = cf * CFrame.new(0, s / 2, 0), Color = Color3.fromRGB(70, 74, 60), Material = Enum.Material.DiamondPlate,
		Tags = {"Destructible"}, Attributes = {Health = 45, Debris = 4}})
end

local spawned, chests = 0, 0
for i = 0, N - 1 do
	for j = 0, N - 1 do
		local c = Vector3.new(X0 + (i + 0.5) * CELL, FLOOR_Y, Z0 + (j + 0.5) * CELL)
		if inArena(c, 20) then continue end
		local room = Lib.Folder(rooms, ("Room_%d_%d"):format(i, j))
		local isHub = (i == 2 and j == 2)
		local theme = isHub and "Hub" or THEMES[rng:NextInteger(1, #THEMES)]
		-- ceiling light panels
		for _, o in ipairs({{-14, -14}, {14, -14}, {-14, 14}, {14, 14}}) do
			Lib.Part(room, {Name = "CeilingLight", Size = Vector3.new(10, 0.4, 3), CFrame = CFrame.new(c + Vector3.new(o[1], CEIL_Y - FLOOR_Y - 0.3, o[2])),
				Color = Color3.fromRGB(220, 240, 255), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false,
				Light = {Class = "SpotLight", Color = Color3.fromRGB(200, 230, 255), Brightness = 2.2, Range = 34, Face = Enum.NormalId.Bottom, Angle = 110}, Tags = {"NeonFlicker"}})
		end
		-- floor hazard stripe ring
		Lib.Part(room, {Name = "FloorStripe", Size = Vector3.new(CELL - 10, 0.08, 1), CFrame = CFrame.new(c + Vector3.new(0, 0.04, -(CELL / 2 - 6))), Color = Color3.fromRGB(250, 204, 21), Material = Enum.Material.SmoothPlastic, CanCollide = false})

		if theme == "Hub" then
			-- arrival elevator from the surface + exit lift
			Lib.Part(room, {Name = "LiftPad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 16, 16), CFrame = CFrame.new(c + Vector3.new(0, 0.3, 24)) * CFrame.Angles(0, 0, math.rad(90)), Color = STEEL, Material = Enum.Material.DiamondPlate})
			Lib.Neon(room, Vector3.new(0.3, 16.6, 16.6), CFrame.new(c + Vector3.new(0, 0.35, 24)) * CFrame.Angles(0, 0, math.rad(90)), TRIM, true).Shape = Enum.PartType.Cylinder
			Lib.Part(room, {Name = "ExitLift", Size = Vector3.new(14, 16, 2), CFrame = CFrame.new(c + Vector3.new(0, 8, -12)), Color = TRIM, Material = Enum.Material.Neon, Transparency = 0.35, CanCollide = false,
				Light = {Color = TRIM, Brightness = 3, Range = 24}})
			local sign = Lib.Part(room, {Name = "ExitSign", Size = Vector3.new(14, 3, 0.5), CFrame = CFrame.new(c + Vector3.new(0, 18, -12)), Color = Color3.fromRGB(15, 15, 22), Material = Enum.Material.Metal})
			local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Back; sg.LightInfluence = 0; sg.PixelsPerStud = 40; sg.Parent = sign
			local tl = Instance.new("TextLabel"); tl.Size = UDim2.fromScale(1, 1); tl.BackgroundTransparency = 1; tl.Text = "▲ SURFACE"; tl.TextScaled = true
			tl.Font = Enum.Font.GothamBlack; tl.TextColor3 = TRIM; tl.Parent = sg
			local up = Lib.Marker("LabEntrance", CFrame.new(c + Vector3.new(0, 4, -10)), Vector3.new(10, 8, 4), {Destination = "neon_city", Direction = "Up", Zone = "helix_labs", Exit = Vector3.new(250, 4, -462)})
			up.CanTouch = true
			for k = 1, 4 do
				desk(room, CFrame.new(c + Vector3.new(-20 + (k - 1) * 13, 0, 8)) * CFrame.Angles(0, math.pi, 0))
			end
		elseif theme == "Specimen" then
			for k = 0, 5 do
				local a = k / 6 * math.pi * 2
				tank(room, c + Vector3.new(math.cos(a) * 18, 0, math.sin(a) * 18), k % 2 == 0 and TOXIC or Color3.fromRGB(139, 92, 246))
			end
			Lib.Part(room, {Name = "Spill", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 10, 10), CFrame = CFrame.new(c + Vector3.new(rng:NextNumber(-8, 8), 0.06, rng:NextNumber(-8, 8))) * CFrame.Angles(0, 0, math.rad(90)),
				Color = TOXIC, Material = Enum.Material.Neon, Transparency = 0.4, CanCollide = false})
		elseif theme == "Server" then
			for row = -1, 1 do
				for k = -3, 3 do
					serverRack(room, CFrame.new(c + Vector3.new(k * 6, 0, row * 14)))
				end
			end
		elseif theme == "Office" then
			for row = -1, 1 do
				for k = -1, 1 do
					desk(room, CFrame.new(c + Vector3.new(k * 14, 0, row * 13)) * CFrame.Angles(0, rng:NextNumber() < 0.15 and rng:NextNumber(0, 6) or 0, 0))
				end
			end
		elseif theme == "Reactor" then
			local core = c + Vector3.new(0, 0, 0)
			Lib.Part(room, {Name = "ReactorBase", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 20, 20), CFrame = CFrame.new(core + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = STEEL, Material = Enum.Material.DiamondPlate})
			Lib.Part(room, {Name = "ReactorCore", Shape = Enum.PartType.Cylinder, Size = Vector3.new(24, 6, 6), CFrame = CFrame.new(core + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = ALERT, Material = Enum.Material.Neon, Transparency = 0.15, Light = {Color = ALERT, Brightness = 3, Range = 40}, Tags = {"NeonFlicker"}})
			for k = 0, 3 do
				local a = k / 4 * math.pi * 2
				Lib.Part(room, {Name = "Coolant", Size = Vector3.new(2, 26, 2), CFrame = CFrame.new(core + Vector3.new(math.cos(a) * 9, 13, math.sin(a) * 9)), Color = STEEL, Material = Enum.Material.Metal})
			end
			Lib.Marker("Shelter", CFrame.new(c + Vector3.new(0, 15, 0)), Vector3.new(CELL - 6, 30, CELL - 6), {Zone = "helix_labs"})
		else -- Storage
			for _ = 1, 12 do
				crate(room, CFrame.new(c + Vector3.new(rng:NextNumber(-24, 24), 0, rng:NextNumber(-24, 24))) * CFrame.Angles(0, rng:NextNumber(0, 6), 0))
			end
			for _, s in ipairs({-1, 1}) do
				Lib.Part(room, {Name = "Shelf", Size = Vector3.new(3, 12, CELL - 14), CFrame = CFrame.new(c + Vector3.new(s * (CELL / 2 - 5), 6, 0)), Color = STEEL, Material = Enum.Material.Metal})
			end
		end

		-- resource node: chrono fragments in specimen/reactor rooms, scrap elsewhere
		if not isHub and rng:NextNumber() < 0.6 then
			local chrono = theme == "Reactor" or theme == "Specimen" or rng:NextNumber() < 0.3
			local p = c + Vector3.new(rng:NextNumber(-22, 22), 0, rng:NextNumber(-22, 22))
			local col = chrono and Color3.fromRGB(45, 212, 191) or Color3.fromRGB(150, 150, 160)
			local node = Lib.Part(room, {Name = chrono and "ChronoFragment" or "ScrapPile", Shape = chrono and Enum.PartType.Block or Enum.PartType.Block,
				Size = chrono and Vector3.new(1.8, 4.2, 1.8) or Vector3.new(5, 2.4, 4), CFrame = CFrame.new(p + Vector3.new(0, chrono and 2.1 or 1.2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), math.rad(chrono and 12 or 0)),
				Color = col, Material = chrono and Enum.Material.Glass or Enum.Material.CorrodedMetal, Transparency = chrono and 0.15 or 0,
				Light = chrono and {Color = col, Brightness = 1.4, Range = 12} or nil, Tags = {"ResourceNode"}, Attributes = {Material = chrono and "chrono_fragment" or "scrap", Zone = "helix_labs"}})
			node.CanQuery = true
		end

		-- markers
		if not isHub then
			local dist = Vector3.new(c.X - CX, 0, c.Z - CZ).Magnitude
			local tier = dist < 70 and 1 or (dist < 120 and 2 or 3)
			if inArena(c, 70) then tier = 3 end
			for _ = 1, (theme == "Storage" or theme == "Office") and 1 or 2 do
				Lib.Marker("EnemySpawn", CFrame.new(c + Vector3.new(rng:NextNumber(-20, 20), 3, rng:NextNumber(-20, 20))), nil, {Zone = "helix_labs", Tier = tier})
				spawned += 1
			end
			if rng:NextNumber() < 0.35 then
				Lib.Marker("ChestSpawn", CFrame.new(c + Vector3.new(rng:NextNumber(-24, 24), 2, rng:NextNumber(-24, 24))), nil, {Zone = "helix_labs", Tier = math.min(4, tier + 1)})
				chests += 1
			end
		end
	end
end

-- Secret: the sealed Archive terminal in the west corner room nearest the surface.
local archive = Vector3.new(X0 + 10, FLOOR_Y, Z0 + CELL * N - 10)
Lib.Part(rooms, {Name = "ArchiveTerminal", Size = Vector3.new(4, 6, 2), CFrame = CFrame.new(archive + Vector3.new(0, 3, 0)), Color = Color3.fromRGB(20, 22, 30), Material = Enum.Material.Metal})
Lib.Neon(rooms, Vector3.new(3, 2, 0.2), CFrame.new(archive + Vector3.new(0, 4.5, 1.05)), Color3.fromRGB(250, 204, 21), true)
Lib.Marker("SecretArea", CFrame.new(archive + Vector3.new(0, 4, 3)), Vector3.new(10, 8, 8), {SecretId = "helix_archive", Zone = "helix_labs"})

-- Omega chamber: central pedestal + boss marker
local arena = Z:FindFirstChild("OmegaChamber") or Lib.Folder(Z, "OmegaChamber")
Lib.Part(arena, {Name = "Pedestal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 18, 18), CFrame = CFrame.new(ARENA + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(40, 42, 52), Material = Enum.Material.DiamondPlate})
for k = 0, 5 do
	local a = k / 6 * math.pi * 2
	Lib.Part(arena, {Name = "Conduit", Size = Vector3.new(2, 34, 2), CFrame = CFrame.new(ARENA + Vector3.new(math.cos(a) * 44, 17, math.sin(a) * 44)), Color = Color3.fromRGB(50, 52, 64), Material = Enum.Material.Metal})
	Lib.Neon(arena, Vector3.new(0.6, 30, 0.6), CFrame.new(ARENA + Vector3.new(math.cos(a) * 43, 17, math.sin(a) * 43)), ALERT, k % 2 == 0)
end
Lib.Marker("BossArena", CFrame.new(ARENA + Vector3.new(0, 4, 0)), Vector3.new(8, 8, 8), {BossId = "prototype_omega", Radius = ARENA_R, Zone = "helix_labs"})

-- Surface entrance: tell the existing Down marker where to drop players.
local markers = workspace.World:FindFirstChild("Markers")
local entries = markers and markers:FindFirstChild("LabEntrance")
if entries then
	for _, m in ipairs(entries:GetChildren()) do
		if m:GetAttribute("Direction") == "Down" then
			m:SetAttribute("Exit", Vector3.new(CX, FLOOR_Y + 4, CZ + 24))
		end
	end
end

Lib.Marker("ZoneVolume", CFrame.new(CX, FLOOR_Y + 16, CZ - 20), Vector3.new(CELL * N + 40, 60, CELL * N + 80), {Zone = "helix_labs"})
return ("Helix Labs rooms built: %d spawns, %d chests"):format(spawned, chests)
