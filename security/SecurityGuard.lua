--[[
    SecurityGuard  (server-side)
    Put this ModuleScript in ServerScriptService. It does NOT go in a LocalScript
    and must never be sent to the client - all of this only works on the server,
    because the server is the only thing an exploiter can't edit.

    The one rule behind everything here: never trust the client. The client can
    send any remote, any arguments, any time. The server decides what is real.

    Usage (in a server Script):
        local Guard = require(game.ServerScriptService.SecurityGuard)

        Guard.handle(ThrowRemote, {
            rate = { times = 2, per = 1 },        -- at most 2 throws per second
            args = { "player" },                   -- arg #1 must be a real Player
            check = function(plr, target)
                -- your game's own rules; return false (and a reason) to reject
                if target == plr then return false, "cannot throw self" end
                local a = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                local b = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
                if not a or not b then return false, "no character" end
                if (a.Position - b.Position).Magnitude > 20 then return false, "too far" end
                return true
            end,
            run = function(plr, target)
                -- only reached once every check above passed
                performThrow(plr, target)
            end,
        })
]]

local Players = game:GetService("Players")

local Guard = {}

-- Tune these, then stop trusting anything the client says about them.
Guard.config = {
    kickAfter = 12,         -- rejected remote calls before the player is kicked
    decayPer = 10,          -- one strike forgiven every this many seconds
    logRejections = true,   -- print rejected calls to the server log
    kickMessage = "Kicked for sending invalid data.",
}

local strikes = {}          -- player -> { count, last }
local buckets = {}          -- player -> remote -> { tokens, last }

Players.PlayerRemoving:Connect(function(plr)
    strikes[plr] = nil
    buckets[plr] = nil
end)

local function log(plr, remote, reason)
    if Guard.config.logRejections then
        warn(string.format("[SecurityGuard] rejected %s from %s: %s",
            tostring(remote), plr and plr.Name or "?", tostring(reason)))
    end
end

local function strike(plr, remote, reason)
    log(plr, remote, reason)
    if not plr or not plr.Parent then return end
    local now = os.clock()
    local s = strikes[plr]
    if not s then s = { count = 0, last = now }; strikes[plr] = s end
    -- forgive old strikes so a single slow mistake never accumulates to a kick
    s.count = math.max(0, s.count - math.floor((now - s.last) / Guard.config.decayPer))
    s.count += 1
    s.last = now
    if s.count >= Guard.config.kickAfter then
        plr:Kick(Guard.config.kickMessage)
    end
end

-- Token-bucket rate limit: `times` calls allowed per `per` seconds, per player.
local function withinRate(plr, remote, rate)
    if not rate then return true end
    local perPlayer = buckets[plr]
    if not perPlayer then perPlayer = {}; buckets[plr] = perPlayer end
    local b = perPlayer[remote]
    local now = os.clock()
    if not b then b = { tokens = rate.times, last = now }; perPlayer[remote] = b end
    b.tokens = math.min(rate.times, b.tokens + (now - b.last) * (rate.times / rate.per))
    b.last = now
    if b.tokens < 1 then return false end
    b.tokens -= 1
    return true
end

-- Validate one argument against a short spec. Keep specs strict: the client
-- can send a table where you expected a number, NaN, a huge number, a Player
-- who left, an instance of the wrong class, etc.
local function checkArg(value, spec, plr)
    if type(spec) == "function" then return spec(value, plr) end
    if spec == "any" then return true end
    if spec == "player" then
        return typeof(value) == "Instance" and value:IsA("Player") and value.Parent == Players
    elseif spec == "number" then
        return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
    elseif spec == "integer" then
        return type(value) == "number" and value == value and value % 1 == 0 and math.abs(value) < 2^53
    elseif spec == "string" then
        return type(value) == "string" and #value <= 200
    elseif spec == "boolean" then
        return type(value) == "boolean"
    elseif spec == "vector3" then
        return typeof(value) == "Vector3" and value.Magnitude == value.Magnitude and value.Magnitude < 1e6
    end
    -- spec is an Enum/class name, or a table of allowed literal values
    if type(spec) == "table" then
        for _, allowed in ipairs(spec) do if value == allowed then return true end end
        return false
    end
    return false
end

local function validateArgs(plr, args, specs)
    if not specs then return true end
    for i, spec in ipairs(specs) do
        local ok, reason = checkArg(args[i], spec, plr)
        if not ok then return false, "arg " .. i .. " (" .. tostring(reason or spec) .. ")" end
    end
    return true
end

-- Core: wrap a RemoteEvent (OnServerEvent) with rate limit, arg validation and
-- your own rule check before the action ever runs.
function Guard.handle(remote, opts)
    assert(typeof(remote) == "Instance" and remote:IsA("RemoteEvent"),
        "Guard.handle expects a RemoteEvent (use Guard.handleFunction for RemoteFunction)")
    assert(type(opts.run) == "function", "need a run(plr, ...) function")
    remote.OnServerEvent:Connect(function(plr, ...)
        local args = { ... }
        if not withinRate(plr, remote, opts.rate) then return strike(plr, remote, "rate limit") end
        local ok, reason = validateArgs(plr, args, opts.args)
        if not ok then return strike(plr, remote, reason) end
        if opts.check then
            local allowed, why = opts.check(plr, ...)
            if not allowed then return strike(plr, remote, why or "check failed") end
        end
        local safe, err = pcall(opts.run, plr, ...)
        if not safe then log(plr, remote, "handler error: " .. tostring(err)) end
    end)
end

-- Same, for a RemoteFunction (InvokeServer). A rejected call returns `reject`
-- (default nil) instead of running, so the client can never read a value it
-- didn't earn.
function Guard.handleFunction(remote, opts)
    assert(typeof(remote) == "Instance" and remote:IsA("RemoteFunction"), "expects a RemoteFunction")
    assert(type(opts.run) == "function", "need a run(plr, ...) function")
    remote.OnServerInvoke = function(plr, ...)
        local args = { ... }
        if not withinRate(plr, remote, opts.rate) then strike(plr, remote, "rate limit"); return opts.reject end
        local ok, reason = validateArgs(plr, args, opts.args)
        if not ok then strike(plr, remote, reason); return opts.reject end
        if opts.check then
            local allowed, why = opts.check(plr, ...)
            if not allowed then strike(plr, remote, why or "check failed"); return opts.reject end
        end
        local results = table.pack(pcall(opts.run, plr, ...))
        if not results[1] then log(plr, remote, "handler error: " .. tostring(results[2])); return opts.reject end
        return table.unpack(results, 2, results.n)
    end
end

-- Handy helpers for the checks you'll write most:
function Guard.near(plr, position, maxStuds)
    local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
    if not root then return false, "no character" end
    if (root.Position - position).Magnitude > maxStuds then return false, "too far" end
    return true
end
function Guard.canAfford(current, cost)
    return type(cost) == "number" and cost >= 0 and current >= cost
end

return Guard
