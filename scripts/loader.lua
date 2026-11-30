--[[
    Key system loader.
    The website serves this file at /loader.lua and fills in the four
    values below automatically. Players run:
        loadstring(game:HttpGet("https://YOUR-SITE/loader.lua"))()
]]

local BASE     = __BASE_URL__
local HUB_NAME = __HUB_NAME__
local DISCORD  = __DISCORD__
local KEY_FILE = __KEY_FILE__

local HttpService = game:GetService("HttpService")
local Players     = game:GetService("Players")
local StarterGui  = game:GetService("StarterGui")
local UIS         = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-------------------------------------------------------------------- helpers

local function notify(text, duration)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = HUB_NAME, Text = text, Duration = duration or 5 })
    end)
end

local function getHwid()
    local ok, id = pcall(function()
        return game:GetService("RbxAnalyticsService"):GetClientId()
    end)
    if ok and type(id) == "string" and id ~= "" then return id end
    if gethwid then
        local ok2, hw = pcall(gethwid)
        if ok2 and hw then return tostring(hw) end
    end
    return "uid-" .. tostring(LocalPlayer.UserId)
end
local HWID = getHwid()

local function copy(text)
    local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
    if fn then
        return (pcall(fn, text))
    end
    return false
end

local function readSavedKey()
    if not (isfile and readfile) then return nil end
    local ok, data = pcall(function()
        if isfile(KEY_FILE) then return readfile(KEY_FILE) end
    end)
    if ok and type(data) == "string" then
        data = data:gsub("%s+", "")
        if data ~= "" then return data end
    end
    return nil
end

local function saveKey(key)
    if writefile then pcall(writefile, KEY_FILE, key) end
end

local function forgetKey()
    if delfile and isfile then
        pcall(function()
            if isfile(KEY_FILE) then delfile(KEY_FILE) end
        end)
    end
end

local function apiUrl(path, key)
    return BASE .. path
        .. "?key=" .. HttpService:UrlEncode(key)
        .. "&hwid=" .. HttpService:UrlEncode(HWID)
        .. "&place=" .. tostring(game.PlaceId)
end

local function checkKey(key)
    local ok, body = pcall(function()
        return game:HttpGet(apiUrl("/api/verify", key))
    end)
    if not ok then return false, "Couldn't reach the key server. Try again." end
    local ok2, data = pcall(function()
        return HttpService:JSONDecode(body)
    end)
    if not ok2 or type(data) ~= "table" then return false, "Key server sent a bad reply. Try again." end
    return data.valid == true, tostring(data.message or "Unknown error")
end

local function loadHub(key)
    local ok, src = pcall(function()
        return game:HttpGet(apiUrl("/api/script", key))
    end)
    if not ok then
        notify("Couldn't download the script. Try again.")
        return
    end
    local fn, err = loadstring(src)
    if not fn then
        notify("Script error: " .. tostring(err))
        return
    end
    task.spawn(fn)
end

-------------------------------------------------------------------- saved key

local saved = readSavedKey()
if saved then
    local valid = checkKey(saved)
    if valid then
        notify("Key accepted. Loading...", 3)
        loadHub(saved)
        return
    end
    forgetKey()
end

-------------------------------------------------------------------- key window

local COLORS = {
    bg      = Color3.fromRGB(14, 14, 24),
    surface = Color3.fromRGB(24, 24, 38),
    border  = Color3.fromRGB(48, 48, 72),
    text    = Color3.fromRGB(236, 236, 245),
    muted   = Color3.fromRGB(154, 154, 181),
    accent  = Color3.fromRGB(139, 92, 246),
    accent2 = Color3.fromRGB(34, 211, 238),
    discord = Color3.fromRGB(88, 101, 242),
    good    = Color3.fromRGB(74, 222, 128),
    bad     = Color3.fromRGB(248, 113, 113),
}

local function guiParent()
    if gethui then
        local ok, hui = pcall(gethui)
        if ok and hui then return hui end
    end
    local ok, core = pcall(function() return game:GetService("CoreGui") end)
    if ok and core then return core end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function make(class, props, children)
    local obj = Instance.new(class)
    for k, v in pairs(props or {}) do obj[k] = v end
    for _, child in ipairs(children or {}) do child.Parent = obj end
    return obj
end

local function corner(r) return make("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function stroke(color) return make("UIStroke", { Color = color, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function gradient() return make("UIGradient", { Color = ColorSequence.new(COLORS.accent, COLORS.accent2), Rotation = 20 }) end

local guiName = HUB_NAME .. "_KeySystem"
local parent = guiParent()
local old = parent:FindFirstChild(guiName)
if old then old:Destroy() end

local gui = make("ScreenGui", {
    Name = guiName,
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
})
if not pcall(function() gui.Parent = parent end) then
    gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

local main = make("Frame", {
    Size = UDim2.fromOffset(380, 262),
    Position = UDim2.fromScale(0.5, 0.5),
    AnchorPoint = Vector2.new(0.5, 0.5),
    BackgroundColor3 = COLORS.bg,
    BorderSizePixel = 0,
    Parent = gui,
}, { corner(14) })
local outline = make("UIStroke", { Thickness = 1.5, Color = Color3.new(1, 1, 1), Parent = main })
gradient().Parent = outline

-- Shrink the window on small phone screens.
local scale = make("UIScale", { Parent = main })
local function rescale()
    local cam = workspace.CurrentCamera
    local w = cam and cam.ViewportSize.X or 1000
    scale.Scale = math.clamp((w - 24) / 380, 0.6, 1)
end
rescale()
if workspace.CurrentCamera then
    workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end

-- Header (also the drag handle)
local header = make("Frame", { Size = UDim2.new(1, 0, 0, 64), BackgroundTransparency = 1, Parent = main })
local badge = make("Frame", {
    Size = UDim2.fromOffset(36, 36), Position = UDim2.fromOffset(18, 16),
    BackgroundColor3 = Color3.new(1, 1, 1), Parent = header,
}, { corner(10), gradient() })
make("TextLabel", {
    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
    Text = string.upper(string.sub(HUB_NAME, 1, 1)), Font = Enum.Font.GothamBlack, TextSize = 18,
    TextColor3 = Color3.new(1, 1, 1), Parent = badge,
})
make("TextLabel", {
    Size = UDim2.new(1, -120, 0, 20), Position = UDim2.fromOffset(64, 15),
    BackgroundTransparency = 1, Text = HUB_NAME, Font = Enum.Font.GothamBold, TextSize = 17,
    TextColor3 = COLORS.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    Parent = header,
})
make("TextLabel", {
    Size = UDim2.new(1, -120, 0, 16), Position = UDim2.fromOffset(64, 35),
    BackgroundTransparency = 1, Text = "Key System", Font = Enum.Font.Gotham, TextSize = 13,
    TextColor3 = COLORS.muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = header,
})
local closeBtn = make("TextButton", {
    Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -48, 0, 18),
    BackgroundColor3 = COLORS.surface, Text = "X", Font = Enum.Font.GothamBold, TextSize = 14,
    TextColor3 = COLORS.muted, AutoButtonColor = true, Parent = header,
}, { corner(8) })

-- Key input
local keyBox = make("TextBox", {
    Size = UDim2.new(1, -36, 0, 44), Position = UDim2.fromOffset(18, 76),
    BackgroundColor3 = COLORS.surface, Text = "", PlaceholderText = "Paste your key here...",
    PlaceholderColor3 = COLORS.muted, TextColor3 = COLORS.text, Font = Enum.Font.Code, TextSize = 14,
    ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = main,
}, { corner(10), stroke(COLORS.border), make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }) })

-- Buttons
local function button(text, pos, size, color, useGradient)
    local b = make("TextButton", {
        Size = size, Position = pos, BackgroundColor3 = useGradient and Color3.new(1, 1, 1) or color,
        Text = text, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1),
        AutoButtonColor = true, Parent = main,
    }, { corner(10) })
    if useGradient then gradient().Parent = b end
    if not useGradient and color == COLORS.surface then stroke(COLORS.border).Parent = b end
    return b
end

local getKeyBtn = button("Get Key", UDim2.fromOffset(18, 132), UDim2.new(0.5, -24, 0, 42), COLORS.surface, false)
local checkBtn  = button("Check Key", UDim2.new(0.5, 6, 0, 132), UDim2.new(0.5, -24, 0, 42), nil, true)
local discordBtn = button("Copy Discord Invite", UDim2.fromOffset(18, 184), UDim2.new(1, -36, 0, 34), COLORS.discord, false)
discordBtn.TextSize = 13

local status = make("TextLabel", {
    Size = UDim2.new(1, -36, 0, 30), Position = UDim2.fromOffset(18, 224),
    BackgroundTransparency = 1, Text = "Tap Get Key, finish the checkpoints, then paste your key.",
    Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = COLORS.muted, TextWrapped = true, Parent = main,
})

local function setStatus(text, color)
    status.Text = text
    status.TextColor3 = color or COLORS.muted
end

-- Dragging (mouse + touch) by the header
do
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, input.Position, main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

-------------------------------------------------------------------- button actions

closeBtn.MouseButton1Click:Connect(function()
    gui:Destroy()
end)

getKeyBtn.MouseButton1Click:Connect(function()
    local link = BASE .. "/getkey"
    if copy(link) then
        setStatus("Key link copied! Paste it in your browser.", COLORS.good)
    else
        setStatus("Open this link: " .. link, COLORS.text)
    end
end)

discordBtn.MouseButton1Click:Connect(function()
    if copy(DISCORD) then
        setStatus("Discord invite copied!", COLORS.good)
    else
        setStatus(DISCORD, COLORS.text)
    end
end)

local busy = false
local function submit()
    if busy then return end
    local key = (keyBox.Text or ""):gsub("%s+", "")
    if key == "" then
        setStatus("Paste your key first.", COLORS.bad)
        return
    end
    busy = true
    setStatus("Checking key...", COLORS.muted)
    local valid, message = checkKey(key)
    busy = false
    if not valid then
        setStatus(message, COLORS.bad)
        return
    end
    saveKey(key)
    setStatus("Key valid! Loading...", COLORS.good)
    task.wait(0.5)
    gui:Destroy()
    loadHub(key)
end

checkBtn.MouseButton1Click:Connect(submit)
keyBox.FocusLost:Connect(function(enterPressed)
    if enterPressed then submit() end
end)
