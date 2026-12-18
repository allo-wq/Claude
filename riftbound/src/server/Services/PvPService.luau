--[[
	PvPService (group G, Priority 25)
	Player-versus-player permission, toggle, spawn protection, combat lock and kill rewards.

	Public API
	  PvPService:CanDamage(attackerPlayer, victimPlayer) -> bool
	      false for the same player, dead / missing characters, allies (PartyService:AreAllies),
	      a victim inside Haven, or a victim under spawn protection (Balance.PvP.SpawnProtection
	      seconds after spawning; an attacker who deals PvP damage loses their own protection).
	      true when both are inside a PvPZone, or both have the Player attribute `PvP` = true.
	  PvPService:IsInPvPZone(player) -> bool    PvPZone box markers (optional `Radius` attribute: the
	                                            point must also be within Radius flat studs of the centre)
	  PvPService:SetPvP(player, on) -> bool     server-side toggle (respects cooldown + combat lock)
	  PvPService:IsSpawnProtected(player) -> bool
	  PvPService:InPvPCombat(player) -> bool    dealt / took PvP damage within ToggleOffCombatLock

	Remote owned: PvPToggle (C->S) on: boolean. ToggleCooldown seconds between changes; turning it
	off is refused within ToggleOffCombatLock seconds of PvP combat. Notify explains refusals.
	Player attributes: `PvP` (bool, the toggle), `PvPZone` (bool, inside an arena; 2 Hz loop),
	`SpawnProtectedUntil` (workspace:GetServerTimeNow() timestamp), `KillStreak` (number).

	Kill rewards (CombatService.Killed, victim is a player, killer is a player or their decoy):
	  shards = KillShards + KillShardsPerLevel * victimLevel, XP = KillXP, both x (1 + KillStreakBonus *
	  min(streak, 10)) where streak counts the killer's kills since their last death. No rewards when
	  the same victim was killed by this killer within SameVictimCooldown (profile.PvPKillLog keeps
	  victimUserId -> os.time()). Counters.PvPKills += 1, QuestService:Track("PvPKill", "*", 1),
	  Notify to both players. The victim's streak resets.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Balance = require(Config:WaitForChild("Balance"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Targets = require(Modules:WaitForChild("Gameplay"):WaitForChild("Targets"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local ZONE_TICK = 0.5
local MAX_STREAK = 10

local PvPService = {
	Name = "PvPService",
	Priority = 25,
}

-- player -> {SpawnedAt, LastToggle, LastPvPCombat, Streak}
local states: { [Player]: any } = {}

local function getState(player: Player)
	local st = states[player]
	if not st then
		st = { SpawnedAt = os.clock(), LastToggle = -math.huge, LastPvPCombat = -math.huge, Streak = 0 }
		states[player] = st
	end
	return st
end

local function insideMarker(part: BasePart, pos: Vector3): boolean
	local lp = part.CFrame:PointToObjectSpace(pos)
	local half = part.Size * 0.5
	if math.abs(lp.X) > half.X or math.abs(lp.Y) > half.Y or math.abs(lp.Z) > half.Z then
		return false
	end
	local radius = part:GetAttribute("Radius")
	if type(radius) == "number" and radius > 0 then
		local d = Vector3.new(pos.X - part.Position.X, 0, pos.Z - part.Position.Z).Magnitude
		return d <= radius
	end
	return true
end

local function pointInPvPZone(pos: Vector3): boolean
	for _, inst in ipairs(CollectionService:GetTagged("PvPZone")) do
		if inst:IsA("BasePart") and insideMarker(inst, pos) then
			return true
		end
	end
	return false
end

function PvPService:Init(registry)
	self.Registry = registry
end

function PvPService:IsInPvPZone(player: Player): boolean
	local alive, _, _, root = Net.IsAlive(player)
	if not alive or not root then
		return false
	end
	return pointInPvPZone(root.Position)
end

function PvPService:IsSpawnProtected(player: Player): boolean
	local st = states[player]
	return st ~= nil and os.clock() - st.SpawnedAt < Balance.PvP.SpawnProtection
end

function PvPService:InPvPCombat(player: Player): boolean
	local st = states[player]
	return st ~= nil and os.clock() - st.LastPvPCombat < Balance.PvP.ToggleOffCombatLock
end

function PvPService:CanDamage(attacker: Player?, victim: Player?): boolean
	if typeof(attacker) ~= "Instance" or typeof(victim) ~= "Instance" then
		return false
	end
	if not (attacker :: Instance):IsA("Player") or not (victim :: Instance):IsA("Player") or attacker == victim then
		return false
	end
	local a = attacker :: Player
	local v = victim :: Player
	if a.Parent ~= Players or v.Parent ~= Players then
		return false
	end
	local aliveA, _, _, rootA = Net.IsAlive(a)
	local aliveV, _, _, rootV = Net.IsAlive(v)
	if not aliveA or not aliveV or not rootA or not rootV then
		return false
	end
	if Targets.InHaven(rootV.Position) or Targets.InHaven(rootA.Position) then
		return false
	end
	if self:IsSpawnProtected(v) then
		return false
	end
	local PartyService = self.Registry.PartyService
	if PartyService then
		local ok, allies = pcall(PartyService.AreAllies, PartyService, a, v)
		if ok and allies then
			return false
		end
	end
	if pointInPvPZone(rootA.Position) and pointInPvPZone(rootV.Position) then
		return true
	end
	return a:GetAttribute("PvP") == true and v:GetAttribute("PvP") == true
end

function PvPService:SetPvP(player: Player, on: boolean): boolean
	local st = getState(player)
	local current = player:GetAttribute("PvP") == true
	if current == on then
		return true
	end
	local t = os.clock()
	local wait = Balance.PvP.ToggleCooldown - (t - st.LastToggle)
	if wait > 0 then
		Feedback.Notify(player, string.format("PvP toggle on cooldown (%ds)", math.ceil(wait)), "Warning")
		return false
	end
	if not on and self:InPvPCombat(player) then
		Feedback.Notify(player, "Cannot disable PvP while in combat", "Warning")
		return false
	end
	st.LastToggle = t
	player:SetAttribute("PvP", on)
	Feedback.Notify(player, if on then "PvP enabled - other flagged players can attack you" else "PvP disabled", if on then "Warning" else "Info")
	return true
end

function PvPService:_onSpawn(player: Player)
	local st = getState(player)
	st.SpawnedAt = os.clock()
	-- Any death (reset, void, environment) ends the streak, not only kills routed through DealDamage.
	st.Streak = 0
	player:SetAttribute("KillStreak", 0)
	player:SetAttribute("SpawnProtectedUntil", workspace:GetServerTimeNow() + Balance.PvP.SpawnProtection)
end

function PvPService:_onDamaged(sourcePlayer: Player?, targetModel: Model?, dealt: number)
	if not sourcePlayer or not targetModel or dealt <= 0 then
		return
	end
	local victim = Players:GetPlayerFromCharacter(targetModel)
	if not victim or victim == sourcePlayer then
		return
	end
	local t = os.clock()
	local a = getState(sourcePlayer)
	a.LastPvPCombat = t
	-- Attacking ends your own spawn protection.
	if t - a.SpawnedAt < Balance.PvP.SpawnProtection then
		a.SpawnedAt = t - Balance.PvP.SpawnProtection
		sourcePlayer:SetAttribute("SpawnProtectedUntil", workspace:GetServerTimeNow())
	end
	getState(victim).LastPvPCombat = t
end

function PvPService:_onKilled(sourcePlayer: Player?, sourceModel: Model?, targetModel: Model?)
	if not targetModel then
		return
	end
	local victim = Players:GetPlayerFromCharacter(targetModel)
	if not victim then
		return
	end
	local vs = getState(victim)
	vs.Streak = 0
	victim:SetAttribute("KillStreak", 0)
	local killer = sourcePlayer
	if not killer and sourceModel and CollectionService:HasTag(sourceModel, "Decoy") then
		local id = sourceModel:GetAttribute("Owner")
		if type(id) == "number" then
			killer = Players:GetPlayerByUserId(id)
		end
	end
	if not killer or killer == victim or killer.Parent ~= Players then
		return
	end
	local DataService = self.Registry.DataService
	local profile = DataService and DataService:GetProfile(killer)
	local ks = getState(killer)
	ks.Streak = math.min(ks.Streak + 1, 999)
	killer:SetAttribute("KillStreak", ks.Streak)

	local nowTime = os.time()
	if profile then
		profile.PvPKillLog = profile.PvPKillLog or {}
		local last = profile.PvPKillLog[victim.UserId]
		if type(last) == "number" and nowTime - last < Balance.PvP.SameVictimCooldown then
			Feedback.Notify(killer, "Defeated " .. victim.DisplayName .. " (no reward: killed recently)", "Info")
			Feedback.Notify(victim, "Defeated by " .. killer.DisplayName, "Warning")
			return
		end
		profile.PvPKillLog[victim.UserId] = nowTime
		-- Prune old entries so the log stays small.
		for uid, ts in pairs(profile.PvPKillLog) do
			if type(ts) ~= "number" or nowTime - ts >= Balance.PvP.SameVictimCooldown then
				profile.PvPKillLog[uid] = nil
			end
		end
		profile.Counters.PvPKills = (profile.Counters.PvPKills or 0) + 1
		DataService:MarkDirty(killer)
		DataService:Sync(killer, "Counters")
	end

	local victimLevel = 1
	local ProgressionService = self.Registry.ProgressionService
	if ProgressionService then
		local ok, lvl = pcall(ProgressionService.GetLevel, ProgressionService, victim)
		if ok and type(lvl) == "number" then
			victimLevel = lvl
		end
	end
	local bonus = 1 + Balance.PvP.KillStreakBonus * math.min(ks.Streak, MAX_STREAK)
	local shards = math.floor((Balance.PvP.KillShards + Balance.PvP.KillShardsPerLevel * victimLevel) * bonus + 0.5)
	local xp = math.floor(Balance.PvP.KillXP * bonus + 0.5)
	if ProgressionService then
		ProgressionService:AwardShards(killer, shards, "PvPKill")
		ProgressionService:AwardXP(killer, xp, "PvPKill")
	end
	local QuestService = self.Registry.QuestService
	if QuestService then
		QuestService:Track(killer, "PvPKill", "*", 1)
	end
	local streakText = if ks.Streak >= 2 then string.format(" - %d kill streak!", ks.Streak) else ""
	Feedback.Notify(killer, string.format("Defeated %s: +%d shards, +%d XP%s", victim.DisplayName, shards, xp, streakText), "Success")
	Feedback.Notify(victim, "Defeated by " .. killer.DisplayName, "Warning")
	if ks.Streak >= 5 and ks.Streak % 5 == 0 then
		Feedback.NotifyAll(string.format("%s is on a %d kill streak!", killer.DisplayName, ks.Streak), "Event", nil, nil, killer)
	end
end

function PvPService:_zoneTick()
	for _, player in ipairs(Players:GetPlayers()) do
		local inside = self:IsInPvPZone(player)
		if (player:GetAttribute("PvPZone") == true) ~= inside then
			player:SetAttribute("PvPZone", inside)
			if inside then
				Feedback.Notify(player, "Entered a PvP arena - everyone here can fight", "Warning")
			end
		end
	end
end

function PvPService:Start()
	Net.OnServer("PvPToggle", function(player, on)
		self:SetPvP(player, on == true)
	end, { Net.V.Boolean() })

	local function hook(player: Player)
		getState(player)
		if player:GetAttribute("PvP") == nil then
			player:SetAttribute("PvP", false)
		end
		player:SetAttribute("KillStreak", 0)
		player.CharacterAdded:Connect(function()
			self:_onSpawn(player)
		end)
		if player.Character then
			self:_onSpawn(player)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in ipairs(Players:GetPlayers()) do
		hook(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	-- CombatService starts before us (Priority 20); connect to its signals.
	local CombatService = self.Registry.CombatService
	if CombatService and CombatService.Killed and CombatService.Damaged then
		CombatService.Damaged:Connect(function(sourcePlayer, _sourceModel, targetModel, dealt)
			self:_onDamaged(sourcePlayer, targetModel, dealt)
		end)
		CombatService.Killed:Connect(function(sourcePlayer, sourceModel, targetModel)
			self:_onKilled(sourcePlayer, sourceModel, targetModel)
		end)
	else
		warn("[PvPService] CombatService signals unavailable; PvP kill rewards disabled")
	end

	task.spawn(function()
		while true do
			task.wait(ZONE_TICK)
			local ok, err = pcall(self._zoneTick, self)
			if not ok then
				warn("[PvPService] zone tick error: " .. tostring(err))
			end
		end
	end)
end

return PvPService
