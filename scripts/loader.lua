--[[
    Key system loader + script picker.
    The website serves this file at /loader.lua and fills in the four
    values below automatically. Players run:
        loadstring(game:HttpGet("https://YOUR-SITE/loader.lua"))()

    Flow: key window -> pick a game -> pick a kind of script -> it runs.
    A saved, still-valid key skips straight to the picker.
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

local function apiUrl(path, key, extra)
    return BASE .. path
        .. "?key=" .. HttpService:UrlEncode(key)
        .. "&hwid=" .. HttpService:UrlEncode(HWID)
        .. "&place=" .. tostring(game.PlaceId)
        .. (extra or "")
end

local function getJson(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if not ok then return nil, "Couldn't reach the server. Try again." end
    local ok2, data = pcall(function()
        return HttpService:JSONDecode(body)
    end)
    if not ok2 or type(data) ~= "table" then return nil, "The server sent a bad reply. Try again." end
    return data
end

local function checkKey(key)
    local data, err = getJson(apiUrl("/api/verify", key))
    if not data then return false, err end
    return data.valid == true, tostring(data.message or "Unknown error")
end

local function runScript(key, gameId, scriptId)
    local ok, src = pcall(function()
        return game:HttpGet(apiUrl("/api/script", key, "&game=" .. tostring(gameId) .. "&script=" .. tostring(scriptId)))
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

-------------------------------------------------------------------- UI kit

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
    warn    = Color3.fromRGB(251, 191, 36),
    bad     = Color3.fromRGB(248, 113, 113),
}

local function make(class, props, children)
    local obj = Instance.new(class)
    for k, v in pairs(props or {}) do obj[k] = v end
    for _, child in ipairs(children or {}) do child.Parent = obj end
    return obj
end

local function corner(r) return make("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function stroke(color) return make("UIStroke", { Color = color, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }) end
local function gradient() return make("UIGradient", { Color = ColorSequence.new(COLORS.accent, COLORS.accent2), Rotation = 20 }) end

local function statusColor(status)
    local s = string.lower(tostring(status or ""))
    if s == "working" then return COLORS.good end
    if s == "patched" then return COLORS.bad end
    return COLORS.warn
end

local function guiParent()
    if gethui then
        local ok, hui = pcall(gethui)
        if ok and hui then return hui end
    end
    local ok, core = pcall(function() return game:GetService("CoreGui") end)
    if ok and core then return core end
    return LocalPlayer:WaitForChild("PlayerGui")
end

-- Makes the hub window (header, close button, dragging, phone scaling).
-- Only one window exists at a time: making a new one removes the old one.
local function createWindow(height)
    local guiName = HUB_NAME .. "_UI"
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
        Size = UDim2.fromOffset(380, height),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = COLORS.bg,
        BorderSizePixel = 0,
        Parent = gui,
    }, { corner(14) })
    local outline = make("UIStroke", { Thickness = 1.5, Color = Color3.new(1, 1, 1), Parent = main })
    gradient().Parent = outline

    local connections = {}

    -- Shrink on small phone screens.
    local scale = make("UIScale", { Parent = main })
    local function rescale()
        local cam = workspace.CurrentCamera
        local vp = cam and cam.ViewportSize or Vector2.new(1000, 1000)
        scale.Scale = math.clamp(math.min((vp.X - 24) / 380, (vp.Y - 24) / height), 0.55, 1)
    end
    rescale()
    if workspace.CurrentCamera then
        table.insert(connections, workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale))
    end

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
        Size = UDim2.new(1, -160, 0, 20), Position = UDim2.fromOffset(64, 15),
        BackgroundTransparency = 1, Text = HUB_NAME, Font = Enum.Font.GothamBold, TextSize = 17,
        TextColor3 = COLORS.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = header,
    })
    local subtitle = make("TextLabel", {
        Size = UDim2.new(1, -160, 0, 16), Position = UDim2.fromOffset(64, 35),
        BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 13,
        TextColor3 = COLORS.muted, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = header,
    })
    local closeBtn = make("TextButton", {
        Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -48, 0, 18),
        BackgroundColor3 = COLORS.surface, Text = "X", Font = Enum.Font.GothamBold, TextSize = 14,
        TextColor3 = COLORS.muted, AutoButtonColor = true, Parent = header,
    }, { corner(8) })
    closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

    local status = make("TextLabel", {
        Size = UDim2.new(1, -36, 0, 30), Position = UDim2.new(0, 18, 1, -40),
        BackgroundTransparency = 1, Text = "", Font = Enum.Font.Gotham, TextSize = 12,
        TextColor3 = COLORS.muted, TextWrapped = true, Parent = main,
    })
    local function setStatus(text, color)
        status.Text = text
        status.TextColor3 = color or COLORS.muted
    end

    -- Drag by the header (mouse + touch).
    local dragging, dragStart, startPos
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPos = true, input.Position, main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    table.insert(connections, UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end))

    gui.AncestryChanged:Connect(function()
        if not gui.Parent then
            for _, c in ipairs(connections) do c:Disconnect() end
        end
    end)

    return { gui = gui, main = main, header = header, subtitle = subtitle, setStatus = setStatus }
end

local function button(parent, text, pos, size, color, useGradient)
    local b = make("TextButton", {
        Size = size, Position = pos, BackgroundColor3 = useGradient and Color3.new(1, 1, 1) or color,
        Text = text, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1),
        AutoButtonColor = true, Parent = parent,
    }, { corner(10) })
    if useGradient then gradient().Parent = b end
    if color == COLORS.surface then stroke(COLORS.border).Parent = b end
    return b
end

-------------------------------------------------------------------- screens

local showKeyWindow, showPicker

-- Step 1: ask for a key.
function showKeyWindow()
    local win = createWindow(262)
    win.subtitle.Text = "Key System"
    win.setStatus("Tap Get Key, finish the checkpoints, then paste your key.")

    local keyBox = make("TextBox", {
        Size = UDim2.new(1, -36, 0, 44), Position = UDim2.fromOffset(18, 76),
        BackgroundColor3 = COLORS.surface, Text = "", PlaceholderText = "Paste your key here...",
        PlaceholderColor3 = COLORS.muted, TextColor3 = COLORS.text, Font = Enum.Font.Code, TextSize = 14,
        ClearTextOnFocus = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = win.main,
    }, { corner(10), stroke(COLORS.border), make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }) })

    local getKeyBtn = button(win.main, "Get Key", UDim2.fromOffset(18, 132), UDim2.new(0.5, -24, 0, 42), COLORS.surface, false)
    local checkBtn = button(win.main, "Check Key", UDim2.new(0.5, 6, 0, 132), UDim2.new(0.5, -24, 0, 42), nil, true)
    local discordBtn = button(win.main, "Copy Discord Invite", UDim2.fromOffset(18, 184), UDim2.new(1, -36, 0, 34), COLORS.discord, false)
    discordBtn.TextSize = 13

    getKeyBtn.MouseButton1Click:Connect(function()
        local link = BASE .. "/getkey"
        if copy(link) then
            win.setStatus("Key link copied! Paste it in your browser.", COLORS.good)
        else
            win.setStatus("Open this link: " .. link, COLORS.text)
        end
    end)

    discordBtn.MouseButton1Click:Connect(function()
        if copy(DISCORD) then
            win.setStatus("Discord invite copied!", COLORS.good)
        else
            win.setStatus(DISCORD, COLORS.text)
        end
    end)

    local busy = false
    local function submit()
        if busy then return end
        local key = (keyBox.Text or ""):gsub("%s+", "")
        if key == "" then
            win.setStatus("Paste your key first.", COLORS.bad)
            return
        end
        busy = true
        win.setStatus("Checking key...", COLORS.muted)
        local valid, message = checkKey(key)
        busy = false
        if not valid then
            win.setStatus(message, COLORS.bad)
            return
        end
        saveKey(key)
        win.setStatus("Key valid!", COLORS.good)
        task.wait(0.4)
        showPicker(key)
    end

    checkBtn.MouseButton1Click:Connect(submit)
    keyBox.FocusLost:Connect(function(enterPressed)
        if enterPressed then submit() end
    end)
end

-- Step 2 + 3: pick a game, then pick the kind of script.
function showPicker(key)
    local data, err = getJson(apiUrl("/api/scripts", key))
    if not data then
        notify(err)
        return
    end
    if data.valid ~= true then
        forgetKey()
        notify(tostring(data.message or "Your key isn't valid anymore."))
        showKeyWindow()
        return
    end
    local games = type(data.games) == "table" and data.games or {}
    if #games == 0 then
        notify("No scripts are set up yet. Check our Discord!")
        return
    end

    local win = createWindow(380)

    local backBtn = make("TextButton", {
        Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -88, 0, 18),
        BackgroundColor3 = COLORS.surface, Text = "<", Font = Enum.Font.GothamBold, TextSize = 16,
        TextColor3 = COLORS.muted, AutoButtonColor = true, Visible = false, Parent = win.header,
    }, { corner(8) })

    local list = make("ScrollingFrame", {
        Size = UDim2.new(1, -36, 1, -116), Position = UDim2.fromOffset(18, 68),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
        ScrollBarImageColor3 = COLORS.border, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, Parent = win.main,
    }, {
        make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
        make("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 1) }),
    })

    local function clear()
        for _, child in ipairs(list:GetChildren()) do
            if child:IsA("GuiButton") then child:Destroy() end
        end
        list.CanvasPosition = Vector2.new(0, 0)
    end

    local function row(order, title, sub, pill, pillColor, onClick)
        local b = make("TextButton", {
            Size = UDim2.new(1, 0, 0, 54), BackgroundColor3 = COLORS.surface, Text = "",
            AutoButtonColor = true, LayoutOrder = order, Parent = list,
        }, { corner(10), stroke(COLORS.border) })
        make("TextLabel", {
            Size = UDim2.new(1, -110, 0, 18), Position = UDim2.fromOffset(14, 9), BackgroundTransparency = 1,
            Text = title, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = COLORS.text,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b,
        })
        make("TextLabel", {
            Size = UDim2.new(1, -110, 0, 16), Position = UDim2.fromOffset(14, 29), BackgroundTransparency = 1,
            Text = sub, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = COLORS.muted,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = b,
        })
        make("TextLabel", {
            Size = UDim2.fromOffset(90, 20), Position = UDim2.new(1, -102, 0.5, -10), BackgroundTransparency = 1,
            Text = pill, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = pillColor,
            TextXAlignment = Enum.TextXAlignment.Right, Parent = b,
        })
        b.MouseButton1Click:Connect(onClick)
    end

    local function run(g, s)
        if string.lower(tostring(g.status)) == "patched" then
            win.setStatus(g.name .. " is patched right now. Check our Discord.", COLORS.bad)
            return
        end
        win.setStatus("Loading " .. s.name .. "...", COLORS.good)
        task.wait(0.3)
        win.gui:Destroy()
        runScript(key, g.id, s.id)
    end

    local showGames

    local function showScripts(g)
        clear()
        backBtn.Visible = true
        win.subtitle.Text = g.name
        for i, s in ipairs(g.scripts) do
            row(i, s.name, g.name, "Run >", COLORS.accent2, function() run(g, s) end)
        end
        win.setStatus("What kind of script do you want?")
    end

    function showGames()
        clear()
        backBtn.Visible = false
        win.subtitle.Text = "Pick a game"
        for i, g in ipairs(games) do
            local scripts = type(g.scripts) == "table" and g.scripts or {}
            local count = #scripts .. (#scripts == 1 and " script" or " scripts")
            local sub = (g.here and "You're in this game · " or g.universal and "Works in any game · " or "") .. count
            row(i, g.name, sub, tostring(g.status or ""), statusColor(g.status), function()
                if #scripts == 1 then
                    run(g, scripts[1])
                else
                    showScripts(g)
                end
            end)
        end
        win.setStatus("Which game do you want a script for?")
    end

    backBtn.MouseButton1Click:Connect(showGames)
    showGames()
end

-------------------------------------------------------------------- start

local saved = readSavedKey()
if saved then
    showPicker(saved)
else
    showKeyWindow()
end
