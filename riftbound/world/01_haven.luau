-- World build step 1: terrain base, lighting, Haven Outpost. Run in Studio edit mode
-- (command bar / Rustudio run_luau) after ServerStorage.WorldBuildLib exists.
local Lib = require(game.ServerStorage.WorldBuildLib)
local Lighting = game:GetService("Lighting")
local T = workspace.Terrain

for _, n in ipairs({"Baseplate", "SpawnLocation"}) do
	local o = workspace:FindFirstChild(n); if o then o:Destroy() end
end

-- === TERRAIN BASE ===
T:Clear()
T:FillBlock(CFrame.new(0, -6, 0), Vector3.new(2800, 12, 2800), Enum.Material.Ground)
T:FillBlock(CFrame.new(0, -1, -650), Vector3.new(960, 2, 660), Enum.Material.Asphalt)
T:FillCylinder(CFrame.new(-700, -1, 150), 2, 440, Enum.Material.LeafyGrass)
T:FillCylinder(CFrame.new(720, -1, 180), 2, 470, Enum.Material.Sand)
T:FillCylinder(CFrame.new(720, -1, 180), 2, 250, Enum.Material.CrackedLava)
T:FillCylinder(CFrame.new(0, -1, 900), 2, 200, Enum.Material.Basalt)
T:FillCylinder(CFrame.new(0, -1, 0), 2, 110, Enum.Material.Concrete)
for i = 0, 3 do
	local cf = CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 40, -1380)
	T:FillBlock(cf, Vector3.new(2800, 100, 60), Enum.Material.Rock)
end

-- === LIGHTING BASELINE ===
Lighting.ClockTime = 18.2
Lighting.Brightness = 2.2
Lighting.Ambient = Color3.fromRGB(40, 32, 70)
Lighting.OutdoorAmbient = Color3.fromRGB(70, 60, 110)
Lighting.EnvironmentDiffuseScale = 0.6
Lighting.EnvironmentSpecularScale = 0.8
Lighting.GlobalShadows = true
pcall(function() Lighting.Technology = Enum.Technology.Future end)
local atm = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere", Lighting)
atm.Density = 0.36; atm.Offset = 0.15
atm.Color = Color3.fromRGB(150, 120, 210); atm.Decay = Color3.fromRGB(70, 40, 120)
atm.Glare = 0.4; atm.Haze = 1.8
local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect", Lighting)
bloom.Intensity = 0.9; bloom.Size = 30; bloom.Threshold = 0.95
local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect", Lighting)
cc.Contrast = 0.12; cc.Saturation = 0.08; cc.TintColor = Color3.fromRGB(235, 228, 255)
local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect"); if dof then dof.Enabled = false end

-- === HAVEN OUTPOST ===
local Z = Lib.Zone("haven")
local rng = Lib.Rng(101)
local PURPLE, BLUE, CYAN = Color3.fromRGB(139, 92, 246), Color3.fromRGB(59, 130, 246), Color3.fromRGB(34, 211, 238)
local DARK, STEEL = Color3.fromRGB(28, 28, 40), Color3.fromRGB(70, 74, 90)

Lib.Part(Z, {Name = "Plaza", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 150, 150), CFrame = CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(46, 46, 60), Material = Enum.Material.Concrete})
Lib.Part(Z, {Name = "InnerDisc", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 46, 46), CFrame = CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = DARK, Material = Enum.Material.Metal})
Lib.Part(Z, {Name = "RingGlow", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.5, 48, 48), CFrame = CFrame.new(0, 0.45, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = PURPLE, Material = Enum.Material.Neon, CastShadow = false})

local beacon = Lib.Model(Z, "RiftAnchor")
Lib.Part(beacon, {Name = "Base", Size = Vector3.new(14, 3, 14), CFrame = CFrame.new(0, 2.6, 0), Color = STEEL, Material = Enum.Material.DiamondPlate})
for i = 0, 3 do
	local cf = CFrame.Angles(0, i * math.pi / 2 + math.pi / 4, 0) * CFrame.new(0, 12, 6) * CFrame.Angles(math.rad(-12), 0, 0)
	Lib.Part(beacon, {Name = "Prong", Size = Vector3.new(1.6, 22, 1.6), CFrame = cf, Color = DARK, Material = Enum.Material.Metal})
	Lib.Neon(beacon, Vector3.new(0.5, 20, 0.5), cf * CFrame.new(0, 0, -0.9), CYAN, false)
end
local core = Lib.Part(beacon, {Name = "Core", Shape = Enum.PartType.Ball, Size = Vector3.new(7, 7, 7), CFrame = CFrame.new(0, 24, 0), Color = PURPLE, Material = Enum.Material.Neon, CanCollide = false, Light = {Color = PURPLE, Brightness = 5, Range = 60}})
Lib.Part(beacon, {Name = "SkyBeam", Size = Vector3.new(2, 600, 2), CFrame = CFrame.new(0, 328, 0), Color = Color3.fromRGB(170, 130, 255), Material = Enum.Material.Neon, Transparency = 0.55, CanCollide = false, CastShadow = false, CanQuery = false})
local pe = Instance.new("ParticleEmitter"); pe.Color = ColorSequence.new(PURPLE, CYAN); pe.LightEmission = 1
pe.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0)}); pe.Rate = 25; pe.Lifetime = NumberRange.new(2, 3)
pe.Speed = NumberRange.new(3, 6); pe.SpreadAngle = Vector2.new(180, 180); pe.Transparency = NumberSequence.new(0.2, 1); pe.Parent = core

local gaps = {0, math.pi / 2, math.pi, 3 * math.pi / 2}
for i = 0, 35 do
	local a = i / 36 * math.pi * 2
	local nearGap = false
	for _, g in ipairs(gaps) do
		local d = math.abs(((a - g + math.pi) % (2 * math.pi)) - math.pi)
		if d < 0.2 then nearGap = true end
	end
	if not nearGap then
		local cf = CFrame.Angles(0, a, 0) * CFrame.new(0, 6, -88)
		Lib.Part(Z, {Name = "Wall", Size = Vector3.new(16, 12, 3), CFrame = cf, Color = STEEL, Material = Enum.Material.CorrodedMetal})
		Lib.Neon(Z, Vector3.new(16, 0.4, 0.3), cf * CFrame.new(0, 3, -1.6), i % 2 == 0 and PURPLE or BLUE, false)
		if i % 3 == 0 then
			Lib.Part(Z, {Name = "WallPylon", Size = Vector3.new(3, 18, 3), CFrame = cf * CFrame.new(8, 3, 0), Color = DARK, Material = Enum.Material.Metal})
			Lib.Neon(Z, Vector3.new(1, 1, 1), cf * CFrame.new(8, 12.6, 0), CYAN, true)
		end
	end
end
local gateInfo = {
	{0, "NEON RUINS", Color3.fromRGB(255, 70, 200)},
	{math.pi / 2, "WHISPERWOOD", Color3.fromRGB(90, 255, 140)},
	{math.pi, "THE RIFT CRATER", Color3.fromRGB(180, 90, 255)},
	{3 * math.pi / 2, "ASHEN WASTES", Color3.fromRGB(255, 140, 40)},
}
for _, gi in ipairs(gateInfo) do
	local cf = CFrame.Angles(0, gi[1], 0) * CFrame.new(0, 0, -88)
	Lib.Part(Z, {Name = "GatePost", Size = Vector3.new(3, 20, 3), CFrame = cf * CFrame.new(-11, 10, 0), Color = DARK, Material = Enum.Material.Metal})
	Lib.Part(Z, {Name = "GatePost", Size = Vector3.new(3, 20, 3), CFrame = cf * CFrame.new(11, 10, 0), Color = DARK, Material = Enum.Material.Metal})
	local sign = Lib.Part(Z, {Name = "GateSign", Size = Vector3.new(26, 4, 1.5), CFrame = cf * CFrame.new(0, 20, 0), Color = DARK, Material = Enum.Material.Metal})
	Lib.Neon(Z, Vector3.new(26, 0.4, 1.6), cf * CFrame.new(0, 18, 0), gi[3], true)
	for _, face in ipairs({Enum.NormalId.Front, Enum.NormalId.Back}) do
		local sg = Instance.new("SurfaceGui"); sg.Face = face; sg.LightInfluence = 0; sg.PixelsPerStud = 30; sg.Parent = sign
		local tl = Instance.new("TextLabel"); tl.Size = UDim2.fromScale(1, 1); tl.BackgroundTransparency = 1
		tl.Text = gi[2]; tl.TextScaled = true; tl.Font = Enum.Font.GothamBlack; tl.TextColor3 = gi[3]; tl.Parent = sg
	end
end

for i = 0, 3 do
	local a = i * math.pi / 2 + math.pi / 4
	local pos = CFrame.Angles(0, a, 0) * CFrame.new(0, 1.3, -32)
	local sp = Instance.new("SpawnLocation"); sp.Name = "HavenSpawn"; sp.Anchored = true; sp.Size = Vector3.new(10, 1, 10)
	sp.CFrame = CFrame.new(pos.Position) * CFrame.Angles(0, a + math.pi, 0); sp.Color = Color3.fromRGB(35, 35, 55); sp.Material = Enum.Material.Metal
	sp.TopSurface = Enum.SurfaceType.Smooth; sp.Duration = 3; sp.Neutral = true; sp.Parent = Z
	local decal = sp:FindFirstChildOfClass("Decal"); if decal then decal:Destroy() end
	Lib.Neon(Z, Vector3.new(10.4, 0.2, 10.4), sp.CFrame * CFrame.new(0, -0.45, 0), BLUE, false).Transparency = 0.3
	Lib.Marker("PlayerSpawn", sp.CFrame * CFrame.new(0, 3, 0))
end

local function terminal(name, cf, color, tag, label)
	local m = Lib.Model(Z, name)
	Lib.Part(m, {Name = "Base", Size = Vector3.new(8, 1, 6), CFrame = cf * CFrame.new(0, 1.5, 0), Color = DARK, Material = Enum.Material.Metal})
	Lib.Part(m, {Name = "Stand", Size = Vector3.new(2, 6, 2), CFrame = cf * CFrame.new(0, 4.5, 0), Color = STEEL, Material = Enum.Material.Metal})
	local screen = Lib.Part(m, {Name = "Screen", Size = Vector3.new(9, 5.5, 0.5), CFrame = cf * CFrame.new(0, 9, 0) * CFrame.Angles(math.rad(-10), 0, 0), Color = color, Material = Enum.Material.Neon, Transparency = 0.15, Light = {Color = color, Brightness = 3, Range = 20}})
	local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Front; sg.LightInfluence = 0; sg.PixelsPerStud = 40; sg.Parent = screen
	local tl = Instance.new("TextLabel"); tl.Size = UDim2.fromScale(1, 1); tl.BackgroundTransparency = 1; tl.Text = label
	tl.TextScaled = true; tl.Font = Enum.Font.GothamBlack; tl.TextColor3 = Color3.new(1, 1, 1); tl.Parent = sg
	local sg2 = sg:Clone(); sg2.Face = Enum.NormalId.Back; sg2.Parent = screen
	Lib.Marker(tag, cf * CFrame.new(0, 4, -3), Vector3.new(4, 4, 4))
	return m
end
terminal("ShopTerminal", CFrame.new(46, 0, 14) * CFrame.Angles(0, math.rad(-110), 0), BLUE, "ShopTerminal", "RIFT EXCHANGE")
terminal("QuestBoard", CFrame.new(-46, 0, 14) * CFrame.Angles(0, math.rad(110), 0), PURPLE, "QuestBoard", "SURVIVOR CONTRACTS")

for i = 1, 10 do
	local a = rng:NextNumber(0, math.pi * 2)
	local r = rng:NextNumber(52, 76)
	local cf = CFrame.new(math.cos(a) * r, 0, math.sin(a) * r) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	if math.abs(math.cos(a)) > 0.93 or math.abs(math.sin(a)) > 0.93 then continue end
	if i % 2 == 0 then
		local c = Lib.Part(Z, {Name = "Container", Size = Vector3.new(18, 8, 8), CFrame = cf * CFrame.new(0, 4.6, 0), Color = Color3.fromHSV(rng:NextNumber(), 0.45, 0.35), Material = Enum.Material.CorrodedMetal})
		Lib.Neon(Z, Vector3.new(18.2, 0.3, 0.3), c.CFrame * CFrame.new(0, 3.6, 4), CYAN, false)
	else
		local tent = Lib.Model(Z, "Tent")
		Lib.Part(tent, {Name = "Floor", Size = Vector3.new(12, 0.6, 10), CFrame = cf * CFrame.new(0, 1.2, 0), Color = DARK, Material = Enum.Material.Metal})
		Lib.Part(tent, {Class = "WedgePart", Name = "Roof", Size = Vector3.new(12, 7, 5), CFrame = cf * CFrame.new(0, 4.9, -2.5), Color = Color3.fromRGB(60, 50, 90), Material = Enum.Material.Fabric})
		Lib.Part(tent, {Class = "WedgePart", Name = "Roof", Size = Vector3.new(12, 7, 5), CFrame = cf * CFrame.new(0, 4.9, 2.5) * CFrame.Angles(0, math.pi, 0), Color = Color3.fromRGB(60, 50, 90), Material = Enum.Material.Fabric})
		Lib.Part(tent, {Name = "Lamp", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2), CFrame = cf * CFrame.new(0, 7.5, 0), Color = Color3.fromRGB(255, 190, 120), Material = Enum.Material.Neon, CanCollide = false, Light = {Color = Color3.fromRGB(255, 170, 100), Brightness = 2, Range = 18}})
	end
end
for i = 0, 7 do
	local a = i / 8 * math.pi * 2 + math.pi / 8
	local cf = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -62)
	Lib.Part(Z, {Name = "LampPost", Size = Vector3.new(0.8, 14, 0.8), CFrame = cf * CFrame.new(0, 7.5, 0), Color = DARK, Material = Enum.Material.Metal})
	Lib.Part(Z, {Name = "LampHead", Size = Vector3.new(3, 0.6, 1.2), CFrame = cf * CFrame.new(0, 14.4, 1), Color = CYAN, Material = Enum.Material.Neon, CanCollide = false, Light = {Class = "SpotLight", Color = CYAN, Brightness = 3, Range = 30, Face = Enum.NormalId.Bottom, Angle = 80}})
end

Lib.Marker("ZoneVolume", CFrame.new(0, 30, 0), Vector3.new(190, 80, 190), {Zone = "haven"})
Lib.Marker("Shelter", CFrame.new(0, 30, 0), Vector3.new(170, 70, 170), {Zone = "haven"})
return "Haven built"
