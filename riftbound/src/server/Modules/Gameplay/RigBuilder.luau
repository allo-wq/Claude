--[[
	Modules/Gameplay/RigBuilder (server)
	Builds enemy and boss rigs from a RigSpec (CONFIG_REFERENCE "Config/Enemies" RigSpec).

	RigBuilder.Build(spec, name) -> Model
	RigBuilder.BuildBoss(spec, name) -> Model          same rig, plus a stronger aura light and
	                                                   a Highlight-free glow ring under the boss
	RigBuilder.Place(model, parent, cframe)            parents the rig, pivots it and makes the
	                                                   server the network owner (SetNetworkOwner(nil))
	RigBuilder.GroundOffset(model) -> number           HRP centre height above the ground

	Rig layout
	  * Invisible "HumanoidRootPart" (2 x 2 x 1 times Scale), the model's PrimaryPart.
	  * Humanoid: HipHeight = spec.HipHeight * Scale, DisplayDistanceType None,
	    BreakJointsOnDeath false, RequiresNeck false, no climbing / swimming states.
	  * Every RigPart is built with Util.NewShapePart, size and offset position multiplied by
	    Scale, massless and non-colliding (CanQuery stays on so hitboxes can find the rig).
	  * Parts sharing a Group are welded to the first part of that Group; the first part of each
	    Group (except "Root") is joined to the HRP by a Motor6D named after the Group and parented
	    to the HRP, so code can animate it through Motor6D.C0. "Root" parts weld straight to the HRP.
	  * Eyes: Neon balls welded into the Head group (or the HRP when there is no Head group).
	  * PointLight (spec.Light) in the HRP, optional ParticleEmitter (spec.Particles) on an
	    Attachment in the HRP.
	  * Model attributes: Body, RigScale.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Util = require(Shared:WaitForChild("Util"))

local RigBuilder = {}

local function cosmetic(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true
	part.Massless = true
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function weld(part0: BasePart, part1: BasePart, name: string?)
	local w = Instance.new("WeldConstraint")
	w.Name = name or "RigWeld"
	w.Part0 = part0
	w.Part1 = part1
	w.Parent = part1
	return w
end

local function newHumanoid(spec, scale: number): Humanoid
	local hum = Instance.new("Humanoid")
	hum.HipHeight = (spec.HipHeight or 2) * scale
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	hum.AutoJumpEnabled = false
	hum.UseJumpPower = true
	hum.JumpPower = 40
	hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	if spec.Body == "Floating" then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
	return hum
end

local function build(spec, name: string, isBoss: boolean): Model
	spec = spec or {}
	local scale = tonumber(spec.Scale) or 1
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Body", spec.Body or "Biped")
	model:SetAttribute("RigScale", scale)

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1) * scale
	hrp.Transparency = 1
	hrp.CanCollide = true
	hrp.CanQuery = true
	hrp.CanTouch = true
	hrp.Anchored = false
	hrp.CastShadow = false
	hrp.CFrame = CFrame.new()
	hrp.Parent = model
	model.PrimaryPart = hrp

	local hum = newHumanoid(spec, scale)

	local groupFirst: { [string]: BasePart } = {}
	local origin = hrp.CFrame
	for index, rp in ipairs(spec.Parts or {}) do
		local part = Util.NewShapePart(rp.Shape or "Block")
		part.Name = rp.Name or ("Part" .. index)
		part.Size = (rp.Size or Vector3.new(1, 1, 1)) * scale
		part.Color = rp.Color or Color3.fromRGB(120, 120, 130)
		part.Material = rp.Material or Enum.Material.SmoothPlastic
		part.Transparency = rp.Transparency or 0
		cosmetic(part)
		if part.Material == Enum.Material.Neon then
			part.CastShadow = false
		end
		part.CFrame = origin * Util.ScaledOffsetToCFrame(rp.Offset, scale)
		part.Parent = model
		local group = rp.Group or "Root"
		if group == "Root" then
			weld(hrp, part)
		else
			local first = groupFirst[group]
			if first then
				weld(first, part)
			else
				groupFirst[group] = part
				local motor = Instance.new("Motor6D")
				motor.Name = group
				motor.Part0 = hrp
				motor.Part1 = part
				motor.C0 = origin:ToObjectSpace(part.CFrame)
				motor.C1 = CFrame.identity
				motor.Parent = hrp
			end
		end
	end

	-- Eyes (welded into the Head group).
	local eyes = spec.Eyes
	if eyes and eyes.Positions then
		local anchor = groupFirst.Head or hrp
		local size = (eyes.Size or 0.22) * scale
		for i, pos in ipairs(eyes.Positions) do
			local eye = Instance.new("Part")
			eye.Name = "Eye" .. i
			eye.Shape = Enum.PartType.Ball
			eye.Size = Vector3.new(size, size, size)
			eye.Color = eyes.Color or Color3.fromRGB(255, 80, 80)
			eye.Material = Enum.Material.Neon
			cosmetic(eye)
			eye.CastShadow = false
			eye.CanQuery = false
			eye.CFrame = origin * CFrame.new((pos[1] or 0) * scale, (pos[2] or 0) * scale, (pos[3] or 0) * scale)
			eye.Parent = model
			weld(anchor, eye, "EyeWeld")
		end
	end

	local lightSpec = spec.Light
	if lightSpec then
		local light = Instance.new("PointLight")
		light.Name = "RigLight"
		light.Color = lightSpec.Color or Color3.new(1, 1, 1)
		light.Range = math.min(60, (lightSpec.Range or 8) * (if isBoss then 1.2 else 1))
		light.Brightness = (lightSpec.Brightness or 1) * (if isBoss then 1.3 else 1)
		light.Shadows = false
		light.Parent = hrp
	end

	local particles = spec.Particles
	if particles and (particles.Rate or 0) > 0 then
		local att = Instance.new("Attachment")
		att.Name = "ParticleAttachment"
		att.Parent = hrp
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "RigParticles"
		pe.Color = ColorSequence.new(particles.Color or Color3.new(1, 1, 1))
		pe.LightEmission = 0.8
		pe.LightInfluence = 0.2
		pe.Rate = particles.Rate
		pe.Lifetime = NumberRange.new(0.8, 1.6)
		pe.Speed = NumberRange.new(0.5 * scale, 2 * scale)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25 * math.sqrt(scale)),
			NumberSequenceKeypoint.new(1, 0),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Drag = 1
		pe.Parent = att
	end

	if isBoss then
		local ring = Instance.new("Part")
		ring.Name = "AuraRing"
		ring.Shape = Enum.PartType.Cylinder
		local diameter = math.max(6, 3 * scale)
		ring.Size = Vector3.new(0.2, diameter, diameter)
		ring.Material = Enum.Material.Neon
		ring.Color = (lightSpec and lightSpec.Color) or Color3.fromRGB(139, 92, 246)
		ring.Transparency = 0.55
		cosmetic(ring)
		ring.CastShadow = false
		ring.CanQuery = false
		local groundY = -(hrp.Size.Y / 2 + hum.HipHeight) + 0.15
		ring.CFrame = origin * CFrame.new(0, groundY, 0) * CFrame.Angles(0, 0, math.rad(90))
		ring.Parent = model
		weld(hrp, ring, "AuraWeld")
	end

	hum.Parent = model
	return model
end

function RigBuilder.Build(spec, name: string): Model
	return build(spec, name, false)
end

function RigBuilder.BuildBoss(spec, name: string): Model
	return build(spec, name, true)
end

-- Height of the HRP centre above the ground for a built rig.
function RigBuilder.GroundOffset(model: Model): number
	local hrp = model.PrimaryPart
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hrp then
		return 3
	end
	return hrp.Size.Y / 2 + (if hum then hum.HipHeight else 0)
end

function RigBuilder.Place(model: Model, parent: Instance, cframe: CFrame)
	model:PivotTo(cframe)
	model.Parent = parent
	local hrp = model.PrimaryPart
	if hrp and hrp:IsDescendantOf(workspace) then
		pcall(function()
			hrp:SetNetworkOwner(nil)
		end)
	end
end

return RigBuilder
