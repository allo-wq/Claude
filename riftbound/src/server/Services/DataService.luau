--[[
	DataService (group P, Priority 1)
	Player profiles (ARCHITECTURE §5 + SERVER_API DataService).

	Public API
	  DataService:GetProfile(player) -> profile?
	  DataService:WaitForProfile(player, timeout?) -> profile?
	  DataService:OnProfileLoaded(callback(player, profile)) -> {Disconnect}   also runs for loaded players
	  DataService:OnProfileReleasing(callback(player, profile)) -> {Disconnect} before the final save on leave
	  DataService:MarkDirty(player)
	  DataService:Sync(player, key)          StateSync(key, payload) for every §5 key except "Cooldowns"
	  DataService:SyncAll(player)
	  DataService:IsInMemory() -> boolean    true when DataStores are unavailable (Studio without API access)
	  DataService:GetLoadedPlayers() -> {Player}
	Remotes owned: GetSnapshot (RemoteFunction), SettingsAction.

	Persistence
	  DataStore "RB_Profiles_v1", key "player_<UserId>", record {Data = profile, Lock = {JobId, Time}?, SavedAt}.
	  Loading takes the session lock with UpdateAsync; a lock held by another live server is waited on
	  (LOCK_WAIT seconds) and then taken over (the other server refuses to save once its lock is gone).
	  Autosave every Balance.Autosave.Interval (also refreshes the lock), save + release on leave and in
	  BindToClose, retries with exponential backoff. Records are sanitised before saving (number keys in
	  dictionaries become strings; PvPKillLog keys are turned back into numbers on load).
	  If DataStores cannot be reached in Studio, it logs once and keeps profiles in memory. In a live
	  server a profile that failed to load after every retry is used for the session but never saved,
	  so the stored data is not overwritten.
	Schema: Progression.DefaultProfile reconciled on load, plus the extra fields ShopPurchases,
	QuestCooldowns, TransformCooldownUntil, PvPKillLog. Version migrations run up to
	Progression.ProfileVersion. Transformations.Active is cleared on load (transformations do not persist).
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Balance = require(Config:WaitForChild("Balance"))
local Progression = require(Config:WaitForChild("Progression"))
local Items = require(Config:WaitForChild("Items"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Quests = require(Config:WaitForChild("Quests"))
local Feedback = require(script.Parent.Parent:WaitForChild("Modules"):WaitForChild("Progression"):WaitForChild("Feedback"))

local STORE_NAME = "RB_Profiles_v1"
local KEY_PREFIX = "player_"
local LOCK_WAIT = 30 -- seconds to wait for another server's lock before taking it over
local LOCK_RETRY = 5
local MAX_RETRIES = 5
local RELEASE_CALLBACK_TIMEOUT = 5
local CLOSE_TIMEOUT = 25
-- Lock owner id: the server JobId (empty in Studio, so a GUID is used there instead).
local SESSION_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)

local EXTRA_DEFAULTS = {
	ShopPurchases = {},
	QuestCooldowns = {},
	TransformCooldownUntil = 0,
	PvPKillLog = {},
}

local DataService = {
	Name = "DataService",
	Priority = 1,
}

local profiles: { [Player]: any } = {}
local noSave: { [Player]: boolean } = {}
local releasing: { [Player]: boolean } = {}
local releasingUsers: { [number]: boolean } = {} -- UserIds whose final save is still running
local dirty: { [Player]: boolean } = {}
local playTick: { [Player]: number } = {}
local loadedCallbacks = {}
local releasingCallbacks = {}

local memoryProfiles: { [number]: any } = {} -- in-memory mode: profiles kept across rejoins this session
local store: DataStore? = nil
local inMemory = false
local memoryLogged = false
local closing = false

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

local function useMemory(reason: string)
	inMemory = true
	if not memoryLogged then
		memoryLogged = true
		warn("[DataService] DataStores unavailable (" .. reason .. "); profiles are kept in memory for this session.")
	end
end

local function keyFor(player: Player): string
	return KEY_PREFIX .. tostring(player.UserId)
end

local function isArray(t): boolean
	local n = #t
	local count = 0
	for k in pairs(t) do
		if type(k) ~= "number" or k < 1 or k > n or k ~= math.floor(k) then
			return false
		end
		count += 1
	end
	return count == n
end

-- Deep copy limited to DataStore-safe values.
local function sanitize(value: any, depth: number): any
	local t = type(value)
	if t == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			return 0
		end
		return value
	elseif t == "string" or t == "boolean" then
		return value
	elseif t == "table" then
		if depth > 20 then
			return nil
		end
		local out = {}
		if isArray(value) then
			for i, v in ipairs(value) do
				local s = sanitize(v, depth + 1)
				out[i] = if s == nil then "" else s
			end
		else
			for k, v in pairs(value) do
				local key = k
				if type(k) == "number" then
					key = tostring(k)
				end
				if type(key) == "string" then
					local s = sanitize(v, depth + 1)
					if s ~= nil then
						out[key] = s
					end
				end
			end
		end
		return out
	end
	return nil
end

local function serialize(profile)
	local data = sanitize(profile, 0)
	if type(data) == "table" and type(data.Transformations) == "table" then
		data.Transformations.Active = ""
	end
	return data
end

local function waitForBudget(requestType: Enum.DataStoreRequestType)
	local deadline = os.clock() + 10
	while os.clock() < deadline do
		local ok, budget = pcall(function()
			return DataStoreService:GetRequestBudgetForRequestType(requestType)
		end)
		if not ok or budget > 0 then
			return
		end
		task.wait(1)
	end
end

local function newInventoryEntry(id: string, rarity: string?)
	local def = Items.Get(id)
	if not def then
		return nil
	end
	local r = rarity
	if not r or not Items.IsAllowedRarity(def, r) then
		r = def.Rarities[1]
	end
	return { Id = id, Rarity = r, Upgrade = 0, Locked = false }
end

local function applyNewPlayer(profile)
	local np = Progression.NewPlayer
	for _, item in ipairs(np.Items or {}) do
		local entry = newInventoryEntry(item.Id, item.Rarity)
		if entry then
			local uid = Util.NewUid()
			profile.Inventory[uid] = entry
			if item.Equip then
				local def = Items.Get(item.Id)
				if def and profile.Equipped[def.Slot] ~= nil then
					profile.Equipped[def.Slot] = uid
				end
			end
		end
	end
	for abilityId, rank in pairs(np.Abilities or {}) do
		local def = Abilities.Get(abilityId)
		if def then
			profile.Abilities[abilityId] = { Unlocked = true, Rank = math.clamp(rank, 1, def.MaxRank or 5) }
		end
	end
	if np.Hotbar then
		for i = 1, 4 do
			local id = np.Hotbar[i]
			profile.Hotbar[i] = if type(id) == "string" and profile.Abilities[id] then id else ""
		end
	end
	if np.Quest and Quests.Get(np.Quest) then
		profile.Quests.Active[np.Quest] = 0
		if np.TrackQuest then
			profile.Quests.Tracked = np.Quest
		end
	end
	profile.Shards = (profile.Shards or 0) + (np.Shards or 0)
	for matId, n in pairs(np.Materials or {}) do
		if Items.GetMaterial(matId) then
			profile.Materials[matId] = (profile.Materials[matId] or 0) + n
		end
	end
end

local function migrate(profile)
	local version = tonumber(profile.Version) or 1
	-- Version 1 is the first schema; future migrations step version by version here.
	if version < Progression.ProfileVersion then
		version = Progression.ProfileVersion
	end
	profile.Version = version
end

local function reconcile(profile)
	migrate(profile)
	Util.Reconcile(profile, Progression.DefaultProfile)
	Util.Reconcile(profile, EXTRA_DEFAULTS)
	-- Hotbar must be exactly 4 strings.
	local hotbar = {}
	for i = 1, 4 do
		local v = profile.Hotbar[i]
		hotbar[i] = if type(v) == "string" then v else ""
	end
	profile.Hotbar = hotbar
	-- PvPKillLog keys are user ids (numbers); they were stored as strings.
	local log = {}
	for k, v in pairs(profile.PvPKillLog) do
		local n = tonumber(k)
		if n and type(v) == "number" then
			log[n] = v
		end
	end
	profile.PvPKillLog = log
	-- Drop inventory entries whose item no longer exists; fix equipped references.
	for uid, entry in pairs(profile.Inventory) do
		if type(entry) ~= "table" or not Items.Get(entry.Id) then
			profile.Inventory[uid] = nil
		else
			entry.Upgrade = tonumber(entry.Upgrade) or 0
			entry.Locked = entry.Locked == true
			if type(entry.Rarity) ~= "string" then
				entry.Rarity = Items.Get(entry.Id).Rarities[1]
			end
		end
	end
	for slot, uid in pairs(profile.Equipped) do
		if uid ~= "" and not profile.Inventory[uid] then
			profile.Equipped[slot] = ""
		end
	end
	profile.Transformations.Active = ""
	profile.Level = math.clamp(math.floor(tonumber(profile.Level) or 1), 1, Progression.LevelCap)
	return profile
end

------------------------------------------------------------------------------------------
-- DataStore operations
------------------------------------------------------------------------------------------

-- Returns (ok, record?) where record is nil for a brand new player. Takes the session lock.
local function loadRecord(player: Player): (boolean, any)
	if inMemory or not store then
		return true, nil
	end
	local ds = store :: DataStore
	local key = keyFor(player)
	local jobId = SESSION_ID
	local started = os.clock()
	local failures = 0
	while player.Parent == Players do
		local lockedByOther = false
		waitForBudget(Enum.DataStoreRequestType.UpdateAsync)
		local ok, result = pcall(function()
			return ds:UpdateAsync(key, function(old)
				if type(old) == "table" and type(old.Lock) == "table" and old.Lock.JobId ~= jobId then
					if os.clock() - started < LOCK_WAIT then
						lockedByOther = true
						return nil
					end
				end
				local record = if type(old) == "table" then old else { Data = nil }
				record.Lock = { JobId = jobId, Time = os.time() }
				return record
			end)
		end)
		if ok then
			if lockedByOther then
				task.wait(LOCK_RETRY)
			else
				return true, result
			end
		else
			failures += 1
			if RunService:IsStudio() then
				useMemory(tostring(result))
				return true, nil
			end
			warn(("[DataService] load failed for %s (attempt %d): %s"):format(player.Name, failures, tostring(result)))
			if failures >= MAX_RETRIES then
				return false, nil
			end
			task.wait(2 ^ failures)
		end
	end
	return false, nil
end

-- Saves the profile; release = true removes the session lock. Returns success.
local function saveRecord(player: Player, profile, release: boolean): boolean
	if inMemory or not store or noSave[player] then
		return true
	end
	local ds = store :: DataStore
	local key = keyFor(player)
	local jobId = SESSION_ID
	local data = serialize(profile)
	for attempt = 1, MAX_RETRIES do
		local lostLock = false
		waitForBudget(Enum.DataStoreRequestType.UpdateAsync)
		local ok, err = pcall(function()
			ds:UpdateAsync(key, function(old)
				if type(old) == "table" and type(old.Lock) == "table" and old.Lock.JobId ~= jobId then
					lostLock = true
					return nil
				end
				return {
					Data = data,
					Lock = if release then nil else { JobId = jobId, Time = os.time() },
					SavedAt = os.time(),
				}
			end)
		end)
		if ok then
			if lostLock then
				warn(("[DataService] %s's session was taken by another server; this server stops saving it."):format(player.Name))
				noSave[player] = true
				return false
			end
			dirty[player] = nil
			return true
		end
		warn(("[DataService] save failed for %s (attempt %d): %s"):format(player.Name, attempt, tostring(err)))
		if attempt < MAX_RETRIES then
			task.wait(if closing then 1 else 2 ^ attempt)
		end
	end
	return false
end

------------------------------------------------------------------------------------------
-- Sync payloads (ARCHITECTURE §5)
------------------------------------------------------------------------------------------

function DataService:_combat(player: Player, profile)
	local stats = self.Registry and self.Registry.StatsService
	if stats then
		local ok, result = pcall(stats.GetCombatStats, stats, player)
		if ok and result then
			return result
		end
	end
	return Formulas.CombatStatsFromProfile(profile)
end

function DataService:_payload(player: Player, profile, key: string): (boolean, any)
	if key == "Level" then
		return true, { Level = profile.Level, XP = profile.XP, XPToNext = Formulas.XPToNext(profile.Level) }
	elseif key == "Currency" then
		return true, { Shards = profile.Shards, Cores = profile.Cores }
	elseif key == "Stats" then
		return true, { Stats = profile.Stats, StatPoints = profile.StatPoints, Combat = self:_combat(player, profile) }
	elseif key == "Skills" then
		return true, { Skills = profile.Skills, SkillPoints = profile.SkillPoints }
	elseif key == "Abilities" then
		return true, { Abilities = profile.Abilities, Hotbar = profile.Hotbar }
	elseif key == "Inventory" then
		return true, { Inventory = profile.Inventory, Equipped = profile.Equipped }
	elseif key == "Materials" then
		return true, profile.Materials
	elseif key == "Quests" then
		return true, profile.Quests
	elseif key == "Transformations" then
		return true, profile.Transformations
	elseif key == "Rebirths" then
		return true, profile.Rebirths
	elseif key == "Counters" then
		return true, profile.Counters
	elseif key == "Settings" then
		return true, profile.Settings
	elseif key == "Discovered" then
		return true, profile.Discovered
	end
	return false, nil
end

------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------

function DataService:Init(registry)
	self.Registry = registry
end

function DataService:GetProfile(player: Player)
	return profiles[player]
end

function DataService:WaitForProfile(player: Player, timeout: number?)
	local deadline = os.clock() + (timeout or 15)
	while true do
		local profile = profiles[player]
		if profile then
			return profile
		end
		if player.Parent ~= Players or os.clock() >= deadline then
			return nil
		end
		task.wait(0.1)
	end
end

local function makeConnection(list, callback)
	table.insert(list, callback)
	return {
		Disconnect = function()
			local i = table.find(list, callback)
			if i then
				table.remove(list, i)
			end
		end,
	}
end

function DataService:OnProfileLoaded(callback)
	local conn = makeConnection(loadedCallbacks, callback)
	for player, profile in pairs(profiles) do
		if not releasing[player] then
			task.spawn(function()
				local ok, err = pcall(callback, player, profile)
				if not ok then
					warn("[DataService] OnProfileLoaded callback error: " .. tostring(err))
				end
			end)
		end
	end
	return conn
end

function DataService:OnProfileReleasing(callback)
	return makeConnection(releasingCallbacks, callback)
end

function DataService:MarkDirty(player: Player)
	if profiles[player] then
		dirty[player] = true
	end
end

function DataService:Sync(player: Player, key: string)
	local profile = profiles[player]
	if not profile or player.Parent ~= Players then
		return
	end
	local ok, payload = self:_payload(player, profile, key)
	if ok then
		Net.FireClient(player, "StateSync", key, payload)
	end
end

function DataService:SyncAll(player: Player)
	for _, key in ipairs(Net.StateKeys) do
		if key ~= "Cooldowns" then
			self:Sync(player, key)
		end
	end
end

function DataService:IsInMemory(): boolean
	return inMemory
end

function DataService:GetLoadedPlayers()
	local out = {}
	for player in pairs(profiles) do
		if player.Parent == Players and not releasing[player] then
			table.insert(out, player)
		end
	end
	return out
end

------------------------------------------------------------------------------------------
-- Session lifecycle
------------------------------------------------------------------------------------------

local function addPlayTime(player: Player, profile)
	local last = playTick[player]
	if not last then
		return
	end
	local now = os.clock()
	local elapsed = math.floor(now - last)
	if elapsed > 0 then
		profile.Counters.PlayTime = (profile.Counters.PlayTime or 0) + elapsed
		playTick[player] = last + elapsed
		dirty[player] = true
	end
end

function DataService:_load(player: Player)
	-- A quick rejoin into the same server must not read the record before our own final save lands.
	local waitUntil = os.clock() + CLOSE_TIMEOUT
	while releasingUsers[player.UserId] and os.clock() < waitUntil and player.Parent == Players do
		task.wait(0.25)
	end
	local ok, record = loadRecord(player)
	if inMemory and record == nil and memoryProfiles[player.UserId] then
		record = { Data = memoryProfiles[player.UserId] }
		memoryProfiles[player.UserId] = nil
	end
	local profile
	if type(record) == "table" and type(record.Data) == "table" then
		profile = reconcile(record.Data)
	else
		profile = Progression.NewProfile()
		Util.Reconcile(profile, EXTRA_DEFAULTS)
		applyNewPlayer(profile)
		dirty[player] = true
	end
	if not ok then
		noSave[player] = true
	end

	if player.Parent ~= Players then
		-- Left while loading: give the lock back without running gameplay hooks.
		if ok and not inMemory then
			saveRecord(player, profile, true)
		end
		noSave[player] = nil
		dirty[player] = nil
		return
	end

	profiles[player] = profile
	playTick[player] = os.clock()
	player:SetAttribute("ProfileLoaded", true)

	for _, callback in ipairs(table.clone(loadedCallbacks)) do
		task.spawn(function()
			local cok, err = pcall(callback, player, profile)
			if not cok then
				warn("[DataService] OnProfileLoaded callback error: " .. tostring(err))
			end
		end)
	end
	task.defer(function()
		self:SyncAll(player)
	end)
	if not ok then
		Feedback.Notify(player, "Your saved data could not be loaded. Progress this session will not be saved - please rejoin later.", "Warning", nil, 10)
	end
end

function DataService:_release(player: Player)
	local profile = profiles[player]
	if not profile or releasing[player] then
		return
	end
	releasing[player] = true
	releasingUsers[player.UserId] = true
	addPlayTime(player, profile)

	-- Releasing callbacks (bounded wait so a slow handler cannot block the save).
	local pending = #releasingCallbacks
	for _, callback in ipairs(table.clone(releasingCallbacks)) do
		task.spawn(function()
			local cok, err = pcall(callback, player, profile)
			if not cok then
				warn("[DataService] OnProfileReleasing callback error: " .. tostring(err))
			end
			pending -= 1
		end)
	end
	local deadline = os.clock() + RELEASE_CALLBACK_TIMEOUT
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end

	saveRecord(player, profile, true)
	if inMemory then
		memoryProfiles[player.UserId] = serialize(profile)
	end
	profiles[player] = nil
	releasing[player] = nil
	releasingUsers[player.UserId] = nil
	noSave[player] = nil
	dirty[player] = nil
	playTick[player] = nil
end

local function onSettings(player: Player, settings)
	local profile = profiles[player]
	if not profile then
		return
	end
	local changed = false
	for key, value in pairs(settings) do
		local rule = type(key) == "string" and Balance.Settings[key]
		if rule then
			local valid = false
			if rule.Type == "number" then
				valid = Net.isFiniteNumber(value, rule.Min, rule.Max)
			elseif rule.Type == "boolean" then
				valid = type(value) == "boolean"
			elseif rule.Type == "string" then
				valid = Net.isString(value, 32) and (rule.Options == nil or table.find(rule.Options, value) ~= nil)
			end
			if valid and profile.Settings[key] ~= value then
				profile.Settings[key] = value
				changed = true
			end
		end
	end
	if changed then
		dirty[player] = true
		DataService:Sync(player, "Settings")
	end
end

function DataService:_snapshot(player: Player)
	local profile = self:WaitForProfile(player, 15)
	if not profile then
		return nil
	end
	local copy = Util.DeepCopy(profile)
	copy.PvPKillLog = nil -- number-keyed dictionary; not needed by the client
	local snapshot = {
		Profile = copy,
		Combat = self:_combat(player, profile),
		ServerTime = workspace:GetServerTimeNow(),
	}
	local events = self.Registry.EventService
	if events and events.GetActiveInfo then
		local ok, info = pcall(events.GetActiveInfo, events)
		if ok and type(info) == "table" then
			snapshot.ActiveEvent = info
		end
	end
	local bosses = self.Registry.BossService
	if bosses and bosses.GetActiveBossState then
		local ok, state = pcall(bosses.GetActiveBossState, bosses, player)
		if ok and type(state) == "table" then
			snapshot.ActiveBoss = state
		end
	end
	return snapshot
end

function DataService:Start()
	if RunService:IsStudio() and game.PlaceId == 0 then
		useMemory("unpublished place")
	else
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE_NAME)
		end)
		if ok and result then
			store = result
		else
			useMemory(tostring(result))
		end
	end

	Net.OnServerInvoke("GetSnapshot", function(player)
		return self:_snapshot(player)
	end, {})

	Net.OnServer("SettingsAction", onSettings, { Net.V.Table(16) })

	Players.PlayerAdded:Connect(function(player)
		self:_load(player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(function()
			self:_load(player)
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		if profiles[player] then
			self:_release(player)
		end
	end)

	game:BindToClose(function()
		closing = true
		local pending = 0
		for player in pairs(profiles) do
			if not releasing[player] then
				pending += 1
				task.spawn(function()
					self:_release(player)
					pending -= 1
				end)
			end
		end
		local deadline = os.clock() + CLOSE_TIMEOUT
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
		-- Let releases started by PlayerRemoving finish too.
		while next(releasing) ~= nil and os.clock() < deadline do
			task.wait(0.2)
		end
	end)

	-- Autosave: every profile once per interval (also refreshes the session lock).
	task.spawn(function()
		while true do
			task.wait(Balance.Autosave.Interval)
			if closing then
				break
			end
			for _, player in ipairs(self:GetLoadedPlayers()) do
				local profile = profiles[player]
				if profile and not releasing[player] then
					addPlayTime(player, profile)
					saveRecord(player, profile, false)
				end
			end
		end
	end)

	-- PlayTime counter.
	task.spawn(function()
		while true do
			task.wait(Balance.Autosave.PlayTimeTick)
			for _, player in ipairs(self:GetLoadedPlayers()) do
				local profile = profiles[player]
				if profile then
					addPlayTime(player, profile)
					self:Sync(player, "Counters")
				end
			end
		end
	end)
end

return DataService
