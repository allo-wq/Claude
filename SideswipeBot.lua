--[[
    SideswipeBot v1.0.0
    Autonomous player for the Sideswipe Soccer (SS2D) client.

    Hotkeys   F6 toggle  |  F7 unload  |  F8 cycle play style
    Panel     drag to move, click to toggle
    Override  touching the controls yourself takes over instantly; the bot
              resumes ~0.6 s after you let go (api.ManualOverride = false to disable)

    Runtime API (getgenv().SideswipeBot):
      .Enabled, .ManualOverride, .Config (live-tunable), .SetStyle(name),
      .ExportTrace(), .Stop()
]]

local VERSION = "1.0.0"

local function createBrain(World, Tuning, clock)
    clock = clock or os.clock
    local S = World.STUD_PER_M
    local UU = Tuning.UU_PER_STUD
    local dt = 1 / 120
    local SAMPLE = 4                -- forecast keeps one ball state every SAMPLE ticks
    local SPACING = dt * SAMPLE
    local TRACE_LENGTH = 240
    local huge = math.huge

    local B = {
        status = "waiting", exact = true, lastSearchMs = 0, tested = 0,
        plannerInterval = 0.1,      -- planning cadence away from the ball (seconds)
        config = {
            style = "balanced",     -- aggressive | balanced | defensive
            budgetMs = 1.6,         -- CPU per decision: forecast + rollouts + safety
            forecastBudgetMs = 0.6, -- slice of the budget for extending the ball forecast
            forecastHorizon = 2.5,  -- seconds of exact ball-only physics prediction
            forecastRefresh = 0.5,  -- rebuild the forecast at least this often (seconds)
            nearPlanRange = 32,     -- studs; plan at nearPlanInterval inside this range
            nearPlanInterval = 1 / 30,
            rolloutTicks = 36,      -- physics ticks simulated per candidate action
        },
        -- contest/firstTouch/shadow: arrival-time margins (s); reserve: boost reserve scale
        styles = {
            aggressive = { contest = 0.30, firstTouch = 0.05, shadow = 0.10, reserve = 0.6 },
            balanced = { contest = 0.20, firstTouch = 0.10, shadow = 0.18, reserve = 1.0 },
            defensive = { contest = 0.10, firstTouch = 0.16, shadow = 0.28, reserve = 1.4 },
        },
        styleOrder = { "balanced", "aggressive", "defensive" },
    }

    ---------------------------------------------------------------- helpers
    local function clamp(x, a, b) return math.max(a, math.min(b, x)) end
    local function length(x, y) return math.sqrt(x * x + y * y) end
    local function unit(x, y)
        local n = length(x, y)
        if n < 1e-8 then return 0, 0 end
        return x / n, y / n
    end
    local function action(x, y, boost, press, held, name)
        local n = length(x, y)
        if n > 1 then x, y = x / n, y / n end
        return { x = x, y = y, boost = boost == true, press = press == true,
            held = held == true, name = name or "intercept" }
    end
    local function copyAction(a)
        local out = {}
        for k, value in pairs(a) do out[k] = value end
        return out
    end
    local function goal(g)
        return { x = g.tx / UU, y = g.tz / UU, lo = g.minZ / UU,
            hi = g.maxZ / UU, left = g.minX / UU, right = g.maxX / UU }
    end
    local function teamOf(state, slot)
        local record = state.roster and state.roster[slot]
        return record and record.team or (slot % 2 == 1 and 1 or 2)
    end
    local function canFlip(c) return c.combined > 0 and c.jumps > 0 and c.dodges > 0 end

    -- `light` samples skip goals/opponents; used inside rollouts every tick.
    local function sample(world, slot, state, light)
        local cars, ball = world.cars, world.ball
        local c = cars and cars[slot]
        if not c or not c.body or not c.body.active or not ball then return nil end
        local body = c.body
        local fx, fy, ux, uy = World.Vehicle.axes(c)
        local v = { c = c, x = body.x * S, y = body.y * S, vx = body.vx * S, vy = body.vy * S,
            bx = ball.x * S, by = ball.y * S, bvx = ball.vx * S, bvy = ball.vy * S,
            r = world.ballR / UU, fx = fx, fy = fy, ux = ux, uy = uy,
            grounded = c.grounded or c.partial }
        if light then return v end
        local goals = world.arena and world.arena.goals
        if not goals then return nil end
        local team = teamOf(state, slot)
        local own, enemy = goals[team], goals[3 - team]
        if not own or not enemy then return nil end
        v.own, v.enemy, v.team = goal(own), goal(enemy), team
        v.sign = v.enemy.x > v.own.x and 1 or -1
        local others = {}
        for i, other in ipairs(cars) do
            local ob = other.body
            if i ~= slot and ob and ob.active then
                others[#others + 1] = { slot = i, team = teamOf(state, i),
                    x = ob.x * S, y = ob.y * S, vx = ob.vx * S, vy = ob.vy * S,
                    boost = other.boost, grounded = other.grounded or other.partial,
                    fx = ob.qc * other.fs, fy = ob.qs * other.fs }
            end
        end
        v.others = others
        return v
    end

    ---------------------------------------------------------------- motion model
    local K = {}
    local function refreshConstants()
        local settings, car = Tuning.Settings, Tuning.Car
        K.maxBoostSpeed = settings.maxBoostSpeed / UU
        K.maxDriveSpeed = car.maxDriveSpeed / UU
        K.groundAccel = car.moveForceScaler * 0.65 * S
        K.boostAccel = (settings.boostForceScale or 2.5) * S
        K.airAccel = 2.5 * S
    end
    -- Time for `actor` to get within `pad` studs of a fixed point.
    local function travelTime(actor, px, py, pad)
        local dx, dy = px - actor.x, py - actor.y
        local d = length(dx, dy)
        local nx, ny = 0, 0
        if d > 1e-8 then nx, ny = dx / d, dy / d end
        local distance = math.max(0, d - pad)
        local fuel = actor.boost or (actor.c and actor.c.boost) or 0
        local boosted = fuel > 5
        local cap = boosted and K.maxBoostSpeed or K.maxDriveSpeed
        local acceleration = actor.grounded and K.groundAccel or (boosted and K.boostAccel or K.airAccel)
        local speed = clamp(actor.vx * nx + actor.vy * ny, -cap, cap)
        local accelTime = math.max(0, (cap - speed) / acceleration)
        local accelDistance = speed * accelTime + 0.5 * acceleration * accelTime * accelTime
        local travel
        if distance > accelDistance then
            travel = accelTime + (distance - accelDistance) / cap
        else
            travel = (-speed + math.sqrt(math.max(0, speed * speed + 2 * acceleration * distance))) / acceleration
        end
        local turning = (actor.fx or 0) * nx + (actor.fy or 0) * ny
        if not actor.grounded and turning < 0 then travel = travel + 0.12 end
        if actor.grounded and dy > 8 and not boosted then travel = travel + math.min(0.6, dy / 45) end
        return travel
    end
    -- Linear-lead estimate; used only when the forecast has no reachable point.
    local function arrival(actor, bx, by, bvx, bvy, radius)
        local estimate = 0
        for _ = 1, 3 do
            local lead = math.min(estimate, 1.2)
            estimate = travelTime(actor, bx + bvx * lead, by + bvy * lead, radius + 2.2)
        end
        return estimate
    end
    local function rayHits(v, dx, dy, range)
        local rx, ry = v.bx - v.x, v.by - v.y
        local along = rx * dx + ry * dy
        local across = math.abs(rx * dy - ry * dx)
        return along > 0 and along <= range + v.r and across < v.r * 0.82
    end
    local function attackAim(v)
        local low, high = v.enemy.lo + v.r * 1.5, v.enemy.hi - v.r * 1.5
        if high < low then low, high = v.enemy.y, v.enemy.y end
        local bestY, bestScore = v.enemy.y, -huge
        local span = v.enemy.x - v.bx
        if span == 0 then span = 0.01 end
        local flight = math.min(math.abs(span) / 65, 0.25)
        for _, fraction in ipairs({ 0.25, 0.55, 0.82 }) do
            local y = low + (high - low) * fraction
            local score = 0
            for _, other in ipairs(v.others) do
                if other.team ~= v.team then
                    local px, py = other.x + other.vx * flight, other.y + other.vy * flight
                    local t = clamp((px - v.bx) / span, 0, 1)
                    local lineY = v.by + (y - v.by) * t
                    score = score + math.min(18, math.abs(py - lineY)) * (t > 0.1 and 1 or 0)
                end
            end
            score = score - math.abs(y - v.by) * 0.08
            if score > bestScore then bestY, bestScore = y, score end
        end
        return v.enemy.x, bestY
    end
    -- Conservative analytic threat test; the physics forecast catches rebounds.
    local function threat(v)
        if v.bvx * v.sign >= -1 then return false end
        local line = v.sign > 0 and v.own.right or v.own.left
        local t = (line - v.bx) / v.bvx
        if t <= 0 or t > 2.2 then return false end
        local y = v.by + v.bvy * t - 0.5 * 28 * t * t
        return (y < v.own.hi + v.r * 2 and y > v.own.lo - v.r * 3)
            or ((v.bx - v.own.x) * v.sign < 48 and v.by < v.own.hi + v.r * 2)
    end

    ---------------------------------------------------------------- world clones
    local forecast, shotWorld, lastWorld, lastMutKey
    local presetCache = setmetatable({}, { __mode = "k" })
    local frameSnap
    local function mutKey(mut)
        local fields = {}
        for k, value in pairs(mut or {}) do fields[#fields + 1] = tostring(k) .. "=" .. tostring(value) end
        table.sort(fields)
        return table.concat(fields, ";")
    end
    local function syncClone(copy, live, data)
        copy.t = live.t
        local presets = presetCache[copy]
        if not presets then presets = {}; presetCache[copy] = presets end
        for i, c in ipairs(live.cars) do
            -- setCarPreset can be costly; presets survive deserialize, so only
            -- apply them when they change.
            if presets[i] ~= c.preset or not copy.cars[i] then
                World.setCarPreset(copy, i, c.preset)
                presets[i] = c.preset
            end
        end
        World.deserialize(copy, data)
        for i, c in ipairs(live.cars) do
            local cc = copy.cars[i]
            if cc then cc.body.active = c.body.active; cc.events = {} end
        end
        copy.events = {}
        copy.seekTeam, copy.seekSpeed, copy.seekCd = live.seekTeam, live.seekSpeed, live.seekCd
    end
    -- One serialize per decision, shared by forecast, search and safety.
    local function snapshot(live)
        if not frameSnap then frameSnap = World.serialize(live) end
        return frameSnap
    end

    ---------------------------------------------------------------- ball forecast
    -- Exact ball-only physics, extended incrementally across frames up to the
    -- horizon and rebuilt when the live ball diverges (a touch) or it ages out.
    local fc = { points = {}, startT = -huge, steps = 0, maxSteps = 0, done = true, restarts = 0 }
    local function clearForecast()
        fc.points, fc.startT, fc.steps, fc.done = {}, -huge, 0, true
    end
    local lastPlan, lastPress
    local function ensureClones(live)
        local key = mutKey(live.mut)
        if live ~= lastWorld or key ~= lastMutKey or not forecast or not shotWorld then
            forecast, shotWorld = World.new(live.mut), World.new(live.mut)
            lastWorld, lastMutKey = live, key
            lastPlan, lastPress = -huge, -huge
            clearForecast()
        end
    end
    -- Ball state `t` seconds from now on a path whose first point is `age` old.
    local function pathAt(pts, age, t, strict)
        local n = #pts
        if n == 0 then return nil end
        local f = math.max(0, (age + t) / SPACING)
        local i = math.floor(f)
        if i + 1 >= n then
            if strict and f > n - 1 + 1e-6 then return nil end
            local p = pts[n]
            return p.x, p.y, p.vx, p.vy
        end
        local a, b = pts[i + 1], pts[i + 2]
        local w = f - i
        return a.x + (b.x - a.x) * w, a.y + (b.y - a.y) * w,
            a.vx + (b.vx - a.vx) * w, a.vy + (b.vy - a.vy) * w
    end
    local function restartForecast(live, v, now)
        syncClone(forecast, live, snapshot(live))
        -- Ball-only: future player hits cannot be known.
        for _, car in ipairs(forecast.cars) do car.body.active = false end
        fc.points = { { t = 0, x = v.bx, y = v.by, vx = v.bvx, vy = v.bvy } }
        fc.startT, fc.steps, fc.done = now, 0, false
        fc.maxSteps = math.max(SAMPLE, math.floor((B.config.forecastHorizon or 2.5) / SPACING + 0.5) * SAMPLE)
        fc.restarts = fc.restarts + 1
    end
    local function updateForecast(live, v, now, deadline)
        local age = now - fc.startT
        local restart = #fc.points == 0 or age < 0 or age > (B.config.forecastRefresh or 0.5)
        if not restart then
            local px, py, pvx, pvy = pathAt(fc.points, age, 0, true)
            if not px then
                restart = true
            else
                local speed = length(v.bvx, v.bvy)
                restart = length(px - v.bx, py - v.by) > 0.8 + speed * 0.02
                    or length(pvx - v.bvx, pvy - v.bvy) > 5 + speed * 0.05
            end
        end
        if restart then restartForecast(live, v, now) end
        local pts = fc.points
        while not fc.done and clock() < deadline do
            for _ = 1, SAMPLE do World.substep(forecast, dt) end
            fc.steps = fc.steps + SAMPLE
            local ball = forecast.ball
            local x, y = ball.x * S, ball.y * S
            local last = pts[#pts]
            if length(x - last.x, y - last.y) > 25 then
                fc.done = true -- the ball teleported: a goal reset the play
            else
                pts[#pts + 1] = { t = fc.steps * dt, x = x, y = y, vx = ball.vx * S, vy = ball.vy * S }
                if fc.steps >= fc.maxSteps then fc.done = true end
            end
        end
    end
    local function ballGravity(live)
        local mut, ballConfig = live.mut or {}, live.B
        local scale = type(ballConfig) == "table" and ballConfig.gravityScale or 0.9
        return Tuning.World.gravity * (mut.gravityScale or 1) * scale * (mut.ballGravityScale or 1) * S
    end
    -- Fallback while the forecast is still short: ballistic arc with a floor bounce.
    local function analyticPath(v, live)
        local g = ballGravity(live)
        local x, y, vx, vy = v.bx, v.by, v.bvx, v.bvy
        local pts = { { t = 0, x = x, y = y, vx = vx, vy = vy } }
        for i = 1, math.floor(1.2 / SPACING) do
            vy = vy + g * SPACING
            x, y = x + vx * SPACING, y + vy * SPACING
            if y < v.r and vy < 0 then y, vy = v.r, -vy * 0.6 end
            pts[i + 1] = { t = i * SPACING, x = x, y = y, vx = vx, vy = vy }
        end
        return pts
    end
    local function getPath(v, live, now)
        local pts = fc.points
        local n = #pts
        if n >= 3 then
            local age = now - fc.startT
            if age >= 0 and pts[n].t - age > 0.25 then return pts, age end
        end
        return analyticPath(v, live), 0
    end
    -- Earliest forecast point `actor` can reach in time.
    local function intercept(actor, pts, age, radius)
        local pad = radius + 2.2
        for i = 1, #pts do
            local p = pts[i]
            local t = p.t - age
            if t >= 0.03 and travelTime(actor, p.x, p.y, pad) <= t then return t, p end
        end
        return nil
    end
    -- Seconds until the forecast ball enters our goal mouth, or nil.
    local function forecastThreat(v, pts, age)
        local line = v.sign > 0 and v.own.right or v.own.left
        local lo, hi = v.own.lo - v.r * 0.5, v.own.hi + v.r * 0.5
        for i = 1, #pts do
            local p = pts[i]
            local t = p.t - age
            if t > 0 and (p.x - line) * v.sign < v.r * 0.2 and p.y > lo and p.y < hi then return t end
        end
        return nil
    end
    -- Earliest contact point we can reach that sends the ball toward the aim.
    local function target(v, pts, age, aimX, aimY, defending)
        local weight = defending and 3 or 6
        local bestX, bestY, bestT, best = nil, nil, nil, huge
        for i = 1, #pts do
            local p = pts[i]
            local t = p.t - age
            if t >= 0.05 then
                if t * weight >= best then break end -- nothing later can score better
                local x, y
                if defending then
                    x, y = p.x - v.sign * (v.r + 1.3), p.y
                else
                    local dx, dy = unit(aimX - p.x, aimY - p.y)
                    x, y = p.x - dx * (v.r + 2.1), math.max(1.4, p.y - dy * (v.r + 2.1))
                end
                local late = math.max(0, travelTime(v, x, y, 1) - t)
                local score = late * 110 + t * weight
                if v.grounded and y - v.y > 12 and v.c.boost < 8 then score = score + (y - v.y) end
                if score < best then bestX, bestY, bestT, best = x, y, t, score end
            end
        end
        if not bestX then
            local dx, dy = unit(aimX - v.bx, aimY - v.by)
            bestX, bestY = v.bx - dx * (v.r + 2.1), math.max(1.4, v.by - dy * (v.r + 2.1))
        end
        return bestX, bestY, bestT
    end

    ---------------------------------------------------------------- actions
    local function steering(v, tx, ty, defending)
        local dx, dy = tx - v.x, ty - v.y
        local distance = length(dx, dy)
        local grounded = v.grounded
        local closeBall = length(v.bx - v.x, v.by - v.y) < v.r + 7
        local liftShot = closeBall and (v.bx - v.x) * v.sign > 1
            and v.by > v.y + 2 and v.by < v.y + 13
        local jump = grounded and ((dy > 4 and math.abs(dx) < math.max(10, dy * 1.5)) or liftShot)
        if jump and liftShot then dx, dy = v.sign * 5, math.max(dy, 8) end
        local x, y
        if grounded and not jump and ty < v.y + 7 then
            x = clamp(dx * 0.22 - v.vx * 0.027, -1, 1)
            y = 0
        else
            x, y = unit(dx * 3 - v.vx * 0.45, dy * 3 - v.vy * 0.5)
        end
        local alignment = v.fx * x + v.fy * y
        local boost = v.c.boost > (defending and 1 or 7) and alignment > 0.6
            and distance > 5 and not (grounded and y < -0.1)
        if distance < 8 and length(v.vx, v.vy) > distance * 4 then boost = false end
        return action(x, y, boost, jump, jump or (not grounded and v.vy > 0 and dy > 2), defending and "save" or "intercept")
    end
    local function shots(v, now, aimX, aimY, base, allowSpecial)
        local result = { base }
        local dx, dy = unit(aimX - v.bx, aimY - v.by)
        local rx, ry = unit(v.bx - v.x, v.by - v.y)
        local dist = length(v.bx - v.x, v.by - v.y)
        local attacks = rx * dx + ry * dy > 0.72 and rx * v.sign > 0.25
        local c = v.c
        local mayPress = now - lastPress >= 0.16 and canFlip(c)
        if not v.grounded and not c.flipping and dist < 15 and attacks then
            -- Gold: ray from the tail while dodging (not a generic front flip).
            if allowSpecial and mayPress and rayHits(v, -v.fx, -v.fy, Tuning.Settings.dodgeShotRange / UU) then
                result[#result + 1] = action(-rx, -ry, false, true, false, "gold shot")
            end
            -- Purple: neutral jump fires the ray out through the wheels.
            if allowSpecial and mayPress and rayHits(v, -v.ux, -v.uy, Tuning.Settings.jumpShotRange / UU) then
                result[#result + 1] = action(0, 0, false, true, false, "purple shot")
            end
            -- Face the tail (gold) or wheels (purple) at the ball while closing in.
            if allowSpecial then
                result[#result + 1] = action(-rx, -ry, false, false, false, "gold setup")
                result[#result + 1] = action(-ry * c.fs / c.us, rx * c.fs / c.us, false, false, false, "purple setup")
            end
            if mayPress and dist < v.r + 3.7 and v.fx * rx + v.fy * ry > 0.65 then
                result[#result + 1] = action(rx, ry, false, true, false, "power flip")
            end
        end
        result[#result + 1] = action(base.x, base.y, false, false, base.held, "controlled approach")
        return result
    end

    -- Multi-tick plans: each segment lasts `ticks` physics ticks and `press`
    -- fires on its first tick. `aim` segments steer at the ball (plus `lift`).
    local function sequence(name, segments)
        local total = 0
        for _, seg in ipairs(segments) do total = total + seg.ticks end
        local first = segments[1]
        local a = action(first.x or 0, first.y or 0, first.boost, first.press, first.held, name)
        a.seq, a.length, a.needsTouch = segments, total, true
        return a
    end
    local function segmentAt(seq, tick)
        local stop = 0
        for _, seg in ipairs(seq) do
            local start = stop + 1
            stop = stop + seg.ticks
            if tick <= stop then return seg, tick == start end
        end
        return nil, false
    end
    local function inputAt(cand, tick, getState)
        if not cand.seq then
            return cand.x, cand.y, cand.press and tick == 1, cand.held and tick < 23, cand.boost
        end
        local seg, first = segmentAt(cand.seq, tick)
        if not seg then return 0, 0, false, false, false end
        local x, y = seg.x or 0, seg.y or 0
        if seg.aim then
            local s = getState()
            if s then x, y = unit(s.bx - s.x, s.by - s.y + (seg.lift or 0)) end
        end
        return x, y, seg.press == true and first, seg.held == true, seg.boost == true
    end
    -- Jump, release, then dodge into the ball. dodgeTick >= 22 keeps the second
    -- press outside the 0.16 s re-press window.
    local function jumpFlip(name, dirX, holdTicks, dodgeTick, lift, boost)
        return sequence(name, {
            { ticks = 1, x = dirX * 0.4, y = 1, press = true, held = true, boost = boost },
            { ticks = holdTicks - 1, x = dirX * 0.4, y = 1, held = true, boost = boost },
            { ticks = dodgeTick - holdTicks - 1, x = dirX, y = 0, boost = boost },
            { ticks = 1, aim = true, lift = lift, press = true },
            { ticks = 18, aim = true, lift = lift },
        })
    end
    local function secondPressTick(seq)
        local stop, presses = 0, 0
        for _, seg in ipairs(seq) do
            if seg.press then
                presses = presses + 1
                if presses == 2 then return stop + 1 end
            end
            stop = stop + seg.ticks
        end
        return nil
    end

    ---------------------------------------------------------------- evaluation
    local frameBallGravity = -30 -- studs/s^2, refreshed every decision
    local function score(copy, slot, state, original, tx, ty, defending)
        local v = sample(copy, slot, state)
        if not v then return -huge end
        local toward = (v.bx - original.bx) * v.sign
        local value = toward * (defending and 2.5 or 1.8) + v.bvx * v.sign * 0.18
        value = value - length(v.x - tx, v.y - ty) * 0.38
        -- Retaining a usable position for the next touch matters after a hit.
        local separation = length(v.x - v.bx, v.y - v.by)
        value = value - math.max(0, separation - 14) * 0.35
        if not defending then
            value = value + v.vx * v.sign * 0.09
            value = value - math.max(0, (original.x - v.x) * v.sign) * 0.65
        end
        local goalY = clamp(v.by, v.enemy.lo + v.r, v.enemy.hi - v.r)
        value = value - math.abs(v.by - goalY) * 0.08 + v.c.boost * 0.025
        local ownEdge = v.sign > 0 and v.own.right or v.own.left
        local enemyEdge = v.sign > 0 and v.enemy.left or v.enemy.right
        if (v.bx - ownEdge) * v.sign < -v.r * 0.3 and v.by > v.own.lo and v.by < v.own.hi then value = value - 2000 end
        if (v.bx - enemyEdge) * v.sign > v.r * 0.3 and v.by > v.enemy.lo and v.by < v.enemy.hi then value = value + 2000 end
        if defending and (v.bx - ownEdge) * v.sign < 18 then value = value - math.max(0, -v.bvx * v.sign) * 0.6 end
        -- Look past the rollout: a ball already arcing into our net is a
        -- delayed own goal even if it hasn't crossed the line yet.
        if v.bvx * v.sign < -3 then
            local t = (ownEdge - v.bx) / v.bvx
            if t > 0 and t < 1.5 then
                local y = v.by + v.bvy * t + 0.5 * frameBallGravity * t * t
                if y > v.own.lo - v.r and y < v.own.hi + v.r then value = value - 300 * (1.5 - t) end
            end
        end
        for _, other in ipairs(v.others) do
            if other.team ~= v.team and (other.x - original.bx) * v.sign > -3 then
                if math.abs(v.bx - other.x) < 13 then
                    value = value - math.max(0, 9 - math.abs(v.by - other.y)) * 0.8
                    if v.by > other.y + v.r + 3 and v.bvx * v.sign > 3 then value = value + 4 end
                end
            end
        end
        if not defending and v.c.tBallReset > original.c.tBallReset then
            value = value + 7 + math.max(0, v.c.boost - original.c.boost) * 0.08
        end
        return value
    end
    local TOUCH_REQUIRED = { ["power flip"] = true, ["flip over defender"] = true }
    local function touchedBy(world, slot, from)
        local events = world.events
        for n = (from or 0) + 1, #events do
            local e = events[n]
            if (e[1] == "balltouch" or e[1] == "actionshot") and e[2] == slot then return true end
        end
        return false
    end
    local function rollout(live, slot, state, cand, data, ticks)
        syncClone(shotWorld, live, data)
        local setup = cand.name == "gold setup" or cand.name == "purple setup"
        local fired = false
        local getState = function() return sample(shotWorld, slot, state, true) end
        for i = 1, ticks do
            local x, y, press, held, boost = inputAt(cand, i, getState)
            if setup and not fired then
                local s = getState()
                if s then
                    local dx, dy, range
                    if cand.name == "gold setup" then
                        dx, dy, range = -s.fx, -s.fy, Tuning.Settings.dodgeShotRange / UU
                    else
                        dx, dy, range = -s.ux, -s.uy, Tuning.Settings.jumpShotRange / UU
                    end
                    if canFlip(s.c) and not s.grounded and rayHits(s, dx, dy, range) then
                        press, fired = true, true
                        if cand.name == "purple setup" then x, y = 0, 0 end
                    end
                end
            end
            World.setInput(shotWorld, slot, x, y, press, held, boost, false, false, false)
            World.substep(shotWorld, dt)
        end
    end
    -- Baseline first, then specials ready to fire now, then the rest in
    -- round-robin order so every candidate gets simulated under a tight budget.
    local rr = 0
    local function orderCandidates(candidates, baseline)
        local ordered, rest = { baseline }, {}
        for _, c in ipairs(candidates) do
            if c ~= baseline then
                if c.press and (c.name == "gold shot" or c.name == "purple shot" or c.name == "power flip") then
                    ordered[#ordered + 1] = c
                else
                    rest[#rest + 1] = c
                end
            end
        end
        local n = #rest
        if n > 0 then
            rr = rr + 1
            for k = 0, n - 1 do ordered[#ordered + 1] = rest[(rr + k) % n + 1] end
        end
        return ordered
    end
    local function search(live, slot, state, v, candidates, tx, ty, defending, deadline)
        local data = snapshot(live)
        local start = clock()
        local baseline = candidates[1]
        local ticks = B.config.rolloutTicks or 36
        for _, c in ipairs(candidates) do
            if c.seq then ticks = math.max(ticks, c.length + 8) end
        end
        local best, bestScore, tested = baseline, -huge, 0
        for _, cand in ipairs(orderCandidates(candidates, baseline)) do
            if tested > 0 and clock() >= deadline then break end
            rollout(live, slot, state, cand, data, ticks)
            local value = score(shotWorld, slot, state, v, tx, ty, defending)
            local touched = touchedBy(shotWorld, slot)
            if (TOUCH_REQUIRED[cand.name] or cand.needsTouch) and not touched then value = -huge end
            local nextVX = shotWorld.ball.vx * S
            if touched and nextVX * v.sign < -5 and nextVX * v.sign < v.bvx * v.sign - 3 then value = -huge end
            if value > bestScore then bestScore, best = value, cand end
            tested = tested + 1
        end
        B.lastSearchMs, B.tested, B.candidates = (clock() - start) * 1000, tested, #candidates
        return best
    end
    -- Simulate the chosen action; if it risks an own goal or a backward touch,
    -- swap in the safest alternative.
    local function safeRecovery(live, slot, state, v, chosen, deadline)
        local data = snapshot(live)
        local ownLine = v.sign > 0 and v.own.right or v.own.left
        local gravity = Tuning.World.gravity * S
        local getState = function() return sample(shotWorld, slot, state, true) end
        local function evaluate(a)
            syncClone(shotWorld, live, data)
            local risk, ownTouch = 0, false
            local previousSpeed = v.bvx * v.sign
            local seen = 0
            local ticks = math.max(30, (a.length or 0) + 6)
            for i = 1, ticks do
                local x, y, press, held, boost = inputAt(a, i, getState)
                World.setInput(shotWorld, slot, x, y, press, held, boost, false, false, false)
                World.substep(shotWorld, dt)
                local bx, by = shotWorld.ball.x * S, shotWorld.ball.y * S
                local speed = shotWorld.ball.vx * S * v.sign
                if touchedBy(shotWorld, slot, seen) then
                    ownTouch = true
                    if speed < -3 and speed < previousSpeed - 2 then risk = math.max(risk, 200 + (-speed) * 2) end
                end
                seen = #shotWorld.events
                if (bx - ownLine) * v.sign < 0 and by > v.own.lo - v.r * .4 and by < v.own.hi + v.r * .4 then
                    risk = math.max(risk, 100000 + (ticks - i) * 100)
                end
                if ownTouch and speed < -3 and (bx - ownLine) * v.sign < 28
                    and by > v.own.lo - v.r and by < v.own.hi + v.r then
                    risk = math.max(risk, 800 + (-speed) * 3)
                end
                previousSpeed = speed
            end
            local car, ball = shotWorld.cars[slot].body, shotWorld.ball
            local vx, vy = ball.vx * S, ball.vy * S
            if vx * v.sign < -3 then
                local t = (ownLine - ball.x * S) / vx
                local y = ball.y * S + vy * t + .5 * gravity * t * t
                if t > 0 and t < .9 and y > v.own.lo - v.r and y < v.own.hi + v.r then
                    risk = math.max(risk, ownTouch and 90000 or 50000)
                end
            end
            local separation = math.abs(car.y - ball.y) * S
            local progress = (ball.x * S - v.bx) * v.sign
            return risk, separation * .12 + progress * .25
        end
        local risk, quality = evaluate(chosen)
        B.safetyRisk, B.safetyOverride = risk, false
        if risk == 0 then return chosen end
        local best, bestRisk, bestQuality = chosen, risk, quality
        local mayJump = live.t - lastPress >= .16 and canFlip(v.c)
        local alternatives = {
            action(0, 0, false, false, false, "cancel risky touch"),
            action(0, 0, false, mayJump, mayJump, "vertical clear"),
            action(v.sign, 0, false, false, false, "brake backward touch"),
            action(v.sign * .4, 1, false, v.grounded and mayJump, v.grounded and mayJump, "avoid backward hit"),
            action(v.sign * .4, -1, false, false, false, "avoid backward hit"),
        }
        for index, alternative in ipairs(alternatives) do
            if index > 1 and clock() >= deadline then break end
            local r, q = evaluate(alternative)
            if r < bestRisk or (r == bestRisk and q > bestQuality) then
                best, bestRisk, bestQuality = alternative, r, q
            end
        end
        B.safetyRisk, B.safetyOverride = bestRisk, best ~= chosen
        return best
    end

    ---------------------------------------------------------------- state
    local SOFT_ROLES = { attack = true, ["first touch"] = true, challenge = true, pursuit = true,
        support = true, shadow = true, possession = true }
    local NO_CROSSING = { kickoff = true, ["chain reset"] = true, reset = true, rotate = true,
        recharge = true, recover = true }
    local FINISHERS = { ["gold shot"] = true, ["purple shot"] = true, ["power flip"] = true,
        ["jump flip"] = true, ["jump flip high"] = true }
    local carriedName, carryUntil
    local kickoffUntil, recoveryUntil = -huge, -huge
    local recharging = false
    local heavyDeadline = huge
    local lastMobility = -huge
    local chain = { phase = "idle", stamp = -huge, popAt = -huge, pops = 0, deadline = 0 }
    local activePlan
    local prevRole, roleSince = nil, -huge
    local stuckX, stuckY, stuckSince = 0, 0, nil
    local trace, traceHead = {}, 0
    lastPlan, lastPress = -huge, -huge

    local function planStep(plan, v, tick)
        local press = false
        for k = plan.lastTick + 1, tick do
            local seg, first = segmentAt(plan.cand.seq, k)
            if seg and first and seg.press then press = true end
        end
        plan.lastTick = tick
        local x, y, _, held, boost = inputAt(plan.cand, tick, function() return v end)
        return action(x, y, boost, press, held, plan.cand.name)
    end

    function B:reset()
        lastWorld, lastMutKey, forecast, shotWorld = nil, nil, nil, nil
        clearForecast()
        carriedName, carryUntil = nil, nil
        kickoffUntil, recoveryUntil = -huge, -huge
        recharging = false
        lastMobility = -huge
        chain = { phase = "idle", stamp = -huge, popAt = -huge, pops = 0, deadline = 0 }
        lastPlan, lastPress = -huge, -huge
        activePlan = nil
        prevRole, roleSince = nil, -huge
        stuckSince = nil
        frameSnap = nil
    end

    function B:getTrace()
        local out, n = {}, #trace
        for k = 1, n do out[k] = trace[(traceHead + k - 1) % n + 1] end
        return out
    end

    ---------------------------------------------------------------- decide
    function B:decide(live, slot, state)
        state = state or {}
        local v = sample(live, slot, state)
        if not v then self.status = "waiting for car"; return action(0, 0, false, false, false, "waiting for car") end
        local now = live.t
        if not self.lastTime or now < self.lastTime or live ~= lastWorld then self:reset() end
        self.lastTime = now
        local started = clock()
        local cfg = self.config
        local style = self.styles[cfg.style] or self.styles.balanced
        local mut = live.mut or {}
        refreshConstants()
        frameSnap = nil
        heavyDeadline = started + math.max(0.3, cfg.budgetMs or 1.6) / 1000
        ensureClones(live)
        updateForecast(live, v, now, math.min(heavyDeadline, started + (cfg.forecastBudgetMs or 0.6) / 1000))
        local pts, age = getPath(v, live, now)
        frameBallGravity = ballGravity(live)

        local middle = (v.own.x + v.enemy.x) * 0.5
        local ownLine = v.sign > 0 and v.own.right or v.own.left
        local ballSpeed = length(v.bvx, v.bvy)
        if math.abs(v.bx - middle) < 3 and v.by < v.r + 4 and ballSpeed < 3 then
            kickoffUntil = now + 1.25
        elseif ballSpeed > 8 then
            kickoffUntil = math.min(kickoffUntil, now) -- the ball is in play
        end
        local kickoff = now < kickoffUntil
        local aimX, aimY = attackAim(v)
        local threatT = forecastThreat(v, pts, age)
        local defending = (threat(v) or (threatT ~= nil and threatT < 2.4)) and true or false

        local capacity = Tuning.Settings.maxBoostFuel * math.max(mut.maxBoostScale or 1, 0)
        local unlimited = (mut.maxBoostScale or 1) < 0 or (state.freeplayBoost == true and state.localSim)
        local fuelRatio = (unlimited or capacity <= 0) and 1 or v.c.boost / capacity
        local canRecharge = capacity > 0 and (mut.boostRegenScale or 1) > 0
        if not recharging and fuelRatio < 0.22 and canRecharge then recharging = true end
        if not canRecharge then recharging = false end
        if recharging and fuelRatio >= 0.55 then recharging = false end

        -- Who reaches the ball first, measured against the predicted path.
        local ownDistance = length(v.x - v.bx, v.y - v.by)
        local horizonLeft = math.max(0, pts[#pts].t - age)
        local function timeTo(actor)
            local t = intercept(actor, pts, age, v.r)
            if t then return t end
            return math.max(horizonLeft, arrival(actor, v.bx, v.by, v.bvx, v.bvy, v.r))
        end
        local ours = timeTo(v)
        local enemyTime, allyTime = huge, huge
        local defender, defenderDistance = nil, huge
        for _, other in ipairs(v.others) do
            local t = timeTo(other)
            if other.team == v.team then
                if (v.bx - other.x) * v.sign > -2 then allyTime = math.min(allyTime, t) end
            else
                enemyTime = math.min(enemyTime, t)
                local gap = (other.x - v.bx) * v.sign
                if gap > -3 and gap < 28 and math.abs(other.y - v.by) < 12 and gap < defenderDistance then
                    defender, defenderDistance = other, gap
                end
            end
        end

        local resetOpportunity = not v.grounded and not v.c.flipping and v.by > 12
            and ownDistance < v.r + 5 and (v.c.dodges <= 0 or v.c.combined <= 0)
            and (v.bx - v.own.x) * v.sign > 32
        local actualReset = v.c.tBallReset > 0 and now - v.c.tBallReset < .14
        local chainSafe = not defending and not v.grounded and v.by > v.y + 2
            and (v.bx - middle) * v.sign > 8 and enemyTime > .22
        if chain.phase ~= "idle" and (not chainSafe or now > chain.deadline or ownDistance > 65) then chain.phase = "idle" end
        if chainSafe and actualReset and v.c.tBallReset > chain.stamp then
            if chain.phase == "idle" or (chain.phase == "catch" and now - chain.popAt > .16) then
                chain.phase, chain.stamp, chain.readyAt = "settle", v.c.tBallReset, now + (chain.pops > 0 and .025 or .12)
                chain.deadline = now + 3.5
            end
        end
        -- Margins widen slightly for the role we already hold (hysteresis).
        local contest = style.contest + (prevRole == "challenge" and 0.08 or 0)
        local shadowMargin = style.shadow - (prevRole == "shadow" and 0.06 or 0)
        local goalSide = (v.bx - v.x) * v.sign > -1
        local firstTouch = enemyTime < huge and ours + style.firstTouch < enemyTime and allyTime + 0.12 >= ours
            and goalSide and ownDistance > v.r + 3 and ours < 1.5
        local reachableContest = enemyTime < 1.1 and ours < enemyTime + contest
            and ownDistance < 40 and goalSide and allyTime + 0.12 >= ours
        local returnNeeded = not v.grounded
            and ((v.x - v.bx) * v.sign > 8 or ((v.bx - middle) * v.sign < 0 and v.y > v.by + 15))
            and ((v.bvx * v.sign < -5) or enemyTime < ours + .2)
        local gravity = math.max(1, -Tuning.World.gravity * S * (mut.gravityScale or 1))
        local coastRise = math.max(0, v.vy) ^ 2 / (2 * gravity)
        local missingHeight = math.max(0, v.by - v.y - coastRise - 4)
        local climbFuel = Tuning.Settings.boostBurnRate * math.sqrt(2 * missingHeight /
            math.max(1, Tuning.Settings.boostForceScale * S))
        local cannotClimb = not unlimited and missingHeight > 8 and v.c.boost < climbFuel + capacity * .12
        local pursuit = not v.grounded and not v.c.flipping and ownDistance > 20
            and (v.bx - v.x) * v.sign > 14 and (v.bx - middle) * v.sign > 5
            and canFlip(v.c) and v.bvx * v.sign > 2 and math.abs(v.by - v.y) < 24
        local role = "attack"
        if defending then role = "save"
        elseif kickoff then role = "kickoff"
        elseif chain.phase ~= "idle" and chainSafe then role = "chain reset"
        elseif returnNeeded then role = "return"
        elseif cannotClimb and not resetOpportunity then
            role = (v.grounded or v.c.collidingStatic) and "recharge" or "recover"
            recharging = true
        elseif firstTouch then role = "first touch"
        elseif resetOpportunity then role = "reset"
        elseif reachableContest then role = "challenge"
        elseif pursuit then role = "pursuit"
        elseif recharging and not (ownDistance < v.r + 4 and (v.bx - middle) * v.sign > 15
            and (v.bx - v.x) * v.sign > 1) then
            role = (v.grounded or v.c.collidingStatic) and "recharge" or "recover"
        elseif (v.x - v.bx) * v.sign > v.r + 3 then role = "rotate"
        elseif allyTime + 0.2 < ours and ownDistance > 16 then role = "support"
        elseif enemyTime + shadowMargin < ours and (v.bx - middle) * v.sign < 12 and ownDistance > 16 then role = "shadow"
        elseif ownDistance < 18 and (v.bx - v.x) * v.sign > 0
            and math.abs(v.bvx) < 35 and enemyTime > ours + 0.15 then role = "possession"
        elseif now < recoveryUntil then role = "follow-through" end
        -- Don't flicker between soft roles from one frame to the next.
        if role ~= prevRole then
            if SOFT_ROLES[role] and SOFT_ROLES[prevRole] and now - roleSince < 0.12 then
                role = prevRole
            else
                prevRole, roleSince = role, now
            end
        end

        local tx, ty, interceptT = target(v, pts, age, aimX, aimY, defending)
        local function clampGoalSide(x, line)
            return v.sign > 0 and math.max(x, line) or math.min(x, line)
        end
        if defending then
            -- Meet the incoming ball in front of the goal (on its predicted
            -- path) instead of chasing it into the net.
            local catchTime = clamp(ownDistance / 70, 0.08, 0.4)
            local cx, cy = pathAt(pts, age, catchTime)
            local guard = ownLine + v.sign * (v.r + 5)
            tx = clampGoalSide(cx - v.sign * (v.r + 1.5), guard)
            ty = clamp(math.max(2, cy), 2, v.own.hi - 1)
            if v.by > v.y + 5 and math.abs(v.bx - v.x) < 18 then
                local underX = pathAt(pts, age, 0.12)
                tx = clampGoalSide(underX, guard)
                ty = math.max(2, v.by - v.r - 1.8)
            end
        end
        -- Yield the attack to a teammate already closer and goal-side.
        if not defending and ownDistance > 16 then
            for _, other in ipairs(v.others) do
                if other.team == v.team and (v.bx - other.x) * v.sign > -2
                    and length(other.x - v.bx, other.y - v.by) + 9 < ownDistance then
                    tx = v.bx - v.sign * 20
                    ty = math.max(2, math.min(v.by * 0.5, v.own.hi * 0.65))
                    break
                end
            end
        end
        local guard = ownLine + v.sign * (v.r + 6)
        local function safeX(x) return clampGoalSide(x, guard) end
        local kickoffTaker = false
        if role == "kickoff" then
            -- Closest teammate takes the kickoff; everyone else covers.
            kickoffTaker = true
            for _, other in ipairs(v.others) do
                if other.team == v.team and length(other.x - v.bx, other.y - v.by) + 1.5 < ownDistance then
                    kickoffTaker = false
                end
            end
            if kickoffTaker then
                tx, ty = v.bx - v.sign * (v.r + 1), math.max(1.4, v.by - v.r * 0.35)
            else
                tx, ty = safeX(middle - v.sign * 32), 2
            end
        elseif role == "shadow" or role == "support" then
            tx = safeX(v.bx - v.sign * (role == "shadow" and 16 or 23))
            ty = math.max(2, math.min(v.by * 0.6, v.own.hi * 0.6))
        elseif role == "recharge" then
            -- Sideswipe replenishes fuel against a surface, not at boost pads.
            tx, ty = safeX(v.bx - v.sign * 18), 2
            if math.abs(tx - v.x) < 12 then tx = v.x end
        elseif role == "recover" then
            tx, ty = safeX(v.bx - v.sign * 18), 2
        elseif role == "return" then
            tx = safeX(v.bx - v.sign * 14)
            ty = math.max(3, math.min(v.by, v.own.hi * 0.6))
        elseif role == "challenge" or role == "first touch" or role == "pursuit" then
            local lead = clamp(ours * 0.65, 0.05, 0.5)
            local px, py = pathAt(pts, age, lead)
            tx, ty = px + v.sign, math.max(2, py - 1)
        elseif role == "possession" then
            tx, ty = v.bx + v.sign * 1.5, math.max(2, v.by - 2)
        elseif role == "rotate" then
            tx = safeX(v.bx - v.sign * (v.r + 7))
            ty = v.by > v.r + 10 and math.max(2, v.by - v.r - 6) or v.by + v.r + 7
        end

        -- Never route through the ball from its attacking side: when we are on
        -- the wrong side and the straight path to the target passes the ball,
        -- go over a low ball (or under a high one) to get goal-side first.
        if not NO_CROSSING[role] and (v.x - v.bx) * v.sign > 1.5 then
            local sx, sy = tx - v.x, ty - v.y
            local len2 = sx * sx + sy * sy
            local k = len2 > 1e-6 and clamp(((v.bx - v.x) * sx + (v.by - v.y) * sy) / len2, 0, 1) or 0
            if length(v.x + sx * k - v.bx, v.y + sy * k - v.by) < v.r + 4 then
                tx = v.bx - v.sign * (v.r + 6)
                ty = v.by > v.r + 10 and math.max(2, v.by - v.r - 6) or v.by + v.r + 7
                if role == "attack" or role == "challenge" or role == "first touch" or role == "possession" then
                    role = "cross over"
                end
            end
        end

        local base = steering(v, tx, ty, defending)
        base.name = role
        if role == "kickoff" then
            if kickoffTaker then
                if v.grounded and ty < v.y + 7 then
                    base.x, base.y, base.press, base.held = tx >= v.x and 1 or -1, 0, false, false
                end
                base.boost = v.c.boost > 0 and v.fx * base.x + v.fy * base.y > 0.5
                base.name = "kickoff charge"
            else
                base.boost, base.name = false, "kickoff cover"
            end
        end
        if (role == "first touch" or role == "challenge" or role == "pursuit") and ownDistance > v.r + 3 then
            base.x, base.y = unit(tx - v.x - v.vx * 0.08, ty - v.y - v.vy * 0.08)
            if v.grounded and ty < v.y + 5 then base.x, base.y = v.sign, 0 end
            base.boost = (unlimited or v.c.boost > 1) and v.fx * base.x + v.fy * base.y > 0.5
        end
        if role == "save" and ownDistance < v.r + 5 and v.by > v.y + 2
            and math.abs(v.bx - v.x) < v.r + 1 and v.uy > .7
            and canFlip(v.c) and now - lastPress > .2 then
            base = action(0, 0, false, true, true, "vertical clear")
        end
        if role == "recharge" then
            base.boost, base.press, base.held = false, false, false
            base.x, base.y = clamp((tx - v.x) * 0.08 - v.vx * 0.04, -0.5, 0.5), 0
        elseif role == "recover" then
            -- Downward stick activates the game's stronger downward DI.
            -- Stay inside the 17.5-degree fast-fall cone once goal-side.
            base.x, base.y = unit(clamp((tx - v.x) * 0.015, -0.22, 0.22), -1)
            base.boost, base.press, base.held = v.c.boost > 1 and v.y > 10
                and v.fx * base.x + v.fy * base.y > .7, false, false
            base.name = base.boost and "recovery dive" or "fast fall"
            if v.y > 24 and ownDistance > 20 and not v.c.flipping and canFlip(v.c)
                and v.fx * base.x + v.fy * base.y > .8 and now - lastMobility > .75
                and now - lastPress > .2 then
                base.press, base.boost, base.name = true, false, "surface recovery flip"
                lastMobility = now
            end
        elseif role == "possession" then
            local controlledSpeed = math.max(10, v.bvx * v.sign + 5)
            base.boost = v.vx * v.sign < controlledSpeed and ownDistance > v.r + 3 and fuelRatio > 0.45
            base.name = "controlled touch"
        elseif role == "return" then
            base.x, base.y = unit(tx - v.x - v.vx * 0.18, ty - v.y - v.vy * 0.12)
            base.held, base.press = false, false
            base.boost = v.c.boost > 3 and v.fx * base.x + v.fy * base.y > 0.5
            if not v.c.flipping and canFlip(v.c)
                and now - lastMobility > 0.75 and now - lastPress > 0.2
                and v.fx * base.x + v.fy * base.y > 0.7
                and length(tx - v.x, ty - v.y) > 22 then
                base.press, base.boost, base.name = true, false, "defensive return flip"
                lastMobility = now
            end
        elseif role == "reset" then
            local rx, ry = unit(v.bx - v.x, v.by - v.y)
            base.x, base.y = -ry * v.c.fs / v.c.us, rx * v.c.fs / v.c.us
            base.press, base.held, base.boost, base.name = false, false, false, "wheels to ball"
        elseif role == "chain reset" then
            local rx, ry = unit(v.bx - v.x, v.by - v.y)
            local wheels = -v.ux * rx - v.uy * ry
            base.press, base.held, base.boost = false, false, false
            if chain.phase == "settle" then
                base.x, base.y = -ry * v.c.fs / v.c.us, rx * v.c.fs / v.c.us
                base.name = "chain reset: wheel contact"
                if now >= chain.readyAt and (chain.pops > 0 or fuelRatio > .8 or now > chain.readyAt + .18)
                    and wheels > .8 and ownDistance < v.r + 2.5
                    and canFlip(v.c) and now - lastPress > .16 then
                    base.x, base.y, base.press, base.name = 0, 0, true, "chain reset: pop"
                    chain.phase, chain.popAt, chain.deadline = "catch", now, now + 3.5
                    chain.stamp, chain.pops = v.c.tBallReset, chain.pops + 1
                end
            elseif ownDistance < v.r + 5 then
                base.x, base.y = -ry * v.c.fs / v.c.us, rx * v.c.fs / v.c.us
                base.name = "chain reset: reacquire wheels"
            else
                base.x, base.y = unit((v.bx - v.x) * 3 + (v.bvx - v.vx) * .5,
                    (v.by - v.y) * 3 + (v.bvy - v.vy) * .5)
                base.boost = v.c.boost > 12 and v.fx * base.x + v.fy * base.y > .5
                base.name = "chain reset: catch ball"
            end
        end
        if role == "save" and not v.grounded and not v.c.flipping and ownDistance > 24
            and canFlip(v.c) and now - lastMobility > .75 and now - lastPress > .2
            and v.fx * base.x + v.fy * base.y > .8 then
            base.press, base.held, base.boost, base.name = true, false, false, "defensive return flip"
            lastMobility = now
        end
        if (role == "pursuit" or role == "first touch") and not v.grounded and not v.c.flipping
            and canFlip(v.c) and ownDistance > 22 and ownDistance < 58 and now - lastMobility > .75
            and now - lastPress > .2 and base.x * v.sign > .5
            and v.fx * base.x + v.fy * base.y > .8
            and v.vx * base.x + v.vy * base.y < 40 then
            base.press, base.held, base.boost, base.name = true, false, false, "pursuit flip"
            lastMobility = now
        end

        -- A committed multi-tick plan (jump -> dodge) keeps running unless the
        -- situation changed under it.
        local planAction
        if activePlan then
            local plan = activePlan
            local tick = math.floor((now - plan.start) / dt + 0.5) + 1
            local beforeDodge = plan.dodgeTick ~= nil and tick < plan.dodgeTick
            if tick > plan.cand.length or defending
                or (beforeDodge and tick > 8 and v.grounded)
                or (beforeDodge and v.c.dodges <= 0) then
                activePlan = nil
            else
                planAction = planStep(plan, v, tick)
            end
        end

        local recovering = now < recoveryUntil
        local enemyEdge = v.sign > 0 and v.enemy.left or v.enemy.right
        local finishing = math.abs(enemyEdge - v.bx) < 30
        local kickoffCharge = role == "kickoff" and kickoffTaker
        local chosen = base
        local planned = false
        local reserve = capacity * ((v.bx - middle) * v.sign < 0 and 0.25 or 0.16) * (style.reserve or 1)
        local requiredFuel = 0
        if planAction then
            chosen = planAction
        else
            -- Gold's backwards dodge is a situational finish, never the default
            -- kickoff or the immediate recovery after the previous touch.
            local allowSpecial = not kickoff and not recovering
                and (role == "challenge" or role == "save" or (role == "attack" and (finishing or defender))
                    or (role == "possession" and v.by > v.enemy.lo and finishing))
            if not allowSpecial and (carriedName == "gold setup" or carriedName == "purple setup") then
                carriedName, carryUntil = nil, nil
            end
            local candidates = shots(v, now, aimX, aimY, base, allowSpecial)
            local mayPress = now - lastPress > 0.2 and canFlip(v.c)
            if (role == "challenge" or role == "possession" or role == "attack") and ownDistance < v.r + 7
                and (v.bx - v.x) * v.sign > 0 and mayPress then
                if defender and v.grounded then
                    candidates[#candidates + 1] = action(v.sign * 0.55, 1, false, true, true, "chip over defender")
                elseif defender and not v.c.flipping and not v.grounded then
                    local dx, dy = unit(v.bx - v.x, v.by - v.y + v.r * 0.7)
                    candidates[#candidates + 1] = action(dx, dy, false, true, false, "flip over defender")
                end
            end
            -- Jump-and-dodge shots: kept only if the rollout shows a real touch.
            if v.grounded and mayPress and not defending then
                local dirX = v.bx >= v.x and 1 or -1
                local shooting = (role == "challenge" or role == "first touch"
                    or (role == "attack" and (finishing or defender or enemyTime < 0.55)))
                    and (v.bx - v.x) * v.sign > 0 and ownDistance < v.r + 16 and v.by < v.y + 14
                if kickoffCharge and ownDistance < 26 then
                    candidates[#candidates + 1] = jumpFlip("kickoff flip", dirX, 6, 22, 0, true)
                    candidates[#candidates + 1] = jumpFlip("kickoff flip high", dirX, 12, 24, v.r * 0.6, true)
                elseif shooting then
                    candidates[#candidates + 1] = jumpFlip("jump flip", dirX, 6, 22, 0, false)
                    candidates[#candidates + 1] = jumpFlip("jump flip high", dirX, 14, 25, v.r * 0.6, false)
                end
            end

            -- Generic escapes near the ball, so the rollout can choose not to
            -- plough through it (e.g. catching a ball rolling toward our net).
            if ownDistance < v.r + 12 and not kickoff and role ~= "chain reset" and role ~= "reset" then
                local away = v.vx > 0 and -1 or 1
                if v.grounded and mayPress then
                    local dx = unit(tx - v.x, 0)
                    candidates[#candidates + 1] = action(dx * 0.5, 1, false, true, true, "hop")
                end
                candidates[#candidates + 1] = action(away, 0, false, false, false, "brake")
                if not v.grounded then
                    candidates[#candidates + 1] = action(base.x * 0.3, -1, false, false, false, "dive")
                end
            end

            local interval = ownDistance < (cfg.nearPlanRange or 32) and (cfg.nearPlanInterval or 0)
                or (self.plannerInterval or 0.1)
            local searchDeadline = heavyDeadline - 0.00035
            if #candidates > 2 and now - lastPlan >= interval - 1e-6 and clock() < searchDeadline then
                lastPlan, planned = now, true
                chosen = search(live, slot, state, v, candidates, tx, ty, defending, searchDeadline)
                carriedName = not chosen.press and chosen ~= base and chosen.name or nil
                carryUntil = now + math.max(0.1, interval * 1.5)
            elseif #candidates > 2 then
                -- Between planning frames keep the last non-press choice.
                if carriedName and now < carryUntil then
                    for _, c in ipairs(candidates) do
                        if c.name == carriedName and not c.press then chosen = c; break end
                    end
                end
                -- A geometrically valid special can be timed between rollout cycles.
                for _, c in ipairs(candidates) do
                    if c.press and (c.name == "gold shot" or c.name == "purple shot") then chosen = c; break end
                end
            end
            if chosen.name == "gold setup" or chosen.name == "purple setup" then
                local readyName = chosen.name == "gold setup" and "gold shot" or "purple shot"
                for _, c in ipairs(candidates) do
                    if c.name == readyName then chosen = c; break end
                end
            end
            local isBase = chosen == base
            chosen = copyAction(chosen) -- never mutate a candidate that may be carried
            if chosen.press and now - lastPress < 0.16 then chosen.press = false end
            -- Keep the neutral purple jump neutral for its first physics tick.
            if chosen.name == "purple shot" then chosen.x, chosen.y, chosen.boost = 0, 0, false end
            if defender and isBase and chosen.press and chosen.y > 0.5
                and v.grounded and (role == "challenge" or role == "possession") then
                chosen.name = "chip over defender"
            end
            -- Allocate fuel from the actual burn/regen rates. Keep a reserve for
            -- the next save; spend it only for an emergency or an immediate touch.
            local distanceToTarget = length(tx - v.x, ty - v.y)
            requiredFuel = Tuning.Settings.boostBurnRate * clamp(distanceToTarget / 60, 0.08, 0.6)
            local alignment = v.fx * chosen.x + v.fy * chosen.y
            local closingSpeed = v.vx * chosen.x + v.vy * chosen.y
            local immediateTouch = ownDistance < v.r + 4 and (v.bx - v.x) * v.sign > 1
                and (v.bx - middle) * v.sign > 15 and (role == "attack" or role == "challenge")
            if not unlimited and chosen.boost and not kickoffCharge then
                local urgentReturn = role == "return" or role == "save" or role == "first touch"
                    or role == "challenge" or role == "pursuit"
                    or (role == "recover" and v.y > 10 and ty < v.y - 8)
                if role == "recharge" or role == "recover" or (v.c.boost <= reserve and not defending and not immediateTouch)
                    or alignment < 0.65 or v.c.flipping
                    or (closingSpeed > 48 and not defending)
                    or (distanceToTarget < 20 and closingSpeed > distanceToTarget * 2.5 and not defending)
                    or (distanceToTarget < 7 and closingSpeed > distanceToTarget * 3) then chosen.boost = false end
                if urgentReturn and v.c.boost > 1 and alignment > 0.55 and distanceToTarget > 8
                    and closingSpeed < 60 and not chosen.press then chosen.boost = true end
                if not v.grounded and not defending and ty > v.y + 10
                    and v.c.boost < requiredFuel + reserve * 0.5 and not immediateTouch then chosen.boost = false end
            end
            if role == "chain reset" and chain.phase == "catch" and ownDistance > v.r + 5
                and v.c.boost > 1 and alignment > .55 and not chosen.press then chosen.boost = true end
            -- An uncontested touch is not a shot: approach at the ball's speed.
            if (role == "possession" or role == "attack") and ownDistance < v.r + 7
                and not finishing and not defender and enemyTime > .55 then
                chosen.press, chosen.boost, chosen.held = false, false, false
                chosen.seq = nil
                chosen.name = "soft possession touch"
                if v.grounded then
                    local desiredSpeed = v.bvx + v.sign * 7
                    chosen.x, chosen.y = clamp((desiredSpeed - v.vx) * .09, -1, 1), 0
                end
            end
        end

        -- Never drive through the ball from its attacking side toward our net.
        -- Gain vertical separation first; then the rotate target takes us
        -- around it. A save may still reduce an already-incoming ball's speed.
        local contactX, contactY = v.bx - v.x, v.by - v.y
        local relativeSpeed = length(v.vx - v.bvx, v.vy - v.bvy)
        local riskRange = v.r + 4 + math.min(18, relativeSpeed * .2)
        local towardOwnBall = contactX * v.sign < -1 and ownDistance < v.r + 6
            and math.abs(contactY) < v.r + 3 and chosen.x * v.sign < -.1
        self.safetyOverride = false
        if towardOwnBall and role ~= "save" then
            local hop = v.grounded and v.c.combined > 0 and now - lastPress >= .16
            chosen = action(v.sign * .4, v.by < v.r + 10 and 1 or -1, false, hop, hop, "avoid backward hit")
            activePlan = nil
            -- The reflex is a starting point; simulate it and pick a safer
            -- escape if it would still knock the ball toward our net.
            if clock() < heavyDeadline then chosen = safeRecovery(live, slot, state, v, chosen, heavyDeadline) end
            self.safetyOverride = true
        elseif planAction then
            self.safetyRisk = 0 -- the plan was safety-checked when it was chosen
        elseif ownDistance < riskRange or (chosen.press and ownDistance < 25) then
            if clock() < heavyDeadline then
                chosen = safeRecovery(live, slot, state, v, chosen, heavyDeadline)
            else
                local rx, ry = unit(v.bx - v.x, v.by - v.y)
                local approach = (v.vx - v.bvx) * rx + (v.vy - v.bvy) * ry
                if rx * v.sign < -.15 and (approach > 1 or chosen.x * v.sign < -.1 or chosen.press) and ownDistance < v.r + 6 then
                    chosen = action(v.sign * .4, v.by < v.r + 10 and 1 or -1, false, false, false, "avoid backward hit")
                    self.safetyOverride = true
                end
            end
        else
            self.safetyRisk = 0
        end

        -- Unstick: no progress toward a distant target for a while -> hop.
        if not stuckSince or length(v.x - stuckX, v.y - stuckY) > 2.5 then
            stuckX, stuckY, stuckSince = v.x, v.y, now
        elseif not planAction and not chosen.press and role ~= "recharge" and role ~= "kickoff"
            and now - stuckSince > 1.2 and length(tx - v.x, ty - v.y) > 12
            and v.c.combined > 0 and v.c.jumps > 0 and now - lastPress > 0.3 then
            local dx, dy = unit(tx - v.x, ty - v.y)
            chosen = action(dx, math.max(0.4, dy), false, true, true, "unstick")
            stuckSince = now
        end

        if not planAction and chosen.seq and chosen.press then
            activePlan = { cand = chosen, start = now, lastTick = 1, dodgeTick = secondPressTick(chosen.seq) }
        end
        if chosen.press then
            lastPress = now
            if FINISHERS[chosen.name] then
                recoveryUntil = now + 0.7
                carriedName, carryUntil = nil, nil
            end
        end

        self.heavy = planned
        self.status, self.targetX, self.targetY = chosen.name, tx, ty
        self.distance, self.defending, self.threatTime = ownDistance, defending, threatT
        self.kickoff, self.recovering = kickoff, recovering
        self.role, self.fuelRatio, self.reserve, self.requiredFuel = role, fuelRatio, reserve, requiredFuel
        self.recharging = recharging
        self.chainPhase, self.chainPops = chain.phase, chain.pops
        self.ourArrival, self.enemyArrival, self.interceptTime = ours, enemyTime, interceptT
        self.plan = activePlan and activePlan.cand.name or nil
        self.forecastSeconds = (#fc.points - 1) * SPACING
        self.forecastRestarts = fc.restarts
        self.decisionMs = (clock() - started) * 1000
        traceHead = traceHead % TRACE_LENGTH + 1
        trace[traceHead] = { t = now, x = v.x, y = v.y, vx = v.vx, vy = v.vy,
            a = v.c.body.angle, bx = v.bx, by = v.by, bvx = v.bvx, bvy = v.bvy,
            team = v.team, boost = v.c.boost, jumps = v.c.jumps, dodges = v.c.dodges,
            role = role, action = chosen.name, sx = chosen.x, sy = chosen.y,
            press = chosen.press, held = chosen.held, boosting = chosen.boost,
            ours = ours, enemy = enemyTime, threat = threatT, ms = self.decisionMs,
            safetyRisk = self.safetyRisk, safetyOverride = self.safetyOverride }
        if v.c.tBallReset > 0 and (not self.lastReset or v.c.tBallReset > self.lastReset) then
            self.resetCount = (self.resetCount or 0) + 1
            self.lastReset = v.c.tBallReset
            lastPress = math.min(lastPress, now - 0.16)
        end
        return chosen
    end
    return B
end

-- ===== Client wiring =====
local environment = (getgenv and getgenv()) or _G
if environment.SideswipeBot and environment.SideswipeBot.Stop then pcall(environment.SideswipeBot.Stop) end
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local player = Players.LocalPlayer
local scripts = player:WaitForChild("PlayerScripts")
local RS = game:GetService("ReplicatedStorage")
local modules = RS:WaitForChild("SS2D", 15)
assert(modules, "SideswipeBot: this is not the supported Sideswipe Soccer game")
local function clientModule(name)
    local module = scripts:WaitForChild(name, 15)
    assert(module and module:IsA("ModuleScript"), "SideswipeBot: missing client module " .. name)
    return require(module)
end
local State = clientModule("ClientState")
local Controls = clientModule("Controls")
local Bridge = clientModule("NetBridge")
local World = require(modules:WaitForChild("World"))
local Tuning = require(modules:WaitForChild("Tuning"))
assert(type(Controls.sample) == "function" and Bridge.client and Bridge.localPlay
    and type(World.serialize) == "function" and type(World.deserialize) == "function",
    "SideswipeBot: the game API changed; this version is unsupported")

local brain = createBrain(World, Tuning)
local originalSample, originalStick = Controls.sample, Controls.stick
local api = { Enabled = true, Focused = true, Brain = brain, Version = VERSION,
    Config = brain.config, ManualOverride = true, Errors = 0 }
local stopped, controlling, overriding = false, false, false
local stickX, stickY = 0, 0
local manualUntil = 0
local errorWindow, errorCount = 0, 0
local connections = {}
local lastWorld, lastWorldTime, lastProgress = nil, nil, 0

function api.SetStyle(name)
    if not brain.styles[name] then return false end
    brain.config.style = name
    return true
end
local function cycleStyle()
    local order, index = brain.styleOrder, 1
    for i, name in ipairs(order) do if name == brain.config.style then index = i end end
    brain.config.style = order[index % #order + 1]
end
function api.ExportTrace()
    local report = { version = api.Version, frames = brain:getTrace(), errors = api.Errors,
        lastError = api.LastError, note = "Recent predicted state and bot inputs; no player identifiers." }
    local encoded = game:GetService("HttpService"):JSONEncode(report)
    if type(writefile) == "function" then
        writefile("SideswipeBot-trace.json", encoded)
        return "SideswipeBot-trace.json"
    end
    return encoded
end

---------------------------------------------------------------- panel
local gui = Instance.new("ScreenGui")
gui.Name = "SideswipeBotControl"
gui.ResetOnSpawn = false
gui.DisplayOrder = 110
local panel = Instance.new("TextButton")
panel.Name = "Panel"
panel.AutoButtonColor = false
panel.Text = ""
panel.Position = UDim2.new(0, 14, 0, 150)
panel.Size = UDim2.fromOffset(330, 72)
panel.BackgroundColor3 = Color3.fromRGB(17, 23, 39)
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = panel
local stroke = Instance.new("UIStroke")
stroke.Thickness = 1.5
stroke.Color = Color3.fromRGB(120, 100, 220)
stroke.Parent = panel
local function label(y, height, font, size, color)
    local text = Instance.new("TextLabel")
    text.BackgroundTransparency = 1
    text.Position = UDim2.new(0, 12, 0, y)
    text.Size = UDim2.new(1, -24, 0, height)
    text.Font = font
    text.TextSize = size
    text.TextColor3 = color
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.TextYAlignment = Enum.TextYAlignment.Top
    text.TextWrapped = true
    text.Parent = panel
    return text
end
local title = label(7, 18, Enum.Font.GothamBold, 14, Color3.fromRGB(205, 190, 255))
local body = label(27, 40, Enum.Font.Gotham, 12, Color3.fromRGB(170, 176, 200))
title.Text = "SideswipeBot " .. VERSION .. "  |  waiting for match"
gui.Parent = player:WaitForChild("PlayerGui")

---------------------------------------------------------------- control hook
local function worldNow()
    if stopped or not api.Enabled or not api.Focused or State.paused or State.overlay
        or UIS:GetFocusedTextBox() then return nil end
    local session = State.session
    if not session or session.phase ~= "match" or not State.mySlot then return nil end
    if State.mode and State.mode ~= "soccar" then return nil end
    local source
    if State.localSim then
        source = Bridge.localPlay
        if source.phase ~= "Play" then return nil end
    else
        source = Bridge.client
        if not State.netLive or not source:live() then return nil end
        if source.predTick and source.predTick <= source.frozenUntil then return nil end
    end
    local world = source.world
    if not world or not world.cars or not world.ball or not world.arena then return nil end
    local now = os.clock()
    if world ~= lastWorld or world.t ~= lastWorldTime then
        lastWorld, lastWorldTime, lastProgress = world, world.t, now
    end
    if now - lastProgress > 0.3 then return nil end
    return world
end

local function finite(x) return type(x) == "number" and x == x and x > -math.huge and x < math.huge end
local function releaseControl()
    if controlling then pcall(brain.reset, brain) end
    controlling = false
end

local automatedSample, automatedStick
function api.Stop()
    if stopped then return end
    stopped, api.Enabled, controlling = true, false, false
    for _, connection in ipairs(connections) do connection:Disconnect() end
    if Controls.sample == automatedSample then Controls.sample = originalSample end
    if Controls.stick == automatedStick then Controls.stick = originalStick end
    gui:Destroy()
    if environment.SideswipeBot == api then environment.SideswipeBot = nil end
end

automatedSample = function(...)
    -- Always drain original one-shot inputs so they cannot fire later on pause.
    local sx, sy, jp, jh, boost, roll, reverseRoll, flip = originalSample(...)
    local world = worldNow()
    if not world then
        releaseControl()
        overriding = false
        return sx, sy, jp, jh, boost, roll, reverseRoll, flip
    end
    if api.ManualOverride then
        local human = (finite(sx) and math.abs(sx) > 0.3) or (finite(sy) and math.abs(sy) > 0.3)
            or jp == true or jh == true or boost == true
        if human then manualUntil = os.clock() + 0.6 end
        if os.clock() < manualUntil then
            releaseControl()
            overriding = true
            return sx, sy, jp, jh, boost, roll, reverseRoll, flip
        end
    end
    overriding = false
    local ok, result = pcall(brain.decide, brain, world, State.mySlot, State)
    if not ok or type(result) ~= "table" then
        -- Hand this frame back to the player and recover; only give up when
        -- errors keep repeating.
        api.LastError = tostring(result)
        api.Errors = api.Errors + 1
        local now = os.clock()
        if now - errorWindow > 3 then errorWindow, errorCount = now, 0 end
        errorCount = errorCount + 1
        controlling = false
        pcall(brain.reset, brain)
        if errorCount >= 5 then
            warn("SideswipeBot stopped after repeated errors: " .. api.LastError)
            api.Stop()
        elseif errorCount == 1 then
            warn("SideswipeBot recovered from an error: " .. api.LastError)
        end
        return sx, sy, jp, jh, boost, roll, reverseRoll, flip
    end
    controlling = true
    stickX = finite(result.x) and math.max(-1, math.min(1, result.x)) or 0
    stickY = finite(result.y) and math.max(-1, math.min(1, result.y)) or 0
    return stickX, stickY, result.press == true, result.held == true, result.boost == true, false, false, false
end
automatedStick = function(...)
    if controlling and api.Enabled then return stickX, stickY end
    return originalStick(...)
end
Controls.sample, Controls.stick = automatedSample, automatedStick
environment.SideswipeBot = api

---------------------------------------------------------------- input
local function toggle()
    api.Enabled = not api.Enabled
    releaseControl()
end
local dragging, dragMoved, dragStart, panelStart = false, false, nil, nil
local function pointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end
connections[#connections + 1] = panel.InputBegan:Connect(function(input)
    if pointer(input) then
        dragging, dragMoved, dragStart, panelStart = true, false, input.Position, panel.Position
    end
end)
connections[#connections + 1] = UIS.InputChanged:Connect(function(input)
    if not dragging or not (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then return end
    local delta = input.Position - dragStart
    if math.abs(delta.X) + math.abs(delta.Y) > 6 then dragMoved = true end
    if dragMoved then
        panel.Position = UDim2.new(panelStart.X.Scale, panelStart.X.Offset + delta.X,
            panelStart.Y.Scale, panelStart.Y.Offset + delta.Y)
    end
end)
connections[#connections + 1] = UIS.InputEnded:Connect(function(input)
    if pointer(input) then dragging = false end
end)
connections[#connections + 1] = panel.Activated:Connect(function()
    if dragMoved then dragMoved = false; return end
    toggle()
end)
connections[#connections + 1] = UIS.WindowFocusReleased:Connect(function()
    api.Focused = false
    releaseControl()
end)
connections[#connections + 1] = UIS.WindowFocused:Connect(function() api.Focused = true end)
connections[#connections + 1] = UIS.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.F6 then toggle()
    elseif input.KeyCode == Enum.KeyCode.F7 then api.Stop()
    elseif input.KeyCode == Enum.KeyCode.F8 then cycleStyle() end
end)

---------------------------------------------------------------- status
local function seconds(t)
    if not finite(t) then return "--" end
    return string.format("%.2f", t)
end
local nextStatus = 0
connections[#connections + 1] = RunService.Heartbeat:Connect(function()
    if os.clock() < nextStatus then return end
    nextStatus = os.clock() + 0.2
    local style = brain.config.style
    local keys = "F6 toggle  F7 unload  F8 style"
    if not api.Enabled then
        title.Text = "SideswipeBot  OFF"
        body.Text = keys .. "\nstyle: " .. style
        stroke.Color = Color3.fromRGB(90, 90, 110)
    elseif overriding then
        title.Text = "SideswipeBot  MANUAL"
        body.Text = "You have control; the bot resumes when you let go.\nstyle: " .. style
        stroke.Color = Color3.fromRGB(230, 180, 80)
    elseif controlling then
        local fuel = math.floor(math.max(0, math.min(1, brain.fuelRatio or 0)) * 100 + 0.5)
        title.Text = "SideswipeBot  ON  |  " .. tostring(brain.role or "?")
        body.Text = tostring(brain.status) .. "  |  boost " .. fuel .. "%"
            .. "\nus " .. seconds(brain.ourArrival) .. "s  them " .. seconds(brain.enemyArrival)
            .. "s  |  " .. style .. "  |  " .. string.format("%.1f", brain.decisionMs or 0) .. " ms"
        stroke.Color = Color3.fromRGB(110, 220, 150)
    else
        title.Text = "SideswipeBot  ON  |  waiting"
        body.Text = "Waiting for an active Soccar/freeplay match; close menus.\n" .. keys
        stroke.Color = Color3.fromRGB(120, 100, 220)
    end
end)
print("SideswipeBot " .. VERSION .. " ready: F6 toggle, F7 unload, F8 style.")
