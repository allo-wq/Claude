-- World build step 5a: Helix Labs SHELL (underground). Run 05b right after this one.
-- Floor top at Y = -140, ceiling at Y = -108. Footprint x 90..410, z -880..-540
-- (5 x 5 grid of 64-stud rooms joined by doorways) plus the Prototype Omega chamber
-- centred at (330, -140, -820), radius 55. Re-runnable (replaces the whole helix_labs zone).
local Lib = require(game.ServerStorage.WorldBuildLib)
local Z = Lib.Zone("helix_labs")
local rng = Lib.Rng(505)

local FLOOR_Y = -140
local CEIL_Y = -108
local H = CEIL_Y - FLOOR_Y
local CX, CZ = 250, -700
local CELL = 64
local N = 5
local X0 = CX - CELL * N / 2 -- 90
local Z0 = CZ - CELL * N / 2 -- -860
local ARENA = Vector3.new(330, FLOOR_Y, -820)
local ARENA_R = 55

local WALL = Color3.fromRGB(196, 204, 214)
local WALL2 = Color3.fromRGB(150, 160, 175)
local FLOORC = Color3.fromRGB(58, 64, 76)
local TRIM = Color3.fromRGB(34, 211, 238)

local markers = workspace.World:FindFirstChild("Markers")
if markers then
	for _, m in ipairs(markers:GetDescendants()) do
		if m:IsA("BasePart") and m:GetAttribute("Zone") == "helix_labs" then m:Destroy() end
	end
end

local shell = Lib.Folder(Z, "Shell")

-- Floor + ceiling slabs (split in 4 so no part exceeds the size limit and lighting stays sane)
local W = CELL * N + 40
for sx = 0, 1 do
	for sz = 0, 1 do
		local cx = X0 - 20 + W / 4 + sx * W / 2
		local cz = Z0 - 40 + (W + 20) / 4 + sz * (W + 20) / 2
		Lib.Part(shell, {Name = "Floor", Size = Vector3.new(W / 2, 4, (W + 20) / 2), CFrame = CFrame.new(cx, FLOOR_Y - 2, cz), Color = FLOORC, Material = Enum.Material.DiamondPlate})
		Lib.Part(shell, {Name = "Ceiling", Size = Vector3.new(W / 2, 4, (W + 20) / 2), CFrame = CFrame.new(cx, CEIL_Y + 2, cz), Color = Color3.fromRGB(40, 44, 54), Material = Enum.Material.Metal})
	end
end

local function inArena(x: number, z: number, pad: number): boolean
	return Vector3.new(x - ARENA.X, 0, z - ARENA.Z).Magnitude < ARENA_R + pad
end

-- Wall segment along X or Z with an optional centred doorway (door width 14).
local function wallSegment(a: Vector3, b: Vector3, door: boolean)
	local dir = b - a
	local len = dir.Magnitude
	local mid = (a + b) / 2
	local look = CFrame.lookAt(Vector3.new(mid.X, FLOOR_Y + H / 2, mid.Z), Vector3.new(b.X, FLOOR_Y + H / 2, b.Z))
	if inArena(mid.X, mid.Z, 6) then return end
	if not door then
		Lib.Part(shell, {Name = "Wall", Size = Vector3.new(2, H, len), CFrame = look, Color = WALL, Material = Enum.Material.SmoothPlastic})
		Lib.Neon(shell, Vector3.new(2.2, 0.4, len), look * CFrame.new(0, -H / 2 + 3, 0), TRIM, false)
		return
	end
	local doorW = 14
	local side = (len - doorW) / 2
	for _, s in ipairs({-1, 1}) do
		local off = s * (doorW / 2 + side / 2)
		Lib.Part(shell, {Name = "Wall", Size = Vector3.new(2, H, side), CFrame = look * CFrame.new(0, 0, off), Color = WALL, Material = Enum.Material.SmoothPlastic})
		Lib.Neon(shell, Vector3.new(2.2, 0.4, side), look * CFrame.new(0, -H / 2 + 3, off), TRIM, false)
	end
	-- lintel above the doorway
	Lib.Part(shell, {Name = "Lintel", Size = Vector3.new(2, H - 16, doorW), CFrame = look * CFrame.new(0, 8, 0), Color = WALL2, Material = Enum.Material.Metal})
	Lib.Neon(shell, Vector3.new(2.4, 0.5, doorW), look * CFrame.new(0, -H / 2 + 16.2, 0), Color3.fromRGB(255, 160, 20), false)
end

-- Perimeter walls (solid)
local x1, z1 = X0 + CELL * N, Z0 + CELL * N
for i = 0, N - 1 do
	local a, b = X0 + i * CELL, X0 + (i + 1) * CELL
	wallSegment(Vector3.new(a, 0, Z0), Vector3.new(b, 0, Z0), false)
	wallSegment(Vector3.new(a, 0, z1), Vector3.new(b, 0, z1), false)
	local c, d = Z0 + i * CELL, Z0 + (i + 1) * CELL
	wallSegment(Vector3.new(X0, 0, c), Vector3.new(X0, 0, d), false)
	wallSegment(Vector3.new(x1, 0, c), Vector3.new(x1, 0, d), false)
end

-- Interior walls: every shared edge gets a doorway, except a few sealed ones for variety.
for i = 1, N - 1 do
	for j = 0, N - 1 do
		local x = X0 + i * CELL
		local za, zb = Z0 + j * CELL, Z0 + (j + 1) * CELL
		wallSegment(Vector3.new(x, 0, za), Vector3.new(x, 0, zb), rng:NextNumber() > 0.12)
		local z = Z0 + i * CELL
		local xa, xb = X0 + j * CELL, X0 + (j + 1) * CELL
		wallSegment(Vector3.new(xa, 0, z), Vector3.new(xb, 0, z), rng:NextNumber() > 0.12)
	end
end

-- Prototype Omega chamber: a circular reinforced ring that extends past the south wall.
local arena = Lib.Folder(Z, "OmegaChamber")
local SEG = 28
for k = 0, SEG - 1 do
	local a = (k + 0.5) / SEG * math.pi * 2
	local p = ARENA + Vector3.new(math.cos(a) * (ARENA_R + 3), 0, math.sin(a) * (ARENA_R + 3))
	-- leave two entrances: toward the lab centre (north-west) and east
	local toCentre = (Vector3.new(CX, FLOOR_Y, CZ) - ARENA).Unit
	local dirOut = (p - ARENA).Unit
	if dirOut:Dot(toCentre) < 0.95 and dirOut:Dot(Vector3.new(1, 0, 0)) < 0.97 then
		local cf = CFrame.lookAt(Vector3.new(p.X, FLOOR_Y + (H + 10) / 2, p.Z), Vector3.new(ARENA.X, FLOOR_Y + (H + 10) / 2, ARENA.Z))
		Lib.Part(arena, {Name = "ChamberWall", Size = Vector3.new((ARENA_R + 3) * 2 * math.pi / SEG + 0.6, H + 10, 3), CFrame = cf, Color = Color3.fromRGB(70, 76, 90), Material = Enum.Material.DiamondPlate})
		Lib.Neon(arena, Vector3.new((ARENA_R + 3) * 2 * math.pi / SEG + 0.6, 0.6, 3.2), cf * CFrame.new(0, -(H + 10) / 2 + 6, 0), Color3.fromRGB(244, 63, 94), k % 4 == 0)
	end
end
-- chamber floor extension + raised ceiling dome
Lib.Part(arena, {Name = "ChamberFloor", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, ARENA_R * 2 + 12, ARENA_R * 2 + 12), CFrame = CFrame.new(ARENA.X, FLOOR_Y - 2.05, ARENA.Z) * CFrame.Angles(0, 0, math.rad(90)),
	Color = Color3.fromRGB(30, 32, 40), Material = Enum.Material.DiamondPlate})
Lib.Part(arena, {Name = "ChamberCeiling", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, ARENA_R * 2 + 12, ARENA_R * 2 + 12), CFrame = CFrame.new(ARENA.X, CEIL_Y + 12, ARENA.Z) * CFrame.Angles(0, 0, math.rad(90)),
	Color = Color3.fromRGB(26, 28, 36), Material = Enum.Material.Metal})
for r = 1, 3 do
	Lib.Part(arena, {Name = "FloorRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, r * 30, r * 30), CFrame = CFrame.new(ARENA.X, FLOOR_Y + 0.05 + r * 0.01, ARENA.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(244, 63, 94), Material = Enum.Material.Neon, Transparency = 0.6 + r * 0.1, CanCollide = false, CastShadow = false})
end

return "Helix Labs shell built — now run 05b_helix_labs_rooms"
