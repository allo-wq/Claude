--[[
	Main.client — boots every client controller (ARCHITECTURE §2, CLIENT_API.md).

	Discovery: every ModuleScript directly in RiftboundClient.Controllers, plus every ModuleScript
	anywhere under RiftboundClient.UI whose name ends in "Controller" (UI controllers such as
	HudController / MenuController may live in either folder). Plain UI building blocks
	(Components, Signal, ...) are not booted.

	Order: require all (xpcall) -> Init(registry) on all, sorted by Priority (xpcall) ->
	Start() in Priority order. Controllers with Priority <= 1 (ClientState) Start synchronously so
	they are fully wired before anyone else starts; the rest Start inside task.spawn + xpcall so one
	failing or yielding controller never blocks the others.

	Loading handshake: sets ReplicatedStorage attribute "RiftboundClientProgress" (0..1) as
	controllers start (ClientState sets "RiftboundClientReady" when the snapshot is applied).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local root = script.Parent
local controllersFolder = root:WaitForChild("Controllers")
local uiFolder = root:WaitForChild("UI", 10)

ReplicatedStorage:SetAttribute("RiftboundClientProgress", 0)

local registry: { [string]: any } = {}
local list: { any } = {}

local function logError(stage: string, name: string, err: any)
	warn(string.format("[RiftboundClient] %s failed for %s: %s", stage, name, tostring(err)))
end

local function load(module: ModuleScript)
	local ok, result = xpcall(require, debug.traceback, module)
	if not ok then
		logError("require", module:GetFullName(), result)
		return
	end
	if type(result) ~= "table" then
		warn("[RiftboundClient] " .. module.Name .. " did not return a controller table")
		return
	end
	local name = if type(result.Name) == "string" then result.Name else module.Name
	if registry[name] then
		warn("[RiftboundClient] duplicate controller name " .. name .. " (" .. module:GetFullName() .. ")")
		return
	end
	if type(result.Priority) ~= "number" then
		result.Priority = 100
	end
	registry[name] = result
	table.insert(list, { Name = name, Module = result })
end

local modules: { ModuleScript } = {}
for _, child in ipairs(controllersFolder:GetChildren()) do
	if child:IsA("ModuleScript") then
		table.insert(modules, child)
	end
end
if uiFolder then
	for _, desc in ipairs(uiFolder:GetDescendants()) do
		if desc:IsA("ModuleScript") and string.sub(desc.Name, -10) == "Controller" then
			table.insert(modules, desc)
		end
	end
end
table.sort(modules, function(a, b)
	return a.Name < b.Name
end)
for _, module in ipairs(modules) do
	load(module)
end

table.sort(list, function(a, b)
	if a.Module.Priority == b.Module.Priority then
		return a.Name < b.Name
	end
	return a.Module.Priority < b.Module.Priority
end)

-- Init: no yielding, no cross-calls.
for _, entry in ipairs(list) do
	local c = entry.Module
	if type(c.Init) == "function" then
		local ok, err = xpcall(c.Init, debug.traceback, c, registry)
		if not ok then
			logError("Init", entry.Name, err)
		end
	else
		c.Registry = registry
	end
end

-- Start in Priority order.
local total = math.max(1, #list)
local started = 0
local function markStarted()
	started += 1
	ReplicatedStorage:SetAttribute("RiftboundClientProgress", math.clamp(started / total, 0, 1))
end

for _, entry in ipairs(list) do
	local c = entry.Module
	if type(c.Start) ~= "function" then
		markStarted()
	elseif c.Priority <= 1 then
		local ok, err = xpcall(c.Start, debug.traceback, c)
		if not ok then
			logError("Start", entry.Name, err)
		end
		markStarted()
	else
		task.spawn(function()
			local ok, err = xpcall(c.Start, debug.traceback, c)
			if not ok then
				logError("Start", entry.Name, err)
			end
			markStarted()
		end)
	end
end
