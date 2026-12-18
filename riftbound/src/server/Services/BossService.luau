--[[
	BossService (group G, Priority 45)
	The four bosses (Config/Bosses): arenas, phases, enrage, arena reset, BossState updates, shared
	rewards and the server-wide Void Sovereign timer.

	Public API
	  BossService:GetActiveBossState(player) -> BossState payload?   nearest living boss within
	                                                Balance.Boss.HealthBarRadius (used by GetSnapshot)
	  BossService:GetBosses() -> {{Id, Model?, Alive, Active, Phase, Enraged, RespawnAt?}}
	  BossService:SpawnBoss(bossId) -> Model?       spawns a boss now (testing / server-wide timer)
	  BossService.Defeated  Signal (bossId, contributors {Player}, model)

	Arenas: a `BossArena` marker (attrs BossId, Radius) per boss, falling back to Zones.Arenas.
	Regular bosses spawn when a player comes within ARENA_WAKE studs of their arena and their respawn
	timer (RespawnTime after death) is over. void_sovereign (ServerWide) spawns on its SpawnInterval
	timer, announced to every player AnnounceWarning seconds before; it departs (and the timer
	restarts) if nobody fights it for SOVEREIGN_IDLE_DEPART seconds.

	Fight: the fight starts when a player enters AggroRadius (BossState Active = true, enrage timer
	starts). Phases follow Bosses.PhaseFor(hp fraction); entering a phase runs OnEnter (Text notify to
	nearby players, Summon minions, Roar = RoarSound + CombatFX "BossRoar" + push back). After
	Enrage.Time seconds the boss is enraged (damage / speed / attack interval multipliers, Notify).
	Attacks: weighted from the phase list every AttackInterval, executed by Modules/Gameplay/EnemyAttacks
	(Cone, Circle (Pull / Lift / Slow / Root), Projectile, Barrage, Ring, Beam, Blink, Leap, Summon).
	Health grows by HealthPerExtraPlayer for every additional contributor.
	Reset: no living player inside the arena (Radius + 20) for Balance.Boss.ArenaLeaveReset seconds
	-> full heal, back to the centre, phase 1, minions despawned, contributors cleared.
	Death: every contributor with >= Balance.Boss.ContributionMinPercent of max health gets Rewards
	(XP / Shards / Cores), LootService:RollDrop("boss_"..id), QuestService:Track("BossKill", id),
	Counters.BossKills; announced (server-wide for ServerWide bosses), BossState Active = false.

	Boss models: Targets.EnemyFolder(), tags "Enemy" + "Boss", attributes BossId, EnemyId (= boss id),
	Level, Elite, DisplayName, MaxHealth, State, Behavior "Boss", Phase, Enraged, Defense.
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
local Bosses = require(Config:WaitForChild("Bosses"))
local Zones = require(Config:WaitForChild("Zones"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Gameplay = Modules:WaitForChild("Gameplay")
local Targets = require(Gameplay:WaitForChild("Targets"))
local Signal = require(Gameplay:WaitForChild("Signal"))
local RigBuilder = require(Gameplay:WaitForChild("RigBuilder"))
local EnemyAttacks = require(Gameplay:WaitForChild("EnemyAttacks"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local BossService = {
	Name = "BossService",
	Priority = 45,
}

BossService.Defeated = Signal.new()

local TICK = 0.25 -- AI / state loop (4 Hz)
local ARENA_WAKE = 260 -- a player this close to an arena makes its boss spawn
local SOVEREIGN_IDLE_DEPART = 600
local BOSS_FX_RADIUS = 520
local MAX_MINIONS = 10

local B = Balance.Boss

local bosses = {} :: { [string]: any } -- bossId -> state
local rng = Random.new()

local function svc(self, name: string)
	return self.Registry and self.Registry[name]
end

local function flatDist(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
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

------------------------------------------------------------------------------------------
-- Arena lookup
------------------------------------------------------------------------------------------

function BossService:_arenaFor(def)
	local Map = svc(self, "MapService")
	local list = nil
	if Map and Map.GetMarkers then
		local ok, res = pcall(Map.GetMarkers, Map, "BossArena", { BossId = def.Id })
		list = if ok then res else nil
	end
	if not list or #list == 0 then
		list = {}
		for _, inst in ipairs(CollectionService:GetTagged("BossArena")) do
			if inst:IsA("BasePart") and inst:GetAttribute("BossId") == def.Id then
				table.insert(list, inst)
			end
		end
	end
	local fallback = Zones.Arenas[def.Arena or def.Id]
	local marker = list[1]
	if marker then
		local radius = tonumber(marker:GetAttribute("Radius")) or (fallback and fallback.Radius) or 80
		local center = EnemyAttacks.GroundBelow(marker.Position, 2)
		return center, radius
	end
	if fallback then
		return EnemyAttacks.GroundBelow(fallback.Center + Vector3.new(0, 4, 0), 4), fallback.Radius
	end
	return nil, 0
end

------------------------------------------------------------------------------------------
-- State payloads
------------------------------------------------------------------------------------------

local function payloadFor(st, active: boolean?)
	local hum = st.Humanoid
	return {
		BossId = st.Def.Id,
		Model = st.Model,
		Health = if hum then math.max(0, math.floor(hum.Health + 0.5)) else 0,
		MaxHealth = if hum then math.floor(hum.MaxHealth + 0.5) else 0,
		Phase = st.Phase or 1,
		Active = if active == nil then (st.Alive and st.Engaged) else active,
		Name = st.Def.Name,
		Title = st.Def.Title,
		Enraged = st.Enraged == true,
	}
end

function BossService:GetActiveBossState(player: Player)
	local _, _, _, root = Net.IsAlive(player)
	local pos = if root then root.Position else nil
	local best, bestD = nil, math.huge
	for _, st in pairs(bosses) do
		if st.Alive and st.Model and st.Model.Parent and st.Root then
			local d = if pos then (st.Root.Position - pos).Magnitude else math.huge
			if st.Def.ServerWide and st.Engaged then
				d = math.min(d, B.HealthBarRadius)
			end
			if d <= B.HealthBarRadius and d < bestD then
				best, bestD = st, d
			end
		end
	end
	if best then
		return payloadFor(best)
	end
	return nil
end

function BossService:GetBosses()
	local out = {}
	for _, id in ipairs(Bosses.List) do
		local st = bosses[id]
		if st then
			table.insert(out, {
				Id = id,
				Model = if st.Alive then st.Model else nil,
				Alive = st.Alive,
				Active = st.Alive and st.Engaged,
				Phase = st.Phase,
				Enraged = st.Enraged,
				RespawnAt = st.RespawnAt,
			})
		end
	end
	return out
end

function BossService:_sendState(st, force: boolean?)
	local now = os.clock()
	if not force and now - (st.LastSent or 0) < TICK then
		return
	end
	st.LastSent = now
	local payload = payloadFor(st)
	local recipients = {}
	if st.Root and st.Root.Parent then
		recipients = Net.PlayersNear(st.Root.Position, B.HealthBarRadius)
	end
	local seen = {}
	for _, p in ipairs(recipients) do
		seen[p] = true
		Net.FireClient(p, "BossState", payload)
	end
	-- Players that walked away get a final inactive update once.
	local inactive = nil
	for p in pairs(st.Viewers) do
		if not seen[p] then
			inactive = inactive or payloadFor(st, false)
			Net.FireClient(p, "BossState", inactive)
			st.Viewers[p] = nil
		end
	end
	for p in pairs(seen) do
		st.Viewers[p] = true
	end
end

function BossService:_clearViewers(st)
	local payload = payloadFor(st, false)
	payload.Health = 0
	for p in pairs(st.Viewers) do
		Net.FireClient(p, "BossState", payload)
	end
	table.clear(st.Viewers)
end

------------------------------------------------------------------------------------------
-- Spawning
------------------------------------------------------------------------------------------

function BossService:_damageFor(st): number
	local def = st.Def
	local phase = def.Phases[st.Phase or 1]
	local mult = (phase and phase.DamageMultiplier) or 1
	if st.Enraged then
		mult *= def.Enrage.DamageMultiplier or 1
	end
	local Enemy = svc(self, "EnemyService")
	if Enemy and Enemy.GetGlobalModifier then
		local ok, dmg = pcall(Enemy.GetGlobalModifier, Enemy)
		if ok and tonumber(dmg) then
			mult *= dmg
		end
	end
	local weak = tonumber(st.Model:GetAttribute("Weakened")) or 0
	return st.Stats.Damage * mult * math.max(0.1, 1 - weak)
end

function BossService:SpawnBoss(bossId: string)
	local def = Bosses.Get(bossId)
	local st = bosses[bossId]
	if not def or not st then
		return nil
	end
	if st.Alive and st.Model and st.Model.Parent then
		return st.Model
	end
	local center, radius = self:_arenaFor(def)
	if not center then
		warn("[BossService] no arena for " .. bossId)
		return nil
	end
	st.Center = center
	st.Radius = radius
	local stats = Formulas.BossStats(def, 1)
	st.Stats = stats
	st.BaseHealth = stats.MaxHealth
	local model = RigBuilder.BuildBoss(def.Visual, def.Name)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model.PrimaryPart :: BasePart
	hum.MaxHealth = stats.MaxHealth
	hum.Health = stats.MaxHealth
	hum.WalkSpeed = def.WalkSpeed
	model:SetAttribute("BossId", def.Id)
	model:SetAttribute("EnemyId", def.Id)
	model:SetAttribute("Level", stats.Level)
	model:SetAttribute("Elite", true)
	model:SetAttribute("DisplayName", def.Name)
	model:SetAttribute("Title", def.Title)
	model:SetAttribute("MaxHealth", stats.MaxHealth)
	model:SetAttribute("State", "Idle")
	model:SetAttribute("Behavior", "Boss")
	model:SetAttribute("Phase", 1)
	model:SetAttribute("Enraged", false)
	model:SetAttribute("Defense", stats.Defense)
	model:SetAttribute("KnockbackResist", if def.KnockbackImmune then 1 else 0.5)
	model:SetAttribute("Zone", def.Zone)
	CollectionService:AddTag(model, "Enemy")
	CollectionService:AddTag(model, "Boss")
	RigBuilder.Place(model, Targets.EnemyFolder(), CFrame.new(center + Vector3.new(0, RigBuilder.GroundOffset(model), 0)))

	st.Model = model
	st.Humanoid = hum
	st.Root = root
	st.Alive = true
	st.Engaged = false
	st.FightStart = 0
	st.Phase = 1
	st.Enraged = false
	st.Contributors = {}
	st.ContributorCount = 0
	st.Minions = {}
	st.BusyUntil = 0
	st.NextAttack = 0
	st.LastPlayerInArena = os.clock()
	st.SpawnedAt = os.clock()
	st.State = "Idle"
	st.Ctx = {
		Model = model,
		Humanoid = hum,
		Root = root,
		Level = stats.Level,
		IsBoss = true,
		FxRadius = BOSS_FX_RADIUS,
		Color = (def.Visual and def.Visual.Light and def.Visual.Light.Color) or B.TelegraphColor,
		GetDamage = function()
			return self:_damageFor(st)
		end,
		CanAct = function()
			return st.Alive and model:GetAttribute("Frozen") ~= true
		end,
		Summon = function(id: string, pos: Vector3)
			self:_summonMinion(st, id, pos)
		end,
		PickTarget = function()
			return self:_pickTarget(st, true)
		end,
	}
	hum.Died:Connect(function()
		self:_onDied(st)
	end)
	hum.HealthChanged:Connect(function()
		if st.Alive then
			self:_checkPhase(st)
			self:_sendState(st)
		end
	end)
	Net.FireNear(center, BOSS_FX_RADIUS, "EnemyFX", { Kind = "Spawn", Enemy = model, Pos = center, Radius = 12, Shape = "Boss" })
	Feedback.PlaySound(def.RoarSound or "BossRoar", root)
	if def.ServerWide then
		Feedback.NotifyAll(def.Name .. " has descended upon " .. ((Zones.Get(def.Zone) or {}).Name or "the world") .. "!", "Boss", nil, 8)
	end
	return model
end

function BossService:_summonMinion(st, enemyId: string, pos: Vector3)
	local Enemy = svc(self, "EnemyService")
	if not Enemy or not Enemy.SpawnEnemy then
		return
	end
	local alive = 0
	for m in pairs(st.Minions) do
		if m.Parent and Targets.IsAlive(m) then
			alive += 1
		else
			st.Minions[m] = nil
		end
	end
	if alive >= MAX_MINIONS then
		return
	end
	local target = self:_pickTarget(st, false)
	local ok, m = pcall(Enemy.SpawnEnemy, Enemy, enemyId, pos, math.max(1, st.Stats.Level - 3), {
		Zone = st.Def.Zone,
		NoLoot = true,
		Leash = st.Radius + 30,
		Target = target,
		NoDespawn = true,
		Summoner = st.Model,
	})
	if ok and m then
		st.Minions[m] = true
	end
end

function BossService:_despawnMinions(st)
	local Enemy = svc(self, "EnemyService")
	for m in pairs(st.Minions) do
		if m.Parent then
			if Enemy and Enemy.Despawn then
				pcall(Enemy.Despawn, Enemy, m)
			else
				m:Destroy()
			end
		end
	end
	table.clear(st.Minions)
end

------------------------------------------------------------------------------------------
-- Contribution / health scaling
------------------------------------------------------------------------------------------

function BossService:_recordDamage(st, player: Player, amount: number)
	if not st.Alive or amount <= 0 then
		return
	end
	local c = st.Contributors[player]
	if not c then
		st.Contributors[player] = { Damage = amount, Time = os.clock() }
		st.ContributorCount += 1
		if st.ContributorCount > 1 then
			local extra = st.BaseHealth * (st.Def.HealthPerExtraPlayer or 0.5)
			local hum = st.Humanoid
			hum.MaxHealth += extra
			hum.Health = math.min(hum.MaxHealth, hum.Health + extra)
			st.Model:SetAttribute("MaxHealth", math.floor(hum.MaxHealth + 0.5))
		end
	else
		c.Damage += amount
		c.Time = os.clock()
	end
	if not st.Engaged then
		self:_engage(st)
	end
end

------------------------------------------------------------------------------------------
-- Fight flow
------------------------------------------------------------------------------------------

function BossService:_engage(st)
	if st.Engaged then
		return
	end
	st.Engaged = true
	st.FightStart = os.clock()
	st.NextAttack = os.clock() + 1.5
	local near = Net.PlayersNear(st.Root.Position, B.HealthBarRadius)
	for _, p in ipairs(near) do
		Feedback.Notify(p, st.Def.Name .. " — " .. st.Def.Title, "Boss", nil, 4)
	end
	self:_sendState(st, true)
end

function BossService:_roar(st)
	local root = st.Root
	Feedback.PlaySound(st.Def.RoarSound or "BossRoar", root)
	Net.FireNear(root.Position, BOSS_FX_RADIUS, "CombatFX", { Kind = "BossRoar", Source = st.Model, Pos = root.Position, Extra = { Radius = 30 } })
	local C = svc(self, "CombatService")
	if C and C.Knockback then
		for _, e in ipairs(Targets.InRadius(root.Position, 28, { Players = true, Decoys = true })) do
			pcall(C.Knockback, C, e.Model, Targets.FlatDir(root.Position, e.Root.Position) + Vector3.new(0, 0.3, 0), 45)
		end
	end
end

function BossService:_checkPhase(st)
	local hum = st.Humanoid
	if not hum or hum.MaxHealth <= 0 then
		return
	end
	local phase = Bosses.PhaseFor(st.Def.Id, hum.Health / hum.MaxHealth)
	if phase <= (st.Phase or 1) then
		return
	end
	for p = (st.Phase or 1) + 1, phase do
		st.Phase = p
		st.Model:SetAttribute("Phase", p)
		local ph = st.Def.Phases[p]
		local enter = ph and ph.OnEnter
		Feedback.PlaySound("BossPhase", st.Root)
		if enter then
			if enter.Text then
				for _, pl in ipairs(Net.PlayersNear(st.Root.Position, B.HealthBarRadius)) do
					Feedback.Notify(pl, enter.Text, "Boss", nil, 4)
				end
			end
			if enter.Roar then
				self:_roar(st)
			end
			if type(enter.Summon) == "table" then
				for _, s in ipairs(enter.Summon) do
					for _ = 1, math.max(1, math.floor(tonumber(s.Count) or 1)) do
						local pos = Util.RandomPointInCircle(st.Root.Position, 8, 18 + st.Root.Size.X, rng)
						self:_summonMinion(st, s.EnemyId, EnemyAttacks.GroundBelow(pos, 10))
					end
				end
			end
		end
		-- Brief pause after a phase transition.
		st.NextAttack = math.max(st.NextAttack, os.clock() + 1.5)
	end
	self:_sendState(st, true)
end

function BossService:_pickTarget(st, randomize: boolean): Model?
	local root = st.Root
	if not root then
		return nil
	end
	local candidates = {}
	for _, e in ipairs(Targets.InRadius(st.Center, st.Radius + 15, { Players = true, Decoys = true })) do
		if Targets.IsAlive(e.Model) then
			table.insert(candidates, e)
		end
	end
	if #candidates == 0 then
		return nil
	end
	if randomize then
		return candidates[rng:NextInteger(1, #candidates)].Model
	end
	local best, bestD = nil, math.huge
	for _, e in ipairs(candidates) do
		local d = (e.Root.Position - root.Position).Magnitude
		if d < bestD then
			best, bestD = e.Model, d
		end
	end
	return best
end

local function setState(st, s: string)
	if st.State ~= s then
		st.State = s
		st.Model:SetAttribute("State", s)
	end
end

function BossService:_resetBoss(st)
	if not st.Alive then
		return
	end
	local hum = st.Humanoid
	hum.MaxHealth = st.BaseHealth
	hum.Health = st.BaseHealth
	st.Model:SetAttribute("MaxHealth", st.BaseHealth)
	st.Phase = 1
	st.Model:SetAttribute("Phase", 1)
	st.Enraged = false
	st.Model:SetAttribute("Enraged", false)
	st.Engaged = false
	st.Contributors = {}
	st.ContributorCount = 0
	st.BusyUntil = 0
	self:_despawnMinions(st)
	st.Root.Anchored = false
	st.Model:PivotTo(CFrame.new(st.Center + Vector3.new(0, RigBuilder.GroundOffset(st.Model), 0)))
	setState(st, "Idle")
	self:_clearViewers(st)
end

function BossService:_depart(st)
	if not st.Alive then
		return
	end
	st.Alive = false
	self:_despawnMinions(st)
	self:_clearViewers(st)
	Net.FireNear(st.Root.Position, BOSS_FX_RADIUS, "EnemyFX", { Kind = "Death", Enemy = st.Model, Pos = st.Root.Position, Radius = 14 })
	if st.Model.Parent then
		st.Model:Destroy()
	end
	if st.Def.ServerWide then
		Feedback.NotifyAll(st.Def.Name .. " has withdrawn into the rift.", "Boss", nil, 6)
		self:_scheduleServerWide(st)
	else
		st.RespawnAt = os.clock() + 5
	end
end

function BossService:_tickBoss(st, players, now: number)
	local def = st.Def
	local model, hum, root = st.Model, st.Humanoid, st.Root
	if not model.Parent or hum.Health <= 0 then
		return
	end
	-- Who is in the arena?
	local inArena = 0
	for _, e in ipairs(players) do
		if flatDist(e.Pos, st.Center) <= st.Radius + 20 and math.abs(e.Pos.Y - st.Center.Y) < 60 then
			inArena += 1
		end
	end
	if inArena > 0 then
		st.LastPlayerInArena = now
	end
	if st.Engaged then
		if now - st.LastPlayerInArena >= B.ArenaLeaveReset then
			self:_resetBoss(st)
			return
		end
	else
		if def.ServerWide and now - st.LastPlayerInArena >= SOVEREIGN_IDLE_DEPART then
			self:_depart(st)
			return
		end
		local target = self:_pickTarget(st, false)
		local troot = Targets.RootOf(target)
		if troot and (troot.Position - root.Position).Magnitude <= def.AggroRadius and Targets.Classify(target) == "Player" then
			self:_engage(st)
		else
			if flatDist(root.Position, st.Center) > 8 then
				hum.WalkSpeed = def.WalkSpeed
				hum:MoveTo(st.Center)
			end
			return
		end
	end

	-- Enrage.
	if not st.Enraged and def.Enrage and now - st.FightStart >= def.Enrage.Time then
		st.Enraged = true
		model:SetAttribute("Enraged", true)
		for _, p in ipairs(Net.PlayersNear(root.Position, B.HealthBarRadius)) do
			Feedback.Notify(p, def.Enrage.Text or (def.Name .. " is ENRAGED!"), "Boss", nil, 5)
		end
		self:_roar(st)
		self:_sendState(st, true)
	end

	self:_sendState(st)

	if now < st.BusyUntil then
		return
	end
	local frozen = model:GetAttribute("Frozen") == true
	local slow = math.clamp(tonumber(model:GetAttribute("Slow")) or 0, 0, 0.9)
	local phase = def.Phases[st.Phase] or def.Phases[1]
	local speedMult = (phase.SpeedMultiplier or 1) * (if st.Enraged then def.Enrage.SpeedMultiplier or 1 else 1)
	local Enemy = svc(self, "EnemyService")
	if Enemy and Enemy.GetGlobalModifier then
		local ok, _, spd = pcall(Enemy.GetGlobalModifier, Enemy)
		if ok and tonumber(spd) then
			speedMult *= spd
		end
	end
	hum.WalkSpeed = if frozen then 0 else def.WalkSpeed * speedMult * (1 - slow)
	if frozen then
		return
	end

	local target = self:_pickTarget(st, false)
	local troot = Targets.RootOf(target)
	if not troot then
		setState(st, "Idle")
		hum:MoveTo(st.Center)
		return
	end
	-- Leash: never leave the arena.
	if flatDist(root.Position, st.Center) > def.LeashRadius then
		hum:MoveTo(st.Center)
		setState(st, "Chase")
		return
	end
	local dist = flatDist(root.Position, troot.Position)
	if now >= st.NextAttack then
		local pick = Util.WeightedPick(phase.Attacks, "Weight", rng)
		local attack = pick and def.Attacks[pick.Id]
		if attack then
			attack.Id = attack.Id or pick.Id
			hum:MoveTo(root.Position)
			setState(st, "Windup")
			local busy = EnemyAttacks.Execute(st.Ctx, attack, target)
			local windup = EnemyAttacks.WindupFor(attack)
			local interval = Util.RandomRange(phase.AttackInterval, rng)
			if st.Enraged then
				interval *= def.Enrage.AttackIntervalMultiplier or 1
			end
			st.BusyUntil = now + busy
			st.NextAttack = now + math.max(busy, interval)
			task.delay(windup, function()
				if st.Alive and st.State == "Windup" then
					setState(st, "Attack")
				end
			end)
			return
		end
	end
	setState(st, "Chase")
	local reach = 6 + root.Size.X
	if dist > reach then
		local dir = Targets.FlatDir(root.Position, troot.Position)
		local goal = troot.Position - dir * (reach * 0.7)
		if flatDist(goal, st.Center) > def.LeashRadius - 5 then
			goal = st.Center + Targets.FlatDir(st.Center, goal) * (def.LeashRadius - 5)
		end
		hum:MoveTo(goal)
	else
		hum:MoveTo(root.Position)
		root.CFrame = CFrame.lookAt(root.Position, Vector3.new(troot.Position.X, root.Position.Y, troot.Position.Z))
	end
end

------------------------------------------------------------------------------------------
-- Death / rewards
------------------------------------------------------------------------------------------

function BossService:_reward(st, contributors: { Player }, pos: Vector3)
	local def = st.Def
	local P = svc(self, "ProgressionService")
	local L = svc(self, "LootService")
	local Q = svc(self, "QuestService")
	local D = svc(self, "DataService")
	for _, player in ipairs(contributors) do
		local ok, err = pcall(function()
			local r = def.Rewards or {}
			if L and L.GiveRewardTable then
				L:GiveRewardTable(player, { XP = r.XP, Shards = r.Shards, Cores = r.Cores }, "Boss")
			elseif P then
				P:AwardXP(player, r.XP or 0, "Boss")
				P:AwardShards(player, r.Shards or 0, "Boss")
				P:AwardCores(player, r.Cores or 0, "Boss")
			end
			if L then
				L:RollDrop(player, "boss_" .. def.Id, pos)
			end
			if Q then
				Q:Track(player, "BossKill", def.Id, 1)
			end
			if D then
				local profile = D:GetProfile(player)
				if profile and profile.Counters then
					profile.Counters.BossKills = (profile.Counters.BossKills or 0) + 1
					D:MarkDirty(player)
					D:Sync(player, "Counters")
				end
			end
			Feedback.Notify(player, "You helped defeat " .. def.Name .. "!", "Boss", nil, 6)
		end)
		if not ok then
			warn("[BossService] reward error: " .. tostring(err))
		end
	end
end

function BossService:_onDied(st)
	if not st.Alive then
		return
	end
	st.Alive = false
	st.Engaged = false
	local def = st.Def
	local model = st.Model
	local pos = st.Root.Position
	local hum = st.Humanoid
	local need = hum.MaxHealth * B.ContributionMinPercent
	local contributors = {}
	for player, c in pairs(st.Contributors) do
		if player.Parent == Players and c.Damage >= need then
			table.insert(contributors, player)
		end
	end
	Feedback.PlaySound("BossDefeated", pos)
	Net.FireNear(pos, BOSS_FX_RADIUS, "EnemyFX", { Kind = "Death", Enemy = model, Pos = pos, Radius = 18, Shape = "Boss" })
	Feedback.Burst(pos, (def.Visual and def.Visual.Light and def.Visual.Light.Color) or Color3.fromRGB(139, 92, 246), 30, 60)
	local text = def.Name .. " has been defeated!"
	if def.ServerWide or B.ServerWideAnnounce then
		Feedback.NotifyAll(text, "Boss", nil, 6)
	else
		for _, p in ipairs(Net.PlayersNear(pos, B.HealthBarRadius)) do
			Feedback.Notify(p, text, "Boss", nil, 6)
		end
	end
	self:_clearViewers(st)
	self:_despawnMinions(st)
	if #contributors > 0 then
		task.spawn(self._reward, self, st, contributors, pos)
	end
	BossService.Defeated:Fire(def.Id, contributors, model)

	pcall(function()
		st.Root.Anchored = true
	end)
	local fade = TweenInfo.new(3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= st.Root then
			d.CanQuery = false
			TweenService:Create(d, fade, { Transparency = 1 }):Play()
		end
	end
	task.delay(3.2, function()
		if model.Parent then
			model:Destroy()
		end
	end)
	if def.ServerWide then
		self:_scheduleServerWide(st)
	else
		st.RespawnAt = os.clock() + (def.RespawnTime or 300)
	end
end

------------------------------------------------------------------------------------------
-- Server-wide boss timer
------------------------------------------------------------------------------------------

function BossService:_scheduleServerWide(st)
	local def = st.Def
	local interval = if def.SpawnInterval then Util.RandomRange(def.SpawnInterval, rng) else (def.RespawnTime or 1200)
	st.RespawnAt = os.clock() + interval
	st.Warned = false
end

function BossService:_timerTick(st, now: number)
	local def = st.Def
	if st.Alive then
		return
	end
	if def.ServerWide then
		local warnAt = st.RespawnAt - (def.AnnounceWarning or 60)
		if not st.Warned and now >= warnAt and #Players:GetPlayers() > 0 then
			st.Warned = true
			local zone = Zones.Get(def.Zone)
			local secs = math.max(1, math.floor(st.RespawnAt - now + 0.5))
			Feedback.NotifyAll(string.format("%s will emerge at %s in %s!", def.Name, (zone and zone.Name) or "the Rift", Util.FormatDuration(secs)), "Boss", nil, 8)
			Net.FireAll("CombatFX", { Kind = "BossWarning", Pos = (zone and zone.Center) or Vector3.zero, Extra = { BossId = def.Id, Time = secs } })
		end
		if now >= st.RespawnAt then
			if #Players:GetPlayers() == 0 then
				self:_scheduleServerWide(st)
				return
			end
			self:SpawnBoss(def.Id)
		end
		return
	end
	if now < (st.RespawnAt or 0) then
		return
	end
	-- Regular boss: wake when a player approaches its arena.
	local Center = st.Center
	if not Center then
		Center = self:_arenaFor(def)
		st.Center = Center
	end
	if not Center then
		return
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local alive, _, _, root = Net.IsAlive(p)
		if alive and root and (root.Position - Center).Magnitude <= ARENA_WAKE then
			self:SpawnBoss(def.Id)
			return
		end
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function BossService:Init(registry)
	self.Registry = registry
end

function BossService:Start()
	EnemyAttacks.Setup(self.Registry)
	for _, id in ipairs(Bosses.List) do
		local def = Bosses.Get(id)
		if def then
			local st = {
				Def = def,
				Alive = false,
				Engaged = false,
				Viewers = {} :: { [Player]: boolean },
				RespawnAt = 0,
				Minions = {},
				Contributors = {},
				ContributorCount = 0,
				Phase = 1,
			}
			bosses[id] = st
			if def.ServerWide then
				self:_scheduleServerWide(st)
			end
		end
	end

	local C = svc(self, "CombatService")
	if C and C.Damaged and type(C.Damaged.Connect) == "function" then
		C.Damaged:Connect(function(sourcePlayer, _sourceModel, targetModel, dealt)
			if not sourcePlayer or not targetModel then
				return
			end
			for _, st in pairs(bosses) do
				if st.Alive and st.Model == targetModel then
					self:_recordDamage(st, sourcePlayer, tonumber(dealt) or 0)
					return
				end
			end
		end)
	else
		warn("[BossService] CombatService.Damaged unavailable; boss contributions cannot be tracked")
	end

	Players.PlayerRemoving:Connect(function(player)
		for _, st in pairs(bosses) do
			st.Viewers[player] = nil
		end
	end)

	task.spawn(function()
		while true do
			task.wait(TICK)
			local now = os.clock()
			local players = alivePlayers()
			for _, st in pairs(bosses) do
				local ok, err = pcall(function()
					if st.Alive then
						self:_tickBoss(st, players, now)
					else
						self:_timerTick(st, now)
					end
				end)
				if not ok then
					warn("[BossService] " .. st.Def.Id .. " tick error: " .. tostring(err))
				end
			end
		end
	end)
end

return BossService
