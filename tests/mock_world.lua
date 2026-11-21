-- Minimal stand-in for the game's SS2D World/Tuning modules.
-- It mirrors only the API surface SideswipeBot touches, with simple 2D
-- physics. It is NOT the real game's physics: it exists to exercise every
-- code path (crash/nil checks, budget handling) and to compare bot versions
-- against each other on equal footing.

local M = {}

local STUD_PER_M = 2
local UU = 10
local FIELD_HALF = 60      -- metres; goal lines at x = +/-60
local GOAL_DEPTH = 5
local GOAL_HEIGHT = 10
local CEILING = 34
local BALL_R = 1.5
local CAR_R = 1.2
local CAR_H = 0.6
local GRAVITY = -30

local Tuning = {
    UU_PER_STUD = UU,
    World = { gravity = GRAVITY },
    Car = { maxDriveSpeed = 18 * STUD_PER_M * UU, moveForceScaler = 40 },
    Settings = {
        maxBoostSpeed = 30 * STUD_PER_M * UU, boostForceScale = 35,
        dodgeShotRange = 20 * UU, jumpShotRange = 20 * UU,
        maxBoostFuel = 100, boostBurnRate = 33,
    },
}

local World = { STUD_PER_M = STUD_PER_M, Vehicle = {} }

local function clamp(x, a, b) return math.max(a, math.min(b, x)) end

function World.Vehicle.axes(c)
    local b = c.body
    return b.qc * c.fs, b.qs * c.fs, -b.qs * c.us, b.qc * c.us
end

local function newCar(slot)
    return {
        slot = slot, preset = "default", fs = 1, us = 1, boost = 100,
        grounded = true, partial = false, flipping = false, flipTime = 0,
        combined = 2, jumps = 2, dodges = 1, tBallReset = 0, collidingStatic = false,
        events = {}, jumpTime = -1,
        input = { x = 0, y = 0, press = false, held = false, boost = false },
        body = { x = 0, y = CAR_H, vx = 0, vy = 0, angle = 0, qc = 1, qs = 0, active = true },
    }
end

local function goals()
    local s = STUD_PER_M * UU
    return {
        { tx = -(FIELD_HALF + GOAL_DEPTH / 2) * s, tz = GOAL_HEIGHT / 2 * s,
          minX = -(FIELD_HALF + GOAL_DEPTH) * s, maxX = -FIELD_HALF * s, minZ = 0, maxZ = GOAL_HEIGHT * s },
        { tx = (FIELD_HALF + GOAL_DEPTH / 2) * s, tz = GOAL_HEIGHT / 2 * s,
          minX = FIELD_HALF * s, maxX = (FIELD_HALF + GOAL_DEPTH) * s, minZ = 0, maxZ = GOAL_HEIGHT * s },
    }
end

function M.kickoff(world, jitter)
    local ball = world.ball
    ball.x, ball.y, ball.vx, ball.vy = 0, BALL_R, 0, 0
    for i, c in ipairs(world.cars) do
        local team = i % 2 == 1 and 1 or 2
        local rank = math.floor((i - 1) / 2)
        local side = team == 1 and -1 or 1
        local b = c.body
        b.x = side * (22 + rank * 14) + (jitter or 0) * (i % 2 == 1 and 1 or -1)
        b.y, b.vx, b.vy, b.angle, b.qc, b.qs = CAR_H, 0, 0, 0, 1, 0
        c.fs = -side
        c.boost, c.grounded, c.flipping = 100, true, false
        c.combined, c.jumps, c.dodges = 2, 2, 1
    end
end

function World.new(mut, carCount)
    local world = {
        t = 0, mut = mut or {}, B = { gravityScale = 0.9 }, ballR = BALL_R * STUD_PER_M * UU,
        ball = { x = 0, y = BALL_R, vx = 0, vy = 0 },
        arena = { goals = goals() }, cars = {}, events = {}, score = { 0, 0 },
    }
    for i = 1, carCount or 2 do world.cars[i] = newCar(i) end
    M.kickoff(world)
    return world
end

function World.setCarPreset(world, i, preset)
    world.cars[i] = world.cars[i] or newCar(i)
    world.cars[i].preset = preset
end

local CAR_FIELDS = { "fs", "us", "boost", "grounded", "partial", "flipping", "flipTime", "combined",
    "jumps", "dodges", "tBallReset", "collidingStatic", "jumpTime" }
local BODY_FIELDS = { "x", "y", "vx", "vy", "angle", "qc", "qs", "active" }

function World.serialize(world)
    local data = { t = world.t, ball = { x = world.ball.x, y = world.ball.y, vx = world.ball.vx, vy = world.ball.vy },
        cars = {}, score = { world.score[1], world.score[2] } }
    for i, c in ipairs(world.cars) do
        local cd = { body = {}, input = {} }
        for _, k in ipairs(CAR_FIELDS) do cd[k] = c[k] end
        for _, k in ipairs(BODY_FIELDS) do cd.body[k] = c.body[k] end
        for k, v in pairs(c.input) do cd.input[k] = v end
        data.cars[i] = cd
    end
    return data
end

function World.deserialize(world, data)
    world.t = data.t
    for k, v in pairs(data.ball) do world.ball[k] = v end
    world.score = { data.score[1], data.score[2] }
    for i, cd in ipairs(data.cars) do
        local c = world.cars[i] or newCar(i)
        world.cars[i] = c
        for _, k in ipairs(CAR_FIELDS) do c[k] = cd[k] end
        for _, k in ipairs(BODY_FIELDS) do c.body[k] = cd.body[k] end
        for k, v in pairs(cd.input) do c.input[k] = v end
    end
end

function World.setInput(world, slot, x, y, press, held, boost)
    local c = world.cars[slot]
    if not c then return end
    local input = c.input
    input.x, input.y, input.held, input.boost = x or 0, y or 0, held == true, boost == true
    if press then input.press = true end
end

local function setAngle(b, a)
    b.angle, b.qc, b.qs = a, math.cos(a), math.sin(a)
end

local function stepCar(world, c, dt)
    local b, input = c.body, c.input
    local mut = world.mut
    if c.flipping then
        c.flipTime = c.flipTime - dt
        if c.flipTime <= 0 then c.flipping = false end
    end
    if input.press then
        input.press = false
        local mag = math.sqrt(input.x * input.x + input.y * input.y)
        if c.grounded and c.jumps > 0 then
            b.vy = 12 + math.max(0, input.y) * 2
            b.vx = b.vx + input.x * 3
            c.grounded, c.jumps, c.combined, c.jumpTime = false, c.jumps - 1, c.combined - 1, world.t
        elseif not c.grounded and mag > 0.3 and c.dodges > 0 and c.combined > 0 then
            b.vx = b.vx + input.x / mag * 14
            b.vy = math.max(b.vy, 0) * 0.4 + input.y / mag * 14
            c.dodges, c.combined, c.flipping, c.flipTime = c.dodges - 1, c.combined - 1, true, 0.35
            world.events[#world.events + 1] = { "dodge", c.slot }
        elseif not c.grounded and c.jumps > 0 and c.combined > 0 then
            b.vy = math.max(b.vy, 0) + 10
            c.jumps, c.combined = c.jumps - 1, c.combined - 1
        end
    end
    local fx, fy = b.qc * c.fs, b.qs * c.fs
    if c.grounded then
        if math.abs(input.x) > 0.05 then
            b.vx = b.vx + input.x * Tuning.Car.moveForceScaler * 0.65 * dt
            if math.abs(input.x) > 0.2 then c.fs = input.x > 0 and 1 or -1 end
        else
            b.vx = b.vx * (1 - 3 * dt)
        end
        local cap = Tuning.Car.maxDriveSpeed / UU / STUD_PER_M
        if not input.boost and math.abs(b.vx) > cap then b.vx = b.vx - (b.vx - cap * (b.vx > 0 and 1 or -1)) * 4 * dt end
        setAngle(b, 0)
    else
        local mag = math.sqrt(input.x * input.x + input.y * input.y)
        if mag > 0.2 then
            -- rotate the nose toward the stick
            local want = math.atan2(input.y, input.x)
            local cur = math.atan2(fy, fx)
            local diff = (want - cur + math.pi) % (2 * math.pi) - math.pi
            local turn = clamp(diff, -7 * dt, 7 * dt)
            local a = math.atan2(math.sin(b.angle + turn * c.fs), math.cos(b.angle + turn * c.fs))
            setAngle(b, a)
            b.vx = b.vx + input.x * 2 * dt
            if input.y < -0.5 then b.vy = b.vy - 12 * dt end
        end
        if input.held and world.t - c.jumpTime < 0.2 and b.vy > 0 then b.vy = b.vy + 15 * dt end
        b.vy = b.vy + GRAVITY * (mut.gravityScale or 1) * dt
    end
    fx, fy = b.qc * c.fs, b.qs * c.fs
    local unlimited = (mut.maxBoostScale or 1) < 0
    if input.boost and (c.boost > 0 or unlimited) then
        b.vx = b.vx + fx * Tuning.Settings.boostForceScale * dt
        b.vy = b.vy + fy * Tuning.Settings.boostForceScale * dt
        if not unlimited then c.boost = math.max(0, c.boost - Tuning.Settings.boostBurnRate * dt) end
    end
    local maxBoost = Tuning.Settings.maxBoostSpeed / UU / STUD_PER_M
    local speed = math.sqrt(b.vx * b.vx + b.vy * b.vy)
    if speed > maxBoost then b.vx, b.vy = b.vx / speed * maxBoost, b.vy / speed * maxBoost end
    b.x, b.y = b.x + b.vx * dt, b.y + b.vy * dt
    c.collidingStatic = false
    local wall = FIELD_HALF + GOAL_DEPTH - CAR_R
    if math.abs(b.x) > FIELD_HALF - CAR_R and b.y > GOAL_HEIGHT then wall = FIELD_HALF - CAR_R end
    if math.abs(b.x) > wall then
        b.x = wall * (b.x > 0 and 1 or -1); b.vx = 0; c.collidingStatic = true
    end
    if b.y > CEILING - CAR_H then b.y = CEILING - CAR_H; b.vy = math.min(0, b.vy); c.collidingStatic = true end
    if b.y <= CAR_H then
        b.y = CAR_H
        if b.vy < 0 then b.vy = 0 end
        if not c.grounded then
            c.grounded, c.flipping = true, false
            c.combined, c.jumps, c.dodges = 2, 2, 1
        end
    elseif b.y > CAR_H + 0.05 then
        c.grounded = false
    end
    if c.grounded or c.collidingStatic then
        c.boost = math.min(Tuning.Settings.maxBoostFuel, c.boost + 22 * dt * (mut.boostRegenScale or 1))
    end
end

local function stepBall(world, dt)
    local ball, mut = world.ball, world.mut
    ball.vy = ball.vy + GRAVITY * (mut.gravityScale or 1) * (world.B and world.B.gravityScale or 0.9) * (mut.ballGravityScale or 1) * dt
    ball.x, ball.y = ball.x + ball.vx * dt, ball.y + ball.vy * dt
    if ball.y < BALL_R then ball.y = BALL_R; if ball.vy < 0 then ball.vy = -ball.vy * 0.65 end; ball.vx = ball.vx * 0.995 end
    if ball.y > CEILING - BALL_R then ball.y = CEILING - BALL_R; if ball.vy > 0 then ball.vy = -ball.vy * 0.8 end end
    local inMouth = ball.y < GOAL_HEIGHT - BALL_R * 0.5
    local limit = inMouth and (FIELD_HALF + GOAL_DEPTH - BALL_R) or (FIELD_HALF - BALL_R)
    if math.abs(ball.x) > limit then
        ball.x = limit * (ball.x > 0 and 1 or -1)
        if ball.x * ball.vx > 0 then ball.vx = -ball.vx * 0.8 end
    end
    if math.abs(ball.x) > FIELD_HALF + BALL_R and ball.y < GOAL_HEIGHT then
        local scorer = ball.x > 0 and 1 or 2
        world.score[scorer] = world.score[scorer] + 1
        world.events[#world.events + 1] = { "goal", scorer }
        M.kickoff(world)
    end
end

local function collide(world, c, slot)
    local b, ball = c.body, world.ball
    local dx, dy = ball.x - b.x, ball.y - b.y
    local d = math.sqrt(dx * dx + dy * dy)
    local reach = CAR_R + BALL_R
    if d >= reach or d < 1e-6 then return end
    local nx, ny = dx / d, dy / d
    ball.x, ball.y = b.x + nx * reach, b.y + ny * reach
    local rel = (ball.vx - b.vx) * nx + (ball.vy - b.vy) * ny
    if rel < 0 then
        local kick = (c.flipping and 1.5 or 1.0)
        ball.vx = ball.vx - (1.6 * rel) * nx * kick + nx * 3
        ball.vy = ball.vy - (1.6 * rel) * ny * kick + ny * 3
    end
    world.events[#world.events + 1] = { "balltouch", slot }
    -- wheels-to-ball contact refreshes the dodge (a "ball reset")
    local ux, uy = -b.qs * c.us, b.qc * c.us
    if not c.grounded and nx * ux + ny * uy < -0.7 then
        c.tBallReset, c.dodges, c.combined = world.t, 1, math.max(c.combined, 1)
    end
end

function World.substep(world, dt)
    for _, c in ipairs(world.cars) do
        if c.body.active then stepCar(world, c, dt) end
    end
    stepBall(world, dt)
    for i, c in ipairs(world.cars) do
        if c.body.active then collide(world, c, i) end
    end
    world.t = world.t + dt
end

M.World, M.Tuning = World, Tuning
return M
