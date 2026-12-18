--[[
	EventService (group G, Priority 50)
	Dimension events (ARCHITECTURE §7, Config/Events). Server gameplay only; W's client controller
	does lighting / particles / sounds from DimensionEvent and the CombatFX kinds below.

	Public API
	  EventService:GetActive() -> eventId?            only while an event is running (not during Warn)
	  EventService:GetActiveInfo() -> {Id, EndsAt, Phase}?   Warn or Active (EndsAt = phase end, server time)
	  EventService:StartEvent(id) -> boolean          ends any running event and starts `id` now (no warn)
	  EventService:StopEvent()                        ends the running event (rewards are given)
	  EventService.EventStarted / EventEnded  Signals (eventId)

	Schedule (Events.Schedule): first warning FirstDelay s after server start, then Interval after
	each event ends; WarnTime s of "Warn" before "Start"; weighted pick (Weight), never the same
	event twice in a row when NoRepeat; skipped while fewer than MinPlayers are online.
	Remote payload: DimensionEvent {Id, Phase = "Warn"/"Start"/"End", Duration, EndsAt}. Notify
	(Kind "Event") with WarnText / StartText / EndText.

	Gameplay (Params):
	  gravity_collapse    workspace.Gravity -> Gravity; pulses every PulseInterval: CombatFX
	                      "GravityPulseWarn" {Extra={Time}} then "GravityPulse" launching players (and
	                      enemies, not bosses) upward; JumpPower x JumpPowerMultiplier. Fall damage is
	                      disabled by CombatService while GetActive() == "gravity_collapse".
	  monster_invasion    waves every WaveInterval near players outside safe zones: portal
	                      (EnemyFX Spawn Shape "Portal", PortalTime) then invasion enemies targeting the
	                      player (EnemyService:SpawnEnemy opts Invasion/Target); XPMultiplier and
	                      BonusShardsPerKill are applied by EnemyService; DespawnOnEnd.
	  frozen_dimension    low-friction CustomPhysicalProperties on player HRPs, StatsService speed key
	                      "FrozenEvent", enemy global speed modifier, campfire warmth sources (CombatFX
	                      "WarmthSource" {Extra={Radius}}), frost damage + stacking slow when standing still
	                      for StillTime outside warmth (Haven is warm when HavenIsWarm).
	  reality_corruption  ZoneCount corrupted zones near players (CombatFX "CorruptionZone"
	                      {Extra={Radius, Lifetime, Telegraph}}) that drain DrainPercent max health per
	                      second; enemy global damage modifier; random glitch teleports of enemies in combat.
	  meteor_shower       telegraphed meteors near players (CombatFX "MeteorWarn" {Extra={Radius, Time}},
	                      "MeteorImpact" {Extra={Radius}}), AoE percent damage to players and enemies,
	                      Shelter / Haven protect; impacts may leave a meteor shard (touch -> RollDrop LootDropTable).
	  void_storm          damage over time outside Shelter volumes / Haven (VoidResist reduces it),
	                      telegraphed lightning (CombatFX "Lightning" {Extra={Radius, Telegraph}}), void wisps
	                      hunting exposed players (WispEnemyId); wisps despawn on end.
	Completion: every player alive at the end gets Formulas.EventReward(def, level) (XP, Shards, Cores
	via LootService:GiveRewardTable + RollDrop(DropTable)), QuestService:Track("EventSurvive", id, 1)
	and Counters.EventsSurvived += 1.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Events = require(Config:WaitForChild("Events"))
local Zones = require(Config:WaitForChild("Zones"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Gameplay = Modules:WaitForChild("Gameplay")
local Targets = require(Gameplay:WaitForChild("Targets"))
local Signal = require(Gameplay:WaitForChild("Signal"))
local EnemyAttacks = require(Gameplay:WaitForChild("EnemyAttacks"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local EventService = {
	Name = "EventService",
	Priority = 50,
}

EventService.EventStarted = Signal.new()
EventService.EventEnded = Signal.new()

local TICK = 0.25
local FX_RADIUS = 400

local rng = Random.new()

local phase = "Idle" -- "Idle" | "Warn" | "Active"
local currentId: string? = nil
local phaseEndsAt = 0 -- os.clock()
local phaseEndsServer = 0 -- workspace:GetServerTimeNow()
local phaseDuration = 0
local lastId: string? = nil
local runtime = nil -- per-event state table while Active

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

local function svc(self, name: string)
	return self.Registry and self.Registry[name]
end

local function alivePlayers(): { any }
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local alive, char, hum, root = Net.IsAlive(p)
		if alive and char and hum and root then
			table.insert(out, { Player = p, Character = char, Humanoid = hum, Root = root, Pos = root.Position })
		end
	end
	return out
end

local function inSafeZone(pos: Vector3): boolean
	if Targets.InHaven(pos) then
		return true
	end
	local zone = Zones.Get(Zones.FromPosition(pos))
	return zone ~= nil and zone.Safe == true
end

local function fireFX(pos: Vector3, payload)
	Net.FireNear(pos, FX_RADIUS, "CombatFX", payload)
end

local function fxPart(props): BasePart
	local p = Instance.new(props.Class or "Part") :: any
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = props.CanTouch == true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		if k ~= "Class" and k ~= "CanTouch" then
			p[k] = v
		end
	end
	p.Parent = Targets.FxFolder()
	return p
end

local function groundAt(pos: Vector3): Vector3
	return Targets.GroundAt(pos) or Vector3.new(pos.X, pos.Y - 3, pos.Z)
end

function EventService:_damagePercent(hum: Humanoid, percent: number, opts)
	local C = svc(self, "CombatService")
	if not C or percent <= 0 then
		return 0
	end
	local o = opts or {}
	o.Kind = o.Kind or "Environment"
	o.NoLifeSteal = true
	local ok, dealt = pcall(C.DealDamage, C, nil, hum, hum.MaxHealth * percent, o)
	return if ok then (tonumber(dealt) or 0) else 0
end

------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------

function EventService:GetActive(): string?
	if phase == "Active" then
		return currentId
	end
	return nil
end

function EventService:GetActiveInfo()
	if phase == "Idle" or not currentId then
		return nil
	end
	return { Id = currentId, EndsAt = phaseEndsServer, Phase = if phase == "Warn" then "Warn" else "Start" }
end

------------------------------------------------------------------------------------------
-- Event implementations
------------------------------------------------------------------------------------------

local Impl = {}

-- Gravity Collapse -------------------------------------------------------------------------

Impl.gravity_collapse = {}

function Impl.gravity_collapse.Start(self, rt, params)
	rt.NormalGravity = params.NormalGravity or 196.2
	workspace.Gravity = params.Gravity or 45
	rt.NextPulse = os.clock() + Util.RandomRange(params.PulseInterval, rng)
	rt.Jump = {}
	local mult = params.JumpPowerMultiplier or 1
	rt.ApplyCharacter = function(_player, char: Model)
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and mult ~= 1 and not rt.Jump[hum] then
			rt.Jump[hum] = { UseJumpPower = hum.UseJumpPower, JumpPower = hum.JumpPower, JumpHeight = hum.JumpHeight }
			hum.JumpPower *= mult
			hum.JumpHeight *= mult
		end
	end
end

function Impl.gravity_collapse.Tick(self, rt, params, now)
	if rt.PulseAt and now >= rt.PulseAt then
		rt.PulseAt = nil
		local up = params.PulseUpVelocity or 90
		local h = params.PulseRandomHorizontal or 20
		local function launch(model: Model)
			local a = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(0, h)
			EnemyAttacks.Impulse(model, Vector3.new(math.cos(a) * r, up, math.sin(a) * r), 0.18)
		end
		for _, e in ipairs(alivePlayers()) do
			if not Targets.InHaven(e.Pos) then
				launch(e.Character)
			end
		end
		if params.PulseAffectsEnemies then
			for _, e in ipairs(Targets.Enemies()) do
				if e.Kind ~= "Boss" then
					launch(e.Model)
				end
			end
		end
		Net.FireAll("CombatFX", { Kind = "GravityPulse", Extra = { Up = up } })
	end
	if now >= rt.NextPulse then
		rt.NextPulse = now + Util.RandomRange(params.PulseInterval, rng)
		local warn = params.PulseWarn or 1.5
		rt.PulseAt = now + warn
		Net.FireAll("CombatFX", { Kind = "GravityPulseWarn", Extra = { Time = warn } })
	end
end

function Impl.gravity_collapse.Stop(self, rt, _params)
	workspace.Gravity = rt.NormalGravity or 196.2
	for hum, saved in pairs(rt.Jump) do
		if hum.Parent then
			hum.JumpPower = saved.JumpPower
			hum.JumpHeight = saved.JumpHeight
		end
	end
end

-- Monster Invasion ------------------------------------------------------------------------

Impl.monster_invasion = {}

function Impl.monster_invasion.Start(self, rt, params)
	rt.NextWave = os.clock() + 4
	rt.Spawned = {} :: { [Model]: Player }
	rt.Pending = {} :: { [Player]: number }
end

function EventService:_invasionCount(rt, player: Player?): number
	local n = 0
	for m, p in pairs(rt.Spawned) do
		if m.Parent and Targets.IsAlive(m) then
			if player == nil or p == player then
				n += 1
			end
		else
			rt.Spawned[m] = nil
		end
	end
	if player then
		n += rt.Pending[player] or 0
	else
		for _, c in pairs(rt.Pending) do
			n += c
		end
	end
	return n
end

function Impl.monster_invasion.Tick(self, rt, params, now)
	if now < rt.NextWave then
		return
	end
	rt.NextWave = now + (params.WaveInterval or 22)
	local Enemy = svc(self, "EnemyService")
	local P = svc(self, "ProgressionService")
	if not Enemy then
		return
	end
	local total = self:_invasionCount(rt, nil)
	for _, e in ipairs(alivePlayers()) do
		if not (params.ExcludeSafeZones and inSafeZone(e.Pos)) then
			local have = self:_invasionCount(rt, e.Player)
			local want = math.min(Util.RandomInt(params.WaveSize.Min, params.WaveSize.Max, rng), (params.MaxPerPlayer or 9) - have, (params.MaxEnemies or 45) - total)
			if want > 0 then
				total += want
				local player = e.Player
				local level = 1
				if P then
					local ok, lvl = pcall(P.GetLevel, P, player)
					level = if ok then (tonumber(lvl) or 1) else 1
				end
				rt.Pending[player] = (rt.Pending[player] or 0) + want
				for _ = 1, want do
					local spot = Util.RandomPointInCircle(e.Pos, params.SpawnRadius.Min, params.SpawnRadius.Max, rng)
					local ground = groundAt(spot)
					if inSafeZone(ground) then
						rt.Pending[player] -= 1
						continue
					end
					local portalTime = params.PortalTime or 2.5
					Net.FireNear(ground, FX_RADIUS, "EnemyFX", { Kind = "Spawn", Pos = ground, Radius = 4, Duration = portalTime, Shape = "Portal" })
					Feedback.PlaySound("Portal", ground, 0.7)
					local pick = Util.WeightedPick(params.EnemyPool, "Weight", rng)
					task.delay(portalTime, function()
						rt.Pending[player] = math.max(0, (rt.Pending[player] or 1) - 1)
						if runtime ~= rt or not pick then
							return
						end
						local lvl = math.max(1, level + Util.RandomInt(params.LevelOffset.Min, params.LevelOffset.Max, rng))
						local ok, model = pcall(Enemy.SpawnEnemy, Enemy, pick.Id, ground, lvl, {
							Invasion = true,
							Target = player,
							Zone = Zones.FromPosition(ground),
							Leash = 260,
							NoDespawn = false,
						})
						if ok and model then
							rt.Spawned[model] = player
						end
					end)
				end
			end
		end
	end
end

function Impl.monster_invasion.Stop(self, rt, params)
	if not params.DespawnOnEnd then
		return
	end
	local Enemy = svc(self, "EnemyService")
	for m in pairs(rt.Spawned) do
		if m.Parent then
			if Enemy and Enemy.Despawn then
				pcall(Enemy.Despawn, Enemy, m)
			else
				m:Destroy()
			end
		end
	end
	table.clear(rt.Spawned)
end

-- Frozen Dimension ------------------------------------------------------------------------

Impl.frozen_dimension = {}

local function buildWarmth(pos: Vector3, radius: number): Model
	local m = Instance.new("Model")
	m.Name = "WarmthSource"
	local base = fxPart({ Name = "Stones", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.8, 6, 6), CFrame = CFrame.new(pos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(70, 66, 74), Material = Enum.Material.Slate, CanCollide = true })
	base.Parent = m
	for i = 0, 2 do
		local log = fxPart({ Name = "Log", Size = Vector3.new(0.8, 0.8, 4.5), CFrame = CFrame.new(pos + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, i * math.pi / 3, math.rad(8)), Color = Color3.fromRGB(92, 60, 36), Material = Enum.Material.Wood })
		log.Parent = m
	end
	local flame = fxPart({ Name = "Flame", Shape = Enum.PartType.Ball, Size = Vector3.new(2.2, 2.2, 2.2), CFrame = CFrame.new(pos + Vector3.new(0, 2.2, 0)), Color = Color3.fromRGB(255, 150, 60), Material = Enum.Material.Neon, Transparency = 0.25 })
	flame.Parent = m
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = math.min(40, radius * 1.4)
	light.Brightness = 3
	light.Shadows = false
	light.Parent = flame
	local fire = Instance.new("ParticleEmitter")
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 80, 30))
	fire.LightEmission = 1
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	fire.Lifetime = NumberRange.new(0.6, 1.1)
	fire.Speed = NumberRange.new(3, 6)
	fire.SpreadAngle = Vector2.new(15, 15)
	fire.EmissionDirection = Enum.NormalId.Top
	fire.Rate = 25
	fire.Parent = flame
	local ring = fxPart({ Name = "WarmthRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, radius * 2, radius * 2), CFrame = CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(255, 170, 90), Material = Enum.Material.Neon, Transparency = 0.85 })
	ring.Parent = m
	TweenService:Create(flame, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Size = Vector3.new(2.6, 2.9, 2.6) }):Play()
	m.PrimaryPart = base
	m.Parent = Targets.FxFolder()
	return m
end

function EventService:_addWarmth(rt, params, pos: Vector3): boolean
	local ws = params.WarmthSources
	for _, src in ipairs(rt.Sources) do
		if (src.Pos - pos).Magnitude < (ws.MinSpacing or 60) then
			return false
		end
	end
	if inSafeZone(pos) then
		return false
	end
	local ground = groundAt(pos)
	local model = buildWarmth(ground, ws.Radius or 18)
	table.insert(rt.Sources, { Pos = ground, Model = model })
	Net.FireAll("CombatFX", { Kind = "WarmthSource", Pos = ground, Extra = { Radius = ws.Radius or 18 } })
	return true
end

function Impl.frozen_dimension.Start(self, rt, params)
	rt.Sources = {}
	rt.Saved = {} :: { [BasePart]: any }
	rt.Track = {} :: { [Player]: { Last: Vector3?, Still: number, Stacks: number } }
	rt.NextCheck = os.clock() + (params.CheckInterval or 1)
	rt.NextWarmth = os.clock() + 1
	local physical = PhysicalProperties.new(params.Density or 0.7, params.Friction or 0.04, params.Elasticity or 0, params.FrictionWeight or 100, 1)
	local S = svc(self, "StatsService")
	rt.ApplyCharacter = function(player: Player, char: Model)
		local root = char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and not rt.Saved[root] then
			rt.Saved[root] = { Props = root.CustomPhysicalProperties }
			root.CustomPhysicalProperties = physical
		end
		if S then
			pcall(S.SetSpeedMultiplier, S, player, "FrozenEvent", params.WalkSpeedMultiplier or 0.75)
		end
	end
	local Enemy = svc(self, "EnemyService")
	if Enemy then
		Enemy:SetGlobalModifier("frozen_dimension", { SpeedMultiplier = params.EnemySpeedMultiplier or 0.85 })
	end
end

function EventService:_isWarm(rt, params, pos: Vector3): boolean
	if params.HavenIsWarm and Targets.InHaven(pos) then
		return true
	end
	local r = params.WarmthSources.Radius or 18
	for _, src in ipairs(rt.Sources) do
		if (src.Pos - pos).Magnitude <= r then
			return true
		end
	end
	return false
end

function Impl.frozen_dimension.Tick(self, rt, params, now)
	local ws = params.WarmthSources
	if now >= rt.NextWarmth then
		rt.NextWarmth = now + 3
		local players = alivePlayers()
		if #rt.Sources < (ws.Count or 10) and #players > 0 then
			for _ = 1, 3 do
				local e = players[rng:NextInteger(1, #players)]
				local center = if ws.SpawnNearPlayers then e.Pos else Vector3.zero
				local p = Util.RandomPointInCircle(center, 20, (ws.MinSpacing or 60) * 1.2, rng)
				if self:_addWarmth(rt, params, p) then
					break
				end
			end
		end
	end
	if now < rt.NextCheck then
		return
	end
	local interval = params.CheckInterval or 1
	rt.NextCheck = now + interval
	local C = svc(self, "CombatService")
	local seen = {}
	for _, e in ipairs(alivePlayers()) do
		local player = e.Player
		seen[player] = true
		local tr = rt.Track[player]
		if not tr then
			tr = { Last = e.Pos, Still = 0, Stacks = 0 }
			rt.Track[player] = tr
		end
		local moved = if tr.Last then (e.Pos - tr.Last).Magnitude else math.huge
		tr.Last = e.Pos
		if moved >= (params.MoveThreshold or 2.5) or self:_isWarm(rt, params, e.Pos) then
			tr.Still = 0
			tr.Stacks = 0
		else
			tr.Still += interval
			if tr.Still >= (params.StillTime or 2.5) then
				tr.Stacks = math.min(params.FrostSlowStacks or 3, tr.Stacks + 1)
				self:_damagePercent(e.Humanoid, params.FrostDamagePercent or 0.035, { Position = e.Pos })
				if C and C.ApplyStatus then
					pcall(C.ApplyStatus, C, e.Character, "Slow", { Amount = 0.12 * tr.Stacks, Duration = interval * 2 })
				end
				Feedback.PlaySound("FrostTick", e.Root, 0.8)
				Net.FireClient(player, "CombatFX", { Kind = "Frostbite", Source = e.Character, Pos = e.Pos, Extra = { Stacks = tr.Stacks } })
			end
		end
	end
	for p in pairs(rt.Track) do
		if not seen[p] then
			rt.Track[p] = nil
		end
	end
end

function Impl.frozen_dimension.Stop(self, rt, _params)
	for root, saved in pairs(rt.Saved) do
		if root.Parent then
			root.CustomPhysicalProperties = saved.Props
		end
	end
	local S = svc(self, "StatsService")
	if S then
		for _, p in ipairs(Players:GetPlayers()) do
			pcall(S.SetSpeedMultiplier, S, p, "FrozenEvent", nil)
		end
	end
	local Enemy = svc(self, "EnemyService")
	if Enemy then
		Enemy:SetGlobalModifier("frozen_dimension", nil)
	end
	for _, src in ipairs(rt.Sources) do
		if src.Model.Parent then
			src.Model:Destroy()
		end
	end
end

-- Reality Corruption ----------------------------------------------------------------------

Impl.reality_corruption = {}

function Impl.reality_corruption.Start(self, rt, params)
	rt.Zones = {}
	rt.NextZone = os.clock() + 2
	rt.NextDrain = os.clock() + 0.5
	rt.NextGlitch = os.clock() + Util.RandomRange(params.GlitchInterval, rng)
	local Enemy = svc(self, "EnemyService")
	if Enemy then
		Enemy:SetGlobalModifier("reality_corruption", { DamageMultiplier = params.EnemyDamageMultiplier or 1.3 })
	end
end

function EventService:_spawnCorruption(rt, params, center: Vector3)
	local radius = params.ZoneRadius or 20
	local now = os.clock()
	local zone = {
		Pos = center,
		ActiveAt = now + (params.ZoneTelegraph or 2),
		EndsAt = now + (params.ZoneTelegraph or 2) + (params.ZoneLifetime or 18),
	}
	local disc = fxPart({ Name = "CorruptionZone", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, radius * 2, radius * 2), CFrame = CFrame.new(center + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(45, 212, 191), Material = Enum.Material.Neon, Transparency = 0.9 })
	TweenService:Create(disc, TweenInfo.new(params.ZoneTelegraph or 2), { Transparency = 0.55, Color = Color3.fromRGB(236, 72, 153) }):Play()
	zone.Part = disc
	Debris:AddItem(disc, zone.EndsAt - now + 0.5)
	table.insert(rt.Zones, zone)
	fireFX(center, { Kind = "CorruptionZone", Pos = center, Extra = { Radius = radius, Lifetime = params.ZoneLifetime or 18, Telegraph = params.ZoneTelegraph or 2 } })
	Feedback.PlaySound("Corruption", center, 0.8)
end

function Impl.reality_corruption.Tick(self, rt, params, now)
	-- Expire zones.
	for i = #rt.Zones, 1, -1 do
		local z = rt.Zones[i]
		if now >= z.EndsAt then
			if z.Part and z.Part.Parent then
				z.Part:Destroy()
			end
			table.remove(rt.Zones, i)
		end
	end
	-- Place new zones near players.
	if now >= rt.NextZone and #rt.Zones < (params.ZoneCount or 5) then
		rt.NextZone = now + 1.5
		local players = alivePlayers()
		local candidates = {}
		for _, e in ipairs(players) do
			if not inSafeZone(e.Pos) then
				table.insert(candidates, e)
			end
		end
		if #candidates > 0 then
			local e = candidates[rng:NextInteger(1, #candidates)]
			local p = Util.RandomPointInCircle(e.Pos, params.ZonePlacementRadius.Min, params.ZonePlacementRadius.Max, rng)
			local ground = groundAt(p)
			if not inSafeZone(ground) then
				self:_spawnCorruption(rt, params, ground)
			end
		end
	end
	-- Drain.
	if now >= rt.NextDrain then
		local dt = 0.5
		rt.NextDrain = now + dt
		local r = params.ZoneRadius or 20
		for _, e in ipairs(alivePlayers()) do
			for _, z in ipairs(rt.Zones) do
				if now >= z.ActiveAt then
					local d = e.Pos - z.Pos
					if Vector3.new(d.X, 0, d.Z).Magnitude <= r and math.abs(d.Y) < 14 then
						self:_damagePercent(e.Humanoid, (params.DrainPercent or 0.04) * dt, { Position = e.Pos, Kind = "Dot" })
						break
					end
				end
			end
		end
	end
	-- Glitch teleports.
	if now >= rt.NextGlitch then
		rt.NextGlitch = now + Util.RandomRange(params.GlitchInterval, rng)
		local Enemy = svc(self, "EnemyService")
		if Enemy and Enemy.GlitchTeleport then
			local list = Enemy:GetEnemies()
			for _, m in ipairs(list) do
				if Enemy:IsInCombat(m) and rng:NextNumber() < (params.GlitchChance or 0.35) then
					Enemy:GlitchTeleport(m, Util.RandomRange(params.GlitchDistance, rng))
				end
			end
		end
	end
end

function Impl.reality_corruption.Stop(self, rt, _params)
	local Enemy = svc(self, "EnemyService")
	if Enemy then
		Enemy:SetGlobalModifier("reality_corruption", nil)
	end
	for _, z in ipairs(rt.Zones) do
		if z.Part and z.Part.Parent then
			z.Part:Destroy()
		end
	end
end

-- Meteor Shower ---------------------------------------------------------------------------

Impl.meteor_shower = {}

function Impl.meteor_shower.Start(self, rt, params)
	rt.Next = {} :: { [Player]: number }
	rt.Active = 0
	rt.Shards = {}
end

function EventService:_spawnShard(rt, params, pos: Vector3)
	local shard = fxPart({ Name = "MeteorShard", Size = Vector3.new(1.4, 2.4, 1.4), CFrame = CFrame.new(pos + Vector3.new(0, 1.4, 0)) * CFrame.Angles(math.rad(15), rng:NextNumber(0, 6.28), math.rad(10)), Color = Color3.fromRGB(251, 146, 60), Material = Enum.Material.Neon, CanTouch = true })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(251, 146, 60)
	light.Range = 12
	light.Brightness = 2
	light.Parent = shard
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Color = ColorSequence.new(Color3.fromRGB(253, 186, 116))
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Lifetime = NumberRange.new(0.6, 1.2)
	sparkle.Speed = NumberRange.new(2, 4)
	sparkle.Rate = 12
	sparkle.Parent = shard
	TweenService:Create(shard, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { CFrame = shard.CFrame * CFrame.new(0, 0.6, 0) }):Play()
	local taken = false
	shard.Touched:Connect(function(hit)
		if taken then
			return
		end
		local model = Targets.ModelOf(hit)
		local player = model and Players:GetPlayerFromCharacter(model)
		if not player or not Net.IsAlive(player) then
			return
		end
		taken = true
		local L = svc(self, "LootService")
		if L then
			pcall(L.RollDrop, L, player, params.LootDropTable or "meteor_shard", shard.Position)
		end
		Feedback.PlaySound("Loot", shard.Position)
		shard:Destroy()
	end)
	Debris:AddItem(shard, params.LootLifetime or 25)
end

function EventService:_meteor(rt, params, target: Vector3)
	local radius = params.ImpactRadius or 12
	local t = params.TelegraphTime or 1.8
	rt.Active += 1
	fireFX(target, { Kind = "MeteorWarn", Pos = target, Extra = { Radius = radius, Time = t, FallHeight = params.FallHeight or 240 } })
	Feedback.PlaySound("Meteor", target, 0.6)
	task.delay(t, function()
		rt.Active = math.max(0, rt.Active - 1)
		if runtime ~= rt then
			return
		end
		fireFX(target, { Kind = "MeteorImpact", Pos = target, Extra = { Radius = radius } })
		Feedback.PlaySound("MeteorImpact", target)
		for _, e in ipairs(Targets.InRadius(target, radius, { Players = true })) do
			local sheltered = (params.ShelterProtects and Targets.InsideTagged(e.Root.Position, "Shelter")) or (params.HavenProtected and Targets.InHaven(e.Root.Position))
			if not sheltered then
				self:_damagePercent(e.Humanoid, params.DamagePercent or 0.22, { Knockback = params.Knockback, KnockbackDir = Targets.FlatDir(target, e.Root.Position), Position = e.Root.Position })
			end
		end
		for _, e in ipairs(Targets.InRadius(target, radius, { Enemies = true })) do
			if e.Kind ~= "Boss" then
				self:_damagePercent(e.Humanoid, params.EnemyDamagePercent or 0.3, { Position = e.Root.Position })
			end
		end
		if rng:NextNumber() < (params.LootChance or 0.35) then
			self:_spawnShard(rt, params, target)
		end
	end)
end

function Impl.meteor_shower.Tick(self, rt, params, now)
	for _, e in ipairs(alivePlayers()) do
		local p = e.Player
		local nextAt = rt.Next[p]
		if not nextAt then
			rt.Next[p] = now + Util.RandomRange(params.Interval, rng)
		elseif now >= nextAt then
			rt.Next[p] = now + Util.RandomRange(params.Interval, rng)
			if rt.Active < (params.MaxActive or 30) then
				local spot
				if rng:NextNumber() < (params.DirectHitChance or 0.2) then
					spot = e.Pos
				else
					spot = Util.RandomPointInCircle(e.Pos, 4, params.TargetRadius or 45, rng)
				end
				local ground = groundAt(spot)
				if not (params.HavenProtected and Targets.InHaven(ground)) then
					self:_meteor(rt, params, ground)
				end
			end
		end
	end
end

function Impl.meteor_shower.Stop(self, rt, _params) end

-- Void Storm ------------------------------------------------------------------------------

Impl.void_storm = {}

function Impl.void_storm.Start(self, rt, params)
	local now = os.clock()
	rt.NextTick = now + (params.TickInterval or 1)
	rt.NextLightning = now + Util.RandomRange(params.LightningInterval, rng)
	rt.NextWisps = now + 5
	rt.Wisps = {} :: { [Model]: boolean }
end

function EventService:_stormSafe(params, pos: Vector3): boolean
	if params.HavenSafe and Targets.InHaven(pos) then
		return true
	end
	for _, tag in ipairs(params.SafeTags or { "Shelter" }) do
		if Targets.InsideTagged(pos, tag) then
			return true
		end
	end
	return false
end

function Impl.void_storm.Tick(self, rt, params, now)
	local players = nil
	if now >= rt.NextTick then
		rt.NextTick = now + (params.TickInterval or 1)
		players = alivePlayers()
		local S = svc(self, "StatsService")
		for _, e in ipairs(players) do
			if not self:_stormSafe(params, e.Pos) then
				local pct = params.DamagePercent or 0.025
				if params.VoidResistApplies and S then
					local ok, stats = pcall(S.GetCombatStats, S, e.Player)
					if ok and type(stats) == "table" then
						pct *= 1 - math.clamp(tonumber(stats.VoidResist) or 0, 0, 0.9)
					end
				end
				self:_damagePercent(e.Humanoid, pct, { Kind = "Environment", Position = e.Pos })
			end
		end
	end
	if now >= rt.NextLightning then
		rt.NextLightning = now + Util.RandomRange(params.LightningInterval, rng)
		players = players or alivePlayers()
		local exposed = {}
		for _, e in ipairs(players) do
			if not self:_stormSafe(params, e.Pos) then
				table.insert(exposed, e)
			end
		end
		if #exposed > 0 then
			local e = exposed[rng:NextInteger(1, #exposed)]
			local spot = groundAt(Util.RandomPointInCircle(e.Pos, 0, 14, rng))
			local radius = params.LightningRadius or 9
			local tele = params.LightningTelegraph or 1.2
			fireFX(spot, { Kind = "Lightning", Pos = spot, Extra = { Radius = radius, Telegraph = tele } })
			task.delay(tele, function()
				if runtime ~= rt then
					return
				end
				Feedback.PlaySound("Thunder", spot)
				for _, t in ipairs(Targets.InRadius(spot, radius, { Players = true })) do
					if not self:_stormSafe(params, t.Root.Position) then
						self:_damagePercent(t.Humanoid, params.LightningDamagePercent or 0.15, { Position = t.Root.Position, Stun = 0.3 })
					end
				end
			end)
		end
	end
	if now >= rt.NextWisps then
		rt.NextWisps = now + (params.WispInterval or 12)
		local Enemy = svc(self, "EnemyService")
		if not Enemy then
			return
		end
		local count = 0
		for m in pairs(rt.Wisps) do
			if m.Parent and Targets.IsAlive(m) then
				count += 1
			else
				rt.Wisps[m] = nil
			end
		end
		players = players or alivePlayers()
		for _, e in ipairs(players) do
			if not self:_stormSafe(params, e.Pos) then
				local n = Util.RandomInt(params.WispsPerPlayer.Min, params.WispsPerPlayer.Max, rng)
				for _ = 1, n do
					if count >= (params.MaxWisps or 30) then
						return
					end
					local spot = groundAt(Util.RandomPointInCircle(e.Pos, params.WispSpawnRadius.Min, params.WispSpawnRadius.Max, rng))
					if not self:_stormSafe(params, spot) then
						local ok, m = pcall(Enemy.SpawnEnemy, Enemy, params.WispEnemyId or "void_wisp", spot, nil, {
							Zone = Zones.FromPosition(spot),
							Target = e.Player,
							Leash = 250,
						})
						if ok and m then
							rt.Wisps[m] = true
							count += 1
						end
					end
				end
			end
		end
	end
end

function Impl.void_storm.Stop(self, rt, params)
	if not params.DespawnWispsOnEnd then
		return
	end
	local Enemy = svc(self, "EnemyService")
	for m in pairs(rt.Wisps) do
		if m.Parent then
			if Enemy and Enemy.Despawn then
				pcall(Enemy.Despawn, Enemy, m)
			else
				m:Destroy()
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Flow
------------------------------------------------------------------------------------------

local function setPhase(newPhase: string, id: string?, duration: number)
	phase = newPhase
	currentId = id
	phaseDuration = duration
	phaseEndsAt = os.clock() + duration
	phaseEndsServer = workspace:GetServerTimeNow() + duration
end

function EventService:_pick(): string?
	local list = {}
	for _, id in ipairs(Events.List) do
		local def = Events.Get(id)
		if def and Impl[id] and not (Events.Schedule.NoRepeat and id == lastId and #Events.List > 1) then
			table.insert(list, { Id = id, Weight = def.Weight or 1 })
		end
	end
	local pick = Util.WeightedPick(list, "Weight", rng)
	return pick and pick.Id
end

function EventService:_warn(id: string)
	local def = Events.Get(id)
	if not def then
		return
	end
	local t = Events.Schedule.WarnTime or 20
	setPhase("Warn", id, t)
	Net.FireAll("DimensionEvent", { Id = id, Phase = "Warn", Duration = t, EndsAt = phaseEndsServer })
	Feedback.NotifyAll(def.WarnText or (def.Name .. " incoming!"), "Event", nil, 6)
end

function EventService:_start(id: string)
	local def = Events.Get(id)
	local impl = Impl[id]
	if not def or not impl then
		return false
	end
	local duration = math.floor(Util.RandomRange(def.Duration, rng) + 0.5)
	setPhase("Active", id, duration)
	lastId = id
	local rt: any = { Id = id, Params = def.Params, ApplyCharacter = nil }
	runtime = rt
	local ok, err = pcall(impl.Start, self, rt, def.Params)
	if not ok then
		warn("[EventService] " .. id .. " start failed: " .. tostring(err))
	end
	if rt.ApplyCharacter then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then
				pcall(rt.ApplyCharacter, p, p.Character)
			end
		end
	end
	Net.FireAll("DimensionEvent", { Id = id, Phase = "Start", Duration = duration, EndsAt = phaseEndsServer })
	Feedback.NotifyAll(def.StartText or def.Name, "Event", nil, 6)
	EventService.EventStarted:Fire(id)
	return true
end

function EventService:_giveRewards(def)
	local P = svc(self, "ProgressionService")
	local L = svc(self, "LootService")
	local Q = svc(self, "QuestService")
	local D = svc(self, "DataService")
	for _, e in ipairs(alivePlayers()) do
		local player = e.Player
		local ok, err = pcall(function()
			local level = if P then P:GetLevel(player) else 1
			local reward = Formulas.EventReward(def, level)
			if L and L.GiveRewardTable then
				L:GiveRewardTable(player, { XP = reward.XP, Shards = reward.Shards, Cores = reward.Cores }, "Event")
			elseif P then
				P:AwardXP(player, reward.XP, "Event")
				P:AwardShards(player, reward.Shards, "Event")
				if reward.Cores > 0 then
					P:AwardCores(player, reward.Cores, "Event")
				end
			end
			if L and reward.DropTable then
				L:RollDrop(player, reward.DropTable, e.Pos)
			end
			if Q then
				Q:Track(player, "EventSurvive", def.Id, 1)
			end
			if D then
				local profile = D:GetProfile(player)
				if profile and profile.Counters then
					profile.Counters.EventsSurvived = (profile.Counters.EventsSurvived or 0) + 1
					D:MarkDirty(player)
					D:Sync(player, "Counters")
				end
			end
			Feedback.Notify(player, string.format("Survived %s! +%s XP, +%s Shards", def.Name, Util.FormatNumber(reward.XP), Util.FormatNumber(reward.Shards)), "Success", nil, 5)
		end)
		if not ok then
			warn("[EventService] reward error: " .. tostring(err))
		end
	end
end

function EventService:_end(giveRewards: boolean)
	local id = currentId
	local rt = runtime
	local wasActive = phase == "Active"
	runtime = nil
	setPhase("Idle", nil, 0)
	if not id then
		return
	end
	local def = Events.Get(id)
	if wasActive and rt and Impl[id] then
		local ok, err = pcall(Impl[id].Stop, self, rt, rt.Params)
		if not ok then
			warn("[EventService] " .. id .. " stop failed: " .. tostring(err))
		end
	end
	Net.FireAll("DimensionEvent", { Id = id, Phase = "End", Duration = 0, EndsAt = workspace:GetServerTimeNow() })
	if def and wasActive then
		Feedback.NotifyAll(def.EndText or (def.Name .. " has ended."), "Event", nil, 5)
		if giveRewards then
			task.spawn(self._giveRewards, self, def)
		end
		EventService.EventEnded:Fire(id)
	end
	self._nextWarnAt = os.clock() + Util.RandomRange(Events.Schedule.Interval, rng)
end

function EventService:StartEvent(id: string): boolean
	if not Events.Get(id) or not Impl[id] then
		return false
	end
	if phase ~= "Idle" then
		self:_end(phase == "Active")
	end
	return self:_start(id)
end

function EventService:StopEvent()
	if phase ~= "Idle" then
		self:_end(phase == "Active")
	end
end

function EventService:_tick()
	local now = os.clock()
	if phase == "Idle" then
		if now >= (self._nextWarnAt or math.huge) then
			if #Players:GetPlayers() >= (Events.Schedule.MinPlayers or 1) then
				local id = self:_pick()
				if id then
					self:_warn(id)
				end
			else
				self._nextWarnAt = now + 15
			end
		end
	elseif phase == "Warn" then
		if now >= phaseEndsAt and currentId then
			self:_start(currentId)
		end
	elseif phase == "Active" then
		if now >= phaseEndsAt then
			self:_end(true)
			return
		end
		local rt = runtime
		local impl = currentId and Impl[currentId]
		if rt and impl then
			local ok, err = pcall(impl.Tick, self, rt, rt.Params, now)
			if not ok then
				warn("[EventService] " .. tostring(currentId) .. " tick error: " .. tostring(err))
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function EventService:Init(registry)
	self.Registry = registry
end

function EventService:Start()
	self._nextWarnAt = os.clock() + (Events.Schedule.FirstDelay or 180)
	local function onCharacter(player: Player, char: Model)
		task.defer(function()
			local rt = runtime
			if rt and rt.ApplyCharacter and phase == "Active" then
				char:WaitForChild("HumanoidRootPart", 5)
				if runtime == rt then
					pcall(rt.ApplyCharacter, player, char)
				end
			end
		end)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
		task.delay(6, function()
			if player.Parent == Players and phase ~= "Idle" and currentId then
				Net.FireClient(player, "DimensionEvent", {
					Id = currentId,
					Phase = if phase == "Warn" then "Warn" else "Start",
					Duration = phaseDuration,
					EndsAt = phaseEndsServer,
				})
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in ipairs(Players:GetPlayers()) do
		onPlayer(p)
	end
	game:BindToClose(function()
		if phase == "Active" and currentId == "gravity_collapse" then
			workspace.Gravity = Events.Get("gravity_collapse").Params.NormalGravity or 196.2
		end
	end)
	task.delay(10, function()
		if #CollectionService:GetTagged("Shelter") == 0 then
			warn("[EventService] no Shelter volumes tagged; only Haven protects from Void Storm / meteors")
		end
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(self._tick, self)
			if not ok then
				warn("[EventService] tick error: " .. tostring(err))
			end
		end
	end)
end

return EventService
