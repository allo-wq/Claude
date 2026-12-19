--[[
	EnemyFXController (client, Priority 30)
	Everything visual about enemies and bosses (CLIENT_API "EnemyFXController").

	For every model tagged "Enemy" (CollectionService; StreamingEnabled-safe: parts are waited for
	with timeouts and models that stream out are cleaned up):
	  * nameplate BillboardGui (DisplayName, Level, health bar with trailing damage bar, elite gold
	    styling, boss styling with Title / phase / enrage pulse, status icons);
	  * code-driven idle / walk / windup / attack animation of the Motor6Ds named after rig groups
	    (Torso, Head, LeftArm, RightArm, LeftLeg, RightLeg, Tail, Wings, Core) from HRP velocity and the
	    `State` attribute, only for enemies near the camera;
	  * status visuals from attributes Stunned, Rooted, Frozen, Slow, Weakened (+ Burning, Poisoned,
	    Rended from Modules/Gameplay/Status).

	Remotes listened to:
	  EnemyFX  {Kind = "Telegraph"|"Attack"|"Spawn"|"Death", Enemy, Pos, Radius, Duration, Shape, Extra}
	           Telegraph shapes: Circle (Barrage), Cone, Melee, Charge, Projectile, Ring, Beam, Leap,
	           Blink, Summon — ground decals built from neon parts, Balance.Boss.TelegraphColor, filling
	           over Duration. Attack / Spawn (portal, "BlinkOut", "Boss") / Death (dissolve; Radius 0 =
	           despawn poof).
	  BossState → ClientState.ActiveBoss hand-off (sets it and fires ClientState.Changed("ActiveBoss")
	           only when ClientState has not already stored an equal payload).
	Fires nothing. Public methods: none beyond the framework (Init / Start).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Balance = require(Config:WaitForChild("Balance"))

local LocalPlayer = Players.LocalPlayer

local EnemyFXController = {
	Name = "EnemyFXController",
	Priority = 30,
}

local GROUPS = { "Torso", "Head", "LeftArm", "RightArm", "LeftLeg", "RightLeg", "Tail", "Wings", "Core" }
local GROUP_SET = {}
for _, g in ipairs(GROUPS) do
	GROUP_SET[g] = true
end

local ANIM_RANGE = 140
local NEAR_REFRESH = 0.5
local NAMEPLATE_RANGE = 110
local BOSS_NAMEPLATE_RANGE = 260
local PART_POOL_CAP = 160
local TELEGRAPH_Y = 0.08
local MAX_STATUS_HIGHLIGHTS = 14

local TELEGRAPH_COLOR = Balance.Boss.TelegraphColor
local WHITE = Color3.new(1, 1, 1)
local GOLD = Theme.Colors.Warning

local STATUS_STYLE = {
	{ Attr = "Stunned", Text = "STUN", Color = Color3.fromRGB(250, 204, 21) },
	{ Attr = "Frozen", Text = "FROZEN", Color = Color3.fromRGB(165, 243, 252) },
	{ Attr = "Rooted", Text = "ROOT", Color = Color3.fromRGB(132, 204, 22) },
	{ Attr = "Slow", Text = "SLOW", Color = Color3.fromRGB(96, 165, 250) },
	{ Attr = "Weakened", Text = "WEAK", Color = Color3.fromRGB(192, 132, 252) },
	{ Attr = "Burning", Text = "BURN", Color = Color3.fromRGB(251, 146, 60) },
	{ Attr = "Poisoned", Text = "POISON", Color = Color3.fromRGB(74, 222, 128) },
	{ Attr = "Rended", Text = "REND", Color = Color3.fromRGB(244, 63, 94) },
}

local tracked: { [Model]: any } = {}
local nearList = {} :: { any }
local nearRefreshAt = 0
local partPool: { [string]: { BasePart } } = {}
local fxFolder: Folder? = nil
local plateFolder: Folder? = nil
local statusHighlights = 0

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

local function getFxFolder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local existing = workspace:FindFirstChild("RiftClientFX")
	if existing and existing:IsA("Folder") then
		fxFolder = existing
	else
		local f = Instance.new("Folder")
		f.Name = "RiftClientFX"
		f.Parent = workspace
		fxFolder = f
	end
	return fxFolder :: Folder
end

local function acquire(shape: string, color: Color3, transparency: number, material: Enum.Material?): BasePart
	local list = partPool[shape]
	local p = list and table.remove(list)
	if not p then
		local part = Instance.new("Part")
		part.Shape = if shape == "Cylinder" then Enum.PartType.Cylinder elseif shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Locked = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		p = part
	end
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Transparency = transparency
	p.Parent = getFxFolder()
	return p
end

local function release(p: BasePart)
	p.Parent = nil
	local key = (p :: Part).Shape.Name
	local list = partPool[key]
	if not list then
		list = {}
		partPool[key] = list
	end
	if #list < PART_POOL_CAP then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

local function releaseAll(parts: { BasePart }, delay: number?)
	local function go()
		for _, p in ipairs(parts) do
			if p.Parent then
				release(p)
			end
		end
	end
	if delay and delay > 0 then
		task.delay(delay, go)
	else
		go()
	end
end

local function tween(inst: Instance, t: number, props, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function flat(v: any, fallback: Vector3): Vector3
	if typeof(v) ~= "Vector3" then
		return fallback
	end
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then
		return fallback
	end
	return f.Unit
end

local function rotateFlat(dir: Vector3, degrees: number): Vector3
	return CFrame.fromAxisAngle(Vector3.yAxis, math.rad(degrees)):VectorToWorldSpace(dir)
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.IgnoreWater = true

local function groundAt(pos: Vector3): Vector3
	local list = { getFxFolder() }
	local enemyFolder = workspace:FindFirstChild("Enemies")
	if enemyFolder then
		table.insert(list, enemyFolder)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(list, pl.Character)
		end
	end
	groundParams.FilterDescendantsInstances = list
	local hit = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -40, 0), groundParams)
	if hit then
		return hit.Position
	end
	return pos - Vector3.new(0, 3, 0)
end

local function flatCF(center: Vector3): CFrame
	return CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
end

function EnemyFXController:_effects()
	return self.Registry and self.Registry.EffectsController
end

function EnemyFXController:_sound(name: string, at: any)
	local fx = self:_effects()
	if fx and fx.PlaySound then
		fx:PlaySound(name, at)
	end
end

------------------------------------------------------------------------------------------
-- Telegraph builders (return parts; fill animated with TweenService)
------------------------------------------------------------------------------------------

local function disc(parts, center: Vector3, radius: number, color: Color3, transparency: number, y: number?): BasePart
	local p = acquire("Cylinder", color, transparency)
	p.Size = Vector3.new(0.1, radius * 2, radius * 2)
	p.CFrame = flatCF(center + Vector3.new(0, y or TELEGRAPH_Y, 0))
	table.insert(parts, p)
	return p
end

local function border(parts, center: Vector3, radius: number, color: Color3, transparency: number, segments: number?)
	local n = segments or math.clamp(math.floor(radius * 1.2), 12, 28)
	local seg = 2 * radius * math.sin(math.pi / n) * 1.05
	for i = 1, n do
		local a = (i - 0.5) / n * math.pi * 2
		local p = acquire("Block", color, transparency)
		p.Size = Vector3.new(seg, 0.14, 0.35)
		local pos = center + Vector3.new(math.cos(a) * radius, TELEGRAPH_Y + 0.03, math.sin(a) * radius)
		p.CFrame = CFrame.lookAt(pos, center + Vector3.new(0, TELEGRAPH_Y + 0.03, 0))
		table.insert(parts, p)
	end
end

local function spokes(parts, center: Vector3, dir: Vector3, range: number, angle: number, color: Color3, transparency: number, length: number?): { BasePart }
	local list = {}
	local n = math.max(1, math.ceil(angle / 12))
	local step = angle / n
	local width = 2 * range * math.sin(math.rad(step) / 2) * 1.04
	local len = length or range
	for i = 1, n do
		local d = rotateFlat(dir, -angle / 2 + (i - 0.5) * step)
		local p = acquire("Block", color, transparency)
		p.Size = Vector3.new(math.max(0.2, width * len / range), 0.1, len)
		p.CFrame = CFrame.lookAt(center + d * len / 2 + Vector3.new(0, TELEGRAPH_Y, 0), center + d * range + Vector3.new(0, TELEGRAPH_Y, 0))
		table.insert(parts, p)
		table.insert(list, p)
	end
	return list
end

local function rect(parts, from: Vector3, dir: Vector3, length: number, width: number, color: Color3, transparency: number, y: number?): BasePart
	local p = acquire("Block", color, transparency)
	local h = y or TELEGRAPH_Y
	p.Size = Vector3.new(width, 0.1, length)
	p.CFrame = CFrame.lookAt(from + dir * length / 2 + Vector3.new(0, h, 0), from + dir * length + Vector3.new(0, h, 0))
	table.insert(parts, p)
	return p
end

-- Grows a list of spokes from length 0 to range over t.
local function growSpokes(list: { BasePart }, center: Vector3, dir: Vector3, range: number, angle: number, t: number)
	local n = #list
	local step = angle / n
	local width = 2 * range * math.sin(math.rad(step) / 2) * 1.04
	for i, p in ipairs(list) do
		local d = rotateFlat(dir, -angle / 2 + (i - 0.5) * step)
		local y = Vector3.new(0, TELEGRAPH_Y + 0.02, 0)
		p.Size = Vector3.new(0.2, 0.12, 0.2)
		p.CFrame = CFrame.lookAt(center + d * 0.1 + y, center + d * range + y)
		tween(p, t, {
			Size = Vector3.new(width, 0.12, range),
			CFrame = CFrame.lookAt(center + d * range / 2 + y, center + d * range + y),
		}, Enum.EasingStyle.Linear)
	end
end

local function growRect(p: BasePart, from: Vector3, dir: Vector3, length: number, width: number, t: number)
	local y = Vector3.new(0, TELEGRAPH_Y + 0.02, 0)
	p.Size = Vector3.new(width, 0.12, 0.2)
	p.CFrame = CFrame.lookAt(from + dir * 0.1 + y, from + dir * length + y)
	tween(p, t, { Size = Vector3.new(width, 0.12, length), CFrame = CFrame.lookAt(from + dir * length / 2 + y, from + dir * length + y) }, Enum.EasingStyle.Linear)
end

local function growDisc(p: BasePart, radius: number, t: number)
	local cf = p.CFrame
	p.Size = Vector3.new(0.12, 0.3, 0.3)
	p.CFrame = cf + Vector3.new(0, 0.02, 0)
	tween(p, t, { Size = Vector3.new(0.12, radius * 2, radius * 2) }, Enum.EasingStyle.Linear)
end

function EnemyFXController:_telegraph(data)
	local pos: Vector3 = data.Pos
	local radius = math.clamp(tonumber(data.Radius) or 6, 0.5, 300)
	local duration = math.clamp(tonumber(data.Duration) or 0.6, 0.05, 10)
	local shape = if type(data.Shape) == "string" then data.Shape else "Circle"
	local extra = if type(data.Extra) == "table" then data.Extra else {}
	local enemy = data.Enemy
	local root = enemy and enemy:IsA("Model") and enemy:FindFirstChild("HumanoidRootPart")
	local isBoss = enemy and enemy:IsA("Model") and CollectionService:HasTag(enemy, "Boss")
	local color = TELEGRAPH_COLOR
	if extra.Pull then
		color = Color3.fromRGB(139, 92, 246)
	elseif extra.Lift then
		color = Color3.fromRGB(34, 211, 238)
	end
	local dir = flat(extra.Dir, if root and root:IsA("BasePart") then root.CFrame.LookVector else Vector3.new(0, 0, -1))
	local parts = {} :: { BasePart }

	if shape == "Circle" or shape == "Barrage" then
		disc(parts, pos, radius, color, 0.78)
		border(parts, pos, radius, color, 0.15)
		growDisc(disc(parts, pos, radius, color, 0.45), radius, duration)
	elseif shape == "Cone" or shape == "Melee" then
		local range = tonumber(extra.Range) or radius
		local angle = math.clamp(tonumber(extra.Angle) or 90, 10, 360)
		spokes(parts, pos, dir, range, angle, color, 0.78)
		local fill = spokes(parts, pos, dir, range, angle, color, 0.45)
		growSpokes(fill, pos, dir, range, angle, duration)
		-- Edge lines.
		rect(parts, pos, rotateFlat(dir, -angle / 2), range, 0.3, color, 0.1, TELEGRAPH_Y + 0.04)
		rect(parts, pos, rotateFlat(dir, angle / 2), range, 0.3, color, 0.1, TELEGRAPH_Y + 0.04)
	elseif shape == "Charge" then
		local length = tonumber(extra.Length) or 30
		local width = tonumber(extra.Width) or radius * 2
		rect(parts, pos, dir, length, width, color, 0.78)
		growRect(rect(parts, pos, dir, length, width, color, 0.4), pos, dir, length, width, duration)
	elseif shape == "Projectile" then
		local g = groundAt(pos)
		local count = math.max(1, math.floor(tonumber(extra.Count) or 1))
		local spread = tonumber(extra.Spread) or 0
		for i = 1, math.min(count, 9) do
			local off = if count > 1 then -spread / 2 + spread * (i - 1) / (count - 1) else 0
			local d = rotateFlat(dir, off)
			rect(parts, g, d, radius, 1.1, color, 0.55)
		end
	elseif shape == "Ring" then
		local width = tonumber(extra.Width) or 4
		border(parts, pos, radius, color, 0.1)
		border(parts, pos, math.max(1, radius - width), color, 0.5)
		disc(parts, pos, radius, color, 0.85)
		local pulse = disc(parts, pos, 1, color, 0.35, TELEGRAPH_Y + 0.02)
		tween(pulse, duration, { Size = Vector3.new(0.12, radius * 2, radius * 2), Transparency = 0.9 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	elseif shape == "Beam" then
		local range = tonumber(extra.Range) or radius
		local width = tonumber(extra.Width) or 5
		local sweep = tonumber(extra.SweepAngle) or 90
		local count = math.max(1, math.floor(tonumber(extra.Count) or 1))
		for b = 0, math.min(count, 8) - 1 do
			local base = rotateFlat(dir, b * 360 / count)
			if sweep > 0 then
				spokes(parts, pos, base, range, math.min(sweep, 359), color, 0.88)
			end
			local start = rotateFlat(base, -sweep / 2)
			rect(parts, pos, start, range, width, color, 0.7)
			growRect(rect(parts, pos, start, range, width, color, 0.35), pos, start, range, width, duration)
		end
	elseif shape == "Leap" then
		disc(parts, pos, radius, color, 0.78)
		border(parts, pos, radius, color, 0.15)
		growDisc(disc(parts, pos, radius, color, 0.45), radius, duration)
		local from = extra.From
		if typeof(from) == "Vector3" then
			local n = 8
			local height = 18 + (pos - from).Magnitude * 0.35
			for i = 1, n - 1 do
				local a = i / n
				local p = from:Lerp(pos, a) + Vector3.new(0, math.sin(a * math.pi) * height, 0)
				local dot = acquire("Ball", color, 0.3)
				dot.Size = Vector3.one * 0.8
				dot.CFrame = CFrame.new(p)
				table.insert(parts, dot)
			end
		end
	elseif shape == "Blink" then
		disc(parts, pos, radius, Color3.fromRGB(236, 72, 153), 0.75)
		border(parts, pos, radius, color, 0.15)
		growDisc(disc(parts, pos, radius, color, 0.45), radius, duration)
		local marker = acquire("Block", Color3.fromRGB(34, 211, 238), 0.3)
		marker.Size = Vector3.new(0.4, 10, 0.4)
		marker.CFrame = CFrame.new(pos + Vector3.new(0, 5, 0))
		table.insert(parts, marker)
		tween(marker, duration / 4, { Transparency = 0.8 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	elseif shape == "Summon" then
		local portal = disc(parts, pos, radius, Color3.fromRGB(139, 92, 246), 0.5)
		border(parts, pos, radius, Color3.fromRGB(196, 181, 253), 0.2)
		tween(portal, duration, { Transparency = 0.15 }, Enum.EasingStyle.Sine)
		local fx = self:_effects()
		if fx and fx.Sparks then
			fx:Sparks(pos + Vector3.new(0, 1, 0), Color3.fromRGB(196, 181, 253), 16, 8, 0.4, duration)
		end
	else
		disc(parts, pos, radius, color, 0.7)
		border(parts, pos, radius, color, 0.15)
	end

	if isBoss or radius >= 12 then
		self:_sound("Telegraph", pos)
	end
	-- Final flash then fade.
	task.delay(duration, function()
		for _, p in ipairs(parts) do
			if p.Parent then
				tween(p, 0.18, { Transparency = 1 })
			end
		end
		releaseAll(parts, 0.2)
	end)
end

------------------------------------------------------------------------------------------
-- Attack / spawn / death
------------------------------------------------------------------------------------------

function EnemyFXController:_beamAttack(enemy: Model?, pos: Vector3, radius: number, extra)
	local range = tonumber(extra.Range) or radius
	local width = tonumber(extra.Width) or 5
	local sweep = tonumber(extra.SweepAngle) or 90
	local duration = math.clamp(tonumber(extra.Duration) or 2, 0.1, 12)
	local count = math.clamp(math.floor(tonumber(extra.Count) or 1), 1, 8)
	local dir0 = flat(extra.Dir, Vector3.new(0, 0, -1))
	local beams = {} :: { BasePart }
	for _ = 1, count do
		local b = acquire("Cylinder", TELEGRAPH_COLOR, 0.15)
		b.Size = Vector3.new(range, width * 0.6, width * 0.6)
		table.insert(beams, b)
		local core = acquire("Cylinder", WHITE, 0.1)
		core.Size = Vector3.new(range, width * 0.2, width * 0.2)
		table.insert(beams, core)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local filter = { getFxFolder() }
	if enemy then
		table.insert(filter, enemy)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(filter, pl.Character)
		end
	end
	params.FilterDescendantsInstances = filter
	local start = os.clock()
	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function()
		local alpha = math.clamp((os.clock() - start) / duration, 0, 1)
		local root = enemy and enemy.Parent and enemy:FindFirstChild("HumanoidRootPart")
		local origin = (if root and root:IsA("BasePart") then groundAt(root.Position) else pos) + Vector3.new(0, 3, 0)
		local base = -sweep / 2 + sweep * alpha
		for i = 1, count do
			local d = rotateFlat(dir0, base + (i - 1) * 360 / count)
			local hit = workspace:Raycast(origin, d * range, params)
			local len = if hit then (hit.Position - origin).Magnitude else range
			local mid = origin + d * len / 2
			local cf = CFrame.lookAt(mid, origin + d * len) * CFrame.Angles(0, math.rad(90), 0)
			local outer, core = beams[i * 2 - 1], beams[i * 2]
			local flick = 1 + math.sin(os.clock() * 40) * 0.08
			outer.Size = Vector3.new(len, width * 0.6 * flick, width * 0.6 * flick)
			outer.CFrame = cf
			core.Size = Vector3.new(len, width * 0.2, width * 0.2)
			core.CFrame = cf
		end
		if alpha >= 1 and conn then
			conn:Disconnect()
			conn = nil
			for _, b in ipairs(beams) do
				tween(b, 0.15, { Transparency = 1 })
			end
			releaseAll(beams, 0.2)
		end
	end)
end

function EnemyFXController:_attack(data)
	local pos: Vector3 = data.Pos
	local radius = math.clamp(tonumber(data.Radius) or 6, 0.5, 300)
	local shape = if type(data.Shape) == "string" then data.Shape else "Circle"
	local extra = if type(data.Extra) == "table" then data.Extra else {}
	local enemy: Model? = if typeof(data.Enemy) == "Instance" and data.Enemy:IsA("Model") then data.Enemy else nil
	local isBoss = enemy ~= nil and CollectionService:HasTag(enemy, "Boss")
	local fx = self:_effects()
	local dir = flat(extra.Dir, Vector3.new(0, 0, -1))
	local color = TELEGRAPH_COLOR

	if shape == "Cone" or shape == "Melee" then
		local range = tonumber(extra.Range) or radius
		local angle = math.clamp(tonumber(extra.Angle) or 90, 10, 360)
		local parts = {}
		spokes(parts, pos, dir, range, angle, WHITE, 0.35)
		for _, p in ipairs(parts) do
			tween(p, 0.22, { Transparency = 1, Color = color })
		end
		releaseAll(parts, 0.25)
		if fx and fx.Sparks then
			fx:Sparks(pos + dir * range * 0.5 + Vector3.new(0, 1.5, 0), color, 10, 16)
		end
	elseif shape == "Circle" then
		if fx then
			if fx.Ring then
				fx:Ring(pos, if extra.Pull then Color3.fromRGB(139, 92, 246) else color, radius, 0.4, 0.6)
			end
			if fx.Sparks then
				fx:Sparks(pos + Vector3.new(0, 0.5, 0), Color3.fromRGB(170, 160, 150), 10 + radius, radius * 1.4, 0.5, 0.6)
			end
		end
		if extra.Lift then
			local col = acquire("Cylinder", Color3.fromRGB(34, 211, 238), 0.3)
			col.Size = Vector3.new(20, radius * 2, radius * 2)
			col.CFrame = CFrame.new(pos + Vector3.new(0, 10, 0)) * CFrame.Angles(0, 0, math.rad(90))
			tween(col, 0.5, { Transparency = 1, Size = Vector3.new(24, radius * 0.5, radius * 0.5) })
			releaseAll({ col }, 0.55)
		end
		if isBoss or radius >= 12 then
			if fx and fx.ShakeAt then
				fx:ShakeAt(pos, if isBoss then Balance.Feel.BossShake * 0.6 else Balance.Feel.HeavyShake, 0.35)
			end
		end
	elseif shape == "Projectile" then
		if fx and fx.Sparks then
			fx:Sparks(pos + dir * 2, color, 8, 14, 0.3, 0.25)
		end
	elseif shape == "Charge" then
		local length = tonumber(extra.Length) or 30
		local width = tonumber(extra.Width) or radius * 2
		local parts = {}
		local p = rect(parts, pos, dir, length, width, WHITE, 0.4, 0.3)
		tween(p, 0.35, { Transparency = 1, Color = color })
		releaseAll(parts, 0.4)
		if fx and fx.Sparks then
			for i = 0, 3 do
				fx:Sparks(pos + dir * length * i / 3 + Vector3.new(0, 0.5, 0), Color3.fromRGB(170, 160, 150), 6, 8, 0.5, 0.6)
			end
		end
	elseif shape == "Ring" then
		local speed = math.max(5, tonumber(extra.Speed) or 30)
		local width = tonumber(extra.Width) or 4
		if fx and fx.Ring then
			fx:Ring(pos + Vector3.new(0, 0.6, 0), color, radius, radius / speed, width * 0.4)
		end
	elseif shape == "Beam" then
		self:_beamAttack(enemy, pos, radius, extra)
	elseif shape == "Summon" then
		if fx then
			if fx.Burst then
				fx:Burst(pos + Vector3.new(0, 1, 0), Color3.fromRGB(139, 92, 246), radius * 0.6)
			end
			if fx.Ring then
				fx:Ring(pos, Color3.fromRGB(196, 181, 253), radius, 0.5)
			end
		end
	else
		if fx and fx.Ring then
			fx:Ring(pos, color, radius, 0.35)
		end
	end
end

function EnemyFXController:_portal(pos: Vector3, radius: number, color: Color3, time: number)
	local ring = acquire("Cylinder", color, 0.2)
	local cam = workspace.CurrentCamera
	local look = if cam then flat(cam.CFrame.Position - pos, Vector3.new(0, 0, 1)) else Vector3.new(0, 0, 1)
	local center = pos + Vector3.new(0, radius, 0)
	local cf = CFrame.lookAt(center, center + look) * CFrame.Angles(0, math.rad(90), 0)
	ring.Size = Vector3.new(0.3, 0.2, 0.2)
	ring.CFrame = cf
	tween(ring, time * 0.35, { Size = Vector3.new(0.3, radius * 2, radius * 2) }, Enum.EasingStyle.Back)
	task.delay(time * 0.65, function()
		if ring.Parent then
			tween(ring, time * 0.35, { Size = Vector3.new(0.3, 0.1, 0.1), Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
	end)
	releaseAll({ ring }, time + 0.05)
end

function EnemyFXController:_spawn(data)
	local pos: Vector3 = data.Pos
	local radius = math.clamp(tonumber(data.Radius) or 3, 1, 40)
	local fx = self:_effects()
	if data.Shape == "BlinkOut" then
		if fx and fx.Sparks then
			fx:Sparks(pos + Vector3.new(0, 2, 0), Color3.fromRGB(236, 72, 153), 16, 14, 0.4, 0.4)
			fx:Sparks(pos + Vector3.new(0, 2, 0), Color3.fromRGB(34, 211, 238), 12, 10, 0.3, 0.4)
		end
		return
	end
	if data.Shape == "Boss" then
		self:_portal(pos, radius, Color3.fromRGB(139, 92, 246), 2.2)
		if fx then
			if fx.Ring then
				fx:Ring(pos, TELEGRAPH_COLOR, radius * 3, 1.2, 1)
			end
			if fx.Burst then
				fx:Burst(pos + Vector3.new(0, radius, 0), Color3.fromRGB(196, 181, 253), radius)
			end
			if fx.ShakeAt then
				fx:ShakeAt(pos, Balance.Feel.BossShake, 1)
			end
		end
		self:_sound("Portal", pos)
		return
	end
	self:_portal(pos, radius, Color3.fromRGB(139, 92, 246), 1)
	if fx and fx.Sparks then
		fx:Sparks(pos + Vector3.new(0, radius, 0), Color3.fromRGB(196, 181, 253), 14, 10, 0.35, 0.6)
	end
	self:_sound("EnemySpawn", pos)
end

function EnemyFXController:_death(data)
	local pos: Vector3 = data.Pos
	local radius = tonumber(data.Radius) or 3
	local fx = self:_effects()
	local enemy: Model? = if typeof(data.Enemy) == "Instance" and data.Enemy:IsA("Model") then data.Enemy else nil
	local st = enemy and tracked[enemy]
	if st then
		st.Dead = true
		if st.Plate then
			st.Plate.Enabled = false
		end
	end
	if radius <= 0 then
		if fx and fx.Sparks then
			fx:Sparks(pos, Color3.fromRGB(139, 92, 246), 10, 8, 0.4, 0.5)
		end
		return
	end
	local isBoss = data.Shape == "Boss" or radius >= 12
	local color = Color3.fromRGB(196, 181, 253)
	if enemy then
		-- Dissolve: glow then fade every visible part (local only; the server removes the corpse).
		local n = 0
		for _, d in ipairs(enemy:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 1 then
				n += 1
				if n > 60 then
					break
				end
				d.Material = Enum.Material.Neon
				tween(d, if isBoss then 2.4 else 0.9, { Transparency = 1, Color = Util.LerpColor(d.Color, color, 0.7) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
		end
	end
	if fx then
		if fx.Sparks then
			fx:Sparks(pos, color, if isBoss then 60 else 18, if isBoss then 30 else 12, if isBoss then 0.8 else 0.4, if isBoss then 2 else 0.9)
		end
		if fx.Burst then
			fx:Burst(pos, color, if isBoss then radius else math.max(2, radius))
		end
		if isBoss then
			if fx.Ring then
				fx:Ring(pos, WHITE, radius * 3, 1.2, 1)
			end
			if fx.Flash then
				local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and (root.Position - pos).Magnitude < 250 then
					fx:Flash(WHITE, 0.45, 1.2)
				end
			end
			if fx.ShakeAt then
				fx:ShakeAt(pos, Balance.Feel.BossShake, 1.2)
			end
		end
	end
end

function EnemyFXController:_onEnemyFX(data)
	if type(data) ~= "table" or typeof(data.Pos) ~= "Vector3" then
		return
	end
	if data.Kind == "Telegraph" then
		self:_telegraph(data)
	elseif data.Kind == "Attack" then
		self:_attack(data)
	elseif data.Kind == "Spawn" then
		self:_spawn(data)
	elseif data.Kind == "Death" then
		self:_death(data)
	end
end

------------------------------------------------------------------------------------------
-- Nameplates
------------------------------------------------------------------------------------------

local function getPlateFolder(): Folder
	if plateFolder and plateFolder.Parent then
		return plateFolder
	end
	local pg = LocalPlayer:WaitForChild("PlayerGui")
	local f = Instance.new("Folder")
	f.Name = "RiftNameplates"
	f.Parent = pg
	plateFolder = f
	return f
end

local function corner(parent: Instance, r: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = r
	c.Parent = parent
	return c
end

function EnemyFXController:_buildPlate(st)
	local model: Model = st.Model
	local isBoss = st.IsBoss
	local elite = model:GetAttribute("Elite") == true
	local accent = if isBoss then Theme.Colors.BossHealth elseif elite then GOLD else Theme.Colors.Health
	local width = if isBoss then 260 else 150
	local bb = Instance.new("BillboardGui")
	bb.Name = "Plate_" .. model.Name
	bb.Adornee = st.Root
	bb.Size = UDim2.fromOffset(width, if isBoss then 64 else 46)
	bb.StudsOffsetWorldSpace = Vector3.new(0, st.Height, 0)
	bb.AlwaysOnTop = false
	bb.LightInfluence = 0
	bb.MaxDistance = if isBoss then BOSS_NAMEPLATE_RANGE else NAMEPLATE_RANGE
	bb.ResetOnSpawn = false
	bb.ClipsDescendants = false

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.new(1, 0, 0, if isBoss then 22 else 16)
	nameLabel.Font = if isBoss then Theme.Fonts.Title else Theme.Fonts.Heading
	nameLabel.TextSize = if isBoss then 20 else 14
	nameLabel.TextColor3 = if isBoss then Color3.fromRGB(254, 205, 211) elseif elite then GOLD else Theme.Colors.Text
	nameLabel.TextStrokeTransparency = 0.4
	nameLabel.TextStrokeColor3 = Theme.Colors.Background
	local level = tonumber(model:GetAttribute("Level")) or 1
	local display = tostring(model:GetAttribute("DisplayName") or model.Name)
	nameLabel.Text = if isBoss then display else string.format("%s%s", if elite then "★ " else "", display)
	nameLabel.Parent = bb

	local barBack = Instance.new("Frame")
	barBack.Name = "Bar"
	barBack.AnchorPoint = Vector2.new(0.5, 0)
	barBack.Position = UDim2.new(0.5, 0, 0, if isBoss then 24 else 18)
	barBack.Size = UDim2.new(if isBoss then 1 else 0.82, 0, 0, if isBoss then 12 else 8)
	barBack.BackgroundColor3 = if isBoss then Theme.Colors.BossHealthBack else Theme.Colors.HealthBack
	barBack.BackgroundTransparency = 0.15
	barBack.BorderSizePixel = 0
	barBack.Parent = bb
	corner(barBack, Theme.Corner.Pill)
	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = if isBoss or elite then 1.5 else 1
	stroke.Transparency = if isBoss or elite then 0.1 else 0.5
	stroke.Parent = barBack

	local trail = Instance.new("Frame")
	trail.Name = "Trail"
	trail.Size = UDim2.fromScale(1, 1)
	trail.BackgroundColor3 = WHITE
	trail.BackgroundTransparency = 0.35
	trail.BorderSizePixel = 0
	trail.Parent = barBack
	corner(trail, Theme.Corner.Pill)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = accent
	fill.BorderSizePixel = 0
	fill.Parent = barBack
	corner(fill, Theme.Corner.Pill)
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Util.Lighten(accent, 0.25), accent)
	grad.Rotation = 90
	grad.Parent = fill

	local lvl = Instance.new("TextLabel")
	lvl.Name = "Level"
	lvl.AnchorPoint = Vector2.new(1, 0.5)
	lvl.Position = UDim2.new(0, -3, 0.5, 0)
	lvl.Size = UDim2.fromOffset(34, 16)
	lvl.BackgroundColor3 = Theme.Colors.Panel
	lvl.BackgroundTransparency = 0.1
	lvl.Font = Theme.Fonts.Number
	lvl.TextSize = 11
	lvl.TextColor3 = Theme.Colors.TextDim
	lvl.Text = "Lv " .. tostring(level)
	lvl.Parent = barBack
	corner(lvl, Theme.Corner.Small)
	local lvlStroke = Instance.new("UIStroke")
	lvlStroke.Color = Theme.Colors.Stroke
	lvlStroke.Parent = lvl
	lvlStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	local sub: TextLabel? = nil
	if isBoss then
		local s = Instance.new("TextLabel")
		s.Name = "Title"
		s.BackgroundTransparency = 1
		s.Position = UDim2.new(0, 0, 0, 38)
		s.Size = UDim2.new(1, 0, 0, 14)
		s.Font = Theme.Fonts.Body
		s.TextSize = 12
		s.TextColor3 = Theme.Colors.TextDim
		s.TextStrokeTransparency = 0.5
		s.Text = tostring(model:GetAttribute("Title") or "")
		s.Parent = bb
		sub = s
	end

	local statusRow = Instance.new("Frame")
	statusRow.Name = "Status"
	statusRow.BackgroundTransparency = 1
	statusRow.Position = UDim2.new(0, 0, 1, if isBoss then -10 else -18)
	statusRow.Size = UDim2.new(1, 0, 0, 14)
	statusRow.Parent = bb
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = statusRow

	bb.Parent = getPlateFolder()
	st.Plate = bb
	st.Fill = fill
	st.Trail = trail
	st.BarStroke = stroke
	st.StatusRow = statusRow
	st.LevelLabel = lvl
	st.SubLabel = sub
end

function EnemyFXController:_updateHealth(st, instant: boolean?)
	if not st.Fill or not st.Humanoid then
		return
	end
	local hum: Humanoid = st.Humanoid
	local max = math.max(1, hum.MaxHealth, tonumber(st.Model:GetAttribute("MaxHealth")) or 0)
	local frac = math.clamp(hum.Health / max, 0, 1)
	if instant then
		st.Fill.Size = UDim2.fromScale(frac, 1)
		st.Trail.Size = UDim2.fromScale(frac, 1)
	else
		tween(st.Fill, 0.12, { Size = UDim2.fromScale(frac, 1) })
		task.delay(0.25, function()
			if st.Trail and st.Trail.Parent then
				tween(st.Trail, 0.45, { Size = UDim2.fromScale(math.clamp(hum.Health / max, 0, 1), 1) })
			end
		end)
	end
	if not st.IsBoss and frac < 0.3 then
		st.Fill.BackgroundColor3 = Theme.Colors.HealthLow
	end
end

function EnemyFXController:_refreshStatus(st)
	local model: Model = st.Model
	local row: Frame? = st.StatusRow
	if row then
		for _, c in ipairs(row:GetChildren()) do
			if c:IsA("TextLabel") then
				c:Destroy()
			end
		end
	end
	for i, s in ipairs(STATUS_STYLE) do
		local v = model:GetAttribute(s.Attr)
		local on = v ~= nil and v ~= false and v ~= 0
		if on and row then
			local tag = Instance.new("TextLabel")
			tag.Name = s.Attr
			tag.LayoutOrder = i
			tag.AutomaticSize = Enum.AutomaticSize.X
			tag.Size = UDim2.fromOffset(0, 14)
			tag.BackgroundColor3 = Theme.Colors.Background
			tag.BackgroundTransparency = 0.25
			tag.Font = Theme.Fonts.Heading
			tag.TextSize = 10
			tag.TextColor3 = s.Color
			tag.Text = " " .. s.Text .. " "
			tag.Parent = row
			corner(tag, Theme.Corner.Small)
		end
		self:_statusVisual(st, s, on)
	end
end

local function statusEmitter(st, name: string, color: Color3, speed: number, accel: Vector3, rate: number): ParticleEmitter
	local att = st.StatusAttachment
	if not att or not att.Parent then
		att = Instance.new("Attachment")
		att.Name = "RiftStatusFX"
		att.Parent = st.Root
		st.StatusAttachment = att
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Color = ColorSequence.new(color, Util.Lighten(color, 0.4))
	e.LightEmission = 0.8
	e.LightInfluence = 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(35, 35)
	e.Acceleration = accel
	e.Rate = rate
	e.EmissionDirection = Enum.NormalId.Top
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Parent = att
	return e
end

function EnemyFXController:_statusVisual(st, s, on: boolean)
	st.StatusFX = st.StatusFX or {}
	local existing = st.StatusFX[s.Attr]
	if on == (existing ~= nil) then
		return
	end
	if not on then
		st.StatusFX[s.Attr] = nil
		for _, inst in ipairs(existing) do
			if inst:IsA("BasePart") and (inst :: BasePart).Locked then
				release(inst :: BasePart)
			elseif inst.Parent then
				inst:Destroy()
			end
		end
		return
	end
	local list = {}
	local attr = s.Attr
	if (attr == "Frozen" or attr == "Stunned") and statusHighlights >= MAX_STATUS_HIGHLIGHTS then
		-- Highlight budget used up (engine limit is ~31 on screen): icons in the nameplate still show it.
		st.StatusFX[attr] = list
		return
	elseif attr == "Frozen" or attr == "Stunned" then
		statusHighlights += 1
		local h = Instance.new("Highlight")
		h.Destroying:Connect(function()
			statusHighlights -= 1
		end)
		h.Name = "RiftStatus" .. attr
		h.FillColor = s.Color
		h.OutlineColor = WHITE
		h.FillTransparency = if attr == "Frozen" then 0.45 else 0.85
		h.OutlineTransparency = 0.1
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Adornee = st.Model
		h.Parent = getFxFolder()
		table.insert(list, h)
		if attr == "Stunned" then
			for i = 1, 3 do
				local star = acquire("Ball", s.Color, 0)
				star.Size = Vector3.one * 0.45
				star:SetAttribute("Orbit", i)
				table.insert(list, star)
			end
		end
	elseif attr == "Rooted" then
		local ring = acquire("Cylinder", s.Color, 0.35)
		local r = math.max(2, st.Root.Size.X * 1.2)
		ring.Size = Vector3.new(0.15, r * 2, r * 2)
		ring:SetAttribute("Ground", true)
		table.insert(list, ring)
	elseif attr == "Burning" then
		table.insert(list, statusEmitter(st, "Burn", s.Color, 4, Vector3.new(0, 6, 0), 18))
	elseif attr == "Poisoned" then
		table.insert(list, statusEmitter(st, "Poison", s.Color, 2, Vector3.new(0, 3, 0), 10))
	elseif attr == "Slow" then
		table.insert(list, statusEmitter(st, "Slow", s.Color, 1, Vector3.new(0, -4, 0), 8))
	elseif attr == "Weakened" then
		table.insert(list, statusEmitter(st, "Weak", s.Color, 1.5, Vector3.new(0, -6, 0), 8))
	elseif attr == "Rended" then
		table.insert(list, statusEmitter(st, "Rend", s.Color, 3, Vector3.new(0, -10, 0), 10))
	end
	st.StatusFX[attr] = list
end

------------------------------------------------------------------------------------------
-- Tracking
------------------------------------------------------------------------------------------

function EnemyFXController:_untrack(model: Model)
	local st = tracked[model]
	if not st then
		return
	end
	tracked[model] = nil
	for _, c in ipairs(st.Conns) do
		c:Disconnect()
	end
	if st.Plate then
		st.Plate:Destroy()
	end
	if st.StatusFX then
		for _, list in pairs(st.StatusFX) do
			for _, inst in ipairs(list) do
				if inst:IsA("BasePart") and (inst :: BasePart).Locked then
					release(inst :: BasePart)
				elseif inst.Parent then
					inst:Destroy()
				end
			end
		end
	end
	-- Restore motor C0s if the model is still around (it streamed out or was untagged).
	if model.Parent then
		for _, m in ipairs(st.Motors) do
			if m.Motor.Parent then
				m.Motor.C0 = m.Base
			end
		end
	end
end

function EnemyFXController:_addMotor(st, inst: Instance)
	if not inst:IsA("Motor6D") or not GROUP_SET[inst.Name] then
		return
	end
	for _, m in ipairs(st.Motors) do
		if m.Motor == inst then
			return
		end
	end
	local part1 = inst.Part1
	local h = if part1 then part1.Size.Y else 1
	table.insert(st.Motors, { Motor = inst, Base = inst.C0, Group = inst.Name, Pivot = h / 2 })
end

function EnemyFXController:_track(model: Model)
	if tracked[model] or not model:IsA("Model") then
		return
	end
	local placeholder = { Pending = true }
	tracked[model] = placeholder
	task.spawn(function()
		local root = model:WaitForChild("HumanoidRootPart", 10)
		local hum = model:FindFirstChildOfClass("Humanoid") or model:WaitForChild("Humanoid", 5)
		if tracked[model] ~= placeholder or not root or not root:IsA("BasePart") or not model.Parent then
			if tracked[model] == placeholder then
				tracked[model] = nil
			end
			return
		end
		local isBoss = CollectionService:HasTag(model, "Boss") or model:GetAttribute("BossId") ~= nil
		local ok, extents = pcall(function()
			return model:GetExtentsSize()
		end)
		local height = (if ok then extents.Y else 6) * 0.5 + (if isBoss then 3 else 1.6)
		local st: any = {
			Model = model,
			Root = root,
			Humanoid = if hum and hum:IsA("Humanoid") then hum else nil,
			IsBoss = isBoss,
			Height = height,
			Motors = {},
			Conns = {},
			Phase = math.random() * 10,
			Walk = 0,
			Windup = 0,
			Attack = 0,
			Body = tostring(model:GetAttribute("Body") or "Biped"),
		}
		tracked[model] = st
		for _, c in ipairs(root:GetChildren()) do
			self:_addMotor(st, c)
		end
		table.insert(st.Conns, root.ChildAdded:Connect(function(c)
			self:_addMotor(st, c)
		end))
		self:_buildPlate(st)
		self:_updateHealth(st, true)
		if st.Humanoid then
			table.insert(st.Conns, st.Humanoid.HealthChanged:Connect(function()
				self:_updateHealth(st, false)
			end))
		end
		table.insert(st.Conns, model.AttributeChanged:Connect(function(attr)
			if attr == "Level" and st.LevelLabel then
				st.LevelLabel.Text = "Lv " .. tostring(model:GetAttribute("Level") or 1)
			elseif attr == "MaxHealth" then
				self:_updateHealth(st, false)
			elseif attr == "Enraged" and st.BarStroke then
				local on = model:GetAttribute("Enraged") == true
				st.BarStroke.Color = if on then Color3.fromRGB(255, 80, 40) else Theme.Colors.BossHealth
				st.BarStroke.Thickness = if on then 2.5 else 1.5
			elseif attr == "Phase" and st.SubLabel then
				local fx = self:_effects()
				if fx and fx.Burst then
					fx:Burst(root.Position, TELEGRAPH_COLOR, 8)
				end
			else
				for _, s in ipairs(STATUS_STYLE) do
					if s.Attr == attr then
						self:_refreshStatus(st)
						break
					end
				end
			end
		end))
		table.insert(st.Conns, model.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				self:_untrack(model)
			end
		end))
		self:_refreshStatus(st)
	end)
end

------------------------------------------------------------------------------------------
-- Animation
------------------------------------------------------------------------------------------

local function approach(current: number, target: number, rate: number, dt: number): number
	return current + (target - current) * math.clamp(rate * dt, 0, 1)
end

local function pivotRot(base: CFrame, pivot: number, rot: CFrame): CFrame
	return base * CFrame.new(0, pivot, 0) * rot * CFrame.new(0, -pivot, 0)
end

function EnemyFXController:_animate(st, dt: number, now: number)
	local model: Model = st.Model
	local root: BasePart = st.Root
	if st.Dead or not root.Parent then
		return
	end
	local frozen = model:GetAttribute("Frozen") == true
	local stunned = model:GetAttribute("Stunned") == true
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local state = model:GetAttribute("State")
	if not frozen then
		st.Walk = approach(st.Walk, math.clamp(speed / 12, 0, 1), 8, dt)
		st.Windup = approach(st.Windup, if state == "Windup" then 1 else 0, 10, dt)
		st.Attack = approach(st.Attack, if state == "Attack" then 1 else 0, 16, dt)
		st.Phase += dt * (3 + speed * 0.45)
	end
	local walk, windup, attack, ph = st.Walk, st.Windup, st.Attack, st.Phase
	local swing = math.sin(ph)
	local breathe = math.sin(now * 2 + st.Phase * 0.1)
	local body = st.Body
	for _, m in ipairs(st.Motors) do
		local g = m.Group
		local rot = CFrame.identity
		local offset = CFrame.identity
		if g == "LeftLeg" or g == "RightLeg" then
			local s = if g == "LeftLeg" then 1 else -1
			rot = CFrame.Angles(swing * 0.65 * walk * s, 0, 0)
			if body == "Floating" then
				rot = CFrame.Angles(0.15 * breathe, 0, 0)
			end
		elseif g == "LeftArm" or g == "RightArm" then
			local s = if g == "LeftArm" then -1 else 1
			local a = swing * 0.5 * walk * s + breathe * 0.05
			a += -1.6 * windup + 1.4 * attack
			rot = CFrame.Angles(a, 0, (if g == "LeftArm" then -1 else 1) * (0.1 * windup))
		elseif g == "Torso" then
			local bob = math.abs(swing) * 0.15 * walk + breathe * 0.04
			if body == "Floating" then
				bob = math.sin(now * 1.8 + st.Phase) * 0.35
			end
			offset = CFrame.new(0, bob, 0)
			rot = CFrame.Angles(-0.2 * windup + 0.3 * attack + 0.06 * walk, 0, 0)
		elseif g == "Head" then
			rot = CFrame.Angles(breathe * 0.05 - 0.15 * windup + 0.1 * attack, math.sin(now * 0.7 + st.Phase) * 0.15, if stunned then math.sin(now * 9) * 0.3 else 0)
		elseif g == "Tail" then
			rot = CFrame.Angles(0, math.sin(now * 3 + st.Phase) * (0.35 + walk * 0.3), 0)
		elseif g == "Wings" then
			rot = CFrame.Angles(0, 0, math.sin(now * (6 + walk * 6)) * 0.35)
		elseif g == "Core" then
			rot = CFrame.Angles(0, now * 1.6, 0)
			offset = CFrame.new(0, math.sin(now * 2.2) * 0.2, 0)
		end
		if frozen then
			continue
		end
		local pivot = if g == "Torso" or g == "Core" then 0 else m.Pivot
		m.Motor.C0 = offset * pivotRot(m.Base, pivot, rot)
	end
	-- Status orbit / ground decorations.
	if st.StatusFX then
		local stun = st.StatusFX.Stunned
		if stun then
			for _, inst in ipairs(stun) do
				local i = inst:GetAttribute("Orbit")
				if i and inst:IsA("BasePart") then
					local a = now * 5 + i * (math.pi * 2 / 3)
					local r = math.max(1.2, root.Size.X * 0.7)
					inst.CFrame = CFrame.new(root.Position + Vector3.new(math.cos(a) * r, st.Height - 1.2, math.sin(a) * r))
				end
			end
		end
		local rooted = st.StatusFX.Rooted
		if rooted and rooted[1] and rooted[1]:IsA("BasePart") then
			local hum: Humanoid? = st.Humanoid
			local hip = if hum then hum.HipHeight else 2
			rooted[1].CFrame = flatCF(root.Position - Vector3.new(0, root.Size.Y / 2 + hip - 0.05, 0))
		end
	end
end

function EnemyFXController:_refreshNear()
	table.clear(nearList)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	for _, st in pairs(tracked) do
		if not st.Pending and st.Root and st.Root.Parent then
			if (st.Root.Position - camPos).Magnitude <= ANIM_RANGE * (if st.IsBoss then 2 else 1) then
				table.insert(nearList, st)
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- BossState hand-off
------------------------------------------------------------------------------------------

local function sameBoss(a, b): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	return a.BossId == b.BossId and a.Health == b.Health and a.MaxHealth == b.MaxHealth and a.Phase == b.Phase and a.Active == b.Active
end

function EnemyFXController:_onBossState(data)
	if type(data) ~= "table" then
		return
	end
	local cs = self.Registry and self.Registry.ClientState
	if not cs then
		return
	end
	local current = cs.ActiveBoss
	if data.Active == false then
		if current == nil or (type(current) == "table" and (current.Active == false or current.BossId ~= data.BossId)) then
			return
		end
		cs.ActiveBoss = nil
	else
		if sameBoss(current, data) then
			return
		end
		cs.ActiveBoss = data
	end
	local changed = cs.Changed
	if changed and changed.Fire then
		pcall(changed.Fire, changed, "ActiveBoss", cs.ActiveBoss)
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function EnemyFXController:Init(registry)
	self.Registry = registry
end

function EnemyFXController:Start()
	getFxFolder()
	getPlateFolder()
	for _, m in ipairs(CollectionService:GetTagged("Enemy")) do
		self:_track(m)
	end
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(function(m)
		self:_track(m)
	end)
	CollectionService:GetInstanceRemovedSignal("Enemy"):Connect(function(m)
		self:_untrack(m)
	end)

	Net.Event("EnemyFX").OnClientEvent:Connect(function(data)
		local ok, err = pcall(self._onEnemyFX, self, data)
		if not ok then
			warn("[EnemyFXController] EnemyFX error: " .. tostring(err))
		end
	end)
	Net.Event("BossState").OnClientEvent:Connect(function(data)
		-- Defer one step so ClientState's own BossState listener (if any) has run first.
		task.defer(function()
			self:_onBossState(data)
		end)
	end)

	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		if now >= nearRefreshAt then
			nearRefreshAt = now + NEAR_REFRESH
			self:_refreshNear()
		end
		for _, st in ipairs(nearList) do
			local ok, err = pcall(self._animate, self, st, dt, now)
			if not ok then
				st.Dead = true
				warn("[EnemyFXController] animation error: " .. tostring(err))
			end
		end
	end)
end

return EnemyFXController
