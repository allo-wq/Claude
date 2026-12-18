--[[
	EnemyService (group G, Priority 40)
	Spawns and runs every regular enemy (ARCHITECTURE §4, SERVER_API "EnemyService").

	Public API
	  EnemyService:SpawnEnemy(enemyId, position, level?, opts?) -> Model?
	      opts = {Zone, Invasion, NoLoot, Leash, Target (Player | Model), NoDespawn, Summoner (Model)}
	  EnemyService:GetEnemies() -> {Model}             living enemies (bosses excluded)
	  EnemyService:CountWhere(fn(model, info) -> bool) -> number
	      info = {EnemyId, Zone, Invasion, Target (Model?), Opts}
	  EnemyService:Despawn(model)                      removes without rewards
	  EnemyService:SetGlobalModifier(key, {DamageMultiplier?, SpeedMultiplier?}?)   nil removes
	  EnemyService:GetGlobalModifier() -> (damageMultiplier, speedMultiplier)        product of all
	  EnemyService:RecordDamage(player, model, amount)  (wired to CombatService.Damaged)
	  EnemyService:GlitchTeleport(model, distance) -> boolean      reality_corruption glitch
	  EnemyService:IsInCombat(model) -> boolean
	  EnemyService.EnemyKilled  Signal (model, enemyId, contributors {Player})

	Spawning: one 1 Hz loop over `EnemySpawn` markers (attrs Zone, Tier). A point spawns
	Enemies.ForZoneTier(zone, tier) when a player is within SPAWN_RADIUS, it holds fewer than
	Balance.Enemy.MaxPerSpawnPoint and its respawn timer is over. Enemies with no player within
	Balance.Enemy.DespawnDistance are despawned and their point becomes free again.

	AI: one loop at Balance.Enemy.AIUpdateRate; each enemy thinks at that rate when a player is
	within 2 x AggroRange (or it has a target), else at FarUpdateRate. Behaviours: Melee (close in),
	Swarm (surround the target at spread angles), Charger (closes in, favours Charge from range),
	Ranged / Caster (keep PreferredRange, kite and strafe; Caster favours Summon / Circle).
	Taunt: the nearest Decoy model whose distance is within its `TauntRadius` attribute is always
	targeted first. Leash: beyond LeashRange from home the enemy returns home, healing to full.
	Status attributes (set by CombatService): Stunned / Frozen (no move, no act, pending windups are
	cancelled), Rooted (no move), Slow (WalkSpeed x (1 - Slow)), Weakened (damage x (1 - Weakened)).
	Global modifiers from events multiply damage / speed. Attacks resolve in Modules/Gameplay/EnemyAttacks.

	Death: XP (Formulas.KillXP per contributor, monster_invasion XPMultiplier while active, party
	share Balance.Party.XPShare to party members near the kill), LootService:RollDrop (personal
	loot, extra roll chance during reality_corruption, invasion BonusShardsPerKill),
	QuestService:Track("Kill", enemyId), Counters.Kills, energy KillRefund to the killing blow,
	EnemyFX Death, EnemyKilled signal. Contributors must have dealt Balance.Enemy.MinContributionPercent
	of max health within Balance.Enemy.DamageCreditWindow seconds.

	Enemy model attributes: EnemyId, Level, Elite, DisplayName, MaxHealth, State, Behavior,
	Defense, KnockbackResist, Zone, Invasion.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Balance = require(Config:WaitForChild("Balance"))
local Enemies = require(Config:WaitForChild("Enemies"))
local Events = require(Config:WaitForChild("Events"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Gameplay = Modules:WaitForChild("Gameplay")
local Targets = require(Gameplay:WaitForChild("Targets"))
local Signal = require(Gameplay:WaitForChild("Signal"))
local RigBuilder = require(Gameplay:WaitForChild("RigBuilder"))
local EnemyAttacks = require(Gameplay:WaitForChild("EnemyAttacks"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local EnemyService = {
	Name = "EnemyService",
	Priority = 40,
}

EnemyService.EnemyKilled = Signal.new()

local SPAWN_RADIUS = 250
local SPAWN_TICK = 1
local HARD_CAP_EXTRA = 40 -- events / summons may exceed MaxEnemies by this much
local MAX_SUMMONS = 4
local DEFAULT_TAUNT = 30
local RETALIATE_TIME = 5

local E = Balance.Enemy

local states = {} :: { [Model]: any }
local spawnPoints = {} :: { [BasePart]: any }
local globalMods = {} :: { [string]: any }
local rng = Random.new()

local playerCache = {} :: { any } -- refreshed every AI tick: {Player, Root, Pos, InHaven}

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

local function svc(self, name: string)
	return self.Registry and self.Registry[name]
end

local function flatDist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function refreshPlayers()
	table.clear(playerCache)
	for _, p in ipairs(Players:GetPlayers()) do
		local alive, char, hum, root = Net.IsAlive(p)
		if alive and char and hum and root then
			table.insert(playerCache, {
				Player = p,
				Character = char,
				Humanoid = hum,
				Root = root,
				Pos = root.Position,
				InHaven = Targets.InHaven(root.Position),
			})
		end
	end
end

local function nearestPlayerDistance(pos: Vector3): number
	local best = math.huge
	for _, e in ipairs(playerCache) do
		local d = (e.Pos - pos).Magnitude
		if d < best then
			best = d
		end
	end
	return best
end

local function setState(st, state: string)
	if st.State ~= state then
		st.State = state
		if st.Model.Parent then
			st.Model:SetAttribute("State", state)
		end
	end
end

local function isStunned(model: Model): boolean
	return model:GetAttribute("Stunned") == true or model:GetAttribute("Frozen") == true
end

local function isRooted(model: Model): boolean
	return model:GetAttribute("Rooted") == true
end

------------------------------------------------------------------------------------------
-- Global modifiers
------------------------------------------------------------------------------------------

function EnemyService:SetGlobalModifier(key: string, mod)
	if type(key) ~= "string" then
		return
	end
	if type(mod) == "table" then
		globalMods[key] = {
			DamageMultiplier = tonumber(mod.DamageMultiplier) or 1,
			SpeedMultiplier = tonumber(mod.SpeedMultiplier) or 1,
		}
	else
		globalMods[key] = nil
	end
end

function EnemyService:GetGlobalModifier(): (number, number)
	local dmg, spd = 1, 1
	for _, m in pairs(globalMods) do
		dmg *= m.DamageMultiplier
		spd *= m.SpeedMultiplier
	end
	return dmg, spd
end

------------------------------------------------------------------------------------------
-- Queries
------------------------------------------------------------------------------------------

function EnemyService:GetEnemies(): { Model }
	local out = {}
	for model, st in pairs(states) do
		if not st.Dead and model.Parent and st.Humanoid.Health > 0 then
			table.insert(out, model)
		end
	end
	return out
end

function EnemyService:CountWhere(fn): number
	local n = 0
	for model, st in pairs(states) do
		if not st.Dead and model.Parent then
			local ok, res = pcall(fn, model, {
				EnemyId = st.Id,
				Zone = st.Zone,
				Invasion = st.Opts.Invasion == true,
				Target = st.Target,
				Opts = st.Opts,
			})
			if ok and res then
				n += 1
			end
		end
	end
	return n
end

function EnemyService:IsInCombat(model: Model): boolean
	local st = states[model]
	return st ~= nil and not st.Dead and st.Target ~= nil
end

local function aliveCount(): number
	local n = 0
	for _, st in pairs(states) do
		if not st.Dead then
			n += 1
		end
	end
	return n
end

------------------------------------------------------------------------------------------
-- Spawning
------------------------------------------------------------------------------------------

function EnemyService:_levelFor(def, position: Vector3): number
	if def.ScalesToPlayer then
		local P = svc(self, "ProgressionService")
		local bestD, bestLevel = math.huge, nil
		for _, e in ipairs(playerCache) do
			local d = (e.Pos - position).Magnitude
			if d < bestD then
				bestD = d
				if P then
					local ok, lvl = pcall(P.GetLevel, P, e.Player)
					bestLevel = if ok then tonumber(lvl) else nil
				end
			end
		end
		local off = E.ScalesToPlayerOffset
		return (bestLevel or def.BaseLevel or 1) + Util.RandomInt(off.Min, off.Max, rng)
	end
	return def.BaseLevel or 1
end

function EnemyService:SpawnEnemy(enemyId: string, position: Vector3, level: number?, opts)
	local def = Enemies.Get(enemyId)
	if not def or typeof(position) ~= "Vector3" then
		return nil
	end
	opts = if type(opts) == "table" then opts else {}
	if aliveCount() >= E.MaxEnemies + HARD_CAP_EXTRA then
		return nil
	end
	if #playerCache == 0 then
		refreshPlayers()
	end
	local lvl = math.clamp(math.floor(tonumber(level) or self:_levelFor(def, position)), 1, 150)
	local nearby = #Net.PlayersNear(position, E.ExtraPlayerRadius)
	local stats = Formulas.EnemyStats(def, lvl, math.max(1, nearby))

	local model = RigBuilder.Build(def.Visual, def.Name)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model.PrimaryPart :: BasePart
	hum.MaxHealth = stats.Health
	hum.Health = stats.Health
	hum.WalkSpeed = def.WalkSpeed
	model:SetAttribute("EnemyId", def.Id)
	model:SetAttribute("Level", stats.Level)
	model:SetAttribute("Elite", def.Elite == true)
	model:SetAttribute("DisplayName", def.Name)
	model:SetAttribute("MaxHealth", stats.Health)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("Behavior", def.Behavior)
	model:SetAttribute("Defense", stats.Defense)
	model:SetAttribute("KnockbackResist", def.KnockbackResist or 0)
	model:SetAttribute("Zone", opts.Zone or def.Zones[1])
	if opts.Invasion then
		model:SetAttribute("Invasion", true)
	end
	CollectionService:AddTag(model, "Enemy")

	local ground = EnemyAttacks.GroundBelow(position, 3)
	local yaw = rng:NextNumber(0, math.pi * 2)
	RigBuilder.Place(model, Targets.EnemyFolder(), CFrame.new(ground + Vector3.new(0, RigBuilder.GroundOffset(model), 0)) * CFrame.Angles(0, yaw, 0))

	local forced: Model? = nil
	if typeof(opts.Target) == "Instance" then
		if opts.Target:IsA("Player") then
			forced = (opts.Target :: Player).Character
		elseif opts.Target:IsA("Model") then
			forced = opts.Target :: Model
		end
	end

	local now = os.clock()
	local st
	st = {
		Model = model,
		Humanoid = hum,
		Root = root,
		Def = def,
		Id = def.Id,
		Level = stats.Level,
		Stats = stats,
		Zone = opts.Zone or def.Zones[1],
		Opts = opts,
		Home = ground,
		Leash = tonumber(opts.Leash) or def.LeashRange,
		Target = forced,
		Forced = forced,
		State = "Idle",
		Cooldowns = {},
		BusyUntil = 0,
		NextAttack = now + rng:NextNumber(0.4, 1.2),
		NextThink = now + rng:NextNumber(0, 0.3),
		NextWander = now + rng:NextNumber(2, 6),
		Contributors = {} :: { [Player]: { Damage: number, Time: number } },
		LastHitter = nil :: Player?,
		LastHitTime = 0,
		SwarmAngle = rng:NextNumber(0, math.pi * 2),
		StrafeSign = if rng:NextNumber() < 0.5 then -1 else 1,
		NextStrafeFlip = now + rng:NextNumber(2, 4),
		Summons = {} :: { [Model]: boolean },
		Returning = false,
		Dead = false,
		Despawned = false,
		SpawnPoint = opts._SpawnPoint,
	}
	st.Ctx = {
		Model = model,
		Humanoid = hum,
		Root = root,
		Level = stats.Level,
		IsBoss = false,
		Color = (def.Visual and def.Visual.Light and def.Visual.Light.Color) or Color3.fromRGB(244, 63, 94),
		GetDamage = function()
			return self:_damageFor(st)
		end,
		CanAct = function()
			return not st.Dead and not isStunned(model)
		end,
		Summon = function(id: string, pos: Vector3)
			self:_summon(st, id, pos)
		end,
		PickTarget = function()
			return st.Target
		end,
	}
	states[model] = st
	hum.Died:Connect(function()
		self:_onDied(st)
	end)
	model.Destroying:Connect(function()
		if not st.Dead then
			st.Dead = true
			st.Despawned = true
			self:_freeSpawnPoint(st, false)
		end
		states[model] = nil
	end)
	Net.FireNear(ground, 300, "EnemyFX", { Kind = "Spawn", Enemy = model, Pos = ground, Radius = math.max(3, root.Size.X * 1.5) })
	return model
end

function EnemyService:_summon(owner, enemyId: string, position: Vector3)
	local count = 0
	for m in pairs(owner.Summons) do
		if m.Parent and states[m] and not states[m].Dead then
			count += 1
		else
			owner.Summons[m] = nil
		end
	end
	if count >= MAX_SUMMONS then
		return
	end
	local def = Enemies.Get(enemyId)
	if not def then
		return
	end
	local lvl = math.max(1, owner.Level - 2)
	local m = self:SpawnEnemy(enemyId, position, lvl, {
		Zone = owner.Zone,
		NoLoot = true,
		Leash = owner.Leash,
		Target = owner.Target,
		Invasion = owner.Opts.Invasion,
		Summoner = owner.Model,
	})
	if m then
		owner.Summons[m] = true
	end
end

function EnemyService:_freeSpawnPoint(st, killed: boolean)
	local sp = st.SpawnPoint
	if not sp then
		return
	end
	st.SpawnPoint = nil
	sp.Alive[st.Model] = nil
	local now = os.clock()
	if killed then
		sp.NextSpawn = now + Util.RandomRange(E.RespawnTime, rng)
	else
		sp.NextSpawn = now + 3
	end
end

function EnemyService:Despawn(model: Model)
	local st = states[model]
	if not st then
		if model and model.Parent and CollectionService:HasTag(model, "Enemy") and not CollectionService:HasTag(model, "Boss") then
			model:Destroy()
		end
		return
	end
	if st.Dead then
		return
	end
	st.Dead = true
	st.Despawned = true
	self:_freeSpawnPoint(st, false)
	states[model] = nil
	Net.FireNear(st.Root.Position, 300, "EnemyFX", { Kind = "Death", Enemy = model, Pos = st.Root.Position, Radius = 0 })
	model:Destroy()
end

function EnemyService:_registerSpawnPoint(part: Instance)
	if not part:IsA("BasePart") or spawnPoints[part] then
		return
	end
	local zone = part:GetAttribute("Zone")
	if type(zone) ~= "string" then
		return
	end
	spawnPoints[part] = {
		Part = part,
		Zone = zone,
		Tier = math.clamp(math.floor(tonumber(part:GetAttribute("Tier")) or 1), 1, 4),
		Alive = {} :: { [Model]: boolean },
		NextSpawn = 0,
	}
	part.Destroying:Connect(function()
		spawnPoints[part] = nil
	end)
end

function EnemyService:_spawnTick()
	if #playerCache == 0 then
		return
	end
	local now = os.clock()
	local total = aliveCount()
	for part, sp in pairs(spawnPoints) do
		if total >= E.MaxEnemies then
			return
		end
		local count = 0
		for m in pairs(sp.Alive) do
			if m.Parent then
				count += 1
			else
				sp.Alive[m] = nil
			end
		end
		if count < E.MaxPerSpawnPoint and now >= sp.NextSpawn and part.Parent then
			local pos = part.Position
			if nearestPlayerDistance(pos) <= SPAWN_RADIUS then
				local list = Enemies.ForZoneTier(sp.Zone, sp.Tier)
				if #list > 0 then
					local id = list[rng:NextInteger(1, #list)]
					local lvl = Formulas.EnemyLevelFor(sp.Zone, sp.Tier, rng) + rng:NextInteger(-1, 1)
					local def = Enemies.Get(id)
					if def and def.ScalesToPlayer then
						lvl = nil
					end
					local m = self:SpawnEnemy(id, pos, lvl, { Zone = sp.Zone, _SpawnPoint = sp })
					if m then
						sp.Alive[m] = true
						total += 1
					end
					sp.NextSpawn = now + 2
				end
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Damage credit and death
------------------------------------------------------------------------------------------

function EnemyService:RecordDamage(player: Player?, model: Model?, amount: number?)
	if not player or not model then
		return
	end
	local st = states[model]
	if not st or st.Dead then
		return
	end
	local n = tonumber(amount) or 0
	if n <= 0 then
		return
	end
	local now = os.clock()
	local c = st.Contributors[player]
	if c then
		c.Damage += n
		c.Time = now
	else
		st.Contributors[player] = { Damage = n, Time = now }
	end
	st.LastHitter = player
	st.LastHitTime = now
	if not st.Target and player.Character then
		st.Target = player.Character
	end
	if st.Returning then
		st.Returning = false
	end
end

function EnemyService:_eligible(st): { Player }
	local out = {}
	local now = os.clock()
	local need = st.Humanoid.MaxHealth * E.MinContributionPercent
	for player, c in pairs(st.Contributors) do
		if player.Parent == Players and now - c.Time <= E.DamageCreditWindow and (c.Damage >= need or player == st.LastHitter) then
			table.insert(out, player)
		end
	end
	return out
end

function EnemyService:_reward(st, contributors: { Player }, position: Vector3)
	local P = svc(self, "ProgressionService")
	local L = svc(self, "LootService")
	local Q = svc(self, "QuestService")
	local D = svc(self, "DataService")
	local Party = svc(self, "PartyService")
	local Ev = svc(self, "EventService")
	local active = nil
	if Ev and Ev.GetActive then
		local ok, id = pcall(Ev.GetActive, Ev)
		active = if ok then id else nil
	end
	local xpMult = 1
	local bonusShards = 0
	local extraRollChance = 0
	if active == "monster_invasion" then
		local params = Events.Get("monster_invasion").Params
		xpMult = params.XPMultiplier or 1
		if st.Opts.Invasion then
			bonusShards = params.BonusShardsPerKill or 0
		end
	elseif active == "reality_corruption" then
		extraRollChance = Events.Get("reality_corruption").Params.CorruptedLootBonus or 0
	end

	local awarded = {} :: { [Player]: boolean }
	for _, player in ipairs(contributors) do
		awarded[player] = true
	end
	for _, player in ipairs(contributors) do
		local ok, err = pcall(function()
			local plevel = 1
			if P then
				plevel = P:GetLevel(player)
				local xp = math.floor(Formulas.KillXP(st.Stats.XP, st.Level, plevel) * xpMult + 0.5)
				P:AwardXP(player, xp, "Kill")
				if bonusShards > 0 then
					P:AwardShards(player, bonusShards, "Invasion")
				end
				if Party then
					local members = Party:GetMembersNear(player, position, Balance.Loot.PartyShareRadius)
					for _, m in ipairs(members) do
						if not awarded[m] then
							awarded[m] = true
							local mlevel = P:GetLevel(m)
							local share = math.floor(Formulas.KillXP(st.Stats.XP, st.Level, mlevel) * xpMult * Balance.Party.XPShare + 0.5)
							if share > 0 then
								P:AwardXP(m, share, "PartyKill")
							end
						end
					end
				end
			end
			if L and not st.Opts.NoLoot and st.Def.DropTable then
				L:RollDrop(player, st.Def.DropTable, position)
				if extraRollChance > 0 and rng:NextNumber() < extraRollChance then
					L:RollDrop(player, st.Def.DropTable, position)
				end
			end
			if Q then
				Q:Track(player, "Kill", st.Id, 1)
			end
			if D then
				local profile = D:GetProfile(player)
				if profile and profile.Counters then
					profile.Counters.Kills = (profile.Counters.Kills or 0) + 1
					D:MarkDirty(player)
					D:Sync(player, "Counters")
				end
			end
		end)
		if not ok then
			warn("[EnemyService] reward error: " .. tostring(err))
		end
	end
	local killer = st.LastHitter
	if killer and killer.Parent == Players and os.clock() - st.LastHitTime < 3 then
		local S = svc(self, "StatsService")
		if S then
			pcall(S.GiveEnergy, S, killer, Balance.Energy.KillRefund)
		end
	end
end

function EnemyService:_onDied(st)
	if st.Dead then
		return
	end
	st.Dead = true
	local model = st.Model
	local pos = st.Root.Position
	setState(st, "Idle")
	self:_freeSpawnPoint(st, true)
	Net.FireNear(pos, 350, "EnemyFX", { Kind = "Death", Enemy = model, Pos = pos, Radius = math.max(3, st.Root.Size.X * 1.5) })
	Feedback.PlaySound(if st.Def.Visual and st.Def.Visual.Body == "Floating" then "RobotDeath" else "EnemyDeath", pos)
	local contributors = self:_eligible(st)
	if #contributors > 0 then
		task.spawn(self._reward, self, st, contributors, pos)
	end
	EnemyService.EnemyKilled:Fire(model, st.Id, contributors)

	-- Corpse: stop, fade and clean up.
	pcall(function()
		st.Root.Anchored = true
	end)
	local fade = TweenInfo.new(E.CorpseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= st.Root then
			d.CanQuery = false
			TweenService:Create(d, fade, { Transparency = 1 }):Play()
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") then
			d.Enabled = false
		end
	end
	task.delay(E.CorpseTime + 0.1, function()
		states[model] = nil
		if model.Parent then
			model:Destroy()
		end
	end)
end

------------------------------------------------------------------------------------------
-- AI
------------------------------------------------------------------------------------------

function EnemyService:_damageFor(st): number
	local dmgMult = self:GetGlobalModifier()
	local weak = tonumber(st.Model:GetAttribute("Weakened")) or 0
	return st.Stats.Damage * dmgMult * math.max(0.1, 1 - weak)
end

local function validTarget(model: Model?): boolean
	if not model or not Targets.IsAlive(model) then
		return false
	end
	local root = Targets.RootOf(model)
	return root ~= nil and not Targets.InHaven(root.Position)
end

function EnemyService:_selectTarget(st, now: number): Model?
	local pos = st.Root.Position
	-- Decoy taunt first.
	local best, bestD = nil, math.huge
	for _, inst in ipairs(CollectionService:GetTagged("Decoy")) do
		if inst:IsA("Model") and Targets.IsAlive(inst) then
			local r = Targets.RootOf(inst)
			if r then
				local d = (r.Position - pos).Magnitude
				local taunt = tonumber(inst:GetAttribute("TauntRadius")) or DEFAULT_TAUNT
				if d <= taunt and d < bestD then
					best, bestD = inst, d
				end
			end
		end
	end
	if best then
		return best
	end
	local def = st.Def
	-- Forced (event / summon) target.
	if st.Forced and validTarget(st.Forced) then
		return st.Forced
	end
	st.Forced = nil
	-- Retaliate against a recent attacker.
	if st.LastHitter and now - st.LastHitTime <= RETALIATE_TIME then
		local char = st.LastHitter.Character
		if char and validTarget(char) then
			local r = Targets.RootOf(char)
			if r and (r.Position - pos).Magnitude <= def.AggroRange * 2 then
				return char
			end
		end
	end
	-- Keep current target while reasonably close.
	if st.Target and st.Target ~= best and validTarget(st.Target) then
		local r = Targets.RootOf(st.Target)
		if r and (r.Position - pos).Magnitude <= def.AggroRange * 1.6 and Targets.Classify(st.Target) == "Player" then
			return st.Target
		end
	end
	-- Nearest player within aggro range.
	local nearest, nd = nil, def.AggroRange
	for _, e in ipairs(playerCache) do
		if not e.InHaven then
			local d = (e.Pos - pos).Magnitude
			if d <= nd then
				nearest, nd = e.Character, d
			end
		end
	end
	return nearest
end

local function attackRange(def, attack): number
	local shape = attack.Shape
	if shape == "Melee" or shape == "Cone" then
		return (tonumber(attack.Range) or def.AttackRange) + 1.5
	elseif shape == "Circle" then
		if attack.AtTarget then
			return tonumber(attack.Range) or def.AttackRange
		end
		return (tonumber(attack.Radius) or 6) * 0.8
	elseif shape == "Projectile" then
		return tonumber(attack.Range) or def.AttackRange
	elseif shape == "Charge" or shape == "Blink" then
		return tonumber(attack.Range) or def.AttackRange
	elseif shape == "Summon" then
		return def.AggroRange
	end
	return def.AttackRange
end

local rayParams: RaycastParams? = nil
local rayParamsAt = 0
local function lineOfSight(from: Vector3, to: Vector3, ignore: Model): boolean
	local t = os.clock()
	if not rayParams or t - rayParamsAt > 1 then
		rayParams = Targets.WorldRayParams()
		rayParamsAt = t
	end
	local result = workspace:Raycast(from, to - from, rayParams)
	return result == nil or (result.Instance ~= nil and result.Instance:IsDescendantOf(ignore))
end

function EnemyService:_pickAttack(st, dist: number, targetRoot: BasePart, now: number)
	local def = st.Def
	local candidates = {}
	for i, attack in ipairs(def.Attacks) do
		local key = attack.Id or tostring(i)
		if (st.Cooldowns[key] or 0) <= now then
			local ok = dist <= attackRange(def, attack)
			local shape = attack.Shape
			if ok and (shape == "Charge" or shape == "Blink") and dist < 7 then
				ok = false
			end
			if ok and shape == "Summon" then
				local alive = 0
				for m in pairs(st.Summons) do
					if m.Parent and states[m] and not states[m].Dead then
						alive += 1
					end
				end
				ok = alive < MAX_SUMMONS
			end
			if ok and shape == "Circle" and attack.SelfDestruct then
				ok = dist <= (tonumber(attack.Radius) or 6) * 0.6 and st.Humanoid.Health <= st.Humanoid.MaxHealth * 0.6
			end
			if ok and (shape == "Projectile" or (shape == "Circle" and attack.AtTarget)) then
				ok = lineOfSight(st.Root.Position, targetRoot.Position, st.Model)
			end
			if ok then
				local w = tonumber(attack.Weight) or 1
				if def.Behavior == "Charger" and shape == "Charge" and dist > 10 then
					w *= 2.5
				elseif def.Behavior == "Caster" and (shape == "Summon" or shape == "Circle") then
					w *= 1.5
				elseif def.Behavior == "Swarm" and shape == "Melee" then
					w *= 1.5
				end
				table.insert(candidates, { Attack = attack, Key = key, Weight = w })
			end
		end
	end
	local pick = Util.WeightedPick(candidates, "Weight", rng)
	return pick
end

function EnemyService:_move(st, targetRoot: BasePart, dist: number, now: number)
	local def = st.Def
	local hum = st.Humanoid
	local pos = st.Root.Position
	local tpos = targetRoot.Position
	local dir = Targets.FlatDir(pos, tpos)
	local behavior = def.Behavior
	if behavior == "Ranged" or behavior == "Caster" then
		local pref = def.PreferredRange or def.AttackRange * 0.7
		if now >= st.NextStrafeFlip then
			st.StrafeSign = -st.StrafeSign
			st.NextStrafeFlip = now + rng:NextNumber(1.8, 3.5)
		end
		if dist > pref + 5 then
			hum:MoveTo(tpos - dir * pref)
		elseif dist < pref - 6 then
			local away = pos - dir * 12
			hum:MoveTo(away)
		else
			local side = Vector3.new(-dir.Z, 0, dir.X) * st.StrafeSign
			hum:MoveTo(pos + side * 8)
		end
		return
	end
	local reach = def.AttackRange * 0.7
	if behavior == "Swarm" then
		local offset = Vector3.new(math.cos(st.SwarmAngle), 0, math.sin(st.SwarmAngle)) * math.max(2.5, reach)
		if dist > reach + 3 then
			hum:MoveTo(tpos + offset)
		else
			hum:MoveTo(tpos + offset * 0.6)
		end
		return
	end
	if dist > reach then
		hum:MoveTo(tpos - dir * math.max(1.5, reach * 0.6))
	else
		hum:MoveTo(pos)
		if not st.Root.Anchored then
			st.Root.CFrame = CFrame.lookAt(pos, Vector3.new(tpos.X, pos.Y, tpos.Z))
		end
	end
end

function EnemyService:_think(st, now: number)
	local model, hum, root, def = st.Model, st.Humanoid, st.Root, st.Def
	if st.Dead or not model.Parent or hum.Health <= 0 then
		return
	end
	if now < st.BusyUntil then
		return
	end
	local stunned = isStunned(model)
	local rooted = isRooted(model)
	local slow = math.clamp(tonumber(model:GetAttribute("Slow")) or 0, 0, 0.95)
	local _, globalSpeed = self:GetGlobalModifier()
	local speed = def.WalkSpeed * globalSpeed * (1 - slow)
	if stunned or rooted then
		speed = 0
	end
	hum.WalkSpeed = speed
	if stunned then
		hum:MoveTo(root.Position)
		return
	end

	-- Leash.
	local homeDist = flatDist(root.Position, st.Home)
	if st.Returning then
		if homeDist < 6 then
			st.Returning = false
			hum.Health = hum.MaxHealth
			table.clear(st.Contributors)
			setState(st, "Idle")
		else
			hum.WalkSpeed = speed * 1.4
			hum:MoveTo(st.Home)
			return
		end
	elseif homeDist > st.Leash then
		st.Returning = true
		st.Target = nil
		st.Forced = nil
		setState(st, "Idle")
		hum:MoveTo(st.Home)
		return
	end

	local target = self:_selectTarget(st, now)
	st.Target = target
	local troot = Targets.RootOf(target)
	if not target or not troot then
		setState(st, "Idle")
		if now >= st.NextWander then
			st.NextWander = now + rng:NextNumber(4, 8)
			hum.WalkSpeed = speed * 0.5
			hum:MoveTo(Util.RandomPointInCircle(st.Home, 2, 14, rng))
		end
		return
	end
	local dist = flatDist(root.Position, troot.Position)
	if now >= st.NextAttack then
		local pick = self:_pickAttack(st, dist, troot, now)
		if pick then
			local attack = pick.Attack
			hum:MoveTo(root.Position)
			setState(st, "Windup")
			local busy = EnemyAttacks.Execute(st.Ctx, attack, target)
			local windup = EnemyAttacks.WindupFor(attack)
			st.BusyUntil = now + busy
			st.NextAttack = now + busy + rng:NextNumber(0.25, 0.7)
			st.Cooldowns[pick.Key] = now + (tonumber(attack.Cooldown) or 2)
			task.delay(windup, function()
				if not st.Dead and st.State == "Windup" then
					setState(st, "Attack")
				end
			end)
			task.delay(busy, function()
				if not st.Dead and st.State == "Attack" then
					setState(st, "Chase")
				end
			end)
			return
		end
	end
	setState(st, "Chase")
	if rooted then
		return
	end
	self:_move(st, troot, dist, now)
end

function EnemyService:GlitchTeleport(model: Model, distance: number): boolean
	local st = states[model]
	if not st or st.Dead or st.Root.Anchored then
		return false
	end
	local from = st.Root.Position
	local dest = Util.RandomPointInCircle(from, distance * 0.8, distance, rng)
	local ground = EnemyAttacks.GroundBelow(dest, 6)
	if math.abs(ground.Y - (from.Y - RigBuilder.GroundOffset(model))) > 12 then
		return false
	end
	if flatDist(ground, st.Home) > st.Leash then
		return false
	end
	Net.FireNear(from, 300, "CombatFX", { Kind = "Glitch", Source = model, Pos = from, Extra = { To = ground } })
	model:PivotTo(CFrame.new(ground + Vector3.new(0, RigBuilder.GroundOffset(model), 0)) * st.Root.CFrame.Rotation)
	return true
end

function EnemyService:_aiTick()
	refreshPlayers()
	local now = os.clock()
	local near = 1 / E.AIUpdateRate
	local far = 1 / E.FarUpdateRate
	for model, st in pairs(states) do
		if not st.Dead and now >= st.NextThink then
			if not model.Parent then
				states[model] = nil
			else
				local pos = st.Root.Position
				local d = nearestPlayerDistance(pos)
				if d > E.DespawnDistance and not st.Opts.NoDespawn then
					self:Despawn(model)
				else
					local isNear = st.Target ~= nil or d <= st.Def.AggroRange * 2
					st.NextThink = now + (if isNear then near else far)
					local ok, err = pcall(self._think, self, st, now)
					if not ok then
						warn("[EnemyService] think error (" .. st.Id .. "): " .. tostring(err))
						st.NextThink = now + 1
					end
				end
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function EnemyService:Init(registry)
	self.Registry = registry
end

function EnemyService:Start()
	EnemyAttacks.Setup(self.Registry)
	Targets.EnemyFolder()

	local C = svc(self, "CombatService")
	if C and C.Damaged and type(C.Damaged.Connect) == "function" then
		C.Damaged:Connect(function(sourcePlayer, _sourceModel, targetModel, dealt)
			if sourcePlayer and targetModel and states[targetModel] then
				self:RecordDamage(sourcePlayer, targetModel, dealt)
			end
		end)
	else
		warn("[EnemyService] CombatService.Damaged unavailable; kill credit falls back to the last hit only")
	end

	local Map = svc(self, "MapService")
	local markers = nil
	if Map and Map.GetMarkers then
		local ok, list = pcall(Map.GetMarkers, Map, "EnemySpawn")
		markers = if ok then list else nil
	end
	for _, part in ipairs(markers or CollectionService:GetTagged("EnemySpawn")) do
		self:_registerSpawnPoint(part)
	end
	CollectionService:GetInstanceAddedSignal("EnemySpawn"):Connect(function(inst)
		task.defer(function()
			self:_registerSpawnPoint(inst)
		end)
	end)

	task.spawn(function()
		while true do
			task.wait(1 / E.AIUpdateRate)
			local ok, err = pcall(self._aiTick, self)
			if not ok then
				warn("[EnemyService] AI tick error: " .. tostring(err))
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(SPAWN_TICK)
			local ok, err = pcall(self._spawnTick, self)
			if not ok then
				warn("[EnemyService] spawn tick error: " .. tostring(err))
			end
		end
	end)
end

return EnemyService
