--[[
	Modules/Gameplay/Projectiles (server)
	Server-simulated projectiles for player weapons, abilities, enemies and bosses.

	Projectiles.Fire(spec) -> id
	  spec = {
	    Owner = Player | Model,            the shooter (its character / model is never hit)
	    Team = "Player" | "Enemy",         Player team hits Enemies (+ Players when CanHit allows);
	                                       Enemy team hits Players + Decoys
	    Origin: Vector3, Direction: Vector3 (any length, normalised here),
	    Speed (studs/s), Gravity (studs/s^2 downward, 0 = straight), Radius (hit radius),
	    Lifetime (s), Pierce (extra targets after the first, 0 = stops on first hit),
	    Homing (0..1 turn strength), HomingTarget = Model?, Explode (AoE radius on impact/expiry, 0 = none),
	    Color: Color3?, Size: number?, Id: string? (FX id; generated when nil),
	    CanHit = function(target) -> boolean?   optional extra filter (CombatService uses it for PvP)
	    OnHit = function(target, position, isExplosion, projectile)   target = Targets entry
	                                       {Model, Humanoid, Root, Kind, Player?}; called once per target.
	                                       With Explode > 0 the directly hit target gets isExplosion=false,
	                                       every other target inside the blast gets isExplosion=true.
	    OnExpire = function(position)?     called once when the projectile ends (any reason)
	    Extra = table?                     merged into the FX Extra payload (e.g. {Kind="Arrow"})
	  }
	  The projectile table passed to OnHit exposes `Pierce` (remaining; OnHit may raise it) and `Data`
	  (spec.Data, free for the caller).

	Projectiles.FreezeIn(position, radius, seconds)  every live projectile inside stops in place for
	                                                 seconds, then resumes (time freeze rank 5)
	Projectiles.Count() -> number

	Simulation: fixed steps of Balance.Ranged.ProjectileStep on Heartbeat (at most 4 steps a frame),
	only while projectiles exist; world hits by raycast (Targets.WorldRayParams, cached 1 s), target
	hits by swept-sphere distance against one candidate list built per step. At most
	Balance.Ranged.MaxSimulatedProjectiles live at once (the oldest is ended to make room).

	FX (CombatFX, fired to players within 500 studs):
	  {Kind="Projectile", Source=owner model?, Pos=Origin, Dir=velocity, Extra={Id, Speed, Gravity,
	     Lifetime, Color, Size, Homing, Team, ...spec.Extra}}
	  {Kind="ProjectileEnd", Pos, Extra={Id, Explode (radius, 0 none), Hit (bool), Color}}
	  {Kind="ProjectileFreeze", Pos, Extra={Id, Duration}}  then a new "Projectile" with the same Id on resume
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Net = require(Shared:WaitForChild("Net"))
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local Targets = require(script.Parent:WaitForChild("Targets"))

local FX_RADIUS = 500
local HOMING_RANGE = 80
local MAX_STEPS_PER_FRAME = 4

local Projectiles = {}

local live = {} :: { any }
local heartbeatConn: RBXScriptConnection? = nil
local accumulator = 0
local nextId = 0

local rayParams: RaycastParams? = nil
local rayParamsAt = 0

local function worldParams(): RaycastParams
	local t = os.clock()
	if not rayParams or t - rayParamsAt > 1 then
		rayParams = Targets.WorldRayParams()
		rayParamsAt = t
	end
	return rayParams :: RaycastParams
end

local function ownerModel(owner: any): Model?
	if typeof(owner) == "Instance" then
		if owner:IsA("Player") then
			return (owner :: Player).Character
		elseif owner:IsA("Model") then
			return owner :: Model
		end
	end
	return nil
end

local function fireFX(pos: Vector3, payload)
	Net.FireNear(pos, FX_RADIUS, "CombatFX", payload)
end

local function startFX(p)
	local extra = {
		Id = p.Id,
		Speed = p.Velocity.Magnitude,
		Gravity = p.Gravity,
		Lifetime = p.Remaining,
		Color = p.Color,
		Size = p.Size,
		Homing = p.Homing,
		Team = p.Team,
		Explode = p.Explode,
	}
	if type(p.Extra) == "table" then
		for k, v in pairs(p.Extra) do
			if extra[k] == nil then
				extra[k] = v
			end
		end
	end
	fireFX(p.Position, { Kind = "Projectile", Source = ownerModel(p.Owner), Pos = p.Position, Dir = p.Velocity, Extra = extra })
end

-- Candidate targets per team, built once per simulation step.
local function buildCandidates()
	local enemies = Targets.Enemies()
	local players = Targets.PlayerTargets()
	local decoys = Targets.Decoys()
	local playerTeam = table.clone(enemies)
	for _, e in ipairs(players) do
		table.insert(playerTeam, e)
	end
	local enemyTeam = table.clone(players)
	for _, e in ipairs(decoys) do
		table.insert(enemyTeam, e)
	end
	return { Player = playerTeam, Enemy = enemyTeam }
end

local function validTarget(p, e): boolean
	if e.Model == p.OwnerModel or p.HitSet[e.Model] then
		return false
	end
	if e.Humanoid.Health <= 0 then
		return false
	end
	if p.CanHit then
		local ok, res = pcall(p.CanHit, e)
		if not ok or res == false then
			return false
		end
	end
	return true
end

local function safeCall(fn, ...)
	if type(fn) ~= "function" then
		return
	end
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[Projectiles] callback error: " .. tostring(err))
	end
end

local function finish(p, position: Vector3, hitSomething: boolean, candidates)
	if p.Dead then
		return
	end
	p.Dead = true
	if p.Explode > 0 and candidates then
		local r = p.Explode
		for _, e in ipairs(candidates) do
			if not p.HitSet[e.Model] and validTarget(p, e) then
				local d = (e.Root.Position - position).Magnitude
				if d <= r + Targets.BodyRadius(e) then
					p.HitSet[e.Model] = true
					safeCall(p.OnHit, e, position, true, p)
				end
			end
		end
	end
	fireFX(position, { Kind = "ProjectileEnd", Pos = position, Extra = { Id = p.Id, Explode = p.Explode, Hit = hitSomething, Color = p.Color } })
	safeCall(p.OnExpire, position)
end

local function pickHomingTarget(p, candidates)
	local best, bestScore = nil, math.huge
	local dir = if p.Velocity.Magnitude > 0 then p.Velocity.Unit else Vector3.new(0, 0, -1)
	for _, e in ipairs(candidates) do
		if validTarget(p, e) then
			local offset = e.Root.Position - p.Position
			local d = offset.Magnitude
			if d <= HOMING_RANGE and d > 0.1 then
				local facing = offset.Unit:Dot(dir)
				if facing > 0.2 then
					local score = d * (2 - facing)
					if score < bestScore then
						best, bestScore = e, score
					end
				end
			end
		end
	end
	return best and best.Model or nil
end

local function stepProjectile(p, dt: number, candidates, t: number)
	if p.FrozenUntil > t then
		return
	end
	if p.Resume then
		p.Resume = false
		startFX(p)
	end
	local list = candidates[p.Team] or {}

	-- Homing steer.
	if p.Homing > 0 then
		local target = p.HomingTarget
		if not target or not Targets.IsAlive(target) or p.HitSet[target] then
			target = pickHomingTarget(p, list)
			p.HomingTarget = target
		end
		local root = target and Targets.RootOf(target)
		if root then
			local speed = p.Velocity.Magnitude
			local desired = (root.Position - p.Position)
			if desired.Magnitude > 0.1 and speed > 0 then
				local turn = math.clamp(p.Homing * dt * 8, 0, 1)
				local newDir = p.Velocity.Unit:Lerp(desired.Unit, turn)
				if newDir.Magnitude > 1e-3 then
					p.Velocity = newDir.Unit * speed
				end
			end
		end
	end
	if p.Gravity ~= 0 then
		p.Velocity -= Vector3.new(0, p.Gravity * dt, 0)
	end

	local from = p.Position
	local delta = p.Velocity * dt
	local to = from + delta

	-- World collision.
	local worldHit = nil
	if delta.Magnitude > 1e-4 then
		worldHit = workspace:Raycast(from, delta, worldParams())
		if worldHit then
			to = worldHit.Position
		end
	end

	-- Target collision along the swept segment (closest first).
	local hits = {}
	for _, e in ipairs(list) do
		if validTarget(p, e) then
			local d, along = Targets.DistanceToSegment(e.Root.Position, from, to)
			if d <= p.Radius + Targets.BodyRadius(e) then
				table.insert(hits, { E = e, T = along })
			end
		end
	end
	table.sort(hits, function(a, b)
		return a.T < b.T
	end)
	for _, h in ipairs(hits) do
		local e = h.E
		local pos = from:Lerp(to, h.T)
		p.HitSet[e.Model] = true
		safeCall(p.OnHit, e, pos, false, p)
		p.HitCount += 1
		if p.Explode > 0 then
			finish(p, pos, true, list)
			return
		end
		if p.Pierce <= 0 then
			finish(p, pos, true, nil)
			return
		end
		p.Pierce -= 1
	end

	p.Position = to
	if worldHit then
		finish(p, worldHit.Position, p.HitCount > 0, list)
		return
	end
	p.Remaining -= dt
	if p.Remaining <= 0 then
		finish(p, p.Position, p.HitCount > 0, list)
	end
end

local function simulate(dt: number)
	accumulator = math.min(accumulator + dt, Balance.Ranged.ProjectileStep * MAX_STEPS_PER_FRAME)
	local stepTime = Balance.Ranged.ProjectileStep
	while accumulator >= stepTime do
		accumulator -= stepTime
		local t = os.clock()
		local candidates = buildCandidates()
		for _, p in ipairs(live) do
			if not p.Dead then
				local ok, err = pcall(stepProjectile, p, stepTime, candidates, t)
				if not ok then
					warn("[Projectiles] step error: " .. tostring(err))
					p.Dead = true
				end
			end
		end
		for i = #live, 1, -1 do
			if live[i].Dead then
				table.remove(live, i)
			end
		end
	end
	if #live == 0 and heartbeatConn then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
		accumulator = 0
	end
end

local function ensureRunning()
	if heartbeatConn then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(simulate, dt)
		if not ok then
			warn("[Projectiles] simulate error: " .. tostring(err))
		end
	end)
end

local function num(v: any, default: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return default
end

function Projectiles.Fire(spec): string?
	if type(spec) ~= "table" or typeof(spec.Origin) ~= "Vector3" or typeof(spec.Direction) ~= "Vector3" then
		return nil
	end
	local dir = spec.Direction
	if dir.Magnitude < 1e-4 then
		return nil
	end
	-- Cull the oldest when at the cap.
	local cap = Balance.Ranged.MaxSimulatedProjectiles
	while #live >= cap do
		local oldest = table.remove(live, 1)
		if oldest and not oldest.Dead then
			finish(oldest, oldest.Position, false, nil)
		end
	end
	nextId += 1
	local id = if type(spec.Id) == "string" then spec.Id else ("p" .. nextId)
	local speed = math.max(1, num(spec.Speed, 100))
	local owner = spec.Owner
	local p = {
		Id = id,
		Owner = owner,
		OwnerModel = ownerModel(owner),
		Team = if spec.Team == "Enemy" then "Enemy" else "Player",
		Position = spec.Origin,
		Velocity = dir.Unit * speed,
		Gravity = num(spec.Gravity, 0),
		Radius = math.max(0.1, num(spec.Radius, 0.6)),
		Remaining = math.max(0.05, num(spec.Lifetime, 1)),
		Pierce = math.max(0, math.floor(num(spec.Pierce, 0))),
		Homing = math.clamp(num(spec.Homing, 0), 0, 1),
		HomingTarget = if typeof(spec.HomingTarget) == "Instance" then spec.HomingTarget else nil,
		Explode = math.max(0, num(spec.Explode, 0)),
		Color = if typeof(spec.Color) == "Color3" then spec.Color else Color3.fromRGB(139, 92, 246),
		Size = math.max(0.1, num(spec.Size, 0.4)),
		CanHit = spec.CanHit,
		OnHit = spec.OnHit,
		OnExpire = spec.OnExpire,
		Extra = spec.Extra,
		Data = spec.Data,
		HitSet = {},
		HitCount = 0,
		FrozenUntil = 0,
		Resume = false,
		Dead = false,
	}
	table.insert(live, p)
	startFX(p)
	ensureRunning()
	return id
end

function Projectiles.FreezeIn(position: Vector3, radius: number, seconds: number)
	if typeof(position) ~= "Vector3" or type(radius) ~= "number" or type(seconds) ~= "number" or seconds <= 0 then
		return
	end
	local untilT = os.clock() + seconds
	for _, p in ipairs(live) do
		if not p.Dead and (p.Position - position).Magnitude <= radius then
			p.FrozenUntil = math.max(p.FrozenUntil, untilT)
			p.Resume = true
			fireFX(p.Position, { Kind = "ProjectileFreeze", Pos = p.Position, Extra = { Id = p.Id, Duration = seconds } })
		end
	end
end

function Projectiles.Count(): number
	return #live
end

-- Players leaving: their projectiles keep flying but no longer reference a missing character.
Players.PlayerRemoving:Connect(function(player)
	for _, p in ipairs(live) do
		if p.Owner == player then
			p.OwnerModel = nil
		end
	end
end)

return Projectiles
