--[[
	InputController (Controller, Priority 10) — unified actions for keyboard/mouse, touch and gamepad.
	CLIENT_API.md "InputController".

	InputController.Action  Signal (actionName, inputState "Begin" | "End"). Every "Begin" is paired
	with exactly one "End" (held actions are force-released when a menu opens, the window loses
	focus or the character dies).
	Action names: Light, Heavy, Block, Dodge, Special, Ability1..Ability4, Sprint, Interact, LockOn,
	Transform, Menu, Inventory, Skills, Quests, Map.

	Keyboard / mouse: LMB Light (CombatController turns a hold > Balance.Heavy.MinCharge into a
	heavy), RMB or F Block, Q Dodge, LeftShift tap Dodge / hold Sprint, R Special, 1-4 abilities,
	T Transform, Tab Menu, M Map, I Inventory, K Skills, J Quests, Middle mouse or Z LockOn, E Interact.
	Gamepad: R2 Light/Heavy, L2 Block, B Dodge, Y Special, X Interact, hold L1 or R1 + X/Y/B/A =
	Ability1/2/3/4, L3 Sprint toggle, R3 LockOn, Select Menu, DPad Up Transform, Left Inventory,
	Right Skills, Down Quests. While a menu is open or a GUI object is selected, gamepad input is
	passed through for UI navigation (except Select).
	Touch: InputController:CreateTouchButtons(parentFrame) (called by the HUD) builds Attack
	(tap / hold), Block, Dodge, Special, 4 ability buttons (icon + cooldown sweep), Lock and a Sprint
	toggle; they feed the same Action signal.

	API: GetAim() -> Vector3, GetAimDirection() -> Vector3, IsTouch(), IsGamepad(),
	     SetMenuOpen(bool), IsMenuOpen(), IsHeld(action) -> bool, CreateTouchButtons(parent) -> Frame.
	     InputController.InputTypeChanged Signal (kind "Touch" | "Gamepad" | "KeyboardMouse").
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Balance = require(Config:WaitForChild("Balance"))
local Theme = require(Config:WaitForChild("Theme"))
local Abilities = require(Config:WaitForChild("Abilities"))

local player = Players.LocalPlayer

------------------------------------------------------------------------------------------
-- Signal (same API as UI/Signal)
------------------------------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _handlers = {} }, Signal)
end

function Signal:Connect(fn)
	local handlers = self._handlers
	local conn = { Connected = true, _fn = fn }
	function conn.Disconnect(c)
		if not c.Connected then
			return
		end
		c.Connected = false
		local i = table.find(handlers, c)
		if i then
			table.remove(handlers, i)
		end
	end
	table.insert(handlers, conn)
	return conn
end

function Signal:Fire(...)
	for _, conn in ipairs(table.clone(self._handlers)) do
		if conn.Connected then
			local ok, err = pcall(conn._fn, ...)
			if not ok then
				warn("[InputController] Action handler error: " .. tostring(err))
			end
		end
	end
end

function Signal:DisconnectAll()
	for _, conn in ipairs(self._handlers) do
		conn.Connected = false
	end
	table.clear(self._handlers)
end

------------------------------------------------------------------------------------------

local InputController = {
	Name = "InputController",
	Priority = 10,
}

InputController.Action = Signal.new()
InputController.InputTypeChanged = Signal.new()

-- Actions suppressed while a menu is open.
local COMBAT_ACTIONS = {
	Light = true,
	Heavy = true,
	Block = true,
	Dodge = true,
	Special = true,
	Ability1 = true,
	Ability2 = true,
	Ability3 = true,
	Ability4 = true,
	LockOn = true,
	Transform = true,
}

local KEYBOARD: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Q] = "Dodge",
	[Enum.KeyCode.R] = "Special",
	[Enum.KeyCode.F] = "Block",
	[Enum.KeyCode.One] = "Ability1",
	[Enum.KeyCode.Two] = "Ability2",
	[Enum.KeyCode.Three] = "Ability3",
	[Enum.KeyCode.Four] = "Ability4",
	[Enum.KeyCode.KeypadOne] = "Ability1",
	[Enum.KeyCode.KeypadTwo] = "Ability2",
	[Enum.KeyCode.KeypadThree] = "Ability3",
	[Enum.KeyCode.KeypadFour] = "Ability4",
	[Enum.KeyCode.T] = "Transform",
	[Enum.KeyCode.Tab] = "Menu",
	[Enum.KeyCode.M] = "Map",
	[Enum.KeyCode.I] = "Inventory",
	[Enum.KeyCode.K] = "Skills",
	[Enum.KeyCode.J] = "Quests",
	[Enum.KeyCode.Z] = "LockOn",
	[Enum.KeyCode.E] = "Interact",
}

local MOUSE: { [Enum.UserInputType]: string } = {
	[Enum.UserInputType.MouseButton1] = "Light",
	[Enum.UserInputType.MouseButton2] = "Block",
	[Enum.UserInputType.MouseButton3] = "LockOn",
}

local GAMEPAD_KEYS = {
	Enum.KeyCode.ButtonR2,
	Enum.KeyCode.ButtonL2,
	Enum.KeyCode.ButtonA,
	Enum.KeyCode.ButtonB,
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR1,
	Enum.KeyCode.ButtonL3,
	Enum.KeyCode.ButtonR3,
	Enum.KeyCode.ButtonSelect,
	Enum.KeyCode.DPadUp,
	Enum.KeyCode.DPadDown,
	Enum.KeyCode.DPadLeft,
	Enum.KeyCode.DPadRight,
}

local GAMEPAD_PLAIN: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonR2] = "Light",
	[Enum.KeyCode.ButtonL2] = "Block",
	[Enum.KeyCode.ButtonB] = "Dodge",
	[Enum.KeyCode.ButtonY] = "Special",
	[Enum.KeyCode.ButtonR3] = "LockOn",
	[Enum.KeyCode.ButtonSelect] = "Menu",
	[Enum.KeyCode.DPadUp] = "Transform",
	[Enum.KeyCode.DPadLeft] = "Inventory",
	[Enum.KeyCode.DPadRight] = "Skills",
	[Enum.KeyCode.DPadDown] = "Quests",
}

local GAMEPAD_ABILITY: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonX] = "Ability1",
	[Enum.KeyCode.ButtonY] = "Ability2",
	[Enum.KeyCode.ButtonB] = "Ability3",
	[Enum.KeyCode.ButtonA] = "Ability4",
}

local SHIFT_TAP = 0.2 -- LeftShift released before this = Dodge, held past it = Sprint
local AIM_MISS_DISTANCE = 300

local held: { [string]: boolean } = {}
local menuOpen = false
local lastKind = "KeyboardMouse"
local shiftToken = 0
local shiftSprinting = false
local gamepadHeld: { [Enum.KeyCode]: string } = {}
local modifierL1, modifierR1 = false, false
local gamepadSprint = false
local touchSprint = false
local touchRefs: { [string]: any } = {}

local aimCacheFrame = -1
local aimCache = Vector3.zero
local frameCounter = 0

local function isGamepadInput(t: Enum.UserInputType): boolean
	return t == Enum.UserInputType.Gamepad1
		or t == Enum.UserInputType.Gamepad2
		or t == Enum.UserInputType.Gamepad3
		or t == Enum.UserInputType.Gamepad4
end

local function kindFor(t: Enum.UserInputType): string?
	if t == Enum.UserInputType.Touch then
		return "Touch"
	elseif isGamepadInput(t) then
		return "Gamepad"
	elseif t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.MouseButton2 or t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.MouseWheel then
		return "KeyboardMouse"
	end
	return nil
end

function InputController:Init(registry)
	self.Registry = registry
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		lastKind = "Touch"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		lastKind = "Gamepad"
	end
end

------------------------------------------------------------------------------------------
-- Action emission
------------------------------------------------------------------------------------------

function InputController:_emit(action: string, state: string)
	if state == "Begin" then
		if menuOpen and COMBAT_ACTIONS[action] then
			return
		end
		if held[action] then
			return
		end
		held[action] = true
		self.Action:Fire(action, "Begin")
	else
		if not held[action] then
			return
		end
		held[action] = nil
		self.Action:Fire(action, "End")
	end
end

-- Instant actions (press + release in one go), e.g. Shift-tap Dodge.
function InputController:_tap(action: string)
	if held[action] then
		return
	end
	self:_emit(action, "Begin")
	self:_emit(action, "End")
end

function InputController:_releaseAll(onlyCombat: boolean?)
	for action in pairs(table.clone(held)) do
		if not onlyCombat or COMBAT_ACTIONS[action] then
			self:_emit(action, "End")
		end
	end
	if not onlyCombat then
		shiftToken += 1
		shiftSprinting = false
		gamepadSprint = false
		self:_setTouchSprint(false)
		table.clear(gamepadHeld)
		modifierL1, modifierR1 = false, false
	end
end

function InputController:IsHeld(action: string): boolean
	return held[action] == true
end

function InputController:SetMenuOpen(open: boolean)
	open = open == true
	if menuOpen == open then
		return
	end
	menuOpen = open
	if open then
		self:_releaseAll(true)
	end
	self:_updateTouchVisibility()
end

function InputController:IsMenuOpen(): boolean
	return menuOpen
end

function InputController:IsTouch(): boolean
	return lastKind == "Touch"
end

function InputController:IsGamepad(): boolean
	return lastKind == "Gamepad"
end

------------------------------------------------------------------------------------------
-- Aim
------------------------------------------------------------------------------------------

local function characterRoot(): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
aimParams.IgnoreWater = true

function InputController:_computeAim(): Vector3
	local combat = self.Registry and self.Registry.CombatController
	if combat and combat.GetLockTarget then
		local target = combat:GetLockTarget()
		if target then
			local hrp = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
			if hrp and hrp:IsA("BasePart") then
				return hrp.Position
			end
		end
	end
	local camera = workspace.CurrentCamera
	local root = characterRoot()
	if not camera then
		return if root then root.Position + root.CFrame.LookVector * 20 else Vector3.zero
	end
	local ray: Ray
	local centre = lastKind ~= "KeyboardMouse" or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
	if centre then
		local vp = camera.ViewportSize
		ray = camera:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	else
		local m = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(m.X, m.Y)
	end
	local exclude = {}
	if player.Character then
		table.insert(exclude, player.Character)
	end
	aimParams.FilterDescendantsInstances = exclude
	local maxDist = math.min(Balance.Validation.MaxAimDistance, 600)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * maxDist, aimParams)
	if hit then
		return hit.Position
	end
	return ray.Origin + ray.Direction * AIM_MISS_DISTANCE
end

function InputController:GetAim(): Vector3
	if aimCacheFrame == frameCounter then
		return aimCache
	end
	aimCache = self:_computeAim()
	aimCacheFrame = frameCounter
	return aimCache
end

function InputController:GetAimDirection(): Vector3
	local root = characterRoot()
	if not root then
		local camera = workspace.CurrentCamera
		return if camera then camera.CFrame.LookVector else Vector3.new(0, 0, -1)
	end
	local d = self:GetAim() - root.Position
	if d.Magnitude < 0.5 then
		return root.CFrame.LookVector
	end
	return d.Unit
end

------------------------------------------------------------------------------------------
-- Keyboard / mouse
------------------------------------------------------------------------------------------

function InputController:_onInputBegan(input: InputObject, processed: boolean)
	local kind = kindFor(input.UserInputType)
	if kind and kind ~= lastKind then
		self:_setKind(kind)
	end
	if processed then
		return
	end
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.UserInputType == Enum.UserInputType.Keyboard then
		local key = input.KeyCode
		if key == Enum.KeyCode.LeftShift then
			shiftToken += 1
			local token = shiftToken
			shiftSprinting = false
			task.delay(SHIFT_TAP, function()
				if shiftToken == token and UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
					shiftSprinting = true
					self:_emit("Sprint", "Begin")
				end
			end)
			return
		end
		local action = KEYBOARD[key]
		if action then
			self:_emit(action, "Begin")
		end
	else
		local action = MOUSE[input.UserInputType]
		if action then
			self:_emit(action, "Begin")
		end
	end
end

function InputController:_onInputEnded(input: InputObject)
	if input.UserInputType == Enum.UserInputType.Keyboard then
		local key = input.KeyCode
		if key == Enum.KeyCode.LeftShift then
			shiftToken += 1
			if shiftSprinting then
				shiftSprinting = false
				if not gamepadSprint and not touchSprint then
					self:_emit("Sprint", "End")
				end
			elseif not UserInputService:GetFocusedTextBox() then
				self:_tap("Dodge")
			end
			return
		end
		local action = KEYBOARD[key]
		if action then
			-- F and RMB both block: only release when neither is still down.
			if action == "Block" and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
				return
			end
			if action == "LockOn" and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton3) then
				return
			end
			self:_emit(action, "End")
		end
	else
		local action = MOUSE[input.UserInputType]
		if action then
			if action == "Block" and UserInputService:IsKeyDown(Enum.KeyCode.F) then
				return
			end
			if action == "LockOn" and UserInputService:IsKeyDown(Enum.KeyCode.Z) then
				return
			end
			self:_emit(action, "End")
		end
	end
end

------------------------------------------------------------------------------------------
-- Gamepad (ContextActionService so face buttons can be overridden while a modifier is held)
------------------------------------------------------------------------------------------

function InputController:_onGamepad(_name: string, state: Enum.UserInputState, input: InputObject)
	local key = input.KeyCode
	if lastKind ~= "Gamepad" then
		self:_setKind("Gamepad")
	end
	local begin = state == Enum.UserInputState.Begin
	local ended = state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel
	if not begin and not ended then
		return Enum.ContextActionResult.Pass
	end

	if ended then
		if key == Enum.KeyCode.ButtonL1 then
			modifierL1 = false
		elseif key == Enum.KeyCode.ButtonR1 then
			modifierR1 = false
		end
		local action = gamepadHeld[key]
		if action then
			gamepadHeld[key] = nil
			self:_emit(action, "End")
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end

	-- Begin
	if key == Enum.KeyCode.ButtonSelect then
		self:_tap("Menu")
		return Enum.ContextActionResult.Sink
	end
	if menuOpen or GuiService.SelectedObject ~= nil then
		return Enum.ContextActionResult.Pass
	end
	if key == Enum.KeyCode.ButtonL1 then
		modifierL1 = true
		return Enum.ContextActionResult.Sink
	elseif key == Enum.KeyCode.ButtonR1 then
		modifierR1 = true
		return Enum.ContextActionResult.Sink
	elseif key == Enum.KeyCode.ButtonL3 then
		gamepadSprint = not gamepadSprint
		if gamepadSprint then
			self:_emit("Sprint", "Begin")
		elseif not shiftSprinting and not touchSprint then
			self:_emit("Sprint", "End")
		end
		return Enum.ContextActionResult.Sink
	end

	local action
	if (modifierL1 or modifierR1) and GAMEPAD_ABILITY[key] then
		action = GAMEPAD_ABILITY[key]
	elseif key == Enum.KeyCode.ButtonX then
		-- Unmodified X: let ProximityPrompts handle it, still report Interact.
		self:_tap("Interact")
		return Enum.ContextActionResult.Pass
	elseif key == Enum.KeyCode.ButtonA then
		return Enum.ContextActionResult.Pass -- jump
	else
		action = GAMEPAD_PLAIN[key]
	end
	if not action then
		return Enum.ContextActionResult.Pass
	end
	gamepadHeld[key] = action
	self:_emit(action, "Begin")
	return Enum.ContextActionResult.Sink
end

------------------------------------------------------------------------------------------
-- Input kind tracking
------------------------------------------------------------------------------------------

function InputController:_setKind(kind: string)
	if kind == lastKind then
		return
	end
	lastKind = kind
	self:_updateTouchVisibility()
	self.InputTypeChanged:Fire(kind)
end

------------------------------------------------------------------------------------------
-- Touch buttons
------------------------------------------------------------------------------------------

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function makeButton(parent: Instance, name: string, text: string, pos: UDim2, size: number, color: Color3, minPx: number)
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = pos
	button.Size = UDim2.fromScale(size, size)
	button.BackgroundColor3 = Theme.Colors.Panel
	button.BackgroundTransparency = Theme.Transparency.PanelSoft
	button.AutoButtonColor = false
	button.Text = ""
	button.Selectable = false
	button.ZIndex = 2
	button.Parent = parent
	corner(button, Theme.Corner.Pill)

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = button
	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(minPx, minPx)
	constraint.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = Theme.Stroke.Thick
	stroke.Transparency = Theme.Stroke.Transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Theme.Colors.PanelLight, Theme.Colors.Background)
	gradient.Rotation = 90
	gradient.Parent = button

	local scale = Instance.new("UIScale")
	scale.Parent = button

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.8, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Font = Theme.Fonts.Heading
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = Theme.Colors.Text
	label.ZIndex = 4
	label.Parent = button
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 28
	textLimit.MinTextSize = 8
	textLimit.Parent = label

	return button, stroke, scale, label
end

function InputController:_bindTouchButton(button: GuiButton, stroke: UIStroke, scale: UIScale, onBegin: () -> (), onEnd: (() -> ())?)
	local active: InputObject? = nil
	local function press()
		TweenService:Create(scale, Theme.Tweens.Fast, { Scale = 0.88 }):Play()
		TweenService:Create(stroke, Theme.Tweens.Fast, { Transparency = 0 }):Play()
	end
	local function release()
		TweenService:Create(scale, Theme.Tweens.Pop, { Scale = 1 }):Play()
		TweenService:Create(stroke, Theme.Tweens.Normal, { Transparency = Theme.Stroke.Transparency }):Play()
	end
	local function finish()
		if active then
			active = nil
			release()
			if onEnd then
				onEnd()
			end
		end
	end
	button.InputBegan:Connect(function(input)
		if active then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			active = input
			if lastKind ~= "Touch" and input.UserInputType == Enum.UserInputType.Touch then
				self:_setKind("Touch")
			end
			press()
			onBegin()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input == active then
			finish()
		end
	end)
	-- The finger may slide off the button before lifting.
	local conn = UserInputService.InputEnded:Connect(function(input)
		if input == active then
			finish()
		end
	end)
	touchRefs.Conns = touchRefs.Conns or {}
	table.insert(touchRefs.Conns, conn)
end

function InputController:_setTouchSprint(on: boolean)
	if touchSprint == on then
		return
	end
	touchSprint = on
	local refs = touchRefs.Sprint
	if refs then
		refs.Stroke.Color = if on then Theme.Colors.Stamina else Theme.Colors.Cyan
		refs.Button.BackgroundColor3 = if on then Theme.Colors.StaminaBack else Theme.Colors.Panel
	end
	if on then
		self:_emit("Sprint", "Begin")
	elseif not shiftSprinting and not gamepadSprint then
		self:_emit("Sprint", "End")
	end
end

function InputController:CreateTouchButtons(parentFrame: GuiObject): Frame
	if touchRefs.Root then
		touchRefs.Root:Destroy()
	end
	for _, conn in ipairs(touchRefs.Conns or {}) do
		conn:Disconnect()
	end
	if touchSprint then
		self:_setTouchSprint(false)
	end
	table.clear(touchRefs)

	local root = Instance.new("Frame")
	root.Name = "RiftTouchControls"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 2
	root.Parent = parentFrame
	touchRefs.Root = root

	-- Square cluster sized from the screen height, left of the default jump button.
	local cluster = Instance.new("Frame")
	cluster.Name = "Cluster"
	cluster.BackgroundTransparency = 1
	cluster.AnchorPoint = Vector2.new(1, 1)
	cluster.Position = UDim2.new(1, -96, 1, -14)
	cluster.SizeConstraint = Enum.SizeConstraint.RelativeYY
	cluster.Size = UDim2.fromScale(0.55, 0.55)
	cluster.Parent = root
	local clusterLimit = Instance.new("UISizeConstraint")
	clusterLimit.MinSize = Vector2.new(220, 220)
	clusterLimit.MaxSize = Vector2.new(420, 420)
	clusterLimit.Parent = cluster

	local small = Theme.Sizes.MinTouchTarget
	local attack, aStroke, aScale = makeButton(cluster, "Attack", "ATTACK", UDim2.fromScale(0.78, 0.78), 0.36, Theme.Colors.Accent, Theme.Sizes.MobileButtonSmall)
	self:_bindTouchButton(attack, aStroke, aScale, function()
		self:_emit("Light", "Begin")
	end, function()
		self:_emit("Light", "End")
	end)

	local block, bStroke, bScale = makeButton(cluster, "Block", "BLOCK", UDim2.fromScale(0.44, 0.9), 0.2, Theme.Colors.Blue, small)
	self:_bindTouchButton(block, bStroke, bScale, function()
		self:_emit("Block", "Begin")
	end, function()
		self:_emit("Block", "End")
	end)

	local dodge, dStroke, dScale = makeButton(cluster, "Dodge", "DODGE", UDim2.fromScale(0.92, 0.42), 0.2, Theme.Colors.Cyan, small)
	self:_bindTouchButton(dodge, dStroke, dScale, function()
		self:_emit("Dodge", "Begin")
	end, function()
		self:_emit("Dodge", "End")
	end)

	local special, sStroke, sScale = makeButton(cluster, "Special", "SPECIAL", UDim2.fromScale(0.52, 0.56), 0.19, Theme.Colors.Pink, small)
	self:_bindTouchButton(special, sStroke, sScale, function()
		self:_emit("Special", "Begin")
	end, function()
		self:_emit("Special", "End")
	end)
	touchRefs.Special = { Button = special, Stroke = sStroke }

	local lock, lStroke, lScale = makeButton(cluster, "LockOn", "LOCK", UDim2.fromScale(0.95, 0.12), 0.15, Theme.Colors.Warning, small)
	self:_bindTouchButton(lock, lStroke, lScale, function()
		self:_tap("LockOn")
	end, nil)

	local sprint, spStroke, spScale = makeButton(cluster, "Sprint", "RUN", UDim2.fromScale(0.13, 0.94), 0.16, Theme.Colors.Cyan, small)
	touchRefs.Sprint = { Button = sprint, Stroke = spStroke }
	self:_bindTouchButton(sprint, spStroke, spScale, function()
		self:_setTouchSprint(not touchSprint)
	end, nil)

	local abilityPositions = {
		UDim2.fromScale(0.13, 0.7),
		UDim2.fromScale(0.2, 0.44),
		UDim2.fromScale(0.4, 0.27),
		UDim2.fromScale(0.66, 0.16),
	}
	touchRefs.Abilities = {}
	for i = 1, 4 do
		local action = "Ability" .. i
		local button, stroke, scale, label = makeButton(cluster, action, "", abilityPositions[i], 0.18, Theme.Colors.Accent, small)
		local overlay = Instance.new("Frame")
		overlay.Name = "Cooldown"
		overlay.AnchorPoint = Vector2.new(0, 1)
		overlay.Position = UDim2.fromScale(0, 1)
		overlay.Size = UDim2.fromScale(1, 0)
		overlay.BackgroundColor3 = Theme.Colors.Cooldown
		overlay.BackgroundTransparency = 0.35
		overlay.BorderSizePixel = 0
		overlay.ZIndex = 3
		overlay.Parent = button
		corner(overlay, Theme.Corner.Pill)
		local cdText = Instance.new("TextLabel")
		cdText.Name = "CooldownText"
		cdText.BackgroundTransparency = 1
		cdText.Size = UDim2.fromScale(0.7, 0.4)
		cdText.Position = UDim2.fromScale(0.5, 0.5)
		cdText.AnchorPoint = Vector2.new(0.5, 0.5)
		cdText.Font = Theme.Fonts.Number
		cdText.TextScaled = true
		cdText.TextColor3 = Theme.Colors.Text
		cdText.Text = ""
		cdText.ZIndex = 5
		cdText.Parent = button
		local keyHint = Instance.new("TextLabel")
		keyHint.Name = "Slot"
		keyHint.BackgroundTransparency = 1
		keyHint.Size = UDim2.fromScale(0.3, 0.3)
		keyHint.Position = UDim2.fromScale(0.85, 0.15)
		keyHint.AnchorPoint = Vector2.new(0.5, 0.5)
		keyHint.Font = Theme.Fonts.Body
		keyHint.TextScaled = true
		keyHint.TextColor3 = Theme.Colors.TextDim
		keyHint.Text = tostring(i)
		keyHint.ZIndex = 5
		keyHint.Parent = button
		self:_bindTouchButton(button, stroke, scale, function()
			self:_emit(action, "Begin")
		end, function()
			self:_emit(action, "End")
		end)
		touchRefs.Abilities[i] = { Button = button, Stroke = stroke, Label = label, Overlay = overlay, Text = cdText, Id = nil }
	end

	self:_refreshTouchAbilities()
	self:_updateTouchVisibility()
	return root
end

function InputController:_updateTouchVisibility()
	local root = touchRefs.Root
	if root then
		root.Visible = lastKind == "Touch" and not menuOpen
	end
end

-- Icons / colours for the four ability buttons from the hotbar.
function InputController:_refreshTouchAbilities()
	local list = touchRefs.Abilities
	if not list then
		return
	end
	local state = self.Registry and self.Registry.ClientState
	local hotbar = state and state:Get("Hotbar") or {}
	local owned = state and state:Get("Abilities") or {}
	for i, refs in ipairs(list) do
		local id = hotbar[i]
		local def = Abilities.Get(id)
		local entry = def and owned[id]
		refs.Id = if def and entry and entry.Unlocked then id else nil
		if refs.Id and def then
			refs.Label.Text = def.Icon or string.sub(def.Name, 1, 2)
			refs.Label.TextColor3 = def.Color or Theme.Colors.Text
			refs.Stroke.Color = def.Color or Theme.Colors.Accent
			refs.Button.BackgroundTransparency = Theme.Transparency.PanelSoft
		else
			refs.Label.Text = "+"
			refs.Label.TextColor3 = Theme.Colors.TextMuted
			refs.Stroke.Color = Theme.Colors.Stroke
			refs.Button.BackgroundTransparency = Theme.Transparency.Disabled
			refs.Overlay.Size = UDim2.fromScale(1, 0)
			refs.Text.Text = ""
		end
	end
end

function InputController:_updateTouchCooldowns()
	local list = touchRefs.Abilities
	local root = touchRefs.Root
	if not list or not root or not root.Visible then
		return
	end
	local state = self.Registry and self.Registry.ClientState
	if not state or not state:IsReady() then
		return
	end
	local now = state:ServerNow()
	local owned = state:Get("Abilities") or {}
	local combat = state:GetCombat() or {}
	for _, refs in ipairs(list) do
		local id = refs.Id
		if id then
			local endsAt = state.Cooldowns[id]
			local remaining = if type(endsAt) == "number" then endsAt - now else 0
			if remaining > 0 then
				local rank = (owned[id] and owned[id].Rank) or 1
				local total = Formulas.AbilityCooldown(id, rank, combat.CooldownReduction or 0)
				local frac = if total > 0 then math.clamp(remaining / total, 0, 1) else 0
				refs.Overlay.Size = UDim2.fromScale(1, frac)
				refs.Text.Text = Util.FormatCooldown(remaining)
			else
				refs.Overlay.Size = UDim2.fromScale(1, 0)
				refs.Text.Text = ""
			end
		end
	end
	-- Weapon special readiness (character attribute SpecialReadyAt, server clock).
	local specialRefs = touchRefs.Special
	local char = player.Character
	if specialRefs and char then
		local readyAt = char:GetAttribute("SpecialReadyAt")
		local waiting = type(readyAt) == "number" and readyAt > now
		specialRefs.Button.BackgroundTransparency = if waiting then Theme.Transparency.Disabled else Theme.Transparency.PanelSoft
	end
end

------------------------------------------------------------------------------------------

function InputController:Start()
	UserInputService.InputBegan:Connect(function(input, processed)
		self:_onInputBegan(input, processed)
	end)
	UserInputService.InputEnded:Connect(function(input)
		self:_onInputEnded(input)
	end)
	UserInputService.LastInputTypeChanged:Connect(function(t)
		local kind = kindFor(t)
		if kind then
			self:_setKind(kind)
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		self:_releaseAll(false)
	end)

	ContextActionService:BindActionAtPriority("RiftboundGamepad", function(name, state, input)
		return self:_onGamepad(name, state, input)
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(GAMEPAD_KEYS))

	RunService.RenderStepped:Connect(function()
		frameCounter += 1
	end)

	local function onCharacter(char: Model)
		self:_releaseAll(false)
		local hum = char:WaitForChild("Humanoid", 10)
		if hum and hum:IsA("Humanoid") then
			hum.Died:Connect(function()
				self:_releaseAll(false)
			end)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	local state = self.Registry.ClientState
	if state and state.OnChanged then
		state:OnChanged("Hotbar", function()
			self:_refreshTouchAbilities()
		end)
		state:OnChanged("Abilities", function()
			self:_refreshTouchAbilities()
		end)
	end

	task.spawn(function()
		while true do
			task.wait(0.1)
			self:_updateTouchCooldowns()
		end
	end)
end

return InputController
