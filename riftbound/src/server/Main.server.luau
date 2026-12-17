--[[
	Main.server
	Boots every service in ServerScriptService.RiftboundServer.Services (ARCHITECTURE §2):
	  1. Net.Setup() creates all remotes.
	  2. require every ModuleScript in Services, Init(registry) on each.
	  3. Start() in Priority order (lower first). Each Start runs in its own thread wrapped
	     in xpcall so one failing service never stops the others. Services with Priority <= 1
	     (MapService, DataService) are started synchronously so the world and profiles exist
	     before gameplay services begin.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Net = require(Shared:WaitForChild("Net"))

Net.Setup()

local servicesFolder = script.Parent:WaitForChild("Services")
local registry = {}
local list = {}

for _, module in ipairs(servicesFolder:GetChildren()) do
	if module:IsA("ModuleScript") then
		local ok, service = xpcall(require, debug.traceback, module)
		if ok and type(service) == "table" then
			local name = service.Name or module.Name
			registry[name] = service
			table.insert(list, service)
		else
			warn(("[Riftbound] failed to require service %s: %s"):format(module.Name, tostring(service)))
		end
	end
end

table.sort(list, function(a, b)
	local pa, pb = a.Priority or 50, b.Priority or 50
	if pa == pb then
		return tostring(a.Name) < tostring(b.Name)
	end
	return pa < pb
end)

for _, service in ipairs(list) do
	if type(service.Init) == "function" then
		local ok, err = xpcall(service.Init, debug.traceback, service, registry)
		if not ok then
			warn(("[Riftbound] %s:Init failed: %s"):format(tostring(service.Name), tostring(err)))
		end
	end
end

for _, service in ipairs(list) do
	if type(service.Start) == "function" then
		local function run()
			local ok, err = xpcall(service.Start, debug.traceback, service)
			if not ok then
				warn(("[Riftbound] %s:Start failed: %s"):format(tostring(service.Name), tostring(err)))
			end
		end
		if (service.Priority or 50) <= 1 then
			run()
		else
			task.spawn(run)
		end
	end
end

workspace:SetAttribute("RiftboundReady", true)
print(("[Riftbound] server started with %d services"):format(#list))
