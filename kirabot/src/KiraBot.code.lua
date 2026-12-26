--!native
--!optimize 2
local UiSettings = {
    Width = 520,
    Height = 300,
    StartColor = Color3.fromRGB(125, 78, 35),
    StopColor = Color3.fromRGB(92, 48, 28),
    ShineTime = 1.25,
    ShinePause = 2.0,
}

local function showControls(config)
    local Players = game:GetService('Players')
    local TweenService = game:GetService('TweenService')
    local UserInputService = game:GetService('UserInputService')
    local player = Players.LocalPlayer
    local playerGui = player:WaitForChild('PlayerGui')
    local env = type(getgenv) == 'function' and getgenv() or _G

    for _, name in ipairs({ 'TikiControlsUnload', 'TemplatePanelUnload' }) do
        if type(env[name]) == 'function' then pcall(env[name]) end
    end
    if type(env.TikiOldControlsUnload) == 'function' then pcall(env.TikiOldControlsUnload) end
    for _, name in ipairs({ 'TikiTikiUI', 'LocalBlueBotMenu', 'MatchControls', 'TemplatePanel' }) do
        local old = playerGui:FindFirstChild(name)
        if old then old:Destroy() end
    end

    local function create(className, properties, parent)
        local item = Instance.new(className)
        for name, value in pairs(properties) do item[name] = value end
        item.Parent = parent
        return item
    end

    local screen = create('ScreenGui', {
        Name = 'TikiTikiUI', ResetOnSpawn = false, IgnoreGuiInset = true,
        DisplayOrder = 250, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, playerGui)

    local touch = UserInputService.TouchEnabled
    local scale = create('UIScale', { Scale = 1 }, screen)
    local camera = workspace.CurrentCamera
    local function updateScale()
        camera = workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(1536, 864)
        scale.Scale = math.clamp(math.min(viewport.X / 1536, viewport.Y / 864), touch and 0.75 or 0.55, 1)
    end
    updateScale()

    -- Compact centered KiraBot panel: navy body, blue frame and warm gold trim.
    local panel = create('Frame', {
        Name = 'Controls', AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(config.Width, config.Height),
        BackgroundColor3 = Color3.fromRGB(8, 13, 27), BorderSizePixel = 0,
        Active = false, ClipsDescendants = false, ZIndex = 1,
    }, screen)
    create('UICorner', { CornerRadius = UDim.new(0, 17) }, panel)
    create('UIStroke', { Color = Color3.fromRGB(224, 173, 83), Thickness = 3, Transparency = 0 }, panel)
    create('UIGradient', { Rotation = 35, Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(17, 29, 52)),
        ColorSequenceKeypoint.new(0.55, Color3.fromRGB(6, 11, 24)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 25, 39)),
    }) }, panel)

    local blueFrame = create('Frame', {
        Name = 'BlueFrame', Position = UDim2.fromOffset(7, 7),
        Size = UDim2.new(1, -14, 1, -14), BackgroundTransparency = 1, ZIndex = 2,
    }, panel)
    create('UICorner', { CornerRadius = UDim.new(0, 12) }, blueFrame)
    create('UIStroke', { Color = Color3.fromRGB(48, 117, 190), Thickness = 2, Transparency = 0.08 }, blueFrame)

    local closeButton = create('TextButton', {
        Name = 'Close', Text = '×', Font = Enum.Font.GothamBold, TextSize = 29,
        TextColor3 = Color3.fromRGB(239, 211, 157), BackgroundColor3 = Color3.fromRGB(17, 27, 43),
        BorderSizePixel = 0, Position = UDim2.new(1, -43, 0, 13), Size = UDim2.fromOffset(29, 29), ZIndex = 8,
    }, panel)
    create('UICorner', { CornerRadius = UDim.new(0, 7) }, closeButton)
    create('UIStroke', { Color = Color3.fromRGB(62, 126, 190), Thickness = 1.4 }, closeButton)

    local title = create('TextLabel', {
        Name = 'Title', BackgroundTransparency = 1,
        Position = UDim2.fromOffset(24, 16), Size = UDim2.new(1, -88, 0, 42),
        Text = 'K Kira bot', TextXAlignment = Enum.TextXAlignment.Left,
        Font = Enum.Font.GothamBlack, TextSize = 29,
        TextColor3 = Color3.fromRGB(245, 220, 171), TextStrokeColor3 = Color3.fromRGB(112, 75, 38),
        TextStrokeTransparency = 0.55, Active = true, ZIndex = 5,
    }, panel)

    create('Frame', {
        Name = 'TitleLine', Position = UDim2.fromOffset(24, 62), Size = UDim2.new(1, -48, 0, 1),
        BackgroundColor3 = Color3.fromRGB(51, 112, 171), BackgroundTransparency = 0.15,
        BorderSizePixel = 0, ZIndex = 4,
    }, panel)

    local portraitFrame = create('Frame', {
        Name = 'PortraitFrame', Position = UDim2.fromOffset(25, 82), Size = UDim2.fromOffset(145, 174),
        BackgroundColor3 = Color3.fromRGB(13, 24, 40), BorderSizePixel = 0, ZIndex = 4,
    }, panel)
    create('UICorner', { CornerRadius = UDim.new(0, 11) }, portraitFrame)
    create('UIStroke', { Color = Color3.fromRGB(211, 164, 83), Thickness = 2 }, portraitFrame)

    local portrait = create('ImageLabel', {
        Name = 'Portrait', BackgroundTransparency = 1,
        Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -10),
        Image = '', ScaleType = Enum.ScaleType.Crop, ZIndex = 5,
    }, portraitFrame)
    create('UICorner', { CornerRadius = UDim.new(0, 8) }, portrait)
    task.spawn(function()
        local ok, content = pcall(function()
            return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size420x420)
        end)
        if ok and portrait.Parent then portrait.Image = content end
    end)

    create('TextLabel', {
        Name = 'BotCaption', BackgroundTransparency = 1,
        Position = UDim2.fromOffset(190, 91), Size = UDim2.new(1, -215, 0, 24),
        Text = 'AUTONOMOUS CONTROL', TextXAlignment = Enum.TextXAlignment.Left,
        Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.fromRGB(126, 174, 211), ZIndex = 5,
    }, panel)

    local statusLabel = create('TextLabel', {
        Name = 'BotStatus', BackgroundTransparency = 1,
        Position = UDim2.fromOffset(190, 115), Size = UDim2.new(1, -215, 0, 34),
        Text = '', TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true, TextTruncate = Enum.TextTruncate.AtEnd,
        Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Color3.fromRGB(151, 207, 166), ZIndex = 5,
    }, panel)

    local startStop = create('TextButton', {
        Name = 'StartStop', Text = '▶  START',
        Font = Enum.Font.GothamBlack, TextSize = 29, TextColor3 = Color3.fromRGB(255, 231, 184),
        BackgroundColor3 = config.StartColor, BorderSizePixel = 0,
        Position = UDim2.fromOffset(190, 157), Size = UDim2.new(1, -225, 0, 75),
        AutoButtonColor = true, ZIndex = 5,
    }, panel)
    create('UICorner', { CornerRadius = UDim.new(0, 12) }, startStop)
    create('UIStroke', { Color = Color3.fromRGB(230, 185, 107), Thickness = 2 }, startStop)
    create('UIGradient', { Rotation = 90, Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(157, 111, 58)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(104, 67, 35)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(72, 47, 29)),
    }) }, startStop)

    local shine = create('Frame', {
        Name = 'Shine', Position = UDim2.fromScale(-0.45, 0), Size = UDim2.fromScale(0.4, 1),
        BackgroundColor3 = Color3.fromRGB(255, 242, 210), BackgroundTransparency = 0.82,
        BorderSizePixel = 0, ZIndex = 6,
    }, startStop)
    create('UICorner', { CornerRadius = UDim.new(0, 12) }, shine)
    create('UIGradient', { Rotation = 0, Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.12), NumberSequenceKeypoint.new(1, 1),
    }) }, shine)
    local sweep = TweenService:Create(shine, TweenInfo.new(config.ShineTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
        { Position = UDim2.fromScale(1.05, 0) })

    create('TextLabel', {
        Name = 'MenuFooter', BackgroundTransparency = 1,
        Position = UDim2.fromOffset(190, 239), Size = UDim2.new(1, -215, 0, 18),
        Text = touch and 'DRAG THE TITLE TO MOVE' or 'F4 PRACTICE • F6 START / STOP • F7 UNLOAD • F8 HIDE',
        TextXAlignment = Enum.TextXAlignment.Center,
        Font = Enum.Font.GothamMedium, TextSize = 10, TextColor3 = Color3.fromRGB(120, 147, 171), ZIndex = 5,
    }, panel)

    local unloadButton = create('TextButton', {
        Name = 'Unload', Text = 'UNLOAD', Font = Enum.Font.GothamBold, TextSize = 11,
        TextColor3 = Color3.fromRGB(239, 211, 157), BackgroundColor3 = Color3.fromRGB(17, 27, 43),
        BorderSizePixel = 0, Position = UDim2.fromOffset(399, 261), Size = UDim2.fromOffset(86, 24), ZIndex = 5,
    }, panel)
    create('UICorner', { CornerRadius = UDim.new(0, 7) }, unloadButton)
    create('UIStroke', { Color = Color3.fromRGB(62, 126, 190), Thickness = 1.4 }, unloadButton)

    local practiceButton = create('TextButton', {
        Name = 'Practice', Text = 'PRACTICE: OFF', Font = Enum.Font.GothamBold, TextSize = 11,
        TextColor3 = Color3.fromRGB(239, 211, 157), BackgroundColor3 = Color3.fromRGB(17, 27, 43),
        BorderSizePixel = 0, Position = UDim2.fromOffset(190, 261), Size = UDim2.fromOffset(170, 24), ZIndex = 5,
    }, panel)
    create('UICorner', { CornerRadius = UDim.new(0, 7) }, practiceButton)
    create('UIStroke', { Color = Color3.fromRGB(62, 126, 190), Thickness = 1.4 }, practiceButton)

    local openButton = create('TextButton', {
        Name = 'OpenKiraMenu', Text = 'K', Font = Enum.Font.GothamBlack, TextSize = 25,
        TextColor3 = Color3.fromRGB(245, 220, 171), BackgroundColor3 = Color3.fromRGB(12, 21, 37),
        BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0),
        Size = UDim2.fromOffset(52, 52), Visible = false, ZIndex = 20,
    }, screen)
    create('UICorner', { CornerRadius = UDim.new(1, 0) }, openButton)
    create('UIStroke', { Color = Color3.fromRGB(224, 173, 83), Thickness = 2 }, openButton)

    local active = true
    local connections = {}
    local function listen(signal, handler)
        local connection = signal:Connect(handler)
        connections[#connections + 1] = connection
    end
    local function botIsRunning()
        local getState = env.TikiBotIsRunning
        if type(getState) ~= 'function' then return false end
        local ok, result = pcall(getState)
        return ok and result == true
    end
    local IDLE, PLAYING = Color3.fromRGB(126, 174, 211), Color3.fromRGB(151, 207, 166)
    local WAITING, PROBLEM = Color3.fromRGB(240, 196, 110), Color3.fromRGB(236, 124, 104)
    local function botStatus(running)
        local ok, text = pcall(env.TikiBotGetStatus)
        if not ok then return 'Bot is not loaded', PROBLEM end
        if not env.TikiBotIsReady() then return text, WAITING end
        if not running then return 'System ready', IDLE end
        text = text:match('^ON %S+ (.*)') or text
        if text:find('^Playing') then return text, PLAYING end
        if text:find('^Data error') or text:find('^COMPUTE') then return text, PROBLEM end
        return text, WAITING
    end
    local function practiceMode()
        local ok, mode = pcall(function()
            return env.TikiBotIsMustyPractice() and 'MUSTY' or env.TikiBotIsFlipResetPractice() and 'FLIP RESET'
        end)
        return ok and mode or nil
    end
    local function updateButton()
        if not active then return end
        local running = botIsRunning()
        local text, color = botStatus(running)
        startStop.Text = running and '■  STOP' or '▶  START'
        startStop.BackgroundColor3 = running and config.StopColor or config.StartColor
        statusLabel.Text = '●  ' .. text
        statusLabel.TextColor3 = color
        local practising = practiceMode()
        practiceButton.Text = 'PRACTICE: ' .. (practising or 'OFF')
        practiceButton.BackgroundColor3 = practising and config.StopColor or Color3.fromRGB(17, 27, 43)
    end
    local function togglePractice()
        local mode = practiceMode()
        pcall(function()
            env.TikiBotSetFlipResetPractice(mode == 'MUSTY')
            env.TikiBotSetMustyPractice(mode == nil)
        end)
        updateButton()
    end
    local function setBotRunning(on)
        local setState = env.TikiBotSetRunning
        if type(setState) ~= 'function' then warn('[KIRABOT] Bot is not ready'); return end
        local ok, result = pcall(setState, on)
        if not ok or result == false then warn('[KIRABOT] Could not change bot state') end
        updateButton()
    end
    local function unload(fromDestroy)
        if not active then return end
        active = false
        pcall(function() sweep:Cancel() end)
        for _, connection in ipairs(connections) do connection:Disconnect() end
        table.clear(connections)
        if env.TikiControlsUnload == unload then env.TikiControlsUnload = nil end
        if env.TikiOldControlsUnload == unload then env.TikiOldControlsUnload = nil end
        if not fromDestroy and screen.Parent then screen:Destroy() end
    end
    env.TikiControlsUnload, env.TikiOldControlsUnload = unload, unload
    listen(screen.Destroying, function() unload(true) end)
    local function unloadAll()
        pcall(env.TikiBotUnload)
        unload()
    end
    local function show(open)
        panel.Visible, openButton.Visible = open, not open
    end
    -- Moves target with the mouse or a finger. The returned function tells whether the last press was a drag.
    local function draggable(handle, target)
        local Kind = Enum.UserInputType
        local press, from, origin
        local moved = false
        listen(handle.InputBegan, function(input)
            if input.UserInputType == Kind.MouseButton1 or input.UserInputType == Kind.Touch then
                press, from, origin, moved = input, input.Position, target.Position, false
            end
        end)
        listen(UserInputService.InputChanged, function(input)
            if not press or (input ~= press and not (press.UserInputType == Kind.MouseButton1 and input.UserInputType == Kind.MouseMovement)) then return end
            local delta = input.Position - from
            moved = moved or delta.Magnitude > 6
            if moved then target.Position = origin + UDim2.fromOffset(delta.X / scale.Scale, delta.Y / scale.Scale) end
        end)
        listen(UserInputService.InputEnded, function(input)
            if press and (input == press or (input.UserInputType == Kind.MouseButton1 and press.UserInputType == Kind.MouseButton1)) then press = nil end
        end)
        return function() return moved end
    end
    draggable(title, panel)
    local openWasDragged = draggable(openButton, openButton)
    listen(startStop.Activated, function() setBotRunning(not botIsRunning()) end)
    listen(closeButton.Activated, function() show(false) end)
    listen(openButton.Activated, function() if not openWasDragged() then show(true) end end)
    listen(unloadButton.Activated, unloadAll)
    listen(practiceButton.Activated, togglePractice)
    listen(UserInputService.InputBegan, function(input, processed)
        if processed or UserInputService:GetFocusedTextBox() then return end
        if input.KeyCode == Enum.KeyCode.F6 then setBotRunning(not botIsRunning())
        elseif input.KeyCode == Enum.KeyCode.F7 then unloadAll()
        elseif input.KeyCode == Enum.KeyCode.F8 then show(not panel.Visible)
        elseif input.KeyCode == Enum.KeyCode.F4 then togglePractice() end
    end)

    updateButton()
    task.spawn(function()
        while active and screen.Parent do
            if panel.Visible then shine.Position = UDim2.fromScale(-0.45, 0); sweep:Play(); task.wait(config.ShineTime + 0.05) end
            task.wait(config.ShinePause)
        end
    end)
    task.spawn(function()
        while active and screen.Parent do updateScale(); updateButton(); task.wait(0.35) end
    end)
end

local Players = game:GetService('Players')
local RunService = game:GetService('RunService')
local UIS = game:GetService('UserInputService')
local RS = game:GetService('ReplicatedStorage')
local LP = Players.LocalPlayer
local env = type(getgenv) == 'function' and getgenv() or _G

for _, name in ipairs({ 'TikiEngineUnload', 'TemplateEngineUnload' }) do
    if type(env[name]) == 'function' then
        pcall(env[name])
    end
end

-- Earlier versions of this script leave their 34 MB of model text here.
env.TikiBotWeightsProvider = nil

local TURBO_SOCCER = 101880234193261
local TICK_TIME = 1 / 120
-- The network looks at the game every 8 physics ticks and its action starts 7 ticks after the look.
-- Those are the defaults of the training framework this network matches. In simulated matches
-- 6 ticks play equally well; acting earlier or later than that loses.
local TICK_SKIP = 8
local ACTION_DELAY = 7
-- A decision that is not ready when it is due gets finished on the spot if it needs less than this.
local RUSH_LIMIT = 0.03
local HISTORY = 128

-- The networks are files of their own. They are downloaded once and then kept in the executor's workspace folder.
local MODEL_URL = 'https://raw.githubusercontent.com/allo-wq/Claude/refs/heads/claude/tender-franklin-4wqmlj/kirabot/'
local WOLVOT = {
    url = MODEL_URL .. 'Wolvot.model', file = 'Wolvot-@Wolvot_ID@.model', megabytes = 11,
    bytes = @Wolvot_BYTES@, sum = @Wolvot_SUM@,
    sizes = {109, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 90},
}
local KIRA = {
    url = MODEL_URL .. 'KiraBot.model', file = 'KiraBot-@KiraBot_ID@.model', megabytes = 4,
    bytes = @KiraBot_BYTES@, sum = @KiraBot_SUM@,
    sizes = {109, 512, 512, 512, 512, 1024, 512, 512, 512, 512, 90},
}
-- Wolvot's share of a decision in 2v2 and 3v3, Kira's network has the rest. See README.md for the simulated matches.
local DOUBLES_SHARE, TRIPLES_SHARE = 0.7, 0.3
-- Its share in matches until somebody touches the ball at a kickoff. Alone it waits and lets the opponent go first.
local KICKOFF_SHARE = 0.3

local alive, enabled, ready = true, false, false

local connections = {}
local gui = Instance.new('ScreenGui')
gui.Name = 'TikiEngineSession'
gui.ResetOnSpawn = false
gui.Parent = LP:WaitForChild('PlayerGui')

local message = 'Loading model...'

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end
local function status(value)
    message = value
end

env.TikiBotGetStatus = function()
    return message
end
env.TikiBotIsReady = function()
    return alive and ready
end
env.TikiBotIsRunning = function()
    return alive and enabled
end

local action, decision
local nextTick, lastProgress, lastTick = 0, 0, nil
local lastResyncAttempt, lastObservedPhase = 0, nil
local workTime, onTime = 0.004, 1
local actionStarted = 0
local newestTick = -1
local sentTick, sentAction = {}, {}
local MAX_ACTION_AGE = 0.5
local typing = UIS:GetFocusedTextBox() ~= nil
local attachedAt = 0

local function actionFresh(now)
    return action ~= nil and actionStarted > 0 and now - actionStarted <= MAX_ACTION_AGE
end

local identity, arenaIdentity, carIdentity
local centered = false
local previous = {
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
}
local P, Input, Prediction, refreshGame
local Controller
local lastMatchSnapshotAt, matchProgress, lastReadAt = 0, 0, 0

local function waitState()
    if lastMatchSnapshotAt > 0 and os.clock() - lastMatchSnapshotAt < 30 then
        return 'Waiting for round'
    end

    return 'Waiting for match'
end

env.TikiBotGetWaitState = function()
    if not alive then
        return 'WAITING FOR MATCH'
    end

    return waitState() == 'Waiting for round' and 'WAITING FOR ROUND' or 'WAITING FOR MATCH'
end

local blocked = false
local hooked = {}
local errorAt = 0
local failure, failureAt = nil, -math.huge

-- In free play the bot writes into the game's own input table. This clears what it left there.
local heldControls

-- The musty flick that is being prepared or flown, see Musty below.
local flick = {flying = false, watched = 0, rest = 0, tick = -1}
-- Musty practice: in free play the ball is put in front of the car again and again.
local practice = {on = false, setup = 0, pause = 0, jumps = 0, hits = 0}
-- Flip reset practice: the ball is popped up above the car, and Kira's network flies up to it.
local resets = {on = false, pause = 0, setups = 0, done = 0, air = 0}

local function releaseControls()
    local controls = heldControls

    if controls then
        heldControls = nil
        controls.throttle, controls.steer, controls.pitch, controls.yaw, controls.roll = 0, 0, 0, 0, 0
        controls.jump, controls.boost, controls.handbrake = false, false, false
    end
end
local function reset()
    releaseControls()

    action = nil
    decision = nil
    nextTick = 0
    actionStarted = 0
    newestTick = -1
    flick.flying, flick.watched, flick.rest = false, 0, 0
    practice.setup, practice.pause, practice.placed = 0, 0, nil
    resets.pause, resets.placed, resets.air = 0, nil, 0

    for i = 1, 8 do
        previous[i] = 0
    end
end

connect(UIS.TextBoxFocused, function()
    typing = true

    reset()
end)
connect(UIS.TextBoxFocusReleased, function()
    typing = UIS:GetFocusedTextBox() ~= nil

    reset()
end)

local manualOverride = false

local function setManualOverride(value)
    if not alive then
        return false
    end

    local nextValue = value == true

    if manualOverride ~= nextValue then
        manualOverride = nextValue

        reset()
        status(enabled and (manualOverride and 'ON - MANUAL CONTROL' or ('ON - ' .. waitState())) or 'OFF')
    end

    return true
end

env.TikiBotSetManualOverride = setManualOverride
env.TikiBotSetMustyPractice = function(value)
    if not alive then
        return false
    end

    practice.on, practice.failed = value == true, nil
    practice.setup, practice.pause, practice.placed = 0, 0, nil
    practice.jumps, practice.hits = 0, 0
    resets.on = resets.on and not practice.on

    return true
end
env.TikiBotSetFlipResetPractice = function(value)
    if not alive then
        return false
    end

    resets.on, resets.failed = value == true, nil
    resets.pause, resets.placed, resets.air = 0, nil, 0
    resets.setups, resets.done = 0, 0

    if resets.on then
        practice.on, practice.failed = false, nil
        flick.flying, flick.watched, flick.rest = false, 0, 0
    end

    return true
end
env.TikiBotIsFlipResetPractice = function()
    return alive and resets.on
end
env.TikiBotIsMustyPractice = function()
    return alive and practice.on
end
env.TikiBotIsManualOverride = function()
    return alive and manualOverride
end

local unload

unload = function()
    if not alive then
        return
    end

    alive = false
    enabled = false

    reset()

    for _, c in connections do
        c:Disconnect()
    end

    for i = #hooked, 1, -1 do
        local h = hooked[i]

        if h.object[h.key] == h.wrapper then
            h.object[h.key] = h.original
        end
    end

    table.clear(hooked)

    if env.TikiEngineUnload == unload then
        env.TikiEngineUnload = nil
    end
    if env.TikiBotUnload == unload then
        env.TikiBotUnload = nil
    end

    env.TikiBotSetRunning = nil
    env.TikiBotGetStatus = nil
    env.TikiBotIsReady = nil
    env.TikiBotIsRunning = nil
    env.TikiBotSetManualOverride = nil
    env.TikiBotIsManualOverride = nil
    env.TikiBotSetMustyPractice = nil
    env.TikiBotIsMustyPractice = nil
    env.TikiBotSetFlipResetPractice = nil
    env.TikiBotIsFlipResetPractice = nil
    env.TikiBotGetWaitState = nil

    gui:Destroy()
end
env.TikiEngineUnload = unload

local neutralUntil = 0

local function neutralInput(controls)
    if type(controls) ~= 'table' then
        return controls
    end

    local out = table.clone(controls)

    out.throttle = 0
    out.steer = 0
    out.pitch = 0
    out.yaw = 0
    out.roll = 0
    out.jump = false
    out.boost = false
    out.handbrake = false

    return out
end
local function setBotEnabled(value)
    if not alive then
        return false
    end

    enabled = value == true

    reset()

    neutralUntil = enabled and 0 or (os.clock() + 0.4)

    status(enabled and (manualOverride and 'ON - MANUAL CONTROL' or ('ON \u{b7} ' .. waitState())) or 'OFF')

    return true
end

env.TikiBotSetRunning = setBotEnabled
env.TikiBotUnload = unload

connect(gui.Destroying, unload)

local function startBot()
    local wolvot, kira

    while alive do
        local connectionStart = #connections
        local ok, err = xpcall(function()
            assert(type(vector) == 'table' and type(vector.create) == 'function', 'This runner needs Luau vector support')
            assert(type(buffer) == 'table' and type(buffer.readf32) == 'function', 'This runner needs Luau buffer support')

            local Policy = (function()
                local Policy = {}

                Policy.__index = Policy

                local create, zero = vector.create, vector.zero

                Policy.actions = {}

                for _, throttle in {
                    -1,
                    0,
                    1,
                } do
                    for _, steer in {
                        -1,
                        0,
                        1,
                    } do
                        for _, boost in {0, 1} do
                            for _, brake in {0, 1} do
                                if boost == 0 or throttle == 1 then
                                    table.insert(Policy.actions, {
                                        throttle,
                                        steer,
                                        0,
                                        steer,
                                        0,
                                        0,
                                        boost,
                                        brake,
                                    })
                                end
                            end
                        end
                    end
                end
                for _, pitch in {
                    -1,
                    0,
                    1,
                } do
                    for _, yaw in {
                        -1,
                        0,
                        1,
                    } do
                        for _, roll in {
                            -1,
                            0,
                            1,
                        } do
                            for _, jump in {0, 1} do
                                for _, boost in {0, 1} do
                                    if not (jump == 1 and yaw ~= 0) and not (pitch == 0 and roll == 0 and jump == 0) then
                                        table.insert(Policy.actions, {
                                            boost,
                                            yaw,
                                            pitch,
                                            yaw,
                                            roll,
                                            jump,
                                            boost,
                                            (jump == 1 and (pitch ~= 0 or yaw ~= 0 or roll ~= 0)) and 1 or 0,
                                        })
                                    end
                                end
                            end
                        end
                    end
                end

                assert(#Policy.actions == 90, 'Invalid action table')

                -- The weights come as base64 text of big-endian 32-bit floats.
                function Policy.decode(text, model, checkpoint)
                    local alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
                    local first, second, third, fourth = table.create(128, 0), table.create(128, 0), table.create(128, 0), table.create(128, 0)

                    for value = 0, 63 do
                        local code = string.byte(alphabet, value + 1)

                        first[code], second[code], third[code], fourth[code] = value * 262144, value * 4096, value * 64, value
                    end

                    local bytes, offset, sum = buffer.create(model.bytes), 0, 0
                    local byte, write = string.byte, buffer.writeu32
                    local bor, lshift, rshift, swap = bit32.bor, bit32.lshift, bit32.rshift, bit32.byteswap

                    for line in string.gmatch(text, '[^\r\n]+') do
                        for i = 1, #line, 16 do
                            local a, b, c, d, e, f, g, h, j, k, l, m, n, o, p, q = byte(line, i, i + 15)
                            local one = first[a] + second[b] + third[c] + fourth[d]
                            local two = first[e] + second[f] + third[g] + fourth[h]
                            local three = first[j] + second[k] + third[l] + fourth[m]
                            local four = first[n] + second[o] + third[p] + fourth[q]

                            local x, y, z = bor(lshift(one, 8), rshift(two, 16)), bor(lshift(two, 16), rshift(three, 8)), bor(lshift(three, 24), four)

                            write(bytes, offset, swap(x))
                            write(bytes, offset + 4, swap(y))
                            write(bytes, offset + 8, swap(z))

                            sum += x + y + z
                            offset += 12
                        end

                        checkpoint('Unpacking model', offset / model.bytes)
                    end

                    assert(offset == model.bytes and sum == model.sum, 'Model data is damaged')

                    return bytes
                end
                -- One column of weights per input, three outputs per vector. Most inputs of a
                -- layer are zero, and a column that belongs to a zero input is never touched.
                function Policy.load(text, model, checkpoint)
                    local bytes = Policy.decode(text, model, checkpoint)
                    local sizes = model.sizes
                    local layers, offset = {}, 0
                    local values = table.create(1024, 0)

                    for index = 1, #sizes - 1 do
                        local inputs, outputs = sizes[index], sizes[index + 1]
                        local groups, blocks = math.ceil(outputs / 3), math.ceil(outputs / 32)

                        local function pack()
                            local packed = table.create(groups)

                            for group = 1, groups do
                                local row = group * 3

                                packed[group] = create(values[row - 2], row - 1 <= outputs and values[row - 1] or 0, row <= outputs and values[row] or 0)
                            end

                            return packed
                        end
                        local function packNext()
                            for row = 1, outputs do
                                values[row] = buffer.readf32(bytes, offset + (row - 1) * 4)
                            end

                            offset += outputs * 4

                            return pack()
                        end

                        local layer = {
                            outputs = outputs,
                            groups = groups,
                            columns = table.create(inputs),
                            y = table.create(groups, zero),
                        }

                        -- One byte per weight, and every 32 weights share a scale. See build.py.
                        for input = 1, inputs do
                            local at = offset + blocks * 2 - 1

                            for block = 0, blocks - 1 do
                                local code = buffer.readu16(bytes, offset + block * 2)
                                local scale = (2048 + code % 2048) * 2 ^ (code // 2048 - 36)

                                for row = block * 32 + 1, math.min(block * 32 + 32, outputs) do
                                    values[row] = buffer.readi8(bytes, at + row) * scale
                                end
                            end

                            layer.columns[input] = pack()
                            offset += blocks * 2 + outputs

                            checkpoint('Preparing network', (index - 1 + input / inputs) / (#sizes - 1))
                        end

                        layer.bias = packNext()

                        if index < #sizes - 1 then
                            layer.gain = packNext()
                            layer.shift = packNext()
                        end

                        layers[index] = layer
                    end

                    assert(model.bytes - offset < 12, 'Model layout mismatch')

                    return setmetatable({
                        layers = layers,
                        columns = table.create(1024),
                        values = table.create(1024),
                    }, Policy)
                end

                -- y += column * value for 16, 4 or 1 inputs at once. Unrolled because these loops are nearly all of the work.
                -- The types matter where --!native is supported: without them native code is slower than the interpreter.
                local function add16(y: {vector}, groups: number, c: {{vector}}, v: {number}, i: number)
                    local c1, c2, c3, c4, c5, c6, c7, c8 = c[i], c[i + 1], c[i + 2], c[i + 3], c[i + 4], c[i + 5], c[i + 6], c[i + 7]
                    local c9, c10, c11, c12, c13, c14, c15, c16 = c[i + 8], c[i + 9], c[i + 10], c[i + 11], c[i + 12], c[i + 13], c[i + 14], c[i + 15]
                    local v1, v2, v3, v4, v5, v6, v7, v8 = v[i], v[i + 1], v[i + 2], v[i + 3], v[i + 4], v[i + 5], v[i + 6], v[i + 7]
                    local v9, v10, v11, v12, v13, v14, v15, v16 = v[i + 8], v[i + 9], v[i + 10], v[i + 11], v[i + 12], v[i + 13], v[i + 14], v[i + 15]

                    for g = 1, groups do
                        y[g] = y[g] + c1[g] * v1 + c2[g] * v2 + c3[g] * v3 + c4[g] * v4
                            + c5[g] * v5 + c6[g] * v6 + c7[g] * v7 + c8[g] * v8
                            + c9[g] * v9 + c10[g] * v10 + c11[g] * v11 + c12[g] * v12
                            + c13[g] * v13 + c14[g] * v14 + c15[g] * v15 + c16[g] * v16
                    end
                end
                local function add4(y: {vector}, groups: number, c: {{vector}}, v: {number}, i: number)
                    local c1, c2, c3, c4 = c[i], c[i + 1], c[i + 2], c[i + 3]
                    local v1, v2, v3, v4 = v[i], v[i + 1], v[i + 2], v[i + 3]

                    for g = 1, groups do
                        y[g] = y[g] + c1[g] * v1 + c2[g] * v2 + c3[g] * v3 + c4[g] * v4
                    end
                end
                local function add1(y: {vector}, groups: number, c: {{vector}}, v: {number}, i: number)
                    local c1, v1 = c[i], v[i]

                    for g = 1, groups do
                        y[g] = y[g] + c1[g] * v1
                    end
                end

                function Policy:forward(observation, checkpoint)
                    assert(#observation == 109, 'Expected 109 observations')

                    local layers, columns, values = self.layers, self.columns, self.values
                    local count = 0

                    for i, value in observation do
                        if value ~= 0 then
                            count += 1
                            columns[count] = layers[1].columns[i]
                            values[count] = value
                        end
                    end

                    for index, layer in layers do
                        local y: {vector}, groups: number, outputs: number = layer.y, layer.groups, layer.outputs
                        local i = 1

                        table.move(layer.bias, 1, groups, 1, y)

                        while i + 15 <= count do
                            add16(y, groups, columns, values, i)

                            i += 16

                            checkpoint()
                        end
                        while i + 3 <= count do
                            add4(y, groups, columns, values, i)

                            i += 4
                        end
                        while i <= count do
                            add1(y, groups, columns, values, i)

                            i += 1
                        end

                        checkpoint()

                        local following = layers[index + 1]

                        if following then
                            local sum, squares = zero, zero

                            for g = 1, groups do
                                sum += y[g]
                            end

                            local mean = (sum.x + sum.y + sum.z) / outputs
                            local center = create(mean, mean, mean)

                            for g = 1, groups do
                                local d = y[g] - center

                                squares += d * d
                            end

                            -- The last vector can hold unused zeros, which must not count towards the variance.
                            local unused = (groups * 3 - outputs) * mean * mean
                            local inv = 1 / math.sqrt((squares.x + squares.y + squares.z - unused) / outputs + 1e-5)
                            local gain: {vector}, shift: {vector}, nextColumns = layer.gain, layer.shift, following.columns

                            count = 0

                            for g = 1, groups do
                                local z = (y[g] - center) * inv * gain[g] + shift[g]
                                local a, b, c = z.x, z.y, z.z

                                if a > 0 then
                                    count += 1
                                    columns[count] = nextColumns[g * 3 - 2]
                                    values[count] = a
                                end
                                if b > 0 then
                                    count += 1
                                    columns[count] = nextColumns[g * 3 - 1]
                                    values[count] = b
                                end
                                if c > 0 then
                                    count += 1
                                    columns[count] = nextColumns[g * 3]
                                    values[count] = c
                                end
                            end
                        end
                    end

                    local logits = table.create(90)

                    for g, v in layers[#layers].y do
                        logits[g * 3 - 2], logits[g * 3 - 1], logits[g * 3] = v.x, v.y, v.z
                    end

                    return logits
                end
                function Policy.allowed(index, flags)
                    local a = Policy.actions[index]

                    if not flags.boost and a[7] == 1 then
                        return false
                    end
                    if flags.turtle then
                        return index > 24 or (a[1] == 0 and a[7] == 0)
                    elseif flags.ground then
                        if index > 24 and (a[6] == 0 or a[3] ~= 0 or a[5] ~= 0) then
                            return false
                        end
                        if not flags.jump and a[6] == 1 then
                            return false
                        end
                    else
                        if index <= 24 and not (a[8] == 0 and a[1] == a[7]) then
                            return false
                        end
                        if (not flags.flip or flags.flipping) and a[6] == 1 then
                            return false
                        end
                    end

                    return true
                end
                function Policy.select(logits, flags)
                    local best, value = nil, -math.huge

                    for i = 1, 90 do
                        local v = logits[i]

                        assert(v == v and math.abs(v) < math.huge, 'Non-finite model output')

                        if Policy.allowed(i, flags) and v > value then
                            best, value = i, v
                        end
                    end

                    if not best then
                        for i = 1, 24 do
                            if logits[i] > value then
                                best, value = i, logits[i]
                            end
                        end
                    end

                    return best, Policy.actions[best]
                end

                return Policy
            end)()

            Controller = (function()
                local Controller = {}

                -- Spreads the rest of a decision evenly over the frames left before it is due.
                function Controller.budget(workLeft, ticksLeft, dt)
                    local frames = math.max(1, math.ceil(ticksLeft * TICK_TIME / dt))

                    return math.clamp(workLeft * 1.15 / frames, 0.0005, math.max(0.008, dt * 0.5))
                end

                return Controller
            end)()

            local Observation = (function()
                local Observation = {}

                Observation.locations = {
                    {
                        0,
                        -4240,
                        70,
                    },
                    {
                        -1792,
                        -4184,
                        70,
                    },
                    {
                        1792,
                        -4184,
                        70,
                    },
                    {
                        -3072,
                        -4096,
                        73,
                    },
                    {
                        3072,
                        -4096,
                        73,
                    },
                    {
                        -940,
                        -3308,
                        70,
                    },
                    {
                        940,
                        -3308,
                        70,
                    },
                    {
                        0,
                        -2816,
                        70,
                    },
                    {
                        -3584,
                        -2484,
                        70,
                    },
                    {
                        3584,
                        -2484,
                        70,
                    },
                    {
                        -1788,
                        -2300,
                        70,
                    },
                    {
                        1788,
                        -2300,
                        70,
                    },
                    {
                        -2048,
                        -1036,
                        70,
                    },
                    {
                        0,
                        -1024,
                        70,
                    },
                    {
                        2048,
                        -1036,
                        70,
                    },
                    {
                        -3584,
                        0,
                        73,
                    },
                    {
                        -1024,
                        0,
                        70,
                    },
                    {1024, 0, 70},
                    {3584, 0, 73},
                    {
                        -2048,
                        1036,
                        70,
                    },
                    {0, 1024, 70},
                    {2048, 1036, 70},
                    {
                        -1788,
                        2300,
                        70,
                    },
                    {1788, 2300, 70},
                    {
                        -3584,
                        2484,
                        70,
                    },
                    {3584, 2484, 70},
                    {0, 2816, 70},
                    {
                        -940,
                        3310,
                        70,
                    },
                    {940, 3308, 70},
                    {
                        -3072,
                        4096,
                        73,
                    },
                    {3072, 4096, 73},
                    {
                        -1792,
                        4184,
                        70,
                    },
                    {1792, 4184, 70},
                    {0, 4240, 70},
                }

                local function append(o, v, scale, invert)
                    local sign = invert and -scale or scale

                    o[#o + 1] = v.x * sign
                    o[#o + 1] = v.y * sign
                    o[#o + 1] = v.z * scale
                end
                local function localVec(o, v, rotation, scale)
                    o[#o + 1] = vector.dot(v, rotation.forward) * scale
                    o[#o + 1] = vector.dot(v, rotation.right) * scale
                    o[#o + 1] = vector.dot(v, rotation.up) * scale
                end

                function Observation.flags(st)
                    local ground = st.isOnGround == true
                    local jumped = st.hasJumped == true
                    local used = st.hasDoubleJumped == true or st.hasFlipped == true
                    local timer = st.airTimeSinceJump

                    assert(ground or not jumped or used or type(timer) == 'number', 'Missing flip-expiry timer')

                    return {
                        ground = ground,
                        jump = ground or not jumped,
                        flip = ground or (not used and (not jumped or timer < 1.25)),
                        boost = st.boost > 0,
                        flipping = st.isFlipping == true or (st.hasFlipped == true and (st.flipTime or math.huge) < 0.65),
                        turtle = not ground and st.pos.z < 45 and st.rot.up.z < 
-0.8,
                    }
                end

                local function player(o, st, ball, invert)
                    append(o, st.pos, 1 / 5000, invert)
                    append(o, st.rot.forward, 1, invert)
                    append(o, st.rot.up, 1, invert)
                    append(o, st.vel, 1 / 2300, invert)
                    append(o, st.angVel, 1 / 3, invert)
                    localVec(o, st.angVel, st.rot, 1 / 3)
                    localVec(o, ball.pos - st.pos, st.rot, 1 / 5000)
                    localVec(o, ball.vel - st.vel, st.rot, 1 / 2300)

                    o[#o + 1] = st.boost / 100
                    o[#o + 1] = st.isOnGround and 1 or 0
                    o[#o + 1] = Observation.flags(st).flip and 1 or 0
                    o[#o + 1] = st.isDemoed and 1 or 0
                    o[#o + 1] = st.hasJumped and 1 or 0
                end

                function Observation.mapPads(pads)
                    assert(#pads == 34, 'Expected the standard 34 boost pads')

                    local result, used = {}, {}

                    for i, target in Observation.locations do
                        local chosen, best

                        for _, pad in pads do
                            if not used[pad] and pad.pos then
                                local p = pad.pos
                                local d = (p.x - target[1]) ^ 2 + (p.y - target[2]) ^ 2

                                if not best or d < best then
                                    chosen, best = pad, d
                                end
                            end
                        end

                        assert(chosen and best < 256, 'Boost-pad coordinates do not match training')

                        result[i] = chosen
                        used[chosen] = true
                    end

                    return result
                end
                function Observation.build(
                    ball,
                    own,
                    opponent,
                    pads,
                    previous,
                    team
                )
                    local o = {}
                    local invert = team == 1

                    append(o, ball.pos, 1 / 5000, invert)
                    append(o, ball.vel, 1 / 2300, invert)
                    append(o, ball.angVel, 1 / 3, invert)

                    for i = 1, 8 do
                        o[#o + 1] = previous[i]
                    end
                    for i = 1, 34 do
                        local pad = pads[invert and 35 - i or i]

                        assert(type(pad.isActive) == 'boolean', 'Boost-pad active flag unavailable')
                        assert(pad.isActive or type(pad.cooldown) == 'number', 'Boost cooldown unavailable')

                        o[#o + 1] = pad.isActive and 1 or 1 / (1 + math.max(0, pad.cooldown))
                    end

                    player(o, own, ball, invert)

                    if opponent then
                        player(o, opponent, ball, invert)
                    else
                        for _ = 1, 29 do
                            o[#o + 1] = 0
                        end
                    end

                    assert(#o == 109, 'Invalid observation layout')

                    for _, v in o do
                        assert(type(v) == 'number' and v == v and math.abs(v) < math.huge, 'Non-finite observation')
                    end

                    return o
                end

                return Observation
            end)()
            -- Musty flick: jump, turn the car back under boost, backflip, and the tail whips the ball away.
            -- The network does not know the move. The bot tries out a few ways to fly it on every tick, in a
            -- small copy of the physics, and flies the best one. The move is planned in the upright plane
            -- through the car's heading: h is forward, z is up, s is sideways.
            local Musty = (function()
                local Musty = {}

                -- Car, ball and arena as in RocketSim (standard Rocket League car). Not measured in Turbo Soccer.
                local DT = TICK_TIME
                local BOX_H, BOX_Z = 13.8757, 20.755
                local HALF_H, HALF_S, HALF_Z = 60.25, 43.35, 19.33
                local RADIUS, REACH = 91.25, 92.55
                local WHEELS = {{51.25, 25.9}, {-33.75, 29.5}}
                local WHEEL_DROP = 27
                local CAR_MASS, BALL_MASS = 1 / 180, 1 / 30
                local CAR_SPIN = 1 / (60 * (HALF_H * HALF_H + HALF_Z * HALF_Z))
                local BALL_SPIN = 1 / (12 * RADIUS * RADIUS)
                local GRAVITY, BOOST, JUMP, JUMP_KICK = 650, 1058.33, 1458.333, 292
                local DRAG = 0.97 ^ DT
                local GOAL_LINE = 5120

                -- Tuned in simulated solo play and matches.
                local MIN_VALUE = 1000
                -- A musty hits with the tail. A plan that hits with the nose or the roof is worth this much less.
                local NOT_TAIL = 1000
                local WATCH_TICKS = 6
                local REST_TICKS = 60
                local PRACTICE_PAUSE = 240
                local TRIES_BEFORE, TRIES_AIR = 8, 6

                local abs, sqrt, sin, cos, floor, ceil, clamp = math.abs, math.sqrt, math.sin, math.cos, math.floor, math.ceil, math.clamp

                -- Where things are at the moment: car c, ball b, speeds v and u, nose angle, turn rates.
                local ch, cz, cs, vh, vz, vs, angle, turn = 0, 0, 0, 0, 0, 0, 0, 0
                local bh, bz, bs, uh, uz, us, spin = 0, 0, 0, 0, 0, 0, 0
                local pushing, pushed = false, 0
                -- Ticks of boost left in the tank.
                local fuel = 0
                -- The plane of the move.
                local originX, originY, headX, headY, side = 0, 0, 0, 0, 1
                -- The plan: nose angle to turn to, and the ticks for the jump button, the boost and the backflip.
                local theta, hold, boostOn, boostOff, flip, value = 0, 0, 0, 0, 0, 0
                local seed = 1

                local function hitStrength(speed)
                    if speed <= 500 then
                        return 0.65
                    elseif speed <= 2300 then
                        return 0.65 - 0.1 * (speed - 500) / 1800
                    elseif speed <= 4600 then
                        return 0.55 - 0.25 * (speed - 2300) / 2300
                    end

                    return 0.3
                end
                local function pitchFor(target, nose, rate)
                    return clamp((target - nose) * 6 - rate * 1.1, -1, 1)
                end
                -- Speed toward the goal, with a bonus for a ball that flies between the posts.
                local function rate(bh, bz, bs, uh, uz, us)
                    local y, speed = (originY + bh * headY + bs * headX) * side, (uh * headY + us * headX) * side

                    if speed < 200 then
                        return -500 + speed * 0.1
                    end

                    local time = (GOAL_LINE - y) / speed

                    if time < 0 then
                        return -500
                    end

                    local x = originX + bh * headX - bs * headY + (uh * headX - us * headY) * time
                    local z = math.max(93, bz + uz * time - 325 * time * time)
                    local miss = math.max(0, abs(x) - 780) + math.max(0, z - 530)

                    return speed + (miss > 0 and -math.min(miss, 1500) or 600) - 250 * math.max(0, time - 1.2)
                end
                -- Flies a plan from tick t0 after the jump and returns what the flick is worth.
                local function try(theta, hold, boostOn, boostOff, flip, t0)
                    local ch, cz, cs, vh, vz, vs, angle, turn = ch, cz, cs, vh, vz, vs, angle, turn
                    local bh, bz, bs, uh, uz, us, spin = bh, bz, bs, uh, uz, us, spin
                    local pushing, pushed = pushing, pushed
                    local flipped, flipTicks, lastPush, hitAt, withTail = false, 0, -9, nil, false

                    boostOff = math.min(boostOff, math.max(boostOn, t0) + fuel)

                    for t = t0, flip + 89 do
                        local pitch = t < flip and pitchFor(theta, angle, turn) or 1
                        local c, s = cos(angle), sin(angle)
                        local ah, az, spinUp = 0, -GRAVITY, 224

                        if not flipped or flipTicks >= 78 then
                            if flipped and flipTicks < 114 then
                                pitch = 0
                            end

                            spinUp = (130 * pitch - 30 * turn * (1 - abs(pitch))) * 0.0958738
                        end
                        if pushing then
                            pushing = pushed < 3 or (t < hold and pushed < 24)
                        end
                        if pushing then
                            local push = JUMP * (pushed < 3 and 0.62 or 1)

                            ah -= s * push
                            az += c * push
                            pushed += 1
                        end
                        if t == flip then
                            -- With the nose straight up the push of the flip has no clear direction.
                            if abs(c) < 0.2 or angle < 1.2 then
                                return -1000
                            end

                            local forward = vh * c + vz * s
                            local kick = -500

                            if abs(forward) < 100 or forward >= 0 then
                                kick = -500 * ((1.5 * (abs(forward) / 2300) + 1) * 16 / 15)
                            end

                            vh += c >= 0 and kick or -kick
                            flipped = true
                        end
                        if flipped then
                            flipTicks += 1

                            if flipTicks <= 78 and flipTicks >= 18 and (vz < 0 or flipTicks < 25) then
                                vz *= 0.65
                            end
                        end
                        if t >= boostOn and t < boostOff then
                            ah += c * BOOST
                            az += s * BOOST
                        end

                        vh += ah * DT
                        vz += az * DT
                        turn += spinUp * DT
                        uz -= GRAVITY * DT
                        uh *= DRAG
                        uz *= DRAG
                        us *= DRAG

                        -- The ball as the car sees it.
                        local dh, dz = bh - ch, bz - cz
                        local lh, lz, ls = dh * c + dz * s, -dh * s + dz * c, bs - cs

                        if not hitAt then
                            -- A ball on the wheels gives grip instead of a hit.
                            for _, wheel in WHEELS do
                                local wh, ws, wz = lh - wheel[1], abs(ls) - wheel[2], lz - clamp(lz, -WHEEL_DROP, 20)

                                if wh * wh + ws * ws + wz * wz < RADIUS * RADIUS then
                                    return -1000
                                end
                            end
                        end

                        lh -= BOX_H
                        lz -= BOX_Z

                        local behind = lh < -HALF_H

                        local ph, pz = clamp(lh, -HALF_H, HALF_H), clamp(lz, -HALF_Z, HALF_Z)
                        local eh, ez, es = lh - ph, lz - pz, ls - clamp(ls, -HALF_S, HALF_S)
                        local distance, flat = sqrt(eh * eh + ez * ez + es * es), sqrt(eh * eh + ez * ez)

                        if distance <= REACH and flat > 1e-3 then
                            local beforeH, beforeZ = uh, uz
                            local rvh, rvz, rvs = uh - vh, uz - vz, us - vs
                            local nh, nz = (eh * c - ez * s) / flat, (eh * s + ez * c) / flat

                            ph += BOX_H
                            pz += BOX_Z

                            -- From the car and from the ball to the point where they touch.
                            local rh, rz = ph * c - pz * s, ph * s + pz * c
                            local qh, qz = -nh * RADIUS, -nz * RADIUS
                            local slack = math.max(0, distance - 92.05) / DT
                            local wh, wz = (uh - spin * qz) - (vh - turn * rz), (uz + spin * qh) - (vz + turn * rh)
                            local closing = wh * nh + wz * nz + slack

                            wh += slack * nh
                            wz += slack * nz

                            if closing < 0 then
                                local k11 = CAR_MASS + BALL_MASS + CAR_SPIN * rz * rz + BALL_SPIN * qz * qz
                                local k22 = CAR_MASS + BALL_MASS + CAR_SPIN * rh * rh + BALL_SPIN * qh * qh
                                local k12 = -CAR_SPIN * rh * rz - BALL_SPIN * qh * qz
                                local det = k11 * k22 - k12 * k12
                                local jh, jz = -(k22 * wh - k12 * wz) / det, -(k11 * wz - k12 * wh) / det
                                local press, slide = jh * nh + jz * nz, jz * nh - jh * nz

                                if press < 0 or abs(slide) > 2 * press then
                                    local grip = slide > 0 and 2 or -2
                                    local gh, gz = nh - grip * nz, nz + grip * nh
                                    local give = (k11 * gh + k12 * gz) * nh + (k12 * gh + k22 * gz) * nz

                                    if give <= 1e-6 then
                                        gh, gz, give = nh, nz, CAR_MASS + BALL_MASS
                                    end

                                    jh, jz = -closing / give * gh, -closing / give * gz
                                end

                                uh += jh * BALL_MASS
                                uz += jz * BALL_MASS
                                vh -= jh * CAR_MASS
                                vz -= jz * CAR_MASS
                                spin += BALL_SPIN * (qh * jz - qz * jh)
                                turn -= CAR_SPIN * (rh * jz - rz * jh)
                            end
                            -- Rocket League adds a push away from the car to every hit.
                            if t > lastPush + 1 then
                                lastPush = t

                                local speed = math.min(sqrt(rvh * rvh + rvz * rvz + rvs * rvs), 4600)
                                local hh, hz, hs = dh, dz * 0.35, ls
                                local length = sqrt(hh * hh + hz * hz + hs * hs)

                                if length > 1e-3 then
                                    local along = (hh * c + hz * s) * 0.35

                                    hh -= along * c
                                    hz -= along * s
                                    length = sqrt(hh * hh + hz * hz + hs * hs)

                                    local push = speed * hitStrength(speed) / length

                                    uh += hh * push
                                    uz += hz * push
                                    us += hs * push
                                end
                            end
                            if closing < 0 and not hitAt and t > flip + 8 and (uh - beforeH) ^ 2 + (uz - beforeZ) ^ 2 > 3600 then
                                hitAt, withTail = t, behind
                            end
                        end

                        local speed = sqrt(vh * vh + vz * vz)

                        if speed > 2300 then
                            vh *= 2300 / speed
                            vz *= 2300 / speed
                        end

                        ch += vh * DT
                        cz += vz * DT
                        cs += vs * DT
                        angle += turn * DT
                        turn = clamp(turn, -5.5, 5.5)
                        bh += uh * DT
                        bz += uz * DT
                        bs += us * DT

                        if hitAt and t >= hitAt + 5 then
                            break
                        end
                        if bz < 92 and uz < 0 then
                            bz = 92
                            uz *= -0.6
                            uh *= 0.97
                        end
                        if not hitAt and cz < 45 and t > 30 then
                            break
                        end
                    end

                    return hitAt and rate(bh, bz, bs, uh, uz, us) - (withTail and 0 or NOT_TAIL) or -1000
                end
                local function between(low, high)
                    seed = seed * 16807 % 2147483647

                    return low + (high - low) * (seed % 1000) / 1000
                end
                local function ticks(low, high)
                    local number = between(low, high)

                    return number < 0 and ceil(number) or floor(number)
                end
                -- Keeps the best of the plan so far, small changes to it and new plans.
                local function improve(t0, tries, holdFree)
                    value = try(theta, hold, boostOn, boostOff, flip, t0)

                    for i = 0, tries - 1 do
                        local newTheta, newHold, newOn, newOff, newFlip

                        if i % 3 == 0 then
                            newTheta, newHold, newOn = between(1.4, 2.8), ticks(6, 25), ticks(10, 80)
                            newOff = newOn + ticks(0, 60)
                            newFlip = ticks(50, 125)
                        else
                            local width = i % 3 == 1 and 1 or 0.3

                            newTheta = theta + between(-0.3, 0.3) * width
                            newHold = hold + ticks(-5 * width, 5 * width)
                            newOn = boostOn + ticks(-12 * width, 12 * width)
                            newOff = boostOff + ticks(-12 * width, 12 * width)
                            newFlip = flip + ticks(-10 * width, 10 * width)
                        end

                        newHold = clamp(holdFree and newHold or hold, 3, 24)
                        newTheta = clamp(newTheta, 0.5, 3)
                        newFlip = clamp(newFlip, math.max(t0, newHold + 2), 135)
                        newOff = math.max(newOff, newOn)

                        local worth = try(newTheta, newHold, newOn, newOff, newFlip, t0)

                        if worth > value then
                            value, theta, hold, boostOn, boostOff, flip = worth, newTheta, newHold, newOn, newOff, newFlip
                        end
                    end
                end
                local function look(own, ball)
                    local car, target = own.pos, ball.pos
                    local forward = own.rot.forward

                    ch = (car.x - originX) * headX + (car.y - originY) * headY
                    cs = (car.y - originY) * headX - (car.x - originX) * headY
                    cz = car.z
                    vh = own.vel.x * headX + own.vel.y * headY
                    vs = own.vel.y * headX - own.vel.x * headY
                    vz = own.vel.z
                    bh = (target.x - originX) * headX + (target.y - originY) * headY
                    bs = (target.y - originY) * headX - (target.x - originX) * headY
                    bz = target.z
                    uh = ball.vel.x * headX + ball.vel.y * headY
                    us = ball.vel.y * headX - ball.vel.x * headY
                    uz = ball.vel.z
                    angle = math.atan2(forward.z, forward.x * headX + forward.y * headY)

                    if angle < -1.5 then
                        angle += 2 * math.pi
                    end

                    turn = own.angVel.x * headY - own.angVel.y * headX
                    spin = ball.angVel.x * headY - ball.angVel.y * headX
                    fuel = floor(own.boost * 3.6)
                end
                -- Decides on the ground whether the ball is there for a musty.
                local function worthIt(own, ball, team, jumpHeld)
                    local rot = own.rot
                    local offset, speed = ball.pos - own.pos, ball.vel - own.vel
                    local ahead, right, above = vector.dot(offset, rot.forward), vector.dot(offset, rot.right), vector.dot(offset, rot.up)

                    side = team == 1 and -1 or 1

                    if not own.isOnGround or own.isJumping or flick.rest > 0 or rot.up.z <= 0.95 or ahead <= -120 or ahead >= 1500
                        or abs(right) >= 90 + 0.15 * math.max(0, ahead) or above >= 700 or vector.magnitude(speed) >= 2600 or rot.forward.y * side <= 0.3 then
                        flick.watched = 0

                        return false
                    end

                    flick.watched += 1

                    if flick.watched == 1 then
                        seed = 1
                        theta, hold, boostOn, boostOff, flip = 2.1, 18, 45, 80, 95
                    end
                    if flick.watched < WATCH_TICKS - 4 then
                        return false
                    end

                    local forward = rot.forward
                    local length = sqrt(forward.x * forward.x + forward.y * forward.y)

                    originX, originY, headX, headY = own.pos.x, own.pos.y, forward.x / length, forward.y / length

                    look(own, ball)

                    vz += JUMP_KICK

                    if above < 150 and ahead < 90 and ahead > -50 then
                        uz = math.max(uz, vz * 1.35)
                    end

                    pushing, pushed = true, 0

                    improve(0, TRIES_BEFORE, true)

                    return flick.watched >= WATCH_TICKS and value >= MIN_VALUE and not jumpHeld
                end
                local function stop()
                    flick.flying, flick.watched, flick.rest = false, 0, REST_TICKS
                end

                -- Returns the input for this tick while a musty is flown, otherwise nothing.
                function Musty.step(tick, own, ball, team, jumpHeld)
                    if tick ~= flick.tick + 1 then
                        flick.flying, flick.watched = false, 0
                    end

                    flick.tick = tick

                    if flick.rest > 0 then
                        flick.rest -= 1
                    end
                    if not flick.flying then
                        if not worthIt(own, ball, team, jumpHeld) then
                            return nil
                        end

                        flick.flying, flick.time, flick.flipped, flick.lost = true, 0, nil, 0
                        practice.jumps += 1
                    end

                    local t = flick.time

                    look(own, ball)

                    if not flick.flipped and t >= 3 then
                        pushing, pushed = own.isJumping, t

                        if pushing == nil then
                            pushing = t <= math.max(hold, 3)
                        end

                        improve(t, t == 3 and TRIES_AIR * 6 or TRIES_AIR, t <= 24 and pushing)

                        flick.lost = value < 0 and flick.lost + 1 or 0

                        -- No way to hit the ball any more: the network takes over and still has its flip.
                        if flick.lost > 8 or (t > 12 and own.isOnGround) then
                            stop()

                            return nil
                        end
                    end
                    if not flick.flipped and t >= flip then
                        flick.flipped = t
                    end

                    local boost = t >= boostOn and t < boostOff and 1 or 0
                    local jump = t < hold and 1 or 0
                    local pitch = t < 1 and 0 or floor(pitchFor(theta, angle, turn) * 64 + 0.5) / 64

                    if flick.flipped then
                        jump = t < flick.flipped + 3 and 1 or 0
                        pitch = 1

                        local hit = t > flick.flipped + 8 and vector.magnitude(ball.vel - flick.ballVel) > 60

                        if hit or t > flick.flipped + 70 or own.isOnGround then
                            stop()

                            if not hit then
                                return nil
                            end

                            if flick.behind then
                                practice.hits += 1
                            end
                        end
                    end

                    flick.behind = (bh - ch) * cos(angle) + (bz - cz) * sin(angle) - BOX_H < -HALF_H
                    flick.ballVel = ball.vel
                    flick.time = t + 1

                    return {boost, 0, pitch, 0, 0, jump, boost, 0}
                end

                -- Puts the ball where a musty works well (tried out in simulated free play). Returns true while the
                -- car has to roll straight on because the ball has just been put there.
                function Musty.practice(own, ball, team, body)
                    if flick.flying then
                        practice.setup, practice.pause, practice.placed = 0, PRACTICE_PAUSE, nil

                        return false
                    end
                    if practice.placed then
                        assert(vector.magnitude(ball.pos - practice.placed) < 300, 'The ball cannot be moved')

                        practice.placed = nil
                    end
                    if practice.setup > 0 then
                        practice.setup -= 1

                        if practice.setup == 0 then
                            practice.pause = 60
                        end

                        return practice.setup > 0
                    end
                    if practice.pause > 0 then
                        practice.pause -= 1

                        return false
                    end

                    local side = team == 1 and -1 or 1
                    local forward, up = own.rot.forward, own.rot.up
                    local ahead, y = forward.y * side, own.pos.y * side

                    -- Only while the car drives toward the goal on the ground.
                    if not own.isOnGround or own.isJumping or up.z <= 0.98 or ahead <= 0.5 or vector.dot(own.vel, forward) < 300
                        or y < -4500 or y > 1500 or own.pos.z > 40 or abs(own.pos.x + forward.x / ahead * (GOAL_LINE - y)) > 1500 then
                        return false
                    end

                    local pos, vel = own.pos + forward * 250 + up * 150, own.vel + up * 200

                    body.pos, body.vel, body.angVel = pos, vel, vector.zero
                    ball.pos, ball.vel, ball.angVel = pos, vel, vector.zero
                    practice.placed, practice.setup = pos, 30
                    flick.watched, flick.rest = 0, 0

                    return true
                end

                -- Pops the ball up in front of the car where Kira's network gets flip resets (tried out in simulated
                -- free play), and counts them: all wheels on the ball, high above the ground and away from the walls.
                function Musty.resetPractice(own, ball, team, body)
                    if own.isOnGround then
                        if resets.air > 24 and own.pos.z > 180 and own.pos.z < 1800 and abs(own.pos.x) < 3850
                            and abs(own.pos.y) < 4900 and vector.magnitude(own.pos - ball.pos) < 200 then
                            resets.done += 1
                        end

                        resets.air = 0
                    else
                        resets.air += 1
                    end
                    if resets.placed then
                        assert(vector.magnitude(ball.pos - resets.placed) < 300, 'The ball cannot be moved')

                        resets.placed = nil
                    end
                    if resets.pause > 0 then
                        resets.pause -= 1

                        return
                    end

                    local side = team == 1 and -1 or 1
                    local forward = own.rot.forward
                    local ahead, y = forward.y * side, own.pos.y * side

                    if not own.isOnGround or own.rot.up.z <= 0.98 or ahead <= 0.7 or vector.dot(own.vel, forward) <= 800
                        or y <= -4600 or y >= -500 or abs(own.pos.x + forward.x / ahead * (GOAL_LINE - y)) >= 2500 then
                        return
                    end

                    local pos = vector.create(own.pos.x + forward.x * 200, own.pos.y + forward.y * 200, 200)
                    local vel = vector.create(own.vel.x, own.vel.y, 600)

                    body.pos, body.vel, body.angVel = pos, vel, vector.zero
                    ball.pos, ball.vel, ball.angVel = pos, vel, vector.zero
                    resets.placed, resets.pause = pos, 480
                    resets.setups += 1
                end

                return Musty
            end)()
            local loadSlice = os.clock()

            local function loading(stage, fraction)
                if not alive then
                    error('Unloaded', 0)
                end
                if os.clock() - loadSlice >= 0.008 then
                    status(stage .. ' \u{b7} ' .. math.floor(fraction * 100) .. '%')
                    task.wait()

                    loadSlice = os.clock()
                end
            end

            local function fetch(model)
                local kept, text = pcall(readfile, model.file)

                if kept and type(text) == 'string' then
                    local good, result = pcall(Policy.load, text, model, loading)

                    if good then
                        return result
                    end
                end

                while alive do
                    status(string.format('Downloading a network (%d MB, only the first time)...', model.megabytes))

                    local got, answer = pcall(function()
                        return game:HttpGet(model.url)
                    end)

                    if alive then
                        local good, result = got, answer

                        if got then
                            good, result = pcall(Policy.load, answer, model, loading)
                        end
                        if good then
                            pcall(writefile, model.file, answer)

                            return result
                        elseif alive then
                            warn('[TIKI TIKI] ' .. tostring(result))
                            status('Download failed \u{b7} Trying again...')
                            task.wait(3)
                        end
                    end
                end

                error('Unloaded', 0)
            end

            if not (wolvot and kira) then
                wolvot = wolvot or fetch(WOLVOT)
                kira = kira or fetch(KIRA)

                if not alive then
                    error('Unloaded', 0)
                end

                -- The first pass is slower than usual, so the second one is the estimate.
                for _ = 1, 2 do
                    task.wait()

                    local began = os.clock()

                    wolvot:forward(table.create(109, 0.1), function() end)

                    workTime = os.clock() - began
                end
            end

            ready = true

            status(enabled and ('ON - ' .. waitState()) or 'OFF')

            local function warnOnce(value)
                local now = os.clock()

                if now - errorAt > 3 then
                    errorAt = now

                    warn('[TIKI TIKI] ' .. tostring(value))
                end
            end
            local function fail(why)
                reset()

                P = nil
                failure, failureAt = tostring(why), os.clock()

                warnOnce(why)
            end
            local function install(object, key, factory)
                local original = object[key]

                assert(type(original) == 'function', 'Missing ' .. key .. ' interface')

                local wrapper = factory(original)

                object[key] = wrapper

                table.insert(hooked, {
                    object = object,
                    key = key,
                    wrapper = wrapper,
                    original = original,
                })
            end

            local drive

            -- Used when the game's own timer cannot be found: time in the air since the push of
            -- the jump ended, counted the way RocketSim does.
            local function airTimer(car, st, tick)
                if st.isOnGround or not st.hasJumped or st.isJumping then
                    car.releasedAt = nil

                    return 0
                end
                if not car.releasedAt or tick < car.releasedAt then
                    car.releasedAt = tick
                end

                return (tick - car.releasedAt + 1) * TICK_TIME
            end
            local function vec(value)
                if typeof(value) == 'vector' then
                    return value
                end

                return vector.create(value.X, value.Y, value.Z)
            end

            local numericKeys = env.TemplateTimerKeysV18

            if type(numericKeys) ~= 'table' then
                numericKeys = {}
                env.TemplateTimerKeysV18 = numericKeys
            end

            local function discover()
                if #numericKeys > 0 or type(getgc) ~= 'function' then
                    return
                end

                local now = os.clock()

                if type(env.TemplateTimerScanAtV18) == 'number' and now - env.TemplateTimerScanAtV18 < 6 then
                    return
                end

                env.TemplateTimerScanAtV18 = now

                local ok, items = pcall(getgc, true)

                if not ok or type(items) ~= 'table' then
                    return
                end

                for _, item in items do
                    if type(item) == 'table' and rawget(item, 1) == 'boost' and rawget(item, 7) == 'supersonicTime' and #item == 13 then
                        numericKeys[#numericKeys + 1] = item
                    end
                end
            end
            local function timer(car, index, name)
                if type(car[name]) == 'number' then
                    return car[name]
                end

                for _, keys in numericKeys do
                    if type(car[keys[2] ]) == 'number' and type(car[keys[3] ]) == 'number' and type(car[keys[4] ]) == 'number' then
                        return car[keys[index] ]
                    end
                end

                return nil
            end
            -- No pad takes longer than 10 seconds, so a larger number means that the game counts ticks.
            local cooldownUnit = 1

            local function padCooldown(raw)
                if raw.isActive then
                    return 0
                end

                local cooldown = raw.cooldown and raw.cooldown * cooldownUnit or raw.ticks and raw.ticks * TICK_TIME

                assert(type(cooldown) == 'number', 'Missing Turbo Soccer boost-pad timer')

                if cooldown > 10.5 then
                    cooldownUnit = TICK_TIME
                    cooldown *= TICK_TIME
                end

                return cooldown
            end
            local function attachTurbo(input, prediction, const)
                local proxy, sourceMatch, padSourceTurbo
                local cachedTick, cachedPrint, cachedIndex

                discover()

                local function refresh(self, force)
                    local match = self.match
                    local print = match and self.prints and self.prints[match.tick]

                    if not print then
                        P = nil

                        return
                    end
                    if not force and match == sourceMatch and match.tick == cachedTick and print == cachedPrint and self.localIndex == cachedIndex then
                        P = proxy

                        return
                    end
                    if match ~= sourceMatch then
                        reset()

                        sourceMatch = match
                        padSourceTurbo = nil

                        local arena = {
                            cars = {},
                            boostPads = {},
                            phase = print[1],
                            ball = {},
                        }

                        function arena:IsBallScored()
                            return self.phase ~= 'play'
                        end
                        function arena.ball:GetState()
                            return self.state
                        end

                        proxy = {
                            arena = arena,
                            tick = match.tick,
                            localCarId = self.localIndex,
                        }

                        function proxy:LocalCar()
                            return self.localCarId and self.arena.cars[self.localCarId]
                        end
                    end

                    proxy.tick = match.tick
                    proxy.localCarId = self.localIndex
                    lastMatchSnapshotAt = os.clock()

                    local arena = proxy.arena

                    arena.phase = print[1]

                    if lastObservedPhase ~= arena.phase then
                        reset()

                        lastObservedPhase = arena.phase
                    end

                    local ballState = arena.ball.state

                    if not ballState then
                        ballState = {}
                        arena.ball.state = ballState
                    end

                    ballState.pos = vec(print[6])
                    ballState.vel = vec(print[7])
                    ballState.angVel = vec(print[8])

                    for i, record in match.cars do
                        local at = 9 + (i - 1) * 7
                        local car = arena.cars[i]

                        if not car or car.source ~= record.car then
                            car = {
                                id = i,
                                source = record.car,
                            }

                            function car:GetState()
                                return self.state
                            end

                            arena.cars[i] = car
                        end

                        car.team = record.team

                        local flags = print[at + 6]

                        assert(type(flags) == 'number', 'Incomplete Turbo Soccer car snapshot')

                        local st = car.state

                        if not st then
                            st = {rot = {}}
                            car.state = st
                        end

                        local rot = st.rot
                        local forward, up = vec(print[at + 3]), vec(print[at + 4])

                        st.pos = vec(print[at])
                        st.vel = vec(print[at + 1])
                        st.angVel = vec(print[at + 2])
                        rot.forward = forward
                        rot.up = up
                        rot.right = vector.cross(up, forward)
                        st.boost = print[at + 5]
                        st.isOnGround = bit32.band(flags, 1) ~= 0
                        st.hasJumped = bit32.band(flags, 2) ~= 0
                        st.hasDoubleJumped = bit32.band(flags, 4) ~= 0
                        st.hasFlipped = bit32.band(flags, 8) ~= 0
                        st.isFlipping = bit32.band(flags, 16) ~= 0
                        st.isJumping = bit32.band(flags, 32) ~= 0
                        st.isDemoed = bit32.band(flags, 2048) ~= 0
                        st.airTimeSinceJump = timer(record.car, 4, 'airTimeSinceJump') or airTimer(car, st, match.tick)
                        st.flipTime = timer(record.car, 3, 'flipTime')
                    end

                    for i = #arena.cars, #match.cars + 1, -1 do
                        arena.cars[i] = nil
                    end

                    local rawPads = assert(match.pads and match.pads.pads, 'Missing Turbo Soccer boost pads')

                    if padSourceTurbo ~= rawPads then
                        arena.boostPads = {}
                        padSourceTurbo = rawPads

                        local index = 0

                        for _, positions in {
                            const.PADS_BIG,
                            const.PADS_SMALL,
                        } do
                            for _, position in positions do
                                index += 1

                                arena.boostPads[index] = {
                                    pos = vec(position),
                                }
                            end
                        end

                        assert(index == 34, 'Unsupported Turbo Soccer boost-pad layout')
                    end

                    for i, pad in arena.boostPads do
                        local raw = assert(rawPads[i], 'Missing Turbo Soccer boost pad')

                        pad.isActive = raw.isActive
                        pad.cooldown = padCooldown(raw)
                    end

                    cachedTick, cachedPrint, cachedIndex = match.tick, print, self.localIndex
                    P = proxy

                    if proxy ~= identity or proxy.tick ~= lastTick then
                        lastProgress = os.clock()
                        matchProgress = lastProgress
                    end

                    lastTick = proxy.tick
                end

                install(input, 'read', function(original)
                    return function(controls, camera, allowed, ...)
                        if alive then
                            local nextBlocked = allowed ~= true

                            if nextBlocked ~= blocked and not (P and P.freePlay) then
                                reset()
                            end

                            blocked = nextBlocked
                            lastReadAt = os.clock()
                        end

                        return original(controls, camera, allowed, ...)
                    end
                end)
                install(prediction, 'step', function(original)
                    return function(self, controls, ...)
                        if alive and type(self.localIndex) == 'number' then
                            local good, result = pcall(refresh, self)

                            if good then
                                good, result = pcall(drive, controls)
                            end
                            if good then
                                controls = result
                            else
                                fail(result)
                            end
                        end
                        if alive and not enabled and os.clock() < neutralUntil then
                            controls = neutralInput(controls)
                        end

                        return original(self, controls, ...)
                    end
                end)

                if type(prediction._remember) == 'function' then
                    install(prediction, '_remember', function(original)
                        return function(self, ...)
                            local result = table.pack(original(self, ...))

                            if alive and self.localIndex then
                                local good, why = pcall(refresh, self, true)

                                if not good then
                                    fail(why)
                                end
                            end

                            return table.unpack(result, 1, result.n)
                        end
                    end)
                end
                if type(prediction.reset) == 'function' then
                    install(prediction, 'reset', function(original)
                        return function(self, ...)
                            if alive then
                                reset()

                                P = nil
                                sourceMatch = nil
                                identity = nil
                            end

                            return original(self, ...)
                        end
                    end)
                end

                Input, Prediction = input, prediction
                attachedAt = os.clock()
                lastProgress, matchProgress = 0, 0

                status(enabled and ('ON \u{b7} ' .. waitState()) or 'OFF')
            end

            -- Free play is not a match. There the game steps a physics world of its own on this computer.
            -- The names used here come from the open-source bot by Nightline Research, see README.
            local worldProxy, sourceWorld, sourceCar, sourcePads
            local worldInUse = false
            local playedWorlds = setmetatable({}, {__mode = 'k'})

            local function refreshWorld(world)
                local source, ball, rawPads = world.car, world.ball.body, world.pads.pads
                local body = source.body

                if world ~= sourceWorld or source ~= sourceCar or rawPads ~= sourcePads then
                    reset()

                    local car = {id = 1, team = 0, state = {rot = {}}}
                    local arena = {cars = {car}, boostPads = {}, phase = 'play', ball = {state = {}}}

                    function car:GetState()
                        return self.state
                    end
                    function arena:IsBallScored()
                        return world:isBallScored()
                    end
                    function arena.ball:GetState()
                        return self.state
                    end

                    for i, raw in rawPads do
                        arena.boostPads[i] = {
                            pos = vec(raw.pos),
                        }
                    end

                    worldProxy = {arena = arena, tick = world.tick, localCarId = 1, freePlay = true}

                    function worldProxy:LocalCar()
                        return car
                    end

                    sourceWorld, sourceCar, sourcePads = world, source, rawPads
                    playedWorlds[world] = true
                end
                if world.tick < worldProxy.tick then
                    reset()
                end
                if world.tick ~= worldProxy.tick or P ~= worldProxy then
                    lastProgress = os.clock()
                end

                worldProxy.tick = world.tick
                lastTick = world.tick

                local arena = worldProxy.arena
                local car = arena.cars[1]
                local st, ballState = car.state, arena.ball.state
                local forward, up = vec(body.fwd), vec(body.up)

                ballState.pos, ballState.vel, ballState.angVel = vec(ball.pos), vec(ball.vel), vec(ball.angVel)
                st.pos, st.vel, st.angVel = vec(body.pos), vec(body.vel), vec(body.angVel)
                st.rot.forward, st.rot.up, st.rot.right = forward, up, vector.cross(up, forward)
                st.boost = source.boost
                st.isOnGround = source.isOnGround == true
                st.hasJumped = source.hasJumped == true
                st.hasDoubleJumped = source.hasDoubleJumped == true
                st.hasFlipped = source.hasFlipped == true
                st.isFlipping = source.isFlipping == true
                st.isJumping = source.isJumping == true
                st.isDemoed = source.isDemoed == true
                st.airTimeSinceJump = timer(source, 4, 'airTimeSinceJump') or airTimer(car, st, world.tick)
                st.flipTime = timer(source, 3, 'flipTime')

                for i, pad in arena.boostPads do
                    pad.isActive = rawPads[i].isActive
                    pad.cooldown = padCooldown(rawPads[i])
                end

                P = worldProxy
            end
            local function hookWorld(object)
                if type(object) ~= 'table' or table.isfrozen(object) or type(object.step) ~= 'function' then
                    return false
                end

                for _, h in hooked do
                    if h.object == object then
                        return true
                    end
                end

                install(object, 'step', function(original)
                    return function(self, ...)
                        local controls = type(self.car) == 'table' and self.car.controls
                        local now = os.clock()

                        if not alive or not enabled or type(controls) ~= 'table' then
                            return original(self, ...)
                        end
                        -- A running match comes first, then the newest world. An older one that keeps running next
                        -- to it is left alone.
                        if now - lastMatchSnapshotAt < 1 or (P and P == worldProxy and self ~= sourceWorld and playedWorlds[self] and now - lastProgress < 0.25) then
                            return original(self, ...)
                        end

                        worldInUse = self ~= object

                        local good, result = pcall(refreshWorld, self)

                        if good then
                            good, result = pcall(drive, controls)
                        end
                        if not good then
                            fail(result)
                        elseif result == controls then
                            releaseControls()
                        else
                            -- The input stays in the table after the step: the next one may compare with it to
                            -- see whether jump was pressed again or only held.
                            heldControls = controls

                            for key, value in result do
                                controls[key] = value
                            end
                        end

                        local results = table.pack(original(self, ...))

                        if good then
                            pcall(refreshWorld, self)
                        end

                        return table.unpack(results, 1, results.n)
                    end
                end)

                return true
            end
            local function attach(input, prediction)
                Input, Prediction = input, prediction
                attachedAt = os.clock()
                lastProgress = 0

                install(prediction, 'Step', function(original)
                    return function(self, ...)
                        if alive then
                            P = self

                            local tick = self.tick or 0

                            if self ~= identity or tick ~= lastTick then
                                lastProgress = os.clock()
                            end

                            lastTick = tick
                        end

                        return original(self, ...)
                    end
                end)

                if type(prediction.Clear) == 'function' then
                    install(prediction, 'Clear', function(original)
                        return function(self, ...)
                            if alive and self == P then
                                reset()

                                P = nil
                                identity = nil
                            end

                            return original(self, ...)
                        end
                    end)
                end
                if type(input.Gate) == 'function' then
                    install(input, 'Gate', function(original)
                        return function(value, ...)
                            if alive then
                                local nextBlocked = value == true

                                if nextBlocked ~= blocked then
                                    reset()
                                end

                                blocked = nextBlocked
                            end

                            return original(value, ...)
                        end
                    end)
                end

                install(input, 'Read', function(original)
                    return function(...)
                        local controls = original(...)

                        if not alive then
                            return controls
                        end
                        if not enabled then
                            if os.clock() < neutralUntil then
                                return neutralInput(controls)
                            end

                            return controls
                        end

                        local good, result = pcall(drive, controls)

                        if good then
                            return result
                        end

                        fail(result)

                        return controls
                    end
                end)

                if type(getgc) == 'function' then
                    pcall(function()
                        for _, item in getgc(true) do
                            if type(item) == 'table' and rawget(item, 'shadow') and rawget(item, 'carsById') and rawget(item, 'arena') then
                                local mt = getmetatable(item)

                                if mt == prediction or (type(mt) == 'table' and mt.__index == prediction) then
                                    P = item
                                    lastTick = item.tick
                                    lastProgress = os.clock()

                                    break
                                end
                            end
                        end
                    end)
                end

                status(enabled and ('ON \u{b7} ' .. waitState()) or 'OFF')
            end

            local acquisitionAt, acquiring = 0, false
            local boundInput, boundPrediction, boundConst

            local function turboModules()
                local scripts = LP:FindFirstChild('PlayerScripts')

                local function modules(holder, clientOverride)
                    local shared = holder and holder:FindFirstChild('Shared')
                    local client = clientOverride or (holder and holder:FindFirstChild('Client'))
                    local net = shared and shared:FindFirstChild('Net')
                    local sim = shared and shared:FindFirstChild('Sim')
                    local im = client and client:FindFirstChild('Input')
                    local pm = net and net:FindFirstChild('Prediction')
                    local cm = sim and sim:FindFirstChild('Const')

                    if im and pm and cm then
                        return im, pm, cm
                    end
                end

                local im, pm, cm = modules(scripts)

                if not im and scripts then
                    for _, holder in scripts:GetDescendants() do
                        im, pm, cm = modules(holder)

                        if im then
                            break
                        end
                    end
                end
                if not im and not (scripts and scripts:FindFirstChild('PrivateLiveHost')) then
                    im, pm, cm = modules(RS, RS:FindFirstChild('Client') or (scripts and scripts:FindFirstChild('Client')))
                end

                return im, pm, cm
            end
            local function acquire()
                if Input or acquiring or os.clock() < acquisitionAt then
                    return
                end

                acquisitionAt = os.clock() + 2
                acquiring = true

                task.spawn(function()
                    local hookStart = #hooked
                    local good, why = pcall(function()
                        if game.PlaceId == TURBO_SOCCER then
                            local im, pm, cm = turboModules()

                            if im then
                                local input, prediction, const = require(im), require(pm), require(cm)

                                if alive and not Input then
                                    boundInput, boundPrediction, boundConst = im, pm, cm

                                    attachTurbo(input, prediction, const)
                                end
                            end

                            return
                        end

                        local shared = RS:FindFirstChild('Shared')
                        local playerScripts = LP:FindFirstChild('PlayerScripts')
                        local client = playerScripts and playerScripts:FindFirstChild('Client')
                        local net = shared and shared:FindFirstChild('Net')
                        local inputModule = client and client:FindFirstChild('Input')
                        local predictionModule = net and net:FindFirstChild('Prediction')

                        if not (inputModule and predictionModule) then
                            return
                        end

                        local input = require(inputModule)
                        local prediction = require(predictionModule)

                        if alive and not Input then
                            attach(input, prediction)
                        end
                    end)

                    acquiring = false

                    if not good then
                        for i = #hooked, hookStart + 1, -1 do
                            local h = hooked[i]

                            if h.object[h.key] == h.wrapper then
                                h.object[h.key] = h.original
                            end

                            hooked[i] = nil
                        end

                        if not (P and P.freePlay) then
                            reset()

                            P = nil
                            identity = nil
                            arenaIdentity = nil
                            carIdentity = nil
                        end

                        Input = nil
                        Prediction = nil
                        attachedAt = 0
                        failure, failureAt = tostring(why), os.clock()

                        warnOnce(why)
                    end
                end)
            end
            local worldLookAt, worldScanAt, worldScanGap = 0, nil, 3
            local worldKnown, worldMissing = false, false

            -- Returns whether there was a free play world that could be hooked.
            local function scanForWorlds()
                local ok, items = false, nil
                local found = false

                if type(filtergc) == 'function' then
                    ok, items = pcall(filtergc, 'table', {Keys = {'car', 'ball', 'pads', 'tickBodies'}}, false)
                elseif type(getgc) == 'function' then
                    ok, items = pcall(getgc, true)
                end
                if not ok or type(items) ~= 'table' then
                    return false
                end

                for _, item in items do
                    if type(item) == 'table' and rawget(item, 'car') and rawget(item, 'ball') and rawget(item, 'pads') and rawget(item, 'tickBodies') then
                        local meta = getmetatable(item)

                        -- A class that is locked against changes cannot be hooked, but its worlds can.
                        if hookWorld(type(meta) == 'table' and meta.__index) then
                            worldKnown = true
                            found = true
                        elseif hookWorld(item) then
                            found = true
                        end
                    end
                end

                return found
            end
            local function acquireWorld()
                local now = os.clock()

                if game.PlaceId ~= TURBO_SOCCER or now < worldLookAt or now - lastProgress < 2 then
                    return
                end

                worldLookAt = now + 3
                worldScanAt = worldScanAt or now + 3

                task.spawn(function()
                    local good, why = pcall(function()
                        local scripts = LP:FindFirstChild('PlayerScripts')
                        local holders = scripts and scripts:GetDescendants() or {}

                        table.insert(holders, RS:FindFirstChild('Shared'))

                        for _, holder in holders do
                            local sim = holder.Name == 'Shared' and holder:FindFirstChild('Sim')
                            local module = sim and sim:FindFirstChild('World')

                            if module and hookWorld(require(module)) then
                                worldKnown = true
                            end
                        end

                        -- Searching the memory freezes the game for a moment. It is only needed when the class is not
                        -- known, or when the game reads the controls and still nothing moves here.
                        local needed = not worldInUse and (not worldKnown or now - lastReadAt < 1)

                        if needed and now >= worldScanAt and waitState() ~= 'Waiting for round' then
                            local before = #hooked

                            worldMissing = not scanForWorlds() and not worldKnown
                            worldScanGap = #hooked > before and 3 or math.min(worldScanGap * 2, 60)
                            worldScanAt = now + worldScanGap
                        end
                    end)

                    if not good then
                        failure, failureAt = tostring(why), os.clock()

                        warnOnce(why)
                    end
                end)
            end
            local function rebindTurboIfStalled()
                if game.PlaceId ~= TURBO_SOCCER or not enabled or not Input then
                    return
                end

                local now = os.clock()
                local inRoundPause = (P and P.arena and P.arena.phase ~= 'play') or (lastMatchSnapshotAt > 0 and now - lastMatchSnapshotAt < 14 and not P)
                local timeout = inRoundPause and 12 or 2.5
                local progressAt = matchProgress > 0 and matchProgress or attachedAt

                if progressAt <= 0 or now - progressAt < timeout or now - lastResyncAttempt < 5 then
                    return
                end

                lastResyncAttempt = now

                -- Without a match nothing moves. That alone is no reason to hook everything again.
                local im, pm, cm = turboModules()
                local intact = im == boundInput and pm == boundPrediction and cm == boundConst

                for _, h in hooked do
                    intact = intact and h.object[h.key] == h.wrapper
                end

                if intact then
                    return
                end

                reset()

                for i = #hooked, 1, -1 do
                    local h = hooked[i]

                    if h.object[h.key] == h.wrapper then
                        h.object[h.key] = h.original
                    end

                    hooked[i] = nil
                end

                P, Input, Prediction, refreshGame = nil, nil, nil, nil
                identity, arenaIdentity, carIdentity = nil, nil, nil
                lastObservedPhase = nil
                lastProgress, matchProgress = now, now
                worldLookAt, worldInUse, worldKnown = 0, false, false
            end

            local padArena, padSource, pads

            -- The network never trained alone and an empty opponent slot confuses it. In simulated solo play it
            -- scores 1.6 goals a minute that way, and 13 when it sees a car parked behind it, at the bot's goal.
            local function parkedCar(side)
                local forward, up = vector.create(0, -side, 0), vector.create(0, 0, 1)

                return {
                    pos = vector.create(0, 4608 * side, 17),
                    vel = vector.zero,
                    angVel = vector.zero,
                    rot = {forward = forward, up = up, right = vector.cross(up, forward)},
                    boost = 0,
                    isOnGround = true,
                }
            end

            local parkedBlue, parkedOrange = parkedCar(-1), parkedCar(1)

            local function snapshot()
                if refreshGame then
                    refreshGame()
                end
                if not P or not P.tick or not P.localCarId then
                    return nil, waitState()
                end

                local arena = P.arena
                local car = P:LocalCar()

                if not arena or not car then
                    return nil, waitState()
                end
                if blocked and not P.freePlay then
                    return nil, waitState()
                end
                if arena:IsBallScored() then
                    return nil, 'Goal \u{b7} Waiting for kickoff'
                end

                local st = car:GetState()

                if st.isDemoed then
                    return nil, 'Respawning'
                end
                if padArena ~= arena or padSource ~= arena.boostPads then
                    pads = Observation.mapPads(arena.boostPads)
                    padArena, padSource = arena, arena.boostPads
                end

                local ball = arena.ball:GetState()
                local opponent, soonest
                local players = 0

                -- The network has room for one opponent: the one that can reach the ball first.
                for _, other in arena.cars do
                    players += 1

                    if other ~= car and other.team ~= car.team then
                        local state = other:GetState()
                        local toBall = ball.pos - state.pos
                        local distance = math.max(vector.magnitude(toBall), 1)
                        local eta = distance / math.max(300, 1400 + 0.6 * vector.dot(state.vel, toBall) / distance)

                        if state.isDemoed then
                            eta += 1000
                        end
                        if not soonest or eta < soonest then
                            opponent, soonest = state, eta
                        end
                    end
                end

                local isCenter = math.abs(ball.pos.x) < 1 and math.abs(ball.pos.y) < 1 and vector.magnitude(ball.vel) < 1 and st.isOnGround and vector.magnitude(st.vel) < 10 and vector.magnitude(st.pos - ball.pos) > 1000
                local changed = P ~= identity or arena ~= arenaIdentity or car ~= carIdentity or (P.tick < (nextTick - 16))

                if changed or (isCenter and not centered) then
                    reset()
                end

                local untouched = players > 1 and math.abs(ball.pos.x) < 20 and math.abs(ball.pos.y) < 20 and vector.magnitude(ball.vel) < 20

                identity, arenaIdentity, carIdentity = P, arena, car
                centered = isCenter

                return {
                    tick = P.tick,
                    ball = ball,
                    own = st,
                    opponent = opponent or (car.team == 1 and parkedOrange or parkedBlue),
                    team = car.team,
                    share = untouched and KICKOFF_SHARE or players > 4 and TRIPLES_SHARE or players > 2 and DOUBLES_SHARE or 1,
                }
            end

            local averageFrame = 1 / 60
            local statusAt = 0
            local sliceEnd = 0

            local function checkpoint()
                if os.clock() >= sliceEnd then
                    coroutine.yield()
                end
            end
            local function advance(work, budget)
                local began = os.clock()

                sliceEnd = began + budget

                local worked, result = coroutine.resume(work.thread)

                work.spent += os.clock() - began

                if not worked then
                    decision = nil

                    error(result, 0)
                end
                if coroutine.status(work.thread) == 'dead' then
                    work.logits = result
                    workTime += (work.spent - workTime) * 0.1
                end
            end
            -- Wolvot plays alone in 1v1 and free play. With more cars the outputs of both networks are mixed.
            local function decide(obs, share, resetting)
                if resetting then
                    return kira:forward(obs, checkpoint)
                end

                local logits = wolvot:forward(obs, checkpoint)

                if share < 1 then
                    local other = kira:forward(obs, checkpoint)

                    for i, value in logits do
                        logits[i] = value * share + other[i] * (1 - share)
                    end
                end

                return logits
            end
            -- Looks at the game and starts a decision on exactly the tick it is due.
            local function think()
                local frame, waiting = snapshot()

                if not frame then
                    if decision or action then
                        reset()
                    end

                    centered = false

                    return nil, waiting
                end
                if not decision and frame.tick >= nextTick then
                    -- Nothing is running yet at a kickoff, so the first action starts at once.
                    local kickoff = centered and nextTick == 0
                    local resetting = resets.on and P.freePlay
                    local obs = Observation.build(frame.ball, frame.own, frame.opponent, pads, previous, frame.team)

                    decision = {
                        applyAt = kickoff and frame.tick or frame.tick + ACTION_DELAY,
                        started = os.clock(),
                        spent = 0,
                        thread = coroutine.create(function()
                            return decide(obs, frame.share, resetting)
                        end),
                    }
                    nextTick = frame.tick + (kickoff and TICK_SKIP - ACTION_DELAY or TICK_SKIP)
                end

                return frame
            end
            local function withAction(controls, chosen)
                local out = table.clone(controls)

                out.throttle, out.steer, out.pitch, out.yaw, out.roll = chosen[1], chosen[2], chosen[3], chosen[4], chosen[5]
                out.jump, out.boost, out.handbrake = chosen[6] > 0, chosen[7] > 0, chosen[8] > 0

                return out
            end

            -- Called for every physics tick with the controls the game is about to use.
            drive = function(controls)
                if not enabled or not ready or manualOverride or typing or not P or not P.tick or (blocked and not P.freePlay) or type(controls) ~= 'table' then
                    return controls
                end

                local tick = P.tick
                local slot = tick % HISTORY + 1

                -- After a correction from the server recent ticks can be simulated again. They
                -- have to repeat the input that was sent for them.
                if tick <= newestTick and newestTick - tick < HISTORY then
                    local sent = sentTick[slot] == tick and sentAction[slot]

                    return sent and withAction(controls, sent) or controls
                end

                local frame = think()

                if not frame or os.clock() - lastProgress > 0.7 then
                    return controls
                end
                if decision and tick >= decision.applyAt then
                    if not decision.logits and workTime - decision.spent <= RUSH_LIMIT then
                        advance(decision, math.huge)
                    end
                    if decision.logits then
                        local _, chosen = Policy.select(decision.logits, Observation.flags(frame.own))

                        onTime += ((tick - decision.applyAt <= 1 and 1 or 0) - onTime) * 0.05
                        action, actionStarted, decision = chosen, decision.started, nil

                        for i = 1, 8 do
                            previous[i] = chosen[i]
                        end
                    end
                end
                if action and not actionFresh(os.clock()) then
                    action = nil
                end

                local sent = action or false

                if sent then
                    local last = (tick - 1) % HISTORY + 1
                    local jumpHeld = sentTick[last] == tick - 1 and sentAction[last] and sentAction[last][6] > 0

                    if practice.on and P.freePlay then
                        local good, straight = pcall(Musty.practice, frame.own, frame.ball, frame.team, sourceWorld.ball.body)

                        if not good then
                            practice.on, practice.failed = false, true

                            warnOnce(straight)
                        elseif straight then
                            sent = {1, 0, 0, 0, 0, 0, 0, 0}
                        end
                    end

                    if resets.on and P.freePlay then
                        local good, problem = pcall(Musty.resetPractice, frame.own, frame.ball, frame.team, sourceWorld.ball.body)

                        if not good then
                            resets.on, resets.failed = false, true

                            warnOnce(problem)
                        end
                    -- In matches the musty costs goals, so it is for free play only.
                    elseif P.freePlay then
                        sent = Musty.step(tick, frame.own, frame.ball, frame.team, jumpHeld) or sent
                    end

                    if sent ~= action then
                        for i = 1, 8 do
                            previous[i] = sent[i]
                        end
                    end
                end

                newestTick = tick
                sentTick[slot], sentAction[slot] = tick, sent

                return sent and withAction(controls, sent) or controls
            end

            local function explain(waiting)
                if os.clock() - failureAt < 2 then
                    return 'Data error \u{b7} ' .. failure:gsub('^.-:%d+: ', ''):sub(1, 60)
                end
                if worldMissing and waiting == 'Waiting for match' then
                    return 'Waiting for match \u{b7} Free play not found'
                end

                return waiting
            end

            connect(RunService.Heartbeat, function(dt)
                if not alive then
                    return
                end

                averageFrame = averageFrame * 0.9 + math.min(dt, 0.1) * 0.1

                if not enabled then
                    return
                end

                rebindTurboIfStalled()
                acquire()
                acquireWorld()

                if action and not actionFresh(os.clock()) then
                    action = nil

                    status('ON - COMPUTE DELAY')
                end

                typing = UIS:GetFocusedTextBox() ~= nil

                if typing then
                    if action or decision then
                        reset()
                    end

                    status('ON - INPUT PAUSED')

                    return
                end
                if manualOverride then
                    if action or decision then
                        reset()
                    end

                    status('ON - MANUAL CONTROL')

                    return
                end
                if lastProgress > 0 and os.clock() - lastProgress > 0.8 then
                    if action or decision then
                        reset()
                    end

                    status('ON \u{b7} ' .. explain(waitState()))

                    return
                end

                local worked, why = pcall(function()
                    local frame, waiting = think()

                    if not frame then
                        status('ON \u{b7} ' .. explain(waiting))

                        return
                    end
                    if decision and not decision.logits then
                        advance(decision, Controller.budget(math.max(workTime - decision.spent, 0.0003), decision.applyAt - frame.tick, averageFrame))
                    end
                    if flick.flying and action then
                        statusAt = os.clock()

                        status('ON - Playing' .. (P.freePlay and ' in free play' or '') .. ' - MUSTY FLICK')
                    elseif action and (practice.on or practice.failed) then
                        statusAt = os.clock()

                        if practice.failed then
                            status('ON - Playing - Musty practice does not work here')
                        elseif P.freePlay then
                            status(string.format('ON - Playing in free play - Musty practice - %d of %d hit with the tail', practice.hits, practice.jumps))
                        else
                            status('ON - Playing - Musty practice needs free play')
                        end
                    elseif action and (resets.on or resets.failed) then
                        statusAt = os.clock()

                        if resets.failed then
                            status('ON - Playing - Flip reset practice does not work here')
                        elseif P.freePlay then
                            status(string.format('ON - Playing in free play - Flip reset practice - %d resets from %d balls', resets.done, resets.setups))
                        else
                            status('ON - Playing - Flip reset practice needs free play')
                        end
                    elseif action and os.clock() - statusAt >= 0.25 then
                        statusAt = os.clock()

                        status(string.format('ON - Playing%s - %.0f FPS - %.1f ms per decision - %.0f%% on time', P.freePlay and ' in free play' or '', 1 / math.max(averageFrame, 0.001), workTime * 1000, onTime * 100))
                    end
                end)

                if not worked then
                    fail(why)
                end
            end)

            if enabled then
                acquire()
            end
        end, function(problem)
            return tostring(problem)
        end)

        if ok then
            break
        end
        if alive then
            ready = false

            reset()

            for i = #connections, connectionStart + 1, -1 do
                connections[i]:Disconnect()

                connections[i] = nil
            end
            for i = #hooked, 1, -1 do
                local h = hooked[i]

                if h.object[h.key] == h.wrapper then
                    h.object[h.key] = h.original
                end

                hooked[i] = nil
            end

            P, Input, Prediction, refreshGame = nil, nil, nil, nil

            status(enabled and ('ON \u{b7} ' .. waitState()) or 'OFF')
            warn('[TIKI TIKI] ' .. tostring(err))
            task.wait(2)
        end
    end
end

showControls(UiSettings)
task.spawn(startBot)
