-- Loads the full SideswipeBot.lua inside a mocked Roblox client and drives it:
-- hook install, match play, hotkeys, manual override, drag, error recovery,
-- NaN sanitising and unload.   lua5.1 tests/run_client.lua [SideswipeBot.lua]
package.path = "./tests/?.lua;" .. package.path
local mock = require("mock_world")
local World, Tuning = mock.World, mock.Tuning
local path = arg[1] or "SideswipeBot.lua"

local failures = 0
local function check(cond, msg)
    if cond then print("  ok   " .. msg) else failures = failures + 1; print("  FAIL " .. msg) end
end

---------------------------------------------------------------- mock Roblox
local Signal = {}
Signal.__index = Signal
function Signal.new() return setmetatable({ handlers = {} }, Signal) end
function Signal:Connect(fn)
    local h = { fn = fn, on = true }
    self.handlers[#self.handlers + 1] = h
    return { Disconnect = function() h.on = false end }
end
function Signal:Fire(...)
    for _, h in ipairs(self.handlers) do if h.on then h.fn(...) end end
end

local Vec = {}
Vec.__index = Vec
Vec.__sub = function(a, b) return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y }, Vec) end
local function vec(x, y) return setmetatable({ X = x, Y = y }, Vec) end

local function autoEnum(prefix)
    return setmetatable({}, { __index = function(t, k)
        local v = prefix and (prefix .. "." .. k) or autoEnum(k)
        rawset(t, k, v)
        return v
    end })
end
local Enum = autoEnum(nil)

local instances = {}
local function newInstance(class)
    local obj = { ClassName = class, children = {}, Activated = Signal.new(), InputBegan = Signal.new() }
    function obj:Destroy() self.destroyed = true end
    function obj:IsA(c) return c == class end
    function obj:WaitForChild(name) return self.children[name] end
    instances[#instances + 1] = obj
    return obj
end
local function module(value) local m = newInstance("ModuleScript"); m.value = value; return m end

local UDim2 = {
    new = function(xs, xo, ys, yo) return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } } end,
    fromOffset = function(x, y) return { X = { Scale = 0, Offset = x }, Y = { Scale = 0, Offset = y } } end,
}

-- game state the client reads
local originalFn
local world = World.new({}, 2)
local opponent -- original brain drives slot 2
local human = { 0, 0, false, false, false }
local Controls = {
    sample = function() return human[1], human[2], human[3], human[4], human[5], false, false, false end,
    stick = function() return human[1], human[2] end,
}
local State = { session = { phase = "match" }, mySlot = 1, localSim = true, mode = "soccar" }
local Bridge = { client = { live = function() return false end, frozenUntil = 0 },
    localPlay = { phase = "Play", world = world } }

originalFn = Controls.sample
local playerScripts = newInstance("Folder")
playerScripts.children.ClientState = module(State)
playerScripts.children.Controls = module(Controls)
playerScripts.children.NetBridge = module(Bridge)
local playerGui = newInstance("PlayerGui")
local localPlayer = newInstance("Player")
localPlayer.children.PlayerScripts, localPlayer.children.PlayerGui = playerScripts, playerGui
local ss2d = newInstance("Folder")
ss2d.children.World, ss2d.children.Tuning = module(World), module(Tuning)
local replicated = newInstance("ReplicatedStorage")
replicated.children.SS2D = ss2d

local UIS = { InputBegan = Signal.new(), InputChanged = Signal.new(), InputEnded = Signal.new(),
    WindowFocusReleased = Signal.new(), WindowFocused = Signal.new() }
function UIS:GetFocusedTextBox() return nil end
local RunService = { Heartbeat = Signal.new() }
local services = {
    Players = { LocalPlayer = localPlayer }, RunService = RunService, UserInputService = UIS,
    ReplicatedStorage = replicated,
    HttpService = { JSONEncode = function(_, t) return "{json:" .. #t.frames .. " frames}" end },
}
local game = { GetService = function(_, name) return assert(services[name], name) end }

local clockOffset = 0
local warnings, prints = {}, {}
local env = setmetatable({
    game = game, Instance = { new = newInstance }, UDim2 = UDim2,
    UDim = { new = function(s, o) return { Scale = s, Offset = o } end },
    Color3 = { fromRGB = function(r, g, b) return { r, g, b } end }, Enum = Enum,
    require = function(m) return m.value end,
    warn = function(msg) warnings[#warnings + 1] = msg end,
    print = function(msg) prints[#prints + 1] = msg end,
    os = { clock = function() return os.clock() + clockOffset end },
}, { __index = _G })
env._G = env

---------------------------------------------------------------- load
local f = assert(io.open(path, "r"))
local src = f:read("*a")
f:close()
local chunk = assert(loadstring(src, "@" .. path))
setfenv(chunk, env)
print("load " .. path)
local ok, err = pcall(chunk)
check(ok, "script loads" .. (ok and "" or (": " .. tostring(err))))
local api = env.SideswipeBot
check(api ~= nil and api.Stop ~= nil, "api published to the environment")
check(Controls.sample ~= nil and Controls.sample ~= module, "Controls.sample hooked")
local hooked = Controls.sample

do -- the original brain drives the opponent
    local bf = assert(io.open("tests/baseline_v0.6.0.lua", "r"))
    local bsrc = bf:read("*a")
    bf:close()
    local cut = bsrc:find("\n%-%- SideswipeBot: client script")
    opponent = assert(loadstring(bsrc:sub(1, cut) .. "\nreturn createBrain"))()(World, Tuning)
end

local function frame()
    local sx, sy, jp, jh, boost = Controls.sample()
    World.setInput(world, 1, sx, sy, jp, jh, boost)
    local a = opponent:decide(world, 2, State)
    World.setInput(world, 2, a.x, a.y, a.press, a.held, a.boost)
    World.substep(world, 1 / 120)
    World.substep(world, 1 / 120)
    clockOffset = clockOffset + 1 / 60
    RunService.Heartbeat:Fire()
    return sx, sy, jp, jh, boost
end
local function panelText()
    for _, obj in ipairs(instances) do
        if obj.ClassName == "TextLabel" and obj.Text and obj.Text:find("SideswipeBot") then return obj.Text end
    end
    return ""
end
local panel
for _, obj in ipairs(instances) do if obj.Name == "Panel" then panel = obj end end
check(panel ~= nil, "panel created")

---------------------------------------------------------------- scenarios
for _ = 1, 600 do frame() end
check(panelText():find("ON  |", 1, true) ~= nil, "panel shows the bot in control: " .. panelText())
check(api.Brain.role ~= nil, "brain produced a role (" .. tostring(api.Brain.role) .. ")")
print(string.format("  info score after 10s: %d - %d", world.score[1], world.score[2]))

UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F8 }, false)
check(api.Config.style == "aggressive", "F8 cycles style -> " .. tostring(api.Config.style))
UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F8 }, true)
check(api.Config.style == "aggressive", "processed (typed) keys are ignored")
check(api.SetStyle("defensive") and api.Config.style == "defensive", "SetStyle works")
check(not api.SetStyle("bogus"), "SetStyle rejects unknown styles")

UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F6 }, false)
check(not api.Enabled, "F6 disables")
human = { 0.7, 0, false, false, false }
local sx = frame()
check(sx == 0.7, "disabled bot passes the player's input through")
human = { 0, 0, false, false, false }
UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F6 }, false)
check(api.Enabled, "F6 re-enables")
for _ = 1, 30 do frame() end

-- manual override
human = { -1, 0, false, false, true }
sx = frame()
for _ = 1, 10 do frame() end
check(sx == -1 and panelText():find("MANUAL", 1, true) ~= nil, "touching the controls hands control back")
human = { 0, 0, false, false, false }
for _ = 1, 60 do frame() end
check(panelText():find("ON  |", 1, true) ~= nil, "bot resumes after the player lets go")
api.ManualOverride = false
human = { -1, 0, false, false, false }
for _ = 1, 30 do frame() end
check(panelText():find("ON  |", 1, true) ~= nil and api.Brain.lastTime ~= nil, "override can be disabled")
human = { 0, 0, false, false, false }
api.ManualOverride = true

-- drag the panel; a drag must not toggle
local before = panel.Position.X.Offset
panel.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = vec(100, 100) })
UIS.InputChanged:Fire({ UserInputType = Enum.UserInputType.MouseMovement, Position = vec(160, 130) })
panel.Activated:Fire()
UIS.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
check(panel.Position.X.Offset == before + 60 and panel.Position.Y.Offset == 150 + 30, "panel drags")
check(api.Enabled, "dragging does not toggle")
panel.InputBegan:Fire({ UserInputType = Enum.UserInputType.MouseButton1, Position = vec(10, 10) })
panel.Activated:Fire()
UIS.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1 })
check(not api.Enabled, "click toggles")
panel.Activated:Fire()
check(api.Enabled, "click toggles back")

-- NaN / out-of-range output is sanitised
local realDecide = api.Brain.decide
api.Brain.decide = function() return { x = 0 / 0, y = 5, press = 1, boost = true, name = "nan" } end
local nx, ny, np = frame()
check(nx == 0 and ny == 1 and np == false, "NaN/out-of-range action sanitised")

-- one error: recover and keep running
api.Brain.decide = function() error("boom") end
human = { 0.25, 0, false, false, false }
nx = frame()
check(nx == 0.25 and Controls.sample == hooked, "single error hands the frame to the player and keeps running")
check(#warnings == 1 and warnings[1]:find("recovered", 1, true), "warns once on recovery")
api.Brain.decide = realDecide
human = { 0, 0, false, false, false }
for _ = 1, 30 do frame() end
check(panelText():find("ON  |", 1, true) ~= nil, "bot is back in control after the error")
clockOffset = clockOffset + 5

-- repeated errors: give up cleanly
api.Brain.decide = function() error("boom again") end
for _ = 1, 6 do frame() end
check(Controls.sample ~= hooked, "repeated errors unload the bot and restore Controls.sample")
check(env.SideswipeBot == nil, "api removed after unload")
api.Brain.decide = realDecide

-- reload, then F7 unload
local ok2 = pcall(chunk)
check(ok2 and env.SideswipeBot ~= nil, "script reloads")
local api2 = env.SideswipeBot
for _ = 1, 60 do frame() end
check(type(api2.ExportTrace()) == "string", "ExportTrace returns data")
local first = chunk -- loading again must stop the previous instance first
pcall(first)
check(api2.Enabled == false and env.SideswipeBot ~= api2, "re-running the script replaces the old instance")
UIS.InputBegan:Fire({ KeyCode = Enum.KeyCode.F7 }, false)
check(env.SideswipeBot == nil, "F7 unloads")
check(Controls.sample == originalFn, "the game's original Controls.sample is restored")

print(failures == 0 and "ALL CLIENT CHECKS PASSED" or (failures .. " CLIENT CHECK(S) FAILED"))
os.exit(failures == 0 and 0 or 1)
