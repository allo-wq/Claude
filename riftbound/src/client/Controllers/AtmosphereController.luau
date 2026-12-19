--[[
	AtmosphereController (client, Priority 35)
	Per-zone lighting, day/night shading, ambient particles and zone ambience (CLIENT_API
	"AtmosphereController").

	* Zone: Player attribute `Zone` (LootService sets it), fallback `Zones.FromPosition` of the
	  character every second. Lighting targets come from `Config.Zones[zone].Lighting`
	  {Ambient, OutdoorAmbient, FogColor, FogEnd, Tint, Saturation, Contrast}; Atmosphere / Bloom
	  values are derived from them. helix_labs (Underground) gets near-black outdoor light, short fog
	  and low environment lighting.
	* Day / night: the server drives Lighting.ClockTime (AtmosphereService); this controller only
	  reads it and darkens ambient / raises bloom at night so neon reads well.
	* Blending: one 20 Hz loop eases every value toward its target (no Tween fights between zone and
	  event changes). Events override through `SetOverride`.
	* Ambient particles: one emitter box that follows the camera (never per-part work), style per zone,
	  rate x graphics quality.
	* Ambient zone loop sounds (Zones[zone].Ambient {Sound, Volume}) crossfaded, x Settings.Music.
	* NeonFlicker-tagged parts flicker locally, throttled (8 Hz, rolling window), only near the camera.

	Public API (extras used by EventFXController; CLIENT_API lists no methods for this controller):
	  AtmosphereController:GetZone() -> string
	  AtmosphereController:SetOverride(preset?, transitionTime?)   Events LightingPreset (CONFIG_REFERENCE
	      "Config/Events"); nil restores the zone lighting over transitionTime.
	  AtmosphereController:SetAmbientScale(scale)                  multiplies the ambient particle rate
	      (EventFX lowers it while event particles run).
	Remotes: none (reads Player attribute Zone, Lighting.ClockTime, ClientState Settings).
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Zones = require(Config:WaitForChild("Zones"))
local Sounds = require(Config:WaitForChild("Sounds"))

local LocalPlayer = Players.LocalPlayer

local AtmosphereController = {
	Name = "AtmosphereController",
	Priority = 35,
}

local TICK = 1 / 20
local ZONE_BLEND_RATE = 0.9 -- per second (exponential approach)
local FLICKER_RANGE = 160
local FLICKER_TICK = 1 / 8
local FLICKER_WINDOW = 220
local EMITTER_FOLLOW_UP = 6
local SOUND_FADE = 2.5
local WHITE_TINT = Color3.new(1, 1, 1)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Fallback for "wilds" (outside every zone) and unknown zone ids.
local WILDS_LIGHTING = {
	Ambient = rgb(60, 60, 85),
	OutdoorAmbient = rgb(100, 100, 135),
	FogColor = rgb(40, 40, 60),
	FogEnd = 1200,
	Tint = rgb(240, 240, 255),
	Saturation = 0.05,
	Contrast = 0.06,
}

-- Ambient particle style per zone.
local PARTICLES = {
	haven = { Color = rgb(125, 211, 252), Rate = 10, Size = 0.18, Speed = 0.6, Accel = Vector3.new(0, 0.3, 0), Life = 6 },
	neon_city = { Color = rgb(236, 72, 153), Color2 = rgb(34, 211, 238), Rate = 14, Size = 0.14, Speed = 0.8, Accel = Vector3.new(0.4, -0.2, 0), Life = 5 },
	whisperwood = { Color = rgb(163, 230, 53), Color2 = rgb(74, 222, 128), Rate = 18, Size = 0.22, Speed = 0.5, Accel = Vector3.new(0, 0.5, 0), Life = 7 },
	ashen_wastes = { Color = rgb(120, 113, 108), Color2 = rgb(251, 146, 60), Rate = 26, Size = 0.2, Speed = 1.5, Accel = Vector3.new(1.5, -1.2, 0.4), Life = 5 },
	helix_labs = { Color = rgb(134, 239, 172), Rate = 8, Size = 0.12, Speed = 0.3, Accel = Vector3.new(0, 0.1, 0), Life = 6 },
	rift_crater = { Color = rgb(167, 139, 250), Color2 = rgb(34, 211, 238), Rate = 20, Size = 0.25, Speed = 0.8, Accel = Vector3.new(0, 1.2, 0), Life = 6 },
	fracture_ring = { Color = rgb(248, 113, 113), Color2 = rgb(251, 191, 36), Rate = 16, Size = 0.18, Speed = 1, Accel = Vector3.new(0, 0.8, 0), Life = 4 },
	wilds = { Color = rgb(148, 163, 184), Rate = 8, Size = 0.15, Speed = 0.6, Accel = Vector3.new(0.3, -0.1, 0), Life = 6 },
}

-- Numeric channels blended every tick.
local NUMBER_KEYS = {
	"FogEnd",
	"FogStart",
	"Brightness",
	"Saturation",
	"Contrast",
	"CCBrightness",
	"AtmDensity",
	"AtmHaze",
	"AtmGlare",
	"AtmOffset",
	"BloomIntensity",
	"BloomSize",
	"BloomThreshold",
	"EnvDiffuse",
	"EnvSpecular",
	"ExposureComp",
}
local COLOR_KEYS = { "Ambient", "OutdoorAmbient", "FogColor", "Tint", "AtmColor", "AtmDecay" }

local current: { [string]: any } = {}
local zoneId = "haven"
local overridePreset: any = nil
local overrideWeight = 0
local overrideTarget = 0
local overrideRate = 1
local ambientScale = 1

local cc: ColorCorrectionEffect? = nil
local atmosphere: Atmosphere? = nil
local bloom: BloomEffect? = nil
local emitterPart: Part? = nil
local emitter: ParticleEmitter? = nil
local zoneSounds: { [string]: Sound } = {}

local flickerParts = {} :: { BasePart }
local flickerIndex = 0
local flickering: { [BasePart]: boolean } = {}

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function AtmosphereController:_settings()
	local cs = self.Registry and self.Registry.ClientState
	if cs and cs.Get then
		local ok, s = pcall(cs.Get, cs, "Settings")
		if ok and type(s) == "table" then
			return s
		end
	end
	return { Music = 0.6, Graphics = "Auto" }
end

function AtmosphereController:_quality(): number
	local fx = self.Registry and self.Registry.EffectsController
	if fx and fx.Quality then
		local ok, q = pcall(fx.Quality, fx)
		if ok and type(q) == "number" then
			return q
		end
	end
	local g = self:_settings().Graphics
	return if g == "Low" then 0.35 elseif g == "High" then 1 else 0.7
end

local function scaleColor(c: Color3, s: number): Color3
	return Color3.new(math.clamp(c.R * s, 0, 1), math.clamp(c.G * s, 0, 1), math.clamp(c.B * s, 0, 1))
end

-- 0 at day, 1 at deep night, smooth ramps at dusk (17-19.5) and dawn (5-7).
local function nightFactor(clock: number): number
	if clock >= 19.5 or clock <= 5 then
		return 1
	elseif clock >= 17 then
		return (clock - 17) / 2.5
	elseif clock <= 7 then
		return 1 - (clock - 5) / 2
	end
	return 0
end

-- Full target for a zone (all channels), before night shading.
local function zoneTarget(id: string)
	local def = Zones.Get(id)
	local l = (def and def.Lighting) or WILDS_LIGHTING
	local underground = def and def.Underground == true
	local fog: Color3 = l.FogColor or WILDS_LIGHTING.FogColor
	local t = {
		Ambient = l.Ambient or WILDS_LIGHTING.Ambient,
		OutdoorAmbient = l.OutdoorAmbient or WILDS_LIGHTING.OutdoorAmbient,
		FogColor = fog,
		FogEnd = l.FogEnd or 1200,
		FogStart = 0,
		Brightness = 2,
		Tint = l.Tint or WHITE_TINT,
		Saturation = l.Saturation or 0,
		Contrast = l.Contrast or 0,
		CCBrightness = 0,
		AtmDensity = math.clamp(0.25 + (1 - math.clamp((l.FogEnd or 1200) / 1600, 0, 1)) * 0.2, 0.2, 0.5),
		AtmColor = Util.Lighten(fog, 0.35),
		AtmDecay = Util.Darken(fog, 0.2),
		AtmHaze = 1.2,
		AtmGlare = 0.2,
		AtmOffset = 0.05,
		BloomIntensity = 0.9,
		BloomSize = 24,
		BloomThreshold = 1.2,
		EnvDiffuse = 0.6,
		EnvSpecular = 0.6,
		ExposureComp = 0,
	}
	if underground then
		t.OutdoorAmbient = scaleColor(t.Ambient, 0.55)
		t.Brightness = 0.15
		t.FogStart = 10
		t.AtmDensity = 0.18
		t.AtmHaze = 0.4
		t.AtmGlare = 0
		t.EnvDiffuse = 0.15
		t.EnvSpecular = 0.3
		t.ExposureComp = -0.35
		t.BloomIntensity = 1.2
		t.BloomThreshold = 0.95
	end
	return t, underground
end


-- Applies an Events LightingPreset over a base target with weight w.
local function applyOverride(base, preset, w: number)
	if not preset or w <= 0 then
		return base
	end
	local t = table.clone(base)
	local function num(key: string, v: any)
		if type(v) == "number" then
			t[key] = Util.Lerp(base[key], v, w)
		end
	end
	local function col(key: string, v: any)
		if typeof(v) == "Color3" then
			t[key] = (base[key] :: Color3):Lerp(v, w)
		end
	end
	col("Ambient", preset.Ambient)
	col("OutdoorAmbient", preset.OutdoorAmbient)
	col("FogColor", preset.FogColor)
	num("FogEnd", preset.FogEnd)
	num("Brightness", preset.Brightness)
	local c = preset.ColorCorrection
	if type(c) == "table" then
		col("Tint", c.TintColor)
		num("Saturation", c.Saturation)
		num("Contrast", c.Contrast)
		num("CCBrightness", c.Brightness)
	end
	local a = preset.Atmosphere
	if type(a) == "table" then
		num("AtmDensity", a.Density)
		col("AtmColor", a.Color)
		col("AtmDecay", a.Decay)
		num("AtmHaze", a.Haze)
		num("AtmGlare", a.Glare)
		num("AtmOffset", a.Offset)
	end
	if typeof(preset.SkyTint) == "Color3" then
		t.AtmColor = (t.AtmColor :: Color3):Lerp(preset.SkyTint, w * 0.5)
	end
	local b = preset.Bloom
	if type(b) == "table" then
		num("BloomIntensity", b.Intensity)
		num("BloomSize", b.Size)
		num("BloomThreshold", b.Threshold)
	end
	return t
end

------------------------------------------------------------------------------------------
-- Effect instances
------------------------------------------------------------------------------------------

local function ensureEffects()
	if not cc or not cc.Parent then
		local e = Instance.new("ColorCorrectionEffect")
		e.Name = "RiftZoneColor"
		e.Parent = Lighting
		cc = e
	end
	if not atmosphere or not atmosphere.Parent then
		local existing = Lighting:FindFirstChildOfClass("Atmosphere")
		if existing then
			atmosphere = existing
		else
			local a = Instance.new("Atmosphere")
			a.Name = "RiftAtmosphere"
			a.Parent = Lighting
			atmosphere = a
		end
	end
	if not bloom or not bloom.Parent then
		local existing = Lighting:FindFirstChild("RiftBloom")
		if existing and existing:IsA("BloomEffect") then
			bloom = existing
		else
			local b = Instance.new("BloomEffect")
			b.Name = "RiftBloom"
			b.Parent = Lighting
			bloom = b
		end
	end
end

local function applyToLighting(v)
	ensureEffects()
	Lighting.Ambient = v.Ambient
	Lighting.OutdoorAmbient = v.OutdoorAmbient
	Lighting.FogColor = v.FogColor
	Lighting.FogEnd = v.FogEnd
	Lighting.FogStart = v.FogStart
	Lighting.Brightness = v.Brightness
	Lighting.EnvironmentDiffuseScale = v.EnvDiffuse
	Lighting.EnvironmentSpecularScale = v.EnvSpecular
	Lighting.ExposureCompensation = v.ExposureComp
	local c = cc :: ColorCorrectionEffect
	c.TintColor = v.Tint
	c.Saturation = v.Saturation
	c.Contrast = v.Contrast
	c.Brightness = v.CCBrightness
	local a = atmosphere :: Atmosphere
	a.Density = v.AtmDensity
	a.Color = v.AtmColor
	a.Decay = v.AtmDecay
	a.Haze = v.AtmHaze
	a.Glare = v.AtmGlare
	a.Offset = v.AtmOffset
	local b = bloom :: BloomEffect
	b.Intensity = v.BloomIntensity
	b.Size = v.BloomSize
	b.Threshold = v.BloomThreshold
end

------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------

function AtmosphereController:GetZone(): string
	return zoneId
end

function AtmosphereController:SetOverride(preset: any?, transitionTime: number?)
	local t = math.max(0.1, transitionTime or (type(preset) == "table" and tonumber(preset.TransitionTime)) or 3)
	if type(preset) == "table" then
		overridePreset = preset
		overrideTarget = 1
	else
		overrideTarget = 0
	end
	overrideRate = 1 / t
end

function AtmosphereController:SetAmbientScale(scale: number)
	ambientScale = math.clamp(tonumber(scale) or 1, 0, 2)
	self:_applyParticles()
end

------------------------------------------------------------------------------------------
-- Particles / sounds
------------------------------------------------------------------------------------------

function AtmosphereController:_buildEmitter()
	local folder = workspace:FindFirstChild("RiftClientFX")
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "RiftClientFX"
		f.Parent = workspace
		folder = f
	end
	local p = Instance.new("Part")
	p.Name = "RiftAmbientParticles"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(70, 24, 70)
	p.Parent = folder
	local e = Instance.new("ParticleEmitter")
	e.Name = "Ambient"
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.LightEmission = 0.7
	e.LightInfluence = 0.2
	e.SpreadAngle = Vector2.new(180, 180)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.35),
		NumberSequenceKeypoint.new(0.8, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = p
	emitterPart = p
	emitter = e
end

function AtmosphereController:_applyParticles()
	local e = emitter
	if not e then
		return
	end
	local style = PARTICLES[zoneId] or PARTICLES.wilds
	local c2 = style.Color2 or Util.Lighten(style.Color, 0.3)
	e.Color = ColorSequence.new(style.Color, c2)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, style.Size), NumberSequenceKeypoint.new(1, style.Size * 0.4) })
	e.Speed = NumberRange.new(style.Speed * 0.5, style.Speed)
	e.Acceleration = style.Accel
	e.Lifetime = NumberRange.new(style.Life * 0.6, style.Life)
	e.Rate = style.Rate * self:_quality() * ambientScale
end

function AtmosphereController:_zoneSound(id: string): Sound?
	local def = Zones.Get(id)
	local amb = def and def.Ambient
	if not amb or type(amb.Sound) ~= "string" then
		return nil
	end
	local existing = zoneSounds[id]
	if existing and existing.Parent then
		return existing
	end
	local sdef = Sounds.Get(amb.Sound)
	if not sdef then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "RiftZoneAmbient_" .. id
	s.SoundId = sdef.Id
	s.Looped = true
	s.PlaybackSpeed = sdef.PlaybackSpeed or 1
	s.Volume = 0
	s.Parent = SoundService
	zoneSounds[id] = s
	return s
end

function AtmosphereController:_updateSounds(instant: boolean?)
	local music = tonumber(self:_settings().Music) or 0.6
	local active = self:_zoneSound(zoneId)
	for id, s in pairs(zoneSounds) do
		local target = 0
		if s == active then
			local def = Zones.Get(id)
			target = ((def and def.Ambient and def.Ambient.Volume) or 0.1) * music
		end
		if target > 0 and not s.IsPlaying then
			s:Play()
		end
		local tw = TweenService:Create(s, TweenInfo.new(if instant then 0.1 else SOUND_FADE, Enum.EasingStyle.Sine), { Volume = target })
		tw:Play()
		if target <= 0 then
			tw.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and s.Volume <= 0.001 then
					s:Stop()
				end
			end)
		end
	end
end

------------------------------------------------------------------------------------------
-- Zone tracking
------------------------------------------------------------------------------------------

function AtmosphereController:_resolveZone(): string
	local attr = LocalPlayer:GetAttribute("Zone")
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return Zones.FromPosition(root.Position)
	end
	return zoneId
end

function AtmosphereController:_setZone(id: string)
	if id == zoneId then
		return
	end
	zoneId = id
	self:_applyParticles()
	self:_updateSounds(false)
end

------------------------------------------------------------------------------------------
-- NeonFlicker
------------------------------------------------------------------------------------------

local function addFlicker(inst: Instance)
	if inst:IsA("BasePart") and not table.find(flickerParts, inst) then
		table.insert(flickerParts, inst)
	end
end

local function removeFlicker(inst: Instance)
	local i = table.find(flickerParts, inst :: any)
	if i then
		table.remove(flickerParts, i)
	end
end

local function flicker(part: BasePart)
	if flickering[part] then
		return
	end
	flickering[part] = true
	local origT = part.Transparency
	local origM = part.Material
	local lights = {}
	for _, c in ipairs(part:GetChildren()) do
		if c:IsA("Light") and c.Enabled then
			table.insert(lights, c)
		end
	end
	task.spawn(function()
		local pulses = if math.random() < 0.35 then 2 else 1
		for _ = 1, pulses do
			if not part.Parent then
				break
			end
			part.Material = Enum.Material.SmoothPlastic
			part.Transparency = math.min(1, origT + 0.35)
			for _, l in ipairs(lights) do
				l.Enabled = false
			end
			task.wait(0.04 + math.random() * 0.12)
			part.Material = origM
			part.Transparency = origT
			for _, l in ipairs(lights) do
				l.Enabled = true
			end
			task.wait(0.05 + math.random() * 0.08)
		end
		flickering[part] = nil
	end)
end

local function flickerStep()
	local n = #flickerParts
	if n == 0 then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local count = math.min(n, FLICKER_WINDOW)
	for _ = 1, count do
		flickerIndex = flickerIndex % n + 1
		local part = flickerParts[flickerIndex]
		if part and part.Parent and (part.Position - camPos).Magnitude <= FLICKER_RANGE then
			if math.random() < 0.035 then
				flicker(part)
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Main loop
------------------------------------------------------------------------------------------

function AtmosphereController:_tick(dt: number)
	local id = self:_resolveZone()
	self:_setZone(id)

	-- Override weight.
	if overrideWeight ~= overrideTarget then
		local step = overrideRate * dt
		if overrideWeight < overrideTarget then
			overrideWeight = math.min(overrideTarget, overrideWeight + step)
		else
			overrideWeight = math.max(overrideTarget, overrideWeight - step)
		end
		if overrideWeight <= 0 and overrideTarget <= 0 then
			overridePreset = nil
		end
	end

	local base, underground = zoneTarget(zoneId)
	-- Night shading (surface only).
	if not underground then
		local n = nightFactor(Lighting.ClockTime)
		base.Ambient = scaleColor(base.Ambient, 1 - 0.2 * n)
		base.OutdoorAmbient = scaleColor(base.OutdoorAmbient, 1 - 0.35 * n)
		base.Brightness = Util.Lerp(2.2, 1.1, n)
		base.BloomIntensity = Util.Lerp(0.8, 1.25, n)
		base.BloomThreshold = Util.Lerp(1.3, 0.95, n)
		base.AtmGlare = Util.Lerp(0.3, 0, n)
	end
	local target = applyOverride(base, overridePreset, overrideWeight)

	local k = 1 - math.exp(-ZONE_BLEND_RATE * dt)
	if next(current) == nil then
		for key, v in pairs(target) do
			current[key] = v
		end
	else
		for _, key in ipairs(NUMBER_KEYS) do
			current[key] = Util.Lerp(current[key], target[key], k)
		end
		for _, key in ipairs(COLOR_KEYS) do
			current[key] = (current[key] :: Color3):Lerp(target[key], k)
		end
	end
	applyToLighting(current)

	-- Ambient emitter follows the camera.
	local cam = workspace.CurrentCamera
	local p = emitterPart
	if cam and p then
		p.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, EMITTER_FOLLOW_UP, 0))
	end
end

function AtmosphereController:Init(registry)
	self.Registry = registry
end

function AtmosphereController:Start()
	ensureEffects()
	self:_buildEmitter()
	zoneId = self:_resolveZone()
	self:_applyParticles()
	self:_updateSounds(true)

	for _, part in ipairs(CollectionService:GetTagged("NeonFlicker")) do
		addFlicker(part)
	end
	CollectionService:GetInstanceAddedSignal("NeonFlicker"):Connect(addFlicker)
	CollectionService:GetInstanceRemovedSignal("NeonFlicker"):Connect(removeFlicker)

	local cs = self.Registry and self.Registry.ClientState
	if cs and cs.OnChanged then
		pcall(cs.OnChanged, cs, "Settings", function()
			self:_applyParticles()
			self:_updateSounds(true)
		end)
	end

	local acc = 0
	local flickAcc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		flickAcc += dt
		if acc >= TICK then
			local step = acc
			acc = 0
			local ok, err = pcall(self._tick, self, step)
			if not ok then
				warn("[AtmosphereController] " .. tostring(err))
			end
		end
		if flickAcc >= FLICKER_TICK then
			flickAcc = 0
			flickerStep()
		end
	end)
end

return AtmosphereController
