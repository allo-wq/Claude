-- World build step 2: Neon Ruins (abandoned futuristic city) + Helix Labs surface entrance.
local Lib = require(game.ServerStorage.WorldBuildLib)
local Z = Lib.Zone("neon_city")
local rng = Lib.Rng(202)
local NEONS = {Color3.fromRGB(255, 60, 200), Color3.fromRGB(34, 211, 238), Color3.fromRGB(139, 92, 246), Color3.fromRGB(59, 130, 246), Color3.fromRGB(255, 200, 60)}
local ROAD, LINE, CURB = Color3.fromRGB(30, 30, 36), Color3.fromRGB(230, 200, 80), Color3.fromRGB(80, 80, 92)
local X0, X1, ZN, ZS = -450, 450, -950, -350
local BLOCK, STREET = 96, 26

local roads = Lib.Folder(Z, "Roads")
Lib.Part(roads, {Name = "HavenRoad", Size = Vector3.new(STREET, 0.4, 270), CFrame = CFrame.new(0, 0.25, -220), Color = ROAD, Material = Enum.Material.Asphalt})
for z = -100, -340, -20 do
	Lib.Part(roads, {Name = "Dash", Size = Vector3.new(0.6, 0.05, 8), CFrame = CFrame.new(0, 0.47, z), Color = LINE, Material = Enum.Material.Neon, CanCollide = false, CastShadow = false})
end
local xs, zs = {}, {}
for x = X0, X1, BLOCK + STREET do table.insert(xs, x) end
for z = ZS, ZN, -(BLOCK + STREET) do table.insert(zs, z) end
for _, x in ipairs(xs) do
	Lib.Part(roads, {Name = "AvenueNS", Size = Vector3.new(STREET, 0.4, ZS - ZN), CFrame = CFrame.new(x, 0.25, (ZS + ZN) / 2), Color = ROAD, Material = Enum.Material.Asphalt})
end
for _, z in ipairs(zs) do
	Lib.Part(roads, {Name = "StreetEW", Size = Vector3.new(X1 - X0, 0.42, STREET), CFrame = CFrame.new((X0 + X1) / 2, 0.26, z), Color = ROAD, Material = Enum.Material.Asphalt})
end

local buildings = Lib.Folder(Z, "Buildings")
local props = Lib.Folder(Z, "Props")
for ix = 1, #xs - 1 do
	for iz = 1, #zs - 1 do
		local cx = (xs[ix] + xs[ix + 1]) / 2
		local cz = (zs[iz] + zs[iz + 1]) / 2
		local lab = (math.abs(cx - 250) < 70 and math.abs(cz - (-480)) < 70)
		Lib.Part(buildings, {Name = "Sidewalk", Size = Vector3.new(BLOCK, 0.8, BLOCK), CFrame = CFrame.new(cx, 0.4, cz), Color = CURB, Material = Enum.Material.Concrete})
		if lab then continue end
		if rng:NextNumber() < 0.14 then
			Lib.Part(props, {Name = "Monument", Size = Vector3.new(6, 30, 6), CFrame = CFrame.new(cx + 8, 4, cz) * CFrame.Angles(math.rad(70), 0, math.rad(15)), Color = Color3.fromRGB(110, 110, 125), Material = Enum.Material.Marble})
			Lib.Neon(props, Vector3.new(14, 0.3, 14), CFrame.new(cx, 0.85, cz), NEONS[rng:NextInteger(1, #NEONS)], true).Transparency = 0.4
			Lib.Marker("ChestSpawn", CFrame.new(cx - 10, 2, cz - 10), nil, {Zone = "neon_city", Tier = 2})
		else
			local n = rng:NextInteger(1, 3)
			local cells = n == 1 and {{0, 0, BLOCK - 14}} or {{-BLOCK / 4, -BLOCK / 4, BLOCK / 2 - 8}, {BLOCK / 4, BLOCK / 4, BLOCK / 2 - 8}, {-BLOCK / 4, BLOCK / 4, BLOCK / 2 - 8}}
			for i = 1, math.min(n, #cells) do
				local c = cells[i]
				local w = c[3] * rng:NextNumber(0.75, 1)
				local d = c[3] * rng:NextNumber(0.75, 1)
				local dist = (Vector2.new(cx, cz) - Vector2.new(0, -650)).Magnitude
				local h = rng:NextNumber(40, 70) + math.max(0, 260 - dist) * 0.45
				local ruined = rng:NextNumber() < 0.38
				local col = Color3.fromHSV(rng:NextNumber(0.6, 0.75), rng:NextNumber(0.1, 0.3), rng:NextNumber(0.18, 0.32))
				Lib.Tower(buildings, CFrame.new(cx + c[1], 0.8, cz + c[2]) * CFrame.Angles(0, rng:NextInteger(0, 3) * math.pi / 2, 0), w, d, h, col, NEONS[rng:NextInteger(1, #NEONS)], rng, ruined)
			end
			if rng:NextNumber() < 0.55 then
				local col = NEONS[rng:NextInteger(1, #NEONS)]
				local board = Lib.Part(props, {Name = "Billboard", Size = Vector3.new(2, 22, 7), CFrame = CFrame.new(cx + BLOCK / 2 - 3, 22, cz + BLOCK / 2 - 3), Color = Color3.fromRGB(15, 15, 22), Material = Enum.Material.Metal})
				local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Right; sg.LightInfluence = 0; sg.PixelsPerStud = 20; sg.Parent = board
				local words = {"RIFT", "VOID", "HELIX", "NOVA", "SYN", "ECHO", "NULL", "ZERO", "OMNI"}
				local tl = Instance.new("TextLabel"); tl.Size = UDim2.fromScale(1, 1); tl.BackgroundTransparency = 1; tl.Text = words[rng:NextInteger(1, #words)]
				tl.TextScaled = true; tl.Font = Enum.Font.GothamBlack; tl.TextColor3 = col; tl.Parent = sg
				local sg2 = sg:Clone(); sg2.Face = Enum.NormalId.Left; sg2.Parent = board
				Lib.Neon(props, Vector3.new(2.2, 22.4, 0.4), board.CFrame * CFrame.new(0, 0, 3.6), col, true)
			end
		end
		local tier = cz > -560 and 1 or (cz > -760 and 2 or 3)
		Lib.Marker("EnemySpawn", CFrame.new(cx + rng:NextNumber(-20, 20), 3, cz + BLOCK / 2 + STREET / 2), nil, {Zone = "neon_city", Tier = tier})
		if rng:NextNumber() < 0.3 then
			Lib.Marker("ChestSpawn", CFrame.new(cx + rng:NextNumber(-30, 30), 2, cz - BLOCK / 2 + 4), nil, {Zone = "neon_city", Tier = tier})
		end
	end
end

local function hovercar(cf, color)
	local m = Lib.Model(props, "WreckedHoverCar")
	Lib.Part(m, {Name = "Body", Size = Vector3.new(7, 2.6, 15), CFrame = cf * CFrame.new(0, 1.8, 0), Color = color, Material = Enum.Material.Metal, Tags = {"Destructible"}, Attributes = {Health = 120, Debris = 6}})
	Lib.Part(m, {Class = "WedgePart", Name = "Nose", Size = Vector3.new(7, 2, 4), CFrame = cf * CFrame.new(0, 2.1, -9.4), Color = color, Material = Enum.Material.Metal})
	Lib.Part(m, {Name = "Canopy", Size = Vector3.new(5.6, 2, 6), CFrame = cf * CFrame.new(0, 3.8, 1), Color = Color3.fromRGB(30, 40, 60), Material = Enum.Material.Glass, Transparency = 0.3})
	Lib.Neon(m, Vector3.new(7.2, 0.3, 14), cf * CFrame.new(0, 0.6, 0), Color3.fromRGB(34, 211, 238), false).Transparency = 0.5
end
for _, x in ipairs(xs) do
	for z = ZS - 20, ZN + 20, -48 do
		Lib.Part(props, {Name = "LampPost", Size = Vector3.new(0.7, 16, 0.7), CFrame = CFrame.new(x + STREET / 2 - 1, 8.5, z), Color = Color3.fromRGB(25, 25, 32), Material = Enum.Material.Metal})
		local on = rng:NextNumber() < 0.7
		Lib.Part(props, {Name = "LampHead", Size = Vector3.new(4, 0.5, 1), CFrame = CFrame.new(x + STREET / 2 - 2.5, 16.4, z),
			Color = on and Color3.fromRGB(140, 220, 255) or Color3.fromRGB(40, 40, 50), Material = on and Enum.Material.Neon or Enum.Material.Metal, CanCollide = false,
			Light = on and {Class = "SpotLight", Color = Color3.fromRGB(140, 200, 255), Brightness = 2.5, Range = 34, Face = Enum.NormalId.Bottom, Angle = 90} or nil,
			Tags = on and {"NeonFlicker"} or nil})
		if rng:NextNumber() < 0.28 then
			hovercar(CFrame.new(x + rng:NextNumber(-8, 8), 0.4, z + rng:NextNumber(-10, 10)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-25, 25))), Color3.fromHSV(rng:NextNumber(), 0.5, 0.45))
		end
		if rng:NextNumber() < 0.15 then
			for k = -1, 1 do
				Lib.Part(props, {Name = "Barricade", Size = Vector3.new(7, 3.5, 1.6), CFrame = CFrame.new(x + k * 7.5, 2, z) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), Color = Color3.fromRGB(200, 140, 30), Material = Enum.Material.Concrete, Tags = {"Destructible"}, Attributes = {Health = 50, Debris = 3}})
			end
		end
		if rng:NextNumber() < 0.12 then
			local node = Lib.Model(props, "ScrapPile")
			for _ = 1, 5 do
				Lib.Part(node, {Name = "Scrap", Size = Vector3.new(rng:NextNumber(1, 3), rng:NextNumber(0.5, 2), rng:NextNumber(1, 3)), CFrame = CFrame.new(x - 9 + rng:NextNumber(-2, 2), 1, z + rng:NextNumber(-2, 2)) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), 0), Color = Color3.fromRGB(110, 100, 90), Material = Enum.Material.CorrodedMetal})
			end
			node.PrimaryPart = Lib.Part(node, {Name = "Core", Size = Vector3.new(3, 2, 3), CFrame = CFrame.new(x - 9, 1.6, z), Color = Color3.fromRGB(120, 110, 100), Material = Enum.Material.CorrodedMetal, Tags = {"ResourceNode"}, Attributes = {Material = "scrap", Zone = "neon_city"}})
		end
	end
end

local labs = Lib.Model(Z, "HelixEntrance")
local E = CFrame.new(250, 0.8, -480)
Lib.Part(labs, {Name = "Pad", Size = Vector3.new(80, 1, 80), CFrame = E, Color = Color3.fromRGB(40, 44, 52), Material = Enum.Material.DiamondPlate})
for i = 0, 3 do
	if i ~= 2 then
		Lib.Part(labs, {Name = "Fence", Size = Vector3.new(80, 10, 0.6), CFrame = E * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 5, -40), Color = Color3.fromRGB(60, 60, 70), Material = Enum.Material.DiamondPlate, Transparency = 0.4})
	end
end
Lib.Part(labs, {Name = "ShaftFrame", Size = Vector3.new(24, 26, 24), CFrame = E * CFrame.new(0, 13.5, -10), Color = Color3.fromRGB(32, 34, 44), Material = Enum.Material.Metal})
Lib.Part(labs, {Name = "ElevatorDoor", Size = Vector3.new(12, 14, 1), CFrame = E * CFrame.new(0, 7.5, 2.1), Color = Color3.fromRGB(34, 211, 238), Material = Enum.Material.Neon, Transparency = 0.25, CanCollide = false, Light = {Color = Color3.fromRGB(34, 211, 238), Brightness = 4, Range = 30}})
local sign = Lib.Part(labs, {Name = "LabSign", Size = Vector3.new(24, 5, 1), CFrame = E * CFrame.new(0, 29, 2.1), Color = Color3.fromRGB(15, 15, 22), Material = Enum.Material.Metal})
for _, face in ipairs({Enum.NormalId.Back, Enum.NormalId.Front}) do
	local sg = Instance.new("SurfaceGui"); sg.Face = face; sg.LightInfluence = 0; sg.PixelsPerStud = 30; sg.Parent = sign
	local tl = Instance.new("TextLabel"); tl.Size = UDim2.fromScale(1, 1); tl.BackgroundTransparency = 1; tl.Text = "HELIX LABS — RESTRICTED"
	tl.TextScaled = true; tl.Font = Enum.Font.GothamBlack; tl.TextColor3 = Color3.fromRGB(255, 70, 90); tl.Parent = sg
end
for k = -1, 1, 2 do
	Lib.Part(labs, {Name = "HazardLight", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 2), CFrame = E * CFrame.new(k * 9, 18, 2.6), Color = Color3.fromRGB(255, 160, 20), Material = Enum.Material.Neon, CanCollide = false, Light = {Color = Color3.fromRGB(255, 140, 20), Brightness = 3, Range = 24}, Tags = {"NeonFlicker"}})
end
Lib.Marker("LabEntrance", E * CFrame.new(0, 4, 4), Vector3.new(10, 8, 4), {Destination = "helix_labs", Direction = "Down"})

local tallest, th = nil, 0
for _, t in ipairs(buildings:GetChildren()) do
	local roof = t:IsA("Model") and t:FindFirstChild("Roof")
	if roof and roof.Position.Y > th then tallest, th = roof, roof.Position.Y end
end
if tallest then
	Lib.Marker("SecretArea", tallest.CFrame * CFrame.new(0, 4, 0), Vector3.new(10, 6, 10), {SecretId = "skyline_cache", Zone = "neon_city"})
	Lib.Marker("ChestSpawn", tallest.CFrame * CFrame.new(3, 2, 3), nil, {Zone = "neon_city", Tier = 4})
end
Lib.Marker("ZoneVolume", CFrame.new(0, 100, -650), Vector3.new(940, 260, 640), {Zone = "neon_city"})
return "Neon Ruins built"
