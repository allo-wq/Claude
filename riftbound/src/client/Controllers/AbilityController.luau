--[[
	AbilityController (Controller, Priority 25). CLIENT_API.md "AbilityController".

	Hotbar ability use: InputController actions "Ability1".."Ability4" -> profile Hotbar slot ->
	Net.Event("UseAbility"):FireServer(abilityId, aim) with aim per Abilities Targeting:
	  Direction -> a point Range studs along the flat aim direction (InputController:GetAimDirection)
	  Point     -> InputController:GetAim() (clamped to the ability Range for the preview)
	  Self      -> nil
	Point abilities on keyboard/mouse and gamepad show a ground reticle while the key is held and cast
	on release (Block cancels, opening a menu cancels); on touch they cast on tap. Others cast on press.
	Local checks only for feedback (server decides): unlocked, cooldown from ClientState.Cooldowns
	(skipped for multi-charge ranks), energy warning from the character attribute "Energy".

	Also handles the "Transform" action: reverts the active transformation, otherwise activates the
	strongest unlocked (or claimable, Transformations.MeetsUnlock) transformation via TransformAction.

	API (local cooldown display helpers for the HUD):
	  AbilityController:GetSlot(slot) -> abilityId?          (unlocked hotbar ability or nil)
	  AbilityController:GetCooldown(abilityId) -> (remaining, total)   seconds, server clock
	  AbilityController:CanUse(abilityId) -> (boolean, reason?)        "Locked" | "Cooldown" | "Energy"
	  AbilityController:IsTargeting() -> boolean
	  AbilityController:Cast(slot)                             cast a hotbar slot immediately
	Remotes fired: UseAbility, TransformAction.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Transformations = require(Config:WaitForChild("Transformations"))
local Theme = require(Config:WaitForChild("Theme"))

local player = Players.LocalPlayer

local AbilityController = {
	Name = "AbilityController",
	Priority = 25,
}

local SLOT_ACTIONS = { Ability1 = 1, Ability2 = 2, Ability3 = 3, Ability4 = 4 }
local PENDING_LOCK = 0.3
local FEEDBACK_GAP = 0.8

local pendingUntil: { [string]: number } = {}
local targetingSlot: number? = nil
local targetingId: string? = nil
local reticle: Model? = nil
local reticleConn: RBXScriptConnection? = nil
local reticlePulse: Tween? = nil
local lastFeedback = 0

function AbilityController:Init(registry)
	self.Registry = registry
end

------------------------------------------------------------------------------------------
-- Queries
------------------------------------------------------------------------------------------

function AbilityController:_state()
	return self.Registry.ClientState
end

function AbilityController:_rank(id: string): number
	local state = self:_state()
	local owned = state and state:Get("Abilities")
	local entry = type(owned) == "table" and owned[id] or nil
	return if type(entry) == "table" and type(entry.Rank) == "number" then math.max(1, entry.Rank) else 1
end

function AbilityController:GetSlot(slot: number): string?
	local state = self:_state()
	if not state then
		return nil
	end
	local hotbar = state:Get("Hotbar")
	local owned = state:Get("Abilities")
	local id = type(hotbar) == "table" and hotbar[slot] or nil
	if type(id) ~= "string" or id == "" or not Abilities.Get(id) then
		return nil
	end
	local entry = type(owned) == "table" and owned[id] or nil
	if type(entry) ~= "table" or not entry.Unlocked then
		return nil
	end
	return id
end

function AbilityController:GetCooldown(id: string): (number, number)
	local state = self:_state()
	if not state or not Abilities.Get(id) then
		return 0, 0
	end
	local combat = state:GetCombat() or {}
	local total = Formulas.AbilityCooldown(id, self:_rank(id), combat.CooldownReduction or 0)
	local endsAt = state.Cooldowns and state.Cooldowns[id]
	local remaining = if type(endsAt) == "number" then math.max(0, endsAt - state:ServerNow()) else 0
	return remaining, math.max(total, remaining)
end

function AbilityController:CanUse(id: string): (boolean, string?)
	local def = Abilities.Get(id)
	if not def then
		return false, "Locked"
	end
	local state = self:_state()
	local owned = state and state:Get("Abilities")
	local entry = type(owned) == "table" and owned[id] or nil
	if type(entry) ~= "table" or not entry.Unlocked then
		return false, "Locked"
	end
	local rank = self:_rank(id)
	local charges = tonumber(Abilities.RankValue(id, rank, "Charges")) or 1
	if charges <= 1 then
		local remaining = self:GetCooldown(id)
		if remaining > 0.05 then
			return false, "Cooldown"
		end
	end
	local char = player.Character
	local energy = char and char:GetAttribute("Energy")
	if type(energy) == "number" and energy + 0.01 < Formulas.AbilityEnergyCost(id, rank) then
		return false, "Energy"
	end
	return true, nil
end

function AbilityController:IsTargeting(): boolean
	return targetingSlot ~= nil
end

------------------------------------------------------------------------------------------
-- Feedback
------------------------------------------------------------------------------------------

function AbilityController:_feedback(text: string)
	local now = os.clock()
	if now - lastFeedback < FEEDBACK_GAP then
		return
	end
	lastFeedback = now
	local fx = self.Registry.EffectsController
	if fx and fx.PlaySound then
		fx:PlaySound("Error")
	end
	local notify = self.Registry.NotificationController
	if notify and notify.Push then
		notify:Push(text, "Warning", nil, 1.6)
	end
end

------------------------------------------------------------------------------------------
-- Aim
------------------------------------------------------------------------------------------

local function rootPart(): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function AbilityController:_range(id: string): number
	local rank = self:_rank(id)
	return tonumber(Abilities.RankValue(id, rank, "Distance")) or tonumber(Abilities.RankValue(id, rank, "Range")) or 24
end

-- Returns (point, inRange) for Point targeting, clamped to the ability range.
function AbilityController:_pointAim(id: string): (Vector3?, boolean)
	local input = self.Registry.InputController
	local root = rootPart()
	if not input or not root then
		return nil, false
	end
	local aim = input:GetAim()
	local range = self:_range(id)
	local flat = Vector3.new(aim.X - root.Position.X, 0, aim.Z - root.Position.Z)
	if flat.Magnitude <= range then
		return aim, true
	end
	local clamped = root.Position + flat.Unit * range
	return Vector3.new(clamped.X, aim.Y, clamped.Z), false
end

function AbilityController:_aimFor(id: string): Vector3?
	local def = Abilities.Get(id)
	if not def then
		return nil
	end
	if def.Targeting == "Self" then
		return nil
	end
	local input = self.Registry.InputController
	local root = rootPart()
	if def.Targeting == "Point" then
		local point = self:_pointAim(id)
		return point
	end
	-- Direction
	if not root then
		return nil
	end
	local dir = if input then input:GetAimDirection() else root.CFrame.LookVector
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.05 then
		flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	if flat.Magnitude < 0.05 then
		flat = Vector3.new(0, 0, -1)
	end
	return root.Position + flat.Unit * self:_range(id)
end

------------------------------------------------------------------------------------------
-- Casting
------------------------------------------------------------------------------------------

function AbilityController:Cast(slot: number)
	local id = self:GetSlot(slot)
	if not id then
		local state = self:_state()
		local hotbar = state and state:Get("Hotbar")
		local raw = type(hotbar) == "table" and hotbar[slot] or nil
		self:_feedback(if type(raw) == "string" and raw ~= "" then "Ability locked" else "Empty ability slot")
		return
	end
	if not rootPart() then
		return
	end
	local now = os.clock()
	if (pendingUntil[id] or 0) > now then
		return
	end
	local ok, reason = self:CanUse(id)
	if not ok then
		if reason == "Cooldown" then
			local remaining = self:GetCooldown(id)
			self:_feedback(string.format("%s ready in %ss", Abilities.Get(id).Name, Util.FormatCooldown(remaining)))
		elseif reason == "Energy" then
			self:_feedback("Not enough energy")
		else
			self:_feedback("Ability locked")
		end
		return
	end
	local aim = self:_aimFor(id)
	pendingUntil[id] = now + PENDING_LOCK
	local def = Abilities.Get(id)
	-- Face the aim so the cast reads clearly (client owns its character's physics).
	local root = rootPart()
	if def and def.Targeting ~= "Self" and aim and root then
		local flat = Vector3.new(aim.X - root.Position.X, 0, aim.Z - root.Position.Z)
		if flat.Magnitude > 0.5 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
		end
	end
	Net.Event("UseAbility"):FireServer(id, aim)
end

------------------------------------------------------------------------------------------
-- Ground reticle (Point targeting preview)
------------------------------------------------------------------------------------------

local function disc(name: string, diameter: number, height: number, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency
	p.Size = Vector3.new(height, diameter, diameter)
	return p
end

function AbilityController:_showReticle(id: string)
	self:_hideReticle()
	local def = Abilities.Get(id)
	if not def then
		return
	end
	local radius = tonumber(Abilities.RankValue(id, self:_rank(id), "Radius")) or 6
	local color = def.Color or Theme.Colors.Accent
	local model = Instance.new("Model")
	model.Name = "RiftAbilityReticle"
	local fill = disc("Fill", radius * 2, 0.08, color, 0.72)
	fill.Parent = model
	local ring = disc("Ring", radius * 2 + 0.6, 0.05, def.SecondaryColor or color, 0.35)
	ring.Parent = model
	local core = disc("Core", 1.2, 0.12, Theme.Colors.Text, 0.2)
	core.Parent = model
	model.PrimaryPart = fill
	model.Parent = workspace.CurrentCamera or workspace
	reticle = model

	local pulse = TweenService:Create(fill, Theme.Tweens.Pulse, { Transparency = 0.55 })
	pulse:Play()
	reticlePulse = pulse

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = false
	reticleConn = RunService.RenderStepped:Connect(function()
		local point, inRange = self:_pointAim(id)
		if not point then
			return
		end
		local exclude: { Instance } = { model }
		if player.Character then
			table.insert(exclude, player.Character)
		end
		params.FilterDescendantsInstances = exclude
		-- Snap to the ground below the aim point.
		local hit = workspace:Raycast(point + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
		local ground = if hit then hit.Position else point
		local cf = CFrame.new(ground + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90))
		fill.CFrame = cf
		ring.CFrame = cf * CFrame.new(-0.02, 0, 0)
		core.CFrame = cf * CFrame.new(0.03, 0, 0)
		local tint = if inRange then color else Theme.Colors.Danger
		if fill.Color ~= tint then
			fill.Color = tint
		end
	end)
end

function AbilityController:_hideReticle()
	if reticleConn then
		reticleConn:Disconnect()
		reticleConn = nil
	end
	if reticlePulse then
		reticlePulse:Cancel()
		reticlePulse = nil
	end
	if reticle then
		reticle:Destroy()
		reticle = nil
	end
end

function AbilityController:_cancelTargeting()
	targetingSlot = nil
	targetingId = nil
	self:_hideReticle()
end

------------------------------------------------------------------------------------------
-- Transform
------------------------------------------------------------------------------------------

function AbilityController:_transform()
	local state = self:_state()
	if not state or not state:IsReady() then
		return
	end
	local profile = state:Get()
	local tr = type(profile.Transformations) == "table" and profile.Transformations or {}
	local event = Net.Event("TransformAction")
	if type(tr.Active) == "string" and tr.Active ~= "" then
		event:FireServer(nil)
		return
	end
	local cooldownUntil = player:GetAttribute("TransformCooldownUntil")
	if type(cooldownUntil) == "number" and cooldownUntil > os.time() then
		self:_feedback("Transformation recharging: " .. Util.FormatDuration(cooldownUntil - os.time()))
		return
	end
	local unlocked = type(tr.Unlocked) == "table" and tr.Unlocked or {}
	local chosen = nil
	for i = #Transformations.List, 1, -1 do
		local id = Transformations.List[i]
		local def = Transformations.Get(id)
		if def and (unlocked[id] or Transformations.MeetsUnlock(def, profile)) then
			chosen = def
			break
		end
	end
	if not chosen then
		self:_feedback("No transformation unlocked yet")
		return
	end
	local cost = chosen.ActivationCost or {}
	local char = player.Character
	local energy = char and char:GetAttribute("Energy")
	if type(cost.Energy) == "number" and type(energy) == "number" and energy + 0.01 < cost.Energy then
		self:_feedback(string.format("%s needs %d energy", chosen.Name, cost.Energy))
		return
	end
	if type(cost.Cores) == "number" and cost.Cores > 0 and (profile.Cores or 0) < cost.Cores then
		self:_feedback(string.format("%s needs %d core%s", chosen.Name, cost.Cores, if cost.Cores == 1 then "" else "s"))
		return
	end
	event:FireServer(chosen.Id)
end

------------------------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------------------------

function AbilityController:_usesReticle(id: string): boolean
	local def = Abilities.Get(id)
	if not def or def.Targeting ~= "Point" then
		return false
	end
	local input = self.Registry.InputController
	return not (input and input:IsTouch())
end

function AbilityController:_onAction(action: string, state: string)
	local slot = SLOT_ACTIONS[action]
	if slot then
		if state == "Begin" then
			if targetingSlot and targetingSlot ~= slot then
				self:_cancelTargeting()
			end
			local id = self:GetSlot(slot)
			if id and self:_usesReticle(id) then
				local ok, reason = self:CanUse(id)
				if not ok and reason ~= "Energy" then
					self:Cast(slot) -- gives the cooldown / locked feedback
					return
				end
				targetingSlot = slot
				targetingId = id
				self:_showReticle(id)
			else
				self:Cast(slot)
			end
		else
			if targetingSlot == slot then
				local input = self.Registry.InputController
				local cancelled = input and input:IsMenuOpen()
				local id = targetingId
				self:_cancelTargeting()
				if not cancelled and id and self:GetSlot(slot) == id then
					self:Cast(slot)
				end
			end
		end
	elseif action == "Block" and state == "Begin" then
		if targetingSlot then
			self:_cancelTargeting()
		end
	elseif action == "Transform" and state == "Begin" then
		self:_transform()
	end
end

function AbilityController:Start()
	local input = self.Registry.InputController
	if input and input.Action then
		input.Action:Connect(function(action, state)
			self:_onAction(action, state)
		end)
	else
		warn("[AbilityController] InputController missing; ability input disabled")
	end

	-- Clear the optimistic lock as soon as the server confirms a cooldown.
	local state = self:_state()
	if state and state.OnChanged then
		state:OnChanged("Cooldowns", function(value)
			if type(value) == "table" then
				for id in pairs(value) do
					pendingUntil[id] = nil
				end
			end
		end)
	end

	player.CharacterAdded:Connect(function()
		self:_cancelTargeting()
		table.clear(pendingUntil)
	end)
end

return AbilityController
