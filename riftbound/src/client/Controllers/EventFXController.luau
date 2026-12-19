--[[
	EventFXController (client, Priority 40)
	Dimension event visuals (ARCHITECTURE §7, Config/Events Lighting / Visual / Sounds) and boss
	encounter screen effects (CLIENT_API "EventFXController").

	Remotes listened to:
	  DimensionEvent {Id, Phase = "Warn"|"Start"|"End", Duration, EndsAt}
	      Warn: warning pulse (vignette in the event colour, Sounds.Warn).
	      Start: lighting override through AtmosphereController:SetOverride(def.Lighting) (direct Lighting
	      tweens with restore when that controller is missing), camera-following event particles
	      (Visual.Particles: FloatingDebris / Embers / Snow / Static / Ash / VoidWind), screen effect
	      (Visual.ScreenEffect: RedVignette / FrostVignette / Glitch / HeatHaze / VoidVignette),
	      camera sway (Visual.CameraSway via CameraController:Shake), looped Sounds.Loop, ambient
	      void-storm lightning and corruption glitches. End: everything restored, Sounds.End.
	      A running event from the snapshot (ClientState.ActiveEvent) is applied on start.
	  CombatFX event kinds: "GravityPulseWarn", "GravityPulse", "MeteorWarn" (Pos, Extra={Radius, Time}),
	      "MeteorImpact", "CorruptionZone" (Pos, Extra={Radius, Lifetime}), "Lightning"
	      (Pos, Extra={Radius, Telegraph}), "WarmthSource" (Pos, Extra={Radius}), and BossService's
	      "BossWarning" (Pos, Extra={BossId, Time}: sky beam over the arrival point).
	  BossState: fight start / phase change screen pulses (the ActiveBoss data hand-off to ClientState is
	      EnemyFXController's).
	Fires nothing. Public methods: GetActiveEvent() -> eventId? (extra).
]]

local Lighting = game:GetService("Lighting")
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
local Events = require(Config:WaitForChild("Events"))
local Sounds = require(Config:WaitForChild("Sounds"))

local LocalPlayer = Players.LocalPlayer

local EventFXController = {
	Name = "EventFXController",
	Priority = 40,
}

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

local WHITE = Color3.new(1, 1, 1)
local METEOR_COLOR = Color3.fromRGB(251, 146, 60)
local TICK = 1 / 15

local PARTICLE_STYLES = {
	FloatingDebris = { Size = 0.5, Rate = 30, Speed = { 1, 3 }, Accel = Vector3.new(0, 2.5, 0), Life = { 4, 7 }, Rot = true, Emission = 0.2, Transparency = 0.15 },
	Embers = { Size = 0.22, Rate = 40, Speed = { 2, 5 }, Accel = Vector3.new(0, 3, 0), Life = { 2, 4 }, Emission = 1, Transparency = 0.1 },
	Snow = { Size = 0.25, Rate = 110, Speed = { 2, 4 }, Accel = Vector3.new(0.6, -6, 0.3), Life = { 4, 6 }, Emission = 0.4, Transparency = 0.05 },
	Static = { Size = 0.3, Rate = 50, Speed = { 0, 1 }, Accel = Vector3.zero, Life = { 0.1, 0.35 }, Emission = 1, Transparency = 0.2 },
	Ash = { Size = 0.28, Rate = 70, Speed = { 1, 3 }, Accel = Vector3.new(2, -4, 1), Life = { 3, 5 }, Emission = 0.6, Transparency = 0.15 },
	VoidWind = { Size = 0.35, Rate = 90, Speed = { 25, 40 }, Accel = Vector3.new(0, -2, 0), Life = { 0.8, 1.6 }, Emission = 0.8, Transparency = 0.25, Wind = true },
}

local VIGNETTES = {
	RedVignette = { Color = Color3.fromRGB(190, 18, 60), Strength = 0.55 },
	FrostVignette = { Color = Color3.fromRGB(224, 242, 254), Strength = 0.6, Pulse = 0.15 },
	Glitch = { Color = Color3.fromRGB(34, 211, 238), Strength = 0.35 },
	HeatHaze = { Color = Color3.fromRGB(234, 88, 12), Strength = 0.45, Pulse = 0.2 },
	VoidVignette = { Color = Color3.fromRGB(20, 6, 40), Strength = 0.85 },
}

local activeId: string? = nil
local activeDef: any = nil
local activeEndsAt = 0
local eventObjects = {} :: { Instance }
local loopSound: Sound? = nil
local emitterPart: Part? = nil
local emitter: ParticleEmitter? = nil
local gui: ScreenGui? = nil
local vignette: Frame? = nil
local glitchLayer: Frame? = nil
local vignetteBase = 0
local vignettePulse = 0
local nextSwayAt = 0
local nextGlitchAt = 0
local nextLightningAt = 0
local savedLighting: any = nil
local bossPhase: { [string]: number } = {}
local bossActive: { [string]: boolean } = {}
local fxFolder: Folder? = nil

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

local function tween(inst: Instance, t: number, props, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function newPart(shape: Enum.PartType, color: Color3, transparency: number, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Transparency = transparency
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = getFxFolder()
	return p
end

local function flatDisc(center: Vector3, radius: number, color: Color3, transparency: number): Part
	local p = newPart(Enum.PartType.Cylinder, color, transparency)
	p.Size = Vector3.new(0.12, radius * 2, radius * 2)
	p.CFrame = CFrame.new(center + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	return p
end

local function localRoot(): BasePart?
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function EventFXController:_fx()
	return self.Registry and self.Registry.EffectsController
end

function EventFXController:_sound(name: any, at: any)
	if type(name) ~= "string" then
		return
	end
	local fx = self:_fx()
	if fx and fx.PlaySound then
		fx:PlaySound(name, at)
	end
end

function EventFXController:_settings()
	local cs = self.Registry and self.Registry.ClientState
	if cs and cs.Get then
		local ok, s = pcall(cs.Get, cs, "Settings")
		if ok and type(s) == "table" then
			return s
		end
	end
	return { Sfx = 0.8, Music = 0.6, Graphics = "Auto" }
end

function EventFXController:_quality(): number
	local fx = self:_fx()
	if fx and fx.Quality then
		local ok, q = pcall(fx.Quality, fx)
		if ok and type(q) == "number" then
			return q
		end
	end
	return 0.7
end

function EventFXController:_shake(pos: Vector3?, intensity: number, duration: number?)
	local fx = self:_fx()
	if fx and fx.ShakeAt then
		fx:ShakeAt(pos, intensity, duration)
		return
	end
	local cam = self.Registry and self.Registry.CameraController
	if cam and cam.Shake then
		pcall(cam.Shake, cam, intensity, duration, pos)
	end
end

function EventFXController:_flash(color: Color3, intensity: number, duration: number)
	local fx = self:_fx()
	if fx and fx.Flash then
		fx:Flash(color, intensity, duration)
	end
end

function EventFXController:_serverNow(): number
	local cs = self.Registry and self.Registry.ClientState
	if cs and cs.ServerNow then
		local ok, t = pcall(cs.ServerNow, cs)
		if ok and type(t) == "number" then
			return t
		end
	end
	return workspace:GetServerTimeNow()
end

function EventFXController:GetActiveEvent(): string?
	return activeId
end

------------------------------------------------------------------------------------------
-- Screen layer (vignette + glitch bars)
------------------------------------------------------------------------------------------

function EventFXController:_buildGui()
	local pg = LocalPlayer:WaitForChild("PlayerGui")
	local g = Instance.new("ScreenGui")
	g.Name = "RiftEventScreen"
	g.IgnoreGuiInset = true
	g.ResetOnSpawn = false
	g.DisplayOrder = Theme.Layers.World + 1
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local v = Instance.new("Frame")
	v.Name = "Vignette"
	v.Size = UDim2.fromScale(1, 1)
	v.BackgroundTransparency = 1
	v.Active = false
	v.Parent = g
	-- Four edge strips with gradients toward the centre.
	local edges = {
		{ Pos = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 0.32), Rot = 90 },
		{ Pos = UDim2.fromScale(0, 0.68), Size = UDim2.fromScale(1, 0.32), Rot = -90 },
		{ Pos = UDim2.fromScale(0, 0), Size = UDim2.fromScale(0.26, 1), Rot = 0 },
		{ Pos = UDim2.fromScale(0.74, 0), Size = UDim2.fromScale(0.26, 1), Rot = 180 },
	}
	for i, e in ipairs(edges) do
		local f = Instance.new("Frame")
		f.Name = "Edge" .. i
		f.Position = e.Pos
		f.Size = e.Size
		f.BorderSizePixel = 0
		f.BackgroundColor3 = WHITE
		f.BackgroundTransparency = 1
		f.Active = false
		f.Parent = v
		local grad = Instance.new("UIGradient")
		grad.Rotation = e.Rot
		grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		grad.Parent = f
	end
	local glitch = Instance.new("Frame")
	glitch.Name = "Glitch"
	glitch.Size = UDim2.fromScale(1, 1)
	glitch.BackgroundTransparency = 1
	glitch.ClipsDescendants = true
	glitch.Active = false
	glitch.Parent = g
	g.Parent = pg
	gui = g
	vignette = v
	glitchLayer = glitch
	self:_setVignette(nil, 0, 0)
end

-- strength 0..1 (0 = hidden). Color nil keeps the current colour.
function EventFXController:_setVignette(color: Color3?, strength: number, time: number)
	local v = vignette
	if not v then
		return
	end
	vignetteBase = strength
	for _, f in ipairs(v:GetChildren()) do
		if f:IsA("Frame") then
			if color then
				tween(f, time, { BackgroundColor3 = color })
			end
			tween(f, math.max(0.05, time), { BackgroundTransparency = 1 - math.clamp(strength, 0, 1) })
		end
	end
end

function EventFXController:_pulseVignette(color: Color3, strength: number, time: number)
	local v = vignette
	if not v then
		return
	end
	for _, f in ipairs(v:GetChildren()) do
		if f:IsA("Frame") then
			local back = f.BackgroundColor3
			local backT = f.BackgroundTransparency
			f.BackgroundColor3 = color
			f.BackgroundTransparency = 1 - strength
			tween(f, time, { BackgroundColor3 = back, BackgroundTransparency = backT })
		end
	end
end

function EventFXController:_glitchBurst(color: Color3)
	local layer = glitchLayer
	if not layer then
		return
	end
	local n = math.random(3, 6)
	for _ = 1, n do
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = if math.random() < 0.5 then color else Color3.fromRGB(236, 72, 153)
		bar.BackgroundTransparency = 0.45 + math.random() * 0.3
		bar.Position = UDim2.fromScale(math.random() * 0.2 - 0.1, math.random())
		bar.Size = UDim2.new(1.2, 0, 0, math.random(2, 18))
		bar.Active = false
		bar.Parent = layer
		task.delay(0.05 + math.random() * 0.15, function()
			bar:Destroy()
		end)
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "RiftGlitchCC"
	cc.Saturation = 0.8
	cc.Contrast = 0.4
	cc.TintColor = if math.random() < 0.5 then Color3.fromRGB(200, 255, 255) else Color3.fromRGB(255, 200, 240)
	cc.Parent = Lighting
	tween(cc, 0.25, { Saturation = 0, Contrast = 0, TintColor = WHITE })
	task.delay(0.3, function()
		cc:Destroy()
	end)
end

------------------------------------------------------------------------------------------
-- Particles / sound
------------------------------------------------------------------------------------------

function EventFXController:_ensureEmitter()
	if emitterPart and emitterPart.Parent then
		return
	end
	local p = newPart(Enum.PartType.Block, WHITE, 1)
	p.Name = "RiftEventParticles"
	p.Size = Vector3.new(80, 2, 80)
	local e = Instance.new("ParticleEmitter")
	e.Name = "EventParticles"
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.LightInfluence = 0.1
	e.Parent = p
	emitterPart = p
	emitter = e
end

function EventFXController:_startParticles(visual)
	self:_ensureEmitter()
	local e = emitter :: ParticleEmitter
	local style = PARTICLE_STYLES[visual and visual.Particles or ""] or nil
	if not style then
		e.Rate = 0
		return
	end
	local color: Color3 = (visual and visual.ParticleColor) or WHITE
	e.Color = ColorSequence.new(color, Util.Lighten(color, 0.35))
	e.LightEmission = style.Emission
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, style.Size), NumberSequenceKeypoint.new(1, style.Size * 0.5) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, style.Transparency),
		NumberSequenceKeypoint.new(0.85, style.Transparency + 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Speed = NumberRange.new(style.Speed[1], style.Speed[2])
	e.Lifetime = NumberRange.new(style.Life[1], style.Life[2])
	e.Acceleration = style.Accel
	if style.Wind then
		e.EmissionDirection = Enum.NormalId.Right
		e.SpreadAngle = Vector2.new(10, 10)
	elseif style.Accel.Y < 0 then
		e.EmissionDirection = Enum.NormalId.Bottom
		e.SpreadAngle = Vector2.new(30, 30)
	else
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(60, 60)
	end
	if style.Rot then
		e.RotSpeed = NumberRange.new(-90, 90)
		e.Rotation = NumberRange.new(0, 360)
	else
		e.RotSpeed = NumberRange.new(0, 0)
	end
	e.Rate = style.Rate * self:_quality()
	local atm = self.Registry and self.Registry.AtmosphereController
	if atm and atm.SetAmbientScale then
		atm:SetAmbientScale(0.3)
	end
end

function EventFXController:_stopParticles()
	if emitter then
		emitter.Rate = 0
	end
	local atm = self.Registry and self.Registry.AtmosphereController
	if atm and atm.SetAmbientScale then
		atm:SetAmbientScale(1)
	end
end

function EventFXController:_startLoop(name: any)
	self:_stopLoop()
	local def = type(name) == "string" and Sounds.Get(name)
	if not def then
		return
	end
	local settings = self:_settings()
	local mult = if def.Group == "Ambient" then (tonumber(settings.Music) or 0.6) else (tonumber(settings.Sfx) or 0.8)
	local s = Instance.new("Sound")
	s.Name = "RiftEventLoop"
	s.SoundId = def.Id
	s.Looped = true
	s.PlaybackSpeed = def.PlaybackSpeed or 1
	s.Volume = 0
	s.Parent = SoundService
	s:Play()
	tween(s, 2, { Volume = (def.Volume or 0.5) * mult * 0.7 })
	loopSound = s
end

function EventFXController:_stopLoop()
	local s = loopSound
	loopSound = nil
	if s then
		tween(s, 2, { Volume = 0 })
		task.delay(2.1, function()
			s:Destroy()
		end)
	end
end

------------------------------------------------------------------------------------------
-- Lighting fallback (only when AtmosphereController is missing)
------------------------------------------------------------------------------------------

function EventFXController:_applyLighting(preset)
	local atm = self.Registry and self.Registry.AtmosphereController
	if atm and atm.SetOverride then
		atm:SetOverride(preset, if preset then preset.TransitionTime else 4)
		return
	end
	local t = (preset and preset.TransitionTime) or 4
	if preset then
		if not savedLighting then
			savedLighting = {
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
				FogColor = Lighting.FogColor,
				FogEnd = Lighting.FogEnd,
				Brightness = Lighting.Brightness,
			}
		end
		local props = {}
		for _, k in ipairs({ "Ambient", "OutdoorAmbient", "FogColor", "FogEnd", "Brightness" }) do
			if preset[k] ~= nil then
				props[k] = preset[k]
			end
		end
		tween(Lighting, t, props, Enum.EasingStyle.Sine)
	elseif savedLighting then
		tween(Lighting, t, savedLighting, Enum.EasingStyle.Sine)
		savedLighting = nil
	end
end

------------------------------------------------------------------------------------------
-- DimensionEvent
------------------------------------------------------------------------------------------

function EventFXController:_clearObjects()
	for _, inst in ipairs(eventObjects) do
		if inst.Parent then
			if inst:IsA("BasePart") then
				tween(inst, 0.8, { Transparency = 1 })
				task.delay(0.85, function()
					inst:Destroy()
				end)
			else
				inst:Destroy()
			end
		end
	end
	table.clear(eventObjects)
end

function EventFXController:_startEvent(id: string, endsAt: number, instant: boolean)
	local def = Events.Get(id)
	if not def then
		return
	end
	activeId = id
	activeDef = def
	activeEndsAt = endsAt
	local visual = def.Visual or {}
	self:_applyLighting(def.Lighting)
	self:_startParticles(visual)
	self:_startLoop(def.Sounds and def.Sounds.Loop)
	local vig = VIGNETTES[visual.ScreenEffect or ""]
	if vig then
		self:_setVignette(vig.Color, vig.Strength, if instant then 0.2 else 2.5)
		vignettePulse = vig.Pulse or 0
	else
		self:_setVignette(def.Color, 0.15, 2)
		vignettePulse = 0
	end
	local now = os.clock()
	nextSwayAt = now + 0.5
	local gi = visual.GlitchInterval
	nextGlitchAt = now + (if type(gi) == "table" then Util.RandomRange(gi) else 3)
	nextLightningAt = now + 3 + math.random() * 4
	if not instant then
		self:_sound(def.Sounds and def.Sounds.Start)
		self:_flash(def.Color, 0.35, 0.8)
		self:_shake(nil, 0.25, 0.6)
	end
end

function EventFXController:_endEvent(id: string?)
	local def = activeDef or Events.Get(id)
	activeId = nil
	activeDef = nil
	activeEndsAt = 0
	self:_applyLighting(nil)
	self:_stopParticles()
	self:_stopLoop()
	self:_setVignette(nil, 0, 2)
	vignettePulse = 0
	self:_clearObjects()
	if def then
		self:_sound(def.Sounds and def.Sounds.End)
	end
end

function EventFXController:_onDimensionEvent(data)
	if type(data) ~= "table" or type(data.Id) ~= "string" then
		return
	end
	local def = Events.Get(data.Id)
	if not def then
		return
	end
	local endsAt = tonumber(data.EndsAt) or (self:_serverNow() + (tonumber(data.Duration) or 0))
	if data.Phase == "Warn" then
		self:_sound(def.Sounds and def.Sounds.Warn)
		self:_pulseVignette(def.Color, 0.55, 1.6)
		local warnUntil = endsAt
		task.spawn(function()
			-- Gentle repeating pulses through the warning window.
			while self:_serverNow() < warnUntil - 0.5 and activeId ~= data.Id do
				task.wait(2.5)
				if activeId == data.Id or self:_serverNow() >= warnUntil - 0.5 then
					break
				end
				self:_pulseVignette(def.Color, 0.35, 1.4)
			end
		end)
	elseif data.Phase == "Start" then
		if activeId and activeId ~= data.Id then
			self:_endEvent(activeId)
		end
		self:_startEvent(data.Id, endsAt, false)
	elseif data.Phase == "End" then
		if activeId == data.Id or activeId == nil then
			self:_endEvent(data.Id)
		end
	end
end

------------------------------------------------------------------------------------------
-- Event CombatFX kinds
------------------------------------------------------------------------------------------

function EventFXController:_bolt(from: Vector3, to: Vector3, color: Color3, width: number)
	local segs = math.clamp(math.floor((to - from).Magnitude / 10), 4, 14)
	local prev = from
	for s = 1, segs do
		local target = from:Lerp(to, s / segs)
		if s < segs then
			target += Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 8
		end
		local d = target - prev
		local p = newPart(Enum.PartType.Block, color, 0)
		p.Size = Vector3.new(width, width, d.Magnitude)
		p.CFrame = CFrame.lookAt(prev + d / 2, target)
		tween(p, 0.35, { Transparency = 1, Size = Vector3.new(width * 0.2, width * 0.2, d.Magnitude) })
		task.delay(0.4, function()
			p:Destroy()
		end)
		prev = target
	end
end

function EventFXController:_meteorWarn(pos: Vector3, extra)
	local radius = math.clamp(tonumber(extra.Radius) or 10, 2, 60)
	local t = math.clamp(tonumber(extra.Time) or 2, 0.2, 10)
	local base = flatDisc(pos, radius, METEOR_COLOR, 0.75)
	local fill = flatDisc(pos + Vector3.new(0, 0.02, 0), 0.3, METEOR_COLOR, 0.4)
	tween(fill, t, { Size = Vector3.new(0.12, radius * 2, radius * 2) }, Enum.EasingStyle.Linear)
	local start = pos + Vector3.new(60, 180, 40)
	local rock = newPart(Enum.PartType.Ball, Color3.fromRGB(80, 40, 20), 0, Enum.Material.Basalt)
	rock.Size = Vector3.one * math.max(3, radius * 0.45)
	rock.CFrame = CFrame.new(start)
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, rock.Size.Y * 0.45, 0)
	att0.Parent = rock
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0, -rock.Size.Y * 0.45, 0)
	att1.Parent = rock
	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Color = ColorSequence.new(Color3.fromRGB(254, 240, 138), METEOR_COLOR)
	trail.Transparency = NumberSequence.new(0, 1)
	trail.LightEmission = 1
	trail.Lifetime = 0.6
	trail.FaceCamera = true
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Parent = rock
	local fire = Instance.new("ParticleEmitter")
	fire.Color = ColorSequence.new(Color3.fromRGB(254, 215, 170), METEOR_COLOR)
	fire.LightEmission = 1
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, rock.Size.Y * 0.5), NumberSequenceKeypoint.new(1, 0) })
	fire.Transparency = NumberSequence.new(0.1, 1)
	fire.Lifetime = NumberRange.new(0.3, 0.6)
	fire.Speed = NumberRange.new(2, 5)
	fire.Rate = 60 * self:_quality()
	fire.Parent = rock
	local light = Instance.new("PointLight")
	light.Color = METEOR_COLOR
	light.Range = 30
	light.Brightness = 3
	light.Parent = rock
	tween(rock, t, { CFrame = CFrame.new(pos) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	self:_sound("Meteor", start:Lerp(pos, 0.7))
	task.delay(t, function()
		base:Destroy()
		fill:Destroy()
		rock:Destroy()
	end)
end

function EventFXController:_meteorImpact(pos: Vector3, extra)
	local radius = math.clamp(tonumber(extra.Radius) or 10, 2, 60)
	local fx = self:_fx()
	if fx then
		if fx.Burst then
			fx:Burst(pos, METEOR_COLOR, radius)
		end
		if fx.Ring then
			fx:Ring(pos, Color3.fromRGB(254, 215, 170), radius * 1.4, 0.6, 0.8)
		end
		if fx.Sparks then
			fx:Sparks(pos + Vector3.new(0, 1, 0), Color3.fromRGB(120, 80, 60), 30, radius * 2, 0.8, 1.2)
		end
	end
	local scorch = flatDisc(pos, radius * 0.8, Color3.fromRGB(30, 15, 10), 0.2)
	scorch.Material = Enum.Material.Slate
	tween(scorch, 6, { Transparency = 1 }, Enum.EasingStyle.Linear)
	task.delay(6.1, function()
		scorch:Destroy()
	end)
	self:_sound("MeteorImpact", pos)
	self:_shake(pos, Balance.Feel.HeavyShake * 1.5, 0.5)
	local root = localRoot()
	if root and (root.Position - pos).Magnitude < radius * 2.5 then
		self:_flash(METEOR_COLOR, 0.35, 0.5)
	end
end

function EventFXController:_corruptionZone(pos: Vector3, extra)
	local radius = math.clamp(tonumber(extra.Radius) or 10, 2, 80)
	local life = math.clamp(tonumber(extra.Lifetime) or 8, 0.5, 120)
	local cyan = Color3.fromRGB(34, 211, 238)
	local pink = Color3.fromRGB(236, 72, 153)
	local disc = flatDisc(pos, radius, cyan, 0.55)
	local column = newPart(Enum.PartType.Cylinder, pink, 0.85, Enum.Material.ForceField)
	column.Size = Vector3.new(30, radius * 2, radius * 2)
	column.CFrame = CFrame.new(pos + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local att = Instance.new("Attachment")
	att.Parent = disc
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(cyan, pink)
	e.LightEmission = 1
	e.Size = NumberSequence.new(0.4, 0)
	e.Lifetime = NumberRange.new(0.2, 0.5)
	e.Speed = NumberRange.new(2, 8)
	e.SpreadAngle = Vector2.new(90, 90)
	e.Rate = 30 * self:_quality()
	e.Parent = att
	table.insert(eventObjects, disc)
	table.insert(eventObjects, column)
	local alive = true
	task.spawn(function()
		local t0 = os.clock()
		while alive and disc.Parent and os.clock() - t0 < life do
			disc.Color = if math.random() < 0.5 then cyan else pink
			disc.Transparency = 0.4 + math.random() * 0.3
			task.wait(0.08 + math.random() * 0.2)
		end
	end)
	self:_sound("Corruption", pos)
	task.delay(life, function()
		alive = false
		for _, p in ipairs({ disc, column }) do
			if p.Parent then
				tween(p, 0.4, { Transparency = 1 })
				task.delay(0.45, function()
					p:Destroy()
				end)
			end
		end
	end)
end

function EventFXController:_lightning(pos: Vector3, extra)
	local radius = math.clamp(tonumber(extra.Radius) or 6, 1, 40)
	local telegraph = math.clamp(tonumber(extra.Telegraph) or 0, 0, 6)
	local color = (activeDef and activeDef.Visual and activeDef.Visual.LightningColor) or Color3.fromRGB(192, 132, 252)
	local strike = function()
		self:_bolt(pos + Vector3.new(math.random(-20, 20), 220, math.random(-20, 20)), pos, color, 1.4)
		self:_bolt(pos + Vector3.new(0, 220, 0), pos, WHITE, 0.5)
		local fx = self:_fx()
		if fx then
			if fx.Burst then
				fx:Burst(pos, color, radius)
			end
			if fx.Ring then
				fx:Ring(pos, color, radius * 1.3, 0.4)
			end
		end
		self:_sound("Thunder", pos)
		self:_shake(pos, Balance.Feel.HeavyShake, 0.35)
		local root = localRoot()
		if root and (root.Position - pos).Magnitude < 120 then
			self:_flash(Util.Lighten(color, 0.6), 0.3, 0.25)
		end
	end
	if telegraph <= 0 then
		strike()
		return
	end
	local base = flatDisc(pos, radius, color, 0.7)
	local fill = flatDisc(pos + Vector3.new(0, 0.02, 0), 0.3, color, 0.35)
	tween(fill, telegraph, { Size = Vector3.new(0.12, radius * 2, radius * 2) }, Enum.EasingStyle.Linear)
	task.delay(telegraph, function()
		base:Destroy()
		fill:Destroy()
		strike()
	end)
end

function EventFXController:_warmthSource(pos: Vector3, extra)
	local radius = math.clamp(tonumber(extra.Radius) or 12, 2, 80)
	local warm = Color3.fromRGB(251, 146, 60)
	local core = newPart(Enum.PartType.Ball, warm, 0.05)
	core.Size = Vector3.one * 2.2
	core.CFrame = CFrame.new(pos + Vector3.new(0, 2.5, 0))
	local light = Instance.new("PointLight")
	light.Color = warm
	light.Range = math.min(60, radius * 1.4)
	light.Brightness = 2.5
	light.Shadows = false
	light.Parent = core
	local fire = Instance.new("ParticleEmitter")
	fire.Color = ColorSequence.new(Color3.fromRGB(254, 240, 138), warm)
	fire.LightEmission = 1
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	fire.Transparency = NumberSequence.new(0.15, 1)
	fire.Lifetime = NumberRange.new(0.5, 1)
	fire.Speed = NumberRange.new(2, 5)
	fire.Acceleration = Vector3.new(0, 6, 0)
	fire.SpreadAngle = Vector2.new(20, 20)
	fire.Rate = 30 * self:_quality()
	fire.Parent = core
	local ring = flatDisc(pos, radius, warm, 0.88)
	tween(core, 0.9, { Size = Vector3.one * 2.6 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	table.insert(eventObjects, core)
	table.insert(eventObjects, ring)
	local fx = self:_fx()
	if fx and fx.Burst then
		fx:Burst(pos + Vector3.new(0, 2.5, 0), warm, 4)
	end
	-- Safety cleanup if the event End never arrives (streaming / missed packet).
	task.delay(300, function()
		core:Destroy()
		ring:Destroy()
	end)
end

function EventFXController:_bossWarning(pos: Vector3, extra)
	local t = math.clamp(tonumber(extra.Time) or 20, 1, 90)
	local red = Theme.Colors.Danger
	local beam = newPart(Enum.PartType.Cylinder, red, 0.35)
	beam.Size = Vector3.new(600, 6, 6)
	beam.CFrame = CFrame.new(pos + Vector3.new(0, 300, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local light = Instance.new("PointLight")
	light.Color = red
	light.Range = 60
	light.Brightness = 4
	light.Parent = beam
	tween(beam, 1.2, { Size = Vector3.new(600, 10, 10), Transparency = 0.6 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	task.delay(t, function()
		tween(beam, 1, { Transparency = 1, Size = Vector3.new(600, 0.5, 0.5) })
		task.delay(1.05, function()
			beam:Destroy()
		end)
	end)
	self:_pulseVignette(red, 0.5, 2)
	self:_sound("BossRoar")
end

function EventFXController:_onCombatFX(data)
	if type(data) ~= "table" or not EVENT_KINDS[data.Kind] then
		return
	end
	local extra = if type(data.Extra) == "table" then data.Extra else {}
	local root = localRoot()
	local pos: Vector3? = if typeof(data.Pos) == "Vector3" then data.Pos elseif root then root.Position else nil
	if not pos then
		return
	end
	local kind = data.Kind
	local gravityColor = Color3.fromRGB(167, 139, 250)
	if kind == "GravityPulseWarn" then
		self:_pulseVignette(gravityColor, 0.45, 1.2)
		local fx = self:_fx()
		local at = if root then root.Position else pos
		if fx and fx.Sparks then
			fx:Sparks(at - Vector3.new(0, 2.5, 0), gravityColor, 20, 6, 0.4, 1.2)
		end
		self:_sound("GravityShift")
	elseif kind == "GravityPulse" then
		local at = if root then root.Position - Vector3.new(0, 2.8, 0) else pos
		local fx = self:_fx()
		if fx then
			if fx.Ring then
				fx:Ring(at, gravityColor, 18, 0.6, 0.6)
			end
			if fx.Sparks then
				fx:Sparks(at, gravityColor, 24, 20, 0.5, 0.8)
			end
		end
		self:_sound((activeDef and activeDef.Sounds and activeDef.Sounds.Pulse) or "GravityPulse")
		self:_shake(nil, Balance.Feel.HeavyShake, 0.5)
		self:_flash(gravityColor, 0.2, 0.4)
	elseif kind == "MeteorWarn" then
		self:_meteorWarn(pos, extra)
	elseif kind == "MeteorImpact" then
		self:_meteorImpact(pos, extra)
	elseif kind == "CorruptionZone" then
		self:_corruptionZone(pos, extra)
	elseif kind == "Lightning" then
		self:_lightning(pos, extra)
	elseif kind == "WarmthSource" then
		self:_warmthSource(pos, extra)
	elseif kind == "BossWarning" then
		self:_bossWarning(pos, extra)
	end
end

------------------------------------------------------------------------------------------
-- BossState screen effects
------------------------------------------------------------------------------------------

function EventFXController:_onBossState(data)
	if type(data) ~= "table" or type(data.BossId) ~= "string" then
		return
	end
	local id = data.BossId
	local phase = tonumber(data.Phase) or 1
	local red = Theme.Colors.Danger
	if data.Active == false then
		bossActive[id] = nil
		bossPhase[id] = nil
		return
	end
	if not bossActive[id] then
		bossActive[id] = true
		bossPhase[id] = phase
		self:_pulseVignette(red, 0.5, 1.5)
		return
	end
	local prev = bossPhase[id] or phase
	if phase > prev then
		self:_pulseVignette(red, 0.6, 1.8)
		self:_flash(red, 0.25, 0.5)
		local model = data.Model
		local mroot = typeof(model) == "Instance" and model:FindFirstChild("HumanoidRootPart")
		self:_shake(if mroot and mroot:IsA("BasePart") then mroot.Position else nil, Balance.Feel.BossShake * 0.6, 0.6)
	end
	bossPhase[id] = phase
end

------------------------------------------------------------------------------------------
-- Loop
------------------------------------------------------------------------------------------

function EventFXController:_tick()
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local p = emitterPart
	if cam and p then
		p.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 14, 0)) * CFrame.Angles(0, math.rad(20), 0)
	end
	if not activeDef then
		return
	end
	-- Missed End safety: clear once the event is well past its end time.
	if activeEndsAt > 0 and self:_serverNow() > activeEndsAt + 10 then
		self:_endEvent(activeId)
		return
	end
	local visual = activeDef.Visual or {}
	local sway = tonumber(visual.CameraSway) or 0
	if sway > 0 and now >= nextSwayAt then
		nextSwayAt = now + 1.2
		self:_shake(nil, sway * 0.08, 1.4)
	end
	if vignettePulse > 0 and vignette then
		local s = vignetteBase + math.sin(now * 2) * vignettePulse * 0.5
		for _, f in ipairs(vignette:GetChildren()) do
			if f:IsA("Frame") then
				f.BackgroundTransparency = 1 - math.clamp(s, 0, 1)
			end
		end
	end
	if visual.ScreenEffect == "Glitch" and now >= nextGlitchAt then
		local gi = visual.GlitchInterval
		nextGlitchAt = now + (if type(gi) == "table" then Util.RandomRange(gi) else 3)
		self:_glitchBurst(activeDef.Color)
		self:_sound(activeDef.Sounds and activeDef.Sounds.Glitch)
	end
	if activeId == "void_storm" and now >= nextLightningAt then
		nextLightningAt = now + 4 + math.random() * 6
		local color = visual.LightningColor or Color3.fromRGB(192, 132, 252)
		self:_flash(Util.Lighten(color, 0.4), 0.18, 0.35)
		task.delay(0.1, function()
			self:_flash(color, 0.12, 0.3)
		end)
		local root = localRoot()
		if root then
			local a = math.random() * math.pi * 2
			local far = root.Position + Vector3.new(math.cos(a) * 160, 0, math.sin(a) * 160)
			self:_bolt(far + Vector3.new(0, 240, 0), far, color, 2)
			self:_sound("Thunder", far)
		end
	end
end

function EventFXController:Init(registry)
	self.Registry = registry
end

function EventFXController:Start()
	getFxFolder()
	self:_buildGui()
	self:_ensureEmitter()

	Net.Event("DimensionEvent").OnClientEvent:Connect(function(data)
		local ok, err = pcall(self._onDimensionEvent, self, data)
		if not ok then
			warn("[EventFXController] DimensionEvent error: " .. tostring(err))
		end
	end)
	Net.Event("CombatFX").OnClientEvent:Connect(function(data)
		local ok, err = pcall(self._onCombatFX, self, data)
		if not ok then
			warn("[EventFXController] CombatFX error: " .. tostring(err))
		end
	end)
	Net.Event("BossState").OnClientEvent:Connect(function(data)
		self:_onBossState(data)
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= TICK then
			acc = 0
			local ok, err = pcall(self._tick, self)
			if not ok then
				warn("[EventFXController] " .. tostring(err))
			end
		end
	end)

	-- Apply an event that was already running when we joined.
	task.spawn(function()
		local cs = self.Registry and self.Registry.ClientState
		if not cs or not cs.WaitReady then
			return
		end
		pcall(cs.WaitReady, cs, 20)
		local ev = cs.ActiveEvent
		if activeId == nil and type(ev) == "table" and type(ev.Id) == "string" and ev.Phase ~= "Warn" then
			local endsAt = tonumber(ev.EndsAt) or 0
			if endsAt > self:_serverNow() then
				self:_startEvent(ev.Id, endsAt, true)
			end
		end
		if gui == nil then
			warn("[EventFXController] screen layer unavailable")
		end
	end)
end

return EventFXController
