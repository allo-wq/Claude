-- WorldBuildLib: helpers used by the world-build chunks (run in Studio edit mode).
-- Lives at ServerStorage.WorldBuildLib while building; the finished world is saved in
-- workspace.World so the game does not need this module at runtime.
local CollectionService = game:GetService("CollectionService")

local Lib = {}

local function root()
	local world = workspace:FindFirstChild("World")
	if not world then
		world = Instance.new("Folder")
		world.Name = "World"
		world.Parent = workspace
	end
	return world
end
Lib.Root = root

function Lib.Folder(parent: Instance, name: string): Instance
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

function Lib.Model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Clear and return a zone folder (so a chunk can be re-run safely).
function Lib.Zone(name: string): Instance
	local zones = Lib.Folder(root(), "Zones")
	local old = zones:FindFirstChild(name)
	if old then old:Destroy() end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = zones
	return f
end

local DEFAULTS = {
	Anchored = true,
	TopSurface = Enum.SurfaceType.Smooth,
	BottomSurface = Enum.SurfaceType.Smooth,
	Material = Enum.Material.SmoothPlastic,
}

-- Lib.Part(parent, {Size=, CFrame=, Color=, Material=, Name=, Shape=, ...})
function Lib.Part(parent: Instance, props: {[string]: any}): BasePart
	local class = props.Class or "Part"
	local p = Instance.new(class) :: any
	for k, v in pairs(DEFAULTS) do
		pcall(function() p[k] = v end)
	end
	for k, v in pairs(props) do
		if k ~= "Class" and k ~= "Tags" and k ~= "Attributes" and k ~= "Light" then
			p[k] = v
		end
	end
	if props.Tags then
		for _, t in ipairs(props.Tags) do CollectionService:AddTag(p, t) end
	end
	if props.Attributes then
		for k, v in pairs(props.Attributes) do p:SetAttribute(k, v) end
	end
	if props.Light then
		local l = Instance.new(props.Light.Class or "PointLight")
		l.Color = props.Light.Color or p.Color
		l.Brightness = props.Light.Brightness or 1.5
		l.Range = props.Light.Range or 14
		if props.Light.Face then (l :: any).Face = props.Light.Face end
		if props.Light.Angle then (l :: any).Angle = props.Light.Angle end
		l.Shadows = false
		l.Parent = p
	end
	p.Parent = parent
	return p
end

function Lib.Neon(parent: Instance, size: Vector3, cf: CFrame, color: Color3, light: boolean?): BasePart
	return Lib.Part(parent, {
		Name = "Neon", Size = size, CFrame = cf, Color = color,
		Material = Enum.Material.Neon, CanCollide = false, CastShadow = false,
		Light = light and {Color = color, Brightness = 2, Range = 16} or nil,
		Tags = {"NeonFlicker"},
	})
end

-- Invisible tagged marker for gameplay code (ARCHITECTURE §6).
function Lib.Marker(tag: string, cf: CFrame, size: Vector3?, attrs: {[string]: any}?): BasePart
	local markers = Lib.Folder(root(), "Markers")
	local folder = Lib.Folder(markers, tag)
	local p = Lib.Part(folder, {
		Name = tag, Size = size or Vector3.new(4, 1, 4), CFrame = cf,
		Transparency = 1, CanCollide = false, CanTouch = tag == "SecretArea" or tag == "LabEntrance",
		CanQuery = false, CastShadow = false, Tags = {tag}, Attributes = attrs,
	})
	return p
end

-- Ground height helper: raycast down onto terrain/parts.
function Lib.GroundY(x: number, z: number, fromY: number?): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local markers = root():FindFirstChild("Markers")
	params.FilterDescendantsInstances = markers and {markers} or {}
	local r = workspace:Raycast(Vector3.new(x, fromY or 400, z), Vector3.new(0, -800, 0), params)
	return r and r.Position.Y or 0
end

-- Deterministic RNG per chunk.
function Lib.Rng(seed: number): Random
	return Random.new(seed)
end

-- Simple box building: hollow shell with windows (used by city/labs).
function Lib.Tower(parent: Instance, base: CFrame, w: number, d: number, h: number, color: Color3, glow: Color3, rng: Random, ruined: boolean?)
	local m = Lib.Model(parent, "Tower")
	local floors = math.max(2, math.floor(h / 14))
	local fh = h / floors
	local mat = rng:NextNumber() < 0.5 and Enum.Material.Concrete or Enum.Material.Metal
	local topCut = ruined and rng:NextInteger(1, math.max(1, math.floor(floors / 3))) or 0
	for f = 0, floors - 1 - topCut do
		local y = f * fh
		-- slab
		Lib.Part(m, {Name = "Slab", Size = Vector3.new(w, 1.2, d), CFrame = base * CFrame.new(0, y + 0.6, 0), Color = color:Lerp(Color3.new(0, 0, 0), 0.25), Material = mat})
		-- four corner pillars
		for _, sx in ipairs({-1, 1}) do
			for _, sz in ipairs({-1, 1}) do
				Lib.Part(m, {Name = "Pillar", Size = Vector3.new(2.4, fh, 2.4), CFrame = base * CFrame.new(sx * (w / 2 - 1.2), y + fh / 2, sz * (d / 2 - 1.2)), Color = color, Material = mat})
			end
		end
		-- walls with window strips (glass + spandrel)
		local litFloor = rng:NextNumber() < 0.35
		for side = 0, 3 do
			local rot = CFrame.Angles(0, side * math.pi / 2, 0)
			local len = (side % 2 == 0) and w or d
			local off = (side % 2 == 0) and d / 2 or w / 2
			local cf = base * rot * CFrame.new(0, y + fh / 2, off - 0.5)
			Lib.Part(m, {Name = "Spandrel", Size = Vector3.new(len - 4.8, fh * 0.35, 1), CFrame = cf * CFrame.new(0, -fh * 0.3, 0), Color = color, Material = mat})
			if rng:NextNumber() < (ruined and 0.75 or 0.95) then
				Lib.Part(m, {Name = "Glass", Size = Vector3.new(len - 4.8, fh * 0.6, 0.4), CFrame = cf * CFrame.new(0, fh * 0.17, 0.2),
					Color = litFloor and glow or Color3.fromRGB(20, 24, 40), Material = litFloor and Enum.Material.Neon or Enum.Material.Glass,
					Transparency = litFloor and 0.55 or 0.35, CastShadow = false, CanCollide = true})
			end
		end
	end
	-- roof slab + antenna
	local topY = (floors - topCut) * fh
	Lib.Part(m, {Name = "Roof", Size = Vector3.new(w, 1.5, d), CFrame = base * CFrame.new(0, topY + 0.75, 0), Color = color:Lerp(Color3.new(0, 0, 0), 0.4), Material = mat})
	if not ruined and rng:NextNumber() < 0.6 then
		Lib.Part(m, {Name = "Antenna", Size = Vector3.new(0.6, 18, 0.6), CFrame = base * CFrame.new(w * 0.25, topY + 10, d * 0.2), Color = Color3.fromRGB(60, 60, 70), Material = Enum.Material.Metal})
		Lib.Neon(m, Vector3.new(1.2, 1.2, 1.2), base * CFrame.new(w * 0.25, topY + 19.5, d * 0.2), Color3.fromRGB(255, 40, 60), true)
	end
	-- neon trim
	Lib.Neon(m, Vector3.new(w + 0.4, 0.4, 0.4), base * CFrame.new(0, topY + 1.6, d / 2), glow, false)
	if ruined then
		-- rubble at the base
		for _ = 1, rng:NextInteger(3, 7) do
			local s = rng:NextNumber(2, 6)
			Lib.Part(m, {Name = "Rubble", Size = Vector3.new(s, s * 0.7, s * 1.2),
				CFrame = base * CFrame.new(rng:NextNumber(-w, w) * 0.8, s * 0.3, rng:NextNumber(-d, d) * 0.8) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), rng:NextNumber(0, 1)),
				Color = color:Lerp(Color3.new(0.3, 0.3, 0.3), 0.5), Material = Enum.Material.Concrete, Tags = {"Destructible"}, Attributes = {Health = 60, Debris = 4}})
		end
	end
	return m
end

return Lib
