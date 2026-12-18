--[[
	MapService (group W, Priority 0)
	Owns workspace.World (ARCHITECTURE §6, SERVER_API "MapService").

	Start():
	  * workspace.World exists (hand-built with the world/ scripts): re-tag every marker under
	    World.Markers.<Tag> with its folder's tag, then ENSURE every zone in Config.Zones has a
	    `ZoneVolume` marker and build the deterministic fallback for every zone whose folder
	    World.Zones.<zoneId> does not exist yet.
	  * workspace.World missing: build a base ground plate, boundary walls, paths from Haven and the
	    fallback for every zone (Haven gets SpawnLocations, ShopTerminal, QuestBoard).
	  Fallback zones are readable, decent-looking part builds (deterministic Random per zone) with all
	  gameplay markers: PlayerSpawn, EnemySpawn (Zone, Tier), ChestSpawn (Zone, Tier), ResourceNode
	  (visible, Material, Zone), BossArena (BossId, Radius, Zone), PvPZone (Radius), Shelter, SecretArea
	  (SecretId), ZoneVolume (Zone), ShopTerminal, QuestBoard, LabEntrance (Destination, Direction, Exit)
	  and props tagged Destructible (Health, Debris) / NeonFlicker.

	Public API
	  MapService:GetMarkers(tag, filter?) -> {BasePart}
	      filter = {[attribute] = value} (all must match) or function(part) -> boolean
	  MapService:GetZoneVolume(zoneId) -> BasePart?
	  MapService:IsBuilt() -> boolean

	Markers are invisible, anchored, CanCollide = false, CanQuery = false parts in
	workspace.World.Markers.<Tag> (CanTouch only for SecretArea / LabEntrance).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Zones = require(Config:WaitForChild("Zones"))

local MapService = {
	Name = "MapService",
	Priority = 0,
}

local MARKER_TAGS = {
	"PlayerSpawn",
	"EnemySpawn",
	"ChestSpawn",
	"BossArena",
	"PvPZone",
	"Shelter",
	"SecretArea",
	"ZoneVolume",
	"ShopTerminal",
	"QuestBoard",
	"LabEntrance",
}

local M = Enum.Material
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local PURPLE, BLUE, CYAN, PINK = rgb(139, 92, 246), rgb(59, 130, 246), rgb(34, 211, 238), rgb(236, 72, 153)
local DARK, STEEL = rgb(28, 28, 40), rgb(70, 74, 90)

local built = false

------------------------------------------------------------------------------------------
-- Build helpers
------------------------------------------------------------------------------------------

local function worldRoot(): Folder
	local w = workspace:FindFirstChild("World")
	if w and w:IsA("Folder") then
		return w
	end
	local f = Instance.new("Folder")
	f.Name = "World"
	f.Parent = workspace
	return f
end

local function folder(parent: Instance, name: string): Instance
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

local function part(parent: Instance, props): BasePart
	local p: any
	if props.Class then
		p = Instance.new(props.Class)
	else
		p = Instance.new("Part")
	end
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = M.SmoothPlastic
	for k, v in pairs(props) do
		if k ~= "Class" and k ~= "Tags" and k ~= "Attributes" and k ~= "Light" then
			p[k] = v
		end
	end
	if props.Tags then
		for _, t in ipairs(props.Tags) do
			CollectionService:AddTag(p, t)
		end
	end
	if props.Attributes then
		for k, v in pairs(props.Attributes) do
			p:SetAttribute(k, v)
		end
	end
	if props.Light then
		local l = Instance.new(props.Light.Class or "PointLight") :: any
		l.Color = props.Light.Color or p.Color
		l.Brightness = props.Light.Brightness or 1.5
		l.Range = props.Light.Range or 14
		if props.Light.Face then
			l.Face = props.Light.Face
		end
		if props.Light.Angle then
			l.Angle = props.Light.Angle
		end
		l.Shadows = false
		l.Parent = p
	end
	p.Parent = parent
	return p
end

local function neon(parent: Instance, size: Vector3, cf: CFrame, color: Color3, light: boolean?, flicker: boolean?): BasePart
	return part(parent, {
		Name = "Neon",
		Size = size,
		CFrame = cf,
		Color = color,
		Material = M.Neon,
		CanCollide = false,
		CastShadow = false,
		CanQuery = false,
		Light = if light then { Color = color, Brightness = 2, Range = 16 } else nil,
		Tags = if flicker then { "NeonFlicker" } else nil,
	})
end

-- Flat disc lying on the ground with its top at y.
local function disc(parent: Instance, name: string, center: Vector3, radius: number, top: number, thickness: number, color: Color3, material: Enum.Material): BasePart
	return part(parent, {
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness, radius * 2, radius * 2),
		CFrame = CFrame.new(center.X, top - thickness / 2, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
	})
end

local function marker(tag: string, cf: CFrame, size: Vector3?, attrs): BasePart
	local markers = folder(worldRoot(), "Markers")
	local f = folder(markers, tag)
	return part(f, {
		Name = tag,
		Size = size or Vector3.new(4, 1, 4),
		CFrame = cf,
		Transparency = 1,
		CanCollide = false,
		CanTouch = tag == "SecretArea" or tag == "LabEntrance",
		CanQuery = false,
		CastShadow = false,
		Tags = { tag },
		Attributes = attrs,
	})
end

local function signText(p: BasePart, text: string, color: Color3, faces: { Enum.NormalId })
	for _, face in ipairs(faces) do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.LightInfluence = 0
		sg.PixelsPerStud = 30
		sg.Parent = p
		local tl = Instance.new("TextLabel")
		tl.Size = UDim2.fromScale(1, 1)
		tl.BackgroundTransparency = 1
		tl.Text = text
		tl.TextScaled = true
		tl.Font = Enum.Font.GothamBlack
		tl.TextColor3 = color
		tl.Parent = sg
	end
end

local function zoneFolder(id: string): Instance
	local zones = folder(worldRoot(), "Zones")
	local f = Instance.new("Folder")
	f.Name = id
	f.Parent = zones
	return f
end

local function polar(center: Vector3, angle: number, r: number, y: number?): Vector3
	return Vector3.new(center.X + math.cos(angle) * r, y or center.Y, center.Z + math.sin(angle) * r)
end

-- Simple tower: body, window bands, roof trim, optional antenna.
local function tower(parent: Instance, base: Vector3, w: number, d: number, h: number, color: Color3, glow: Color3, rng: Random)
	local m = Instance.new("Model")
	m.Name = "Tower"
	m.Parent = parent
	local mat = if rng:NextNumber() < 0.5 then M.Concrete else M.Metal
	part(m, { Name = "Body", Size = Vector3.new(w, h, d), CFrame = CFrame.new(base + Vector3.new(0, h / 2, 0)), Color = color, Material = mat })
	local bands = math.max(2, math.floor(h / 16))
	for i = 1, bands do
		local y = i * (h / (bands + 1))
		local lit = rng:NextNumber() < 0.4
		local col = if lit then glow else rgb(20, 24, 40)
		local mat2 = if lit then M.Neon else M.Glass
		part(m, { Name = "Windows", Size = Vector3.new(w + 0.3, 2.4, d + 0.3), CFrame = CFrame.new(base + Vector3.new(0, y, 0)), Color = col, Material = mat2, Transparency = if lit then 0.4 else 0.2, CastShadow = false, CanQuery = false })
	end
	part(m, { Name = "Roof", Size = Vector3.new(w + 1, 1.2, d + 1), CFrame = CFrame.new(base + Vector3.new(0, h + 0.6, 0)), Color = color:Lerp(Color3.new(0, 0, 0), 0.4), Material = mat })
	neon(m, Vector3.new(w + 1.2, 0.4, 0.4), CFrame.new(base + Vector3.new(0, h + 1.3, d / 2 + 0.5)), glow, false, true)
	if rng:NextNumber() < 0.45 then
		part(m, { Name = "Antenna", Size = Vector3.new(0.6, 14, 0.6), CFrame = CFrame.new(base + Vector3.new(w * 0.25, h + 8, d * 0.2)), Color = rgb(60, 60, 70), Material = M.Metal })
		neon(m, Vector3.new(1.2, 1.2, 1.2), CFrame.new(base + Vector3.new(w * 0.25, h + 15.5, d * 0.2)), rgb(255, 40, 60), true, true)
	end
	return m, base + Vector3.new(0, h + 1.2, 0)
end

local function tree(parent: Instance, pos: Vector3, rng: Random, trunkColor: Color3, leafColor: Color3, glow: Color3)
	local m = Instance.new("Model")
	m.Name = "Tree"
	m.Parent = parent
	local h = rng:NextNumber(18, 34)
	local tw = rng:NextNumber(2.2, 3.6)
	local lean = CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-6, 6)))
	local trunkCf = CFrame.new(pos) * lean * CFrame.new(0, h / 2, 0)
	part(m, { Name = "Trunk", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, tw, tw), CFrame = trunkCf * CFrame.Angles(0, 0, math.rad(90)), Color = trunkColor, Material = M.Wood })
	local top = (trunkCf * CFrame.new(0, h / 2, 0)).Position
	for i = 1, 3 do
		local s = rng:NextNumber(10, 16) * (1 - i * 0.12)
		part(m, { Name = "Canopy", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s * 0.8, s), CFrame = CFrame.new(top + Vector3.new(rng:NextNumber(-3, 3), (i - 1) * 3 - 1, rng:NextNumber(-3, 3))), Color = leafColor:Lerp(glow, rng:NextNumber(0, 0.15)), Material = M.Grass, CanCollide = false, CastShadow = true })
	end
	if rng:NextNumber() < 0.35 then
		neon(m, Vector3.new(0.6, 0.6, 0.6), CFrame.new(top + Vector3.new(0, -3, 0)), glow, true)
	end
	return m
end

local function rock(parent: Instance, pos: Vector3, size: Vector3, color: Color3, material: Enum.Material, rng: Random): BasePart
	return part(parent, {
		Name = "Rock",
		Size = size,
		CFrame = CFrame.new(pos + Vector3.new(0, size.Y * 0.4, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-10, 10)), rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-10, 10))),
		Color = color,
		Material = material,
	})
end

local function resourceNode(parent: Instance, pos: Vector3, material: string, zone: string, color: Color3, rng: Random)
	local m = Instance.new("Model")
	m.Name = "ResourceNode"
	m.Parent = parent
	local core = part(m, {
		Name = "Core",
		Size = Vector3.new(2.6, 3.4, 2.6),
		CFrame = CFrame.new(pos + Vector3.new(0, 1.7, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(8)),
		Color = color,
		Material = M.Neon,
		Transparency = 0.1,
		CanQuery = true,
		Light = { Color = color, Brightness = 1.2, Range = 12 },
		Tags = { "ResourceNode" },
		Attributes = { Material = material, Zone = zone },
	})
	for i = 1, 3 do
		local a = i / 3 * math.pi * 2
		part(m, { Name = "Shard", Class = "WedgePart", Size = Vector3.new(0.9, 2, 1.2), CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 1.6, 1, math.sin(a) * 1.6)) * CFrame.Angles(0, a, math.rad(15)), Color = color, Material = M.Glass, Transparency = 0.2, CanCollide = false })
	end
	part(m, { Name = "Base", Size = Vector3.new(4, 0.8, 4), CFrame = CFrame.new(pos + Vector3.new(0, 0.4, 0)), Color = rgb(60, 58, 66), Material = M.Slate })
	m.PrimaryPart = core
	return m
end

local function destructible(parent: Instance, props, health: number, debris: number): BasePart
	props.Tags = props.Tags or {}
	table.insert(props.Tags, "Destructible")
	props.Attributes = props.Attributes or {}
	props.Attributes.Health = health
	props.Attributes.Debris = debris
	return part(parent, props)
end

local function shelterHut(parent: Instance, cf: CFrame, w: number, d: number, h: number, color: Color3, glow: Color3, zone: string)
	local m = Instance.new("Model")
	m.Name = "Shelter"
	m.Parent = parent
	part(m, { Name = "Floor", Size = Vector3.new(w, 0.6, d), CFrame = cf * CFrame.new(0, 0.3, 0), Color = DARK, Material = M.DiamondPlate })
	part(m, { Name = "Roof", Size = Vector3.new(w + 2, 1, d + 2), CFrame = cf * CFrame.new(0, h, 0), Color = color, Material = M.Metal })
	for _, sx in ipairs({ -1, 1 }) do
		part(m, { Name = "Wall", Size = Vector3.new(1, h, d), CFrame = cf * CFrame.new(sx * (w / 2 - 0.5), h / 2, 0), Color = color, Material = M.CorrodedMetal })
	end
	part(m, { Name = "Back", Size = Vector3.new(w, h, 1), CFrame = cf * CFrame.new(0, h / 2, d / 2 - 0.5), Color = color, Material = M.CorrodedMetal })
	neon(m, Vector3.new(w + 2.2, 0.35, 0.35), cf * CFrame.new(0, h - 0.6, -d / 2 - 1), glow, true)
	marker("Shelter", cf * CFrame.new(0, h / 2, 0), Vector3.new(w - 1, h, d - 1), { Zone = zone })
	return m
end

------------------------------------------------------------------------------------------
-- Zone fallbacks
------------------------------------------------------------------------------------------

local Builders = {}

function Builders.haven(Z: Instance, rng: Random)
	local c = Zones.Haven.Center
	disc(Z, "Plaza", c, 82, 0.6, 1.2, rgb(46, 46, 60), M.Concrete)
	disc(Z, "RingGlow", c, 24, 0.7, 1.2, PURPLE, M.Neon).CastShadow = false
	disc(Z, "InnerDisc", c, 23, 0.8, 1.2, DARK, M.Metal)

	local beacon = Instance.new("Model")
	beacon.Name = "RiftAnchor"
	beacon.Parent = Z
	part(beacon, { Name = "Base", Size = Vector3.new(14, 3, 14), CFrame = CFrame.new(c + Vector3.new(0, 2.3, 0)), Color = STEEL, Material = M.DiamondPlate })
	for i = 0, 3 do
		local cf = CFrame.new(c) * CFrame.Angles(0, i * math.pi / 2 + math.pi / 4, 0) * CFrame.new(0, 12, 6) * CFrame.Angles(math.rad(-12), 0, 0)
		part(beacon, { Name = "Prong", Size = Vector3.new(1.6, 22, 1.6), CFrame = cf, Color = DARK, Material = M.Metal })
		neon(beacon, Vector3.new(0.5, 20, 0.5), cf * CFrame.new(0, 0, -0.9), CYAN)
	end
	local core = part(beacon, { Name = "Core", Shape = Enum.PartType.Ball, Size = Vector3.new(7, 7, 7), CFrame = CFrame.new(c + Vector3.new(0, 24, 0)), Color = PURPLE, Material = M.Neon, CanCollide = false, Light = { Color = PURPLE, Brightness = 5, Range = 60 } })
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(PURPLE, CYAN)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	pe.Rate = 20
	pe.Lifetime = NumberRange.new(2, 3)
	pe.Speed = NumberRange.new(3, 6)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Transparency = NumberSequence.new(0.2, 1)
	pe.Parent = core
	part(beacon, { Name = "SkyBeam", Size = Vector3.new(2, 500, 2), CFrame = CFrame.new(c + Vector3.new(0, 278, 0)), Color = rgb(170, 130, 255), Material = M.Neon, Transparency = 0.55, CanCollide = false, CastShadow = false, CanQuery = false })

	-- Perimeter wall with four gates (N = Neon Ruins, E = Ashen Wastes, S = Rift Crater, W = Whisperwood).
	local gates = { -math.pi / 2, 0, math.pi / 2, math.pi }
	for i = 0, 31 do
		local a = i / 32 * math.pi * 2
		local nearGate = false
		for _, g in ipairs(gates) do
			if math.abs(((a - g + math.pi) % (2 * math.pi)) - math.pi) < 0.17 then
				nearGate = true
			end
		end
		if not nearGate then
			local pos = polar(c, a, 88, 6)
			local cf = CFrame.lookAt(pos, Vector3.new(c.X, 6, c.Z))
			part(Z, { Name = "Wall", Size = Vector3.new(17.5, 12, 3), CFrame = cf, Color = STEEL, Material = M.CorrodedMetal })
			neon(Z, Vector3.new(17.5, 0.4, 0.3), cf * CFrame.new(0, 3, -1.6), if i % 2 == 0 then PURPLE else BLUE)
		end
	end
	local gateInfo = {
		{ -math.pi / 2, "NEON RUINS", rgb(255, 70, 200) },
		{ 0, "ASHEN WASTES", rgb(255, 140, 40) },
		{ math.pi / 2, "THE RIFT CRATER", rgb(180, 90, 255) },
		{ math.pi, "WHISPERWOOD", rgb(90, 255, 140) },
	}
	for _, gi in ipairs(gateInfo) do
		local pos = polar(c, gi[1], 88, 0)
		local cf = CFrame.lookAt(pos, Vector3.new(c.X, 0, c.Z))
		part(Z, { Name = "GatePost", Size = Vector3.new(3, 20, 3), CFrame = cf * CFrame.new(-11, 10, 0), Color = DARK, Material = M.Metal })
		part(Z, { Name = "GatePost", Size = Vector3.new(3, 20, 3), CFrame = cf * CFrame.new(11, 10, 0), Color = DARK, Material = M.Metal })
		local sign = part(Z, { Name = "GateSign", Size = Vector3.new(26, 4, 1.5), CFrame = cf * CFrame.new(0, 20, 0), Color = DARK, Material = M.Metal })
		neon(Z, Vector3.new(26, 0.4, 1.6), cf * CFrame.new(0, 18, 0), gi[3], true)
		signText(sign, gi[2], gi[3], { Enum.NormalId.Front, Enum.NormalId.Back })
	end

	-- Spawn pads.
	for i = 0, 3 do
		local a = i * math.pi / 2 + math.pi / 4
		local pos = polar(c, a, 32, 1.3)
		local sp = Instance.new("SpawnLocation")
		sp.Name = "HavenSpawn"
		sp.Anchored = true
		sp.Size = Vector3.new(10, 1, 10)
		sp.CFrame = CFrame.lookAt(pos, Vector3.new(c.X, 1.3, c.Z))
		sp.Color = rgb(35, 35, 55)
		sp.Material = M.Metal
		sp.TopSurface = Enum.SurfaceType.Smooth
		sp.Duration = 0
		sp.Neutral = true
		sp.Parent = Z
		local decal = sp:FindFirstChildOfClass("Decal")
		if decal then
			decal:Destroy()
		end
		neon(Z, Vector3.new(10.4, 0.2, 10.4), sp.CFrame * CFrame.new(0, -0.45, 0), BLUE).Transparency = 0.3
		marker("PlayerSpawn", sp.CFrame * CFrame.new(0, 3, 0))
	end

	local function terminal(name: string, cf: CFrame, color: Color3, tag: string, label: string)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = Z
		part(m, { Name = "Base", Size = Vector3.new(8, 1, 6), CFrame = cf * CFrame.new(0, 1.5, 0), Color = DARK, Material = M.Metal })
		part(m, { Name = "Stand", Size = Vector3.new(2, 6, 2), CFrame = cf * CFrame.new(0, 4.5, 0), Color = STEEL, Material = M.Metal })
		local screen = part(m, { Name = "Screen", Size = Vector3.new(9, 5.5, 0.5), CFrame = cf * CFrame.new(0, 9, 0) * CFrame.Angles(math.rad(-10), 0, 0), Color = color, Material = M.Neon, Transparency = 0.15, Light = { Color = color, Brightness = 3, Range = 20 } })
		signText(screen, label, Color3.new(1, 1, 1), { Enum.NormalId.Front, Enum.NormalId.Back })
		marker(tag, cf * CFrame.new(0, 4, -3), Vector3.new(4, 4, 4))
	end
	terminal("ShopTerminal", CFrame.new(c + Vector3.new(46, 0, 14)) * CFrame.Angles(0, math.rad(-110), 0), BLUE, "ShopTerminal", "RIFT EXCHANGE")
	terminal("QuestBoard", CFrame.new(c + Vector3.new(-46, 0, 14)) * CFrame.Angles(0, math.rad(110), 0), PURPLE, "QuestBoard", "SURVIVOR CONTRACTS")

	-- Containers / tents and lamps.
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2 + math.pi / 8 + rng:NextNumber(-0.1, 0.1)
		local pos = polar(c, a, rng:NextNumber(56, 72), 0)
		local cf = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
		if i % 2 == 0 then
			local box = part(Z, { Name = "Container", Size = Vector3.new(16, 8, 8), CFrame = cf * CFrame.new(0, 4.6, 0), Color = Color3.fromHSV(rng:NextNumber(), 0.45, 0.35), Material = M.CorrodedMetal })
			neon(Z, Vector3.new(16.2, 0.3, 0.3), box.CFrame * CFrame.new(0, 3.6, 4), CYAN)
		else
			part(Z, { Name = "TentFloor", Size = Vector3.new(12, 0.6, 10), CFrame = cf * CFrame.new(0, 1.2, 0), Color = DARK, Material = M.Metal })
			part(Z, { Class = "WedgePart", Name = "TentRoof", Size = Vector3.new(12, 7, 5), CFrame = cf * CFrame.new(0, 4.9, -2.5), Color = rgb(60, 50, 90), Material = M.Fabric })
			part(Z, { Class = "WedgePart", Name = "TentRoof", Size = Vector3.new(12, 7, 5), CFrame = cf * CFrame.new(0, 4.9, 2.5) * CFrame.Angles(0, math.pi, 0), Color = rgb(60, 50, 90), Material = M.Fabric })
			part(Z, { Name = "Lamp", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2), CFrame = cf * CFrame.new(0, 7.5, 0), Color = rgb(255, 190, 120), Material = M.Neon, CanCollide = false, Light = { Color = rgb(255, 170, 100), Brightness = 2, Range = 18 } })
		end
	end
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local pos = polar(c, a, 62, 0)
		part(Z, { Name = "LampPost", Size = Vector3.new(0.8, 14, 0.8), CFrame = CFrame.new(pos + Vector3.new(0, 7.5, 0)), Color = DARK, Material = M.Metal })
		part(Z, { Name = "LampHead", Size = Vector3.new(3, 0.6, 1.2), CFrame = CFrame.new(pos + Vector3.new(0, 14.4, 0)), Color = CYAN, Material = M.Neon, CanCollide = false, Light = { Class = "SpotLight", Color = CYAN, Brightness = 3, Range = 30, Face = Enum.NormalId.Bottom, Angle = 80 } })
	end

	marker("ZoneVolume", CFrame.new(c + Vector3.new(0, 30, 0)), Vector3.new(190, 80, 190), { Zone = "haven" })
	marker("Shelter", CFrame.new(c + Vector3.new(0, 30, 0)), Vector3.new(170, 70, 170), { Zone = "haven" })
end

function Builders.neon_city(Z: Instance, rng: Random)
	local NEONS = { rgb(255, 60, 200), CYAN, PURPLE, BLUE, rgb(255, 200, 60) }
	local ROAD, CURB = rgb(30, 30, 36), rgb(80, 80, 92)
	local X0, X1, ZN, ZS = -450, 450, -950, -350
	local BLOCK, STREET = 96, 26
	part(Z, { Name = "Ground", Size = Vector3.new(X1 - X0 + 40, 1, ZS - ZN + 40), CFrame = CFrame.new((X0 + X1) / 2, -0.4, (ZS + ZN) / 2), Color = ROAD, Material = M.Asphalt })
	part(Z, { Name = "HavenRoad", Size = Vector3.new(STREET, 0.4, 260), CFrame = CFrame.new(0, 0.25, -220), Color = ROAD, Material = M.Asphalt })
	for z = -100, -340, -24 do
		part(Z, { Name = "Dash", Size = Vector3.new(0.6, 0.05, 8), CFrame = CFrame.new(0, 0.47, z), Color = rgb(230, 200, 80), Material = M.Neon, CanCollide = false, CastShadow = false })
	end
	local xs, zs = {}, {}
	for x = X0, X1, BLOCK + STREET do
		table.insert(xs, x)
	end
	for z = ZS, ZN, -(BLOCK + STREET) do
		table.insert(zs, z)
	end
	local buildings = folder(Z, "Buildings")
	local props = folder(Z, "Props")
	local tallestTop, tallestH = nil, 0
	for ix = 1, #xs - 1 do
		for iz = 1, #zs - 1 do
			local cx = (xs[ix] + xs[ix + 1]) / 2
			local cz = (zs[iz] + zs[iz + 1]) / 2
			part(buildings, { Name = "Sidewalk", Size = Vector3.new(BLOCK, 0.8, BLOCK), CFrame = CFrame.new(cx, 0.4, cz), Color = CURB, Material = M.Concrete })
			local depth = (ZS - cz) / (ZS - ZN) -- 0 near Haven .. 1 deep
			local tier = math.clamp(1 + math.floor(depth * 3.6), 1, 4)
			local isLab = math.abs(cx - 250) < 70 and math.abs(cz - -480) < 70
			if isLab then
				-- Helix Labs surface entrance.
				local E = CFrame.new(250, 0.8, -480)
				part(buildings, { Name = "LiftPad", Size = Vector3.new(24, 1, 24), CFrame = E * CFrame.new(0, 0.5, 0), Color = rgb(40, 44, 56), Material = M.DiamondPlate })
				for _, sx in ipairs({ -1, 1 }) do
					part(buildings, { Name = "LiftFrame", Size = Vector3.new(2, 16, 2), CFrame = E * CFrame.new(sx * 7, 8, 4), Color = STEEL, Material = M.Metal })
				end
				local top = part(buildings, { Name = "LiftSign", Size = Vector3.new(16, 3, 1.4), CFrame = E * CFrame.new(0, 16, 4), Color = DARK, Material = M.Metal })
				signText(top, "HELIX LABS", rgb(74, 222, 128), { Enum.NormalId.Front, Enum.NormalId.Back })
				neon(buildings, Vector3.new(12, 0.3, 4), E * CFrame.new(0, 1.1, 4), rgb(74, 222, 128), true, true)
				marker("LabEntrance", E * CFrame.new(0, 4, 4), Vector3.new(10, 8, 4), { Destination = "helix_labs", Direction = "Down", Exit = Vector3.new(250, -136, -676), Zone = "neon_city" })
			elseif rng:NextNumber() < 0.14 then
				part(props, { Name = "Monument", Size = Vector3.new(6, 30, 6), CFrame = CFrame.new(cx + 8, 4, cz) * CFrame.Angles(math.rad(70), 0, math.rad(15)), Color = rgb(110, 110, 125), Material = M.Marble })
				neon(props, Vector3.new(14, 0.3, 14), CFrame.new(cx, 0.85, cz), NEONS[rng:NextInteger(1, #NEONS)], true).Transparency = 0.4
				marker("ChestSpawn", CFrame.new(cx - 10, 2, cz - 10), nil, { Zone = "neon_city", Tier = math.min(4, tier + 1) })
			else
				local cells = if rng:NextNumber() < 0.35 then { { 0, 0, BLOCK - 16 } } else { { -BLOCK / 4, -BLOCK / 4, BLOCK / 2 - 8 }, { BLOCK / 4, BLOCK / 4, BLOCK / 2 - 8 } }
				for _, cell in ipairs(cells) do
					local h = rng:NextNumber(30, 120) * (0.7 + depth * 0.6)
					local col = Color3.fromHSV(rng:NextNumber(0.6, 0.75), rng:NextNumber(0.1, 0.3), rng:NextNumber(0.18, 0.32))
					local _, top = tower(buildings, Vector3.new(cx + cell[1], 0.8, cz + cell[2]), cell[3], cell[3] * rng:NextNumber(0.75, 1), h, col, NEONS[rng:NextInteger(1, #NEONS)], rng)
					if h > tallestH then
						tallestH, tallestTop = h, top
					end
				end
			end
			-- Street spawn + props.
			if not isLab then
				marker("EnemySpawn", CFrame.new(cx + rng:NextNumber(-20, 20), 3, cz + BLOCK / 2 + STREET / 2), nil, { Zone = "neon_city", Tier = tier })
				if rng:NextNumber() < 0.3 then
					marker("ChestSpawn", CFrame.new(cx + rng:NextNumber(-30, 30), 2, cz - BLOCK / 2 + 4), nil, { Zone = "neon_city", Tier = tier })
				end
				if rng:NextNumber() < 0.45 then
					local car = Instance.new("Model")
					car.Name = "WreckedCar"
					car.Parent = props
					local cf = CFrame.new(cx + BLOCK / 2 + STREET / 2 + rng:NextNumber(-6, 6), 0.4, cz + rng:NextNumber(-30, 30)) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0)
					local color = Color3.fromHSV(rng:NextNumber(), 0.5, 0.45)
					destructible(car, { Name = "Body", Size = Vector3.new(7, 2.6, 15), CFrame = cf * CFrame.new(0, 1.8, 0), Color = color, Material = M.Metal }, 120, 6)
					part(car, { Name = "Cabin", Size = Vector3.new(6, 2, 7), CFrame = cf * CFrame.new(0, 4, 1), Color = rgb(25, 30, 45), Material = M.Glass, Transparency = 0.3 })
					neon(car, Vector3.new(6, 0.4, 0.3), cf * CFrame.new(0, 1.8, -7.6), rgb(255, 230, 180))
				end
				if rng:NextNumber() < 0.25 then
					local x, z = cx - BLOCK / 2 - STREET / 2, cz + rng:NextNumber(-30, 30)
					for k = -1, 1 do
						destructible(props, { Name = "Barricade", Size = Vector3.new(7, 3.5, 1.6), CFrame = CFrame.new(x + k * 7.5, 2, z) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), Color = rgb(200, 140, 30), Material = M.Concrete }, 60, 4)
					end
				end
				if rng:NextNumber() < 0.22 then
					resourceNode(props, Vector3.new(cx - BLOCK / 2 + 6, 0.8, cz + rng:NextNumber(-30, 30)), if rng:NextNumber() < 0.6 then "scrap" else "rift_crystal", "neon_city", if rng:NextNumber() < 0.6 then rgb(150, 140, 120) else PURPLE, rng)
				end
			end
		end
	end
	-- Avenue lights.
	for _, x in ipairs(xs) do
		for z = ZS - 30, ZN + 30, -90 do
			part(props, { Name = "StreetLight", Size = Vector3.new(0.7, 12, 0.7), CFrame = CFrame.new(x + STREET / 2 - 1, 6.5, z), Color = DARK, Material = M.Metal })
			neon(props, Vector3.new(3, 0.5, 1), CFrame.new(x + STREET / 2 - 2, 12.5, z), NEONS[rng:NextInteger(1, #NEONS)], true, true)
		end
	end
	if tallestTop then
		marker("SecretArea", CFrame.new(tallestTop + Vector3.new(0, 4, 0)), Vector3.new(10, 6, 10), { SecretId = "skyline_cache", Zone = "neon_city" })
		marker("ChestSpawn", CFrame.new(tallestTop + Vector3.new(3, 2, 3)), nil, { Zone = "neon_city", Tier = 4 })
	end
	marker("ZoneVolume", CFrame.new(0, 100, -650), Vector3.new(940, 260, 640), { Zone = "neon_city" })
end

function Builders.whisperwood(Z: Instance, rng: Random)
	local def = Zones.Get("whisperwood")
	local C = def.Center
	local R = def.Radius
	local arena = Zones.Arenas.hollow_matriarch
	disc(Z, "ForestFloor", C, R, 0.15, 1, rgb(40, 62, 30), M.LeafyGrass)
	local TRUNK, LEAF, GLOW, SPORE = rgb(58, 40, 30), rgb(46, 84, 34), rgb(163, 230, 53), rgb(190, 242, 100)
	local trees = folder(Z, "Trees")
	local props = folder(Z, "Props")
	local function clear(p: Vector3): boolean
		local dArena = (Vector3.new(p.X, 0, p.Z) - Vector3.new(arena.Center.X, 0, arena.Center.Z)).Magnitude
		return dArena > arena.Radius + 8
	end
	local placed = 0
	for _ = 1, 260 do
		if placed >= 120 then
			break
		end
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * (R - 12)
		local p = polar(C, a, r, 0)
		-- Keep a path from Haven (east side) to the centre open.
		local onPath = math.abs(p.Z - C.Z) < 14 and p.X > C.X
		if clear(p) and not onPath then
			tree(trees, p, rng, TRUNK, LEAF, GLOW)
			placed += 1
		end
	end
	part(Z, { Name = "Path", Size = Vector3.new(R, 0.3, 16), CFrame = CFrame.new(C.X + R / 2, 0.3, C.Z), Color = rgb(70, 56, 40), Material = M.Mud })
	local function tierAt(p: Vector3): number
		local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(C.X, 0, C.Z)).Magnitude
		if d > R * 0.72 then
			return 1
		elseif d > R * 0.48 then
			return 2
		elseif d > R * 0.25 then
			return 3
		end
		return 4
	end
	-- Shrines (Shelter).
	for k = 0, 3 do
		local a = k / 4 * math.pi * 2 + 0.4
		local center = polar(C, a, R * 0.55, 0)
		if clear(center) then
			local m = Instance.new("Model")
			m.Name = "Shrine"
			m.Parent = props
			disc(m, "ShrineFloor", center, 13, 0.6, 1, rgb(90, 90, 100), M.Cobblestone)
			for i = 0, 5 do
				local pp = polar(center, i / 6 * math.pi * 2, 11, 7)
				part(m, { Name = "Pillar", Size = Vector3.new(2, 14, 2), CFrame = CFrame.new(pp), Color = rgb(110, 110, 120), Material = M.Marble })
			end
			part(m, { Name = "Canopy", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.5, 26, 26), CFrame = CFrame.new(center + Vector3.new(0, 14.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = rgb(70, 90, 60), Material = M.Grass })
			neon(m, Vector3.new(1.4, 1.4, 1.4), CFrame.new(center + Vector3.new(0, 4, 0)), SPORE, true)
			marker("Shelter", CFrame.new(center + Vector3.new(0, 7, 0)), Vector3.new(22, 14, 22), { Zone = "whisperwood" })
			marker("ChestSpawn", CFrame.new(center + Vector3.new(4, 2, 4)), nil, { Zone = "whisperwood", Tier = math.min(4, tierAt(center) + 1) })
		end
	end
	-- Spawns, chests, mushrooms, resources.
	for k = 1, 34 do
		local a = k / 34 * math.pi * 2 + rng:NextNumber(-0.08, 0.08)
		local r = rng:NextNumber(40, R - 20)
		local p = polar(C, a, r, 0)
		if clear(p) then
			marker("EnemySpawn", CFrame.new(p + Vector3.new(0, 3, 0)), nil, { Zone = "whisperwood", Tier = tierAt(p) })
		end
	end
	for _ = 1, 10 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(30, R - 20), 0)
		if clear(p) then
			marker("ChestSpawn", CFrame.new(p + Vector3.new(0, 2, 0)), nil, { Zone = "whisperwood", Tier = tierAt(p) })
		end
	end
	for _ = 1, 26 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(20, R - 10), 0)
		local s = rng:NextNumber(1.5, 3.5)
		local m = Instance.new("Model")
		m.Name = "GlowShroom"
		m.Parent = props
		part(m, { Name = "Stem", Size = Vector3.new(s * 0.4, s * 1.4, s * 0.4), CFrame = CFrame.new(p + Vector3.new(0, s * 0.7, 0)), Color = rgb(220, 220, 200), Material = M.SmoothPlastic })
		destructible(m, { Name = "Cap", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 1.8, s * 0.9, s * 1.8), CFrame = CFrame.new(p + Vector3.new(0, s * 1.45, 0)), Color = SPORE, Material = M.Neon, Transparency = 0.25, Light = { Color = SPORE, Brightness = 0.8, Range = 8 } }, 40, 3)
	end
	for _ = 1, 10 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(40, R - 20), 0)
		if clear(p) then
			resourceNode(props, p, if rng:NextNumber() < 0.7 then "bio_spore" else "rift_crystal", "whisperwood", if rng:NextNumber() < 0.7 then rgb(132, 204, 22) else PURPLE, rng)
		end
	end
	-- Heartwood secret.
	local hw = polar(C, 2.2, R * 0.2, 0)
	tree(trees, hw, rng, rgb(40, 30, 26), rgb(30, 60, 28), GLOW)
	marker("SecretArea", CFrame.new(hw + Vector3.new(0, 4, 0)), Vector3.new(12, 8, 12), { SecretId = "heartwood", Zone = "whisperwood" })
	marker("ChestSpawn", CFrame.new(hw + Vector3.new(3, 2, -3)), nil, { Zone = "whisperwood", Tier = 3 })
	-- Matriarch arena clearing.
	local A = arena.Center
	local am = Instance.new("Model")
	am.Name = "MatriarchArena"
	am.Parent = Z
	disc(am, "ArenaFloor", A, arena.Radius, 0.5, 1, rgb(54, 48, 40), M.Mud)
	disc(am, "ArenaRing", A, arena.Radius + 1.5, 0.4, 1, rgb(77, 124, 15), M.Neon).Transparency = 0.5
	for i = 0, 11 do
		local pp = polar(A, i / 12 * math.pi * 2, arena.Radius + 4, 0)
		local h = rng:NextNumber(10, 20)
		part(am, { Name = "Stone", Size = Vector3.new(3, h, 2), CFrame = CFrame.new(pp + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-8, 8))), Color = rgb(80, 80, 90), Material = M.Slate })
		neon(am, Vector3.new(0.4, h * 0.6, 0.4), CFrame.new(pp + Vector3.new(0, h * 0.5, 0)), GLOW, i % 3 == 0)
	end
	marker("BossArena", CFrame.new(A + Vector3.new(0, 4, 0)), Vector3.new(8, 8, 8), { BossId = "hollow_matriarch", Radius = arena.Radius, Zone = "whisperwood" })
	marker("ZoneVolume", CFrame.new(C.X, 100, C.Z), Vector3.new(R * 2, 300, R * 2), { Zone = "whisperwood" })
end

function Builders.ashen_wastes(Z: Instance, rng: Random)
	local def = Zones.Get("ashen_wastes")
	local C = def.Center
	local R = def.Radius
	local arena = Zones.Arenas.rift_colossus
	local SAND, ROCK, RUST, STEEL2, LAVA = rgb(150, 120, 90), rgb(96, 70, 56), rgb(130, 70, 40), rgb(90, 90, 100), rgb(249, 115, 22)
	disc(Z, "Sand", C, R, 0.15, 1, SAND, M.Sand)
	disc(Z, "Scorch", C, R * 0.5, 0.2, 1, rgb(70, 54, 46), M.Basalt)
	local props = folder(Z, "Props")
	local function clear(p: Vector3): boolean
		return (Vector3.new(p.X, 0, p.Z) - Vector3.new(arena.Center.X, 0, arena.Center.Z)).Magnitude > arena.Radius + 10
	end
	local function tierAt(p: Vector3): number
		local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(C.X, 0, C.Z)).Magnitude
		if d > R * 0.72 then
			return 1
		elseif d > R * 0.5 then
			return 2
		elseif d > R * 0.28 then
			return 3
		end
		return 4
	end
	-- Lava cracks.
	for _ = 1, 18 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(10, R * 0.55), 0)
		neon(props, Vector3.new(rng:NextNumber(1, 2.4), 0.3, rng:NextNumber(20, 60)), CFrame.new(p + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), LAVA, rng:NextNumber() < 0.3)
	end
	-- Mesas and rock spires.
	local mesaTop = nil
	for k = 1, 24 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(40, R - 20), 0)
		if clear(p) then
			local m = Instance.new("Model")
			m.Name = "Mesa"
			m.Parent = props
			local h = rng:NextNumber(14, 44)
			local w = rng:NextNumber(14, 30)
			part(m, { Name = "Rock", Size = Vector3.new(w, h, w * rng:NextNumber(0.7, 1.2)), CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Color = ROCK, Material = M.Sandstone })
			part(m, { Name = "Cap", Size = Vector3.new(w * 1.15, 3, w * 1.1), CFrame = CFrame.new(p + Vector3.new(0, h + 1.5, 0)), Color = ROCK:Lerp(SAND, 0.3), Material = M.Sandstone })
			if k == 1 or (mesaTop == nil and h > 30) then
				mesaTop = p + Vector3.new(0, h + 3, 0)
			end
		end
	end
	for _ = 1, 30 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(20, R - 8), 0)
		if clear(p) then
			rock(props, p, Vector3.new(rng:NextNumber(4, 10), rng:NextNumber(3, 8), rng:NextNumber(4, 10)), ROCK, M.Basalt, rng)
		end
	end
	-- Freighter wrecks with shelters.
	for idx = 0, 3 do
		local p = polar(C, idx / 4 * math.pi * 2 + 0.7, R * 0.6, 0)
		if clear(p) then
			local cf = CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
			shelterHut(props, cf, 22, 46, 18, if idx % 2 == 0 then RUST else STEEL2, LAVA, "ashen_wastes")
			for k = 1, 3 do
				destructible(props, { Name = "Crate", Size = Vector3.new(4, 4, 4), CFrame = cf * CFrame.new(rng:NextNumber(-14, 14), 2, -26 - k * 3), Color = if k % 2 == 0 then RUST else STEEL2, Material = M.CorrodedMetal }, 50, 3)
			end
			marker("ChestSpawn", cf * CFrame.new(0, 3, 14), nil, { Zone = "ashen_wastes", Tier = 2 + (idx % 2) })
		end
	end
	for k = 1, 34 do
		local p = polar(C, k / 34 * math.pi * 2 + rng:NextNumber(-0.08, 0.08), rng:NextNumber(40, R - 20), 0)
		if clear(p) then
			marker("EnemySpawn", CFrame.new(p + Vector3.new(0, 3, 0)), nil, { Zone = "ashen_wastes", Tier = tierAt(p) })
		end
	end
	for _ = 1, 9 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(30, R - 20), 0)
		if clear(p) then
			marker("ChestSpawn", CFrame.new(p + Vector3.new(0, 2, 0)), nil, { Zone = "ashen_wastes", Tier = tierAt(p) })
		end
	end
	for _ = 1, 10 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(30, R - 20), 0)
		if clear(p) then
			local ember = rng:NextNumber() < 0.5
			resourceNode(props, p, if ember then "ember_core" else "scrap", "ashen_wastes", if ember then LAVA else rgb(150, 140, 120), rng)
		end
	end
	if mesaTop then
		marker("SecretArea", CFrame.new(mesaTop + Vector3.new(0, 4, 0)), Vector3.new(12, 8, 12), { SecretId = "mesa_vault", Zone = "ashen_wastes" })
		marker("ChestSpawn", CFrame.new(mesaTop + Vector3.new(2, 2, 2)), nil, { Zone = "ashen_wastes", Tier = 4 })
	end
	-- Colossus arena: scorched basin ringed with broken pylons.
	local A = arena.Center
	local am = Instance.new("Model")
	am.Name = "ColossusArena"
	am.Parent = Z
	disc(am, "ArenaFloor", A, arena.Radius, 0.5, 1, rgb(50, 40, 36), M.Basalt)
	disc(am, "ArenaRing", A, arena.Radius + 1.5, 0.4, 1, LAVA, M.Neon).Transparency = 0.45
	for i = 0, 9 do
		local pp = polar(A, i / 10 * math.pi * 2, arena.Radius + 5, 0)
		local h = rng:NextNumber(14, 26)
		part(am, { Name = "Pylon", Size = Vector3.new(4, h, 4), CFrame = CFrame.new(pp + Vector3.new(0, h / 2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-10, 10)), 0, math.rad(rng:NextNumber(-10, 10))), Color = STEEL2, Material = M.CorrodedMetal })
		neon(am, Vector3.new(4.2, 0.6, 4.2), CFrame.new(pp + Vector3.new(0, h * 0.7, 0)), LAVA, i % 2 == 0)
	end
	marker("BossArena", CFrame.new(A + Vector3.new(0, 4, 0)), Vector3.new(8, 8, 8), { BossId = "rift_colossus", Radius = arena.Radius, Zone = "ashen_wastes" })
	marker("ZoneVolume", CFrame.new(C.X, 100, C.Z), Vector3.new(R * 2, 300, R * 2), { Zone = "ashen_wastes" })
end

function Builders.helix_labs(Z: Instance, rng: Random)
	local FLOOR_Y, CEIL_Y = -140, -108
	local H = CEIL_Y - FLOOR_Y
	local CX, CZ, CELL, N = 250, -700, 64, 5
	local X0, Z0 = CX - CELL * N / 2, CZ - CELL * N / 2
	local arena = Zones.Arenas.prototype_omega
	local A = arena.Center
	local WALL, FLOORC, TRIM, ALERT = rgb(196, 204, 214), rgb(58, 64, 76), CYAN, rgb(239, 68, 68)
	local spanX, spanZ = CELL * N + 20, CELL * N + 60
	local midZ = CZ - 20
	part(Z, { Name = "Floor", Size = Vector3.new(spanX, 2, spanZ), CFrame = CFrame.new(CX, FLOOR_Y - 1, midZ), Color = FLOORC, Material = M.DiamondPlate })
	part(Z, { Name = "Ceiling", Size = Vector3.new(spanX, 2, spanZ), CFrame = CFrame.new(CX, CEIL_Y + 1, midZ), Color = rgb(40, 44, 54), Material = M.Metal })
	for _, sx in ipairs({ -1, 1 }) do
		part(Z, { Name = "OuterWall", Size = Vector3.new(2, H, spanZ), CFrame = CFrame.new(CX + sx * spanX / 2, FLOOR_Y + H / 2, midZ), Color = WALL, Material = M.SmoothPlastic })
		part(Z, { Name = "OuterWall", Size = Vector3.new(spanX, H, 2), CFrame = CFrame.new(CX, FLOOR_Y + H / 2, midZ + sx * spanZ / 2), Color = WALL, Material = M.SmoothPlastic })
	end
	local function inArena(p: Vector3, pad: number): boolean
		return (Vector3.new(p.X, 0, p.Z) - Vector3.new(A.X, 0, A.Z)).Magnitude < arena.Radius + pad
	end
	-- Interior walls with doorways.
	local DOOR = 14
	for i = 1, N - 1 do
		for j = 0, N - 1 do
			-- wall along Z at x = X0 + i*CELL
			local x = X0 + i * CELL
			local zc = Z0 + j * CELL + CELL / 2
			if not inArena(Vector3.new(x, 0, zc), 10) then
				local seg = (CELL - DOOR) / 2
				for _, s in ipairs({ -1, 1 }) do
					part(Z, { Name = "Wall", Size = Vector3.new(1.6, H, seg), CFrame = CFrame.new(x, FLOOR_Y + H / 2, zc + s * (DOOR / 2 + seg / 2)), Color = WALL, Material = M.SmoothPlastic })
				end
				neon(Z, Vector3.new(1.8, 0.4, DOOR), CFrame.new(x, FLOOR_Y + 12, zc), TRIM, false, true)
			end
			-- wall along X at z = Z0 + i*CELL
			local z = Z0 + i * CELL
			local xc = X0 + j * CELL + CELL / 2
			if not inArena(Vector3.new(xc, 0, z), 10) then
				local seg = (CELL - DOOR) / 2
				for _, s in ipairs({ -1, 1 }) do
					part(Z, { Name = "Wall", Size = Vector3.new(seg, H, 1.6), CFrame = CFrame.new(xc + s * (DOOR / 2 + seg / 2), FLOOR_Y + H / 2, z), Color = WALL, Material = M.SmoothPlastic })
				end
				neon(Z, Vector3.new(DOOR, 0.4, 1.8), CFrame.new(xc, FLOOR_Y + 12, z), TRIM, false, true)
			end
		end
	end
	local hub = Vector3.new(CX, FLOOR_Y, CZ)
	local props = folder(Z, "Props")
	local reactorDone = false
	for i = 0, N - 1 do
		for j = 0, N - 1 do
			local c = Vector3.new(X0 + i * CELL + CELL / 2, FLOOR_Y, Z0 + j * CELL + CELL / 2)
			if not inArena(c, 0) then
				neon(props, Vector3.new(18, 0.3, 4), CFrame.new(c.X, CEIL_Y - 0.2, c.Z), rgb(220, 235, 255), true, rng:NextNumber() < 0.2)
				local d = (c - hub).Magnitude
				local isHub = d < 1
				if isHub then
					disc(props, "LiftPad", c, 8, FLOOR_Y + 0.3, 0.6, rgb(40, 44, 56), M.DiamondPlate)
					neon(props, Vector3.new(10, 0.3, 4), CFrame.new(c + Vector3.new(0, 0.4, -10)), rgb(74, 222, 128), true, true)
					marker("LabEntrance", CFrame.new(c + Vector3.new(0, 4, -10)), Vector3.new(10, 8, 4), { Destination = "neon_city", Direction = "Up", Zone = "helix_labs", Exit = Vector3.new(250, 4, -462) })
				else
					local tier = math.clamp(1 + math.floor(d / 60), 1, 4)
					if not reactorDone and tier >= 2 and rng:NextNumber() < 0.3 then
						reactorDone = true
						part(props, { Name = "Reactor", Shape = Enum.PartType.Cylinder, Size = Vector3.new(20, 10, 10), CFrame = CFrame.new(c + Vector3.new(0, 10, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = rgb(70, 80, 95), Material = M.Metal })
						neon(props, Vector3.new(22, 3, 3), CFrame.new(c + Vector3.new(0, 10, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(74, 222, 128), true)
						marker("Shelter", CFrame.new(c + Vector3.new(0, 15, 0)), Vector3.new(CELL - 6, 30, CELL - 6), { Zone = "helix_labs" })
					end
					marker("EnemySpawn", CFrame.new(c + Vector3.new(rng:NextNumber(-20, 20), 3, rng:NextNumber(-20, 20))), nil, { Zone = "helix_labs", Tier = tier })
					if rng:NextNumber() < 0.35 then
						marker("ChestSpawn", CFrame.new(c + Vector3.new(rng:NextNumber(-24, 24), 2, rng:NextNumber(-24, 24))), nil, { Zone = "helix_labs", Tier = math.min(4, tier + 1) })
					end
					if rng:NextNumber() < 0.5 then
						local tp = c + Vector3.new(rng:NextNumber(-22, 22), 0, rng:NextNumber(-22, 22))
						part(props, { Name = "TankBase", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 6, 6), CFrame = CFrame.new(tp + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = STEEL, Material = M.Metal })
						destructible(props, { Name = "Tank", Shape = Enum.PartType.Cylinder, Size = Vector3.new(9, 5, 5), CFrame = CFrame.new(tp + Vector3.new(0, 5.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = rgb(74, 222, 128), Material = M.Glass, Transparency = 0.55 }, 70, 6)
					end
					if rng:NextNumber() < 0.3 then
						local chrono = rng:NextNumber() < 0.5
						resourceNode(props, c + Vector3.new(rng:NextNumber(-20, 20), 0, rng:NextNumber(-20, 20)), if chrono then "chrono_fragment" else "scrap", "helix_labs", if chrono then rgb(45, 212, 191) else rgb(150, 140, 120), rng)
					end
				end
			end
		end
	end
	if not reactorDone then
		local c = Vector3.new(X0 + CELL / 2, FLOOR_Y, Z0 + CELL * (N - 0.5))
		marker("Shelter", CFrame.new(c + Vector3.new(0, 15, 0)), Vector3.new(CELL - 6, 30, CELL - 6), { Zone = "helix_labs" })
	end
	local archive = Vector3.new(X0 + CELL / 2, FLOOR_Y, Z0 + CELL / 2)
	part(props, { Name = "ArchiveTerminal", Size = Vector3.new(6, 6, 2), CFrame = CFrame.new(archive + Vector3.new(0, 3, -4)), Color = DARK, Material = M.Metal })
	neon(props, Vector3.new(5, 3.5, 0.2), CFrame.new(archive + Vector3.new(0, 3.6, -2.9)), TRIM, true, true)
	marker("SecretArea", CFrame.new(archive + Vector3.new(0, 4, 3)), Vector3.new(10, 8, 8), { SecretId = "helix_archive", Zone = "helix_labs" })
	-- Omega chamber.
	local am = Instance.new("Model")
	am.Name = "OmegaChamber"
	am.Parent = Z
	disc(am, "ChamberFloor", A, arena.Radius, FLOOR_Y + 0.4, 0.8, rgb(30, 34, 44), M.Metal)
	disc(am, "ChamberRing", A, arena.Radius + 1, FLOOR_Y + 0.3, 0.8, ALERT, M.Neon).Transparency = 0.4
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		part(am, { Name = "Conduit", Size = Vector3.new(2, H, 2), CFrame = CFrame.new(A.X + math.cos(a) * (arena.Radius - 10), FLOOR_Y + H / 2, A.Z + math.sin(a) * (arena.Radius - 10)), Color = rgb(50, 52, 64), Material = M.Metal })
		neon(am, Vector3.new(0.6, H - 4, 0.6), CFrame.new(A.X + math.cos(a) * (arena.Radius - 11), FLOOR_Y + H / 2, A.Z + math.sin(a) * (arena.Radius - 11)), ALERT, k % 2 == 0, true)
	end
	marker("BossArena", CFrame.new(A + Vector3.new(0, 4, 0)), Vector3.new(8, 8, 8), { BossId = "prototype_omega", Radius = arena.Radius, Zone = "helix_labs" })
	marker("ZoneVolume", CFrame.new(CX, FLOOR_Y + 16, midZ), Vector3.new(spanX + 20, 60, spanZ + 20), { Zone = "helix_labs" })
end

function Builders.rift_crater(Z: Instance, rng: Random)
	local def = Zones.Get("rift_crater")
	local C = def.Center
	local R = def.Radius
	local VOID, RIFT, BASALT = rgb(20, 14, 36), PURPLE, rgb(42, 38, 50)
	disc(Z, "CraterFloor", C, R + 50, 0.15, 1, BASALT, M.Basalt)
	disc(Z, "RiftCore", C, 26, 0.25, 1, VOID, M.Glass)
	disc(Z, "RiftGlow", C, 28, 0.2, 1, RIFT, M.Neon).Transparency = 0.35
	local props = folder(Z, "Props")
	-- Rim rocks.
	for i = 0, 39 do
		local a = i / 40 * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local p = polar(C, a, R + rng:NextNumber(18, 40), 0)
		local h = rng:NextNumber(10, 28)
		part(props, { Name = "RimRock", Size = Vector3.new(rng:NextNumber(14, 24), h, rng:NextNumber(10, 18)), CFrame = CFrame.new(p + Vector3.new(0, h / 2 - 2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-15, 15)), a, math.rad(rng:NextNumber(-15, 15))), Color = BASALT:Lerp(VOID, rng:NextNumber(0, 0.4)), Material = M.Basalt })
	end
	-- Crystal spires.
	for _ = 1, 18 do
		local p = polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(40, R + 10), 0)
		local h = rng:NextNumber(8, 22)
		local tilt = CFrame.Angles(math.rad(rng:NextNumber(-20, 20)), rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-20, 20)))
		destructible(props, { Name = "RiftCrystal", Size = Vector3.new(2.4, h, 2.4), CFrame = CFrame.new(p) * tilt * CFrame.new(0, h / 2 - 1, 0), Color = RIFT:Lerp(PINK, rng:NextNumber(0, 0.4)), Material = M.Neon, Transparency = 0.15, CastShadow = false }, 80, 4)
	end
	-- Ledge spire (secret).
	local spire = C + Vector3.new(0, 0, 14)
	part(props, { Name = "LedgeSpire", Size = Vector3.new(10, 70, 10), CFrame = CFrame.new(spire + Vector3.new(0, 35, -24)), Color = BASALT, Material = M.Basalt })
	part(props, { Name = "Ledge", Size = Vector3.new(14, 2, 14), CFrame = CFrame.new(C + Vector3.new(0, 71, 14)), Color = BASALT:Lerp(RIFT, 0.15), Material = M.Basalt })
	for k = 0, 6 do
		part(props, { Name = "Step", Size = Vector3.new(6, 1.5, 6), CFrame = CFrame.new(C + Vector3.new(math.cos(k * 0.9) * 16, 8 + k * 9, -10 + math.sin(k * 0.9) * 16)), Color = BASALT, Material = M.Basalt })
	end
	marker("SecretArea", CFrame.new(C + Vector3.new(0, 74, 14)), Vector3.new(12, 8, 12), { SecretId = "rift_ledge", Zone = "rift_crater" })
	marker("ChestSpawn", CFrame.new(C + Vector3.new(2, 73, 16)), nil, { Zone = "rift_crater", Tier = 4 })
	-- Bunkers (Shelter).
	for k = 0, 3 do
		local a = k / 4 * math.pi * 2 + math.pi / 4
		local p = polar(C, a, R - 18, 0)
		local cf = CFrame.lookAt(p, Vector3.new(C.X, 0, C.Z))
		shelterHut(props, cf, 20, 18, 12, rgb(50, 46, 62), RIFT, "rift_crater")
		marker("ChestSpawn", cf * CFrame.new(0, 2, 5), nil, { Zone = "rift_crater", Tier = 3 + (k % 2) })
	end
	for k = 1, 18 do
		local a = k / 18 * math.pi * 2
		local inner = k % 3 == 0
		local p = polar(C, a, if inner then rng:NextNumber(40, 70) else rng:NextNumber(90, R), 0)
		marker("EnemySpawn", CFrame.new(p + Vector3.new(0, 3, 0)), nil, { Zone = "rift_crater", Tier = if inner then 3 else (if k % 2 == 0 then 2 else 1) })
	end
	for _ = 1, 8 do
		local dust = rng:NextNumber() < 0.4
		resourceNode(props, polar(C, rng:NextNumber(0, 6.28), rng:NextNumber(50, R), 0), if dust then "cosmic_dust" else "void_essence", "rift_crater", if dust then rgb(196, 181, 253) else rgb(124, 58, 237), rng)
	end
	local arena = Zones.Arenas.void_sovereign
	marker("BossArena", CFrame.new(C.X, 4, C.Z), Vector3.new(8, 8, 8), { BossId = "void_sovereign", Radius = arena.Radius, Zone = "rift_crater" })
	marker("ZoneVolume", CFrame.new(C.X, 80, C.Z), Vector3.new((R + 60) * 2, 220, (R + 60) * 2), { Zone = "rift_crater" })
end

function Builders.fracture_ring(Z: Instance, rng: Random)
	local def = Zones.Get("fracture_ring")
	local C = def.Center
	local R = def.Radius
	local RED, STONE, DARK2 = rgb(239, 68, 68), rgb(70, 66, 78), rgb(28, 26, 34)
	disc(Z, "Surround", C, R + 40, 0.15, 1, rgb(60, 56, 66), M.Slate)
	disc(Z, "Ring", C, R, 0.6, 1, DARK2, M.Slate)
	for k = 1, 3 do
		disc(Z, "Line", C, k * 20, 0.65 + k * 0.01, 0.12, RED, M.Neon).Transparency = 0.55
	end
	disc(Z, "Centre", C, 8, 0.9, 1, STONE, M.Slate)
	for k = 1, 10 do
		local a = k / 10 * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		local p = polar(C, a, rng:NextNumber(22, R - 14), 0)
		local h = rng:NextNumber(3, 9)
		part(Z, { Name = "Slab", Size = Vector3.new(rng:NextNumber(8, 14), h, rng:NextNumber(5, 9)), CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), a, math.rad(rng:NextNumber(-12, 12))), Color = STONE, Material = M.Slate })
	end
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2
		local p = polar(C, a, R + 4, 0)
		local h = rng:NextNumber(16, 26)
		part(Z, { Name = "Pillar", Size = Vector3.new(4, h, 4), CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)), Color = STONE, Material = M.Slate })
		neon(Z, Vector3.new(4.2, 0.5, 4.2), CFrame.new(p + Vector3.new(0, h - 2, 0)), RED, k % 3 == 0, true)
	end
	local sign = part(Z, { Name = "ArenaSign", Size = Vector3.new(30, 5, 1.5), CFrame = CFrame.new(C + Vector3.new(0, 24, R + 6)), Color = DARK2, Material = M.Metal })
	signText(sign, "FRACTURE RING — PVP", RED, { Enum.NormalId.Front, Enum.NormalId.Back })
	marker("PvPZone", CFrame.new(C + Vector3.new(0, 20, 0)), Vector3.new(R * 2 - 4, 44, R * 2 - 4), { Zone = "fracture_ring", Radius = R - 2 })
	marker("ChestSpawn", CFrame.new(C + Vector3.new(0, 3, 0)), nil, { Zone = "fracture_ring", Tier = 2 })
	marker("ZoneVolume", CFrame.new(C + Vector3.new(0, 30, 0)), Vector3.new((R + 40) * 2, 80, (R + 40) * 2), { Zone = "fracture_ring" })
end

local SEEDS = { haven = 1101, neon_city = 1202, whisperwood = 1303, ashen_wastes = 1404, helix_labs = 1505, rift_crater = 1606, fracture_ring = 1707 }

------------------------------------------------------------------------------------------
-- Base ground (only when the whole world is fallback-built)
------------------------------------------------------------------------------------------

local function buildBase()
	local root = worldRoot()
	local base = folder(root, "Base")
	local B = Zones.WorldBounds or 1300
	-- Ground in four big plates (parts are limited to 2048 studs per axis).
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			part(base, { Name = "Ground", Size = Vector3.new(B + 40, 4, B + 40), CFrame = CFrame.new(sx * (B + 40) / 2, -2, sz * (B + 40) / 2), Color = rgb(52, 48, 58), Material = M.Ground })
		end
	end
	-- Boundary cliffs.
	local half = B + 100
	for i = 0, 3 do
		for _, sx in ipairs({ -1, 1 }) do
			local cf = CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(sx * half / 2, 50, -(B + 60))
			part(base, { Name = "Boundary", Size = Vector3.new(half, 100, 40), CFrame = cf, Color = rgb(60, 54, 66), Material = M.Rock })
		end
	end
	-- Paths from Haven's gates toward each zone.
	local paths = {
		{ Vector3.new(0, 0, -88), Vector3.new(0, 0, -340) },
		{ Vector3.new(88, 0, 0), Vector3.new(330, 0, 120) },
		{ Vector3.new(0, 0, 88), Vector3.new(0, 0, 690) },
		{ Vector3.new(-88, 0, 0), Vector3.new(-290, 0, 140) },
		{ Vector3.new(60, 0, -60), Vector3.new(370, 0, -230) },
	}
	for _, seg in ipairs(paths) do
		local a, b = seg[1], seg[2]
		local mid = (a + b) / 2
		local len = (b - a).Magnitude
		part(base, { Name = "Path", Size = Vector3.new(16, 0.3, len), CFrame = CFrame.lookAt(mid + Vector3.new(0, 0.1, 0), b + Vector3.new(0, 0.1, 0)), Color = rgb(78, 70, 64), Material = M.Pebble })
	end
end

------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------

function MapService:GetMarkers(tag: string, filter): { BasePart }
	local out = {}
	if type(tag) ~= "string" then
		return out
	end
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(workspace) then
			local ok = true
			if type(filter) == "table" then
				for k, v in pairs(filter) do
					if inst:GetAttribute(k) ~= v then
						ok = false
						break
					end
				end
			elseif type(filter) == "function" then
				local s, res = pcall(filter, inst)
				ok = s and res == true
			end
			if ok then
				table.insert(out, inst)
			end
		end
	end
	return out
end

function MapService:GetZoneVolume(zoneId: string): BasePart?
	local list = self:GetMarkers("ZoneVolume", { Zone = zoneId })
	return list[1]
end

function MapService:IsBuilt(): boolean
	return built
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function MapService:_retag(root: Instance)
	local markers = root:FindFirstChild("Markers")
	if not markers then
		return
	end
	for _, f in ipairs(markers:GetChildren()) do
		local tag = f.Name
		if table.find(MARKER_TAGS, tag) then
			for _, d in ipairs(f:GetDescendants()) do
				if d:IsA("BasePart") and not CollectionService:HasTag(d, tag) then
					CollectionService:AddTag(d, tag)
				end
			end
		end
	end
end

function MapService:_buildZone(id: string)
	local builder = Builders[id]
	if not builder then
		return
	end
	local Z = zoneFolder(id)
	local ok, err = pcall(builder, Z, Random.new(SEEDS[id] or 1000))
	if not ok then
		warn("[MapService] fallback build failed for " .. id .. ": " .. tostring(err))
	end
end

function MapService:_ensureZoneVolumes()
	for _, id in ipairs(Zones.List) do
		if #self:GetMarkers("ZoneVolume", { Zone = id }) == 0 then
			local def = Zones.Get(id)
			if def then
				local size = def.Size
				if def.Shape == "Circle" then
					size = Vector3.new(def.Radius * 2, def.Size.Y, def.Radius * 2)
				end
				marker("ZoneVolume", CFrame.new(def.Center + Vector3.new(0, size.Y / 2 - 20, 0)), size, { Zone = id })
			end
		end
	end
end

function MapService:Init(registry)
	self.Registry = registry
end

function MapService:Start()
	local existing = workspace:FindFirstChild("World")
	if existing then
		self:_retag(existing)
		local zones = existing:FindFirstChild("Zones")
		for _, id in ipairs(Zones.List) do
			if not (zones and zones:FindFirstChild(id)) then
				self:_buildZone(id)
			end
		end
	else
		for _, n in ipairs({ "Baseplate", "SpawnLocation" }) do
			local o = workspace:FindFirstChild(n)
			if o and o:IsA("BasePart") then
				o:Destroy()
			end
		end
		buildBase()
		for _, id in ipairs(Zones.List) do
			self:_buildZone(id)
		end
	end
	self:_ensureZoneVolumes()
	built = true
	workspace:SetAttribute("WorldReady", true)
end

return MapService
