--[[
	ClientState (Controller, Priority 0) — single source of truth for replicated state.
	CLIENT_API.md "ClientState".

	Start (runs synchronously in Main because Priority <= 1): connects every S->C state remote
	first (so nothing sent while the snapshot is in flight is lost), then fetches GetSnapshot in a
	background thread, retrying until it returns a table (~20 s budget, then keeps retrying slowly).
	State events that arrive before the snapshot are queued and replayed on top of it.

	API
	  ClientState:Get(key?) -> any            nil key -> whole Profile table; else Profile[key]
	  ClientState:GetCombat() -> CombatStats  (StatsService:GetCombatStats shape; {} until ready)
	  ClientState.Cooldowns                   {[abilityId] = endsAtServerTime}
	  ClientState.XPToNext                    number (from StateSync "Level")
	  ClientState.ActiveEvent                 {Id, Phase, Duration, EndsAt}? (DimensionEvent / snapshot)
	  ClientState.ActiveBoss                  BossState payload? (nil when Active == false)
	  ClientState.Party                       PartyState payload? ; ClientState.Trade TradeState payload?
	  ClientState:ServerNow() -> number       server clock (workspace:GetServerTimeNow, offset-corrected)
	  ClientState:IsReady() -> bool ; ClientState:WaitReady(timeout?) -> bool
	  ClientState.Changed                     Signal (key, value); key "*" once per profile key after the snapshot
	  ClientState:OnChanged(key, fn) -> connection   fn(value, key); key "*" receives every change

	Loading-screen handshake (documented contract with src/first/Loading.client.luau):
	  ReplicatedStorage attribute "RiftboundClientReady" (bool) is set locally to true once the
	  snapshot has been applied. Main.client sets "RiftboundClientProgress" (0..1) while booting.

	The Signal is a local implementation with the same API as src/client/UI/Signal.luau
	(Connect/Once/Fire/Wait/DisconnectAll) so ClientState has no load-order dependency on UI code.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))

------------------------------------------------------------------------------------------
-- Signal (same API as UI/Signal)
------------------------------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _handlers = {} }, Signal)
end

function Signal:Connect(fn)
	local handlers = self._handlers
	local conn = { Connected = true, _fn = fn }
	function conn.Disconnect(c)
		if not c.Connected then
			return
		end
		c.Connected = false
		local i = table.find(handlers, c)
		if i then
			table.remove(handlers, i)
		end
	end
	table.insert(handlers, conn)
	return conn
end

function Signal:Once(fn)
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Fire(...)
	for _, conn in ipairs(table.clone(self._handlers)) do
		if conn.Connected then
			task.spawn(function(...)
				local ok, err = pcall(conn._fn, ...)
				if not ok then
					warn("[ClientState] Changed handler error: " .. tostring(err))
				end
			end, ...)
		end
	end
end

function Signal:Wait()
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal:DisconnectAll()
	for _, conn in ipairs(self._handlers) do
		conn.Connected = false
	end
	table.clear(self._handlers)
end

------------------------------------------------------------------------------------------

local ClientState = {
	Name = "ClientState",
	Priority = 0,
}

ClientState.Signal = Signal
ClientState.Changed = Signal.new()
ClientState.Profile = {} :: { [string]: any }
ClientState.Combat = {} :: { [string]: any }
ClientState.Cooldowns = {} :: { [string]: number }
ClientState.XPToNext = 0
ClientState.ActiveEvent = nil :: any
ClientState.ActiveBoss = nil :: any
ClientState.Party = nil :: any
ClientState.Trade = nil :: any

local ready = false
local readySignal = Signal.new()
local clockOffset = 0
local pending: { { any } } = {} -- {key, value} received before the snapshot

local SNAPSHOT_BUDGET = 20

function ClientState:Init(registry)
	self.Registry = registry
end

function ClientState:Get(key: string?): any
	if key == nil then
		return self.Profile
	end
	return self.Profile[key]
end

function ClientState:GetCombat(): { [string]: any }
	return self.Combat
end

function ClientState:ServerNow(): number
	return workspace:GetServerTimeNow() + clockOffset
end

function ClientState:IsReady(): boolean
	return ready
end

function ClientState:WaitReady(timeout: number?): boolean
	if ready then
		return true
	end
	if timeout then
		local deadline = os.clock() + timeout
		while not ready and os.clock() < deadline do
			task.wait(0.1)
		end
		return ready
	end
	readySignal:Wait()
	return true
end

function ClientState:OnChanged(key: string, fn: (any, string) -> ())
	return self.Changed:Connect(function(changedKey, value)
		if key == "*" or changedKey == key or (changedKey == "*" and value == key) then
			if changedKey == "*" then
				-- Snapshot broadcast: value is the profile key name; pass the current value.
				fn(self:_valueFor(value), value)
			else
				fn(value, changedKey)
			end
		end
	end)
end

-- Current value for a Changed key (profile key, or one of the tracked side tables).
function ClientState:_valueFor(key: string): any
	if key == "Cooldowns" then
		return self.Cooldowns
	elseif key == "Combat" then
		return self.Combat
	elseif key == "ActiveEvent" then
		return self.ActiveEvent
	elseif key == "ActiveBoss" then
		return self.ActiveBoss
	elseif key == "Party" then
		return self.Party
	elseif key == "Trade" then
		return self.Trade
	end
	return self.Profile[key]
end

------------------------------------------------------------------------------------------
-- Merging
------------------------------------------------------------------------------------------

-- Applies one StateSync key into Profile. Returns the value to broadcast with Changed.
function ClientState:_merge(key: string, value: any): any
	local p = self.Profile
	local isTable = type(value) == "table"
	if key == "Rebirths" then
		if type(value) == "number" then
			p.Rebirths = value
		end
		return value
	end
	if not isTable then
		return nil
	end
	if key == "Level" then
		p.Level = value.Level or p.Level
		p.XP = value.XP or p.XP
		self.XPToNext = value.XPToNext or Formulas.XPToNext(p.Level or 1)
	elseif key == "Currency" then
		p.Shards = value.Shards or p.Shards
		p.Cores = value.Cores or p.Cores
	elseif key == "Stats" then
		p.Stats = value.Stats or p.Stats
		p.StatPoints = value.StatPoints or p.StatPoints
		if type(value.Combat) == "table" then
			self.Combat = value.Combat
		end
	elseif key == "Skills" then
		p.Skills = value.Skills or p.Skills
		p.SkillPoints = value.SkillPoints or p.SkillPoints
	elseif key == "Abilities" then
		p.Abilities = value.Abilities or p.Abilities
		p.Hotbar = value.Hotbar or p.Hotbar
	elseif key == "Inventory" then
		p.Inventory = value.Inventory or p.Inventory
		p.Equipped = value.Equipped or p.Equipped
	elseif key == "Cooldowns" then
		self.Cooldowns = value
		return value
	elseif key == "Materials" or key == "Quests" or key == "Transformations" or key == "Counters" or key == "Settings" or key == "Discovered" then
		p[key] = value
	else
		-- Unknown key from a newer server: keep it verbatim so UI code can still read it.
		p[key] = value
	end
	return value
end

function ClientState:_onStateSync(key: any, value: any)
	if type(key) ~= "string" then
		return
	end
	if not ready then
		table.insert(pending, { key, value })
		return
	end
	local broadcast = self:_merge(key, value)
	self.Changed:Fire(key, broadcast)
end

function ClientState:_setSide(field: string, value: any)
	(self :: any)[field] = value
	self.Changed:Fire(field, value)
end

function ClientState:_onDimensionEvent(payload: any)
	if type(payload) ~= "table" or type(payload.Id) ~= "string" then
		return
	end
	if payload.Phase == "End" then
		self:_setSide("ActiveEvent", nil)
	else
		self:_setSide("ActiveEvent", {
			Id = payload.Id,
			Phase = payload.Phase,
			Duration = payload.Duration,
			EndsAt = payload.EndsAt,
		})
	end
end

function ClientState:_onBossState(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.Active == false then
		local current = self.ActiveBoss
		if current == nil or current.BossId == payload.BossId then
			self:_setSide("ActiveBoss", nil)
		end
	else
		self:_setSide("ActiveBoss", payload)
	end
end

function ClientState:_applySnapshot(snapshot: { [string]: any })
	if type(snapshot.Profile) == "table" then
		self.Profile = snapshot.Profile
	end
	if type(snapshot.Combat) == "table" then
		self.Combat = snapshot.Combat
	end
	if type(snapshot.ServerTime) == "number" then
		-- GetServerTimeNow is already synced; the offset only corrects a large drift (e.g. Studio).
		local drift = snapshot.ServerTime - workspace:GetServerTimeNow()
		clockOffset = if math.abs(drift) > 2 then drift else 0
	end
	self.XPToNext = Formulas.XPToNext(self.Profile.Level or 1)
	if type(snapshot.ActiveEvent) == "table" then
		self.ActiveEvent = snapshot.ActiveEvent
	end
	if type(snapshot.ActiveBoss) == "table" and snapshot.ActiveBoss.Active ~= false then
		self.ActiveBoss = snapshot.ActiveBoss
	end
	-- Replay state that arrived while the snapshot was in flight.
	local queued = pending
	pending = {}
	for _, entry in ipairs(queued) do
		self:_merge(entry[1], entry[2])
	end

	ready = true
	ReplicatedStorage:SetAttribute("RiftboundClientReady", true)

	local keys = Util.Keys(self.Profile)
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, k in ipairs(keys) do
		self.Changed:Fire("*", k)
	end
	for _, k in ipairs({ "Cooldowns", "Combat", "ActiveEvent", "ActiveBoss", "Party", "Trade" }) do
		self.Changed:Fire("*", k)
	end
	readySignal:Fire()
end

function ClientState:_fetchSnapshot()
	local func = Net.Func("GetSnapshot")
	local started = os.clock()
	local attempt = 0
	while not ready do
		attempt += 1
		local ok, result = pcall(func.InvokeServer, func)
		if ok and type(result) == "table" and type(result.Profile) == "table" then
			self:_applySnapshot(result)
			return
		end
		if os.clock() - started > SNAPSHOT_BUDGET and attempt % 5 == 0 then
			warn("[ClientState] GetSnapshot still unavailable after " .. math.floor(os.clock() - started) .. " s; retrying")
		end
		-- GetSnapshot is rate limited to 1/s on the server.
		task.wait(if os.clock() - started > SNAPSHOT_BUDGET then 3 else 1.1)
	end
end

function ClientState:Start()
	ReplicatedStorage:SetAttribute("RiftboundClientReady", false)

	Net.Event("StateSync").OnClientEvent:Connect(function(key, value)
		self:_onStateSync(key, value)
	end)
	Net.Event("DimensionEvent").OnClientEvent:Connect(function(payload)
		self:_onDimensionEvent(payload)
	end)
	Net.Event("BossState").OnClientEvent:Connect(function(payload)
		self:_onBossState(payload)
	end)
	Net.Event("PartyState").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			self:_setSide("Party", payload)
		end
	end)
	Net.Event("TradeState").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			self:_setSide("Trade", if payload.Stage == "Idle" then nil else payload)
		end
	end)

	-- Drop an expired event locally if the End message was missed (e.g. while streaming in).
	task.spawn(function()
		while true do
			task.wait(2)
			local ev = self.ActiveEvent
			if ev and type(ev.EndsAt) == "number" and ev.Phase ~= "Warn" and self:ServerNow() > ev.EndsAt + 5 then
				self:_setSide("ActiveEvent", nil)
			end
		end
	end)

	local player = Players.LocalPlayer
	task.spawn(function()
		if player then
			self:_fetchSnapshot()
		end
	end)
end

return ClientState
