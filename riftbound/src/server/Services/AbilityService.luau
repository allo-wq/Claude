--[[
	AbilityService (group G, Priority 30)
	The six rift abilities: validation, energy, cooldowns and server gameplay.

	Public API
	  AbilityService:GetCooldowns(player) -> {[abilityId] = endsAtServerTime}
	  AbilityService:Cast(player, abilityId, aim?) -> bool   same path as the remote (used for testing)

	Remote owned: UseAbility (C->S) abilityId: string, aim: Vector3?
	  aim: world point (Point / Direction targeting) or a unit direction (magnitude <= 1.01).
	  Checks: Config.Abilities entry exists, profile.Abilities[id].Unlocked, caster alive and not
	  stunned / frozen (rooted blocks void_dash), cooldown (void_dash rank 5 has 2 charges), energy.

	Numbers: rank values via Formulas.AbilityValue; damage = Formulas.AbilityDamage(base, level,
	AbilityPower); cooldown = Formulas.AbilityCooldown(id, rank, CooldownReduction); Duration values
	x AbilityDuration. Skill keystones: Overload (energy x1.2, damage x1.35, every 4th cast free),
	EchoCast (damaging abilities rift_explosion / gravity_control / void_dash: 20% chance to recast
	0.6 s later at 50% power, free; the void_dash echo re-cuts the same path without moving).
	AbilityKillRefund: a cast that kills refunds that fraction of its energy cost (once per cast).
	QuestService:Track("UseAbility", id, 1) on every successful cast.
	StateSync "Cooldowns" {[id] = endsAtServerTime} is sent after every cast and on profile load.

	AbilityFX payload {Id, Caster, Pos, Dir, Rank, Phase, Extra}; Phase order per FX.Phases:
	  void_dash       "Start" (Pos=origin, Dir, Extra={EndPos, Distance, Duration, AfterimageCount, Echo})
	                  "End" (Pos=destination, Extra={Hits={Vector3}})
	  energy_shield   "Start" (Extra={Amount, Duration, Radius, Reflect}) "Hit" (Extra={Absorbed, Remaining},
	                  at most 5/s) "End" (Extra={Reason, Radius, BreakDamage})
	  rift_explosion  "Charge" (Pos=point, Extra={Radius, Delay}) "Detonate" (Extra={Radius, BurnDuration,
	                  Aftershock (bool), Echo})
	  gravity_control "Pull" (Pos=point, Extra={Radius, Duration, Targets={Model}}) "Lift" (Extra={LiftHeight,
	                  Targets}) "Slam" (Extra={Radius})
	  shadow_clone    "Spawn" (Caster=owner character, Extra={Clones={Model}, Duration}) "Attack" (Caster=clone,
	                  Pos=target, Extra={Owner=owner character}) "Expire" (Caster=clone, Extra={Owner, Explode
	                  radius or 0})
	  time_freeze     "Start" (Extra={Radius, Duration, Targets={Model}}) "End" (Extra={Radius, Targets})
	Caster is the caster's character unless noted.

	Decoys (shadow clones): copies of the caster's character in Targets.DecoyFolder(), tag "Decoy",
	attributes Owner (UserId), TauntRadius, DamagePercent; Humanoid MaxHealth = caster MaxHealth x
	HealthPercent. A 5 Hz loop drives every clone: chase the nearest enemy within 45 studs (or
	follow the owner), attack in melee for owner Damage x DamagePercent through
	CombatService:DealDamage(clone, ...). Clones expire after Duration, on death, or when the owner
	dies / leaves; ExplodeDamage > 0 blasts radius 8 on expiry.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Balance = require(Config:WaitForChild("Balance"))
local SkillTree = require(Config:WaitForChild("SkillTree"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Gameplay = Modules:WaitForChild("Gameplay")
local Targets = require(Gameplay:WaitForChild("Targets"))
local Projectiles = require(Gameplay:WaitForChild("Projectiles"))

local AbilityService = {
	Name = "AbilityService",
	Priority = 30,
}

local FX_RADIUS = 300
local CAST_LOCK = 0.25
local CLONE_TICK = 0.2
local CLONE_AGGRO = 45
local CLONE_ATTACK_RANGE = 6
local CLONE_ATTACK_INTERVAL = 0.8
local CLONE_EXPLODE_RADIUS = 8
local SHIELD_HIT_FX_INTERVAL = 0.2

local rng = Random.new()

-- player -> {Cooldowns = {[id] = endsAtServerTime}, Charges = {[id] = {Count, NextAt}}, CastCount, LockUntil}
local states: { [Player]: any } = {}
-- clone model -> record
local clones: { [Model]: any } = {}
local cloneLoopRunning = false

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function isNum(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function flatUnit(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then
		return fallback
	end
	return f.Unit
end

local function getState(player: Player)
	local st = states[player]
	if not st then
		st = { Cooldowns = {}, Charges = {}, CastCount = 0, LockUntil = 0 }
		states[player] = st
	end
	return st
end

local function abilityFX(pos: Vector3, payload)
	Net.FireNear(pos, FX_RADIUS, "AbilityFX", payload)
end

-- Vertical / free velocity drive for lifts and boss pulls.
local function drive(root: BasePart, velocity: Vector3, duration: number)
	if root.Anchored then
		return
	end
	local old = root:FindFirstChild("RiftAbilityDrive")
	if old then
		old:Destroy()
	end
	local att = Instance.new("Attachment")
	att.Name = "RiftAbilityDrive"
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.VectorVelocity = velocity
	lv.MaxForce = math.max(1, root.AssemblyMass) * 5000
	lv.Parent = att
	att.Parent = root
	Debris:AddItem(att, duration)
end

------------------------------------------------------------------------------------------
-- Registry helpers
------------------------------------------------------------------------------------------

function AbilityService:_profile(player: Player)
	local DataService = self.Registry.DataService
	return DataService and DataService:GetProfile(player)
end

function AbilityService:_stats(player: Player)
	local StatsService = self.Registry.StatsService
	if StatsService then
		local ok, stats = pcall(StatsService.GetCombatStats, StatsService, player)
		if ok and stats then
			return stats
		end
	end
	local profile = self:_profile(player)
	if profile then
		return Formulas.CombatStatsFromProfile(profile)
	end
	return Formulas.ComputeCombatStats({ Level = 1 })
end

function AbilityService:_level(player: Player): number
	local ProgressionService = self.Registry.ProgressionService
	if ProgressionService then
		local ok, lvl = pcall(ProgressionService.GetLevel, ProgressionService, player)
		if ok and isNum(lvl) then
			return lvl
		end
	end
	local profile = self:_profile(player)
	return (profile and profile.Level) or 1
end

function AbilityService:_sendCooldowns(player: Player)
	Net.FireClient(player, "StateSync", "Cooldowns", self:GetCooldowns(player))
end

function AbilityService:GetCooldowns(player: Player)
	local st = getState(player)
	local t = serverNow()
	local out = {}
	for id, endsAt in pairs(st.Cooldowns) do
		if endsAt > t then
			out[id] = endsAt
		end
	end
	return out
end

------------------------------------------------------------------------------------------
-- Cast context helpers
------------------------------------------------------------------------------------------

-- ctx = {Player, Id, Rank, Char, Root, Stats, Level, Power (damage multiplier), EnergyCost, Killed, Echo}
function AbilityService:_value(ctx, key: string): any
	return Formulas.AbilityValue(ctx.Id, ctx.Rank, key)
end

function AbilityService:_damage(ctx, key: string): number
	local base = tonumber(self:_value(ctx, key)) or 0
	return Formulas.AbilityDamage(base, ctx.Level, ctx.Stats.AbilityPower or 1) * ctx.Power
end

function AbilityService:_duration(ctx, key: string): number
	return (tonumber(self:_value(ctx, key)) or 0) * (ctx.Stats.AbilityDuration or 1)
end

-- Targets the caster may hit around a point.
function AbilityService:_targetsIn(ctx, center: Vector3, radius: number)
	local CombatService = self.Registry.CombatService
	local out = {}
	if not CombatService then
		return out
	end
	for _, e in ipairs(Targets.InRadius(center, radius, { Enemies = true, Players = true, Exclude = { ctx.Char } })) do
		if CombatService:CanHitTarget(ctx.Player, e) then
			table.insert(out, e)
		end
	end
	return out
end

-- Deals ability damage and tracks kills for AbilityKillRefund.
function AbilityService:_hit(ctx, entry, amount: number, extra): number
	local CombatService = self.Registry.CombatService
	if not CombatService or amount <= 0 or entry.Humanoid.Health <= 0 then
		return 0
	end
	local opts = {
		Kind = "Ability",
		AbilityId = ctx.Id,
		Position = entry.Root.Position,
	}
	if extra then
		for k, v in pairs(extra) do
			opts[k] = v
		end
	end
	local dealt = CombatService:DealDamage(ctx.Player, entry.Humanoid, amount, opts)
	if dealt > 0 and entry.Humanoid.Health <= 0 and not ctx.Killed then
		ctx.Killed = true
		local refund = (ctx.Stats.AbilityKillRefund or 0) * ctx.EnergyCost
		local StatsService = self.Registry.StatsService
		if refund > 0 and StatsService then
			StatsService:GiveEnergy(ctx.Player, refund)
		end
	end
	return dealt
end

local function aimPoint(root: BasePart, aim: Vector3?, range: number): Vector3
	if aim and aim.Magnitude > 1.01 then
		local offset = aim - root.Position
		local flatOffset = Vector3.new(offset.X, 0, offset.Z)
		if flatOffset.Magnitude > range then
			flatOffset = flatOffset.Unit * range
		end
		local p = root.Position + flatOffset
		return Vector3.new(p.X, math.clamp(aim.Y, root.Position.Y - 40, root.Position.Y + 40), p.Z)
	end
	local dir = if aim and aim.Magnitude > 1e-3 then flatUnit(aim, root.CFrame.LookVector) else flatUnit(root.CFrame.LookVector, Vector3.new(0, 0, -1))
	return root.Position + dir * range * 0.6
end

local function aimDir(root: BasePart, aim: Vector3?): Vector3
	local look = flatUnit(root.CFrame.LookVector, Vector3.new(0, 0, -1))
	if not aim then
		return look
	end
	if aim.Magnitude <= 1.01 then
		return flatUnit(aim, look)
	end
	return flatUnit(aim - root.Position, look)
end

local function groundPoint(p: Vector3): Vector3
	local g = Targets.GroundAt(p)
	return if g then g else p
end

------------------------------------------------------------------------------------------
-- Cooldowns / charges
------------------------------------------------------------------------------------------

function AbilityService:_maxCharges(id: string, rank: number): number
	local c = Abilities.RankValue(id, rank, "Charges")
	return if isNum(c) and c > 1 then math.floor(c) else 1
end

-- Returns true when the ability can be cast now (refreshes charges).
function AbilityService:_ready(st, id: string, rank: number): boolean
	local t = serverNow()
	local max = self:_maxCharges(id, rank)
	if max <= 1 then
		return (st.Cooldowns[id] or 0) <= t
	end
	local ch = st.Charges[id]
	if not ch then
		ch = { Count = max, NextAt = 0 }
		st.Charges[id] = ch
	end
	while ch.NextAt > 0 and t >= ch.NextAt and ch.Count < max do
		ch.Count += 1
		if ch.Count < max then
			ch.NextAt += ch.Cooldown or 0
		else
			ch.NextAt = 0
		end
	end
	return ch.Count > 0
end

function AbilityService:_consume(st, id: string, rank: number, cooldown: number)
	local t = serverNow()
	local max = self:_maxCharges(id, rank)
	if max <= 1 then
		st.Cooldowns[id] = t + cooldown
		return
	end
	local ch = st.Charges[id]
	ch.Count -= 1
	ch.Cooldown = cooldown
	if ch.NextAt <= 0 then
		ch.NextAt = t + cooldown
	end
	-- The hotbar shows a cooldown only once every charge is spent.
	st.Cooldowns[id] = if ch.Count <= 0 then ch.NextAt else nil
	if ch.Count > 0 then
		local nextAt = ch.NextAt
		task.delay(math.max(0, nextAt - t), function()
			if states[st.Player] == st then
				self:_ready(st, id, rank)
			end
		end)
	end
end

------------------------------------------------------------------------------------------
-- Cast entry
------------------------------------------------------------------------------------------

function AbilityService:Cast(player: Player, abilityId: string, aim: Vector3?): boolean
	local def = Abilities.Get(abilityId)
	if not def then
		return false
	end
	local profile = self:_profile(player)
	local entry = profile and profile.Abilities and profile.Abilities[def.Id]
	if not entry or entry.Unlocked ~= true then
		return false
	end
	local rank = math.clamp(math.floor(tonumber(entry.Rank) or 1), 1, def.MaxRank)
	local alive, char, _, root = Net.IsAlive(player)
	if not alive or not char or not root then
		return false
	end
	local CombatService = self.Registry.CombatService
	if CombatService and CombatService:IsStunned(char) then
		return false
	end
	if def.Id == "void_dash" and char:GetAttribute("Rooted") == true then
		return false
	end
	local st = getState(player)
	st.Player = player
	if os.clock() < st.LockUntil then
		return false
	end
	if not self:_ready(st, def.Id, rank) then
		return false
	end

	local stats = self:_stats(player)
	local overload = SkillTree.HasMechanic(profile.Skills, "Overload")
	local cost = Formulas.AbilityEnergyCost(def.Id, rank)
	local power = 1
	local free = false
	if overload then
		local m = SkillTree.Mechanics.Overload
		cost *= m.EnergyCost
		power *= m.Damage
		if (st.CastCount + 1) % m.FreeEvery == 0 then
			free = true
		end
	end
	local spend = if free then 0 else cost
	local StatsService = self.Registry.StatsService
	if StatsService and spend > 0 and not StatsService:SpendEnergy(player, spend) then
		return false
	end
	st.CastCount += 1
	st.LockUntil = os.clock() + CAST_LOCK
	local cooldown = Formulas.AbilityCooldown(def.Id, rank, stats.CooldownReduction)
	self:_consume(st, def.Id, rank, cooldown)
	self:_sendCooldowns(player)
	if StatsService then
		StatsService:MarkCombat(player)
	end

	local ctx = {
		Player = player,
		Id = def.Id,
		Def = def,
		Rank = rank,
		Char = char,
		Root = root,
		Stats = stats,
		Level = self:_level(player),
		Power = power,
		EnergyCost = spend,
		Killed = false,
		Echo = false,
		Aim = aim,
		Center = nil :: Vector3?,
		DashStart = nil :: Vector3?,
		DashEnd = nil :: Vector3?,
	}
	local handler = self["_cast_" .. def.Id]
	if type(handler) == "function" then
		task.spawn(function()
			local ok, err = pcall(handler, self, ctx)
			if not ok then
				warn("[AbilityService] " .. def.Id .. " error: " .. tostring(err))
			end
		end)
	end

	-- EchoCast keystone.
	if (def.Id == "rift_explosion" or def.Id == "gravity_control" or def.Id == "void_dash") and SkillTree.HasMechanic(profile.Skills, "EchoCast") then
		local m = SkillTree.Mechanics.EchoCast
		if rng:NextNumber() < m.Chance then
			local echo = table.clone(ctx)
			echo.Echo = true
			echo.Power = power * m.Power
			echo.EnergyCost = 0
			echo.Killed = false
			task.delay(m.Delay, function()
				local stillAlive, c2, _, r2 = Net.IsAlive(player)
				if not stillAlive or c2 ~= char or not r2 then
					return
				end
				echo.Root = r2
				-- Reuse where the original cast landed (set by its handler before the echo delay).
				echo.Center = ctx.Center
				echo.DashStart = ctx.DashStart
				echo.DashEnd = ctx.DashEnd
				local fn = self["_echo_" .. def.Id] or handler
				local ok, err = pcall(fn, self, echo)
				if not ok then
					warn("[AbilityService] echo " .. def.Id .. " error: " .. tostring(err))
				end
			end)
		end
	end

	local QuestService = self.Registry.QuestService
	if QuestService then
		QuestService:Track(player, "UseAbility", def.Id, 1)
	end
	return true
end

------------------------------------------------------------------------------------------
-- void_dash
------------------------------------------------------------------------------------------

function AbilityService:_dashDamage(ctx, start: Vector3, finish: Vector3, radius: number)
	local CombatService = self.Registry.CombatService
	if not CombatService then
		return {}
	end
	local damage = self:_damage(ctx, "Damage")
	local hits = {}
	for _, e in ipairs(Targets.InCapsule(start, finish, radius, { Enemies = true, Players = true, Exclude = { ctx.Char } })) do
		if CombatService:CanHitTarget(ctx.Player, e) then
			self:_hit(ctx, e, damage, { Knockback = 12, KnockbackDir = finish - start })
			table.insert(hits, e.Root.Position)
		end
	end
	return hits
end

function AbilityService:_cast_void_dash(ctx)
	local CombatService = self.Registry.CombatService
	local root = ctx.Root
	local dir = aimDir(root, ctx.Aim)
	local distance = tonumber(self:_value(ctx, "Distance")) or 24
	local radius = tonumber(self:_value(ctx, "Radius")) or 4.5
	local iframes = tonumber(self:_value(ctx, "IFrames")) or 0.3
	local duration = ctx.Def.FX.Duration or 0.25
	local start = root.Position
	local finish = start + dir * distance
	if CombatService then
		CombatService:SetInvulnerable(ctx.Char, iframes)
		finish = CombatService:Dash(ctx.Char, dir, distance, duration) or start
	end
	abilityFX(start, {
		Id = ctx.Id,
		Caster = ctx.Char,
		Pos = start,
		Dir = dir,
		Rank = ctx.Rank,
		Phase = "Start",
		Extra = { EndPos = finish, Distance = (finish - start).Magnitude, Duration = duration, AfterimageCount = self:_value(ctx, "AfterimageCount"), Echo = false },
	})
	task.wait(duration)
	local hits = self:_dashDamage(ctx, start, finish, radius)
	abilityFX(finish, { Id = ctx.Id, Caster = ctx.Char, Pos = finish, Dir = dir, Rank = ctx.Rank, Phase = "End", Extra = { Hits = hits } })
	ctx.DashStart = start
	ctx.DashEnd = finish
end

-- Echo: re-cuts the original path without moving the caster.
function AbilityService:_echo_void_dash(ctx)
	local start = ctx.DashStart or ctx.Root.Position
	local finish = ctx.DashEnd or ctx.Root.Position
	local radius = tonumber(self:_value(ctx, "Radius")) or 4.5
	abilityFX(start, { Id = ctx.Id, Caster = ctx.Char, Pos = start, Dir = finish - start, Rank = ctx.Rank, Phase = "Start", Extra = { EndPos = finish, Distance = (finish - start).Magnitude, Duration = 0.2, AfterimageCount = 2, Echo = true } })
	local hits = self:_dashDamage(ctx, start, finish, radius)
	abilityFX(finish, { Id = ctx.Id, Caster = ctx.Char, Pos = finish, Dir = finish - start, Rank = ctx.Rank, Phase = "End", Extra = { Hits = hits } })
end

------------------------------------------------------------------------------------------
-- energy_shield
------------------------------------------------------------------------------------------

function AbilityService:_cast_energy_shield(ctx)
	local CombatService = self.Registry.CombatService
	if not CombatService then
		return
	end
	local hum = Targets.HumanoidOf(ctx.Char)
	local maxHealth = if hum then hum.MaxHealth else ctx.Stats.MaxHealth
	local flat = tonumber(self:_value(ctx, "ShieldFlat")) or 0
	local percent = tonumber(self:_value(ctx, "ShieldPercent")) or 0
	local amount = (flat * (1 + Balance.Player.AbilityDamagePerLevel * (ctx.Level - 1)) + maxHealth * percent) * (ctx.Stats.AbilityPower or 1)
	local duration = self:_duration(ctx, "Duration")
	local radius = tonumber(self:_value(ctx, "Radius")) or 10
	local reflect = tonumber(self:_value(ctx, "Reflect")) or 0
	local breakDamage = self:_damage(ctx, "BreakDamage")
	local healOnExpire = tonumber(self:_value(ctx, "HealOnExpire")) or 0
	local char = ctx.Char
	local root = ctx.Root
	abilityFX(root.Position, { Id = ctx.Id, Caster = char, Pos = root.Position, Rank = ctx.Rank, Phase = "Start", Extra = { Amount = math.floor(amount + 0.5), Duration = duration, Radius = radius, Reflect = reflect } })
	local lastHitFx = 0
	CombatService:AddShield(ctx.Player, amount, duration, {
		Reflect = reflect,
		BreakDamage = breakDamage,
		Radius = radius,
		HealOnExpire = healOnExpire,
		OnAbsorb = function(absorbed, remaining)
			local t = os.clock()
			if t - lastHitFx < SHIELD_HIT_FX_INTERVAL then
				return
			end
			lastHitFx = t
			local r = Targets.RootOf(char)
			if r then
				abilityFX(r.Position, { Id = ctx.Id, Caster = char, Pos = r.Position, Rank = ctx.Rank, Phase = "Hit", Extra = { Absorbed = math.floor(absorbed + 0.5), Remaining = math.floor(remaining + 0.5) } })
			end
		end,
		OnEnd = function(reason, _remaining)
			local r = Targets.RootOf(char)
			local pos = if r then r.Position else root.Position
			abilityFX(pos, { Id = ctx.Id, Caster = char, Pos = pos, Rank = ctx.Rank, Phase = "End", Extra = { Reason = reason, Radius = radius, BreakDamage = breakDamage } })
		end,
	})
end

------------------------------------------------------------------------------------------
-- rift_explosion
------------------------------------------------------------------------------------------

function AbilityService:_explode(ctx, center: Vector3, radius: number, damage: number, aftershock: boolean)
	local knockback = tonumber(self:_value(ctx, "Knockback")) or 50
	local burnDps = self:_damage(ctx, "BurnDps")
	local burnDuration = self:_duration(ctx, "BurnDuration")
	abilityFX(center, { Id = ctx.Id, Caster = ctx.Char, Pos = center, Rank = ctx.Rank, Phase = "Detonate", Extra = { Radius = radius, BurnDuration = burnDuration, Aftershock = aftershock, Echo = ctx.Echo } })
	local CombatService = self.Registry.CombatService
	for _, e in ipairs(self:_targetsIn(ctx, center, radius)) do
		self:_hit(ctx, e, damage, { Knockback = if aftershock then knockback * 0.4 else knockback, KnockbackDir = e.Root.Position - center })
		if CombatService and burnDps > 0 and burnDuration > 0 and e.Humanoid.Health > 0 then
			CombatService:ApplyStatus(e.Model, "Burn", { DamagePerTick = burnDps * Balance.StatusEffects.Burn.TickInterval, Duration = burnDuration }, ctx.Player)
		end
	end
end

function AbilityService:_cast_rift_explosion(ctx)
	local range = tonumber(self:_value(ctx, "Range")) or 60
	local center = if ctx.Center then ctx.Center else groundPoint(aimPoint(ctx.Root, ctx.Aim, range))
	ctx.Center = center
	local radius = tonumber(self:_value(ctx, "Radius")) or 12
	local delay = tonumber(self:_value(ctx, "Delay")) or 0.7
	if ctx.Echo then
		delay *= 0.5
	end
	abilityFX(center, { Id = ctx.Id, Caster = ctx.Char, Pos = center, Rank = ctx.Rank, Phase = "Charge", Extra = { Radius = radius, Delay = delay } })
	task.wait(delay)
	if ctx.Player.Parent ~= Players then
		return
	end
	local damage = self:_damage(ctx, "Damage")
	self:_explode(ctx, center, radius, damage, false)
	local aftershocks = tonumber(self:_value(ctx, "Aftershocks")) or 0
	for _ = 1, aftershocks do
		task.wait(0.5)
		if ctx.Player.Parent ~= Players then
			return
		end
		self:_explode(ctx, center, radius * 0.7, damage * 0.5, true)
	end
end

------------------------------------------------------------------------------------------
-- gravity_control
------------------------------------------------------------------------------------------

function AbilityService:_cast_gravity_control(ctx)
	local CombatService = self.Registry.CombatService
	local range = tonumber(self:_value(ctx, "Range")) or 55
	local center = if ctx.Center then ctx.Center else groundPoint(aimPoint(ctx.Root, ctx.Aim, range)) + Vector3.new(0, 2, 0)
	ctx.Center = center
	local radius = tonumber(self:_value(ctx, "Radius")) or 14
	local pull = tonumber(self:_value(ctx, "PullStrength")) or 40
	local duration = self:_duration(ctx, "Duration")
	if ctx.Echo then
		duration *= 0.5
	end
	local lift = tonumber(self:_value(ctx, "LiftHeight")) or 10
	local slow = tonumber(self:_value(ctx, "Slow")) or 0.3
	local affectsBosses = self:_value(ctx, "AffectsBosses") == true
	local damage = self:_damage(ctx, "Damage")
	local slamDamage = self:_damage(ctx, "SlamDamage")

	local pullTime = duration * 0.6
	local liftTime = math.max(0.3, duration - pullTime)
	local initial = self:_targetsIn(ctx, center, radius)
	local models = {}
	for _, e in ipairs(initial) do
		table.insert(models, e.Model)
	end
	abilityFX(center, { Id = ctx.Id, Caster = ctx.Char, Pos = center, Rank = ctx.Rank, Phase = "Pull", Extra = { Radius = radius, Duration = duration, Targets = models } })

	-- Pull: drag everything toward the core; damage split over the ticks.
	local ticks = math.max(1, math.floor(pullTime / 0.2))
	local caught = {}
	for _ = 1, ticks do
		for _, e in ipairs(self:_targetsIn(ctx, center, radius)) do
			caught[e.Model] = e
			local movable = e.Kind ~= "Boss" or affectsBosses
			local offset = center - e.Root.Position
			local flatOffset = Vector3.new(offset.X, 0, offset.Z)
			if movable and flatOffset.Magnitude > 2 then
				drive(e.Root, flatOffset.Unit * math.min(pull, flatOffset.Magnitude * 5), 0.2)
			end
			self:_hit(ctx, e, damage / ticks, { NoNumber = false })
			if CombatService and slow > 0 then
				CombatService:ApplyStatus(e.Model, "Slow", { Amount = slow, Duration = duration + 1 }, ctx.Player)
			end
		end
		task.wait(pullTime / ticks)
		if ctx.Player.Parent ~= Players then
			return
		end
	end

	-- Lift: float caught targets.
	local lifted = {}
	local liftedModels = {}
	for model, e in pairs(caught) do
		if Targets.IsAlive(model) and (e.Kind ~= "Boss" or affectsBosses) then
			table.insert(lifted, e)
			table.insert(liftedModels, model)
			drive(e.Root, Vector3.new(0, lift / (liftTime * 0.6), 0), liftTime * 0.6)
		end
	end
	abilityFX(center, { Id = ctx.Id, Caster = ctx.Char, Pos = center, Rank = ctx.Rank, Phase = "Lift", Extra = { LiftHeight = lift, Targets = liftedModels } })
	task.wait(liftTime)
	if ctx.Player.Parent ~= Players then
		return
	end

	-- Slam.
	for _, e in ipairs(lifted) do
		if Targets.IsAlive(e.Model) then
			drive(e.Root, Vector3.new(0, -90, 0), 0.15)
		end
	end
	abilityFX(center, { Id = ctx.Id, Caster = ctx.Char, Pos = center, Rank = ctx.Rank, Phase = "Slam", Extra = { Radius = radius } })
	task.wait(0.12)
	local slammed = {}
	for model, e in pairs(caught) do
		if Targets.IsAlive(model) then
			slammed[model] = true
			self:_hit(ctx, e, slamDamage, { Stun = 0.4, Knockback = 10, KnockbackDir = e.Root.Position - center })
		end
	end
	for _, e in ipairs(self:_targetsIn(ctx, center, radius * 0.6)) do
		if not slammed[e.Model] then
			self:_hit(ctx, e, slamDamage * 0.5, { Knockback = 20, KnockbackDir = e.Root.Position - center })
		end
	end
end

------------------------------------------------------------------------------------------
-- shadow_clone
------------------------------------------------------------------------------------------

local CLONE_COLOR = Color3.fromRGB(30, 20, 48)

local function stripClone(model: Model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ForceField") or d:IsA("BillboardGui") or d:IsA("ProximityPrompt") or d:IsA("Highlight") then
			d:Destroy()
		elseif d:IsA("Attachment") and (d.Name == "RiftDash" or d.Name == "RiftKnock" or d.Name == "RiftAbilityDrive") then
			d:Destroy()
		end
	end
	for name in pairs(model:GetAttributes()) do
		model:SetAttribute(name, nil)
	end
end

function AbilityService:_buildClone(ctx, index: number, count: number, healthPercent: number)
	local char = ctx.Char
	local wasArchivable = char.Archivable
	char.Archivable = true
	local ok, cloneOrErr = pcall(function()
		return char:Clone()
	end)
	char.Archivable = wasArchivable
	if not ok or not cloneOrErr then
		return nil
	end
	local model = cloneOrErr :: Model
	stripClone(model)
	model.Name = ctx.Player.Name .. "_ShadowClone"
	local def = ctx.Def
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Color = if d.Name == "HumanoidRootPart" then d.Color else CLONE_COLOR
			if d.Name ~= "HumanoidRootPart" and d.Transparency < 1 then
				d.Material = Enum.Material.ForceField
				d.Transparency = 0.35
			end
			d.CanQuery = true
		elseif d:IsA("Decal") then
			d.Transparency = 0.6
		elseif d:IsA("Clothing") or d:IsA("ShirtGraphic") then
			d:Destroy()
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillColor = def.Color
	hl.OutlineColor = def.SecondaryColor
	hl.FillTransparency = 0.6
	hl.OutlineTransparency = 0.1
	hl.Parent = model
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	local ownerHum = Targets.HumanoidOf(char)
	if not hum or not root or not root:IsA("BasePart") or not ownerHum then
		model:Destroy()
		return nil
	end
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.MaxHealth = math.max(1, ownerHum.MaxHealth * healthPercent)
	hum.Health = hum.MaxHealth
	hum.WalkSpeed = 20
	hum.BreakJointsOnDeath = false
	local angle = (index - (count + 1) / 2) * 1.2 + math.pi
	local offset = ctx.Root.CFrame:VectorToWorldSpace(Vector3.new(math.sin(angle) * 4, 0, -math.cos(angle) * 4))
	model:PivotTo(ctx.Root.CFrame + offset)
	model:SetAttribute("Owner", ctx.Player.UserId)
	model:SetAttribute("TauntRadius", tonumber(self:_value(ctx, "TauntRadius")) or 20)
	model:SetAttribute("DamagePercent", tonumber(self:_value(ctx, "DamagePercent")) or 0.35)
	model:SetAttribute("DisplayName", ctx.Player.DisplayName .. "'s Shadow")
	CollectionService:AddTag(model, "Decoy")
	model.Parent = Targets.DecoyFolder()
	pcall(function()
		(root :: BasePart):SetNetworkOwner(nil)
	end)
	return model
end

function AbilityService:_expireClone(model: Model)
	local rec = clones[model]
	if not rec then
		return
	end
	clones[model] = nil
	local root = Targets.RootOf(model)
	local pos = if root then root.Position else model:GetPivot().Position
	local explode = if rec.ExplodeDamage > 0 then CLONE_EXPLODE_RADIUS else 0
	abilityFX(pos, { Id = "shadow_clone", Caster = model, Pos = pos, Rank = rec.Ctx.Rank, Phase = "Expire", Extra = { Owner = rec.Ctx.Char, Explode = explode } })
	if explode > 0 and rec.Ctx.Player.Parent == Players then
		for _, e in ipairs(self:_targetsIn(rec.Ctx, pos, explode)) do
			self:_hit(rec.Ctx, e, rec.ExplodeDamage, { Knockback = 30, KnockbackDir = e.Root.Position - pos })
		end
	end
	CollectionService:RemoveTag(model, "Decoy")
	model:Destroy()
end

function AbilityService:_cloneThink(model: Model, rec)
	local t = os.clock()
	local player = rec.Ctx.Player
	local ownerAlive, ownerChar, _, ownerRoot = Net.IsAlive(player)
	local hum = Targets.HumanoidOf(model)
	local root = Targets.RootOf(model)
	if not ownerAlive or ownerChar ~= rec.Ctx.Char or not hum or hum.Health <= 0 or not root or t >= rec.EndsAt then
		self:_expireClone(model)
		return
	end
	if model:GetAttribute("Stunned") or model:GetAttribute("Frozen") then
		return
	end
	-- Nearest enemy within aggro range of the clone.
	local target = nil
	for _, e in ipairs(Targets.InRadius(root.Position, CLONE_AGGRO, { Enemies = true })) do
		target = e
		break
	end
	if target then
		local dist = (target.Root.Position - root.Position).Magnitude - Targets.BodyRadius(target)
		if dist > CLONE_ATTACK_RANGE * 0.7 then
			hum:MoveTo(target.Root.Position)
		else
			hum:MoveTo(root.Position)
			local look = Vector3.new(target.Root.Position.X, root.Position.Y, target.Root.Position.Z)
			if (look - root.Position).Magnitude > 0.1 then
				root.CFrame = CFrame.lookAt(root.Position, look)
			end
		end
		if dist <= CLONE_ATTACK_RANGE and t >= rec.NextAttack then
			rec.NextAttack = t + CLONE_ATTACK_INTERVAL
			rec.Swing += 1
			local stats = self:_stats(player)
			local damage = (stats.Damage or 10) * rec.DamagePercent * (if rec.Swing % 3 == 0 then 1.4 else 1)
			abilityFX(root.Position, { Id = "shadow_clone", Caster = model, Pos = target.Root.Position, Dir = target.Root.Position - root.Position, Rank = rec.Ctx.Rank, Phase = "Attack", Extra = { Owner = rec.Ctx.Char } })
			local CombatService = self.Registry.CombatService
			if CombatService then
				CombatService:DealDamage(model, target.Humanoid, damage, {
					Kind = "Physical",
					Melee = true,
					Knockback = 8,
					KnockbackDir = target.Root.Position - root.Position,
					Position = target.Root.Position,
				})
			end
		end
	elseif ownerRoot then
		local d = (ownerRoot.Position - root.Position).Magnitude
		if d > 40 then
			model:PivotTo(ownerRoot.CFrame + ownerRoot.CFrame.RightVector * 4)
		elseif d > 9 then
			hum:MoveTo(ownerRoot.Position + (root.Position - ownerRoot.Position).Unit * 5)
		end
	end
end

function AbilityService:_ensureCloneLoop()
	if cloneLoopRunning then
		return
	end
	cloneLoopRunning = true
	task.spawn(function()
		while next(clones) ~= nil do
			task.wait(CLONE_TICK)
			for model, rec in pairs(clones) do
				local ok, err = pcall(self._cloneThink, self, model, rec)
				if not ok then
					warn("[AbilityService] clone error: " .. tostring(err))
					self:_expireClone(model)
				end
			end
		end
		cloneLoopRunning = false
	end)
end

function AbilityService:_cast_shadow_clone(ctx)
	-- Replace this player's previous clones.
	for model, rec in pairs(clones) do
		if rec.Ctx.Player == ctx.Player then
			self:_expireClone(model)
		end
	end
	local count = math.max(1, math.floor(tonumber(self:_value(ctx, "Clones")) or 1))
	local duration = self:_duration(ctx, "Duration")
	local healthPercent = tonumber(self:_value(ctx, "HealthPercent")) or 0.3
	local damagePercent = tonumber(self:_value(ctx, "DamagePercent")) or 0.35
	local explodeDamage = self:_damage(ctx, "ExplodeDamage")
	local made = {}
	for i = 1, count do
		local model = self:_buildClone(ctx, i, count, healthPercent)
		if model then
			table.insert(made, model)
			clones[model] = {
				Ctx = ctx,
				EndsAt = os.clock() + duration,
				NextAttack = os.clock() + 0.4,
				DamagePercent = damagePercent,
				ExplodeDamage = explodeDamage,
				Swing = 0,
			}
			local hum = Targets.HumanoidOf(model)
			if hum then
				hum.Died:Connect(function()
					task.defer(function()
						self:_expireClone(model)
					end)
				end)
			end
		end
	end
	abilityFX(ctx.Root.Position, { Id = ctx.Id, Caster = ctx.Char, Pos = ctx.Root.Position, Rank = ctx.Rank, Phase = "Spawn", Extra = { Clones = made, Duration = duration } })
	if #made > 0 then
		self:_ensureCloneLoop()
	end
end

------------------------------------------------------------------------------------------
-- time_freeze
------------------------------------------------------------------------------------------

function AbilityService:_cast_time_freeze(ctx)
	local CombatService = self.Registry.CombatService
	if not CombatService then
		return
	end
	local center = ctx.Root.Position
	local radius = tonumber(self:_value(ctx, "Radius")) or 18
	local duration = self:_duration(ctx, "Duration")
	local amp = tonumber(self:_value(ctx, "DamageAmp")) or 0.2
	local shatter = tonumber(self:_value(ctx, "ShatterPercent")) or 0.25
	local bossSlow = tonumber(self:_value(ctx, "BossSlow")) or 0.3
	local token = {}
	local frozen = {}
	local models = {}
	for _, e in ipairs(self:_targetsIn(ctx, center, radius)) do
		if e.Kind == "Boss" then
			CombatService:ApplyStatus(e.Model, "Slow", { Amount = bossSlow, Duration = duration }, ctx.Player)
		elseif CombatService:ApplyStatus(e.Model, "Freeze", { Duration = duration }, ctx.Player) then
			frozen[e.Model] = { Entry = e, Stored = 0 }
			e.Model:SetAttribute("DamageAmp", amp)
			e.Model:SetAttribute("TimeFrozenBy", ctx.Player.UserId)
			table.insert(models, e.Model)
		end
	end
	if self:_value(ctx, "FreezesProjectiles") == true then
		Projectiles.FreezeIn(center, radius, duration)
	end
	abilityFX(center, { Id = ctx.Id, Caster = ctx.Char, Pos = center, Rank = ctx.Rank, Phase = "Start", Extra = { Radius = radius, Duration = duration, Targets = models } })
	ctx.FreezeToken = token
	local conn = CombatService.Damaged:Connect(function(_sp, _sm, targetModel, dealt)
		local rec = targetModel and frozen[targetModel]
		if rec and type(dealt) == "number" then
			rec.Stored += dealt
		end
	end)
	task.wait(duration)
	conn:Disconnect()
	for model, rec in pairs(frozen) do
		if model.Parent then
			model:SetAttribute("DamageAmp", nil)
			model:SetAttribute("TimeFrozenBy", nil)
		end
		if Targets.IsAlive(model) and rec.Stored > 0 and ctx.Player.Parent == Players then
			self:_hit(ctx, rec.Entry, rec.Stored * shatter, { Kind = "True", IgnoreIFrames = true })
		end
	end
	abilityFX(center, { Id = ctx.Id, Caster = ctx.Char, Pos = center, Rank = ctx.Rank, Phase = "End", Extra = { Radius = radius, Targets = models } })
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function AbilityService:_clearClones(player: Player)
	for model, rec in pairs(clones) do
		if rec.Ctx.Player == player then
			self:_expireClone(model)
		end
	end
end

function AbilityService:Init(registry)
	self.Registry = registry
end

function AbilityService:Start()
	Net.OnServer("UseAbility", function(player, abilityId, aim)
		self:Cast(player, abilityId, aim)
	end, { Net.V.String(32), Net.V.Optional(Net.V.Vector3()) })

	local DataService = self.Registry.DataService
	if DataService then
		DataService:OnProfileLoaded(function(player)
			self:_sendCooldowns(player)
		end)
	end

	local function hook(player: Player)
		player.CharacterAdded:Connect(function()
			self:_clearClones(player)
		end)
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in ipairs(Players:GetPlayers()) do
		hook(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		self:_clearClones(player)
		states[player] = nil
	end)
end

return AbilityService
