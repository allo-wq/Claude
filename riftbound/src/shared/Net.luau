--[[
	Net
	Remote names and helpers (ARCHITECTURE §3). Requiring this module has no side effects;
	the server must call Net.Setup() first thing in Main.server.luau.

	Shared:
	  Net.Events / Net.Functions          remote name lists
	  Net.Actions[remoteName]             allowed action strings for action-style remotes
	  Net.Event(name) -> RemoteEvent      client: WaitForChild; server: created on demand
	  Net.Func(name) -> RemoteFunction
	Server:
	  Net.Setup()                         creates ReplicatedStorage.Riftbound.Remotes + every remote (idempotent)
	  Net.OnServer(name, handler, validators?, ratePerSecond?) -> RBXScriptConnection
	      handler(player, ...). validators: array of per-argument validator functions (index =
	      argument position) or one function(player, ...) -> boolean. Calls failing validation,
	      exceeding the rate limit (Balance.RateLimits[name] by default) or from players
	      without a loaded character-independent session are dropped silently.
	      Handler errors are caught and logged with a traceback.
	  Net.OnServerInvoke(name, handler, validators?, ratePerSecond?)   same for RemoteFunctions;
	      dropped calls return nil.
	  Net.RateLimit(player, key, perSecond) -> boolean   token bucket (burst = max(1, perSecond))
	  Net.FireClient(player, name, ...), Net.FireAll(name, ...), Net.FireList(players, name, ...),
	  Net.FireAllExcept(player, name, ...), Net.FireNear(position, radius, name, payload)
	  Net.IsAlive(player) -> (alive, character?, humanoid?, rootPart?)
	Validators (pure):
	  Net.isFiniteNumber(v, min?, max?), Net.isVector3(v, maxMagnitude?), Net.isString(v, maxLength?),
	  Net.isOneOf(v, list), Net.isBoolean(v), Net.isPlayer(v)
	  Net.V.Number(min?, max?), Net.V.Integer(min?, max?), Net.V.Vector3(maxMag?), Net.V.String(maxLen?),
	  Net.V.OneOf(list), Net.V.Boolean(), Net.V.Player(), Net.V.Table(maxKeys?), Net.V.Any(),
	  Net.V.Optional(validator)   -> validator functions for OnServer
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = script.Parent
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))

local Net = {}

Net.FolderName = "Remotes"

Net.Events = {
	"CombatAction",
	"UseAbility",
	"DamageNumber",
	"CombatFX",
	"AbilityFX",
	"EnemyFX",
	"StateSync",
	"DimensionEvent",
	"BossState",
	"Notify",
	"ChestOpened",
	"InventoryAction",
	"SkillAction",
	"QuestAction",
	"ShopAction",
	"PartyAction",
	"PartyState",
	"TradeAction",
	"TradeState",
	"SettingsAction",
	"RebirthAction",
	"TransformAction",
	"PvPToggle",
	"Interact",
	"Sprint",
}

Net.Functions = {
	"GetSnapshot",
	"GetLeaderboard",
}

-- Allowed action strings for action-style remotes (first argument).
Net.Actions = {
	CombatAction = { "Light", "Heavy", "Block", "Dodge", "Fire", "Special" },
	InventoryAction = { "Equip", "Unequip", "Salvage", "Lock", "Upgrade" },
	SkillAction = { "UnlockNode", "UpgradeAbility", "SetHotbar", "SpendStat" },
	QuestAction = { "Accept", "Claim", "Track", "Abandon" },
	ShopAction = { "Buy" },
	PartyAction = { "Invite", "Accept", "Decline", "Leave", "Kick" },
	TradeAction = { "Request", "Accept", "Decline", "AddItem", "RemoveItem", "SetShards", "Ready", "Confirm", "Cancel" },
	GetLeaderboard = { "Level", "BossKills", "Rebirths" },
}

-- Payload enumerations for S->C remotes (documentation + client switch statements).
Net.Kinds = {
	DamageNumber = { "Physical", "Ability", "Heal", "Block", "Dodge", "Player" },
	EnemyFX = { "Telegraph", "Attack", "Spawn", "Death" },
	DimensionEvent = { "Warn", "Start", "End" },
	Notify = { "Info", "Success", "Warning", "Loot", "Level", "Event", "Boss", "Quest" },
	Interact = { "Discover", "Resource", "Secret" },
	TradeStage = { "Idle", "Request", "Open", "Confirm" },
}

Net.StateKeys = {
	"Level",
	"Currency",
	"Stats",
	"Skills",
	"Abilities",
	"Inventory",
	"Materials",
	"Quests",
	"Transformations",
	"Rebirths",
	"Counters",
	"Settings",
	"Discovered",
	"Cooldowns",
}

local IS_SERVER = RunService:IsServer()

Net._leaveConn = nil :: RBXScriptConnection?

local folder: Folder? = nil
local remotes: { [string]: Instance } = {}

------------------------------------------------------------------------------------------
-- Validators
------------------------------------------------------------------------------------------

function Net.isFiniteNumber(v: any, min: number?, max: number?): boolean
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return false
	end
	if min and v < min then
		return false
	end
	if max and v > max then
		return false
	end
	return true
end

function Net.isVector3(v: any, maxMagnitude: number?): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	local vec = v :: Vector3
	if not (Net.isFiniteNumber(vec.X) and Net.isFiniteNumber(vec.Y) and Net.isFiniteNumber(vec.Z)) then
		return false
	end
	return vec.Magnitude <= (maxMagnitude or Balance.Validation.MaxVectorMagnitude)
end

function Net.isString(v: any, maxLength: number?): boolean
	if type(v) ~= "string" then
		return false
	end
	return #v <= (maxLength or Balance.Validation.MaxStringLength)
end

function Net.isOneOf(v: any, list: { any }): boolean
	return v ~= nil and table.find(list, v) ~= nil
end

function Net.isBoolean(v: any): boolean
	return type(v) == "boolean"
end

function Net.isPlayer(v: any): boolean
	return typeof(v) == "Instance" and (v :: Instance):IsA("Player") and (v :: Player).Parent == Players
end

-- Validator factories (each returns function(value) -> boolean).
Net.V = {}

function Net.V.Number(min: number?, max: number?)
	return function(v)
		return Net.isFiniteNumber(v, min, max)
	end
end

function Net.V.Integer(min: number?, max: number?)
	return function(v)
		return Net.isFiniteNumber(v, min, max) and v == math.floor(v)
	end
end

function Net.V.Vector3(maxMagnitude: number?)
	return function(v)
		return Net.isVector3(v, maxMagnitude)
	end
end

function Net.V.String(maxLength: number?)
	return function(v)
		return Net.isString(v, maxLength)
	end
end

function Net.V.OneOf(list: { any })
	return function(v)
		return Net.isOneOf(v, list)
	end
end

function Net.V.Boolean()
	return Net.isBoolean
end

function Net.V.Player()
	return Net.isPlayer
end

-- A table with at most maxKeys keys (shallow), no metatable.
function Net.V.Table(maxKeys: number?)
	local limit = maxKeys or Balance.Validation.MaxTableKeys
	return function(v)
		if type(v) ~= "table" or getmetatable(v) ~= nil then
			return false
		end
		local n = 0
		for _ in pairs(v) do
			n += 1
			if n > limit then
				return false
			end
		end
		return true
	end
end

function Net.V.Any()
	return function(_v)
		return true
	end
end

function Net.V.Optional(validator: (any) -> boolean)
	return function(v)
		return v == nil or validator(v)
	end
end

------------------------------------------------------------------------------------------
-- Remote lookup
------------------------------------------------------------------------------------------

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	if IS_SERVER then
		local existing = Shared:FindFirstChild(Net.FolderName)
		if existing and existing:IsA("Folder") then
			folder = existing
		else
			local f = Instance.new("Folder")
			f.Name = Net.FolderName
			f.Parent = Shared
			folder = f
		end
	else
		folder = Shared:WaitForChild(Net.FolderName) :: Folder
	end
	return folder :: Folder
end

local function ensureRemote(name: string, className: string): Instance
	local f = getFolder()
	local existing = f:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local r = Instance.new(className)
	r.Name = name
	r.Parent = f
	return r
end

function Net.Setup()
	assert(IS_SERVER, "Net.Setup() is server-only")
	for _, name in ipairs(Net.Events) do
		remotes[name] = ensureRemote(name, "RemoteEvent")
	end
	for _, name in ipairs(Net.Functions) do
		remotes[name] = ensureRemote(name, "RemoteFunction")
	end
	if not Net._leaveConn then
		Net._leaveConn = Players.PlayerRemoving:Connect(function(player)
			Net._buckets[player] = nil
		end)
	end
end

function Net.Event(name: string): RemoteEvent
	local cached = remotes[name]
	if cached and cached.Parent then
		return cached :: RemoteEvent
	end
	local r: Instance
	if IS_SERVER then
		assert(table.find(Net.Events, name), "Unknown RemoteEvent " .. tostring(name))
		r = ensureRemote(name, "RemoteEvent")
	else
		r = getFolder():WaitForChild(name)
	end
	remotes[name] = r
	return r :: RemoteEvent
end

function Net.Func(name: string): RemoteFunction
	local cached = remotes[name]
	if cached and cached.Parent then
		return cached :: RemoteFunction
	end
	local r: Instance
	if IS_SERVER then
		assert(table.find(Net.Functions, name), "Unknown RemoteFunction " .. tostring(name))
		r = ensureRemote(name, "RemoteFunction")
	else
		r = getFolder():WaitForChild(name)
	end
	remotes[name] = r
	return r :: RemoteFunction
end

------------------------------------------------------------------------------------------
-- Rate limiting (token bucket per player per key)
------------------------------------------------------------------------------------------

Net._buckets = {} :: { [Player]: { [string]: { Tokens: number, Last: number } } }

function Net.RateLimit(player: Player, key: string, perSecond: number): boolean
	if perSecond <= 0 then
		return false
	end
	local byPlayer = Net._buckets[player]
	if not byPlayer then
		if player.Parent ~= Players then
			return false
		end
		byPlayer = {}
		Net._buckets[player] = byPlayer
	end
	local now = os.clock()
	local capacity = math.max(1, perSecond)
	local b = byPlayer[key]
	if not b then
		b = { Tokens = capacity, Last = now }
		byPlayer[key] = b
	else
		b.Tokens = math.min(capacity, b.Tokens + (now - b.Last) * perSecond)
		b.Last = now
	end
	if b.Tokens >= 1 then
		b.Tokens -= 1
		return true
	end
	return false
end

local function rateFor(name: string, override: number?): number
	return override or Balance.RateLimits[name] or Balance.RateLimits.Default
end

local function runValidators(validators: any, player: Player, args: { any }, n: number): boolean
	if validators == nil then
		return true
	end
	if type(validators) == "function" then
		return validators(player, table.unpack(args, 1, n)) == true
	end
	if type(validators) == "table" then
		if n > #validators then
			return false -- extra arguments are never expected
		end
		for i, check in ipairs(validators) do
			local ok, res = pcall(check, args[i])
			if not ok or res ~= true then
				return false
			end
		end
		return true
	end
	return false
end

local function logError(name: string, player: Player, err: any)
	warn(string.format("[Net] %s handler error (%s): %s", name, player.Name, tostring(err)))
end

function Net.OnServer(name: string, handler: (Player, ...any) -> (), validators: any?, ratePerSecond: number?): RBXScriptConnection
	assert(IS_SERVER, "Net.OnServer is server-only")
	local remote = Net.Event(name)
	local rate = rateFor(name, ratePerSecond)
	return remote.OnServerEvent:Connect(function(player: Player, ...)
		if not Net.RateLimit(player, name, rate) then
			return
		end
		local n = select("#", ...)
		local args = { ... }
		if not runValidators(validators, player, args, n) then
			return
		end
		local ok, err = xpcall(handler, debug.traceback, player, table.unpack(args, 1, n))
		if not ok then
			logError(name, player, err)
		end
	end)
end

function Net.OnServerInvoke(name: string, handler: (Player, ...any) -> ...any, validators: any?, ratePerSecond: number?)
	assert(IS_SERVER, "Net.OnServerInvoke is server-only")
	local remote = Net.Func(name)
	local rate = rateFor(name, ratePerSecond)
	remote.OnServerInvoke = function(player: Player, ...)
		if not Net.RateLimit(player, name, rate) then
			return nil
		end
		local n = select("#", ...)
		local args = { ... }
		if not runValidators(validators, player, args, n) then
			return nil
		end
		local results = table.pack(xpcall(handler, debug.traceback, player, table.unpack(args, 1, n)))
		if not results[1] then
			logError(name, player, results[2])
			return nil
		end
		return table.unpack(results, 2, results.n)
	end
end

------------------------------------------------------------------------------------------
-- Firing helpers (server)
------------------------------------------------------------------------------------------

function Net.FireClient(player: Player, name: string, ...: any)
	if player.Parent ~= Players then
		return
	end
	Net.Event(name):FireClient(player, ...)
end

function Net.FireAll(name: string, ...: any)
	Net.Event(name):FireAllClients(...)
end

function Net.FireList(players: { Player }, name: string, ...: any)
	local remote = Net.Event(name)
	for _, p in ipairs(players) do
		if p.Parent == Players then
			remote:FireClient(p, ...)
		end
	end
end

function Net.FireAllExcept(except: Player?, name: string, ...: any)
	local remote = Net.Event(name)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= except then
			remote:FireClient(p, ...)
		end
	end
end

-- Fires to every player whose character root (or camera focus fallback: none) is within radius.
function Net.FireNear(position: Vector3, radius: number, name: string, payload: any)
	local remote = Net.Event(name)
	local r2 = radius * radius
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local d = root.Position - position
			if d.X * d.X + d.Y * d.Y + d.Z * d.Z <= r2 then
				remote:FireClient(p, payload)
			end
		end
	end
end

-- Players whose character root is within radius of position.
function Net.PlayersNear(position: Vector3, radius: number): { Player }
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and (root.Position - position).Magnitude <= radius then
			table.insert(out, p)
		end
	end
	return out
end

function Net.IsAlive(player: Player): (boolean, Model?, Humanoid?, BasePart?)
	local char = player.Character
	if not char or not char.Parent then
		return false, nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return false, char, hum, nil
	end
	return true, char, hum, root
end

return Net
