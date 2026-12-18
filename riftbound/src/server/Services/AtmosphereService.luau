--[[
	AtmosphereService (group W, Priority 60)
	Server-side ambience and destructible props (ARCHITECTURE §4, SERVER_API "AtmosphereService").

	Time of day: a CYCLE_SECONDS (20 min) loop on Lighting.ClockTime that is dusk-heavy: NIGHT_SHARE
	of the cycle runs 17:00 -> 06:00 (dusk, night, dawn), the rest runs 06:00 -> 17:00. Updated at 1 Hz
	(ClockTime replicates; clients interpolate their own lighting presets on top). Baseline Atmosphere /
	Bloom / ColorCorrection effects are created only when missing (fallback-built worlds).

	Destructible props (CollectionService tag "Destructible", attributes Health, Debris) on parts or models:
	  AtmosphereService:DamageProp(part, amount, player?) -> boolean (true when this hit broke it)
	  AtmosphereService:IsBroken(part) -> boolean
	  Breaking hides the prop (Transparency 1, no collision / query), throws `Debris` part chunks
	  (cleaned up by Debris), plays "PropBreak", fires CombatFX {Kind="PropBreak", Pos, Extra={Color, Size}},
	  and the prop is restored after RESPAWN_TIME seconds (deferred while a player stands inside it).
	  Hits flash the prop and play "ResourceHit". Per-player hit rate is capped.

	NeonFlicker tagged parts are flickered by the client; there is no server loop for them.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Net = require(Shared:WaitForChild("Net"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Targets = require(Modules:WaitForChild("Gameplay"):WaitForChild("Targets"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local AtmosphereService = {
	Name = "AtmosphereService",
	Priority = 60,
}

local CYCLE_SECONDS = 20 * 60
local NIGHT_SHARE = 0.75 -- fraction of the cycle spent between 17:00 and 06:00
local START_CLOCK = 18.2
local RESPAWN_TIME = 60
local MAX_DEBRIS = 8
local HIT_RATE = 12 -- per player per second
local MAX_HIT_DISTANCE = 40

local props = {} :: { [Instance]: any } -- tagged instance -> state
local cycleOffset = 0

------------------------------------------------------------------------------------------
-- Time of day
------------------------------------------------------------------------------------------

-- Phase 0..1 -> ClockTime. Night portion 17 -> 30 (wraps to 6), day portion 6 -> 17.
local function clockFor(phase: number): number
	local nightHours = 13
	local dayHours = 11
	if phase < NIGHT_SHARE then
		return (17 + nightHours * (phase / NIGHT_SHARE)) % 24
	end
	return 6 + dayHours * ((phase - NIGHT_SHARE) / (1 - NIGHT_SHARE))
end

local function phaseFor(clock: number): number
	local c = clock
	if c >= 17 or c < 6 then
		local h = if c >= 17 then c - 17 else c + 7
		return (h / 13) * NIGHT_SHARE
	end
	return NIGHT_SHARE + ((c - 6) / 11) * (1 - NIGHT_SHARE)
end

local function ensureEffects()
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atm = Instance.new("Atmosphere")
		atm.Density = 0.36
		atm.Offset = 0.15
		atm.Color = Color3.fromRGB(150, 120, 210)
		atm.Decay = Color3.fromRGB(70, 40, 120)
		atm.Glare = 0.4
		atm.Haze = 1.8
		atm.Parent = Lighting
		Lighting.Ambient = Color3.fromRGB(40, 32, 70)
		Lighting.OutdoorAmbient = Color3.fromRGB(70, 60, 110)
		Lighting.Brightness = 2.2
	end
	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.9
		bloom.Size = 30
		bloom.Threshold = 0.95
		bloom.Parent = Lighting
	end
	if not Lighting:FindFirstChildOfClass("ColorCorrectionEffect") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Contrast = 0.12
		cc.Saturation = 0.08
		cc.TintColor = Color3.fromRGB(235, 228, 255)
		cc.Parent = Lighting
	end
end

------------------------------------------------------------------------------------------
-- Destructible props
------------------------------------------------------------------------------------------

local function propParts(inst: Instance): { BasePart }
	if inst:IsA("BasePart") then
		return { inst }
	end
	local out = {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

local function propOf(inst: Instance?): Instance?
	local cur = inst
	while cur and cur ~= workspace do
		if props[cur] then
			return cur
		end
		cur = cur.Parent
	end
	return nil
end

local function register(inst: Instance)
	if props[inst] or not inst:IsDescendantOf(workspace) then
		return
	end
	if not (inst:IsA("BasePart") or inst:IsA("Model")) then
		return
	end
	local maxHealth = tonumber(inst:GetAttribute("Health")) or 50
	props[inst] = {
		Instance = inst,
		MaxHealth = math.max(1, maxHealth),
		Health = math.max(1, maxHealth),
		Broken = false,
		Saved = {} :: { [BasePart]: any },
	}
	inst.Destroying:Connect(function()
		props[inst] = nil
	end)
end

local function center(inst: Instance): (Vector3, Vector3, Color3)
	if inst:IsA("BasePart") then
		return inst.Position, inst.Size, inst.Color
	end
	local model = inst :: Model
	local cf, size = model:GetBoundingBox()
	local first = model:FindFirstChildWhichIsA("BasePart", true)
	return cf.Position, size, if first then first.Color else Color3.fromRGB(120, 120, 120)
end

function AtmosphereService:IsBroken(part: Instance?): boolean
	local inst = propOf(part)
	return inst ~= nil and props[inst].Broken == true
end

function AtmosphereService:_break(st)
	local inst = st.Instance
	st.Broken = true
	local pos, size, color = center(inst)
	for _, p in ipairs(propParts(inst)) do
		st.Saved[p] = { Transparency = p.Transparency, CanCollide = p.CanCollide, CanQuery = p.CanQuery, CanTouch = p.CanTouch }
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		for _, d in ipairs(p:GetChildren()) do
			if d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
				d.Enabled = false
			end
		end
	end
	local count = math.clamp(math.floor(tonumber(inst:GetAttribute("Debris")) or 4), 0, MAX_DEBRIS)
	local chunk = math.clamp(math.min(size.X, size.Y, size.Z) * 0.45, 0.5, 3)
	local material = if inst:IsA("BasePart") then inst.Material else Enum.Material.Concrete
	for _ = 1, count do
		local d = Instance.new("Part")
		d.Name = "PropDebris"
		d.Size = Vector3.new(chunk, chunk * 0.7, chunk * 0.9) * (0.6 + math.random() * 0.6)
		d.Color = color
		d.Material = material
		d.CanQuery = false
		d.CanTouch = false
		d.CastShadow = false
		d.CFrame = CFrame.new(pos + Vector3.new((math.random() - 0.5) * size.X * 0.6, (math.random() - 0.2) * size.Y * 0.5, (math.random() - 0.5) * size.Z * 0.6)) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		d.Parent = Targets.FxFolder()
		d.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 30, 15 + math.random() * 20, (math.random() - 0.5) * 30)
		d.AssemblyAngularVelocity = Vector3.new(math.random() * 10, math.random() * 10, math.random() * 10)
		pcall(function()
			d:SetNetworkOwner(nil)
		end)
		task.delay(2.5, function()
			if d.Parent then
				TweenService:Create(d, TweenInfo.new(1), { Transparency = 1 }):Play()
			end
		end)
		Debris:AddItem(d, 3.6)
	end
	Feedback.PlaySound("PropBreak", pos)
	Net.FireNear(pos, 250, "CombatFX", { Kind = "PropBreak", Pos = pos, Extra = { Color = color, Size = size } })
	task.delay(RESPAWN_TIME, function()
		self:_restore(st)
	end)
end

local function occupied(inst: Instance): boolean
	local pos, size = center(inst)
	local r = math.max(size.X, size.Z) * 0.6 + 2
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and (root.Position - pos).Magnitude <= r then
			return true
		end
	end
	return false
end

function AtmosphereService:_restore(st)
	local inst = st.Instance
	if not inst.Parent or props[inst] ~= st then
		return
	end
	if occupied(inst) then
		task.delay(5, function()
			self:_restore(st)
		end)
		return
	end
	for p, saved in pairs(st.Saved) do
		if p.Parent then
			p.CanCollide = saved.CanCollide
			p.CanQuery = saved.CanQuery
			p.CanTouch = saved.CanTouch
			p.Transparency = 1
			TweenService:Create(p, TweenInfo.new(0.8), { Transparency = saved.Transparency }):Play()
			for _, d in ipairs(p:GetChildren()) do
				if d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
					d.Enabled = true
				end
			end
		end
	end
	table.clear(st.Saved)
	st.Health = st.MaxHealth
	st.Broken = false
end

function AtmosphereService:DamageProp(part: Instance?, amount: number?, player: Player?): boolean
	if typeof(part) ~= "Instance" then
		return false
	end
	local inst = propOf(part)
	if not inst then
		if part:IsDescendantOf(workspace) and CollectionService:HasTag(part, "Destructible") then
			register(part)
			inst = part
		else
			return false
		end
	end
	local st = props[inst]
	if not st or st.Broken then
		return false
	end
	local n = tonumber(amount) or 0
	if n ~= n or n <= 0 then
		return false
	end
	local pos = center(inst)
	if player then
		if not Net.RateLimit(player, "DamageProp", HIT_RATE) then
			return false
		end
		local alive, _, _, root = Net.IsAlive(player)
		if not alive or not root then
			return false
		end
		local _, size = center(inst)
		if (root.Position - pos).Magnitude > MAX_HIT_DISTANCE + math.max(size.X, size.Y, size.Z) * 0.5 then
			return false
		end
	end
	st.Health -= n
	if st.Health <= 0 then
		self:_break(st)
		return true
	end
	Feedback.PlaySound("ResourceHit", pos, 0.7)
	for _, p in ipairs(propParts(inst)) do
		if p.Transparency < 1 then
			local original = p.Color
			p.Color = original:Lerp(Color3.new(1, 1, 1), 0.5)
			task.delay(0.08, function()
				if p.Parent and not st.Broken then
					p.Color = original
				end
			end)
		end
	end
	return false
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function AtmosphereService:Init(registry)
	self.Registry = registry
end

function AtmosphereService:Start()
	ensureEffects()
	local initial = Lighting.ClockTime
	if initial < 6 or initial >= 17 then
		cycleOffset = phaseFor(initial) * CYCLE_SECONDS
	else
		cycleOffset = phaseFor(START_CLOCK) * CYCLE_SECONDS
	end
	local startTime = os.clock()

	for _, inst in ipairs(CollectionService:GetTagged("Destructible")) do
		register(inst)
	end
	CollectionService:GetInstanceAddedSignal("Destructible"):Connect(function(inst)
		task.defer(register, inst)
	end)
	CollectionService:GetInstanceRemovedSignal("Destructible"):Connect(function(inst)
		props[inst] = nil
	end)

	task.spawn(function()
		while true do
			local elapsed = os.clock() - startTime + cycleOffset
			local phase = (elapsed % CYCLE_SECONDS) / CYCLE_SECONDS
			Lighting.ClockTime = clockFor(phase)
			task.wait(1)
		end
	end)
end

return AtmosphereService
