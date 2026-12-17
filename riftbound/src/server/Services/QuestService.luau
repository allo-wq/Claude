--[[
	QuestService (group P, Priority 30)
	Quest progress, accept / claim / track / abandon (QuestAction remote) and quest rewards.

	Public API (docs/SERVER_API.md):
	  Track(player, kind, key, amount)
	      kind ∈ Quests.Kinds; key = enemy/boss/event/material/zone id, "chest_<tier>",
	      "secret:<id>" or "*". For kind "Level" progress is SET to amount (the current level).
	  Accept(player, questId) -> boolean
	  Claim(player, questId) -> boolean
	  Abandon(player, questId) -> boolean
	  SetTracked(player, questId) -> boolean        ("" clears)
	  IsComplete(player, questId) -> boolean        active and progress >= Amount

	Rules
	  * profile.Quests = {Active = {[id] = progress}, Completed = {[id] = true}, Tracked = id|""}.
	  * Max Quests.MaxActive side + repeatable quests at once (main quests do not count).
	  * Main quests are accepted automatically (the chain's Next on claim). A main quest can be
	    accepted manually only when its predecessor is completed (recovers abandoned/missing chains)
	    and cannot be abandoned. On profile load the chain is repaired the same way.
	  * Repeatables return after def.Cooldown seconds (profile.QuestCooldowns[id] = os.time()).
	  * Rewards through LootService:GiveRewardTable; Rewards.Ability unlocks that ability at rank 1
	    (placed on the first empty hotbar slot).
	  * Accepting a Level quest starts at the current level; a Discover quest for an already
	    discovered zone/secret starts complete.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Quests = require(Config:WaitForChild("Quests"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Items = require(Config:WaitForChild("Items"))
local Balance = require(Config:WaitForChild("Balance"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local QuestService = {
	Name = "QuestService",
	Priority = 30,
}

local KIND_SET = {}
for _, k in ipairs(Quests.Kinds) do
	KIND_SET[k] = true
end

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function QuestService:_profile(player: Player)
	local D = self.Registry and self.Registry.DataService
	return D and D:GetProfile(player)
end

function QuestService:_sync(player: Player, ...)
	local D = self.Registry.DataService
	if not D then
		return
	end
	D:MarkDirty(player)
	for _, key in ipairs({ ... }) do
		D:Sync(player, key)
	end
end

function QuestService:_level(player: Player, profile): number
	local P = self.Registry.ProgressionService
	if P then
		local lvl = P:GetLevel(player)
		if type(lvl) == "number" then
			return lvl
		end
	end
	return (profile and profile.Level) or 1
end

local function sound(player: Player, name: string)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		Feedback.PlaySound(name, root)
	end
end

local function activeSideCount(profile): number
	local n = 0
	for id in pairs(profile.Quests.Active) do
		local def = Quests.Get(id)
		if def and def.Category ~= "Main" then
			n += 1
		end
	end
	return n
end

local function mainPredecessor(def): string?
	if def.Category ~= "Main" or def.Order <= 1 then
		return nil
	end
	return Quests.MainChain[def.Order - 1]
end

-- Unlocks an ability at rank 1 (used by quest rewards). Returns true when newly unlocked.
local function unlockAbility(profile, abilityId: string): boolean
	if not Abilities.Get(abilityId) then
		return false
	end
	local current = profile.Abilities[abilityId]
	if current and current.Unlocked then
		return false
	end
	profile.Abilities[abilityId] = { Unlocked = true, Rank = math.max(1, (current and current.Rank) or 1) }
	if not table.find(profile.Hotbar, abilityId) then
		for i = 1, 4 do
			if profile.Hotbar[i] == nil or profile.Hotbar[i] == "" then
				profile.Hotbar[i] = abilityId
				break
			end
		end
	end
	return true
end

function QuestService:_initialProgress(player: Player, profile, def): number
	if def.Kind == "Level" then
		return math.min(def.Amount, self:_level(player, profile))
	end
	if def.Kind == "Discover" and def.Key ~= "*" and def.Key ~= "secret" and profile.Discovered[def.Key] then
		return def.Amount
	end
	return 0
end

function QuestService:_rewardText(rewards): string
	local parts = {}
	if (rewards.XP or 0) > 0 then
		table.insert(parts, Util.FormatNumber(rewards.XP) .. " XP")
	end
	if (rewards.Shards or 0) > 0 then
		table.insert(parts, Util.FormatNumber(rewards.Shards) .. " shards")
	end
	if (rewards.Cores or 0) > 0 then
		table.insert(parts, Util.Plural(rewards.Cores, "core"))
	end
	for _, item in ipairs(rewards.Items or {}) do
		local def = Items.Get(item.Id)
		if def then
			table.insert(parts, def.Name)
		end
	end
	for id, n in pairs(rewards.Materials or {}) do
		local mat = Items.GetMaterial(id)
		table.insert(parts, string.format("%d %s", n, (mat and mat.Name) or id))
	end
	if rewards.Ability then
		local a = Abilities.Get(rewards.Ability)
		if a then
			table.insert(parts, a.Name .. " ability")
		end
	end
	return table.concat(parts, ", ")
end

------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------

function QuestService:IsComplete(player: Player, questId: string): boolean
	local profile = self:_profile(player)
	local def = Quests.Get(questId)
	if not profile or not def then
		return false
	end
	local progress = profile.Quests.Active[questId]
	return progress ~= nil and progress >= def.Amount
end

function QuestService:Track(player: Player, kind: string, key: string, amount: number?)
	if not KIND_SET[kind] then
		return
	end
	local profile = self:_profile(player)
	if not profile then
		return
	end
	local k = if type(key) == "string" then key else "*"
	local n = tonumber(amount) or 1
	if n ~= n or n <= 0 then
		return
	end
	local changed = false
	for id, progress in pairs(profile.Quests.Active) do
		local def = Quests.Get(id)
		if def and progress < def.Amount and Quests.Matches(def, kind, k) then
			local nextProgress
			if kind == "Level" then
				nextProgress = math.max(progress, math.floor(n))
			else
				nextProgress = progress + n
			end
			nextProgress = math.min(def.Amount, nextProgress)
			if nextProgress ~= progress then
				profile.Quests.Active[id] = nextProgress
				changed = true
				if nextProgress >= def.Amount then
					Feedback.Notify(player, "Quest complete: " .. def.Name .. " — claim your reward", "Quest")
					sound(player, "QuestComplete")
				end
			end
		end
	end
	if changed then
		self:_sync(player, "Quests")
	end
end

function QuestService:Accept(player: Player, questId: string, auto: boolean?): boolean
	local profile = self:_profile(player)
	local def = Quests.Get(questId)
	if not profile or not def then
		return false
	end
	local q = profile.Quests
	local function fail(text: string): boolean
		if not auto then
			Feedback.Notify(player, text, "Warning")
			sound(player, "Error")
		end
		return false
	end
	if q.Active[questId] ~= nil then
		return fail(def.Name .. " is already active.")
	end
	if q.Completed[questId] and not def.Repeatable then
		return fail(def.Name .. " is already completed.")
	end
	if not auto then
		if self:_level(player, profile) < def.MinLevel then
			return fail(string.format("%s requires level %d.", def.Name, def.MinLevel))
		end
		if def.Category == "Main" then
			local prev = mainPredecessor(def)
			if prev and not q.Completed[prev] then
				return fail("Complete the previous story quest first.")
			end
		else
			if activeSideCount(profile) >= Quests.MaxActive then
				return fail(string.format("You can only have %d side quests active.", Quests.MaxActive))
			end
		end
		if def.Repeatable then
			local readyAt = profile.QuestCooldowns and profile.QuestCooldowns[questId]
			local now = os.time()
			if type(readyAt) == "number" and now < readyAt then
				return fail(def.Name .. " returns in " .. Util.FormatDuration(readyAt - now) .. ".")
			end
		end
	end
	q.Active[questId] = self:_initialProgress(player, profile, def)
	if q.Tracked == "" or q.Tracked == nil or (def.Category == "Main" and q.Active[q.Tracked] == nil) then
		q.Tracked = questId
	end
	self:_sync(player, "Quests")
	Feedback.Notify(player, "Quest accepted: " .. def.Name, "Quest")
	sound(player, "QuestAccept")
	if q.Active[questId] >= def.Amount then
		Feedback.Notify(player, "Quest complete: " .. def.Name .. " — claim your reward", "Quest")
	end
	return true
end

function QuestService:_giveRewards(player: Player, profile, def)
	local rewards = def.Rewards
	local L = self.Registry.LootService
	if L then
		L:GiveRewardTable(player, rewards, "Quest:" .. def.Id)
	else
		local P = self.Registry.ProgressionService
		local I = self.Registry.InventoryService
		if P then
			if rewards.XP > 0 then
				P:AwardXP(player, rewards.XP, "Quest:" .. def.Id)
			end
			if rewards.Shards > 0 then
				P:AwardShards(player, rewards.Shards, "Quest:" .. def.Id)
			end
			if rewards.Cores > 0 then
				P:AwardCores(player, rewards.Cores, "Quest:" .. def.Id)
			end
			for id, n in pairs(rewards.Materials) do
				P:AddMaterial(player, id, n)
			end
		end
		if I then
			for _, item in ipairs(rewards.Items) do
				I:GiveItem(player, item.Id, item.Rarity)
			end
		end
	end
	if rewards.Ability and unlockAbility(profile, rewards.Ability) then
		local a = Abilities.Get(rewards.Ability)
		self:_sync(player, "Abilities")
		if a then
			Feedback.Notify(player, "New ability unlocked: " .. a.Name, "Success")
			sound(player, "SkillUnlock")
		end
	end
end

function QuestService:Claim(player: Player, questId: string): boolean
	local profile = self:_profile(player)
	local def = Quests.Get(questId)
	if not profile or not def then
		return false
	end
	local q = profile.Quests
	local progress = q.Active[questId]
	if progress == nil then
		return false
	end
	if progress < def.Amount then
		Feedback.Notify(player, string.format("%s is not complete yet (%d/%d).", def.Name, progress, def.Amount), "Warning")
		sound(player, "Error")
		return false
	end
	-- State first so a failing reward call can never allow a double claim.
	q.Active[questId] = nil
	q.Completed[questId] = true
	if def.Repeatable then
		profile.QuestCooldowns = profile.QuestCooldowns or {}
		profile.QuestCooldowns[questId] = os.time() + def.Cooldown
	end
	if q.Tracked == questId then
		q.Tracked = ""
	end
	self:_sync(player, "Quests")

	self:_giveRewards(player, profile, def)
	local text = self:_rewardText(def.Rewards)
	Feedback.Notify(player, "Quest claimed: " .. def.Name .. (if text ~= "" then " (" .. text .. ")" else ""), "Quest")
	sound(player, "QuestComplete")

	if def.Category == "Main" and def.Next and Quests.Get(def.Next) then
		self:Accept(player, def.Next, true)
	end
	if q.Tracked == "" then
		for id in pairs(q.Active) do
			q.Tracked = id
			break
		end
		self:_sync(player, "Quests")
	end
	return true
end

function QuestService:Abandon(player: Player, questId: string): boolean
	local profile = self:_profile(player)
	local def = Quests.Get(questId)
	if not profile or not def or profile.Quests.Active[questId] == nil then
		return false
	end
	if def.Category == "Main" then
		Feedback.Notify(player, "Story quests cannot be abandoned.", "Warning")
		sound(player, "Error")
		return false
	end
	profile.Quests.Active[questId] = nil
	if profile.Quests.Tracked == questId then
		profile.Quests.Tracked = ""
	end
	self:_sync(player, "Quests")
	Feedback.Notify(player, "Quest abandoned: " .. def.Name, "Info")
	sound(player, "UIClose")
	return true
end

function QuestService:SetTracked(player: Player, questId: string): boolean
	local profile = self:_profile(player)
	if not profile then
		return false
	end
	local q = profile.Quests
	if questId == "" or q.Tracked == questId then
		q.Tracked = ""
	elseif q.Active[questId] ~= nil then
		q.Tracked = questId
	else
		return false
	end
	self:_sync(player, "Quests")
	sound(player, "UIClick")
	return true
end

------------------------------------------------------------------------------------------
-- Profile repair on load
------------------------------------------------------------------------------------------

function QuestService:_onProfileLoaded(player: Player, profile)
	local q = profile.Quests
	local changed = false
	-- Drop unknown quest ids (removed from config).
	for id in pairs(q.Active) do
		if not Quests.Get(id) then
			q.Active[id] = nil
			changed = true
		end
	end
	-- Main chain: ensure the first unfinished story quest is active.
	local hasMain = false
	for id in pairs(q.Active) do
		local def = Quests.Get(id)
		if def and def.Category == "Main" then
			hasMain = true
			break
		end
	end
	if not hasMain then
		for _, id in ipairs(Quests.MainChain) do
			if not q.Completed[id] then
				local def = Quests.Get(id)
				if def then
					q.Active[id] = self:_initialProgress(player, profile, def)
					changed = true
				end
				break
			end
		end
	end
	-- Level quests catch up with the current level.
	for id, progress in pairs(q.Active) do
		local def = Quests.Get(id)
		if def and (def.Kind == "Level" or def.Kind == "Discover") then
			local init = self:_initialProgress(player, profile, def)
			if init > progress then
				q.Active[id] = init
				changed = true
			end
		end
	end
	if q.Tracked ~= "" and q.Active[q.Tracked] == nil then
		q.Tracked = ""
		changed = true
	end
	if q.Tracked == "" then
		for id in pairs(q.Active) do
			q.Tracked = id
			changed = true
			break
		end
	end
	if changed then
		self:_sync(player, "Quests")
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function QuestService:Init(registry)
	self.Registry = registry
end

function QuestService:Start()
	Net.OnServer("QuestAction", function(player, action, questId)
		if questId ~= "" and not Quests.Get(questId) then
			return
		end
		if action == "Accept" then
			self:Accept(player, questId)
		elseif action == "Claim" then
			self:Claim(player, questId)
		elseif action == "Track" then
			self:SetTracked(player, questId)
		elseif action == "Abandon" then
			self:Abandon(player, questId)
		end
	end, { Net.V.OneOf(Net.Actions.QuestAction), Net.V.String(Balance.Validation.MaxStringLength) })

	local D = self.Registry.DataService
	if D then
		D:OnProfileLoaded(function(player, profile)
			if player.Parent == Players and profile then
				self:_onProfileLoaded(player, profile)
			end
		end)
	end
end

return QuestService
