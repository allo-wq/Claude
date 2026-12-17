--[[
	TradeService (group P, Priority 30)
	Player-to-player trading over TradeAction / TradeState (ARCHITECTURE §3) with the
	Balance.Economy rules (TradeTax, TradeMinLevel, TradeMaxItems, TradeRange,
	TradeConfirmDelay, TradeRequestTimeout).

	TradeAction(action, data):
	  "Request" data = Player       ask a nearby player (both >= TradeMinLevel, within TradeRange)
	  "Accept"  data = Player       accept that player's pending request -> Stage "Open"
	  "Decline" data = Player?      decline one request (nil = all pending requests)
	  "AddItem" / "RemoveItem" data = uid   (owned, not equipped, not locked, <= TradeMaxItems)
	  "SetShards" data = integer >= 0       (<= current shards)
	  "Ready"   data = boolean?     (nil/true = ready, false = unready). Both ready -> Stage
	                                "Confirm"; Confirm is accepted only TradeConfirmDelay seconds later.
	  "Confirm"                     both confirmed -> atomic swap
	  "Cancel"                      closes the trade (or withdraws/declines requests)
	Any offer change resets both Ready/Confirm flags and returns to Stage "Open".

	TradeState payload (per player): {Partner, MyOffer = {Items = {uid}, Shards},
	  TheirOffer = {Items = {{Uid, Id, Rarity, Upgrade}}, Shards}, MyReady, TheirReady, Stage,
	  MyConfirmed, TheirConfirmed, ConfirmAt (server time when Confirm unlocks, 0 otherwise),
	  Tax (fraction)} — the §3 fields plus additive extras for the UI.

	Swap: re-validates both sides (still in game, levels, range, every uid still owned / unequipped /
	unlocked, shard balances, inventory space after the swap) and then moves everything in one
	non-yielding block. Shards sent are taxed by TradeTax (the tax is removed from the economy).
	Items arrive with fresh uids and Locked = false.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Items = require(Config:WaitForChild("Items"))
local Balance = require(Config:WaitForChild("Balance"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local TradeService = {
	Name = "TradeService",
	Priority = 30,
}

local Econ = Balance.Economy

-- requests[target][requester] = expiry (os.clock)
local requests: { [Player]: { [Player]: number } } = {}
-- sessions[player] = shared session table
local sessions: { [Player]: any } = {}

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function TradeService:_profile(player: Player)
	local D = self.Registry and self.Registry.DataService
	return D and D:GetProfile(player)
end

function TradeService:_level(player: Player, profile): number
	local P = self.Registry.ProgressionService
	if P then
		local lvl = P:GetLevel(player)
		if type(lvl) == "number" then
			return lvl
		end
	end
	return (profile and profile.Level) or 1
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function sound(player: Player, name: string)
	local root = rootOf(player)
	if root then
		Feedback.PlaySound(name, root)
	end
end

local function warnPlayer(player: Player, text: string)
	Feedback.Notify(player, text, "Warning")
	sound(player, "Error")
end

local function inRange(a: Player, b: Player, slack: number?): boolean
	local ra, rb = rootOf(a), rootOf(b)
	if not ra or not rb then
		return false
	end
	return (ra.Position - rb.Position).Magnitude <= Econ.TradeRange * (slack or 1)
end

local function isEquipped(profile, uid: string): boolean
	for _, v in pairs(profile.Equipped) do
		if v == uid then
			return true
		end
	end
	return false
end

local function idleState()
	return {
		Partner = nil,
		MyOffer = { Items = {}, Shards = 0 },
		TheirOffer = { Items = {}, Shards = 0 },
		MyReady = false,
		TheirReady = false,
		MyConfirmed = false,
		TheirConfirmed = false,
		Stage = "Idle",
		ConfirmAt = 0,
		Tax = Econ.TradeTax,
	}
end

-- Basic eligibility of a pair (both directions). Returns error text or nil.
function TradeService:_pairError(a: Player, b: Player): string?
	if a == b then
		return "You can't trade with yourself."
	end
	if b.Parent ~= Players or a.Parent ~= Players then
		return "That player has left."
	end
	local pa, pb = self:_profile(a), self:_profile(b)
	if not pa or not pb then
		return "Trading is unavailable right now."
	end
	if self:_level(a, pa) < Econ.TradeMinLevel then
		return string.format("You must be level %d to trade.", Econ.TradeMinLevel)
	end
	if self:_level(b, pb) < Econ.TradeMinLevel then
		return string.format("%s must be level %d to trade.", b.DisplayName, Econ.TradeMinLevel)
	end
	if not Net.IsAlive(a) or not Net.IsAlive(b) then
		return "Both players must be alive to trade."
	end
	if not inRange(a, b) then
		return string.format("%s is too far away (max %d studs).", b.DisplayName, Econ.TradeRange)
	end
	return nil
end

------------------------------------------------------------------------------------------
-- State broadcast
------------------------------------------------------------------------------------------

function TradeService:_stateFor(session, player: Player)
	local other = if session.A == player then session.B else session.A
	local mine = session.Offers[player]
	local theirs = session.Offers[other]
	local otherProfile = self:_profile(other)
	local theirItems = {}
	for _, uid in ipairs(theirs.Items) do
		local entry = otherProfile and otherProfile.Inventory[uid]
		if entry then
			table.insert(theirItems, { Uid = uid, Id = entry.Id, Rarity = entry.Rarity, Upgrade = entry.Upgrade or 0 })
		end
	end
	return {
		Partner = other,
		MyOffer = { Items = table.clone(mine.Items), Shards = mine.Shards },
		TheirOffer = { Items = theirItems, Shards = theirs.Shards },
		MyReady = session.Ready[player] == true,
		TheirReady = session.Ready[other] == true,
		MyConfirmed = session.Confirmed[player] == true,
		TheirConfirmed = session.Confirmed[other] == true,
		Stage = session.Stage,
		ConfirmAt = if session.Stage == "Confirm" then session.ConfirmAtServer else 0,
		Tax = Econ.TradeTax,
	}
end

function TradeService:_broadcast(session)
	Net.FireClient(session.A, "TradeState", self:_stateFor(session, session.A))
	Net.FireClient(session.B, "TradeState", self:_stateFor(session, session.B))
end

function TradeService:_sendIdle(player: Player)
	Net.FireClient(player, "TradeState", idleState())
end

function TradeService:_sendRequestState(target: Player, from: Player)
	local s = idleState()
	s.Partner = from
	s.Stage = "Request"
	Net.FireClient(target, "TradeState", s)
end

------------------------------------------------------------------------------------------
-- Sessions
------------------------------------------------------------------------------------------

function TradeService:_resetReady(session)
	table.clear(session.Ready)
	table.clear(session.Confirmed)
	session.Stage = "Open"
	session.ConfirmAtClock = 0
	session.ConfirmAtServer = 0
end

function TradeService:_close(session, reason: string?)
	if sessions[session.A] == session then
		sessions[session.A] = nil
	end
	if sessions[session.B] == session then
		sessions[session.B] = nil
	end
	session.Closed = true
	for _, p in ipairs({ session.A, session.B }) do
		if p.Parent == Players then
			self:_sendIdle(p)
			if reason then
				Feedback.Notify(p, reason, "Info")
			end
		end
	end
end

function TradeService:_open(a: Player, b: Player)
	local session = {
		A = a,
		B = b,
		Offers = {
			[a] = { Items = {}, Shards = 0 },
			[b] = { Items = {}, Shards = 0 },
		},
		Ready = {},
		Confirmed = {},
		Stage = "Open",
		ConfirmAtClock = 0,
		ConfirmAtServer = 0,
		Closed = false,
	}
	sessions[a] = session
	sessions[b] = session
	-- Opening a trade clears every other pending request involving either player.
	for _, p in ipairs({ a, b }) do
		requests[p] = nil
		for target, list in pairs(requests) do
			if list[p] then
				list[p] = nil
				self:_sendIdle(target)
			end
		end
	end
	self:_broadcast(session)
	sound(a, "TradeRequest")
	sound(b, "TradeRequest")
end

------------------------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------------------------

function TradeService:_request(player: Player, target: Player)
	if sessions[player] then
		warnPlayer(player, "Finish your current trade first.")
		return
	end
	if sessions[target] then
		warnPlayer(player, target.DisplayName .. " is already trading.")
		return
	end
	local err = self:_pairError(player, target)
	if err then
		warnPlayer(player, err)
		return
	end
	-- If the target already asked us, treat this as accepting.
	local mine = requests[player]
	if mine and mine[target] and mine[target] > os.clock() then
		self:_accept(player, target)
		return
	end
	local list = requests[target]
	if not list then
		list = {}
		requests[target] = list
	end
	if list[player] and list[player] > os.clock() then
		return
	end
	local expiry = os.clock() + Econ.TradeRequestTimeout
	list[player] = expiry
	self:_sendRequestState(target, player)
	Feedback.Notify(target, player.DisplayName .. " wants to trade with you.", "Info", nil, Econ.TradeRequestTimeout)
	sound(target, "TradeRequest")
	Feedback.Notify(player, "Trade request sent to " .. target.DisplayName .. ".", "Info")
	task.delay(Econ.TradeRequestTimeout + 0.1, function()
		local l = requests[target]
		if l and l[player] == expiry then
			l[player] = nil
			if target.Parent == Players and not sessions[target] then
				self:_sendIdle(target)
			end
			if player.Parent == Players and not sessions[player] then
				Feedback.Notify(player, "Trade request to " .. target.DisplayName .. " expired.", "Info")
			end
		end
	end)
end

function TradeService:_accept(player: Player, from: Player)
	local list = requests[player]
	local expiry = list and list[from]
	if not expiry or expiry < os.clock() then
		if list then
			list[from] = nil
		end
		warnPlayer(player, "That trade request has expired.")
		return
	end
	list[from] = nil
	if sessions[player] or sessions[from] then
		warnPlayer(player, "One of you is already trading.")
		return
	end
	local err = self:_pairError(player, from)
	if err then
		Feedback.Notify(from, "Trade with " .. player.DisplayName .. " could not start.", "Warning")
		warnPlayer(player, err)
		return
	end
	self:_open(from, player)
end

function TradeService:_decline(player: Player, from: Player?)
	local list = requests[player]
	if not list then
		return
	end
	local declined = {}
	if from then
		if list[from] then
			list[from] = nil
			table.insert(declined, from)
		end
	else
		for p in pairs(list) do
			table.insert(declined, p)
		end
		requests[player] = nil
	end
	for _, p in ipairs(declined) do
		if p.Parent == Players then
			Feedback.Notify(p, player.DisplayName .. " declined your trade request.", "Info")
		end
	end
	if not sessions[player] then
		self:_sendIdle(player)
	end
end

function TradeService:_addItem(player: Player, session, uid: string)
	local profile = self:_profile(player)
	if not profile then
		return
	end
	local offer = session.Offers[player]
	local entry = profile.Inventory[uid]
	if not entry or not Items.Get(entry.Id) then
		return
	end
	if table.find(offer.Items, uid) then
		return
	end
	if #offer.Items >= Econ.TradeMaxItems then
		warnPlayer(player, string.format("You can offer at most %d items.", Econ.TradeMaxItems))
		return
	end
	if entry.Locked then
		warnPlayer(player, "Locked items can't be traded. Unlock it first.")
		return
	end
	if isEquipped(profile, uid) then
		warnPlayer(player, "Unequip the item before trading it.")
		return
	end
	table.insert(offer.Items, uid)
	self:_resetReady(session)
	self:_broadcast(session)
	sound(player, "UIClick")
end

function TradeService:_removeItem(player: Player, session, uid: string)
	local offer = session.Offers[player]
	local i = table.find(offer.Items, uid)
	if not i then
		return
	end
	table.remove(offer.Items, i)
	self:_resetReady(session)
	self:_broadcast(session)
	sound(player, "UIClick")
end

function TradeService:_setShards(player: Player, session, amount: number)
	local profile = self:_profile(player)
	if not profile then
		return
	end
	local n = math.clamp(math.floor(amount), 0, math.max(0, math.floor(profile.Shards or 0)))
	local offer = session.Offers[player]
	if offer.Shards == n then
		return
	end
	offer.Shards = n
	self:_resetReady(session)
	self:_broadcast(session)
end

function TradeService:_ready(player: Player, session, on: boolean)
	if session.Stage == "Confirm" and not on then
		self:_resetReady(session)
		self:_broadcast(session)
		return
	end
	if session.Stage ~= "Open" then
		return
	end
	session.Ready[player] = on or nil
	if session.Ready[session.A] and session.Ready[session.B] then
		-- Quick sanity check before entering the confirm stage.
		local err = self:_validateSwap(session)
		if err then
			self:_resetReady(session)
			self:_broadcast(session)
			warnPlayer(session.A, err)
			warnPlayer(session.B, err)
			return
		end
		session.Stage = "Confirm"
		session.ConfirmAtClock = os.clock() + Econ.TradeConfirmDelay
		session.ConfirmAtServer = workspace:GetServerTimeNow() + Econ.TradeConfirmDelay
		table.clear(session.Confirmed)
	end
	self:_broadcast(session)
end

function TradeService:_confirm(player: Player, session)
	if session.Stage ~= "Confirm" then
		return
	end
	if os.clock() < session.ConfirmAtClock then
		warnPlayer(player, "Review the trade before confirming.")
		return
	end
	session.Confirmed[player] = true
	if session.Confirmed[session.A] and session.Confirmed[session.B] then
		self:_execute(session)
	else
		self:_broadcast(session)
	end
end

------------------------------------------------------------------------------------------
-- Atomic swap
------------------------------------------------------------------------------------------

-- Full re-validation of both sides. Returns error text or nil. Never yields.
function TradeService:_validateSwap(session): string?
	local a, b = session.A, session.B
	local err = self:_pairError(a, b)
	if err then
		return err
	end
	local pa, pb = self:_profile(a), self:_profile(b)
	if not pa or not pb then
		return "Trading is unavailable right now."
	end
	local oa, ob = session.Offers[a], session.Offers[b]
	if #oa.Items == 0 and #ob.Items == 0 and oa.Shards <= 0 and ob.Shards <= 0 then
		return "The trade is empty."
	end
	for _, side in ipairs({ { a, pa, oa }, { b, pb, ob } }) do
		local p, prof, offer = side[1], side[2], side[3]
		if #offer.Items > Econ.TradeMaxItems then
			return "Too many items in the trade."
		end
		local seen = {}
		for _, uid in ipairs(offer.Items) do
			local entry = prof.Inventory[uid]
			if seen[uid] or not entry or not Items.Get(entry.Id) then
				return "An offered item is no longer available."
			end
			seen[uid] = true
			if entry.Locked or isEquipped(prof, uid) then
				return p.DisplayName .. " offered an item that is locked or equipped."
			end
		end
		if offer.Shards < 0 or offer.Shards ~= math.floor(offer.Shards) or (prof.Shards or 0) < offer.Shards then
			return p.DisplayName .. " doesn't have enough shards."
		end
	end
	local size = Balance.Inventory.Size
	if Util.Count(pa.Inventory) - #oa.Items + #ob.Items > size then
		return a.DisplayName .. " doesn't have enough inventory space."
	end
	if Util.Count(pb.Inventory) - #ob.Items + #oa.Items > size then
		return b.DisplayName .. " doesn't have enough inventory space."
	end
	return nil
end

local function freshUid(inv): string
	local uid = Util.NewUid()
	while inv[uid] do
		uid = Util.NewUid()
	end
	return uid
end

function TradeService:_execute(session)
	local err = self:_validateSwap(session)
	if err then
		self:_resetReady(session)
		self:_broadcast(session)
		warnPlayer(session.A, "Trade failed: " .. err)
		warnPlayer(session.B, "Trade failed: " .. err)
		return
	end
	local a, b = session.A, session.B
	local pa, pb = self:_profile(a), self:_profile(b)
	local oa, ob = session.Offers[a], session.Offers[b]

	-- Non-yielding block: take everything out first, then hand everything over.
	local fromA, fromB = {}, {}
	for _, uid in ipairs(oa.Items) do
		table.insert(fromA, pa.Inventory[uid])
		pa.Inventory[uid] = nil
	end
	for _, uid in ipairs(ob.Items) do
		table.insert(fromB, pb.Inventory[uid])
		pb.Inventory[uid] = nil
	end
	for _, entry in ipairs(fromA) do
		pb.Inventory[freshUid(pb.Inventory)] = { Id = entry.Id, Rarity = entry.Rarity, Upgrade = entry.Upgrade or 0, Locked = false }
	end
	for _, entry in ipairs(fromB) do
		pa.Inventory[freshUid(pa.Inventory)] = { Id = entry.Id, Rarity = entry.Rarity, Upgrade = entry.Upgrade or 0, Locked = false }
	end
	local tax = math.clamp(Econ.TradeTax, 0, 1)
	local recvB = math.floor(oa.Shards * (1 - tax))
	local recvA = math.floor(ob.Shards * (1 - tax))
	pa.Shards = math.min(Econ.MaxShards, pa.Shards - oa.Shards + recvA)
	pb.Shards = math.min(Econ.MaxShards, pb.Shards - ob.Shards + recvB)

	local D = self.Registry.DataService
	if D then
		for _, p in ipairs({ a, b }) do
			D:MarkDirty(p)
			D:Sync(p, "Inventory")
			D:Sync(p, "Currency")
		end
	end
	self:_close(session, nil)
	for _, p in ipairs({ a, b }) do
		local other = if p == a then b else a
		local got = if p == a then #fromB else #fromA
		local shards = if p == a then recvA else recvB
		local parts = {}
		if got > 0 then
			table.insert(parts, Util.Plural(got, "item"))
		end
		if shards > 0 then
			table.insert(parts, Util.FormatNumber(shards) .. " shards")
		end
		Feedback.Notify(p, "Trade with " .. other.DisplayName .. " complete" .. (if #parts > 0 then ": received " .. table.concat(parts, ", ") else "") .. ".", "Success")
		sound(p, "Purchase")
	end
end

------------------------------------------------------------------------------------------
-- Remote handling
------------------------------------------------------------------------------------------

local ACTIONS = Net.Actions.TradeAction

local function validate(_player: Player, action: any, data: any, ...): boolean
	if select("#", ...) > 0 or not Net.isOneOf(action, ACTIONS) then
		return false
	end
	if action == "Request" or action == "Accept" then
		return Net.isPlayer(data)
	elseif action == "Decline" then
		return data == nil or Net.isPlayer(data)
	elseif action == "AddItem" or action == "RemoveItem" then
		return Net.isString(data, Balance.Validation.MaxUidLength)
	elseif action == "SetShards" then
		return Net.isFiniteNumber(data, 0, Econ.MaxShards)
	elseif action == "Ready" then
		return data == nil or Net.isBoolean(data)
	end
	return data == nil or type(data) ~= "table"
end

function TradeService:_onAction(player: Player, action: string, data: any)
	if not self:_profile(player) then
		return
	end
	if action == "Request" then
		self:_request(player, data)
		return
	elseif action == "Accept" then
		self:_accept(player, data)
		return
	elseif action == "Decline" then
		self:_decline(player, data)
		return
	end
	local session = sessions[player]
	if action == "Cancel" then
		if session then
			self:_close(session, player.DisplayName .. " cancelled the trade.")
		else
			-- Withdraw outgoing requests and decline incoming ones.
			for target, list in pairs(requests) do
				if list[player] then
					list[player] = nil
					if not sessions[target] then
						self:_sendIdle(target)
					end
				end
			end
			self:_decline(player, nil)
		end
		return
	end
	if not session or session.Closed then
		return
	end
	if action == "AddItem" then
		self:_addItem(player, session, data)
	elseif action == "RemoveItem" then
		self:_removeItem(player, session, data)
	elseif action == "SetShards" then
		self:_setShards(player, session, data)
	elseif action == "Ready" then
		self:_ready(player, session, data ~= false)
	elseif action == "Confirm" then
		self:_confirm(player, session)
	end
end

function TradeService:IsTrading(player: Player): boolean
	return sessions[player] ~= nil
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function TradeService:Init(registry)
	self.Registry = registry
end

function TradeService:Start()
	Net.OnServer("TradeAction", function(player, action, data)
		self:_onAction(player, action, data)
	end, validate)

	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			self:_close(session, player.DisplayName .. " left. Trade cancelled.")
		end
		requests[player] = nil
		for target, list in pairs(requests) do
			if list[player] then
				list[player] = nil
				if target.Parent == Players and not sessions[target] then
					self:_sendIdle(target)
				end
			end
		end
	end)

	-- 1 Hz watchdog: cancel trades whose players died or walked away.
	task.spawn(function()
		while true do
			task.wait(1)
			local seen = {}
			for _, session in pairs(sessions) do
				if not seen[session] then
					seen[session] = true
					local a, b = session.A, session.B
					if a.Parent ~= Players or b.Parent ~= Players then
						self:_close(session, "Trade cancelled.")
					elseif not Net.IsAlive(a) or not Net.IsAlive(b) then
						self:_close(session, "Trade cancelled: a trader was defeated.")
					elseif not inRange(a, b, 1.5) then
						self:_close(session, "Trade cancelled: too far apart.")
					end
				end
			end
		end
	end)
end

return TradeService
