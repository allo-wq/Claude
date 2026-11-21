-- Bot-vs-bot harness on the mock world.
--   lua5.1 tests/run_match.lua match <botA.lua> <botB.lua> [seconds] [cars] [seed]
--   lua5.1 tests/run_match.lua fuzz  <bot.lua> [states] [seed]
-- Team 1 (odd slots) runs botA, team 2 (even slots) runs botB.
package.path = "./tests/?.lua;" .. package.path
local mock = require("mock_world")
local World = mock.World

local function loadBrainFactory(path)
    local f = assert(io.open(path, "r"))
    local src = f:read("*a")
    f:close()
    local cut = src:find("\n%-%- ===== Client wiring =====") or src:find("\n%-%- SideswipeBot: client script")
    assert(cut, "no client marker in " .. path)
    return assert(loadstring(src:sub(1, cut) .. "\nreturn createBrain", "@" .. path))()
end

local function inc(t, k) t[k] = (t[k] or 0) + 1 end
local function top(t, n)
    local list = {}
    for k, v in pairs(t) do list[#list + 1] = { k, v } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    local out = {}
    for i = 1, math.min(n, #list) do out[i] = list[i][1] .. "=" .. list[i][2] end
    return table.concat(out, " ")
end

local function valid(a)
    return type(a) == "table" and type(a.x) == "number" and type(a.y) == "number"
        and a.x == a.x and a.y == a.y and math.abs(a.x) <= 1.0001 and math.abs(a.y) <= 1.0001
end

local mode = arg[1]
if mode == "match" then
    local factoryA, factoryB = loadBrainFactory(arg[2]), loadBrainFactory(arg[3])
    local seconds = tonumber(arg[4]) or 120
    local carCount = tonumber(arg[5]) or 2
    math.randomseed(tonumber(arg[6]) or 1)
    local world = World.new({}, carCount)
    mock.kickoff(world, math.random() * 6 - 3)
    local brains = {}
    for i = 1, carCount do
        brains[i] = (i % 2 == 1 and factoryA or factoryB)(World, mock.Tuning)
    end
    local state = { localSim = true }
    local stats = {}
    for team = 1, 2 do stats[team] = { errors = 0, invalid = 0, ms = 0, maxMs = 0, n = 0, roles = {}, actions = {}, touches = 0,
        ownGoals = 0, kickoffWins = 0, quickGoals = 0 } end
    local lastScore = { 0, 0 }
    local lastToucher, kickoffAt, firstTouchDone = nil, 0, false
    local lastTouchInfo, lastTouchT = "", 0
    for _ = 1, seconds * 60 do
        local seen = #world.events
        for i = 1, carCount do
            local team = i % 2 == 1 and 1 or 2
            local s = stats[team]
            local t0 = os.clock()
            local ok, a = pcall(brains[i].decide, brains[i], world, i, state)
            local ms = (os.clock() - t0) * 1000
            s.n, s.ms, s.maxMs = s.n + 1, s.ms + ms, math.max(s.maxMs, ms)
            if not ok then
                s.errors = s.errors + 1
                if s.errors <= 3 then io.stderr:write("ERROR slot " .. i .. ": " .. tostring(a) .. "\n") end
                a = { x = 0, y = 0 }
            elseif not valid(a) then
                s.invalid = s.invalid + 1
                a = { x = 0, y = 0 }
            else
                inc(s.roles, tostring(brains[i].role))
                inc(s.actions, tostring(a.name))
            end
            World.setInput(world, i, a.x, a.y, a.press, a.held, a.boost)
        end
        World.substep(world, 1 / 120)
        World.substep(world, 1 / 120)
        for n = seen + 1, #world.events do
            local e = world.events[n]
            if e[1] == "balltouch" then
                local team = e[2] % 2 == 1 and 1 or 2
                local br = brains[e[2]]
                local cb = world.cars[e[2]].body
                lastTouchInfo = string.format("slot%d role=%s action=%s car=(%.1f,%.1f v %.1f,%.1f) ball=(%.1f,%.1f v %.1f,%.1f) safety=%s",
                    e[2], tostring(br.role), tostring(br.status), cb.x * 2, cb.y * 2, cb.vx * 2, cb.vy * 2,
                    world.ball.x * 2, world.ball.y * 2, world.ball.vx * 2, world.ball.vy * 2, tostring(br.safetyRisk))
                stats[team].touches = stats[team].touches + 1
                lastToucher, lastTouchT = team, world.t
                if not firstTouchDone then
                    firstTouchDone = true
                    stats[team].kickoffWins = stats[team].kickoffWins + 1
                end
            elseif e[1] == "goal" then
                local scorer = e[2]
                if lastToucher and lastToucher ~= scorer then
                    stats[lastToucher].ownGoals = stats[lastToucher].ownGoals + 1
                    if os.getenv("DEBUG_OWN") == tostring(lastToucher) then
                        print(string.format("OWN GOAL t=%.1f by team%d (%.1fs after touch) %s", world.t, lastToucher, world.t - lastTouchT, lastTouchInfo))
                    end
                end
                if world.t - kickoffAt < 4 then stats[scorer].quickGoals = stats[scorer].quickGoals + 1 end
            end
        end
        if #world.events > 4000 then world.events = {} end
        if world.score[1] ~= lastScore[1] or world.score[2] ~= lastScore[2] then
            lastScore = { world.score[1], world.score[2] }
            mock.kickoff(world, math.random() * 6 - 3)
            lastToucher, kickoffAt, firstTouchDone = nil, world.t, false
        end
    end
    print(string.format("RESULT %s %d - %d %s", arg[2], world.score[1], world.score[2], arg[3]))
    for team = 1, 2 do
        local s = stats[team]
        print(string.format("  team%d errors=%d invalid=%d avgMs=%.3f maxMs=%.2f touchFrames=%d ownGoals=%d kickoffFirstTouch=%d goalsWithin4sOfKickoff=%d",
            team, s.errors, s.invalid, s.ms / math.max(1, s.n), s.maxMs, s.touches, s.ownGoals, s.kickoffWins, s.quickGoals))
        print("    roles:   " .. top(s.roles, 8))
        print("    actions: " .. top(s.actions, 10))
    end
elseif mode == "fuzz" then
    local factory = loadBrainFactory(arg[2])
    local states = tonumber(arg[3]) or 400
    math.randomseed(tonumber(arg[4]) or 7)
    local errors, invalid, frames = 0, 0, 0
    local roles, actions = {}, {}
    local function rnd(a, b) return a + math.random() * (b - a) end
    for k = 1, states do
        local cars = math.random() < 0.5 and 2 or 4
        local mut = {}
        if math.random() < 0.2 then mut.maxBoostScale = -1 end
        if math.random() < 0.2 then mut.gravityScale = rnd(0.5, 1.5) end
        if math.random() < 0.1 then mut.boostRegenScale = 0 end
        local world = World.new(mut, cars)
        if math.random() < 0.2 then world.B = nil end -- tolerate a missing ball config
        world.t = rnd(0, 300)
        local ball = world.ball
        ball.x, ball.y = rnd(-64, 64), rnd(1.5, 32)
        ball.vx, ball.vy = rnd(-40, 40), rnd(-30, 30)
        if math.random() < 0.15 then ball.x, ball.y, ball.vx, ball.vy = 0, 1.5, 0, 0 end -- kickoff
        for _, c in ipairs(world.cars) do
            local b = c.body
            b.x, b.y = rnd(-62, 62), math.random() < 0.5 and 0.6 or rnd(1, 32)
            b.vx, b.vy = rnd(-30, 30), rnd(-20, 20)
            b.angle = rnd(-math.pi, math.pi); b.qc, b.qs = math.cos(b.angle), math.sin(b.angle)
            c.fs = math.random() < 0.5 and 1 or -1
            c.us = math.random() < 0.85 and 1 or -1
            c.grounded = b.y < 0.7
            c.boost = rnd(0, 100)
            c.jumps, c.dodges = math.random(0, 2), math.random(0, 1)
            c.combined = math.random(0, 2)
            c.flipping = math.random() < 0.15
            c.collidingStatic = math.random() < 0.1
            if math.random() < 0.15 then c.tBallReset = world.t - rnd(0, 0.2) end
            if math.random() < 0.05 then b.active = false end
        end
        local brain = factory(World, mock.Tuning)
        local r1, r2 = math.random(), math.random()
        if brain.config and r1 < 0.3 then brain.config.budgetMs = rnd(0.2, 4) end
        if brain.config and r2 < 0.2 then brain.config.style = ({ "aggressive", "defensive", "nonsense" })[math.random(1, 3)] end
        local slot = math.random(1, cars)
        local state = { localSim = true, freeplayBoost = math.random() < 0.3 }
        if math.random() < 0.3 then state.roster = { { team = 2 }, { team = 1 }, { team = 2 }, { team = 1 } } end
        for _ = 1, 45 do
            local ok, a = pcall(brain.decide, brain, world, slot, state)
            frames = frames + 1
            if not ok then
                errors = errors + 1
                if errors <= 5 then io.stderr:write("FUZZ ERROR state " .. k .. ": " .. tostring(a) .. "\n") end
                break
            elseif not valid(a) then
                invalid = invalid + 1
                if invalid <= 5 then io.stderr:write("FUZZ INVALID state " .. k .. ": " .. tostring(a.x) .. "," .. tostring(a.y) .. "\n") end
            else
                inc(roles, tostring(brain.role)); inc(actions, tostring(a.name))
                World.setInput(world, slot, a.x, a.y, a.press, a.held, a.boost)
            end
            World.substep(world, 1 / 120)
            World.substep(world, 1 / 120)
        end
    end
    print(string.format("FUZZ %s states=%d frames=%d errors=%d invalid=%d", arg[2], states, frames, errors, invalid))
    print("  roles:   " .. top(roles, 16))
    print("  actions: " .. top(actions, 24))
    os.exit(errors == 0 and invalid == 0 and 0 or 1)
else
    print("usage: run_match.lua match <botA> <botB> [seconds] [cars] [seed] | fuzz <bot> [states] [seed]")
end
