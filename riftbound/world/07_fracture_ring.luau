-- World build step 7: Fracture Ring (PvP arena). Centre (420, 0, -260), radius 70.
-- Inside the PvPZone box PvP is always on. Re-runnable (replaces itself).
local Lib = require(game.ServerStorage.WorldBuildLib)
local T = workspace.Terrain
local Z = Lib.Zone("fracture_ring")
local rng = Lib.Rng(707)

local C = Vector3.new(420, 0, -260)
local R = 70
local RED = Color3.fromRGB(239, 68, 68)
local RED2 = Color3.fromRGB(252, 165, 165)
local STONE = Color3.fromRGB(70, 66, 78)
local DARK = Color3.fromRGB(28, 26, 34)

local markers = workspace.World:FindFirstChild("Markers")
if markers then
	for _, m in ipairs(markers:GetDescendants()) do
		if m:IsA("BasePart") and m:GetAttribute("Zone") == "fracture_ring" then m:Destroy() end
	end
end

T:FillCylinder(CFrame.new(C.X, -1, C.Z), 2, R + 40, Enum.Material.Slate)

-- Arena floor: concentric cracked rings at slightly different heights.
local floor = Lib.Folder(Z, "Floor")
Lib.Part(floor, {Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, R * 2, R * 2), CFrame = CFrame.new(C + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = DARK, Material = Enum.Material.Slate})
for k = 1, 3 do
	Lib.Part(floor, {Name = "Line", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, k * 40, k * 40), CFrame = CFrame.new(C + Vector3.new(0, 1.02 + k * 0.01, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = RED, Material = Enum.Material.Neon, Transparency = 0.55, CanCollide = false, CastShadow = false})
end
Lib.Part(floor, {Name = "Centre", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 16, 16), CFrame = CFrame.new(C + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = STONE, Material = Enum.Material.Slate})
Lib.Neon(floor, Vector3.new(0.2, 12, 12), CFrame.new(C + Vector3.new(0, 1.62, 0)) * CFrame.Angles(0, 0, math.rad(90)), RED, true).Shape = Enum.PartType.Cylinder
-- raised fractured slabs (cover + verticality)
for k = 1, 10 do
	local a = k / 10 * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
	local r = rng:NextNumber(22, R - 14)
	local p = C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	local h = rng:NextNumber(3, 9)
	Lib.Part(floor, {Name = "Slab", Size = Vector3.new(rng:NextNumber(8, 14), h, rng:NextNumber(5, 9)),
		CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-12, 12)), a, math.rad(rng:NextNumber(-12, 12))), Color = STONE, Material = Enum.Material.Slate})
end

-- Broken colonnade around the ring with crimson braziers; four open gates.
local walls = Lib.Folder(Z, "Colonnade")
for k = 0, 23 do
	local a = k / 24 * math.pi * 2
	if k % 6 ~= 0 then
		local p = C + Vector3.new(math.cos(a) * (R + 4), 0, math.sin(a) * (R + 4))
		local h = rng:NextNumber() < 0.3 and rng:NextNumber(8, 14) or 22
		Lib.Part(walls, {Name = "Column", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 4, 4), CFrame = CFrame.new(p + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = STONE, Material = Enum.Material.Marble})
		if h > 20 then
			local brazier = Lib.Part(walls, {Name = "Brazier", Shape = Enum.PartType.Ball, Size = Vector3.new(2.4, 2.4, 2.4), CFrame = CFrame.new(p + Vector3.new(0, h + 1.2, 0)), Color = RED, Material = Enum.Material.Neon,
				CanCollide = false, CastShadow = false, Light = {Color = RED, Brightness = 2, Range = 22}, Tags = {"NeonFlicker"}})
			local fire = Instance.new("Fire"); fire.Color = RED; fire.SecondaryColor = RED2; fire.Size = 4; fire.Heat = 6
			fire.Parent = brazier
		end
	else
		-- gate arch
		local p = C + Vector3.new(math.cos(a) * (R + 4), 0, math.sin(a) * (R + 4))
		local cf = CFrame.lookAt(p, C)
		for _, s in ipairs({-1, 1}) do
			Lib.Part(walls, {Name = "GatePost", Size = Vector3.new(3, 20, 3), CFrame = cf * CFrame.new(s * 8, 10, 0), Color = DARK, Material = Enum.Material.Marble})
		end
		Lib.Part(walls, {Name = "GateTop", Size = Vector3.new(19, 3, 3), CFrame = cf * CFrame.new(0, 21.5, 0), Color = DARK, Material = Enum.Material.Marble})
		Lib.Neon(walls, Vector3.new(19.2, 0.5, 3.2), cf * CFrame.new(0, 19.8, 0), RED, true)
	end
end

-- Spectator terraces outside the ring (outside the PvP box so watchers are safe)
local stands = Lib.Folder(Z, "Stands")
for k = 0, 23 do
	if k % 6 ~= 0 then
		local a = (k + 0.5) / 24 * math.pi * 2
		for tier = 0, 2 do
			local r = R + 14 + tier * 6
			local p = C + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			Lib.Part(stands, {Name = "Step", Size = Vector3.new(r * 2 * math.pi / 24 + 0.5, 2 + tier * 2, 6), CFrame = CFrame.lookAt(p + Vector3.new(0, 1 + tier, 0), Vector3.new(C.X, 1 + tier, C.Z)),
				Color = tier % 2 == 0 and STONE or DARK, Material = Enum.Material.Slate})
		end
	end
end

-- Banner sign
local sign = Lib.Part(Z, {Name = "ArenaSign", Size = Vector3.new(30, 6, 1), CFrame = CFrame.lookAt(C + Vector3.new(0, 34, -(R + 6)), C + Vector3.new(0, 34, 0)), Color = DARK, Material = Enum.Material.Metal})
for _, face in ipairs({Enum.NormalId.Front, Enum.NormalId.Back}) do
	local sg = Instance.new("SurfaceGui"); sg.Face = face; sg.LightInfluence = 0; sg.PixelsPerStud = 30; sg.Parent = sign
	local tl = Instance.new("TextLabel"); tl.Size = UDim2.fromScale(1, 1); tl.BackgroundTransparency = 1; tl.Text = "FRACTURE RING · PVP"
	tl.TextScaled = true; tl.Font = Enum.Font.GothamBlack; tl.TextColor3 = RED; tl.Parent = sg
end

-- PvPZone box with a Radius attribute: gameplay treats it as the cylinder inside the box
-- (box corners would otherwise reach the spectator stands).
Lib.Marker("PvPZone", CFrame.new(C + Vector3.new(0, 20, 0)), Vector3.new(R * 2 - 4, 44, R * 2 - 4), {Zone = "fracture_ring", Radius = R - 2})
Lib.Marker("ChestSpawn", CFrame.new(C + Vector3.new(0, 3, 0)), nil, {Zone = "fracture_ring", Tier = 2})
Lib.Marker("ZoneVolume", CFrame.new(C + Vector3.new(0, 30, 0)), Vector3.new((R + 40) * 2, 80, (R + 40) * 2), {Zone = "fracture_ring"})
return "Fracture Ring built"
