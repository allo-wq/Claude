--[[
	EffectsController (client, Priority 30)
	World feedback for combat and abilities (CLIENT_API "EffectsController").

	Public API
	  EffectsController:PlaySound(name, at?) -> Sound?
	      name = Config.Sounds name; at = Vector3 (3D at a point), BasePart / Attachment (3D on it) or
	      nil (2D). Volume = def.Volume x Settings.Sfx (Settings.Music for Group "Ambient").
	  EffectsController:Burst(pos, color, size?)        expanding neon sphere + light + particle burst
	  Extras used by the other fx controllers (EnemyFX / EventFX / Notification):
	  EffectsController:Ring(pos, color, radius, time?)       flat expanding shockwave ring
	  EffectsController:Sparks(pos, color, count?, speed?)    pooled particle burst
	  EffectsController:Flash(color, intensity?, duration?)   full-screen flash (local player only)
	  EffectsController:FloatText(pos, text, color, scale?)   pooled floating world text
	  EffectsController:ShakeAt(pos?, intensity, duration?)   CameraController:Shake with distance falloff
	  EffectsController:Quality() -> number                   0.35 Low / 0.7 Medium (Auto) / 1 High

	Remotes listened to: DamageNumber, CombatFX (every combat / projectile / transform kind the server
	fires; event kinds and BossWarning belong to EventFXController), AbilityFX, ChestOpened (world loot
	beam; the reward card is NotificationController's), Interact (banners delegated to
	NotificationController, resource ticks as floating text). Fires nothing.

	Pooling: damage-number billboards (Balance.Feel.MaxDamageNumbers, oldest recycled), neon parts per
	shape, particle emitters, point lights and arc beams are all reused; every transient animation is
	driven by one RenderStepped updater that only runs while animations exist.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Balance = require(Config:WaitForChild("Balance"))
local Sounds = require(Config:WaitForChild("Sounds"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Items = require(Config:WaitForChild("Items"))
local Abilities = require(Config:WaitForChild("Abilities"))

local LocalPlayer = Players.LocalPlayer

local EffectsController = {
	Name = "EffectsController",
	Priority = 30,
}

-- CombatFX kinds owned by EventFXController.
local EVENT_KINDS = {
	GravityPulseWarn = true,
	GravityPulse = true,
	MeteorWarn = true,
	MeteorImpact = true,
	CorruptionZone = true,
	Lightning = true,
	WarmthSource = true,
	BossWarning = true,
}

local DEFAULT_SETTINGS = { Music = 0.6, Sfx = 0.8, Shake = true, DamageNumbers = true, Graphics = "Auto" }
local PART_POOL_CAP = 80
local EMITTER_POOL = 18
local LIGHT_POOL = 10
local ARC_POOL = 16
local SOUND_MIN_INTERVAL = 0.035
local HIGHLIGHT_CAP = 12

local WHITE = Color3.new(1, 1, 1)
local VIOLET = Theme.Colors.Accent
local CYAN = Theme.Colors.Cyan

------------------------------------------------------------------------------------------
-- Shared state
------------------------------------------------------------------------------------------

local fxFolder: Folder? = nil
local partPool: { [string]: { BasePart } } = {}
local partTweens: { [BasePart]: Tween } = {}
local emitters: { ParticleEmitter } = {}
local emitterIndex = 0
local lights: { PointLight } = {}
local lightIndex = 0
local arcs = {} :: { any }
local arcIndex = 0
local lastSoundAt: { [string]: number } = {}
local activeHighlights = 0

-- Animation updater: list of {Start, Duration, Step(alpha, dt) -> boolean?, Done()?}
local animations = {} :: { any }
local animConn: RBXScriptConnection? = nil

-- Damage number pool
local dmgPool = {} :: { any }
local dmgActive = {} :: { any }

-- Projectiles and per-source states
local projectiles: { [string]: any } = {}
local heavyGlows: { [Instance]: any } = {}
local shields: { [Instance]: any } = {}
local gravityWells: { [Instance]: any } = {}
local freezeDomes: { [Instance]: any } = {}

local flashGui: ScreenGui? = nil
local flashFrame: Frame? = nil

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

local function terrain(): Terrain
	return workspace.Terrain
end

------------------------------------------------------------------------------------------
-- Settings
------------------------------------------------------------------------------------------

function EffectsController:_settings()
	local cs = self.Registry and self.Registry.ClientState
	if cs and cs.Get then
		local ok, s = pcall(cs.Get, cs, "Settings")
		if ok and type(s) == "table" then
			return s
		end
	end
	return DEFAULT_SETTINGS
end

function EffectsController:Quality(): number
	local g = self:_settings().Graphics
	if g == "Low" then
		return 0.35
	elseif g == "High" then
		return 1
	elseif g == "Medium" then
		return 0.7
	end
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	if ok and type(level) == "number" and level > 0 then
		if level <= 3 then
			return 0.35
		elseif level <= 7 then
			return 0.7
		end
		return 1
	end
	return 0.7
end

------------------------------------------------------------------------------------------
-- Animation updater
------------------------------------------------------------------------------------------

local function ensureAnimLoop()
	if animConn then
		return
	end
	animConn = RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		local i = 1
		while i <= #animations do
			local a = animations[i]
			local alpha = if a.Duration > 0 then math.clamp((now - a.Start) / a.Duration, 0, 1) else 1
			local ok, keep = pcall(a.Step, alpha, dt)
			if not ok then
				warn("[EffectsController] animation error: " .. tostring(keep))
			end
			if not ok or alpha >= 1 or keep == false then
				table.remove(animations, i)
				if a.Done then
					pcall(a.Done)
				end
			else
				i += 1
			end
		end
		if #animations == 0 and animConn then
			animConn:Disconnect()
			animConn = nil
		end
	end)
end

local function animate(duration: number, step: (number, number) -> boolean?, done: (() -> ())?)
	table.insert(animations, { Start = os.clock(), Duration = duration, Step = step, Done = done })
	ensureAnimLoop()
end

------------------------------------------------------------------------------------------
-- Pools
------------------------------------------------------------------------------------------

local function newPart(shape: string): BasePart
	local p: BasePart
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local part = Instance.new("Part")
		if shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		elseif shape == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		else
			part.Shape = Enum.PartType.Block
		end
		p = part
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function acquirePart(shape: string, color: Color3, material: Enum.Material?): BasePart
	local list = partPool[shape]
	local p = list and table.remove(list)
	if not p then
		p = newPart(shape)
	end
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Transparency = 0
	p.Parent = getFxFolder()
	return p
end

local function releasePart(p: BasePart)
	local tw = partTweens[p]
	if tw then
		tw:Cancel()
		partTweens[p] = nil
	end
	for _, c in ipairs(p:GetChildren()) do
		c:Destroy()
	end
	p.Parent = nil
	local key = if p:IsA("WedgePart") then "Wedge" else (p :: Part).Shape.Name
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

local function tweenPart(p: BasePart, info: TweenInfo, props)
	local old = partTweens[p]
	if old then
		old:Cancel()
	end
	local tw = TweenService:Create(p, info, props)
	partTweens[p] = tw
	tw:Play()
	return tw
end

local function releaseAfter(p: BasePart, t: number)
	task.delay(t, function()
		if p.Parent then
			releasePart(p)
		end
	end)
end

local function buildEmitterPool()
	for i = 1, EMITTER_POOL do
		local att = Instance.new("Attachment")
		att.Name = "RiftFXEmitter" .. i
		att.Parent = terrain()
		local e = Instance.new("ParticleEmitter")
		e.Rate = 0
		e.LightEmission = 1
		e.LightInfluence = 0
		e.SpreadAngle = Vector2.new(180, 180)
		e.Drag = 3
		e.Parent = att
		table.insert(emitters, e)
	end
	for i = 1, LIGHT_POOL do
		local att = Instance.new("Attachment")
		att.Name = "RiftFXLight" .. i
		att.Parent = terrain()
		local l = Instance.new("PointLight")
		l.Brightness = 0
		l.Range = 12
		l.Shadows = false
		l.Enabled = false
		l.Parent = att
		table.insert(lights, l)
	end
	for i = 1, ARC_POOL do
		local a0 = Instance.new("Attachment")
		a0.Name = "RiftArcA" .. i
		a0.Parent = terrain()
		local a1 = Instance.new("Attachment")
		a1.Name = "RiftArcB" .. i
		a1.Parent = terrain()
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Segments = 16
		beam.Enabled = false
		beam.Parent = a0
		table.insert(arcs, { A0 = a0, A1 = a1, Beam = beam, Token = 0 })
	end
end

local function nextEmitter(): ParticleEmitter
	emitterIndex = emitterIndex % #emitters + 1
	return emitters[emitterIndex]
end

local function nextArc()
	arcIndex = arcIndex % #arcs + 1
	local arc = arcs[arcIndex]
	arc.Token += 1
	return arc
end

------------------------------------------------------------------------------------------
-- Primitive effects
------------------------------------------------------------------------------------------

function EffectsController:Sparks(pos: Vector3, color: Color3, count: number?, speed: number?, size: number?, lifetime: number?)
	if #emitters == 0 then
		return
	end
	local n = math.max(1, math.floor((count or 12) * self:Quality() + 0.5))
	local e = nextEmitter()
	local att = e.Parent :: Attachment
	att.WorldPosition = pos
	local s = size or 0.35
	local life = lifetime or 0.5
	local sp = speed or 22
	e.Color = ColorSequence.new(color, Util.Lighten(color, 0.5))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(life * 0.5, life)
	e.Speed = NumberRange.new(sp * 0.4, sp)
	e.Acceleration = Vector3.new(0, -workspace.Gravity * 0.15, 0)
	e:Emit(n)
end

local function lightFlash(pos: Vector3, color: Color3, brightness: number, range: number, time: number)
	if #lights == 0 then
		return
	end
	lightIndex = lightIndex % #lights + 1
	local l = lights[lightIndex]
	local att = l.Parent :: Attachment
	att.WorldPosition = pos
	l.Color = color
	l.Range = math.clamp(range, 2, 60)
	l.Brightness = brightness
	l.Enabled = true
	local tw = TweenService:Create(l, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 })
	tw:Play()
	tw.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			l.Enabled = false
		end
	end)
end

function EffectsController:Burst(pos: Vector3, color: Color3, size: number?)
	local s = math.max(0.5, size or 4)
	local ball = acquirePart("Ball", color)
	ball.Size = Vector3.one * s * 0.3
	ball.CFrame = CFrame.new(pos)
	ball.Transparency = 0.1
	local t = 0.22 + s * 0.03
	tweenPart(ball, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * s * 2, Transparency = 1 })
	releaseAfter(ball, t + 0.05)
	lightFlash(pos, color, 4, s * 4, t + 0.25)
	self:Sparks(pos, color, 10 + s * 3, 10 + s * 5, 0.25 + s * 0.04, 0.6)
end

function EffectsController:Ring(pos: Vector3, color: Color3, radius: number, time: number?, thickness: number?)
	local t = time or 0.5
	local ring = acquirePart("Cylinder", color)
	local th = thickness or 0.3
	ring.Size = Vector3.new(th, 1, 1)
	ring.CFrame = CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.15
	tweenPart(ring, TweenInfo.new(t, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = Vector3.new(th * 0.4, radius * 2, radius * 2), Transparency = 1 })
	releaseAfter(ring, t + 0.05)
end

-- Vertical light column.
function EffectsController:_column(pos: Vector3, color: Color3, height: number, width: number, time: number)
	local col = acquirePart("Cylinder", color)
	col.Size = Vector3.new(height, width, width)
	col.CFrame = CFrame.new(pos + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	col.Transparency = 0.25
	tweenPart(col, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(height, 0.1, 0.1), Transparency = 1 })
	releaseAfter(col, time + 0.05)
end

-- Straight neon streak between two points that thins out.
function EffectsController:_streak(a: Vector3, b: Vector3, color: Color3, width: number, time: number)
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 then
		return
	end
	local p = acquirePart("Block", color)
	p.Size = Vector3.new(width, width, len)
	p.CFrame = CFrame.lookAt(a + d / 2, b)
	p.Transparency = 0.2
	tweenPart(p, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.05, 0.05, len), Transparency = 1 })
	releaseAfter(p, time + 0.05)
end

-- Curved slash arc (Beam) in front of `cf` (position + facing).
function EffectsController:_arc(cf: CFrame, radius: number, angleDeg: number, color: Color3, tiltDeg: number, width: number, time: number)
	if #arcs == 0 then
		return
	end
	local arc = nextArc()
	local token = arc.Token
	local half = math.rad(math.clamp(angleDeg, 30, 260) / 2)
	local tilted = cf * CFrame.Angles(0, 0, math.rad(tiltDeg))
	local f = tilted.LookVector
	local r = tilted.RightVector
	local u = tilted.UpVector
	local c = tilted.Position
	local p0 = c + (-r * math.sin(half) + f * math.cos(half)) * radius
	local p3 = c + (r * math.sin(half) + f * math.cos(half)) * radius
	-- Control points so the bezier bulges forward through the far point of the arc.
	local bulge = radius * (1.33 * (1 - math.cos(half)) / math.max(0.15, math.sin(half)))
	local t0 = (f * math.sin(half) + r * math.cos(half)).Unit -- tangent at p0 (toward p3 around the arc)
	local t3 = (-f * math.sin(half) + r * math.cos(half)).Unit
	arc.A0.WorldCFrame = CFrame.fromMatrix(p0, t0, u)
	arc.A1.WorldCFrame = CFrame.fromMatrix(p3, t3, u)
	local beam: Beam = arc.Beam
	beam.CurveSize0 = bulge
	beam.CurveSize1 = bulge -- second control point sits CurveSize1 behind A1 along its axis
	beam.Color = ColorSequence.new(WHITE, color)
	beam.Width0 = width * 0.35
	beam.Width1 = width
	beam.Enabled = true
	animate(time, function(alpha)
		if arc.Token ~= token then
			return false
		end
		local tr = 0.05 + alpha * 0.95
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, math.min(1, tr + 0.35)),
			NumberSequenceKeypoint.new(0.6, tr),
			NumberSequenceKeypoint.new(1, math.min(1, tr + 0.2)),
		})
		beam.Width1 = width * (1 - alpha * 0.6)
		return true
	end, function()
		if arc.Token == token then
			beam.Enabled = false
		end
	end)
end

-- Jagged lightning between points.
function EffectsController:_bolt(points: { Vector3 }, color: Color3, width: number, time: number)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local segs = math.clamp(math.floor((b - a).Magnitude / 4), 2, 8)
		local prev = a
		for s = 1, segs do
			local target = a:Lerp(b, s / segs)
			if s < segs then
				target += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2.2
			end
			self:_streak(prev, target, color, width, time)
			prev = target
		end
	end
end

-- Neon shards flung outward from a point.
function EffectsController:_shards(pos: Vector3, color: Color3, count: number, force: number, size: number?)
	local n = math.max(2, math.floor(count * self:Quality() + 0.5))
	local s = size or 0.6
	for _ = 1, n do
		local p = acquirePart("Block", color, Enum.Material.Glass)
		p.Transparency = 0.2
		p.Size = Vector3.new(s * (0.4 + math.random()), s * (0.3 + math.random() * 0.4), s * 0.2)
		p.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8 + 0.2, math.random() - 0.5).Unit
		local dest = pos + dir * force * (0.5 + math.random() * 0.5)
		local t = 0.5 + math.random() * 0.3
		tweenPart(p, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.new(dest) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			Transparency = 1,
		})
		releaseAfter(p, t + 0.05)
	end
end

function EffectsController:Flash(color: Color3?, intensity: number?, duration: number?)
	if not flashFrame then
		return
	end
	local f = flashFrame :: Frame
	f.BackgroundColor3 = color or WHITE
	f.BackgroundTransparency = 1 - math.clamp(intensity or 0.35, 0, 0.9)
	TweenService:Create(f, TweenInfo.new(duration or 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

local function localRoot(): BasePart?
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function EffectsController:ShakeAt(pos: Vector3?, intensity: number, duration: number?)
	local cam = self.Registry and self.Registry.CameraController
	if not cam or not cam.Shake or intensity <= 0 then
		return
	end
	local scale = 1
	if pos then
		local camera = workspace.CurrentCamera
		local ref = localRoot()
		local from = if ref then ref.Position elseif camera then camera.CFrame.Position else pos
		local d = (from - pos).Magnitude
		local falloff = Balance.Feel.ShakeFalloff
		scale = math.clamp(1 - d / falloff, 0, 1)
	end
	if scale > 0.02 then
		pcall(cam.Shake, cam, intensity * scale, duration)
	end
end

------------------------------------------------------------------------------------------
-- Sound
------------------------------------------------------------------------------------------

function EffectsController:PlaySound(name: string, at: any?): Sound?
	if type(name) ~= "string" then
		return nil
	end
	local def = Sounds.Get(name)
	if not def then
		return nil
	end
	local now = os.clock()
	if lastSoundAt[name] and now - lastSoundAt[name] < SOUND_MIN_INTERVAL then
		return nil
	end
	lastSoundAt[name] = now
	local settings = self:_settings()
	local mult = if def.Group == "Ambient" then (tonumber(settings.Music) or 0.6) else (tonumber(settings.Sfx) or 0.8)
	if mult <= 0 then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = def.Id
	s.Volume = (def.Volume or 0.5) * mult
	s.PlaybackSpeed = (def.PlaybackSpeed or 1) * (0.96 + math.random() * 0.08)
	s.RollOffMaxDistance = def.RollOffMaxDistance or 120
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.Looped = false
	local holder: Instance? = nil
	if typeof(at) == "Vector3" then
		local att = Instance.new("Attachment")
		att.Name = "RiftSound"
		att.WorldPosition = at
		att.Parent = terrain()
		s.Parent = att
		holder = att
	elseif typeof(at) == "Instance" and (at:IsA("BasePart") or at:IsA("Attachment")) then
		s.Parent = at
	else
		s.Parent = SoundService
	end
	s:Play()
	Debris:AddItem(holder or s, math.max(2, s.TimeLength > 0 and s.TimeLength / s.PlaybackSpeed + 0.5 or 6))
	return s
end

------------------------------------------------------------------------------------------
-- Damage numbers / floating text
------------------------------------------------------------------------------------------

local function newDamageEntry()
	local att = Instance.new("Attachment")
	att.Name = "RiftDamageNumber"
	local bb = Instance.new("BillboardGui")
	bb.Name = "Number"
	bb.Size = UDim2.fromOffset(160, 56)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 220
	bb.ResetOnSpawn = false
	bb.Adornee = att
	bb.Parent = att
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Fonts.Number
	label.TextScaled = true
	label.Parent = bb
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Parent = label
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 44
	limit.MinTextSize = 10
	limit.Parent = label
	return { Att = att, Gui = bb, Label = label, Stroke = stroke, Scale = scale, Token = 0 }
end

function EffectsController:_spawnNumber(pos: Vector3, text: string, color: Color3, strokeColor: Color3, size: number, crit: boolean)
	local entry
	local cap = Balance.Feel.MaxDamageNumbers
	if #dmgActive >= cap then
		entry = table.remove(dmgActive, 1)
	else
		entry = table.remove(dmgPool) or newDamageEntry()
	end
	entry.Token += 1
	local token = entry.Token
	table.insert(dmgActive, entry)
	entry.Att.WorldPosition = pos
	entry.Att.Parent = terrain()
	entry.Label.Text = text
	entry.Label.TextColor3 = color
	entry.Label.TextTransparency = 0
	entry.Stroke.Color = strokeColor
	entry.Stroke.Transparency = 0
	entry.Gui.Size = UDim2.fromOffset(math.floor(120 * size), math.floor(44 * size))
	entry.Label.Rotation = if crit then (math.random() - 0.5) * 16 else 0
	local dx = (math.random() - 0.5) * 2.4
	local rise = 2.6 + math.random() * 1.2
	local life = Balance.Feel.DamageNumberLifetime * (if crit then 1.35 else 1)
	entry.Gui.StudsOffsetWorldSpace = Vector3.new(dx, 1.2, 0)
	animate(life, function(alpha)
		if entry.Token ~= token then
			return false
		end
		local ease = 1 - (1 - alpha) ^ 3
		entry.Gui.StudsOffsetWorldSpace = Vector3.new(dx * (1 + alpha * 0.4), 1.2 + rise * ease, 0)
		local pop
		if alpha < 0.12 then
			pop = 0.4 + (alpha / 0.12) * (if crit then 1.0 else 0.75)
		elseif alpha < 0.25 then
			pop = (if crit then 1.4 else 1.15) - (alpha - 0.12) / 0.13 * (if crit then 0.4 else 0.15)
		else
			pop = 1
		end
		entry.Scale.Scale = pop
		local fade = if alpha > 0.6 then (alpha - 0.6) / 0.4 else 0
		entry.Label.TextTransparency = fade
		entry.Stroke.Transparency = fade
		return true
	end, function()
		if entry.Token ~= token then
			return
		end
		local idx = table.find(dmgActive, entry)
		if idx then
			table.remove(dmgActive, idx)
		end
		entry.Att.Parent = nil
		table.insert(dmgPool, entry)
	end)
end

function EffectsController:FloatText(pos: Vector3, text: string, color: Color3?, scale: number?)
	local c = color or Theme.Colors.Text
	self:_spawnNumber(pos, text, c, Util.Darken(c, 0.8), scale or 0.9, false)
end

function EffectsController:_onDamageNumber(data)
	if type(data) ~= "table" or typeof(data.Pos) ~= "Vector3" then
		return
	end
	if self:_settings().DamageNumbers == false then
		return
	end
	local kind = if type(data.Kind) == "string" then data.Kind else "Physical"
	local amount = tonumber(data.Amount) or 0
	local crit = data.Crit == true
	local style = Theme.DamageKinds[kind] or Theme.DamageKinds.Physical
	if crit and (kind == "Physical" or kind == "Ability") then
		style = Theme.DamageKinds.Crit
	end
	local amountText = if amount >= 10000 then Util.FormatNumber(amount) else tostring(math.floor(amount + 0.5))
	local text
	if kind == "Heal" then
		text = "+" .. amountText
	elseif kind == "Block" then
		text = if amount > 0 then "BLOCK " .. amountText else "BLOCK"
	elseif kind == "Dodge" then
		text = "DODGE"
	elseif kind == "Player" then
		text = "-" .. amountText
	else
		if amount <= 0 then
			text = "IMMUNE"
		else
			text = amountText .. (if crit then "!" else "")
		end
	end
	self:_spawnNumber(data.Pos, text, style.Color, style.Stroke, style.Size or 1, crit)
	if kind == "Player" and amount > 0 then
		local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		local frac = if hum and hum.MaxHealth > 0 then amount / hum.MaxHealth else 0.05
		if frac >= 0.08 or crit then
			self:Flash(Theme.Colors.Danger, math.clamp(frac * 1.6, 0.12, 0.45), 0.35)
		end
	end
end

------------------------------------------------------------------------------------------
-- Model helpers
------------------------------------------------------------------------------------------

local function modelRoot(model: any): BasePart?
	if typeof(model) ~= "Instance" then
		return nil
	end
	if model:IsA("BasePart") then
		return model
	end
	if model:IsA("Model") then
		local r = model:FindFirstChild("HumanoidRootPart")
		if r and r:IsA("BasePart") then
			return r
		end
		local pp = model.PrimaryPart
		if pp then
			return pp
		end
	end
	return nil
end

local function isLocalSource(model: any): boolean
	return model ~= nil and LocalPlayer.Character ~= nil and model == LocalPlayer.Character
end

local function weaponGlow(weaponId: any): Color3
	local def = Items.Get(weaponId)
	if def and def.Colors and typeof(def.Colors.Glow) == "Color3" then
		return def.Colors.Glow
	end
	return VIOLET
end

local function flashHighlight(model: any, color: Color3, time: number)
	if typeof(model) ~= "Instance" or not model:IsA("Model") or activeHighlights >= HIGHLIGHT_CAP then
		return
	end
	activeHighlights += 1
	local h = Instance.new("Highlight")
	h.FillColor = color
	h.OutlineColor = WHITE
	h.FillTransparency = 0.35
	h.OutlineTransparency = 0.2
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = model
	h.Parent = getFxFolder()
	TweenService:Create(h, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	task.delay(time, function()
		activeHighlights -= 1
		h:Destroy()
	end)
end

------------------------------------------------------------------------------------------
-- Projectiles (client visuals of server-simulated projectiles)
------------------------------------------------------------------------------------------

function EffectsController:_endProjectile(id: string)
	local p = projectiles[id]
	if not p then
		return
	end
	projectiles[id] = nil
	p.Alive = false
	if p.Part.Parent then
		local trail = p.Part:FindFirstChildOfClass("Trail")
		if trail then
			trail.Enabled = false
		end
		local part = p.Part
		task.delay(0.25, function()
			if part.Parent then
				releasePart(part)
			end
		end)
		part.Transparency = 1
	end
end

function EffectsController:_startProjectile(data, extra)
	local id = tostring(extra.Id or "")
	if id == "" then
		return
	end
	if projectiles[id] then
		self:_endProjectile(id)
	end
	local origin: Vector3 = data.Pos
	local vel: Vector3 = if typeof(data.Dir) == "Vector3" then data.Dir else Vector3.new(0, 0, -1)
	local speed = tonumber(extra.Speed) or vel.Magnitude
	if vel.Magnitude > 1e-3 then
		vel = vel.Unit * math.max(1, speed)
	end
	local color = if typeof(extra.Color) == "Color3" then extra.Color elseif extra.Team == "Enemy" then Balance.Boss.TelegraphColor else CYAN
	local size = math.clamp(tonumber(extra.Size) or 0.4, 0.15, 6)
	local part = acquirePart("Ball", color)
	part.Size = Vector3.one * size
	part.CFrame = CFrame.new(origin)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.35, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -size * 0.35, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(WHITE, color)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.LightEmission = 1
	trail.Lifetime = 0.18
	trail.FaceCamera = true
	trail.Parent = part
	if self:Quality() >= 0.7 then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 6 + size * 4
		light.Brightness = 1.5
		light.Parent = part
	end
	local p = {
		Part = part,
		Origin = origin,
		Velocity = vel,
		Gravity = tonumber(extra.Gravity) or 0,
		Lifetime = math.clamp(tonumber(extra.Lifetime) or 2, 0.05, 12),
		Start = os.clock(),
		Alive = true,
	}
	projectiles[id] = p
	animate(p.Lifetime + 0.3, function()
		if not p.Alive or projectiles[id] ~= p then
			return false
		end
		local t = os.clock() - p.Start
		local pos = p.Origin + p.Velocity * t + Vector3.new(0, -0.5 * p.Gravity * t * t, 0)
		local v = p.Velocity + Vector3.new(0, -p.Gravity * t, 0)
		if v.Magnitude > 1e-3 then
			part.CFrame = CFrame.lookAt(pos, pos + v)
		else
			part.CFrame = CFrame.new(pos)
		end
		return true
	end, function()
		if projectiles[id] == p then
			self:_endProjectile(id)
		end
	end)
end

------------------------------------------------------------------------------------------
-- CombatFX
------------------------------------------------------------------------------------------

function EffectsController:_heavyGlowOn(source: Instance, color: Color3, maxTime: number)
	self:_heavyGlowOff(source)
	local root = modelRoot(source)
	if not root then
		return
	end
	local att = Instance.new("Attachment")
	att.Name = "RiftHeavyGlow"
	att.Parent = root
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color, WHITE)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Lifetime = NumberRange.new(0.35, 0.6)
	e.Speed = NumberRange.new(-6, -3)
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.InAndOut
	e.Rate = 40 * self:Quality()
	e.Parent = att
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 8
	light.Brightness = 0
	light.Parent = att
	TweenService:Create(light, TweenInfo.new(maxTime * 0.8), { Brightness = 3 }):Play()
	heavyGlows[source] = { Att = att }
	Debris:AddItem(att, math.max(1, maxTime + 1))
end

function EffectsController:_heavyGlowOff(source: Instance)
	local g = heavyGlows[source]
	if g then
		heavyGlows[source] = nil
		if g.Att.Parent then
			g.Att:Destroy()
		end
	end
end

function EffectsController:_onSwing(data, extra, root: BasePart?)
	local source = data.Source
	local origin: Vector3 = if root then root.Position elseif typeof(data.Pos) == "Vector3" then data.Pos else Vector3.zero
	local dir: Vector3 = if typeof(data.Dir) == "Vector3" then data.Dir else (if root then root.CFrame.LookVector else Vector3.new(0, 0, -1))
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	flat = flat.Unit
	local color = weaponGlow(extra.WeaponId)
	if typeof(source) == "Instance" then
		self:_heavyGlowOff(source)
	end
	if extra.Ranged then
		local muzzle = origin + flat * 2 + Vector3.new(0, 0.6, 0)
		self:Sparks(muzzle, color, if extra.Heavy then 14 else 6, 14, 0.25, 0.25)
		lightFlash(muzzle, color, 3, 8, 0.15)
	else
		local def = Items.Get(extra.WeaponId)
		local range = (def and tonumber(def.Range)) or Balance.Player.UnarmedRange or 5
		local arcDeg = (def and tonumber(def.Arc)) or 100
		local index = tonumber(extra.Index) or 1
		local tilt = if extra.Heavy then 0 elseif extra.Finisher then 0 else (if index % 2 == 1 then 22 else -22)
		local width = if extra.Heavy then 2.6 elseif extra.Finisher then 2.0 else 1.3
		local cf = CFrame.lookAt(origin + Vector3.new(0, 0.4, 0), origin + Vector3.new(0, 0.4, 0) + flat)
		self:_arc(cf, range * 0.75, if extra.Heavy then math.max(arcDeg, 160) else arcDeg, color, tilt, width, if extra.Heavy then 0.32 else 0.22)
		if extra.Heavy and extra.Full then
			self:Ring(origin - Vector3.new(0, 2.5, 0), color, range, 0.4)
		end
	end
	if type(extra.Sound) == "string" then
		self:PlaySound(extra.Sound, root or origin)
	end
	if isLocalSource(source) and extra.Heavy then
		self:ShakeAt(nil, Balance.Feel.HeavyShake * 0.5, 0.2)
	end
end

function EffectsController:_onHit(data, extra, pos: Vector3)
	local crit = extra.Crit == true
	local kind = extra.DamageKind
	local color = if crit then Theme.DamageKinds.Crit.Color elseif kind == "Ability" then Theme.DamageKinds.Ability.Color else WHITE
	if kind == "Environment" then
		self:Sparks(pos - Vector3.new(0, 2.5, 0), Color3.fromRGB(160, 150, 140), 10, 10, 0.4, 0.5)
	else
		self:Sparks(pos, color, if crit then 22 else 10, if crit then 30 else 20, if crit then 0.45 else 0.3, 0.4)
		if crit then
			self:Burst(pos, color, 2.5)
		else
			lightFlash(pos, color, 2, 6, 0.15)
		end
		if typeof(data.Source) == "Instance" and (crit or (tonumber(extra.Amount) or 0) > 0) then
			flashHighlight(data.Source, if isLocalSource(data.Source) then Theme.Colors.Danger else WHITE, 0.18)
		end
	end
	if type(extra.Sound) == "string" then
		self:PlaySound(extra.Sound, pos)
	end
	if crit then
		self:PlaySound("Crit", pos)
	end
	local attackerLocal = isLocalSource(extra.Attacker)
	local victimLocal = isLocalSource(data.Source)
	if attackerLocal then
		self:ShakeAt(nil, if crit then Balance.Feel.CritShake else Balance.Feel.HitShake, 0.12)
	elseif victimLocal then
		self:ShakeAt(nil, if crit then Balance.Feel.CritShake * 1.2 else Balance.Feel.HitShake * 1.3, 0.16)
	end
end

local function flatDir(dir: any, fallback: Vector3): Vector3
	if typeof(dir) ~= "Vector3" then
		return fallback
	end
	local f = Vector3.new(dir.X, 0, dir.Z)
	if f.Magnitude < 1e-3 then
		return fallback
	end
	return f.Unit
end

function EffectsController:_onSpecial(data, extra, root: BasePart?, pos: Vector3)
	local kind = extra.Kind
	local color = weaponGlow(extra.WeaponId)
	local dir = flatDir(data.Dir, if root then root.CFrame.LookVector else Vector3.new(0, 0, -1))
	local origin = if root then root.Position else pos
	local range = tonumber(extra.Range) or 20
	local radius = tonumber(extra.Radius) or 6
	local duration = tonumber(extra.Duration) or 0
	local cf = CFrame.lookAt(origin, origin + dir)
	if type(extra.Sound) == "string" then
		self:PlaySound(extra.Sound, root or origin)
	end
	if kind == "Wave" then
		local wave = acquirePart("Block", color)
		wave.Size = Vector3.new(radius * 2, 2.4, 0.6)
		wave.CFrame = cf
		wave.Transparency = 0.15
		local t = math.clamp(range / 60, 0.25, 0.8)
		tweenPart(wave, TweenInfo.new(t, Enum.EasingStyle.Linear), { CFrame = cf + dir * range, Transparency = 0.85 })
		releaseAfter(wave, t + 0.05)
		self:_arc(cf, 3, 150, color, 0, 2.4, 0.3)
	elseif kind == "Lunge" then
		local endPos = if typeof(extra.EndPos) == "Vector3" then extra.EndPos else origin + dir * range
		self:_streak(origin, endPos, color, 1.2, 0.35)
		self:Burst(endPos, color, 3)
	elseif kind == "Whirlwind" then
		local spins = math.max(1, math.floor(duration / 0.25))
		for i = 0, spins - 1 do
			task.delay(i * 0.25, function()
				local r = modelRoot(data.Source)
				local c = if r then r.Position else origin
				self:_arc(CFrame.lookAt(c, c + (CFrame.Angles(0, i * 2.1, 0) * dir)), radius, 300, color, 0, 1.6, 0.25)
			end)
		end
	elseif kind == "Cleave" then
		self:_arc(cf, range, tonumber(extra.Angle) or 200, color, 0, 3.2, 0.35)
		self:Ring(origin - Vector3.new(0, 2.5, 0), color, range * 0.8, 0.35)
	elseif kind == "GroundSlam" then
		self:_column(origin - Vector3.new(0, 3, 0), color, 10, 3, 0.35)
	elseif kind == "Singularity" then
		local target = if typeof(extra.Target) == "Vector3" then extra.Target else origin + dir * math.min(range, 20)
		local core = acquirePart("Ball", Color3.fromRGB(20, 10, 40))
		core.Size = Vector3.one * 1
		core.CFrame = CFrame.new(target)
		core.Material = Enum.Material.Neon
		local life = math.max(0.6, duration)
		tweenPart(core, TweenInfo.new(life * 0.7, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 0.6 })
		task.delay(life * 0.7, function()
			if core.Parent then
				tweenPart(core, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.one * 0.1, Transparency = 1 })
				releaseAfter(core, 0.25)
			end
		end)
		self:Ring(target, color, radius, life)
	elseif kind == "Reap" then
		self:_arc(cf, radius, 340, color, 0, 2.8, 0.4)
	elseif kind == "Flurry" then
		local hits = math.max(1, math.floor(tonumber(extra.Hits) or 4))
		local step = if duration > 0 then duration / hits else 0.08
		for i = 1, hits do
			task.delay((i - 1) * step, function()
				local r = modelRoot(data.Source)
				local c = if r then r.Position else origin
				self:_arc(CFrame.lookAt(c, c + dir), range * 0.7, 80, color, (math.random() - 0.5) * 120, 1.1, 0.15)
			end)
		end
	elseif kind == "Impale" then
		self:_streak(origin + dir * 1.5, origin + dir * range, color, 1.4, 0.3)
		self:_streak(origin + dir * 1.5, origin + dir * range, WHITE, 0.4, 0.2)
	elseif kind == "Volley" then
		if typeof(extra.Target) == "Vector3" then
			self:Ring(extra.Target, color, radius, 0.6)
		end
	elseif kind == "Beam" then
		local endPos = origin + dir * range
		local beam = acquirePart("Cylinder", color)
		local len = (endPos - origin).Magnitude
		beam.Size = Vector3.new(len, 1.6, 1.6)
		beam.CFrame = CFrame.lookAt(origin:Lerp(endPos, 0.5), endPos) * CFrame.Angles(0, math.rad(90), 0)
		beam.Transparency = 0.2
		local life = math.max(0.3, duration)
		tweenPart(beam, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(len, 0.2, 0.2), Transparency = 0.9 })
		releaseAfter(beam, life + 0.05)
	elseif kind == "Overcharge" then
		self:_column(origin - Vector3.new(0, 3, 0), color, 12, 4, 0.6)
		self:Ring(origin - Vector3.new(0, 2.6, 0), color, 10, 0.5)
		if typeof(data.Source) == "Instance" then
			flashHighlight(data.Source, color, 0.6)
		end
	end
	self:Sparks(origin, color, 12, 18, 0.35, 0.4)
end

function EffectsController:_onSpecialHit(data, extra, pos: Vector3)
	local color = VIOLET
	local kind = extra.Kind
	local radius = tonumber(extra.Radius) or 4
	if typeof(extra.EndPos) == "Vector3" then
		self:_streak(pos, extra.EndPos, color, 1.4, 0.15)
		self:Sparks(extra.EndPos, color, 8, 14)
		return
	end
	if kind == "Volley" then
		self:_streak(pos + Vector3.new(0, 40, 0), pos, CYAN, 0.8, 0.2)
		self:Burst(pos, CYAN, math.max(2, radius))
		self:PlaySound("Explosion", pos)
	elseif kind == "Singularity" then
		self:Burst(pos, Color3.fromRGB(120, 60, 255), radius)
		self:Ring(pos, Color3.fromRGB(196, 181, 253), radius * 1.2, 0.4)
		self:PlaySound("Slam", pos)
		self:ShakeAt(pos, Balance.Feel.HeavyShake, 0.3)
	elseif kind == "GroundSlam" then
		self:Ring(pos - Vector3.new(0, 2.6, 0), color, radius, 0.45, 0.6)
		self:Sparks(pos - Vector3.new(0, 2.5, 0), Color3.fromRGB(170, 160, 150), 16, 18, 0.5, 0.7)
		self:PlaySound("Slam", pos)
		self:ShakeAt(pos, Balance.Feel.HeavyShake, 0.3)
	else
		self:Ring(pos - Vector3.new(0, 2.6, 0), color, radius, 0.3)
		self:Sparks(pos, color, 8, 16)
	end
	local _ = data
end

function EffectsController:_onDodge(data, extra, root: BasePart?, pos: Vector3)
	local endPos = if typeof(extra.EndPos) == "Vector3" then extra.EndPos else pos
	local color = CYAN
	local count = math.max(2, math.floor(4 * self:Quality() + 0.5))
	for i = 1, count do
		local a = (i - 1) / count
		local ghost = acquirePart("Block", color, Enum.Material.ForceField)
		ghost.Size = Vector3.new(2, 4.6, 1)
		local p = pos:Lerp(endPos, a)
		local look = if root then root.CFrame.LookVector else Vector3.new(0, 0, -1)
		ghost.CFrame = CFrame.lookAt(p, p + look)
		ghost.Transparency = 0.3 + a * 0.3
		local t = 0.35 + a * 0.1
		tweenPart(ghost, TweenInfo.new(t), { Transparency = 1 })
		releaseAfter(ghost, t + 0.05)
	end
	self:Sparks(pos - Vector3.new(0, 2.5, 0), color, 8, 10, 0.3, 0.4)
	if type(extra.Sound) == "string" then
		self:PlaySound(extra.Sound, pos)
	end
	local _ = data
end

function EffectsController:_onShield(source: Instance?, color: Color3, phase: string, radius: number?)
	if not source then
		return
	end
	local existing = shields[source]
	if phase == "Start" then
		if existing then
			existing.Part:Destroy()
			shields[source] = nil
		end
		local root = modelRoot(source)
		if not root then
			return
		end
		local sphere = Instance.new("Part")
		sphere.Name = "RiftShieldFX"
		sphere.Shape = Enum.PartType.Ball
		sphere.Material = Enum.Material.ForceField
		sphere.Color = color
		sphere.CanCollide = false
		sphere.CanQuery = false
		sphere.CanTouch = false
		sphere.Massless = true
		sphere.CastShadow = false
		sphere.Anchored = false
		sphere.Size = Vector3.one * 1
		sphere.Transparency = 1
		sphere.CFrame = root.CFrame
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = sphere
		weld.Parent = sphere
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10
		light.Brightness = 1.5
		light.Parent = sphere
		sphere.Parent = getFxFolder()
		TweenService:Create(sphere, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.one * 7, Transparency = 0.55 }):Play()
		shields[source] = { Part = sphere }
		Debris:AddItem(sphere, 30)
	elseif phase == "Hit" then
		if existing and existing.Part.Parent then
			local sphere = existing.Part
			sphere.Color = WHITE
			sphere.Size = Vector3.one * 7.8
			TweenService:Create(sphere, TweenInfo.new(0.18), { Size = Vector3.one * 7, Color = color }):Play()
		end
	else
		local center = if existing and existing.Part.Parent then existing.Part.Position else (modelRoot(source) and (modelRoot(source) :: BasePart).Position)
		if existing then
			shields[source] = nil
			if existing.Part.Parent then
				existing.Part:Destroy()
			end
		end
		if center then
			self:_shards(center, color, 10, 10, 0.8)
			if radius and radius > 0 then
				self:Ring(center - Vector3.new(0, 2.5, 0), color, radius, 0.45, 0.5)
			end
		end
	end
end

function EffectsController:_onCombatFX(data)
	if type(data) ~= "table" or type(data.Kind) ~= "string" then
		return
	end
	local kind = data.Kind
	if EVENT_KINDS[kind] then
		return
	end
	local extra = if type(data.Extra) == "table" then data.Extra else {}
	local root = modelRoot(data.Source)
	local pos: Vector3 = if typeof(data.Pos) == "Vector3" then data.Pos elseif root then root.Position else Vector3.zero
	if kind == "Swing" then
		self:_onSwing(data, extra, root)
	elseif kind == "HeavyCharge" then
		if typeof(data.Source) == "Instance" then
			self:_heavyGlowOn(data.Source, weaponGlow(extra.WeaponId), math.max(0.5, tonumber(extra.MaxCharge) or 1) + Balance.Heavy.MaxHoldTime)
		end
		if type(extra.Sound) == "string" then
			self:PlaySound(extra.Sound, root or pos)
		end
	elseif kind == "HeavyCancel" then
		if typeof(data.Source) == "Instance" then
			self:_heavyGlowOff(data.Source)
		end
	elseif kind == "Hit" then
		self:_onHit(data, extra, pos)
	elseif kind == "Special" then
		self:_onSpecial(data, extra, root, pos)
	elseif kind == "SpecialHit" then
		self:_onSpecialHit(data, extra, pos)
	elseif kind == "Dodge" then
		self:_onDodge(data, extra, root, pos)
	elseif kind == "PerfectDodge" then
		self:Ring(pos - Vector3.new(0, 2.5, 0), CYAN, 9, 0.4)
		self:Sparks(pos, CYAN, 18, 20)
		self:PlaySound(if type(extra.Sound) == "string" then extra.Sound else "Whoosh", pos)
		if isLocalSource(data.Source) then
			self:Flash(CYAN, 0.25, 0.3)
		end
	elseif kind == "Block" then
		local color = Theme.DamageKinds.Block.Color
		self:Sparks(pos, Color3.fromRGB(147, 197, 253), 10, 16, 0.3, 0.3)
		lightFlash(pos, Theme.Colors.Blue, 2, 8, 0.15)
		local hex = acquirePart("Cylinder", color, Enum.Material.ForceField)
		local look = if root then root.CFrame.LookVector else Vector3.new(0, 0, -1)
		hex.Size = Vector3.new(0.2, 5, 5)
		hex.CFrame = CFrame.lookAt(pos + look * 1.2, pos + look * 2) * CFrame.Angles(0, math.rad(90), 0)
		hex.Transparency = 0.3
		tweenPart(hex, TweenInfo.new(0.25), { Transparency = 1, Size = Vector3.new(0.2, 6, 6) })
		releaseAfter(hex, 0.3)
		self:PlaySound(if type(extra.Sound) == "string" then extra.Sound else "Block", pos)
	elseif kind == "PerfectBlock" then
		self:Ring(pos, WHITE, 8, 0.35, 0.5)
		self:Burst(pos, CYAN, 3)
		self:PlaySound(if type(extra.Sound) == "string" then extra.Sound else "PerfectBlock", pos)
		if isLocalSource(data.Source) then
			self:Flash(WHITE, 0.3, 0.25)
			self:ShakeAt(nil, Balance.Feel.HitShake, 0.15)
		end
	elseif kind == "GuardBreak" then
		self:_shards(pos, Theme.Colors.Blue, 8, 8, 0.6)
		self:Sparks(pos, Theme.Colors.Danger, 16, 20)
		self:PlaySound(if type(extra.Sound) == "string" then extra.Sound else "GuardBreak", pos)
		if isLocalSource(data.Source) then
			self:Flash(Theme.Colors.Danger, 0.3, 0.35)
			self:ShakeAt(nil, Balance.Feel.HeavyShake, 0.25)
		end
	elseif kind == "Shockwave" then
		local color = if typeof(extra.Color) == "Color3" then extra.Color else Color3.fromRGB(253, 186, 116)
		local radius = tonumber(extra.Radius) or 10
		self:Ring(pos + Vector3.new(0, -0.5, 0), color, radius, 0.45, 0.8)
		self:Ring(pos + Vector3.new(0, -0.3, 0), WHITE, radius * 0.6, 0.3, 0.3)
		self:Sparks(pos, Color3.fromRGB(170, 160, 150), 18, radius * 1.5, 0.5, 0.6)
		if type(extra.Sound) == "string" then
			self:PlaySound(extra.Sound, pos)
		end
		self:ShakeAt(pos, Balance.Feel.HeavyShake, 0.3)
	elseif kind == "Chain" then
		local pts = {}
		if type(extra.Points) == "table" then
			for _, p in ipairs(extra.Points) do
				if typeof(p) == "Vector3" then
					table.insert(pts, p)
				end
			end
		end
		if #pts >= 2 then
			self:_bolt(pts, Color3.fromRGB(125, 211, 252), 0.35, 0.25)
			for _, p in ipairs(pts) do
				self:Sparks(p, CYAN, 6, 14)
			end
		end
		if type(extra.Sound) == "string" then
			self:PlaySound(extra.Sound, pts[1] or pos)
		end
	elseif kind == "Echo" then
		local color = if typeof(extra.Color) == "Color3" then extra.Color else VIOLET
		local radius = tonumber(extra.Radius) or 5
		self:Burst(pos, color, radius * 0.6)
		self:Ring(pos - Vector3.new(0, 2, 0), color, radius, 0.35)
		if type(extra.Sound) == "string" then
			self:PlaySound(extra.Sound, pos)
		end
	elseif kind == "ShieldBreak" then
		self:_onShield(data.Source, CYAN, "End", tonumber(extra.Radius))
		self:PlaySound("Glitch", pos)
	elseif kind == "Projectile" then
		self:_startProjectile(data, extra)
	elseif kind == "ProjectileEnd" then
		local id = tostring(extra.Id or "")
		local p = projectiles[id]
		local color = if typeof(extra.Color) == "Color3" then extra.Color elseif p then p.Part.Color else CYAN
		self:_endProjectile(id)
		local explode = tonumber(extra.Explode) or 0
		if explode > 0 then
			self:Burst(pos, color, explode)
			self:Ring(pos, color, explode, 0.35)
			self:PlaySound("Explosion", pos)
			self:ShakeAt(pos, Balance.Feel.HeavyShake * 0.6, 0.25)
		elseif extra.Hit then
			self:Sparks(pos, color, 10, 16)
			self:PlaySound("ProjectileHit", pos)
		else
			self:Sparks(pos, color, 5, 8, 0.25, 0.3)
		end
	elseif kind == "ProjectileFreeze" then
		local id = tostring(extra.Id or "")
		local p = projectiles[id]
		if p then
			local part = p.Part
			p.Alive = false
			projectiles[id] = nil
			part.CFrame = CFrame.new(pos)
			part.Color = Color3.fromRGB(165, 243, 252)
			local trail = part:FindFirstChildOfClass("Trail")
			if trail then
				trail.Enabled = false
			end
			releaseAfter(part, math.clamp(tonumber(extra.Duration) or 2, 0.1, 15))
		end
	elseif kind == "Transform" then
		local color = if typeof(extra.Color) == "Color3" then extra.Color else VIOLET
		if extra.Phase == "End" then
			self:Burst(pos, color, 5)
			self:Sparks(pos, color, 24, 16, 0.4, 0.8)
		else
			self:_column(pos - Vector3.new(0, 3, 0), color, 40, 6, 0.9)
			self:Ring(pos - Vector3.new(0, 2.8, 0), color, 16, 0.6, 0.8)
			self:Burst(pos, color, 7)
			if typeof(data.Source) == "Instance" then
				flashHighlight(data.Source, color, 0.8)
			end
			if isLocalSource(data.Source) then
				self:Flash(color, 0.35, 0.6)
			end
			self:ShakeAt(pos, Balance.Feel.HeavyShake, 0.4)
		end
	elseif kind == "TransformPulse" then
		local color = if typeof(extra.Color) == "Color3" then extra.Color else VIOLET
		local radius = tonumber(extra.Radius) or 10
		self:Ring(pos - Vector3.new(0, 2.6, 0), color, radius, 0.5, 0.6)
		self:Sparks(pos, color, 10, radius)
	elseif kind == "BossRoar" then
		local radius = tonumber(extra.Radius) or 30
		self:Ring(pos - Vector3.new(0, 2, 0), Balance.Boss.TelegraphColor, radius, 0.7, 1)
		self:Ring(pos, WHITE, radius * 0.7, 0.5, 0.4)
		self:ShakeAt(pos, Balance.Feel.BossShake, 0.8)
	elseif kind == "Glitch" then
		local to = if typeof(extra.To) == "Vector3" then extra.To else nil
		self:Sparks(pos, Color3.fromRGB(236, 72, 153), 14, 18, 0.35, 0.35)
		self:Sparks(pos, CYAN, 10, 14, 0.3, 0.35)
		if to then
			self:_bolt({ pos, to + Vector3.new(0, 3, 0) }, CYAN, 0.25, 0.2)
			self:Burst(to + Vector3.new(0, 3, 0), Color3.fromRGB(236, 72, 153), 3)
		end
	elseif kind == "PropBreak" then
		-- AtmosphereService destructible prop broke (the server already played "PropBreak").
		local color = if typeof(extra.Color) == "Color3" then extra.Color else Color3.fromRGB(120, 110, 100)
		local size = if typeof(extra.Size) == "Vector3" then extra.Size.Magnitude elseif tonumber(extra.Size) then tonumber(extra.Size) :: number else 4
		self:_shards(pos, color, math.clamp(math.floor(size * 1.5), 6, 18), math.clamp(size * 2, 6, 24), 0.5)
		self:Sparks(pos, Color3.fromRGB(170, 160, 150), 12, 10, 0.4, 0.6)
	elseif kind == "Frostbite" then
		-- frozen_dimension: the local player stood still too long (server already played "FrostTick").
		local stacks = math.max(1, tonumber(extra.Stacks) or 1)
		local frost = Color3.fromRGB(165, 243, 252)
		self:Sparks(pos, frost, 6 + stacks * 4, 6, 0.3, 0.6)
		self:FloatText(pos + Vector3.new(0, 3, 0), "FROSTBITE x" .. tostring(stacks), frost, 0.8)
		if isLocalSource(data.Source) then
			self:Flash(frost, 0.12 + 0.06 * stacks, 0.5)
		end
	end
end

------------------------------------------------------------------------------------------
-- AbilityFX
------------------------------------------------------------------------------------------

function EffectsController:_gravityWell(caster: Instance, phase: string, pos: Vector3, def, rank: number)
	local well = gravityWells[caster]
	local radius = tonumber(Abilities.RankValue(def.Id, rank, "Radius")) or 14
	local color = def.Color
	local accent = def.SecondaryColor or WHITE
	if phase == "Pull" or not well then
		if well then
			for _, p in ipairs(well.Parts) do
				releasePart(p)
			end
		end
		local core = acquirePart("Ball", Color3.fromRGB(30, 20, 70))
		core.Size = Vector3.one * 0.5
		core.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
		tweenPart(core, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = Vector3.one * 3 })
		local ringA = acquirePart("Cylinder", color)
		ringA.Transparency = 0.5
		ringA.Size = Vector3.new(0.2, radius * 2, radius * 2)
		local ringB = acquirePart("Cylinder", accent)
		ringB.Transparency = 0.6
		ringB.Size = Vector3.new(0.2, radius * 1.4, radius * 1.4)
		well = { Parts = { core, ringA, ringB }, Center = pos, Tilt = 0, Token = (well and well.Token or 0) + 1 }
		gravityWells[caster] = well
		local token = well.Token
		local duration = (tonumber(Abilities.RankValue(def.Id, rank, "Duration")) or 2) + 1.5
		animate(duration, function(alpha)
			if gravityWells[caster] ~= well or well.Token ~= token then
				return false
			end
			local spin = os.clock() * 2.5
			local c = well.Center + Vector3.new(0, 0.3, 0)
			ringA.CFrame = CFrame.new(c) * CFrame.Angles(well.Tilt, spin, 0) * CFrame.Angles(0, 0, math.rad(90))
			ringB.CFrame = CFrame.new(c + Vector3.new(0, 0.2, 0)) * CFrame.Angles(-well.Tilt, -spin * 1.3, 0) * CFrame.Angles(0, 0, math.rad(90))
			if math.random() < 0.3 then
				local a = math.random() * math.pi * 2
				self:_streak(c + Vector3.new(math.cos(a), 0.5, math.sin(a)) * radius, c + Vector3.new(0, 2.5, 0), accent, 0.15, 0.2)
			end
			local _ = alpha
			return true
		end, function()
			if gravityWells[caster] == well then
				gravityWells[caster] = nil
				for _, p in ipairs(well.Parts) do
					if p.Parent then
						releasePart(p)
					end
				end
			end
		end)
	elseif phase == "Lift" then
		well.Tilt = math.rad(70)
		self:Sparks(well.Center, accent, 16, 10, 0.4, 0.8)
	elseif phase == "Slam" then
		gravityWells[caster] = nil
		local core = well.Parts[1]
		tweenPart(core, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.one * 0.1 })
		task.delay(0.2, function()
			for _, p in ipairs(well.Parts) do
				if p.Parent then
					releasePart(p)
				end
			end
		end)
		self:Ring(well.Center, color, radius * 1.3, 0.5, 0.8)
		self:Sparks(well.Center, Color3.fromRGB(170, 160, 150), 24, radius * 1.4, 0.6, 0.8)
		self:ShakeAt(well.Center, Balance.Feel.HeavyShake * 1.5, 0.4)
	end
end

function EffectsController:_freeze(caster: Instance, phase: string, pos: Vector3, def, rank: number)
	local radius = tonumber(Abilities.RankValue(def.Id, rank, "Radius")) or 16
	local duration = tonumber(Abilities.RankValue(def.Id, rank, "Duration")) or 3
	local color = def.Color or Color3.fromRGB(165, 243, 252)
	local dome = freezeDomes[caster]
	if phase == "Start" then
		if dome and dome.Part.Parent then
			releasePart(dome.Part)
		end
		local sphere = acquirePart("Ball", color, Enum.Material.ForceField)
		sphere.Size = Vector3.one
		sphere.CFrame = CFrame.new(pos)
		sphere.Transparency = 0.2
		tweenPart(sphere, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * radius * 2, Transparency = 0.55 })
		dome = { Part = sphere }
		freezeDomes[caster] = dome
		releaseAfter(sphere, duration + 2)
		local root = localRoot()
		if root and (root.Position - pos).Magnitude <= radius then
			self:Flash(Color3.fromRGB(207, 250, 254), 0.3, 0.6)
		end
		self:Sparks(pos, WHITE, 30, radius, 0.3, 1.2)
	else
		local center = pos
		if dome and dome.Part.Parent then
			center = dome.Part.Position
			tweenPart(dome.Part, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.one * 0.5, Transparency = 1 })
			releaseAfter(dome.Part, 0.25)
		end
		freezeDomes[caster] = nil
		self:_shards(center, color, 18, radius * 0.8, 0.9)
		self:Burst(center, WHITE, 4)
	end
end

function EffectsController:_onAbilityFX(data)
	if type(data) ~= "table" or type(data.Id) ~= "string" then
		return
	end
	local def = Abilities.Get(data.Id)
	if not def then
		return
	end
	local fxDef = def.FX or {}
	local phases = fxDef.Phases or { "Start" }
	local phase = if type(data.Phase) == "string" then data.Phase else phases[1]
	local rank = math.clamp(math.floor(tonumber(data.Rank) or 1), 1, def.MaxRank or 5)
	local caster: Instance? = if typeof(data.Caster) == "Instance" then data.Caster else nil
	local root = modelRoot(caster)
	local pos: Vector3 = if typeof(data.Pos) == "Vector3" then data.Pos elseif root then root.Position else Vector3.zero
	local color: Color3 = def.Color or VIOLET
	local accent: Color3 = def.SecondaryColor or WHITE
	local kind = fxDef.Kind
	local isFirst = phase == phases[1]
	local isLast = phase == phases[#phases]

	if isFirst and fxDef.StartSound then
		self:PlaySound(fxDef.StartSound, root or pos)
	elseif phase == "Hit" and fxDef.HitSound then
		self:PlaySound(fxDef.HitSound, root or pos)
	elseif isLast and fxDef.EndSound then
		self:PlaySound(fxDef.EndSound, pos)
	end
	local shake = tonumber(fxDef.Shake) or 0
	if shake > 0 and (isLast or #phases == 1) then
		self:ShakeAt(pos, shake, 0.3)
	end

	if kind == "Dash" then
		if phase == "Start" then
			local dir = flatDir(data.Dir, if root then root.CFrame.LookVector else Vector3.new(0, 0, -1))
			local dist = tonumber(Abilities.RankValue(def.Id, rank, "Distance")) or 24
			local dashExtra = if type(data.Extra) == "table" then data.Extra else {}
			local endPos: Vector3 = if typeof(dashExtra.EndPos) == "Vector3" then dashExtra.EndPos else pos + dir * dist
			self:Burst(pos, color, 3)
			self:Ring(pos - Vector3.new(0, 2.6, 0), color, 6, 0.35)
			self:_streak(pos, endPos, accent, 1.0, 0.3)
			self:_streak(pos, endPos, color, 2.2, 0.25)
			local ghosts = math.max(1, math.floor((tonumber(Abilities.RankValue(def.Id, rank, "AfterimageCount")) or 3) * self:Quality() + 0.5))
			for i = 1, ghosts do
				local a = i / (ghosts + 1)
				local ghost = acquirePart("Block", color, Enum.Material.ForceField)
				ghost.Size = Vector3.new(2, 4.6, 1)
				local p = pos:Lerp(endPos, a)
				ghost.CFrame = CFrame.lookAt(p, p + dir)
				ghost.Transparency = 0.25
				task.delay(a * 0.2, function()
					if ghost.Parent then
						tweenPart(ghost, TweenInfo.new(0.4), { Transparency = 1 })
						releaseAfter(ghost, 0.45)
					end
				end)
			end
		else
			self:Sparks(pos, accent, 18, 10, 0.3, 0.4)
			self:Ring(pos - Vector3.new(0, 2.6, 0), accent, 4, 0.25)
		end
	elseif kind == "Shield" then
		local radius = tonumber(Abilities.RankValue(def.Id, rank, "Radius")) or 0
		self:_onShield(caster, color, if phase == "Start" then "Start" elseif phase == "Hit" then "Hit" else "End", if phase == "End" then radius else nil)
		if phase == "Start" and caster then
			local duration = tonumber(Abilities.RankValue(def.Id, rank, "Duration")) or 6
			local entry = shields[caster]
			task.delay(duration + 1.5, function()
				if entry and shields[caster] == entry then
					self:_onShield(caster, color, "End", 0)
				end
			end)
		end
	elseif kind == "Explosion" then
		local radius = tonumber(Abilities.RankValue(def.Id, rank, "Radius")) or 10
		if phase == "Charge" then
			local delay = tonumber(Abilities.RankValue(def.Id, rank, "Delay")) or 0.7
			local ring = acquirePart("Cylinder", color)
			ring.Size = Vector3.new(0.15, radius * 2, radius * 2)
			ring.CFrame = CFrame.new(pos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
			ring.Transparency = 0.6
			local fill = acquirePart("Cylinder", accent)
			fill.Size = Vector3.new(0.18, 0.5, 0.5)
			fill.CFrame = ring.CFrame
			fill.Transparency = 0.4
			tweenPart(fill, TweenInfo.new(delay, Enum.EasingStyle.Linear), { Size = Vector3.new(0.18, radius * 2, radius * 2) })
			tweenPart(ring, TweenInfo.new(delay / 3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Transparency = 0.25 })
			releaseAfter(ring, delay + 0.1)
			releaseAfter(fill, delay + 0.1)
			self:_column(pos, color, 14, 0.8, delay)
		else
			self:Burst(pos, color, radius)
			self:Ring(pos, accent, radius * 1.2, 0.45, 0.6)
			lightFlash(pos + Vector3.new(0, 3, 0), WHITE, 8, radius * 3, 0.5)
			self:_shards(pos, Color3.fromRGB(60, 40, 50), 16, radius, 1)
			local scorch = acquirePart("Cylinder", Color3.fromRGB(25, 15, 20), Enum.Material.Slate)
			scorch.Size = Vector3.new(0.12, radius * 1.6, radius * 1.6)
			scorch.CFrame = CFrame.new(pos + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90))
			scorch.Transparency = 0.25
			local burn = tonumber(Abilities.RankValue(def.Id, rank, "BurnDuration")) or 3
			tweenPart(scorch, TweenInfo.new(burn, Enum.EasingStyle.Linear), { Transparency = 1 })
			releaseAfter(scorch, burn + 0.05)
			local lr = localRoot()
			if lr and (lr.Position - pos).Magnitude < radius * 1.5 then
				self:Flash(color, 0.2, 0.3)
			end
		end
	elseif kind == "Gravity" then
		if caster then
			self:_gravityWell(caster, phase, pos, def, rank)
		end
	elseif kind == "Clone" then
		if phase == "Spawn" then
			if caster then
				flashHighlight(caster, accent, 0.4)
			end
			self:Sparks(pos, Color3.fromRGB(40, 30, 60), 26, 10, 0.8, 0.9)
			self:Burst(pos, color, 3)
		elseif phase == "Attack" then
			local dir = flatDir(data.Dir, Vector3.new(0, 0, -1))
			self:_arc(CFrame.lookAt(pos, pos + dir), 5, 120, accent, (math.random() - 0.5) * 50, 1.4, 0.22)
		else
			self:Sparks(pos, accent, 24, 8, 0.4, 1)
			local explode = tonumber(Abilities.RankValue(def.Id, rank, "ExplodeDamage")) or 0
			if explode > 0 then
				self:Burst(pos, accent, 8)
				self:Ring(pos - Vector3.new(0, 2.5, 0), accent, 8, 0.35)
			end
		end
	elseif kind == "Freeze" then
		if caster then
			self:_freeze(caster, phase, pos, def, rank)
		end
	else
		self:Burst(pos, color, 4)
	end
end

------------------------------------------------------------------------------------------
-- Chest / interact
------------------------------------------------------------------------------------------

function EffectsController:_onChestOpened(data)
	if type(data) ~= "table" or typeof(data.Pos) ~= "Vector3" then
		return
	end
	local best, bestOrder = nil, 0
	if type(data.Items) == "table" then
		for _, item in ipairs(data.Items) do
			local r = type(item) == "table" and Rarities.Get(item.Rarity)
			if r and r.Order > bestOrder then
				best, bestOrder = r, r.Order
			end
		end
	end
	local color = if best then best.Glow else Theme.Colors.Shards
	local pos: Vector3 = data.Pos
	if not best then
		-- Shard-only drop (regular kills): a small sparkle, no beam.
		if (tonumber(data.Shards) or 0) > 0 then
			self:Sparks(pos + Vector3.new(0, 1.5, 0), color, 10, 10, 0.3, 0.6)
			self:PlaySound("Coin", pos)
		end
		return
	end
	self:Burst(pos + Vector3.new(0, 1.5, 0), color, 4 + bestOrder * 0.5)
	if best and best.BeamEffect then
		self:_column(pos, color, 40, 2.5, 2.5)
	else
		self:_column(pos, color, 14, 1.2, 1)
	end
	self:Sparks(pos + Vector3.new(0, 2, 0), color, 20 + bestOrder * 4, 18, 0.35, 1)
end

function EffectsController:_onInteract(data)
	if type(data) ~= "table" then
		return
	end
	local nc = self.Registry and self.Registry.NotificationController
	local text = if type(data.Text) == "string" then data.Text else ""
	local pos: Vector3? = if typeof(data.Pos) == "Vector3" then data.Pos else nil
	if data.Kind == "Discover" then
		if nc and nc.DiscoverBanner then
			nc:DiscoverBanner(text)
		end
	elseif data.Kind == "Secret" then
		if nc and nc.Banner then
			nc:Banner("SECRET FOUND", text, CYAN, 4)
		end
		if pos then
			self:Burst(pos, CYAN, 5)
		end
	elseif data.Kind == "Resource" then
		if pos then
			local harvested = string.sub(text, 1, 1) == "+"
			self:FloatText(pos + Vector3.new(0, 2, 0), text, if harvested then Theme.Colors.Success else Theme.Colors.TextDim, if harvested then 1.1 else 0.8)
			self:Sparks(pos, Theme.Colors.Shards, if harvested then 18 else 6, 12)
			if harvested and nc and nc.Push then
				nc:Push(text, "Success")
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function EffectsController:Init(registry)
	self.Registry = registry
end

function EffectsController:_buildFlashGui()
	local pg = LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "RiftScreenFlash"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = Theme.Layers.World
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local frame = Instance.new("Frame")
	frame.Name = "Flash"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = WHITE
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Parent = gui
	gui.Parent = pg
	flashGui = gui
	flashFrame = frame
end

function EffectsController:Start()
	getFxFolder()
	buildEmitterPool()
	self:_buildFlashGui()

	Net.Event("DamageNumber").OnClientEvent:Connect(function(data)
		self:_onDamageNumber(data)
	end)
	Net.Event("CombatFX").OnClientEvent:Connect(function(data)
		local ok, err = pcall(self._onCombatFX, self, data)
		if not ok then
			warn("[EffectsController] CombatFX error: " .. tostring(err))
		end
	end)
	Net.Event("AbilityFX").OnClientEvent:Connect(function(data)
		local ok, err = pcall(self._onAbilityFX, self, data)
		if not ok then
			warn("[EffectsController] AbilityFX error: " .. tostring(err))
		end
	end)
	Net.Event("ChestOpened").OnClientEvent:Connect(function(data)
		self:_onChestOpened(data)
	end)
	Net.Event("Interact").OnClientEvent:Connect(function(data)
		self:_onInteract(data)
	end)

	-- Clean per-source state when a character / model goes away.
	CollectionService:GetInstanceRemovedSignal("Enemy"):Connect(function(model)
		self:_heavyGlowOff(model)
		gravityWells[model] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		local char = player.Character
		if char then
			self:_heavyGlowOff(char)
			local s = shields[char]
			if s then
				shields[char] = nil
				if s.Part.Parent then
					s.Part:Destroy()
				end
			end
		end
	end)
	if flashGui == nil then
		warn("[EffectsController] screen flash GUI unavailable")
	end
end

return EffectsController
