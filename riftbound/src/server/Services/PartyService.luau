--[[
	PartyService (group P, Priority 20)
	Small parties of up to Balance.Party.MaxSize players (SERVER_API PartyService).

	Public API
	  PartyService:AreAllies(a, b) -> boolean              same party; a == b is true
	  PartyService:GetParty(player) -> {Player}            always includes player (solo = {player})
	  PartyService:GetMembersNear(player, position, radius) -> {Player}   party members (incl. player)
	                                                       whose character root is within radius
	  PartyService:GetLeader(player) -> Player
	Signal: PartyService.Changed(players)                  fired with the affected players
	Remotes owned: PartyAction (C->S: "Invite"/"Accept"/"Decline"/"Leave"/"Kick", target Player?),
	               PartyState (S->C: {Members = {Player}, Leader = Player, Invites = {Player}}).
	Invites (target -> inviter) expire after Balance.Party.InviteTimeout. Only the leader invites
	and kicks; when the leader leaves, the longest-standing member becomes leader; a party of one
	dissolves. Player attribute "PartyLeader" = leader UserId (0 when solo) for client ally markers.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Balance = require(Config:WaitForChild("Balance"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Signal = require(Modules:WaitForChild("Gameplay"):WaitForChild("Signal"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local PartyService = {
	Name = "PartyService",
	Priority = 20,
}

PartyService.Changed = Signal.new()

type Party = { Leader: Player, Members: { Player } }

local partyOf: { [Player]: Party } = {}
-- invites[target][inviter] = os.clock() expiry
local invites: { [Player]: { [Player]: number } } = {}

function PartyService:Init(registry)
	self.Registry = registry
end

------------------------------------------------------------------------------------------
-- Queries
------------------------------------------------------------------------------------------

function PartyService:AreAllies(a: Player?, b: Player?): boolean
	if a == nil or b == nil then
		return false
	end
	if a == b then
		return true
	end
	local pa = partyOf[a]
	return pa ~= nil and pa == partyOf[b]
end

function PartyService:GetParty(player: Player): { Player }
	local party = partyOf[player]
	if not party then
		return { player }
	end
	return table.clone(party.Members)
end

function PartyService:GetLeader(player: Player): Player
	local party = partyOf[player]
	return if party then party.Leader else player
end

function PartyService:GetMembersNear(player: Player, position: Vector3, radius: number): { Player }
	local out = {}
	for _, member in ipairs(self:GetParty(player)) do
		local char = member.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and (root.Position - position).Magnitude <= radius then
			table.insert(out, member)
		end
	end
	return out
end

------------------------------------------------------------------------------------------
-- State replication
------------------------------------------------------------------------------------------

local function pendingInvites(player: Player): { Player }
	local out = {}
	local list = invites[player]
	if list then
		local now = os.clock()
		for inviter, expires in pairs(list) do
			if expires > now and inviter.Parent == Players then
				table.insert(out, inviter)
			end
		end
	end
	return out
end

function PartyService:_send(player: Player)
	if player.Parent ~= Players then
		return
	end
	local party = partyOf[player]
	local payload = {
		Members = if party then table.clone(party.Members) else { player },
		Leader = if party then party.Leader else player,
		Invites = pendingInvites(player),
	}
	player:SetAttribute("PartyLeader", if party then party.Leader.UserId else 0)
	Net.FireClient(player, "PartyState", payload)
end

function PartyService:_sendMany(list: { Player })
	for _, p in ipairs(list) do
		self:_send(p)
	end
	self.Changed:Fire(list)
end

------------------------------------------------------------------------------------------
-- Mutations
------------------------------------------------------------------------------------------

local function clearInvitesFrom(inviter: Player): { Player }
	local touched = {}
	for target, list in pairs(invites) do
		if list[inviter] then
			list[inviter] = nil
			table.insert(touched, target)
		end
	end
	return touched
end

function PartyService:_removeMember(player: Player): { Player }
	local party = partyOf[player]
	if not party then
		return { player }
	end
	partyOf[player] = nil
	local idx = table.find(party.Members, player)
	if idx then
		table.remove(party.Members, idx)
	end
	local affected = { player }
	for _, m in ipairs(party.Members) do
		table.insert(affected, m)
	end
	if #party.Members <= 1 then
		-- Dissolve.
		for _, m in ipairs(party.Members) do
			partyOf[m] = nil
		end
		table.clear(party.Members)
	elseif party.Leader == player then
		party.Leader = party.Members[1]
		Feedback.Notify(party.Leader, "You are now the party leader.", "Info")
	end
	return affected
end

function PartyService:_invite(player: Player, target: Player?)
	if not target or target == player or target.Parent ~= Players then
		return
	end
	local party = partyOf[player]
	if party and party.Leader ~= player then
		Feedback.Notify(player, "Only the party leader can invite.", "Warning")
		return
	end
	if party and #party.Members >= Balance.Party.MaxSize then
		Feedback.Notify(player, "Your party is full.", "Warning")
		return
	end
	if partyOf[target] then
		if party and partyOf[target] == party then
			return
		end
		Feedback.Notify(player, target.DisplayName .. " is already in a party.", "Warning")
		return
	end
	local list = invites[target]
	if not list then
		list = {}
		invites[target] = list
	end
	local now = os.clock()
	if list[player] and list[player] > now then
		Feedback.Notify(player, "Invite already sent.", "Info")
		return
	end
	local timeout = Balance.Party.InviteTimeout
	local expires = now + timeout
	list[player] = expires
	Feedback.Notify(player, "Party invite sent to " .. target.DisplayName .. ".", "Info")
	Feedback.Notify(target, player.DisplayName .. " invited you to a party.", "Info", nil, timeout)
	self:_send(target)
	task.delay(timeout + 0.1, function()
		local l = invites[target]
		if l and l[player] == expires then
			l[player] = nil
			self:_send(target)
		end
	end)
end

function PartyService:_accept(player: Player, inviter: Player?)
	if not inviter or inviter.Parent ~= Players then
		return
	end
	local list = invites[player]
	local expires = list and list[inviter]
	if not list or not expires or expires <= os.clock() then
		Feedback.Notify(player, "That invite has expired.", "Warning")
		if list then
			list[inviter] = nil
		end
		self:_send(player)
		return
	end
	list[inviter] = nil
	if partyOf[player] then
		Feedback.Notify(player, "Leave your current party first.", "Warning")
		self:_send(player)
		return
	end
	local party = partyOf[inviter]
	if party and party.Leader ~= inviter then
		Feedback.Notify(player, "That invite is no longer valid.", "Warning")
		self:_send(player)
		return
	end
	if not party then
		party = { Leader = inviter, Members = { inviter } }
		partyOf[inviter] = party
	end
	if #party.Members >= Balance.Party.MaxSize then
		Feedback.Notify(player, "That party is full.", "Warning")
		self:_send(player)
		return
	end
	table.insert(party.Members, player)
	partyOf[player] = party
	-- Joining a party cancels other pending invites to this player.
	invites[player] = nil
	for _, m in ipairs(party.Members) do
		if m ~= player then
			Feedback.Notify(m, player.DisplayName .. " joined the party.", "Success")
		end
	end
	Feedback.Notify(player, "You joined " .. inviter.DisplayName .. "'s party.", "Success")
	self:_sendMany(table.clone(party.Members))
end

function PartyService:_decline(player: Player, inviter: Player?)
	local list = invites[player]
	if not list then
		return
	end
	if inviter then
		if list[inviter] then
			list[inviter] = nil
			if inviter.Parent == Players then
				Feedback.Notify(inviter, player.DisplayName .. " declined your party invite.", "Info")
			end
		end
	else
		table.clear(list)
	end
	self:_send(player)
end

function PartyService:_leave(player: Player)
	if not partyOf[player] then
		return
	end
	local affected = self:_removeMember(player)
	for _, m in ipairs(affected) do
		if m ~= player then
			Feedback.Notify(m, player.DisplayName .. " left the party.", "Info")
		end
	end
	Feedback.Notify(player, "You left the party.", "Info")
	self:_sendMany(affected)
end

function PartyService:_kick(player: Player, target: Player?)
	local party = partyOf[player]
	if not party or not target or target == player then
		return
	end
	if party.Leader ~= player then
		Feedback.Notify(player, "Only the party leader can kick.", "Warning")
		return
	end
	if partyOf[target] ~= party then
		return
	end
	local affected = self:_removeMember(target)
	Feedback.Notify(target, "You were removed from the party.", "Warning")
	for _, m in ipairs(affected) do
		if m ~= target then
			Feedback.Notify(m, target.DisplayName .. " was removed from the party.", "Info")
		end
	end
	self:_sendMany(affected)
end

function PartyService:_onAction(player: Player, action: string, target: Player?)
	if action == "Invite" then
		self:_invite(player, target)
	elseif action == "Accept" then
		self:_accept(player, target)
	elseif action == "Decline" then
		self:_decline(player, target)
	elseif action == "Leave" then
		self:_leave(player)
	elseif action == "Kick" then
		self:_kick(player, target)
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function PartyService:Start()
	Net.OnServer("PartyAction", function(player, action, target)
		self:_onAction(player, action, target)
	end, { Net.V.OneOf(Net.Actions.PartyAction), Net.V.Optional(Net.V.Player()) })

	local DataService = self.Registry.DataService
	if DataService then
		DataService:OnProfileLoaded(function(player)
			self:_send(player)
		end)
	else
		Players.PlayerAdded:Connect(function(player)
			self:_send(player)
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		invites[player] = nil
		local touched = clearInvitesFrom(player)
		local affected = {}
		if partyOf[player] then
			affected = self:_removeMember(player)
			for _, m in ipairs(affected) do
				if m ~= player then
					Feedback.Notify(m, player.DisplayName .. " left the party.", "Info")
				end
			end
		end
		for _, t in ipairs(touched) do
			if not table.find(affected, t) then
				table.insert(affected, t)
			end
		end
		local idx = table.find(affected, player)
		if idx then
			table.remove(affected, idx)
		end
		if #affected > 0 then
			self:_sendMany(affected)
		end
	end)
end

return PartyService
