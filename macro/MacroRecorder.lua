-- Macro Recorder v1.0
-- Press Record, play normally, press Stop. Press Play to replay it (turn on Loop to repeat).
-- Records: walking, jumping, camera, clicks/taps, and key presses (with timing).
-- PC hotkeys: F2 = record/stop, F3 = play/stop. Works on mobile with the buttons.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.MacroRecorder and env.MacroRecorder.Unload then pcall(env.MacroRecorder.Unload) end

local VIM
pcall(function() VIM = game:GetService("VirtualInputManager") end)

local FOLDER = "MacroRecorder"
local SNAP_DISTANCE = 10 -- studs off the path before "Fix drift" teleports you back
local IGNORED_KEYS = {
    [Enum.KeyCode.W] = true, [Enum.KeyCode.A] = true, [Enum.KeyCode.S] = true, [Enum.KeyCode.D] = true,
    [Enum.KeyCode.Up] = true, [Enum.KeyCode.Down] = true, [Enum.KeyCode.Left] = true, [Enum.KeyCode.Right] = true,
    [Enum.KeyCode.Space] = true, [Enum.KeyCode.Slash] = true, [Enum.KeyCode.Escape] = true,
    [Enum.KeyCode.Tab] = true, [Enum.KeyCode.F9] = true, [Enum.KeyCode.F2] = true, [Enum.KeyCode.F3] = true,
}

local mode = "idle" -- idle | recording | returning | playing | waiting
local macro, rec, play
local settings = { loop = false, fixDrift = true }
local connections = {}
local statusText = "Ready - press Record"
local function connect(signal, fn) local c = signal:Connect(fn); connections[#connections + 1] = c; return c end
local function round(x) return math.floor(x * 1000 + 0.5) / 1000 end
local function inset() local a = GuiService:GetGuiInset(); return a.Y end

local function character()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and (char:FindFirstChild("HumanoidRootPart") or (hum and hum.RootPart))
    if hum and root and hum.Health > 0 then return char, hum, root end
    return nil
end

---------------------------------------------------------------- panel
local gui = Instance.new("ScreenGui")
gui.Name = "MacroRecorder"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(230, 176)
frame.Position = UDim2.new(0, 14, 0.3, 0)
frame.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

local function label(text, x, y, w, h, size, bold)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.Position, l.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
    l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
    l.TextSize = size
    l.TextColor3 = Color3.fromRGB(220, 224, 240)
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Top
    l.TextWrapped = true
    l.Text = text
    l.Parent = frame
    return l
end
local function button(text, x, y, w, h, color)
    local b = Instance.new("TextButton")
    b.Position, b.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
    b.BackgroundColor3 = color
    b.BorderSizePixel = 0
    b.Font = Enum.Font.GothamBold
    b.TextSize = 13
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Text = text
    b.Parent = frame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7)
    return b
end

local title = label("Macro Recorder", 10, 7, 210, 18, 14, true)
local recordBtn = button("Record", 10, 30, 66, 32, Color3.fromRGB(200, 60, 70))
local playBtn = button("Play", 82, 30, 66, 32, Color3.fromRGB(60, 150, 90))
local stopBtn = button("Stop", 154, 30, 66, 32, Color3.fromRGB(70, 74, 92))
local loopBtn = button("Loop: OFF", 10, 68, 103, 26, Color3.fromRGB(50, 54, 70))
local driftBtn = button("Fix drift: ON", 117, 68, 103, 26, Color3.fromRGB(50, 54, 70))
local nameBox = Instance.new("TextBox")
nameBox.Position, nameBox.Size = UDim2.fromOffset(10, 100), UDim2.fromOffset(100, 26)
nameBox.BackgroundColor3 = Color3.fromRGB(36, 39, 52)
nameBox.BorderSizePixel = 0
nameBox.Font = Enum.Font.Gotham
nameBox.TextSize = 13
nameBox.TextColor3 = Color3.new(1, 1, 1)
nameBox.PlaceholderText = "name"
nameBox.Text = "macro1"
nameBox.ClearTextOnFocus = false
nameBox.Parent = frame
Instance.new("UICorner", nameBox).CornerRadius = UDim.new(0, 7)
local saveBtn = button("Save", 114, 100, 51, 26, Color3.fromRGB(70, 90, 170))
local loadBtn = button("Load", 169, 100, 51, 26, Color3.fromRGB(70, 90, 170))
local status = label("", 10, 132, 210, 40, 12, false)
status.TextColor3 = Color3.fromRGB(170, 178, 205)
gui.Parent = (gethui and gethui()) or lp:WaitForChild("PlayerGui")

-- dragging by the title area
local drag
connect(frame.InputBegan, function(input)
    if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch)
        and input.Position.Y - frame.AbsolutePosition.Y < 28 then
        drag = { input = input, start = input.Position, pos = frame.Position }
    end
end)
connect(UIS.InputChanged, function(input)
    if drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input == drag.input) then
        local d = input.Position - drag.start
        frame.Position = UDim2.new(drag.pos.X.Scale, drag.pos.X.Offset + d.X, drag.pos.Y.Scale, drag.pos.Y.Offset + d.Y)
    end
end)
connect(UIS.InputEnded, function(input)
    if drag and (input == drag.input or input.UserInputType == Enum.UserInputType.MouseButton1) then drag = nil end
end)

-- is an absolute screen point over this panel?
local function overPanel(x, y)
    local p, s = frame.AbsolutePosition, frame.AbsoluteSize
    local gy = y - inset()
    return x >= p.X - 4 and x <= p.X + s.X + 4 and gy >= p.Y - 4 and gy <= p.Y + s.Y + 4
end
-- is a touch on Roblox's thumbstick or jump button? (movement is recorded separately)
local function onTouchControls(x, y)
    local touchGui = lp:FindFirstChild("PlayerGui") and lp.PlayerGui:FindFirstChild("TouchGui")
    local controls = touchGui and touchGui:FindFirstChild("TouchControlFrame")
    if not controls then return false end
    for _, name in ipairs({ "JumpButton", "ThumbstickFrame", "DynamicThumbstickFrame" }) do
        local g = controls:FindFirstChild(name)
        if g and g:IsA("GuiObject") and g.Visible then
            local p, s = g.AbsolutePosition, g.AbsoluteSize
            for _, gy in ipairs({ y - inset(), y }) do
                if x >= p.X and x <= p.X + s.X and gy >= p.Y and gy <= p.Y + s.Y then return true end
            end
        end
    end
    return false
end

---------------------------------------------------------------- recording
local jumpFlag = false
local function hookJumps()
    local _, hum = character()
    if not hum then return end
    connect(hum.StateChanged, function(_, new)
        if new == Enum.HumanoidStateType.Jumping then jumpFlag = true end
    end)
end
connect(lp.CharacterAdded, function() task.wait(0.5); hookJumps() end)
hookJumps()

local function startRecording()
    local _, _, root = character()
    if not root then statusText = "No character yet"; return end
    rec = { start = os.clock(), frames = {}, events = {}, touchIds = {}, nextTouch = 1,
        ignoredButtons = {}, lastTouchMove = {}, clicks = 0, keys = 0 }
    jumpFlag = false
    mode = "recording"
end

local function stopRecording()
    if not rec then return end
    local duration = os.clock() - rec.start
    if #rec.frames > 1 then
        macro = { duration = duration, frames = rec.frames, events = rec.events, clicks = rec.clicks, keys = rec.keys }
        statusText = string.format("Recorded %.1f s - %d clicks, %d keys", duration, rec.clicks, rec.keys)
    else
        statusText = "Recording too short"
    end
    rec = nil
    mode = "idle"
end

local function sample()
    local _, hum, root = character()
    if not root then return end
    local t = os.clock() - rec.start
    local p, lv = root.Position, root.CFrame.LookVector
    local md = hum.MoveDirection
    local cam = workspace.CurrentCamera
    local cp, cl = cam.CFrame.Position, cam.CFrame.LookVector
    local mx, my = -1, -1
    if UIS.MouseBehavior == Enum.MouseBehavior.Default and not UIS.TouchEnabled then
        local m = UIS:GetMouseLocation()
        mx, my = m.X, m.Y
    end
    rec.frames[#rec.frames + 1] = { round(t), round(p.X), round(p.Y), round(p.Z), round(math.atan2(-lv.X, -lv.Z)),
        round(md.X), round(md.Y), round(md.Z), round(cp.X), round(cp.Y), round(cp.Z),
        round(cl.X), round(cl.Y), round(cl.Z), mx, my, jumpFlag and 1 or 0 }
    jumpFlag = false
end

local function addEvent(e) rec.events[#rec.events + 1] = e end

connect(UIS.InputBegan, function(input, processed)
    if input.KeyCode == Enum.KeyCode.F2 and not processed then
        if mode == "recording" then stopRecording() elseif mode == "idle" then startRecording() end
        return
    elseif input.KeyCode == Enum.KeyCode.F3 and not processed then
        if mode == "idle" then env.MacroRecorder.Play() elseif mode ~= "recording" then env.MacroRecorder.Stop() end
        return
    end
    if mode ~= "recording" or UIS:GetFocusedTextBox() then return end
    local t = round(os.clock() - rec.start)
    local kind = input.UserInputType
    if kind == Enum.UserInputType.Keyboard then
        if IGNORED_KEYS[input.KeyCode] then return end
        addEvent({ t, "k", input.KeyCode.Name, 1 })
        rec.keys += 1
    elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 then
        local b = kind == Enum.UserInputType.MouseButton1 and 0 or 1
        local m = UIS:GetMouseLocation()
        if overPanel(m.X, m.Y) then rec.ignoredButtons[b] = true; return end
        rec.ignoredButtons[b] = nil
        addEvent({ t, "m", b, 1, round(m.X), round(m.Y) })
        rec.clicks += 1
    elseif kind == Enum.UserInputType.Touch then
        local x, y = input.Position.X, input.Position.Y + inset()
        if overPanel(x, y) or onTouchControls(x, y) then return end
        local id = rec.nextTouch
        rec.nextTouch += 1
        rec.touchIds[input] = id
        addEvent({ t, "t", id, 0, round(x), round(y) })
        rec.clicks += 1
    end
end)
connect(UIS.InputChanged, function(input)
    if mode ~= "recording" or input.UserInputType ~= Enum.UserInputType.Touch then return end
    local id = rec.touchIds[input]
    if not id then return end
    local t = os.clock() - rec.start
    if t - (rec.lastTouchMove[id] or -1) < 1 / 30 then return end
    rec.lastTouchMove[id] = t
    addEvent({ round(t), "t", id, 1, round(input.Position.X), round(input.Position.Y + inset()) })
end)
connect(UIS.InputEnded, function(input)
    if mode ~= "recording" then return end
    local t = round(os.clock() - rec.start)
    local kind = input.UserInputType
    if kind == Enum.UserInputType.Keyboard then
        if IGNORED_KEYS[input.KeyCode] or UIS:GetFocusedTextBox() then return end
        addEvent({ t, "k", input.KeyCode.Name, 0 })
    elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 then
        local b = kind == Enum.UserInputType.MouseButton1 and 0 or 1
        if rec.ignoredButtons[b] then rec.ignoredButtons[b] = nil; return end
        local m = UIS:GetMouseLocation()
        addEvent({ t, "m", b, 0, round(m.X), round(m.Y) })
    elseif kind == Enum.UserInputType.Touch then
        local id = rec.touchIds[input]
        if not id then return end
        rec.touchIds[input] = nil
        addEvent({ t, "t", id, 2, round(input.Position.X), round(input.Position.Y + inset()) })
    end
end)

---------------------------------------------------------------- playback
local controls
pcall(function()
    local ps = lp:FindFirstChild("PlayerScripts")
    local pm = ps and ps:FindFirstChild("PlayerModule")
    if pm then controls = require(pm):GetControls() end
end)
local savedCameraType

local function send(e)
    if not VIM then return end
    local held = play.held
    if e[2] == "k" then
        local ok, code = pcall(function() return Enum.KeyCode[e[3]] end)
        if not ok or not code then return end
        pcall(function() VIM:SendKeyEvent(e[4] == 1, code, false, game) end)
        held.keys[e[3]] = (e[4] == 1) and code or nil
    elseif e[2] == "m" then
        local x, y = e[5], e[6]
        if e[4] == 1 and overPanel(x, y) then return end
        pcall(function()
            VIM:SendMouseMoveEvent(x, y, game)
            VIM:SendMouseButtonEvent(x, y, e[3], e[4] == 1, game, 0)
        end)
        held.buttons[e[3]] = (e[4] == 1) and { x, y } or nil
    elseif e[2] == "t" then
        local x, y = e[5], e[6]
        local ok = pcall(function() VIM:SendTouchEvent(e[3], e[4], x, y) end)
        if not ok and e[4] ~= 1 then
            pcall(function() VIM:SendMouseButtonEvent(x, y, 0, e[4] == 0, game, 0) end)
        end
        held.touches[e[3]] = (e[4] ~= 2) and { x, y } or nil
    end
end

local function releaseHeld()
    if not play or not VIM then return end
    for _, code in pairs(play.held.keys) do pcall(function() VIM:SendKeyEvent(false, code, false, game) end) end
    for b, p in pairs(play.held.buttons) do pcall(function() VIM:SendMouseButtonEvent(p[1], p[2], b, false, game, 0) end) end
    for id, p in pairs(play.held.touches) do
        if not pcall(function() VIM:SendTouchEvent(id, 2, p[1], p[2]) end) then
            pcall(function() VIM:SendMouseButtonEvent(p[1], p[2], 0, false, game, 0) end)
        end
    end
    play.held = { keys = {}, buttons = {}, touches = {} }
end

local function restoreControl()
    RunService:UnbindFromRenderStep("MacroRecorderPlayback")
    releaseHeld()
    local cam = workspace.CurrentCamera
    if savedCameraType and cam then cam.CameraType = savedCameraType end
    savedCameraType = nil
    if controls then pcall(function() controls:Enable() end) end
    local _, hum = character()
    if hum then hum:Move(Vector3.zero, false) end
end

local function stopPlayback(message)
    if mode == "idle" or mode == "recording" then return end
    restoreControl()
    play = nil
    mode = "idle"
    statusText = message or "Stopped"
end

local function startFromBeginning()
    local _, hum, root = character()
    if not root then mode = "waiting"; return end
    local f = macro.frames[1]
    local startPos = Vector3.new(f[2], f[3], f[4])
    if settings.fixDrift then
        root.CFrame = CFrame.new(startPos) * CFrame.Angles(0, f[5], 0)
        pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
        mode = "playing"
        play.start, play.frame, play.event = os.clock(), 1, 1
    elseif (root.Position - startPos).Magnitude > 3 then
        mode = "returning"
        play.returnStart = os.clock()
        hum:MoveTo(startPos)
    else
        mode = "playing"
        play.start, play.frame, play.event = os.clock(), 1, 1
    end
end

local function step()
    if not play then return end
    local _, hum, root = character()
    if not root then
        if settings.loop then mode = "waiting"; releaseHeld() else stopPlayback("Stopped - character died") end
        return
    end
    if mode == "waiting" then startFromBeginning(); return end
    if mode == "returning" then
        local f = macro.frames[1]
        local startPos = Vector3.new(f[2], f[3], f[4])
        local flat = (root.Position - startPos) * Vector3.new(1, 0, 1)
        if flat.Magnitude < 3 or os.clock() - play.returnStart > 10 then
            mode = "playing"
            play.start, play.frame, play.event = os.clock(), 1, 1
        else
            hum:Move(flat.Magnitude > 0 and -flat.Unit or Vector3.zero, false)
        end
        return
    end

    local t = os.clock() - play.start
    local frames = macro.frames
    if t > macro.duration then
        releaseHeld()
        if settings.loop then
            play.loops += 1
            startFromBeginning()
        else
            stopPlayback("Finished")
        end
        return
    end

    -- advance to the recorded frame for this moment; replay any jumps passed
    local i = play.frame
    while frames[i + 1] and frames[i + 1][1] <= t do
        i += 1
        if frames[i][17] == 1 then hum.Jump = true end
    end
    play.frame = i
    local a, b = frames[i], frames[i + 1] or frames[i]
    local span = b[1] - a[1]
    local w = span > 0 and math.clamp((t - a[1]) / span, 0, 1) or 0
    local function lerp(k) return a[k] + (b[k] - a[k]) * w end

    -- camera
    local cam = workspace.CurrentCamera
    if cam then
        local cp = Vector3.new(lerp(9), lerp(10), lerp(11))
        local look = Vector3.new(lerp(12), lerp(13), lerp(14))
        if look.Magnitude > 1e-3 then
            cam.CameraType = Enum.CameraType.Scriptable
            cam.CFrame = CFrame.lookAt(cp, cp + look.Unit)
        end
    end

    -- movement: recorded direction, steered back toward the recorded path
    local target = Vector3.new(lerp(2), lerp(3), lerp(4))
    local offset = target - root.Position
    local flat = offset * Vector3.new(1, 0, 1)
    if settings.fixDrift and (flat.Magnitude > SNAP_DISTANCE or math.abs(offset.Y) > 25) then
        root.CFrame = CFrame.new(target) * CFrame.Angles(0, a[5], 0)
        flat = Vector3.zero
    end
    local dir = Vector3.new(lerp(6), 0, lerp(8)) + flat / 4
    if dir.Magnitude > 1 then dir = dir.Unit end
    if dir.Magnitude < 0.05 then dir = Vector3.zero end
    hum:Move(dir, false)

    -- mouse position (PC), then clicks/keys/taps that are due
    if VIM and a[15] >= 0 then
        local mx, my = math.floor(lerp(15) + 0.5), math.floor(lerp(16) + 0.5)
        if mx ~= play.mouseX or my ~= play.mouseY then
            play.mouseX, play.mouseY = mx, my
            pcall(function() VIM:SendMouseMoveEvent(mx, my, game) end)
        end
    end
    local events = macro.events
    while events[play.event] and events[play.event][1] <= t do
        send(events[play.event])
        play.event += 1
    end
end

local function startPlayback()
    if mode ~= "idle" then return end
    if not macro then statusText = "Nothing recorded yet"; return end
    play = { loops = 1, held = { keys = {}, buttons = {}, touches = {} } }
    local cam = workspace.CurrentCamera
    savedCameraType = cam and cam.CameraType
    if controls then pcall(function() controls:Disable() end) end
    mode = "waiting"
    RunService:BindToRenderStep("MacroRecorderPlayback", Enum.RenderPriority.Camera.Value + 1, step)
end

---------------------------------------------------------------- save / load
local function fileName()
    local name = nameBox.Text:gsub("[^%w_%- ]", ""):sub(1, 40)
    if name == "" then name = "macro1" end
    return FOLDER .. "/" .. name .. ".json"
end
local function save()
    if not macro then statusText = "Nothing to save"; return end
    if type(writefile) ~= "function" then statusText = "Your executor can't save files"; return end
    local ok, err = pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(FOLDER) then makefolder(FOLDER) end
        writefile(fileName(), HttpService:JSONEncode({ v = 1, place = game.PlaceId, duration = macro.duration,
            frames = macro.frames, events = macro.events, clicks = macro.clicks, keys = macro.keys }))
    end)
    statusText = ok and ("Saved " .. fileName()) or ("Save failed: " .. tostring(err))
end
local function load()
    if mode ~= "idle" then return end
    if type(readfile) ~= "function" then statusText = "Your executor can't load files"; return end
    local ok, data = pcall(function() return HttpService:JSONDecode(readfile(fileName())) end)
    if ok and type(data) == "table" and type(data.frames) == "table" and #data.frames > 1 then
        macro = { duration = data.duration, frames = data.frames, events = data.events or {},
            clicks = data.clicks or 0, keys = data.keys or 0 }
        statusText = string.format("Loaded %.1f s macro", macro.duration)
        if data.place and data.place ~= game.PlaceId then statusText ..= " (made in another game)" end
    else
        statusText = "No saved macro called that"
    end
end

---------------------------------------------------------------- wiring
local api = {}
api.Play = startPlayback
api.Stop = function()
    if mode == "recording" then stopRecording() else stopPlayback("Stopped") end
end
api.Record = startRecording
api.Unload = function()
    stopPlayback()
    rec = nil
    mode = "idle"
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    gui:Destroy()
    if env.MacroRecorder == api then env.MacroRecorder = nil end
end
env.MacroRecorder = api

connect(recordBtn.Activated, function()
    if mode == "recording" then stopRecording() elseif mode == "idle" then startRecording() end
end)
connect(playBtn.Activated, startPlayback)
connect(stopBtn.Activated, api.Stop)
connect(loopBtn.Activated, function()
    settings.loop = not settings.loop
    loopBtn.Text = settings.loop and "Loop: ON" or "Loop: OFF"
    loopBtn.BackgroundColor3 = settings.loop and Color3.fromRGB(60, 120, 200) or Color3.fromRGB(50, 54, 70)
end)
connect(driftBtn.Activated, function()
    settings.fixDrift = not settings.fixDrift
    driftBtn.Text = settings.fixDrift and "Fix drift: ON" or "Fix drift: OFF"
end)
connect(saveBtn.Activated, save)
connect(loadBtn.Activated, load)

local nextUi = 0
connect(RunService.Heartbeat, function()
    if mode == "recording" and rec then sample() end
    if os.clock() < nextUi then return end
    nextUi = os.clock() + 0.15
    recordBtn.Text = mode == "recording" and "Stop rec" or "Record"
    if mode == "recording" and rec then
        status.Text = string.format("REC %.1f s - %d clicks, %d keys", os.clock() - rec.start, rec.clicks, rec.keys)
    elseif mode == "playing" and play and play.start then
        status.Text = string.format("Playing %.1f / %.1f s%s", math.min(os.clock() - play.start, macro.duration),
            macro.duration, settings.loop and (" (loop " .. play.loops .. ")") or "")
    elseif mode == "returning" then
        status.Text = "Walking back to the start..."
    elseif mode == "waiting" then
        status.Text = "Waiting for your character..."
    else
        status.Text = statusText .. (VIM and "" or "\n(no VirtualInputManager: clicks won't replay)")
    end
end)
print("Macro Recorder loaded: Record, play the game, Stop, then Play.")
