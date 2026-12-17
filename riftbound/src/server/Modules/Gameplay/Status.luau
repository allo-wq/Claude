--[[
	Modules/Gameplay/Status (server)
	Status effects for players, enemies, bosses and decoys. Owned by CombatService, which wires
	the damage / speed callbacks in Status.Setup and exposes CombatService:ApplyStatus.

	Kinds and params
	  Burn / Poison / Rend  {DamagePerTick, Duration}   damage-over-time stacks (Balance.StatusEffects
	                                                   TickInterval / MaxStacks). Damage is dealt through
	                                                   handlers.Damage with Kind "Dot".
	  Slow                  {Amount, Duration}          strongest active slow wins, capped at Slow.MaxSlow
	  Root                  {Duration}                  cannot move (capped at Root.MaxDuration)
	  Stun                  {Duration}                  cannot move or act; diminishing returns: every stun
	                                                   within Balance.Stun.DiminishWindow of the previous one
	                                                   is halved again; capped at Balance.Stun.MaxDuration
	  Weaken                {Amount, Duration}          deals Amount less damage (stacks to Weaken.MaxStacks)
	  Freeze                {Duration}                  frozen solid: cannot move or act. Non-player models
	                                                   also get their HumanoidRootPart anchored while frozen.

	Model attributes kept current (read by EnemyService AI and client controllers):
	  Stunned (bool), Rooted (bool), Frozen (bool), Slow (number 0..1), Weakened (number 0..1),
	  Burning / Poisoned / Rended (bool) for visuals.
	Players additionally get StatsService speed multipliers through handlers.SetPlayerSpeed with
	keys "StatusSlow", "StatusRoot", "StatusStun", "StatusFreeze".

	Bosses (CollectionService tag "Boss") ignore Stun, Root and Freeze and receive half Slow.
	Stun / Freeze also respect handlers.IsStunImmune(model) (transformations with StunImmune).

	API
	  Status.Setup(handlers)  handlers = {
	      Damage = function(sourcePlayer: Player?, sourceModel: Model?, humanoid, amount, statusKind) -> number,
	      SetPlayerSpeed = function(player, key, mult?),
	      IsStunImmune = function(model) -> boolean,
	  }
	  Status.Apply(model, kind, params, sourcePlayer?, sourceModel?) -> boolean (applied)
	  Status.Clear(model, kind?)            removes one kind or everything
	  Status.IsStunned(model) -> boolean    Stunned or Frozen
	  Status.IsRooted(model) -> boolean     Rooted, Stunned or Frozen
	  Status.IsFrozen(model) -> boolean
	  Status.GetSlow(model) -> number, Status.GetWeaken(model) -> number
	One 10 Hz loop runs only over models that currently carry a status.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))

local TICK = 0.1

local Status = {}

local DOT_KINDS = { Burn = "Burning", Poison = "Poisoned", Rend = "Rended" }
local KINDS = { Burn = true, Poison = true, Rend = true, Slow = true, Root = true, Stun = true, Weaken = true, Freeze = true }

local handlers = {
	Damage = nil :: any,
	SetPlayerSpeed = nil :: any,
	IsStunImmune = nil :: any,
}

-- states[model] = {Dots = {[kind] = {Stacks = {{DamagePerTick, EndsAt, SourcePlayer, SourceModel}}, NextTick}},
--                  Slows = {{Amount, EndsAt}}, Weakens = {{Amount, EndsAt}}, RootUntil, StunUntil, FreezeUntil,
--                  Anchored = bool}
local states: { [Model]: any } = {}
local stunHistory: { [Model]: { Count: number, Last: number } } = {}
local loopRunning = false

local function now(): number
	return os.clock()
end

local function isBoss(model: Model): boolean
	return CollectionService:HasTag(model, "Boss")
end

local function rootOf(model: Model): BasePart?
	local r = model:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

local function getState(model: Model)
	local st = states[model]
	if not st then
		st = { Dots = {}, Slows = {}, Weakens = {}, RootUntil = 0, StunUntil = 0, FreezeUntil = 0, Anchored = false }
		states[model] = st
	end
	return st
end

local function setPlayerSpeed(model: Model, key: string, mult: number?)
	local player = Players:GetPlayerFromCharacter(model)
	if player and handlers.SetPlayerSpeed then
		handlers.SetPlayerSpeed(player, key, mult)
	end
end

local function strongest(list): number
	local best = 0
	for _, e in ipairs(list) do
		if e.Amount > best then
			best = e.Amount
		end
	end
	return best
end

local function sum(list): number
	local total = 0
	for _, e in ipairs(list) do
		total += e.Amount
	end
	return total
end

local function pruneTimed(list, t: number)
	for i = #list, 1, -1 do
		if list[i].EndsAt <= t then
			table.remove(list, i)
		end
	end
end

-- Pushes attributes + player speed multipliers from the current state.
local function refresh(model: Model, st)
	local t = now()
	local stunned = st.StunUntil > t
	local frozen = st.FreezeUntil > t
	local rooted = st.RootUntil > t
	local slow = math.min(Balance.StatusEffects.Slow.MaxSlow, strongest(st.Slows))
	local weaken = sum(st.Weakens)

	model:SetAttribute("Stunned", if stunned then true else nil)
	model:SetAttribute("Frozen", if frozen then true else nil)
	model:SetAttribute("Rooted", if rooted then true else nil)
	model:SetAttribute("Slow", if slow > 0 then slow else nil)
	model:SetAttribute("Weakened", if weaken > 0 then weaken else nil)
	for kind, attr in pairs(DOT_KINDS) do
		local dot = st.Dots[kind]
		model:SetAttribute(attr, if dot and #dot.Stacks > 0 then true else nil)
	end

	setPlayerSpeed(model, "StatusSlow", if slow > 0 then 1 - slow else nil)
	setPlayerSpeed(model, "StatusRoot", if rooted then 0 else nil)
	setPlayerSpeed(model, "StatusStun", if stunned then 0 else nil)
	setPlayerSpeed(model, "StatusFreeze", if frozen then 0 else nil)

	-- Anchor non-player models while frozen so they stop dead.
	if not Players:GetPlayerFromCharacter(model) then
		local root = rootOf(model)
		if frozen and not st.Anchored and root then
			st.Anchored = true
			root.Anchored = true
		elseif not frozen and st.Anchored then
			st.Anchored = false
			if root then
				root.Anchored = false
			end
		end
	end
end

local function isEmpty(st): boolean
	local t = now()
	if st.StunUntil > t or st.FreezeUntil > t or st.RootUntil > t then
		return false
	end
	if #st.Slows > 0 or #st.Weakens > 0 then
		return false
	end
	for _, dot in pairs(st.Dots) do
		if #dot.Stacks > 0 then
			return false
		end
	end
	return true
end

local function clearModel(model: Model)
	local st = states[model]
	if not st then
		return
	end
	st.Dots = {}
	st.Slows = {}
	st.Weakens = {}
	st.RootUntil = 0
	st.StunUntil = 0
	st.FreezeUntil = 0
	if model.Parent then
		refresh(model, st)
	elseif st.Anchored then
		local root = rootOf(model)
		if root then
			root.Anchored = false
		end
	end
	states[model] = nil
end

local function tickDots(model: Model, st, humanoid: Humanoid, t: number)
	for kind, dot in pairs(st.Dots) do
		pruneTimed(dot.Stacks, t)
		if #dot.Stacks > 0 and t >= dot.NextTick then
			local interval = Balance.StatusEffects[kind].TickInterval
			dot.NextTick = t + interval
			-- Each stack ticks for its own source so damage credit is kept.
			for _, stack in ipairs(table.clone(dot.Stacks)) do
				if humanoid.Health <= 0 then
					break
				end
				if handlers.Damage then
					handlers.Damage(stack.SourcePlayer, stack.SourceModel, humanoid, stack.DamagePerTick, kind)
				end
			end
		end
	end
end

local function step()
	local t = now()
	for model, st in pairs(states) do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not model.Parent or not humanoid or humanoid.Health <= 0 then
			clearModel(model)
		else
			tickDots(model, st, humanoid, t)
			pruneTimed(st.Slows, t)
			pruneTimed(st.Weakens, t)
			refresh(model, st)
			if isEmpty(st) then
				states[model] = nil
			end
		end
	end
	for model, h in pairs(stunHistory) do
		if not model.Parent or t - h.Last > Balance.Stun.DiminishWindow * 2 then
			stunHistory[model] = nil
		end
	end
end

local function ensureLoop()
	if loopRunning then
		return
	end
	loopRunning = true
	task.spawn(function()
		while next(states) ~= nil do
			task.wait(TICK)
			local ok, err = pcall(step)
			if not ok then
				warn("[Status] tick error: " .. tostring(err))
			end
		end
		loopRunning = false
	end)
end

function Status.Setup(h)
	handlers.Damage = h.Damage
	handlers.SetPlayerSpeed = h.SetPlayerSpeed
	handlers.IsStunImmune = h.IsStunImmune
end

local function num(v: any, default: number): number
	if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then
		return v
	end
	return default
end

function Status.Apply(model: Model?, kind: string, params, sourcePlayer: Player?, sourceModel: Model?): boolean
	if not model or not model.Parent or not KINDS[kind] then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local p = if type(params) == "table" then params else {}
	local duration = math.max(0, num(p.Duration, 0))
	if duration <= 0 then
		return false
	end
	local boss = isBoss(model)
	local t = now()
	local st = getState(model)

	if DOT_KINDS[kind] then
		local dpt = num(p.DamagePerTick, 0)
		if dpt <= 0 then
			return false
		end
		local dot = st.Dots[kind]
		if not dot then
			dot = { Stacks = {}, NextTick = t + Balance.StatusEffects[kind].TickInterval }
			st.Dots[kind] = dot
		end
		local maxStacks = Balance.StatusEffects[kind].MaxStacks
		pruneTimed(dot.Stacks, t)
		local stack = { DamagePerTick = dpt, EndsAt = t + duration, SourcePlayer = sourcePlayer, SourceModel = sourceModel }
		if #dot.Stacks >= maxStacks then
			-- Replace the weakest (then soonest-expiring) stack.
			local worst, worstIndex = nil, 1
			for i, s in ipairs(dot.Stacks) do
				if not worst or s.DamagePerTick < worst.DamagePerTick or (s.DamagePerTick == worst.DamagePerTick and s.EndsAt < worst.EndsAt) then
					worst, worstIndex = s, i
				end
			end
			dot.Stacks[worstIndex] = stack
		else
			table.insert(dot.Stacks, stack)
		end
	elseif kind == "Slow" then
		local amount = math.clamp(num(p.Amount, 0), 0, Balance.StatusEffects.Slow.MaxSlow)
		if boss then
			amount *= 0.5
		end
		if amount <= 0 then
			return false
		end
		table.insert(st.Slows, { Amount = amount, EndsAt = t + duration })
	elseif kind == "Weaken" then
		local amount = math.clamp(num(p.Amount, 0), 0, 0.9)
		if amount <= 0 then
			return false
		end
		pruneTimed(st.Weakens, t)
		local entry = { Amount = amount, EndsAt = t + duration }
		if #st.Weakens >= Balance.StatusEffects.Weaken.MaxStacks then
			local oldest = 1
			for i, w in ipairs(st.Weakens) do
				if w.EndsAt < st.Weakens[oldest].EndsAt then
					oldest = i
				end
			end
			st.Weakens[oldest] = entry
		else
			table.insert(st.Weakens, entry)
		end
	elseif kind == "Root" then
		if boss then
			return false
		end
		st.RootUntil = math.max(st.RootUntil, t + math.min(duration, Balance.StatusEffects.Root.MaxDuration))
	elseif kind == "Stun" or kind == "Freeze" then
		if boss or (handlers.IsStunImmune and handlers.IsStunImmune(model)) then
			return false
		end
		if kind == "Stun" then
			local h = stunHistory[model]
			if h and t - h.Last <= Balance.Stun.DiminishWindow then
				h.Count += 1
			else
				h = { Count = 0, Last = t }
				stunHistory[model] = h
			end
			h.Last = t
			local d = math.min(duration * 0.5 ^ h.Count, Balance.Stun.MaxDuration)
			if d < 0.05 then
				return false
			end
			st.StunUntil = math.max(st.StunUntil, t + d)
		else
			st.FreezeUntil = math.max(st.FreezeUntil, t + duration)
		end
	end
	refresh(model, st)
	ensureLoop()
	return true
end

function Status.Clear(model: Model?, kind: string?)
	if not model then
		return
	end
	local st = states[model]
	if not st then
		return
	end
	if kind == nil then
		clearModel(model)
		return
	end
	if DOT_KINDS[kind] then
		st.Dots[kind] = nil
	elseif kind == "Slow" then
		st.Slows = {}
	elseif kind == "Weaken" then
		st.Weakens = {}
	elseif kind == "Root" then
		st.RootUntil = 0
	elseif kind == "Stun" then
		st.StunUntil = 0
	elseif kind == "Freeze" then
		st.FreezeUntil = 0
	end
	if model.Parent then
		refresh(model, st)
	end
end

function Status.IsFrozen(model: Model?): boolean
	local st = model and states[model]
	return st ~= nil and st.FreezeUntil > now()
end

function Status.IsStunned(model: Model?): boolean
	local st = model and states[model]
	if not st then
		return false
	end
	local t = now()
	return st.StunUntil > t or st.FreezeUntil > t
end

function Status.IsRooted(model: Model?): boolean
	local st = model and states[model]
	if not st then
		return false
	end
	local t = now()
	return st.RootUntil > t or st.StunUntil > t or st.FreezeUntil > t
end

function Status.GetSlow(model: Model?): number
	local st = model and states[model]
	if not st then
		return 0
	end
	return math.min(Balance.StatusEffects.Slow.MaxSlow, strongest(st.Slows))
end

function Status.GetWeaken(model: Model?): number
	local st = model and states[model]
	if not st then
		return 0
	end
	return sum(st.Weakens)
end

return Status
