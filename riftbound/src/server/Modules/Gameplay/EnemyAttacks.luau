--[[
	Modules/Gameplay/EnemyAttacks (server)
	Telegraphed attack resolution shared by EnemyService and BossService. Every attack fires
	EnemyFX {Kind="Telegraph", Enemy, Pos, Radius, Duration, Shape, Extra} first, then after the
	windup resolves server-side and fires EnemyFX {Kind="Attack", ...}. All damage to players and
	decoys goes through CombatService:DealDamage(attackerModel, humanoid, amount, opts) so blocking,
	dodging, shields, i-frames and decoys work. `amount` is raw attack damage: CombatService applies the
	victim's Defense (attacker level from the model's Level attribute) and the attacker's Weakened.

	EnemyAttacks.Setup(registry)
	EnemyAttacks.Execute(ctx, attack, target) -> busySeconds
	  ctx = {
	    Model, Humanoid, Root,                attacker
	    Level: number,                        attacker level
	    IsBoss: boolean?,
	    Color: Color3?,                       projectile / telegraph tint
	    GetDamage: () -> number,              current base damage (before attack DamageMultiplier)
	    CanAct: () -> boolean,                alive and not stunned / frozen (checked when resolving)
	    Summon: (enemyId, position) -> (),    spawns one minion
	    PickTarget: () -> Model?,             a fresh target for multi-hit attacks (Blink Count > 1)
	    FxRadius: number?,                    players within this of the attack get EnemyFX (default 350)
	  }
	  target = Model (player character / decoy) or nil (then the attack is aimed straight ahead)
	  attack = AttackSpec / BossAttack (CONFIG_REFERENCE): Shapes Melee, Cone, Circle (AtTarget, Pull,
	           Lift, Slow, Root, Stun, Dot, Lifesteal, SelfDestruct), Projectile, Charge, Blink, Summon,
	           Barrage, Ring, Beam, Leap.
	EnemyAttacks.Hit(ctx, targetEntry, damage, attack, fromPosition, melee?) -> dealt
	EnemyAttacks.GroundBelow(position, up?) -> Vector3   ground point under a position (world raycast)
	EnemyAttacks.WindupFor(attack) -> seconds            windup raised to Balance.Enemy.TelegraphMinimum
	EnemyAttacks.Impulse(model, velocity, duration?)      replicated LinearVelocity push (lifts, pulses)
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Balance = require(Config:WaitForChild("Balance"))

local Targets = require(script.Parent:WaitForChild("Targets"))
local Projectiles = require(script.Parent:WaitForChild("Projectiles"))
local Feedback = require(script.Parent.Parent:WaitForChild("Progression"):WaitForChild("Feedback"))

local EnemyAttacks = {}

local registry = nil
local HIT_FILTER = { Players = true, Decoys = true }
local DEFAULT_FX_RADIUS = 350

local rayParams: RaycastParams? = nil
local rayParamsAt = 0

local function worldParams(): RaycastParams
	local t = os.clock()
	if not rayParams or t - rayParamsAt > 1 then
		rayParams = Targets.WorldRayParams()
		rayParamsAt = t
	end
	return rayParams :: RaycastParams
end

function EnemyAttacks.Setup(reg)
	registry = reg
end

function EnemyAttacks.WindupFor(attack): number
	return math.max(Balance.Enemy.TelegraphMinimum, tonumber(attack.Windup) or 0.5)
end

function EnemyAttacks.GroundBelow(position: Vector3, up: number?): Vector3
	local start = position + Vector3.new(0, up or 6, 0)
	local result = workspace:Raycast(start, Vector3.new(0, -120, 0), worldParams())
	if result then
		return result.Position
	end
	return Vector3.new(position.X, position.Y - 3, position.Z)
end

local function fxRadius(ctx): number
	return ctx.FxRadius or DEFAULT_FX_RADIUS
end

local function fireFX(ctx, payload)
	Net.FireNear(payload.Pos or ctx.Root.Position, fxRadius(ctx), "EnemyFX", payload)
end

local function telegraph(ctx, shape: string, pos: Vector3, radius: number, duration: number, extra)
	fireFX(ctx, {
		Kind = "Telegraph",
		Enemy = ctx.Model,
		Pos = pos,
		Radius = radius,
		Duration = duration,
		Shape = shape,
		Extra = extra,
	})
end

local function attackFX(ctx, shape: string, pos: Vector3, radius: number, extra)
	fireFX(ctx, {
		Kind = "Attack",
		Enemy = ctx.Model,
		Pos = pos,
		Radius = radius,
		Shape = shape,
		Extra = extra,
	})
end

local function alive(ctx): boolean
	return ctx.Model.Parent ~= nil and ctx.Humanoid.Health > 0 and ctx.Root.Parent ~= nil
end

local function canAct(ctx): boolean
	if not alive(ctx) then
		return false
	end
	if ctx.CanAct then
		return ctx.CanAct()
	end
	return true
end

local function groundOffset(ctx): number
	return ctx.Root.Size.Y / 2 + ctx.Humanoid.HipHeight
end

local function feet(ctx): Vector3
	local p = ctx.Root.Position
	return Vector3.new(p.X, p.Y - groundOffset(ctx), p.Z)
end

local function targetPosition(ctx, target: Model?): Vector3
	local root = Targets.RootOf(target)
	if root then
		return root.Position
	end
	return ctx.Root.Position + ctx.Root.CFrame.LookVector * 10
end

local function face(ctx, pos: Vector3)
	local root = ctx.Root
	local here = root.Position
	local flat = Vector3.new(pos.X, here.Y, pos.Z)
	if (flat - here).Magnitude > 0.1 and not root.Anchored then
		root.CFrame = CFrame.lookAt(here, flat)
	end
end

local function rotateFlat(dir: Vector3, degrees: number): Vector3
	return CFrame.fromAxisAngle(Vector3.yAxis, math.rad(degrees)):VectorToWorldSpace(dir)
end

local function knock(model: Model, dir: Vector3, force: number)
	if force <= 0 or dir.Magnitude < 1e-3 then
		return
	end
	local C = registry and registry.CombatService
	if C and C.Knockback then
		pcall(C.Knockback, C, model, dir.Unit, force)
		return
	end
	local root = Targets.RootOf(model)
	if root then
		root.AssemblyLinearVelocity += dir.Unit * force
	end
end

-- Short replicated velocity push (works on client-owned characters: the constraint replicates).
function EnemyAttacks.Impulse(model: Model, velocity: Vector3, duration: number?)
	local root = Targets.RootOf(model)
	if not root or root.Anchored then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "RiftImpulse"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "RiftImpulse"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = math.max(20000, root.AssemblyMass * 4000)
	lv.VectorVelocity = velocity
	lv.Parent = att
	Debris:AddItem(att, duration or 0.15)
	local hum = Targets.HumanoidOf(model)
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	end
end

local function dotKind(attack): string
	local id = string.lower(tostring(attack.Id or attack.Name or ""))
	if string.find(id, "spore") or string.find(id, "bile") or string.find(id, "acid") or string.find(id, "blight") then
		return "Poison"
	end
	return "Burn"
end

-- Deals one hit of `damage` to a Targets entry. Returns damage dealt.
function EnemyAttacks.Hit(ctx, entry, damage: number, attack, fromPos: Vector3, melee: boolean?): number
	local C = registry and registry.CombatService
	if not C or not entry or not entry.Humanoid or entry.Humanoid.Health <= 0 or not entry.Root then
		return 0
	end
	if damage <= 0 then
		return 0
	end
	local amount = damage
	local dir = Targets.FlatDir(fromPos, entry.Root.Position)
	local ok, dealt = pcall(C.DealDamage, C, ctx.Model, entry.Humanoid, amount, {
		Kind = "Physical",
		Knockback = attack.Knockback,
		KnockbackDir = dir,
		Stun = attack.Stun,
		Melee = melee == true,
		Position = entry.Root.Position,
	})
	if not ok then
		warn("[EnemyAttacks] DealDamage failed: " .. tostring(dealt))
		return 0
	end
	local got = tonumber(dealt) or 0
	if got > 0 then
		if C.ApplyStatus then
			if type(attack.Dot) == "table" then
				local per = math.max(1, damage * (tonumber(attack.Dot.DamagePercent) or 0.1))
				pcall(C.ApplyStatus, C, entry.Model, dotKind(attack), { DamagePerTick = per, Duration = tonumber(attack.Dot.Duration) or 3 })
			end
			if tonumber(attack.Root) then
				pcall(C.ApplyStatus, C, entry.Model, "Root", { Duration = attack.Root })
			end
			if tonumber(attack.Slow) then
				pcall(C.ApplyStatus, C, entry.Model, "Slow", { Amount = attack.Slow, Duration = tonumber(attack.SlowDuration) or 2.5 })
			end
		end
		if tonumber(attack.Lifesteal) and alive(ctx) then
			local hum = ctx.Humanoid
			hum.Health = math.min(hum.MaxHealth, hum.Health + got * attack.Lifesteal)
		end
	end
	return got
end

local function hitAll(ctx, list, damage: number, attack, fromPos: Vector3, melee: boolean?)
	for _, e in ipairs(list) do
		EnemyAttacks.Hit(ctx, e, damage, attack, fromPos, melee)
	end
end

local function damageOf(ctx, attack): number
	local base = 10
	if ctx.GetDamage then
		base = ctx.GetDamage()
	end
	return base * (tonumber(attack.DamageMultiplier) or 1)
end

------------------------------------------------------------------------------------------
-- Shapes
------------------------------------------------------------------------------------------

local function doArc(ctx, attack, target: Model?, windup: number): number
	local shape = attack.Shape
	local range = tonumber(attack.Range) or 7
	local angle = tonumber(attack.Angle) or 90
	local tpos = targetPosition(ctx, target)
	face(ctx, tpos)
	local origin = ctx.Root.Position
	local dir = Targets.FlatDir(origin, tpos)
	telegraph(ctx, shape, feet(ctx), range, windup, { Angle = angle, Dir = dir, Range = range })
	task.delay(windup, function()
		if not canAct(ctx) then
			return
		end
		local here = ctx.Root.Position
		local cf = CFrame.lookAt(here, here + dir)
		local hits = Targets.InCone(cf, range, angle, HIT_FILTER, 10)
		attackFX(ctx, shape, feet(ctx), range, { Angle = angle, Dir = dir, Range = range })
		Feedback.PlaySound(if ctx.IsBoss then "HeavySwing" else "EnemyAttack", ctx.Root)
		hitAll(ctx, hits, damageOf(ctx, attack), attack, here, shape == "Melee")
	end)
	return windup + 0.35
end

local function resolveCircle(ctx, attack, center: Vector3, radius: number)
	local hits = Targets.InRadius(center, radius, HIT_FILTER)
	attackFX(ctx, "Circle", center, radius, { Lift = attack.Lift, Pull = attack.Pull })
	Feedback.PlaySound(if radius >= 12 then "Slam" else "EnemyAttack", center)
	local dmg = damageOf(ctx, attack)
	for _, e in ipairs(hits) do
		local dy = math.abs(e.Root.Position.Y - center.Y)
		if dy <= math.max(8, radius * 0.6) then
			EnemyAttacks.Hit(ctx, e, dmg, attack, center, false)
			if tonumber(attack.Lift) and attack.Lift > 0 and e.Humanoid.Health > 0 then
				EnemyAttacks.Impulse(e.Model, Vector3.new(0, math.min(120, attack.Lift * 2), 0), 0.2)
			end
		end
	end
end

local function doCircle(ctx, attack, target: Model?, windup: number): number
	local radius = tonumber(attack.Radius) or 8
	local center
	if attack.AtTarget and target then
		center = EnemyAttacks.GroundBelow(targetPosition(ctx, target), 4)
	else
		center = feet(ctx)
	end
	if target then
		face(ctx, targetPosition(ctx, target))
	end
	telegraph(ctx, "Circle", center, radius, windup, { AtTarget = attack.AtTarget == true, Pull = attack.Pull, Lift = attack.Lift, Slow = attack.Slow })
	local pull = tonumber(attack.Pull)
	if pull and pull > 0 then
		task.spawn(function()
			local t = 0
			while t < windup and alive(ctx) do
				for _, e in ipairs(Targets.InRadius(center, radius * 1.8, HIT_FILTER)) do
					local d = center - e.Root.Position
					local flat = Vector3.new(d.X, 0, d.Z)
					if flat.Magnitude > 2 then
						knock(e.Model, flat, pull)
					end
				end
				task.wait(0.35)
				t += 0.35
			end
		end)
	end
	task.delay(windup, function()
		if not canAct(ctx) then
			return
		end
		local c = center
		if not attack.AtTarget then
			c = feet(ctx)
		end
		resolveCircle(ctx, attack, c, radius)
		if attack.SelfDestruct and alive(ctx) then
			ctx.Humanoid.Health = 0
		end
	end)
	return windup + 0.3
end

local function doProjectile(ctx, attack, target: Model?, windup: number): number
	local count = math.max(1, math.floor(tonumber(attack.Count) or 1))
	local spread = tonumber(attack.Spread) or 0
	local speed = tonumber(attack.Speed) or 60
	local radius = tonumber(attack.Radius) or 1
	local range = tonumber(attack.Range) or 40
	local tpos = targetPosition(ctx, target)
	face(ctx, tpos)
	local dir0 = Targets.FlatDir(ctx.Root.Position, tpos)
	telegraph(ctx, "Projectile", ctx.Root.Position, range, windup, { Dir = dir0, Count = count, Spread = spread })
	task.delay(windup, function()
		if not canAct(ctx) then
			return
		end
		local root = ctx.Root
		local aimAt = if target and Targets.IsAlive(target) then targetPosition(ctx, target) else root.Position + dir0 * range
		local origin = root.Position + Vector3.new(0, root.Size.Y * 0.25, 0) + Targets.FlatDir(root.Position, aimAt) * (root.Size.Z * 0.5 + 1)
		local aim = aimAt - origin
		if aim.Magnitude < 0.1 then
			aim = dir0
		end
		aim = aim.Unit
		local dmg = damageOf(ctx, attack)
		attackFX(ctx, "Projectile", origin, radius, { Dir = aim, Count = count })
		Feedback.PlaySound(if ctx.IsBoss then "ChargeShot" else "PulseShot", root)
		for i = 1, count do
			local offset = 0
			if count > 1 then
				offset = -spread / 2 + spread * (i - 1) / (count - 1)
			end
			local d = rotateFlat(aim, offset)
			Projectiles.Fire({
				Owner = ctx.Model,
				Team = "Enemy",
				Origin = origin,
				Direction = d,
				Speed = speed,
				Gravity = 0,
				Radius = radius,
				Lifetime = range / speed + 0.25,
				Pierce = 0,
				Homing = tonumber(attack.Homing) or 0,
				HomingTarget = target,
				Explode = 0,
				Color = ctx.Color,
				Size = math.clamp(radius * 0.8, 0.4, 3),
				Extra = { Kind = "Enemy" },
				OnHit = function(hitTarget, position)
					if hitTarget and (hitTarget.Kind == "Player" or hitTarget.Kind == "Decoy") then
						EnemyAttacks.Hit(ctx, hitTarget, dmg, attack, position, false)
					end
				end,
			})
		end
	end)
	return windup + 0.3
end

local function clipPath(from: Vector3, dir: Vector3, dist: number, exclude: Model): number
	local params = worldParams()
	local result = workspace:Raycast(from, dir * dist, params)
	if result and result.Instance and not result.Instance:IsDescendantOf(exclude) then
		return math.max(0, (result.Position - from).Magnitude - 3)
	end
	return dist
end

local function doCharge(ctx, attack, target: Model?, windup: number): number
	local range = tonumber(attack.Range) or 20
	local radius = tonumber(attack.Radius) or 3
	local tpos = targetPosition(ctx, target)
	face(ctx, tpos)
	local start = ctx.Root.Position
	local dir = Targets.FlatDir(start, tpos)
	local want = math.min(range, (Vector3.new(tpos.X, start.Y, tpos.Z) - start).Magnitude + 6)
	local dist = clipPath(start, dir, want, ctx.Model)
	local duration = math.clamp(dist / 75, 0.2, 0.7)
	telegraph(ctx, "Charge", feet(ctx), radius, windup, { Dir = dir, Length = dist, Width = radius * 2 })
	task.delay(windup, function()
		if not canAct(ctx) then
			return
		end
		local hum = ctx.Humanoid
		local root = ctx.Root
		local from = root.Position
		local goal = from + dir * dist
		local speed = dist / duration
		attackFX(ctx, "Charge", feet(ctx), radius, { Dir = dir, Length = dist, Width = radius * 2, Duration = duration })
		Feedback.PlaySound("Whoosh", root)
		hum.WalkSpeed = speed
		hum:MoveTo(goal)
		local hit = {}
		local dmg = damageOf(ctx, attack)
		local t = 0
		while t < duration and alive(ctx) do
			if not root.Anchored then
				root.AssemblyLinearVelocity = Vector3.new(dir.X * speed, root.AssemblyLinearVelocity.Y, dir.Z * speed)
			end
			for _, e in ipairs(Targets.InRadius(root.Position, radius, HIT_FILTER)) do
				if not hit[e.Model] then
					hit[e.Model] = true
					EnemyAttacks.Hit(ctx, e, dmg, attack, root.Position - dir * 2, true)
				end
			end
			t += task.wait(0.05)
		end
		if alive(ctx) and not root.Anchored then
			root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
			hum:MoveTo(root.Position)
		end
	end)
	return windup + duration + 0.35
end

local function blinkDestination(ctx, target: Model?): Vector3
	local troot = Targets.RootOf(target)
	if not troot then
		return feet(ctx) + ctx.Root.CFrame.LookVector * 10
	end
	local look = troot.CFrame.LookVector
	local back = Vector3.new(look.X, 0, look.Z)
	if back.Magnitude < 1e-3 then
		back = Vector3.new(0, 0, 1)
	end
	local p = troot.Position - back.Unit * 5
	return EnemyAttacks.GroundBelow(p, 4)
end

local function doBlink(ctx, attack, target: Model?, windup: number): number
	local count = math.max(1, math.floor(tonumber(attack.Count) or 1))
	local interval = tonumber(attack.Interval) or 0.6
	local radius = tonumber(attack.Radius) or 8
	local step = windup + interval
	for i = 1, count do
		task.delay((i - 1) * step, function()
			if not canAct(ctx) then
				return
			end
			local tgt = target
			if i > 1 and ctx.PickTarget then
				tgt = ctx.PickTarget() or target
			end
			if not tgt or not Targets.IsAlive(tgt) then
				return
			end
			local dest = blinkDestination(ctx, tgt)
			telegraph(ctx, "Blink", dest, radius, windup, { Index = i, Count = count })
			task.wait(windup)
			if not canAct(ctx) then
				return
			end
			local tpos = targetPosition(ctx, tgt)
			fireFX(ctx, { Kind = "Spawn", Enemy = ctx.Model, Pos = feet(ctx), Radius = 3, Shape = "BlinkOut" })
			ctx.Model:PivotTo(CFrame.lookAt(dest + Vector3.new(0, groundOffset(ctx), 0), Vector3.new(tpos.X, dest.Y + groundOffset(ctx), tpos.Z)))
			Feedback.PlaySound("Glitch", ctx.Root)
			resolveCircle(ctx, attack, dest, radius)
		end)
	end
	return windup + (count - 1) * step + 0.4
end

local function summonList(attack): { any }
	local s = attack.Summon
	if type(s) ~= "table" then
		return {}
	end
	if s.EnemyId then
		return { s }
	end
	return s
end

local function doSummon(ctx, attack, _target: Model?, windup: number): number
	local center = feet(ctx)
	telegraph(ctx, "Summon", center, 8, windup, nil)
	task.delay(windup, function()
		if not canAct(ctx) or not ctx.Summon then
			return
		end
		attackFX(ctx, "Summon", center, 8, nil)
		Feedback.PlaySound("Portal", ctx.Root)
		local base = feet(ctx)
		for _, entry in ipairs(summonList(attack)) do
			for _ = 1, math.max(1, math.floor(tonumber(entry.Count) or 1)) do
				local p = Util.RandomPointInCircle(base, 5, 12 + ctx.Root.Size.X)
				ctx.Summon(entry.EnemyId, EnemyAttacks.GroundBelow(p, 6))
			end
		end
	end)
	return windup + 0.5
end

local function doBarrage(ctx, attack, target: Model?, windup: number): number
	local count = math.max(1, math.floor(tonumber(attack.Count) or 6))
	local interval = tonumber(attack.Interval) or 0.25
	local radius = tonumber(attack.Radius) or 8
	local range = tonumber(attack.Range) or 50
	if target then
		face(ctx, targetPosition(ctx, target))
	end
	local origin = feet(ctx)
	for i = 1, count do
		task.delay((i - 1) * interval, function()
			if not alive(ctx) then
				return
			end
			local pos
			if attack.AtTarget then
				local list = Targets.InRadius(ctx.Root.Position, range, HIT_FILTER)
				if #list > 0 then
					local e = list[(i - 1) % #list + 1]
					pos = e.Root.Position
				end
			end
			if not pos then
				pos = Util.RandomPointInCircle(origin, 0, range)
			end
			local ground = EnemyAttacks.GroundBelow(pos, 8)
			telegraph(ctx, "Circle", ground, radius, windup, { Barrage = true })
			task.wait(windup)
			if not alive(ctx) then
				return
			end
			resolveCircle(ctx, attack, ground, radius)
		end)
	end
	return windup + 0.6
end

local function grounded(e): boolean
	local hum = e.Humanoid
	return hum.FloorMaterial ~= Enum.Material.Air
end

local function doRing(ctx, attack, _target: Model?, windup: number): number
	local maxR = tonumber(attack.Radius) or 40
	local width = tonumber(attack.Width) or 6
	local count = math.max(1, math.floor(tonumber(attack.Count) or 1))
	local interval = tonumber(attack.Interval) or 1
	local speed = math.max(5, tonumber(attack.Speed) or 30)
	local center = feet(ctx)
	telegraph(ctx, "Ring", center, maxR, windup, { Width = width, Count = count, Interval = interval, Speed = speed })
	task.delay(windup, function()
		if not canAct(ctx) then
			return
		end
		local dmg = damageOf(ctx, attack)
		local c = feet(ctx)
		Feedback.PlaySound("Slam", ctx.Root)
		for r = 1, count do
			task.delay((r - 1) * interval, function()
				if not alive(ctx) then
					return
				end
				attackFX(ctx, "Ring", c, maxR, { Width = width, Speed = speed })
				local hit = {}
				local t = 0
				while alive(ctx) do
					local cur = speed * t
					if cur - width / 2 > maxR then
						break
					end
					for _, e in ipairs(Targets.InRadius(c, cur + width, HIT_FILTER)) do
						if not hit[e.Model] then
							local p = e.Root.Position
							local d = Vector3.new(p.X - c.X, 0, p.Z - c.Z).Magnitude
							if math.abs(d - cur) <= width / 2 + 1 and math.abs(p.Y - c.Y) < 12 and grounded(e) then
								hit[e.Model] = true
								EnemyAttacks.Hit(ctx, e, dmg, attack, c, false)
							end
						end
					end
					t += task.wait(0.1)
				end
			end)
		end
	end)
	return windup + 0.8
end

local function doBeam(ctx, attack, target: Model?, windup: number): number
	local range = tonumber(attack.Range) or 60
	local width = tonumber(attack.Width) or 5
	local duration = tonumber(attack.Duration) or 3
	local sweep = tonumber(attack.SweepAngle) or 90
	local tick = math.max(0.1, tonumber(attack.TickRate) or 0.25)
	local count = math.max(1, math.floor(tonumber(attack.Count) or 1))
	local tpos = targetPosition(ctx, target)
	face(ctx, tpos)
	local dir0 = Targets.FlatDir(ctx.Root.Position, tpos)
	local extra = { Dir = dir0, Range = range, Width = width, SweepAngle = sweep, Duration = duration, Count = count, TickRate = tick }
	telegraph(ctx, "Beam", feet(ctx), range, windup, extra)
	task.delay(windup, function()
		if not canAct(ctx) then
			return
		end
		attackFX(ctx, "Beam", feet(ctx), range, extra)
		Feedback.PlaySound("ChargeShot", ctx.Root)
		local dmg = damageOf(ctx, attack)
		local steps = math.max(1, math.floor(duration / tick))
		for k = 0, steps do
			if not alive(ctx) then
				return
			end
			local origin = feet(ctx) + Vector3.new(0, 3, 0)
			local base = -sweep / 2 + sweep * k / steps
			local hitThisTick = {}
			for b = 0, count - 1 do
				local d = rotateFlat(dir0, base + b * 360 / count)
				local len = clipPath(origin, d, range, ctx.Model)
				for _, e in ipairs(Targets.InCapsule(origin, origin + d * len, width / 2, HIT_FILTER)) do
					if not hitThisTick[e.Model] then
						hitThisTick[e.Model] = true
						EnemyAttacks.Hit(ctx, e, dmg, attack, origin, false)
					end
				end
			end
			task.wait(tick)
		end
	end)
	return windup + duration + 0.4
end

local function doLeap(ctx, attack, target: Model?, windup: number): number
	local range = tonumber(attack.Range) or 40
	local radius = tonumber(attack.Radius) or 12
	local start = feet(ctx)
	local tpos = targetPosition(ctx, target)
	local flat = Vector3.new(tpos.X - start.X, 0, tpos.Z - start.Z)
	if flat.Magnitude > range then
		flat = flat.Unit * range
	end
	local dest = EnemyAttacks.GroundBelow(start + flat + Vector3.new(0, tpos.Y - start.Y, 0), 8)
	face(ctx, dest)
	telegraph(ctx, "Leap", dest, radius, windup, { From = start })
	task.delay(windup * 0.4, function()
		if not canAct(ctx) then
			return
		end
		local root = ctx.Root
		local off = groundOffset(ctx)
		local look = Targets.FlatDir(start, dest)
		local height = 18 + flat.Magnitude * 0.35
		local airTime = windup * 0.6
		root.Anchored = true
		Feedback.PlaySound("Jump", root)
		local steps = 12
		for s = 1, steps do
			if not alive(ctx) then
				break
			end
			local a = s / steps
			local p = start:Lerp(dest, a) + Vector3.new(0, off + math.sin(a * math.pi) * height, 0)
			ctx.Model:PivotTo(CFrame.lookAt(p, p + look))
			task.wait(airTime / steps)
		end
		if alive(ctx) then
			ctx.Model:PivotTo(CFrame.lookAt(dest + Vector3.new(0, off, 0), dest + Vector3.new(0, off, 0) + look))
			root.Anchored = false
			resolveCircle(ctx, attack, dest, radius)
		elseif root.Parent then
			root.Anchored = false
		end
	end)
	return windup + 0.6
end

local HANDLERS = {
	Melee = doArc,
	Cone = doArc,
	Circle = doCircle,
	Projectile = doProjectile,
	Charge = doCharge,
	Blink = doBlink,
	Summon = doSummon,
	Barrage = doBarrage,
	Ring = doRing,
	Beam = doBeam,
	Leap = doLeap,
}

function EnemyAttacks.Execute(ctx, attack, target: Model?): number
	if type(attack) ~= "table" or not alive(ctx) then
		return 0.5
	end
	local handler = HANDLERS[attack.Shape]
	if not handler then
		return 0.5
	end
	local windup = EnemyAttacks.WindupFor(attack)
	if windup >= 0.9 then
		Feedback.PlaySound("Telegraph", ctx.Root, if ctx.IsBoss then 1 else 0.6)
	end
	local ok, busy = pcall(handler, ctx, attack, target, windup)
	if not ok then
		warn("[EnemyAttacks] " .. tostring(attack.Shape) .. " failed: " .. tostring(busy))
		return windup
	end
	return busy
end

return EnemyAttacks
