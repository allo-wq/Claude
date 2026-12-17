--[[
	Modules/Progression/Feedback
	Server-side feedback helpers shared by the progression / economy services (group P):
	Notify payloads, built-in sounds from Config.Sounds and short world FX built from parts.

	Feedback.Notify(player, text, kind?, rarity?, duration?)
	Feedback.NotifyAll(text, kind?, rarity?, duration?, except?)
	Feedback.PlaySound(name, parentOrPosition, volumeScale?) -> Sound?
	Feedback.FXFolder() -> Folder                    workspace.RiftFX (created on demand)
	Feedback.LevelUpFX(character, color?)            light column + ring + sparks
	Feedback.Burst(position, color, size?, count?)   expanding neon sphere + particle burst
	Feedback.Ring(position, color, radius?, time?)   expanding flat shockwave ring
	Feedback.Pillar(position, color, height?, time?, label?) loot beam pillar
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Riftbound")
local Net = require(Shared:WaitForChild("Net"))
local Sounds = require(Shared:WaitForChild("Config"):WaitForChild("Sounds"))
local Theme = require(Shared:WaitForChild("Config"):WaitForChild("Theme"))

local Feedback = {}

local fxFolder: Folder? = nil

function Feedback.FXFolder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local existing = workspace:FindFirstChild("RiftFX")
	if existing and existing:IsA("Folder") then
		fxFolder = existing
	else
		local f = Instance.new("Folder")
		f.Name = "RiftFX"
		f.Parent = workspace
		fxFolder = f
	end
	return fxFolder :: Folder
end

local function notifyPayload(text: string, kind: string?, rarity: string?, duration: number?)
	local k = kind or "Info"
	return {
		Text = text,
		Kind = k,
		Rarity = rarity,
		Duration = duration or (Theme.NotifyDuration and Theme.NotifyDuration[k]) or 4,
	}
end

function Feedback.Notify(player: Player, text: string, kind: string?, rarity: string?, duration: number?)
	if not player or player.Parent ~= Players then
		return
	end
	Net.FireClient(player, "Notify", notifyPayload(text, kind, rarity, duration))
end

function Feedback.NotifyAll(text: string, kind: string?, rarity: string?, duration: number?, except: Player?)
	local payload = notifyPayload(text, kind, rarity, duration)
	if except then
		Net.FireAllExcept(except, "Notify", payload)
	else
		Net.FireAll("Notify", payload)
	end
end

-- Plays a Config.Sounds entry at a part/attachment or a world position. Returns the Sound.
function Feedback.PlaySound(name: string, at: any, volumeScale: number?): Sound?
	local def = Sounds.Get(name)
	if not def then
		return nil
	end
	local parent: Instance
	local holder: BasePart? = nil
	if typeof(at) == "Vector3" then
		local p = Instance.new("Part")
		p.Name = "SoundAnchor"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.CFrame = CFrame.new(at)
		p.Parent = Feedback.FXFolder()
		holder = p
		parent = p
	elseif typeof(at) == "Instance" then
		parent = at
	else
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = def.Id
	s.Volume = (def.Volume or 0.5) * (volumeScale or 1)
	s.PlaybackSpeed = def.PlaybackSpeed or 1
	s.RollOffMaxDistance = def.RollOffMaxDistance or 120
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.Looped = false
	s.Parent = parent
	s:Play()
	Debris:AddItem(holder or s, 8)
	return s
end

local function fxPart(shape: Enum.PartType?, color: Color3, size: Vector3, cf: CFrame, transparency: number?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Transparency = transparency or 0
	p.Parent = Feedback.FXFolder()
	return p
end

local function burstEmitter(parent: Instance, color: Color3, count: number, speed: number, size: number, lifetime: number)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Drag = 2
	e.Parent = parent
	e:Emit(count)
	return e
end

-- Expanding flat ring (cylinder lying on the ground).
function Feedback.Ring(position: Vector3, color: Color3, radius: number?, time: number?)
	local r = radius or 10
	local t = time or 0.6
	local ring = fxPart(Enum.PartType.Cylinder, color, Vector3.new(0.3, 2, 2), CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)), 0.15)
	TweenService:Create(ring, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, r * 2, r * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, t + 0.1)
end

-- Expanding neon sphere + sparks.
function Feedback.Burst(position: Vector3, color: Color3, size: number?, count: number?)
	local s = size or 6
	local ball = fxPart(Enum.PartType.Ball, color, Vector3.new(1, 1, 1), CFrame.new(position), 0.1)
	TweenService:Create(ball, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(s, s, s),
		Transparency = 1,
	}):Play()
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = s * 2.5
	light.Brightness = 4
	light.Parent = ball
	TweenService:Create(light, TweenInfo.new(0.45), { Brightness = 0 }):Play()
	burstEmitter(ball, color, count or 24, s * 3, 0.45, 0.9)
	Debris:AddItem(ball, 1.2)
end

-- Vertical beam of light, optionally labelled (used for rare loot drops).
function Feedback.Pillar(position: Vector3, color: Color3, height: number?, time: number?, label: string?)
	local h = height or 40
	local t = time or 4
	local pillar = fxPart(Enum.PartType.Cylinder, color, Vector3.new(h, 0.2, 0.2), CFrame.new(position + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), 0.25)
	TweenService:Create(pillar, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.new(h, 1.6, 1.6),
	}):Play()
	local core = fxPart(Enum.PartType.Ball, color, Vector3.new(1.6, 1.6, 1.6), CFrame.new(position + Vector3.new(0, 1.2, 0)), 0)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 18
	light.Brightness = 3
	light.Parent = core
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Color = ColorSequence.new(color)
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Lifetime = NumberRange.new(0.8, 1.4)
	sparkle.Speed = NumberRange.new(4, 9)
	sparkle.SpreadAngle = Vector2.new(25, 25)
	sparkle.EmissionDirection = Enum.NormalId.Top
	sparkle.Rate = 30
	sparkle.Parent = core
	if label then
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(220, 40)
		gui.StudsOffset = Vector3.new(0, 3.5, 0)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 120
		gui.LightInfluence = 0
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.GothamBold
		text.TextScaled = true
		text.TextColor3 = color
		text.TextStrokeTransparency = 0.3
		text.Text = label
		text.Parent = gui
		gui.Parent = core
	end
	task.delay(t - 0.6, function()
		if pillar.Parent then
			TweenService:Create(pillar, TweenInfo.new(0.6), { Transparency = 1, Size = Vector3.new(h, 0.1, 0.1) }):Play()
		end
		if core.Parent then
			sparkle.Enabled = false
			TweenService:Create(core, TweenInfo.new(0.6), { Transparency = 1, Size = Vector3.new(0.1, 0.1, 0.1) }):Play()
			TweenService:Create(light, TweenInfo.new(0.6), { Brightness = 0 }):Play()
		end
	end)
	Debris:AddItem(pillar, t + 0.2)
	Debris:AddItem(core, t + 0.2)
end

-- Column of light rising around the character, a ground ring and sparks.
function Feedback.LevelUpFX(character: Model, color: Color3?)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local c = color or Color3.fromRGB(251, 191, 36)
	local feet = root.Position - Vector3.new(0, 3, 0)
	local column = fxPart(Enum.PartType.Cylinder, c, Vector3.new(1, 6, 6), CFrame.new(feet) * CFrame.Angles(0, 0, math.rad(90)), 0.35)
	TweenService:Create(column, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(26, 3, 3),
		CFrame = CFrame.new(feet + Vector3.new(0, 13, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 1,
	}):Play()
	Debris:AddItem(column, 1)
	Feedback.Ring(feet + Vector3.new(0, 0.2, 0), c, 14, 0.7)
	local att = Instance.new("Attachment")
	att.Parent = root
	burstEmitter(att, c, 40, 18, 0.5, 1.2)
	Debris:AddItem(att, 1.5)
end

return Feedback
