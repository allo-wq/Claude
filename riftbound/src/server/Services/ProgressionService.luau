--[[
	ProgressionService (group P, Priority 10)
	XP / levels, currencies and materials, skill tree, abilities, stat points, rebirth and
	transformations (ARCHITECTURE §4, SERVER_API ProgressionService).

	Public API
	  ProgressionService:AwardXP(player, amount, reason?) -> number        XP actually granted (x XPBonus)
	  ProgressionService:AwardShards(player, n, reason?) -> boolean        n > 0 grants (x ShardBonus);
	                                                                       n < 0 spends (false if not enough)
	  ProgressionService:AwardCores(player, n, reason?) -> boolean         same rules, no bonus
	  ProgressionService:GetLevel(player) -> number
	  ProgressionService:CanAfford(player, price {Shards?, Cores?, Materials?}) -> boolean
	  ProgressionService:SpendCurrency(player, price) -> boolean           atomic check then deduct
	  ProgressionService:AddMaterial(player, id, n) -> boolean             n > 0 also QuestService:Track("Collect")
	  ProgressionService:GetActiveTransformation(player) -> id?
	  ProgressionService:IsStunImmune(player) -> boolean
	  ProgressionService:UnlockTransformation(player, id, silent?) -> boolean
	  ProgressionService:EndTransformation(player, reason?)
	Signals: ProgressionService.LeveledUp(player, newLevel), ProgressionService.Reborn(player, rebirths),
	         ProgressionService.Transformed(player, id?)  (id nil when it ends)
	Remotes owned: SkillAction, RebirthAction, TransformAction.

	SkillAction data (table): the node / ability id is read from data.Id (also accepted: NodeId,
	Node, AbilityId, Ability). SetHotbar {Slot = 1..4, Id = abilityId | ""}; SpendStat {Stat, Amount?}.

	Transformations: TransformAction(id) on a transformation that is not unlocked yet but whose
	Unlock requirement is met claims it first (consuming one Unlock.Material unless the rebirth
	requirement is met), then activates it. TransformAction(nil) reverts early. The cooldown
	(profile.TransformCooldownUntil, os.time) starts when the transformation ends (expiry, revert,
	death or leaving). StompDamagePercent / VoidPulseDamagePercent are fractions of the
	transformed player's MaxHealth, dealt as "Ability" damage through CombatService:DealDamage to
	enemies (and to players only when PvPService:CanDamage allows it).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Balance = require(Config:WaitForChild("Balance"))
local Progression = require(Config:WaitForChild("Progression"))
local Abilities = require(Config:WaitForChild("Abilities"))
local SkillTree = require(Config:WaitForChild("SkillTree"))
local Transformations = require(Config:WaitForChild("Transformations"))
local Items = require(Config:WaitForChild("Items"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Signal = require(Modules:WaitForChild("Gameplay"):WaitForChild("Signal"))
local Targets = require(Modules:WaitForChild("Gameplay"):WaitForChild("Targets"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))
local CharacterUtil = require(Modules:WaitForChild("Progression"):WaitForChild("CharacterUtil"))

local TRANSFORM_FOLDER = "RiftTransform"
local HOVER_TICK = 0.1
local SCALE_VALUES = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" }

local ProgressionService = {
	Name = "ProgressionService",
	Priority = 10,
}

ProgressionService.LeveledUp = Signal.new()
ProgressionService.Reborn = Signal.new()
ProgressionService.Transformed = Signal.new()

-- Active transformation runtime state per player.
type ActiveState = {
	Id: string,
	EndsAt: number,
	Token: number,
	Character: Model?,
	Restore: { () -> () },
	Force: VectorForce?,
	DiedConn: RBXScriptConnection?,
}

local active: { [Player]: ActiveState } = {}
local tokenCounter = 0

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function ProgressionService:Init(registry)
	self.Registry = registry
end

function ProgressionService:_profile(player: Player)
	local DataService = self.Registry.DataService
	return DataService and DataService:GetProfile(player)
end

function ProgressionService:_sync(player: Player, ...: string)
	local DataService = self.Registry.DataService
	if not DataService then
		return
	end
	DataService:MarkDirty(player)
	for _, key in ipairs({ ... }) do
		DataService:Sync(player, key)
	end
end

function ProgressionService:_stats(player: Player, profile)
	local StatsService = self.Registry.StatsService
	if StatsService then
		local ok, stats = pcall(StatsService.GetCombatStats, StatsService, player)
		if ok and stats then
			return stats
		end
	end
	return Formulas.CombatStatsFromProfile(profile)
end

function ProgressionService:_refreshStats(player: Player)
	local StatsService = self.Registry.StatsService
	if StatsService then
		StatsService:Refresh(player)
	else
		local DataService = self.Registry.DataService
		if DataService then
			DataService:Sync(player, "Stats")
		end
	end
end

function ProgressionService:_track(player: Player, kind: string, key: string, amount: number)
	local QuestService = self.Registry.QuestService
	if QuestService then
		local ok, err = pcall(QuestService.Track, QuestService, player, kind, key, amount)
		if not ok then
			warn("[ProgressionService] QuestService:Track failed: " .. tostring(err))
		end
	end
end

function ProgressionService:_leaderboard(player: Player)
	local LeaderboardService = self.Registry.LeaderboardService
	if LeaderboardService then
		LeaderboardService:Refresh(player)
	end
end

local function fail(player: Player, text: string)
	Feedback.Notify(player, text, "Warning")
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function clampInt(n: number, max: number): number
	return math.clamp(math.floor(n + 0.5), 0, max)
end

------------------------------------------------------------------------------------------
-- Currencies and materials
------------------------------------------------------------------------------------------

function ProgressionService:GetLevel(player: Player): number
	local profile = self:_profile(player)
	return if profile then profile.Level else 1
end

function ProgressionService:AwardShards(player: Player, n: number, reason: string?): boolean
	local profile = self:_profile(player)
	if not profile or type(n) ~= "number" or n ~= n or n == 0 then
		return false
	end
	if n > 0 then
		local bonus = self:_stats(player, profile).ShardBonus or 0
		local amount = math.floor(n * (1 + bonus) + 0.5)
		profile.Shards = clampInt(profile.Shards + amount, Balance.Economy.MaxShards)
	else
		local cost = math.floor(-n + 0.5)
		if profile.Shards < cost then
			return false
		end
		profile.Shards -= cost
	end
	self:_sync(player, "Currency")
	return true
end

function ProgressionService:AwardCores(player: Player, n: number, reason: string?): boolean
	local profile = self:_profile(player)
	if not profile or type(n) ~= "number" or n ~= n or n == 0 then
		return false
	end
	local amount = math.floor(n + 0.5)
	if amount == 0 then
		return false
	end
	if amount > 0 then
		profile.Cores = clampInt(profile.Cores + amount, Balance.Economy.MaxCores)
	else
		if profile.Cores < -amount then
			return false
		end
		profile.Cores += amount
	end
	self:_sync(player, "Currency")
	return true
end

local function priceParts(price)
	if type(price) ~= "table" then
		return 0, 0, {}
	end
	local shards = math.max(0, math.floor(tonumber(price.Shards) or 0))
	local cores = math.max(0, math.floor(tonumber(price.Cores) or 0))
	local mats = {}
	if type(price.Materials) == "table" then
		for id, n in pairs(price.Materials) do
			local count = math.max(0, math.floor(tonumber(n) or 0))
			if count > 0 then
				mats[id] = count
			end
		end
	end
	return shards, cores, mats
end

local function canAffordProfile(profile, price): boolean
	local shards, cores, mats = priceParts(price)
	if profile.Shards < shards or profile.Cores < cores then
		return false
	end
	for id, n in pairs(mats) do
		if (profile.Materials[id] or 0) < n then
			return false
		end
	end
	return true
end

function ProgressionService:CanAfford(player: Player, price): boolean
	local profile = self:_profile(player)
	if not profile then
		return false
	end
	return canAffordProfile(profile, price)
end

function ProgressionService:SpendCurrency(player: Player, price): boolean
	local profile = self:_profile(player)
	if not profile or not canAffordProfile(profile, price) then
		return false
	end
	local shards, cores, mats = priceParts(price)
	profile.Shards -= shards
	profile.Cores -= cores
	local matsChanged = false
	for id, n in pairs(mats) do
		local left = (profile.Materials[id] or 0) - n
		profile.Materials[id] = if left > 0 then left else nil
		matsChanged = true
	end
	if shards > 0 or cores > 0 then
		self:_sync(player, "Currency")
	end
	if matsChanged then
		self:_sync(player, "Materials")
	end
	return true
end

function ProgressionService:AddMaterial(player: Player, id: string, n: number): boolean
	local profile = self:_profile(player)
	local def = Items.GetMaterial(id)
	if not profile or not def or type(n) ~= "number" or n ~= n then
		return false
	end
	local amount = math.floor(n + 0.5)
	if amount == 0 then
		return false
	end
	local have = profile.Materials[id] or 0
	if amount < 0 and have < -amount then
		return false
	end
	local maxStack = math.min(def.MaxStack or Balance.Economy.MaxMaterialStack, Balance.Economy.MaxMaterialStack)
	local left = math.clamp(have + amount, 0, maxStack)
	profile.Materials[id] = if left > 0 then left else nil
	self:_sync(player, "Materials")
	if amount > 0 then
		self:_track(player, "Collect", id, amount)
		if def.UnlocksTransformation then
			local tdef = Transformations.Get(def.UnlocksTransformation)
			if tdef and not profile.Transformations.Unlocked[tdef.Id] then
				Feedback.Notify(player, ("%s found! Claim the %s transformation (Lv %d)."):format(def.Name, tdef.Name, tdef.Unlock.MinLevel or 1), "Loot", tdef.Rarity, 7)
			end
		end
	end
	return true
end

------------------------------------------------------------------------------------------
-- XP and levels
------------------------------------------------------------------------------------------

function ProgressionService:_levelUp(player: Player, profile, newLevel: number)
	profile.StatPoints += Progression.StatPointsPerLevel
	profile.SkillPoints += Progression.SkillPointsForLevel(newLevel)
	local reward = Progression.LevelRewards[newLevel]
	local text = ("Level %d reached! +%d stat points"):format(newLevel, Progression.StatPointsPerLevel)
	if reward then
		if reward.Shards and reward.Shards > 0 then
			profile.Shards = clampInt(profile.Shards + reward.Shards, Balance.Economy.MaxShards)
			text ..= (", +%s shards"):format(Util.FormatNumber(reward.Shards))
		end
		if reward.Cores and reward.Cores > 0 then
			profile.Cores = clampInt(profile.Cores + reward.Cores, Balance.Economy.MaxCores)
			text ..= (", +%d %s"):format(reward.Cores, Util.Plural(reward.Cores, "core"))
		end
	end
	Feedback.Notify(player, text, "Level")
	if reward and reward.Text then
		Feedback.Notify(player, reward.Text, "Info", nil, 6)
	end
	if newLevel == Progression.Rebirth.MinLevel and profile.Rebirths == 0 then
		Feedback.NotifyAll(("%s reached level %d!"):format(player.DisplayName, newLevel), "Level", nil, 5, player)
	end
end

function ProgressionService:AwardXP(player: Player, amount: number, reason: string?): number
	local profile = self:_profile(player)
	if not profile or type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount == math.huge then
		return 0
	end
	if profile.Level >= Progression.LevelCap then
		return 0
	end
	local bonus = self:_stats(player, profile).XPBonus or 0
	local gained = math.floor(amount * (1 + bonus) + 0.5)
	if gained <= 0 then
		return 0
	end
	profile.XP += gained
	local startLevel = profile.Level
	while profile.Level < Progression.LevelCap do
		local need = Formulas.XPToNext(profile.Level)
		if profile.XP < need then
			break
		end
		profile.XP -= need
		profile.Level += 1
		self:_levelUp(player, profile, profile.Level)
	end
	if profile.Level >= Progression.LevelCap then
		profile.XP = 0
	end
	if profile.Level > startLevel then
		self:_onLeveled(player, profile, startLevel)
	else
		self:_sync(player, "Level")
	end
	return gained
end

function ProgressionService:_onLeveled(player: Player, profile, fromLevel: number)
	self:_sync(player, "Level", "Currency", "Skills")
	self:_refreshStats(player) -- syncs "Stats"
	local alive, char, hum = Net.IsAlive(player)
	if alive and hum then
		hum.Health = hum.MaxHealth
	end
	if char then
		Feedback.LevelUpFX(char)
		local root = rootOf(player)
		if root then
			Feedback.PlaySound("LevelUp", root)
		end
	end
	self:_track(player, "Level", "*", profile.Level)
	self:_leaderboard(player)
	for level = fromLevel + 1, profile.Level do
		self.LeveledUp:Fire(player, level)
	end
end

------------------------------------------------------------------------------------------
-- SkillAction
------------------------------------------------------------------------------------------

local function dataId(data): string?
	if type(data) ~= "table" then
		return nil
	end
	for _, key in ipairs({ "Id", "NodeId", "Node", "AbilityId", "Ability" }) do
		local v = data[key]
		if type(v) == "string" and #v <= 48 then
			return v
		end
	end
	return nil
end

function ProgressionService:_unlockNode(player: Player, profile, data)
	local id = dataId(data)
	local node = id and SkillTree.Get(id)
	if not node then
		return
	end
	local ok, reason = SkillTree.CanUnlock(node.Id, profile.Skills, profile.Level, profile.SkillPoints)
	if not ok then
		fail(player, reason or "Cannot unlock that skill.")
		return
	end
	profile.SkillPoints -= node.Cost
	profile.Skills[node.Id] = true
	self:_sync(player, "Skills")
	self:_refreshStats(player)
	local root = rootOf(player)
	if root then
		Feedback.PlaySound("SkillUnlock", root)
	end
	Feedback.Notify(player, ("Skill unlocked: %s"):format(node.Name), "Success")
end

local function firstFreeHotbarSlot(profile): number?
	for i = 1, 4 do
		if profile.Hotbar[i] == "" then
			return i
		end
	end
	return nil
end

function ProgressionService:_upgradeAbility(player: Player, profile, data)
	local id = dataId(data)
	local def = id and Abilities.Get(id)
	if not def then
		return
	end
	local entry = profile.Abilities[def.Id]
	local unlocked = entry ~= nil and entry.Unlocked == true
	local currentRank = if unlocked then (entry.Rank or 1) else 0
	local toRank = currentRank + 1
	if toRank > (def.MaxRank or 5) then
		fail(player, def.Name .. " is already at max rank.")
		return
	end
	local cost = Formulas.AbilityUpgradeCost(def.Id, toRank)
	if not cost then
		return
	end
	local needLevel = cost.Level or def.UnlockLevel or 1
	if profile.Level < needLevel then
		fail(player, ("%s rank %d requires level %d."):format(def.Name, toRank, needLevel))
		return
	end
	if not self:SpendCurrency(player, cost) then
		fail(player, "Not enough resources.")
		return
	end
	if unlocked then
		entry.Rank = toRank
	else
		profile.Abilities[def.Id] = { Unlocked = true, Rank = 1 }
		if not table.find(profile.Hotbar, def.Id) then
			local slot = firstFreeHotbarSlot(profile)
			if slot then
				profile.Hotbar[slot] = def.Id
			end
		end
	end
	self:_sync(player, "Abilities")
	local root = rootOf(player)
	if root then
		Feedback.PlaySound(if toRank == 1 then "SkillUnlock" else "Upgrade", root)
	end
	if toRank == 1 then
		Feedback.Notify(player, ("Ability unlocked: %s"):format(def.Name), "Success")
	else
		Feedback.Notify(player, ("%s upgraded to rank %d"):format(def.Name, toRank), "Success")
	end
end

function ProgressionService:_setHotbar(player: Player, profile, data)
	if type(data) ~= "table" then
		return
	end
	local slot = data.Slot
	if not Net.isFiniteNumber(slot, 1, 4) or slot ~= math.floor(slot) then
		return
	end
	local id = data.Id
	if id == nil then
		id = ""
	end
	if type(id) ~= "string" then
		return
	end
	if id ~= "" then
		local def = Abilities.Get(id)
		local entry = def and profile.Abilities[id]
		if not entry or not entry.Unlocked then
			return
		end
		-- Move: an ability lives in at most one slot (swap with the target slot's content).
		local existing = table.find(profile.Hotbar, id)
		if existing and existing ~= slot then
			profile.Hotbar[existing] = profile.Hotbar[slot]
		end
	end
	profile.Hotbar[slot] = id
	self:_sync(player, "Abilities")
end

function ProgressionService:_spendStat(player: Player, profile, data)
	if type(data) ~= "table" then
		return
	end
	local stat = data.Stat
	if type(stat) ~= "string" or not Progression.Stats[stat] then
		return
	end
	local amount = data.Amount
	if amount == nil then
		amount = 1
	end
	if not Net.isFiniteNumber(amount, 1, 1000) then
		return
	end
	amount = math.floor(amount)
	local current = profile.Stats[stat] or 0
	amount = math.min(amount, profile.StatPoints, Progression.MaxStatPerAttribute - current)
	if amount <= 0 then
		if current >= Progression.MaxStatPerAttribute then
			fail(player, stat .. " is maxed.")
		else
			fail(player, "No stat points available.")
		end
		return
	end
	profile.StatPoints -= amount
	profile.Stats[stat] = current + amount
	self:_refreshStats(player) -- syncs "Stats"
	local DataService = self.Registry.DataService
	if DataService then
		DataService:MarkDirty(player)
	end
end

function ProgressionService:_onSkillAction(player: Player, action: string, data)
	local profile = self:_profile(player)
	if not profile then
		return
	end
	if action == "UnlockNode" then
		self:_unlockNode(player, profile, data)
	elseif action == "UpgradeAbility" then
		self:_upgradeAbility(player, profile, data)
	elseif action == "SetHotbar" then
		self:_setHotbar(player, profile, data)
	elseif action == "SpendStat" then
		self:_spendStat(player, profile, data)
	end
end

------------------------------------------------------------------------------------------
-- Rebirth
------------------------------------------------------------------------------------------

function ProgressionService:_giveItem(player: Player, profile, itemId: string, rarity: string?)
	local InventoryService = self.Registry.InventoryService
	if InventoryService then
		local ok, uid = pcall(InventoryService.GiveItem, InventoryService, player, itemId, rarity)
		if ok then
			return uid
		end
		warn("[ProgressionService] InventoryService:GiveItem failed: " .. tostring(uid))
		return nil
	end
	local def = Items.Get(itemId)
	if not def then
		return nil
	end
	local r = rarity
	if not r or not Items.IsAllowedRarity(def, r) then
		r = def.Rarities[#def.Rarities]
	end
	local uid = Util.NewUid()
	profile.Inventory[uid] = { Id = itemId, Rarity = r, Upgrade = 0, Locked = false }
	self:_sync(player, "Inventory")
	return uid
end

function ProgressionService:_onRebirth(player: Player)
	local profile = self:_profile(player)
	if not profile then
		return
	end
	local rb = Progression.Rebirth
	local rebirths = profile.Rebirths
	if rebirths >= rb.MaxRebirths then
		fail(player, "You have reached the maximum number of rebirths.")
		return
	end
	local needLevel = Progression.RebirthLevel(rebirths)
	if profile.Level < needLevel then
		fail(player, ("Rebirth requires level %d."):format(needLevel))
		return
	end
	local cost = Progression.RebirthShardCost(rebirths)
	if profile.Shards < cost then
		fail(player, ("Rebirth costs %s shards."):format(Util.FormatComma(cost)))
		return
	end
	if active[player] then
		self:EndTransformation(player, "Rebirth")
	end

	local n = rebirths + 1
	profile.Shards -= cost
	profile.Rebirths = n
	profile.Level = 1
	profile.XP = 0
	for _, stat in ipairs(Progression.StatList) do
		profile.Stats[stat] = 0
	end
	profile.StatPoints = Progression.TotalStatPoints(1, n)

	local rewards = rb.Rewards
	local cores = (rewards.Cores or 0) + (rewards.CoresPerRebirth or 0) * n
	profile.Cores = clampInt(profile.Cores + cores, Balance.Economy.MaxCores)
	profile.SkillPoints += rewards.SkillPoints or 0
	if (rewards.Shards or 0) > 0 then
		profile.Shards = clampInt(profile.Shards + rewards.Shards, Balance.Economy.MaxShards)
	end

	Feedback.Notify(player, ("REBIRTH %d! +%d cores, +%d skill points. Permanent bonuses increased."):format(n, cores, rewards.SkillPoints or 0), "Level", nil, 7)

	local milestone = rb.Milestones[n]
	if milestone then
		if milestone.Transformation then
			self:UnlockTransformation(player, milestone.Transformation, true)
		end
		if milestone.Items then
			for _, item in ipairs(milestone.Items) do
				self:_giveItem(player, profile, item.Id, item.Rarity)
			end
		end
		if milestone.Text then
			Feedback.Notify(player, milestone.Text, "Success", nil, 7)
		end
	end
	-- Any rebirth-based transformation unlocks reached by count.
	for _, tid in ipairs(Transformations.List) do
		local tdef = Transformations.Get(tid)
		if tdef and tdef.Unlock.Rebirths and n >= tdef.Unlock.Rebirths and not profile.Transformations.Unlocked[tid] then
			self:UnlockTransformation(player, tid, true)
		end
	end

	local title = Progression.RebirthTitle(n)
	Feedback.NotifyAll(("%s has been reborn%s (Rebirth %d)!"):format(player.DisplayName, if title ~= "" then " as " .. title else "", n), "Level", nil, 5, player)

	self:_sync(player, "Level", "Currency", "Skills", "Rebirths", "Transformations")
	self:_refreshStats(player)
	local alive, char, hum = Net.IsAlive(player)
	if alive and hum then
		hum.Health = hum.MaxHealth
	end
	if char then
		Feedback.LevelUpFX(char, Color3.fromRGB(139, 92, 246))
		local root = rootOf(player)
		if root then
			Feedback.PlaySound("Rebirth", root)
			Feedback.Burst(root.Position, Color3.fromRGB(196, 181, 253), 16, 60)
		end
	end
	self:_track(player, "Level", "*", 1)
	self:_leaderboard(player)
	self.Reborn:Fire(player, n)
end

------------------------------------------------------------------------------------------
-- Transformations
------------------------------------------------------------------------------------------

function ProgressionService:GetActiveTransformation(player: Player): string?
	local st = active[player]
	return if st then st.Id else nil
end

function ProgressionService:IsStunImmune(player: Player): boolean
	local st = active[player]
	if not st then
		return false
	end
	local def = Transformations.Get(st.Id)
	return def ~= nil and def.Mechanics ~= nil and def.Mechanics.StunImmune == true
end

-- Marks a transformation unlocked. When the rebirth requirement is not met, one Unlock.Material
-- is consumed (the caller checked MeetsUnlock or grants it directly, e.g. rebirth milestones).
function ProgressionService:UnlockTransformation(player: Player, id: string, silent: boolean?): boolean
	local profile = self:_profile(player)
	local def = Transformations.Get(id)
	if not profile or not def then
		return false
	end
	if profile.Transformations.Unlocked[def.Id] then
		return true
	end
	profile.Transformations.Unlocked[def.Id] = true
	self:_sync(player, "Transformations")
	if not silent then
		Feedback.Notify(player, ("Transformation unlocked: %s"):format(def.Name), "Success", def.Rarity, 6)
	end
	return true
end

function ProgressionService:_claim(player: Player, profile, def): boolean
	if not Transformations.MeetsUnlock(def, profile) then
		fail(player, ("%s requires: %s"):format(def.Name, def.Unlock.Text or "unknown"))
		return false
	end
	local u = def.Unlock
	local byRebirth = u.Rebirths ~= nil and profile.Rebirths >= u.Rebirths
	if not byRebirth and u.Material then
		if not self:AddMaterial(player, u.Material, -1) then
			return false
		end
	end
	return self:UnlockTransformation(player, def.Id)
end

local function makeEmitter(parent: Instance, p)
	local e = Instance.new("ParticleEmitter")
	e.Name = "TransformParticles"
	e.Color = ColorSequence.new(p.Color or Color3.new(1, 1, 1))
	e.Rate = p.Rate or 20
	e.LightEmission = p.LightEmission or 1
	e.LightInfluence = 0
	local size = p.Size or 0.4
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	local life = p.Lifetime or 1
	e.Lifetime = NumberRange.new(life * 0.6, life)
	local speed = p.Speed or 2
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 1
	e.Parent = parent
	return e
end

local function cosmeticPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	CharacterUtil.Cosmetic(p)
	return p
end

-- Builds every visual of a transformation; returns restore callbacks.
function ProgressionService:_applyVisual(char: Model, def, folder: Folder): { () -> () }
	local restore = {}
	local visual = def.Visual or {}
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")

	-- Body colour / material on listed parts.
	if visual.MaterialParts then
		for _, name in ipairs(visual.MaterialParts) do
			local part = char:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				local oldColor, oldMat = part.Color, part.Material
				if visual.BodyColor then
					part.Color = visual.BodyColor
				end
				if visual.Material then
					part.Material = visual.Material
				end
				table.insert(restore, function()
					if part.Parent then
						part.Color = oldColor
						part.Material = oldMat
					end
				end)
			end
		end
	end

	-- Size (R15 body scale values).
	local scale = visual.SizeScale or 1
	if hum and scale ~= 1 and CharacterUtil.IsR15(char) then
		for _, valueName in ipairs(SCALE_VALUES) do
			local v = hum:FindFirstChild(valueName)
			if v and v:IsA("NumberValue") then
				local old = v.Value
				v.Value = old * scale
				table.insert(restore, function()
					if v.Parent then
						v.Value = old
					end
				end)
			end
		end
	end

	-- Highlight.
	if visual.Highlight then
		local h = Instance.new("Highlight")
		h.Name = "TransformHighlight"
		h.FillColor = visual.Highlight.FillColor or def.Color
		h.OutlineColor = visual.Highlight.OutlineColor or def.SecondaryColor
		h.FillTransparency = visual.Highlight.FillTransparency or 0.7
		h.OutlineTransparency = visual.Highlight.OutlineTransparency or 0.2
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Adornee = char
		h.Parent = folder
	end

	if root and root:IsA("BasePart") then
		local att = Instance.new("Attachment")
		att.Name = "TransformCenter"
		att.Parent = root
		table.insert(restore, function()
			att:Destroy()
		end)
		if visual.Particles then
			makeEmitter(att, visual.Particles)
		end
		if visual.Aura then
			local light = Instance.new("PointLight")
			light.Name = "TransformAura"
			light.Color = visual.Aura.Color or def.Color
			light.Range = visual.Aura.Range or 14
			light.Brightness = visual.Aura.Brightness or 2
			light.Shadows = false
			light.Parent = att
		end
		if visual.Trail then
			local a0 = Instance.new("Attachment")
			a0.Name = "TransformTrailTop"
			a0.Position = Vector3.new(0, 1.2, 0)
			a0.Parent = root
			local a1 = Instance.new("Attachment")
			a1.Name = "TransformTrailBottom"
			a1.Position = Vector3.new(0, -1.2, 0)
			a1.Parent = root
			local trail = Instance.new("Trail")
			trail.Name = "TransformTrail"
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Color = ColorSequence.new(visual.Trail.Color or def.Color)
			trail.Lifetime = visual.Trail.Lifetime or 0.3
			trail.LightEmission = 1
			trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
			trail.FaceCamera = true
			trail.Parent = root
			table.insert(restore, function()
				trail:Destroy()
				a0:Destroy()
				a1:Destroy()
			end)
		end
	end

	-- Halo above the head.
	local head = CharacterUtil.GetPart(char, "Head")
	if visual.Halo and head then
		local halo = cosmeticPart("Halo", Enum.PartType.Cylinder, Vector3.new(0.15, 2.2, 2.2), def.SecondaryColor or def.Color, Enum.Material.Neon, 0.35)
		CharacterUtil.Weld(head, halo, CFrame.new(0, head.Size.Y * 0.5 + 0.8, 0) * CFrame.Angles(0, 0, math.rad(90)))
		halo.Parent = folder
		local light = Instance.new("PointLight")
		light.Color = def.SecondaryColor or def.Color
		light.Range = 6
		light.Brightness = 1.5
		light.Parent = halo
	end

	-- Wings on the back.
	local torso = CharacterUtil.GetPart(char, "UpperTorso")
	if visual.Wings and torso then
		local wingColor = visual.WingColor or def.Color
		for _, side in ipairs({ -1, 1 }) do
			local wing = Instance.new("WedgePart")
			wing.Name = if side < 0 then "LeftWing" else "RightWing"
			wing.Size = Vector3.new(0.2, 3.6, 2.6)
			wing.Color = wingColor
			wing.Material = Enum.Material.Neon
			wing.Transparency = 0.25
			CharacterUtil.Cosmetic(wing)
			local cf = CFrame.new(side * 1.3, 0.9, torso.Size.Z * 0.5 + 0.35)
				* CFrame.Angles(0, math.rad(side * 25), math.rad(side * -35))
			CharacterUtil.Weld(torso, wing, cf)
			wing.Parent = folder
			makeEmitter(wing, { Color = wingColor, Rate = 10, Size = 0.3, Speed = 1, LightEmission = 1, Lifetime = 1 })
		end
	end

	return restore
end

function ProgressionService:_startHover(player: Player, st: ActiveState, def, char: Model)
	local mech = def.Mechanics or {}
	if not mech.Hover then
		return
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not hum then
		return
	end
	local att = root:FindFirstChild("TransformCenter")
	if not att or not att:IsA("Attachment") then
		return
	end
	local force = Instance.new("VectorForce")
	force.Name = "HoverForce"
	force.Attachment0 = att
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Force = Vector3.zero
	force.Parent = att
	st.Force = force
	local height = mech.HoverHeight or 3
	local params = Targets.WorldRayParams({ char })
	local token = st.Token
	task.spawn(function()
		while active[player] == st and st.Token == token and force.Parent and root.Parent do
			local mass = root.AssemblyMass
			local g = workspace.Gravity
			local feetOffset = hum.HipHeight + root.Size.Y * 0.5
			local hit = workspace:Raycast(root.Position, Vector3.new(0, -(feetOffset + height + 6), 0), params)
			local factor
			if hit then
				local above = root.Position.Y - feetOffset - hit.Position.Y
				if above < height then
					factor = 1.12 -- rise to hover height
				else
					factor = 0.97 -- hold, drifting down slowly
				end
			else
				factor = 0.85 -- far from ground: slow, gliding fall
			end
			local vy = root.AssemblyLinearVelocity.Y
			-- Damp vertical speed so the hover does not bounce.
			force.Force = Vector3.new(0, mass * g * factor - mass * vy * 2, 0)
			task.wait(HOVER_TICK)
		end
	end)
end

function ProgressionService:_damageAround(player: Player, center: Vector3, radius: number, damage: number, kind: string, knockback: number?)
	local CombatService = self.Registry.CombatService
	if not CombatService or damage <= 0 then
		return
	end
	local PvPService = self.Registry.PvPService
	local char = player.Character
	local hits = Targets.InRadius(center, radius, { Enemies = true, Players = PvPService ~= nil, Exclude = if char then { char } else nil })
	for _, t in ipairs(hits) do
		local allowed = true
		if t.Kind == "Player" then
			allowed = t.Player ~= nil and t.Player ~= player and PvPService ~= nil and PvPService:CanDamage(player, t.Player)
		end
		if allowed and t.Humanoid and t.Root then
			local dir = Util.FlatDirection(center, t.Root.Position)
			CombatService:DealDamage(player, t.Humanoid, damage, {
				Kind = "Ability",
				Knockback = knockback,
				KnockbackDir = dir,
				AbilityId = kind,
			})
		end
	end
end

function ProgressionService:_startVoidPulse(player: Player, st: ActiveState, def)
	local mech = def.Mechanics or {}
	local interval = mech.VoidPulseInterval
	if not interval or interval <= 0 then
		return
	end
	local token = st.Token
	task.spawn(function()
		while true do
			task.wait(interval)
			if active[player] ~= st or st.Token ~= token then
				return
			end
			local alive, _, hum, root = Net.IsAlive(player)
			if alive and hum and root then
				local radius = mech.VoidPulseRadius or 12
				Feedback.Ring(root.Position - Vector3.new(0, 2.5, 0), def.Color, radius, 0.5)
				Net.FireAll("CombatFX", { Kind = "TransformPulse", Source = player.Character, Pos = root.Position, Extra = { Radius = radius, Color = def.Color, Id = def.Id } })
				local damage = hum.MaxHealth * (mech.VoidPulseDamagePercent or 0)
				self:_damageAround(player, root.Position, radius, damage, "transform:" .. def.Id, 12)
			end
		end
	end)
end

function ProgressionService:_activate(player: Player, profile, def)
	local alive, char, hum, root = Net.IsAlive(player)
	if not alive or not char or not hum or not root then
		return
	end
	if active[player] then
		fail(player, "A transformation is already active.")
		return
	end
	local now = os.time()
	if (profile.TransformCooldownUntil or 0) > now then
		fail(player, ("Transformation recharging: %s"):format(Util.FormatDuration(profile.TransformCooldownUntil - now)))
		return
	end
	local cost = def.ActivationCost or {}
	local energy = cost.Energy or 0
	local cores = cost.Cores or 0
	if profile.Cores < cores then
		fail(player, ("%s needs %d %s."):format(def.Name, cores, Util.Plural(cores, "core")))
		return
	end
	if energy > 0 then
		local StatsService = self.Registry.StatsService
		if not StatsService or not StatsService:SpendEnergy(player, energy) then
			fail(player, ("%s needs %d energy."):format(def.Name, energy))
			return
		end
	end
	if cores > 0 then
		profile.Cores -= cores
		self:_sync(player, "Currency")
	end

	tokenCounter += 1
	local folder = Instance.new("Folder")
	folder.Name = TRANSFORM_FOLDER
	folder.Parent = char
	local st: ActiveState = {
		Id = def.Id,
		EndsAt = workspace:GetServerTimeNow() + def.Duration,
		Token = tokenCounter,
		Character = char,
		Restore = {},
		Force = nil,
		DiedConn = nil,
	}
	active[player] = st
	st.Restore = self:_applyVisual(char, def, folder)
	table.insert(st.Restore, function()
		folder:Destroy()
	end)

	profile.Transformations.Active = def.Id
	player:SetAttribute("Transformation", def.Id)
	player:SetAttribute("TransformEndsAt", st.EndsAt)
	self:_sync(player, "Transformations")
	self:_refreshStats(player)

	local mech = def.Mechanics or {}
	if mech.HealOnActivate and mech.HealOnActivate > 0 then
		local CombatService = self.Registry.CombatService
		local amount = hum.MaxHealth * mech.HealOnActivate
		if CombatService then
			CombatService:Heal(hum, amount, player)
		else
			hum.Health = math.min(hum.MaxHealth, hum.Health + amount)
		end
	end
	if mech.StompRadius and mech.StompRadius > 0 then
		local radius = mech.StompRadius
		Feedback.Ring(root.Position - Vector3.new(0, 2.5, 0), def.Color, radius, 0.6)
		local damage = hum.MaxHealth * (mech.StompDamagePercent or 0)
		self:_damageAround(player, root.Position, radius, damage, "transform:" .. def.Id, 45)
	end

	Feedback.Burst(root.Position, def.Color, 14, 50)
	local sounds = def.Sounds or {}
	Feedback.PlaySound(sounds.Activate or "Transform", root)
	Net.FireAll("CombatFX", { Kind = "Transform", Source = char, Pos = root.Position, Extra = { Id = def.Id, Phase = "Start", Duration = def.Duration, Color = def.Color } })
	Feedback.Notify(player, ("%s! (%ds)"):format(def.Name, def.Duration), "Success", def.Rarity, 4)

	st.DiedConn = hum.Died:Connect(function()
		if active[player] == st then
			self:EndTransformation(player, "Died")
		end
	end)
	self:_startHover(player, st, def, char)
	self:_startVoidPulse(player, st, def)

	local token = st.Token
	task.delay(def.Duration, function()
		if active[player] == st and st.Token == token then
			self:EndTransformation(player, "Expired")
		end
	end)
	self.Transformed:Fire(player, def.Id)
end

function ProgressionService:EndTransformation(player: Player, reason: string?)
	local st = active[player]
	if not st then
		return
	end
	active[player] = nil
	local def = Transformations.Get(st.Id)
	if st.DiedConn then
		st.DiedConn:Disconnect()
	end
	if st.Force then
		st.Force:Destroy()
	end
	for _, fn in ipairs(st.Restore) do
		pcall(fn)
	end
	player:SetAttribute("Transformation", nil)
	player:SetAttribute("TransformEndsAt", nil)
	local profile = self:_profile(player)
	if profile then
		profile.Transformations.Active = ""
		if def then
			profile.TransformCooldownUntil = os.time() + def.Cooldown
		end
	end
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("TransformCooldownUntil", if profile then profile.TransformCooldownUntil else nil)
	self:_sync(player, "Transformations")
	self:_refreshStats(player)
	local root = rootOf(player)
	if def and root and reason ~= "Died" then
		Feedback.PlaySound((def.Sounds and def.Sounds.End) or "TransformEnd", root)
		Feedback.Burst(root.Position, def.SecondaryColor or def.Color, 8, 20)
		Net.FireAll("CombatFX", { Kind = "Transform", Source = player.Character, Pos = root.Position, Extra = { Id = def.Id, Phase = "End" } })
	end
	if def then
		Feedback.Notify(player, ("%s ended. Recharging %s."):format(def.Name, Util.FormatDuration(def.Cooldown)), "Info", nil, 3)
	end
	self.Transformed:Fire(player, nil)
end

function ProgressionService:_onTransform(player: Player, id: string?)
	local profile = self:_profile(player)
	if not profile then
		return
	end
	if id == nil or id == "" then
		if active[player] then
			self:EndTransformation(player, "Revert")
		end
		return
	end
	local def = Transformations.Get(id)
	if not def then
		return
	end
	if active[player] then
		if active[player].Id == def.Id then
			self:EndTransformation(player, "Revert")
		else
			fail(player, "A transformation is already active.")
		end
		return
	end
	if not profile.Transformations.Unlocked[def.Id] then
		if not self:_claim(player, profile, def) then
			return
		end
	end
	if profile.Level < (def.Unlock.MinLevel or 1) then
		fail(player, ("%s requires level %d."):format(def.Name, def.Unlock.MinLevel))
		return
	end
	self:_activate(player, profile, def)
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function ProgressionService:Start()
	Net.OnServer("SkillAction", function(player, action, data)
		self:_onSkillAction(player, action, data)
	end, { Net.V.OneOf(Net.Actions.SkillAction), Net.V.Optional(Net.V.Table(8)) })

	Net.OnServer("RebirthAction", function(player)
		self:_onRebirth(player)
	end, {})

	Net.OnServer("TransformAction", function(player, id)
		self:_onTransform(player, id)
	end, { Net.V.Optional(Net.V.String(48)) })

	local DataService = self.Registry.DataService
	if DataService then
		DataService:OnProfileLoaded(function(player, profile)
			player:SetAttribute("TransformCooldownUntil", profile.TransformCooldownUntil or 0)
			-- Rebirth-count unlocks the player may have earned before a config change.
			for _, tid in ipairs(Transformations.List) do
				local tdef = Transformations.Get(tid)
				if tdef and tdef.Unlock.Rebirths and profile.Rebirths >= tdef.Unlock.Rebirths and not profile.Transformations.Unlocked[tid] then
					self:UnlockTransformation(player, tid, true)
				end
			end
		end)
		DataService:OnProfileReleasing(function(player)
			if active[player] then
				self:EndTransformation(player, "Left")
			end
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		-- Fallback when DataService already released the profile.
		if active[player] then
			self:EndTransformation(player, "Left")
		end
	end)
end

return ProgressionService
