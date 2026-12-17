--[[
	Targets (server)
	Hitbox and target helpers shared by every gameplay service.

	Folders
	  Targets.EnemyFolder() -> Folder          workspace.Enemies (enemies + bosses)
	  Targets.DecoyFolder() -> Folder          workspace.RiftDecoys (shadow clones)
	  Targets.FxFolder() -> Folder             workspace.RiftFX (server-side hazard parts)
	Classification
	  Targets.ModelOf(instance) -> Model?      the character / enemy model an instance belongs to
	  Targets.Classify(model) -> kind, player? kind ∈ "Player", "Enemy", "Boss", "Decoy", nil
	  Targets.HumanoidOf(model) -> Humanoid?, RootOf(model) -> BasePart?
	  Targets.IsAlive(model) -> boolean
	Queries (all return {Target} = {Model, Humanoid, Root, Kind, Player?, Distance})
	  Targets.Enemies(), Targets.PlayerTargets(), Targets.Decoys()
	  Targets.InRadius(pos, radius, filter)              filter = {Enemies, Players, Decoys, Exclude = {Model}}
	  Targets.InCone(originCFrame, range, angleDeg, filter, tolerance?)
	  Targets.InCapsule(a, b, radius, filter)
	  Targets.InBox(cframe, size, filter)                 GetPartBoundsInBox based (exact part overlap)
	World checks
	  Targets.InsideTagged(pos, tag) -> boolean           point inside any tagged box volume
	  Targets.InHaven(pos) -> boolean
	  Targets.IsSheltered(pos) -> boolean                 Shelter volume or Haven
	  Targets.GroundAt(pos, ignore?) -> Vector3?          raycast down for the ground point
	  Targets.WorldRayParams(extraIgnore?) -> RaycastParams   ignores characters, enemies, FX
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Zones = require(Shared:WaitForChild("Config"):WaitForChild("Zones"))

local Targets = {}

local enemyFolder: Folder? = nil
local decoyFolder: Folder? = nil
local fxFolder: Folder? = nil

local function folder(name: string): Folder
	local f = workspace:FindFirstChild(name)
	if f and f:IsA("Folder") then
		return f
	end
	local nf = Instance.new("Folder")
	nf.Name = name
	nf.Parent = workspace
	return nf
end

function Targets.EnemyFolder(): Folder
	if enemyFolder and enemyFolder.Parent then
		return enemyFolder
	end
	enemyFolder = folder("Enemies")
	return enemyFolder :: Folder
end

function Targets.DecoyFolder(): Folder
	if decoyFolder and decoyFolder.Parent then
		return decoyFolder
	end
	decoyFolder = folder("RiftDecoys")
	return decoyFolder :: Folder
end

function Targets.FxFolder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = folder("RiftFX")
	return fxFolder :: Folder
end

function Targets.HumanoidOf(model: Instance?): Humanoid?
	if not model then
		return nil
	end
	return model:FindFirstChildOfClass("Humanoid")
end

function Targets.RootOf(model: Instance?): BasePart?
	if not model then
		return nil
	end
	local r = model:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

function Targets.IsAlive(model: Instance?): boolean
	local hum = Targets.HumanoidOf(model)
	return hum ~= nil and hum.Health > 0 and model ~= nil and model.Parent ~= nil and Targets.RootOf(model) ~= nil
end

-- Walks up from any descendant to the model that owns a Humanoid.
function Targets.ModelOf(inst: Instance?): Model?
	local cur = inst
	while cur and cur ~= workspace do
		if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then
			return cur
		end
		cur = cur.Parent
	end
	return nil
end

function Targets.Classify(model: Instance?): (string?, Player?)
	if not model then
		return nil, nil
	end
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		return "Player", player
	end
	if CollectionService:HasTag(model, "Boss") then
		return "Boss", nil
	end
	if CollectionService:HasTag(model, "Enemy") then
		return "Enemy", nil
	end
	if CollectionService:HasTag(model, "Decoy") then
		return "Decoy", nil
	end
	return nil, nil
end

local function entry(model: Model, kind: string, player: Player?, origin: Vector3?)
	local hum = Targets.HumanoidOf(model)
	local root = Targets.RootOf(model)
	if not hum or not root or hum.Health <= 0 then
		return nil
	end
	return {
		Model = model,
		Humanoid = hum,
		Root = root,
		Kind = kind,
		Player = player,
		Distance = if origin then (root.Position - origin).Magnitude else 0,
	}
end

function Targets.Enemies(): { any }
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged("Enemy")) do
		if inst:IsA("Model") and inst:IsDescendantOf(workspace) then
			local kind = if CollectionService:HasTag(inst, "Boss") then "Boss" else "Enemy"
			local e = entry(inst, kind, nil, nil)
			if e then
				table.insert(out, e)
			end
		end
	end
	return out
end

function Targets.PlayerTargets(): { any }
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		if char and char.Parent then
			local e = entry(char, "Player", p, nil)
			if e then
				table.insert(out, e)
			end
		end
	end
	return out
end

function Targets.Decoys(): { any }
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged("Decoy")) do
		if inst:IsA("Model") and inst:IsDescendantOf(workspace) then
			local e = entry(inst, "Decoy", nil, nil)
			if e then
				table.insert(out, e)
			end
		end
	end
	return out
end

local function candidates(filter: any): { any }
	local list = {}
	if filter.Enemies then
		for _, e in ipairs(Targets.Enemies()) do
			table.insert(list, e)
		end
	end
	if filter.Players then
		for _, e in ipairs(Targets.PlayerTargets()) do
			table.insert(list, e)
		end
	end
	if filter.Decoys then
		for _, e in ipairs(Targets.Decoys()) do
			table.insert(list, e)
		end
	end
	if filter.Exclude then
		local ex = {}
		for _, m in ipairs(filter.Exclude) do
			ex[m] = true
		end
		local kept = {}
		for _, e in ipairs(list) do
			if not ex[e.Model] then
				table.insert(kept, e)
			end
		end
		list = kept
	end
	return list
end

-- Approximate body radius so big enemies are easier to hit.
local function bodyRadius(e): number
	local size = e.Root.Size
	return math.max(size.X, size.Z) * 0.5 + 0.5
end
Targets.BodyRadius = bodyRadius

function Targets.InRadius(pos: Vector3, radius: number, filter: any): { any }
	local out = {}
	for _, e in ipairs(candidates(filter)) do
		local d = (e.Root.Position - pos).Magnitude
		if d <= radius + bodyRadius(e) then
			e.Distance = d
			table.insert(out, e)
		end
	end
	table.sort(out, function(a, b)
		return a.Distance < b.Distance
	end)
	return out
end

-- Flat cone in front of originCFrame. angleDeg is the full arc.
function Targets.InCone(origin: CFrame, range: number, angleDeg: number, filter: any, tolerance: number?): { any }
	local out = {}
	local look = origin.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 1e-3 then
		flatLook = Vector3.new(0, 0, -1)
	end
	flatLook = flatLook.Unit
	local half = math.rad(math.min(360, angleDeg + (tolerance or 0)) / 2)
	for _, e in ipairs(candidates(filter)) do
		local offset = e.Root.Position - origin.Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local d = flat.Magnitude
		local r = bodyRadius(e)
		if d <= range + r and math.abs(offset.Y) <= math.max(8, range * 0.6) then
			local ok = d < r + 1.5 or half >= math.pi
			if not ok then
				local cos = flat.Unit:Dot(flatLook)
				ok = math.acos(math.clamp(cos, -1, 1)) <= half + math.atan2(r, math.max(d, 0.1))
			end
			if ok then
				e.Distance = d
				table.insert(out, e)
			end
		end
	end
	table.sort(out, function(a, b)
		return a.Distance < b.Distance
	end)
	return out
end

local function distToSegment(p: Vector3, a: Vector3, b: Vector3): (number, number)
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < 1e-6 then
		return (p - a).Magnitude, 0
	end
	local t = math.clamp((p - a):Dot(ab) / len2, 0, 1)
	return (p - (a + ab * t)).Magnitude, t
end
Targets.DistanceToSegment = distToSegment

function Targets.InCapsule(a: Vector3, b: Vector3, radius: number, filter: any): { any }
	local out = {}
	for _, e in ipairs(candidates(filter)) do
		local d, t = distToSegment(e.Root.Position, a, b)
		if d <= radius + bodyRadius(e) then
			e.Distance = t
			table.insert(out, e)
		end
	end
	table.sort(out, function(x, y)
		return x.Distance < y.Distance
	end)
	return out
end

-- Exact-ish box overlap using the physics broadphase (only enemy folder / characters / decoys).
function Targets.InBox(cf: CFrame, size: Vector3, filter: any): { any }
	local include = {}
	if filter.Enemies then
		table.insert(include, Targets.EnemyFolder())
	end
	if filter.Decoys then
		table.insert(include, Targets.DecoyFolder())
	end
	if filter.Players then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then
				table.insert(include, p.Character)
			end
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = include
	params.MaxParts = 400
	local seen = {}
	local exclude = {}
	if filter.Exclude then
		for _, m in ipairs(filter.Exclude) do
			exclude[m] = true
		end
	end
	local out = {}
	for _, part in ipairs(workspace:GetPartBoundsInBox(cf, size, params)) do
		local model = Targets.ModelOf(part)
		if model and not seen[model] and not exclude[model] then
			seen[model] = true
			local kind, player = Targets.Classify(model)
			if kind then
				local e = entry(model, kind, player, cf.Position)
				if e then
					table.insert(out, e)
				end
			end
		end
	end
	table.sort(out, function(x, y)
		return x.Distance < y.Distance
	end)
	return out
end

------------------------------------------------------------------------------------------
-- World checks
------------------------------------------------------------------------------------------

local function insidePart(part: BasePart, pos: Vector3): boolean
	local lp = part.CFrame:PointToObjectSpace(pos)
	local half = part.Size * 0.5
	return math.abs(lp.X) <= half.X and math.abs(lp.Y) <= half.Y and math.abs(lp.Z) <= half.Z
end

function Targets.InsideTagged(pos: Vector3, tag: string): boolean
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsA("BasePart") and insidePart(inst, pos) then
			return true
		end
	end
	return false
end

function Targets.InHaven(pos: Vector3): boolean
	local h = Zones.Haven
	local d = Vector3.new(pos.X - h.Center.X, 0, pos.Z - h.Center.Z).Magnitude
	return d <= h.Radius and pos.Y > h.Center.Y - 40
end

function Targets.IsSheltered(pos: Vector3): boolean
	return Targets.InHaven(pos) or Targets.InsideTagged(pos, "Shelter")
end

function Targets.WorldRayParams(extraIgnore: { Instance }?): RaycastParams
	local ignore: { Instance } = { Targets.EnemyFolder(), Targets.DecoyFolder(), Targets.FxFolder() }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local markers = workspace:FindFirstChild("World")
	local mk = markers and markers:FindFirstChild("Markers")
	if mk then
		table.insert(ignore, mk)
	end
	if extraIgnore then
		for _, i in ipairs(extraIgnore) do
			table.insert(ignore, i)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	return params
end

function Targets.GroundAt(pos: Vector3, params: RaycastParams?): Vector3?
	local rp = params or Targets.WorldRayParams()
	local result = workspace:Raycast(pos + Vector3.new(0, 30, 0), Vector3.new(0, -200, 0), rp)
	if result then
		return result.Position
	end
	return nil
end

-- Flat unit direction from a to b (falls back to -Z).
function Targets.FlatDir(a: Vector3, b: Vector3): Vector3
	local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	if d.Magnitude < 1e-3 then
		return Vector3.new(0, 0, -1)
	end
	return d.Unit
end

return Targets
