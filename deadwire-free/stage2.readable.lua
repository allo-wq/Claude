-- DeadWire Free, stage 2 (the code cutrr sends after your key is accepted).
-- Same behaviour as stage2.lua, with the hidden strings decoded and names made readable.
-- It is another loader: the real DeadWire script comes from /script/free below.

local BACKEND = "https://deadwire-162-35-32-65.sslip.io"
local EDITION = "free"
local REGIONS = { { Name = "Secaucus", Url = BACKEND } }

local env = getgenv()
local HttpService = game:GetService("HttpService")
local request = request or http_request or (syn and syn.request) or (http and http.request) or (fluxus and fluxus.request)
assert(type(request) == "function", "Dead Wire requires HTTP request support")
assert(type(readfile) == "function", "Dead Wire requires access to the key saved by Cutrr")

-- Pings each region's /health twice and keeps the fastest one that reports the "free" edition.
local function pickRegion()
  local bestUrl, bestMs, bestName = BACKEND, math.huge, "Secaucus"
  for _, region in ipairs(REGIONS) do
    local total, good = 0, 0
    for _ = 1, 2 do
      local t0 = os.clock()
      local ok, res = pcall(request, { Url = region.Url .. "/health", Method = "GET", Timeout = 4 })
      local took = os.clock() - t0
      if ok and type(res) == "table" and tonumber(res.StatusCode or res.Status) == 200 and type(res.Body) == "string" then
        local okJson, data = pcall(HttpService.JSONDecode, HttpService, res.Body)
        if okJson and type(data) == "table" and data.ok == true and data.configured == true and data.edition == EDITION then
          total += took
          good += 1
        end
      end
    end
    if good == 2 and total / 2 < bestMs then
      bestMs, bestUrl, bestName = total / 2, region.Url, region.Name
    end
  end
  return bestUrl, bestName, bestMs < math.huge and bestMs * 1000 or nil
end

local regionName, regionMs
BACKEND, regionName, regionMs = pickRegion()
env.DeadWireRegionName = regionName
env.DeadWireRegionProbeMs = regionMs

-- Device ID, the same one the cutrr loader sent.
local hwid
pcall(function() hwid = game:GetService("RbxAnalyticsService"):GetClientId() end)
if type(hwid) ~= "string" or hwid == "" then
  pcall(function() if gethwid then hwid = gethwid() end end)
end
assert(type(hwid) == "string" and #hwid > 0, "Could not read the same device ID used by Cutrr")

-- Reads the key the cutrr loader saved, and trades it for a session token.
local KEY_FILES = { "cutrr_deadwire-free.key" }
local session
local failure = "No saved Cutrr key was found. Activate the key in the Cutrr loader first."

for _, file in ipairs(KEY_FILES) do
  local okRead, key = pcall(readfile, file)
  if okRead and type(key) == "string" and #key > 0 then
    local ok, res = pcall(request, {
      Url = BACKEND .. "/session",
      Method = "POST",
      Timeout = 15,
      Headers = { ["Content-Type"] = "application/json" },
      Body = HttpService:JSONEncode({
        key = key,
        hwid = hwid,
        place_id = game.PlaceId,
        user_id = game:GetService("Players").LocalPlayer.UserId,
        exec = (function()
          local okExec, name, version = pcall(identifyexecutor or function() return "" end)
          return okExec and (tostring(name or "") .. (version and (" " .. tostring(version)) or "")) or ""
        end)(),
      }),
    })
    if ok and type(res) == "table" then
      local okJson, data = pcall(HttpService.JSONDecode, HttpService, res.Body)
      local status = tonumber(res.StatusCode or res.Status)
      if status == 200 and okJson and type(data) == "table" and data.ok == true and type(data.token) == "string" and #data.token > 0 then
        session = data
        break
      end
      local code = tostring((res.StatusCode or res.Status) or "unknown")
      if okJson and type(data) == "table" then
        failure = tostring(data.code or ("HTTP_" .. code)) .. ": " .. tostring(data.error or "Session activation was rejected.")
      else
        failure = "HTTP_" .. code .. ": Backend returned an unreadable response."
      end
    else
      failure = "Could not reach the Dead Wire backend. Check your executor's HTTP access."
    end
  end
end

if not session then
  pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", {
      Title = "Dead Wire", Text = "Activation failed: " .. failure, Duration = 8,
    })
  end)
  error("Dead Wire activation: " .. failure, 0)
end

-- Downloads the real script with the session token and runs it.
local res = request({
  Url = BACKEND .. "/script/free",
  Method = "GET",
  Timeout = 15,
  Headers = { ["X-Rift-Token"] = session.token },
})
assert(res and tonumber(res.StatusCode or res.Status) == 200, "Dead Wire could not download its client script. Run the Cutrr loader again.")

local chunk, err = loadstring(res.Body, "DeadWire-Hosted-Free")
assert(chunk, err)
env.RiftPolicyURL = BACKEND
env.RiftPolicyToken = session.token
chunk()
