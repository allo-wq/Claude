--[[
	LeaderboardService (group P, Priority 20)
	leaderstats + global leaderboards (SERVER_API LeaderboardService).

	Public API
	  LeaderboardService:Refresh(player)            updates leaderstats Level / Rebirths and the Player
	                                                attributes Level, Rebirths, Title (rebirth title)
	  LeaderboardService:GetTop(kind) -> {{Name, UserId, Value}}   same data the remote returns
	Remote owned: GetLeaderboard(kind) -> { {Name, UserId, Value} } for kind "Level"/"BossKills"/"Rebirths".

	OrderedDataStores "RB_Level", "RB_BossKills", "RB_Rebirths" (key = tostring(UserId)) are written
	when a profile is released and every WRITE_INTERVAL seconds for online players. Top 50 per kind
	is cached for CACHE_TIME seconds; players currently in the server are merged in with their live
	values. When OrderedDataStores are unavailable (Studio without API access, DataService in memory)
	the board falls back to the players in this server.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Progression = require(Config:WaitForChild("Progression"))

local TOP_N = 50
local CACHE_TIME = 60
local WRITE_INTERVAL = 300

local STORE_NAMES = {
	Level = "RB_Level",
	BossKills = "RB_BossKills",
	Rebirths = "RB_Rebirths",
}

local LeaderboardService = {
	Name = "LeaderboardService",
	Priority = 20,
}

local stores: { [string]: OrderedDataStore } = {}
local storesAvailable = false
local cache: { [string]: { At: number, Entries: { any } } } = {}
local refreshing: { [string]: boolean } = {}
local nameCache: { [number]: string } = {}
local lastWritten: { [Player]: { [string]: number } } = {}

function LeaderboardService:Init(registry)
	self.Registry = registry
end

local function valueFor(profile, kind: string): number
	if kind == "Level" then
		return math.floor(profile.Level or 1)
	elseif kind == "Rebirths" then
		return math.floor(profile.Rebirths or 0)
	elseif kind == "BossKills" then
		return math.floor(profile.Counters and profile.Counters.BossKills or 0)
	end
	return 0
end

function LeaderboardService:_profile(player: Player)
	local DataService = self.Registry.DataService
	return DataService and DataService:GetProfile(player)
end

local function ensureStats(player: Player): (IntValue, IntValue)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end
	local level = folder:FindFirstChild("Level")
	if not level or not level:IsA("IntValue") then
		level = Instance.new("IntValue")
		level.Name = "Level"
		level.Parent = folder
	end
	local rebirths = folder:FindFirstChild("Rebirths")
	if not rebirths or not rebirths:IsA("IntValue") then
		rebirths = Instance.new("IntValue")
		rebirths.Name = "Rebirths"
		rebirths.Parent = folder
	end
	return level :: IntValue, rebirths :: IntValue
end

function LeaderboardService:Refresh(player: Player)
	if player.Parent ~= Players then
		return
	end
	local profile = self:_profile(player)
	if not profile then
		return
	end
	local level, rebirths = ensureStats(player)
	level.Value = valueFor(profile, "Level")
	rebirths.Value = valueFor(profile, "Rebirths")
	player:SetAttribute("Level", level.Value)
	player:SetAttribute("Rebirths", rebirths.Value)
	player:SetAttribute("Title", Progression.RebirthTitle(rebirths.Value))
end

------------------------------------------------------------------------------------------
-- OrderedDataStores
------------------------------------------------------------------------------------------

function LeaderboardService:_write(player: Player, profile)
	if not storesAvailable then
		return
	end
	local written = lastWritten[player]
	if not written then
		written = {}
		lastWritten[player] = written
	end
	local key = tostring(player.UserId)
	for kind, store in pairs(stores) do
		local value = valueFor(profile, kind)
		if written[kind] ~= value and (value > 0 or kind == "Level") then
			local ok, err = pcall(function()
				store:SetAsync(key, value)
			end)
			if ok then
				written[kind] = value
			else
				warn(("[LeaderboardService] write %s failed for %s: %s"):format(kind, player.Name, tostring(err)))
			end
		end
	end
	nameCache[player.UserId] = player.DisplayName
end

local function resolveName(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		nameCache[userId] = online.DisplayName
		return online.DisplayName
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	if ok and type(name) == "string" then
		nameCache[userId] = name
		return name
	end
	return "Player " .. tostring(userId)
end

function LeaderboardService:_fetch(kind: string): { any }
	local entries = {}
	local store = stores[kind]
	if storesAvailable and store then
		local ok, pages = pcall(function()
			return store:GetSortedAsync(false, TOP_N)
		end)
		if ok and pages then
			local okPage, page = pcall(function()
				return pages:GetCurrentPage()
			end)
			if okPage and type(page) == "table" then
				for _, row in ipairs(page) do
					local userId = tonumber(row.key)
					if userId then
						table.insert(entries, { Name = resolveName(userId), UserId = userId, Value = row.value })
					end
				end
			end
		else
			warn("[LeaderboardService] GetSortedAsync failed for " .. kind .. ": " .. tostring(pages))
		end
	end
	return entries
end

-- Merges live values of the players in this server into a fetched list, sorts and trims.
function LeaderboardService:_merge(kind: string, fetched: { any }): { any }
	local byUser = {}
	local out = {}
	for _, e in ipairs(fetched) do
		local copy = { Name = e.Name, UserId = e.UserId, Value = e.Value }
		byUser[e.UserId] = copy
		table.insert(out, copy)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = self:_profile(player)
		if profile then
			local value = valueFor(profile, kind)
			local existing = byUser[player.UserId]
			if existing then
				existing.Value = value
				existing.Name = player.DisplayName
			else
				table.insert(out, { Name = player.DisplayName, UserId = player.UserId, Value = value })
			end
		end
	end
	table.sort(out, function(a, b)
		if a.Value == b.Value then
			return a.UserId < b.UserId
		end
		return a.Value > b.Value
	end)
	while #out > TOP_N do
		table.remove(out)
	end
	return out
end

function LeaderboardService:GetTop(kind: string): { any }
	if not STORE_NAMES[kind] then
		return {}
	end
	local entry = cache[kind]
	local now = os.clock()
	if (not entry or now - entry.At >= CACHE_TIME) and not refreshing[kind] then
		refreshing[kind] = true
		local ok, fetched = pcall(self._fetch, self, kind)
		refreshing[kind] = nil
		entry = { At = now, Entries = if ok then fetched else {} }
		cache[kind] = entry
	end
	return self:_merge(kind, if entry then entry.Entries else {})
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function LeaderboardService:Start()
	local DataService = self.Registry.DataService
	local inMemory = DataService ~= nil and DataService.IsInMemory ~= nil and DataService:IsInMemory()
	if not inMemory and not (RunService:IsStudio() and game.PlaceId == 0) then
		local ok = true
		for kind, name in pairs(STORE_NAMES) do
			local sOk, store = pcall(function()
				return DataStoreService:GetOrderedDataStore(name)
			end)
			if sOk and store then
				stores[kind] = store
			else
				ok = false
			end
		end
		storesAvailable = ok
		if not ok then
			warn("[LeaderboardService] OrderedDataStores unavailable; leaderboards show this server only.")
		end
	end

	Net.OnServerInvoke("GetLeaderboard", function(_player, kind)
		return self:GetTop(kind)
	end, { Net.V.OneOf(Net.Actions.GetLeaderboard) })

	if DataService then
		DataService:OnProfileLoaded(function(player, profile)
			self:Refresh(player)
			lastWritten[player] = {}
			nameCache[player.UserId] = player.DisplayName
			if DataService:IsInMemory() then
				storesAvailable = false
			end
			task.spawn(function()
				self:_write(player, profile)
			end)
		end)
		DataService:OnProfileReleasing(function(player, profile)
			self:_write(player, profile)
			lastWritten[player] = nil
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastWritten[player] = nil
	end)

	-- Keep leaderstats current (cheap; covers changes made by any service) and write periodically.
	task.spawn(function()
		local sinceWrite = 0
		while true do
			task.wait(5)
			sinceWrite += 5
			for _, player in ipairs(Players:GetPlayers()) do
				self:Refresh(player)
			end
			if sinceWrite >= WRITE_INTERVAL then
				sinceWrite = 0
				for _, player in ipairs(Players:GetPlayers()) do
					local profile = self:_profile(player)
					if profile then
						self:_write(player, profile)
					end
				end
			end
		end
	end)
end

return LeaderboardService
