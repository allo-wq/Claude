-- cutrr loader. Set getgenv().cutrr_key to skip the key window.
local PAYLOAD_URL = "https://cutrr.xyz/v1/payload/deadwire-free"
local KEY_PAGE = "https://cutrr.xyz/k/w7wl2vf1bqie"
local SCRIPT_NAME = "DeadWire Free"
local KEY_NEEDED = true
local BASE_URL, SLUG = PAYLOAD_URL:match("^(.*)/v1/payload/([^/]+)$")
local KEY_FILE = "cutrr_" .. SLUG .. ".key"
local MESSAGES = {
  BUSY = "The server stayed busy after several retries. Try again in a minute.",
  SERVER_ERROR = "cutrr had a problem answering. Run the script again in a moment.",
  NETWORK_ERROR = "Could not reach cutrr. Check your connection and run the script again.",
  NO_RESPONSE = "cutrr did not answer within 25 seconds. Run the script again.",
  EXECUTOR_UNSUPPORTED = "This executor has no HTTP request function or no loadstring, and the loader needs both.",
  LOADSTRING_HOOKED = "loadstring was replaced by another script, so the loader stopped. Rejoin and run only this script.",
  LOADSTRING_ERROR = "The downloaded script did not compile. Run it again; if it keeps happening, tell the script owner.",
  ALREADY_RUNNING = "The script already ran in this game session, so the second run was skipped.",
  EXECUTION_ERROR = "The script stopped with an error. The error was sent to the script owner.",
}

-- Taken first, before anything else in this run can swap it.
local native_loadstring = loadstring

local function say(code, detail)
  local line = "[cutrr] " .. code .. ": " .. (detail or MESSAGES[code] or "")
  if type(warn) == "function" then warn(line) else print(line) end
  return line
end

local function urlEncode(value)
  return (tostring(value):gsub("[^%w%-_%.~]", function(c)
    return string.format("%%%02X", string.byte(c))
  end))
end

local function cleanKey(value)
  return (tostring(value or ""):gsub("%s", "")):upper()
end

local function readHwid()
  local ok, hwid = pcall(function()
    return game:GetService("RbxAnalyticsService"):GetClientId()
  end)
  if not ok or type(hwid) ~= "string" or hwid == "" then
    error("cutrr: could not read the HWID from RbxAnalyticsService:GetClientId()")
  end
  return hwid
end

local function readUser()
  local ok, id = pcall(function()
    return game:GetService("Players").LocalPlayer.UserId
  end)
  if not ok or type(id) ~= "number" then
    error("cutrr: could not read your Roblox user id")
  end
  return tostring(id)
end

-- The game the player is in. The server's game lock matches the place first, then the universe.
local function readGame()
  local place, universe = "", ""
  pcall(function() place = tostring(game.PlaceId or "") end)
  pcall(function() universe = tostring(game.GameId or "") end)
  return place, universe
end

-- The executor's own name. A player can fake it, so the server treats it as a hint for the owner's executor rules.
local function readExecutor()
  if type(identifyexecutor) == "function" then
    local ok, name, version = pcall(identifyexecutor)
    if ok and type(name) == "string" and name ~= "" then
      if type(version) == "string" and version ~= "" then
        name = name .. " v" .. version:gsub("^[vV]", "")
      end
      return name:sub(1, 40)
    end
  end
  return "unknown"
end

local function findRequest()
  local send = request or http_request or (syn and syn.request) or (http and http.request)
  if not send or type(native_loadstring) ~= "function" then
    error(say("EXECUTOR_UNSUPPORTED"), 0)
  end
  return send
end

local function sleep(seconds)
  if task and task.wait then
    task.wait(seconds)
  elseif type(wait) == "function" then
    wait(seconds)
  end
end

-- loadstring was swapped by something else (a dump attempt). Only the identity is checked: executor-specific hook or closure checks can be wrong on a supported executor and would block every run there.
local function loadstringHooked()
  if loadstring ~= native_loadstring then return true end
  return false
end

local hwid = readHwid()
local user = readUser()
local place, universe = readGame()
local executor = readExecutor()
local send = findRequest()

local env = type(getgenv) == "function" and getgenv() or _G
local RUN_FLAG = "cutrr_ran_" .. SLUG
if env[RUN_FLAG] and not env.cutrr_force then
  say("ALREADY_RUNNING")
  return
end

-- One request with a 25 second limit when the executor has task.spawn; otherwise a plain call.
local function timedRequest(options)
  if not (task and task.spawn and task.wait) then
    return pcall(send, options)
  end
  local done, ok, res = false, false, nil
  task.spawn(function()
    ok, res = pcall(send, options)
    done = true
  end)
  local waited = 0
  while not done and waited < 25 do
    waited = waited + (task.wait(0.1) or 0.1)
  end
  if not done then
    return false, "NO_RESPONSE"
  end
  return ok, res
end

-- Returns the script text, or nil, a code and the server's message.
local function fetchPayload(key)
  local url = PAYLOAD_URL .. "?fmt=2&key=" .. urlEncode(key or "") .. "&hwid=" .. urlEncode(hwid) .. "&user=" .. urlEncode(user)
    .. "&place=" .. urlEncode(place) .. "&universe=" .. urlEncode(universe) .. "&exec=" .. urlEncode(executor)
  for attempt = 1, 4 do
    local ok, res = timedRequest({ Url = url, Method = "GET" })
    if not ok then
      return nil, res == "NO_RESPONSE" and "NO_RESPONSE" or "NETWORK_ERROR"
    end
    if type(res) ~= "table" then
      return nil, "NETWORK_ERROR"
    end
    local status = res.StatusCode or res.Status
    local body = type(res.Body) == "string" and res.Body or ""
    if status == 200 then
      return body
    end
    local code, message = body:match("^([A-Z_]+): (.*)$")
    if code == "RATE_LIMITED" then
      if attempt == 4 then
        return nil, "BUSY"
      end
      local seconds = tonumber(message:match("retry=(%d+)")) or 5
      say("RATE_LIMITED", "The server is busy, retrying in " .. seconds .. "s.")
      sleep(math.min(seconds, 30))
    elseif code then
      return nil, code, message
    else
      return nil, "SERVER_ERROR", "HTTP " .. tostring(status)
    end
  end
  return nil, "BUSY"
end

local function envKey()
  local env = type(getgenv) == "function" and getgenv() or nil
  local key = (env and env.cutrr_key) or _G.cutrr_key
  if type(key) == "string" and key ~= "" then
    return cleanKey(key)
  end
  return nil
end

local function savedKey()
  if type(isfile) ~= "function" or type(readfile) ~= "function" then
    return nil
  end
  local ok, value = pcall(function()
    if isfile(KEY_FILE) then
      return readfile(KEY_FILE)
    end
  end)
  if ok and type(value) == "string" and value ~= "" then
    return cleanKey(value)
  end
  return nil
end

local function saveKey(key)
  if type(writefile) == "function" then
    pcall(writefile, KEY_FILE, key)
  end
end

-- Holding Shift while the script loads skips the saved key even when it still works, so a player who bought
-- a new key is not stuck on an old one that has not expired or been revoked yet. Desktop only (keyboard).
local function wantsNewKey()
  local ok, uis = pcall(function() return game:GetService("UserInputService") end)
  if not ok or not uis then return false end
  local heldOk, held = pcall(function()
    return uis:IsKeyDown(Enum.KeyCode.LeftShift) or uis:IsKeyDown(Enum.KeyCode.RightShift)
  end)
  return heldOk and held == true
end

-- Mobile/console have no Shift key, so a saved key that still works gets a brief, tappable "Change key" pill
-- instead. Ignored (and instant) if nothing is tapped, so it costs normal players under 2 seconds.
local function offerChangeKey()
  local ok, player = pcall(function() return game:GetService("Players").LocalPlayer end)
  if not ok or not player then return false end
  local gui = Instance.new("ScreenGui")
  gui.Name = "cutrr_change_key"
  gui.ResetOnSpawn = false
  gui.IgnoreGuiInset = true
  gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
  gui.DisplayOrder = 2147483647
  local parent = nil
  if type(gethui) == "function" then
    local okUi, ui = pcall(gethui)
    if okUi then parent = ui end
  end
  if not parent then
    local okCore, core = pcall(function() return game:GetService("CoreGui") end)
    if okCore then parent = core end
  end
  if not parent or not pcall(function() gui.Parent = parent end) then
    gui.Parent = player:WaitForChild("PlayerGui")
  end
  local btn = Instance.new("TextButton")
  btn.AnchorPoint = Vector2.new(1, 1)
  btn.Position = UDim2.new(1, -16, 1, -16)
  btn.Size = UDim2.fromOffset(150, 36)
  btn.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
  btn.BackgroundTransparency = 0.1
  btn.BorderSizePixel = 0
  btn.AutoButtonColor = false
  btn.Font = Enum.Font.GothamBold
  btn.TextSize = 13
  btn.TextColor3 = Color3.fromRGB(255, 255, 255)
  btn.Text = "Use a different key"
  btn.ZIndex = 2147483647
  btn.Parent = gui
  local corner = Instance.new("UICorner")
  corner.CornerRadius = UDim.new(0, 10)
  corner.Parent = btn
  local stroke = Instance.new("UIStroke")
  stroke.Color = Color3.fromRGB(52, 54, 66)
  stroke.Thickness = 1
  stroke.Parent = btn
  local tapped = false
  btn.MouseButton1Click:Connect(function() tapped = true end)
  local deadline = os.clock() + 2.5
  repeat sleep(0.05) until tapped or os.clock() >= deadline
  gui:Destroy()
  return tapped
end

local function forgetKey()
  if type(delfile) == "function" then
    pcall(delfile, KEY_FILE)
  end
end

-- The key bar: a slim bar at the top of the screen, above every other UI, over a darkened game.
-- Returns the key and the script text, or nil when the player closes it.
local function promptKey(message)
  local Players = game:GetService("Players")
  local TweenService = game:GetService("TweenService")

  local ACCENT = Color3.fromRGB(10, 132, 255)
  local BAR = Color3.fromRGB(14, 15, 20)
  local FIELD = Color3.fromRGB(27, 29, 38)
  local LINE = Color3.fromRGB(52, 54, 66)
  local TEXT = Color3.fromRGB(255, 255, 255)
  local MUTED = Color3.fromRGB(167, 171, 184)
  local RED = Color3.fromRGB(255, 138, 138)
  local GREEN = Color3.fromRGB(110, 231, 160)
  local WIDTH = 680

  local function tween(target, seconds, goal)
    local t = TweenService:Create(target, TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), goal)
    t:Play()
    return t
  end

  local function new(class, props, parentObject)
    local object = Instance.new(class)
    for k, v in pairs(props) do
      object[k] = v
    end
    object.Parent = parentObject
    return object
  end

  local function round(target, radius)
    new("UICorner", { CornerRadius = UDim.new(0, radius) }, target)
  end

  local function stroke(target, color)
    return new("UIStroke", { Color = color, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, target)
  end

  local gui = Instance.new("ScreenGui")
  gui.Name = "cutrr_key"
  gui.ResetOnSpawn = false
  gui.IgnoreGuiInset = true
  gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
  gui.DisplayOrder = 2147483647
  local parent = nil
  if type(gethui) == "function" then
    local ok, ui = pcall(gethui)
    if ok then parent = ui end
  end
  if not parent then
    local ok, core = pcall(function() return game:GetService("CoreGui") end)
    if ok then parent = core end
  end
  if not parent or not pcall(function() gui.Parent = parent end) then
    gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
  end

  local dim = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, gui)

  local holder = new("Frame", {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 30),
    Size = UDim2.fromOffset(WIDTH, 120),
    BackgroundTransparency = 1,
    ZIndex = 2,
  }, gui)
  local scale = new("UIScale", { Scale = 1 }, holder)
  local camera = workspace.CurrentCamera
  local function fit()
    if camera then
      scale.Scale = math.min(1, (camera.ViewportSize.X - 24) / WIDTH)
    end
  end
  fit()
  if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit) end

  local bar = new("Frame", {
    Position = UDim2.fromOffset(0, 0),
    Size = UDim2.fromOffset(WIDTH, 62),
    BackgroundColor3 = BAR,
    BackgroundTransparency = 0.04,
    BorderSizePixel = 0,
    ZIndex = 2,
  }, holder)
  round(bar, 16)
  stroke(bar, LINE)

  new("TextLabel", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(18, 12),
    Size = UDim2.fromOffset(120, 20),
    Font = Enum.Font.GothamBold,
    TextSize = 15,
    TextColor3 = TEXT,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    Text = SCRIPT_NAME,
    ZIndex = 3,
  }, bar)
  new("TextLabel", {
    BackgroundTransparency = 1,
    Position = UDim2.fromOffset(18, 32),
    Size = UDim2.fromOffset(120, 16),
    Font = Enum.Font.GothamMedium,
    TextSize = 11,
    TextColor3 = MUTED,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "Key required",
    ZIndex = 3,
  }, bar)

  local box = new("TextBox", {
    Position = UDim2.fromOffset(148, 10),
    Size = UDim2.fromOffset(264, 42),
    BackgroundColor3 = FIELD,
    BorderSizePixel = 0,
    ClearTextOnFocus = false,
    Font = Enum.Font.Code,
    TextSize = 14,
    TextColor3 = TEXT,
    PlaceholderText = "Paste key",
    PlaceholderColor3 = Color3.fromRGB(110, 114, 128),
    Text = "",
    ZIndex = 3,
  }, bar)
  round(box, 10)
  local boxStroke = stroke(box, LINE)
  new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)

  local function button(text, x, w, primary)
    local b = new("TextButton", {
      Position = UDim2.fromOffset(x, 10),
      Size = UDim2.fromOffset(w, 42),
      BackgroundColor3 = primary and ACCENT or BAR,
      BackgroundTransparency = primary and 0 or 1,
      BorderSizePixel = 0,
      AutoButtonColor = false,
      Font = Enum.Font.GothamBold,
      TextSize = 14,
      TextColor3 = TEXT,
      Text = text,
      ZIndex = 3,
    }, bar)
    round(b, 10)
    if not primary then stroke(b, LINE) end
    b.MouseEnter:Connect(function()
      if primary then tween(b, 0.15, { BackgroundColor3 = Color3.fromRGB(64, 156, 255) }) else tween(b, 0.15, { BackgroundTransparency = 0.6, BackgroundColor3 = FIELD }) end
    end)
    b.MouseLeave:Connect(function()
      if primary then tween(b, 0.15, { BackgroundColor3 = ACCENT }) else tween(b, 0.15, { BackgroundTransparency = 1 }) end
    end)
    return b
  end

  local unlock = button("Unlock", 420, 92, true)
  local getKey = button("Get key", 520, 96, false)

  local close = new("TextButton", {
    Position = UDim2.fromOffset(626, 10),
    Size = UDim2.fromOffset(42, 42),
    BackgroundColor3 = FIELD,
    BackgroundTransparency = 0.4,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = MUTED,
    Text = "X",
    ZIndex = 3,
  }, bar)
  round(close, 10)
  close.MouseEnter:Connect(function() tween(close, 0.15, { BackgroundTransparency = 0, TextColor3 = TEXT }) end)
  close.MouseLeave:Connect(function() tween(close, 0.15, { BackgroundTransparency = 0.4, TextColor3 = MUTED }) end)

  local pill = new("TextLabel", {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 74),
    Size = UDim2.fromOffset(0, 32),
    AutomaticSize = Enum.AutomaticSize.X,
    BackgroundColor3 = BAR,
    BackgroundTransparency = 0.04,
    BorderSizePixel = 0,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = MUTED,
    Text = message,
    ZIndex = 3,
  }, holder)
  round(pill, 16)
  new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, pill)

  local function say(text, color)
    pill.Text = text
    pill.TextColor3 = color or MUTED
  end

  box.Focused:Connect(function() tween(boxStroke, 0.15, { Color = ACCENT }) end)
  box.FocusLost:Connect(function() tween(boxStroke, 0.15, { Color = LINE }) end)

  holder.Position = UDim2.new(0.5, 0, 0, -90)
  tween(dim, 0.25, { BackgroundTransparency = 0.5 })
  tween(holder, 0.35, { Position = UDim2.new(0.5, 0, 0, 30) })

  local result = nil
  local busy = false
  local function submit()
    if busy then return end
    local key = cleanKey(box.Text)
    if key == "" then
      say("Paste your key first.", RED)
      return
    end
    busy = true
    unlock.Text = "..."
    say("Checking your key...", MUTED)
    local body, code, message = fetchPayload(key)
    busy = false
    unlock.Text = "Unlock"
    if body then
      saveKey(key)
      say("Key accepted. Loading the script.", GREEN)
      result = { key, body }
    else
      say(tostring(code) .. ": " .. tostring(message or MESSAGES[code] or "that key did not work"), RED)
    end
  end
  unlock.MouseButton1Click:Connect(submit)
  box.FocusLost:Connect(function(enterPressed)
    if enterPressed then submit() end
  end)
  getKey.MouseButton1Click:Connect(function()
    if KEY_PAGE == "" then
      say("Ask the script owner for a key.", MUTED)
    elseif type(setclipboard) == "function" and pcall(setclipboard, KEY_PAGE) then
      say("Key link copied. Open it in your browser.", GREEN)
    else
      say("Get a key at " .. KEY_PAGE, MUTED)
    end
  end)
  close.MouseButton1Click:Connect(function()
    result = false
  end)

  repeat sleep(0.05) until result ~= nil
  tween(dim, 0.2, { BackgroundTransparency = 1 })
  tween(holder, 0.25, { Position = UDim2.new(0.5, 0, 0, -90) })
  sleep(0.25)
  gui:Destroy()
  if result then
    return result[1], result[2]
  end
  return nil
end

local key, body
local given = envKey()
if given then
  local code, message
  body, code, message = fetchPayload(given)
  if not body then
    error(say(code, message), 0)
  end
  key = given
else
  local skipSaved = wantsNewKey()
  if not skipSaved and savedKey() then
    skipSaved = offerChangeKey()
  end
  local saved = (not skipSaved) and savedKey() or nil
  if saved then
    body = fetchPayload(saved)
    if body then
      key = saved
    else
      forgetKey()
    end
  elseif skipSaved and savedKey() then
    -- A saved key exists and may still work; the player is choosing to replace it, not recovering from a failure.
    saved = "held"
  end
  if not key and not KEY_NEEDED then
    -- The owner lets this script run without a key; the server still checks bans and game rules.
    local code, message
    body, code, message = fetchPayload("")
    if body then
      key = ""
    elseif code ~= "KEY_REQUIRED" then
      error(say(code, message), 0)
    end
  end
  if not key then
    local prompt = "Paste your key to continue."
    if saved == "held" then prompt = "Paste a new key to replace your saved one."
    elseif saved then prompt = "Your saved key no longer works. Paste a new key." end
    key, body = promptKey(prompt)
  end
end

if not key then
  print("cutrr: the key window was closed, so the script did not run")
  return
end

-- A project loader serves one of several scripts; the first line of the build says which.
local routedSlug = body:match("^%-%-cutrr:script=([%w%-]+)\n")
if routedSlug then
  SLUG = routedSlug
end

-- Runs after the payload, which binds the key to this HWID. A failure here is ignored: a broadcast never stops the script.
local broadcastOk, broadcastText = pcall(function()
  local reply = send({
    Url = BASE_URL .. "/v1/broadcast?key=" .. urlEncode(key) .. "&hwid=" .. urlEncode(hwid) .. "&slug=" .. urlEncode(SLUG),
    Method = "GET",
  })
  if type(reply) == "table" and (reply.StatusCode or reply.Status) == 200 and type(reply.Body) == "string" then
    return reply.Body
  end
  return ""
end)
if broadcastOk and broadcastText ~= "" then
  print(broadcastText)
end

if loadstringHooked() then
  pcall(function()
    send({
      Url = BASE_URL .. "/v1/report" .. "?key=" .. urlEncode(key) .. "&hwid=" .. urlEncode(hwid) .. "&slug=" .. urlEncode(SLUG),
      Method = "POST",
      Body = "LOADSTRING_HOOKED: the loader found loadstring replaced and did not run the script",
    })
  end)
  error(say("LOADSTRING_HOOKED"), 0)
end
-- cutrr.Storage for the running script: the shared folder, the player's own folder and private saves (when the owner
-- turned storage on for this script). Calls return nil (or false) and an error text when something fails.
-- Saves are written by the player's own client: never trust them for rewards.
local function storageRequest(method, path, query, body)
  local url = BASE_URL .. "/v1/sstore/" .. SLUG .. "/" .. path .. "?key=" .. urlEncode(key) .. "&hwid=" .. urlEncode(hwid) .. "&user=" .. urlEncode(user) .. (query or "")
  local ok, res = pcall(send, { Url = url, Method = method, Body = body })
  if not ok or type(res) ~= "table" then
    return nil, "NETWORK_ERROR"
  end
  local status = res.StatusCode or res.Status
  if status == 304 then
    return nil, "NOT_MODIFIED"
  end
  if status ~= 200 then
    return nil, (type(res.Body) == "string" and res.Body ~= "" and res.Body) or ("HTTP " .. tostring(status))
  end
  local okJson, data = pcall(function() return game:GetService("HttpService"):JSONDecode(res.Body) end)
  if not okJson then
    return nil, "the server answer could not be read"
  end
  return data
end

local function decodeValue(value, contentType)
  if contentType == "application/json" or contentType == nil then
    local ok, decoded = pcall(function() return game:GetService("HttpService"):JSONDecode(value) end)
    if ok then return decoded end
  end
  return value
end

local Storage = { Player = {}, Save = {} }
function Storage:Get(path)
  local obj, err = storageRequest("GET", "shared", "&path=" .. urlEncode(path))
  if not obj then return nil, err end
  return decodeValue(obj.value, obj.contentType)
end
function Storage:List(prefix)
  local data, err = storageRequest("GET", "list", "&prefix=" .. urlEncode(prefix or ""))
  if not data then return nil, err end
  return data.keys
end
function Storage:Subscribe(path, callback)
  local alive, version = true, nil
  local first = storageRequest("GET", "shared", "&path=" .. urlEncode(path))
  if first then version = first.version end
  local function loop()
    while alive do
      sleep(5)
      if not alive then break end
      local obj = storageRequest("GET", "shared", "&path=" .. urlEncode(path) .. (version and ("&since=" .. tostring(version)) or ""))
      if obj and obj.version ~= version then
        version = obj.version
        pcall(callback, decodeValue(obj.value, obj.contentType))
      end
    end
  end
  if task and task.spawn then task.spawn(loop) elseif type(spawn) == "function" then spawn(loop) end
  return { Disconnect = function() alive = false end }
end
function Storage.Player:Get(path)
  local obj, err = storageRequest("GET", "player", "&path=" .. urlEncode(path))
  if not obj then return nil, err end
  return decodeValue(obj.value, obj.contentType)
end
function Storage.Save:Set(name, value)
  local payload = value
  if type(value) == "table" then
    local ok, encoded = pcall(function() return game:GetService("HttpService"):JSONEncode(value) end)
    if not ok then return false, "the value could not be encoded" end
    payload = encoded
  end
  local data, err = storageRequest("PUT", "save", "&name=" .. urlEncode(name), tostring(payload))
  if not data then return false, err end
  return true, data.usage
end
function Storage.Save:Get(name)
  local data, err = storageRequest("GET", "save", "&name=" .. urlEncode(name))
  if not data then return nil, err end
  return decodeValue(data.value, nil)
end
function Storage.Save:Delete(name)
  local data, err = storageRequest("DELETE", "save", "&name=" .. urlEncode(name))
  if not data then return false, err end
  return true
end
function Storage.Save:List()
  local data, err = storageRequest("GET", "saves", "")
  if not data then return nil, err end
  return data.names, data.usage
end
env.cutrr = { Storage = Storage }

local chunk, loadError = native_loadstring(body)
if not chunk then
  say("LOADSTRING_ERROR")
  error("cutrr: the script did not compile: " .. tostring(loadError))
end
env[RUN_FLAG] = true
local ran, runError = pcall(chunk)
if not ran then
  -- The report is best effort: a failed report never replaces the error the script raised.
  pcall(function()
    send({
      Url = BASE_URL .. "/v1/report?key=" .. urlEncode(key) .. "&hwid=" .. urlEncode(hwid) .. "&slug=" .. urlEncode(SLUG),
      Method = "POST",
      Body = tostring(runError),
    })
  end)
  say("EXECUTION_ERROR")
  error("cutrr: the script stopped with an error: " .. tostring(runError))
end
