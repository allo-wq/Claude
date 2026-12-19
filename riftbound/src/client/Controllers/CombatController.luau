--[[
	CombatController (Controller, Priority 20). CLIENT_API.md "CombatController".

	Turns InputController actions into CombatAction intents (the server decides hits, damage,
	stamina and WalkSpeed) and adds local feel:
	  Light   tap -> CombatAction("Light", {Aim}) for melee / ("Fire", {Aim}) for ranged weapons.
	          Local cadence gate from Combat.WeaponAttackSpeed with an input buffer
	          (Balance.Combo.BufferTime) and a local combo index (Balance.Combo.ResetTime) that picks
	          the swing animation (alternating slashes, overhead finisher on the last chain hit).
	  Heavy   holding Light past Balance.Heavy.MinCharge sends ("Heavy", {Phase="Start"}); releasing
	          sends ("Heavy", {Phase="Release", Aim}). Charge pose + weapon glow that brightens to
	          full at the weapon's Combo.Heavy.ChargeTime; auto-release at Balance.Heavy.MaxHoldTime.
	          The "Heavy" action (no default key) starts the charge immediately.
	  Block   hold -> ("Block", {On=true/false}); guard pose follows the character attribute "Blocking".
	  Dodge   -> ("Dodge", {Dir}) with Dir = Humanoid.MoveDirection (or facing); local cooldown
	          Balance.Dodge.Cooldown; FOV punch.
	  Special -> ("Special", {Aim}); readiness from character attribute "SpecialReadyAt" (server clock).
	  LockOn  toggles a lock on the best "Enemy"-tagged model in view within Balance.Feel.LockOnRange
	          (BillboardGui reticle, character turns toward the target, auto-retargets on death).
	  Sprint  Net.Event("Sprint"):FireServer(true/false) on press/release or toggle; with
	          Settings.AutoSprint it requests sprint whenever the player is moving. Re-requests after
	          the server ends sprint on exhaustion once Stamina >= Balance.Stamina.ExhaustedRecover.
	          Never touches WalkSpeed (StatsService owns it; FOV is CameraController's job).
	Animations are code-driven Motor6D C0 tweens (shoulders + waist, R15 and R6) on the local
	character (predicted) and on other players' characters from CombatFX "Swing" / attributes
	"Blocking" and "HeavyCharging". The weapon's "SwingTrail" is enabled during swings; a short
	hit-stop pauses the local swing on CombatFX "Hit" from our own character.

	API: CombatController:GetLockTarget() -> Model?, :SetLockTarget(model?), :IsCharging() -> bool,
	     :IsBlocking() -> bool, :GetComboIndex() -> number
	Remotes: fires CombatAction, Sprint; listens to CombatFX (Swing, Hit).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Balance = require(Config:WaitForChild("Balance"))
local Items = require(Config:WaitForChild("Items"))
local Theme = require(Config:WaitForChild("Theme"))

local player = Players.LocalPlayer

local CombatController = {
	Name = "CombatController",
	Priority = 20,
}

------------------------------------------------------------------------------------------
-- Poses (degrees, applied in torso space: pitch X, yaw Y, roll Z via fromEulerAnglesYXZ)
------------------------------------------------------------------------------------------

type Pose = { R: { number }?, L: { number }?, W: { number }? }

local POSES: { [string]: Pose } = {
	SlashAWind = { R = { 80, -70, 25 }, L = { 20, 0, -10 }, W = { 0, -22, 0 } },
	SlashAHit = { R = { 85, 75, 5 }, L = { 10, 0, -15 }, W = { -6, 26, 0 } },
	SlashBWind = { R = { 85, 65, 0 }, L = { 20, 0, -10 }, W = { 0, 24, 0 } },
	SlashBHit = { R = { 75, -80, 20 }, L = { 10, 0, -15 }, W = { -6, -26, 0 } },
	OverheadWind = { R = { 170, 0, 5 }, L = { 150, 15, 0 }, W = { 10, 0, 0 } },
	OverheadHit = { R = { 35, 0, 0 }, L = { 40, 10, 0 }, W = { -16, 0, 0 } },
	HeavyCharge = { R = { 160, -30, 10 }, L = { 120, 30, 0 }, W = { 8, -30, 0 } },
	HeavyHit = { R = { 25, 20, 0 }, L = { 40, 15, 0 }, W = { -20, 22, 0 } },
	RangedAim = { R = { 90, -5, 0 }, L = { 85, 35, 0 }, W = { 0, -8, 0 } },
	RangedRecoil = { R = { 108, -5, 0 }, L = { 95, 35, 0 }, W = { 4, -8, 0 } },
	Block = { R = { 82, 38, 0 }, L = { 82, -38, 0 }, W = { -5, 0, 0 } },
	SpecialWind = { R = { 120, -90, 30 }, L = { 40, 0, -25 }, W = { 0, -40, 0 } },
	SpecialHit = { R = { 80, 95, 0 }, L = { 30, 0, -30 }, W = { -10, 42, 0 } },
	Dodge = { R = { -20, 0, 10 }, L = { -20, 0, -10 }, W = { -22, 0, 0 } },
}

type Joints = {
	R: Motor6D?,
	L: Motor6D?,
	W: Motor6D?,
	Orig: { [Motor6D]: CFrame },
	Tweens: { Tween },
	Token: number,
	Glow: PointLight?,
	GlowTween: Tween?,
}

local jointCache: { [Model]: Joints } = setmetatable({}, { __mode = "k" }) :: any

local function findMotor(char: Model, partName: string, motorName: string): Motor6D?
	local part = char:FindFirstChild(partName)
	local m = part and part:FindFirstChild(motorName)
	if m and m:IsA("Motor6D") then
		return m
	end
	return nil
end

local function getJoints(char: Model): Joints?
	local cached = jointCache[char]
	if cached then
		if (cached.R == nil or cached.R.Parent ~= nil) and (cached.W == nil or cached.W.Parent ~= nil) then
			return cached
		end
	end
	local r = findMotor(char, "RightUpperArm", "RightShoulder") or findMotor(char, "Torso", "Right Shoulder")
	local l = findMotor(char, "LeftUpperArm", "LeftShoulder") or findMotor(char, "Torso", "Left Shoulder")
	local w = findMotor(char, "UpperTorso", "Waist") or findMotor(char, "HumanoidRootPart", "RootJoint")
	if not r and not l and not w then
		return nil
	end
	local orig = {}
	for _, m in ipairs({ r, l, w }) do
		if m then
			orig[m] = m.C0
		end
	end
	local j: Joints = { R = r, L = l, W = w, Orig = orig, Tweens = {}, Token = 0, Glow = nil, GlowTween = nil }
	jointCache[char] = j
	return j
end

local function poseCFrame(orig: CFrame, deg: { number }?): CFrame
	if not deg then
		return orig
	end
	local rot = CFrame.fromEulerAnglesYXZ(math.rad(deg[1] or 0), math.rad(deg[2] or 0), math.rad(deg[3] or 0))
	return CFrame.new(orig.Position) * rot * orig.Rotation
end

local function cancelTweens(j: Joints)
	for _, t in ipairs(j.Tweens) do
		t:Cancel()
	end
	table.clear(j.Tweens)
end

-- Tweens the character to a pose (nil = rest) over `time` seconds.
local function applyPose(char: Model, poseName: string?, time: number, style: Enum.EasingStyle?)
	local j = getJoints(char)
	if not j then
		return
	end
	cancelTweens(j)
	local pose = if poseName then POSES[poseName] else nil
	local info = TweenInfo.new(math.max(0.01, time), style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local pairsList: { { any } } = { { j.R, pose and pose.R }, { j.L, pose and pose.L }, { j.W, pose and pose.W } }
	for _, pair in ipairs(pairsList) do
		local motor: Motor6D? = pair[1]
		if motor and motor.Parent then
			local orig = j.Orig[motor]
			local target = poseCFrame(orig, pair[2])
			local tw = TweenService:Create(motor, info, { C0 = target })
			table.insert(j.Tweens, tw)
			tw:Play()
		end
	end
end

local function pauseTweens(char: Model, seconds: number)
	local j = jointCache[char]
	if not j then
		return
	end
	local list = table.clone(j.Tweens)
	for _, t in ipairs(list) do
		if t.PlaybackState == Enum.PlaybackState.Playing then
			t:Pause()
		end
	end
	task.delay(seconds, function()
		for _, t in ipairs(list) do
			if t.PlaybackState == Enum.PlaybackState.Paused then
				t:Play()
			end
		end
	end)
end

local function findWeapon(char: Model): Instance?
	return char:FindFirstChild("RiftWeapon", true)
end

local function setTrail(char: Model, on: boolean)
	local weapon = findWeapon(char)
	if not weapon then
		return
	end
	for _, d in ipairs(weapon:GetDescendants()) do
		if d:IsA("Trail") and d.Name == "SwingTrail" then
			d.Enabled = on
		end
	end
end

local function weaponPart(char: Model): BasePart?
	local weapon = findWeapon(char)
	if not weapon then
		return nil
	end
	if weapon:IsA("Model") and weapon.PrimaryPart then
		return weapon.PrimaryPart
	end
	return weapon:FindFirstChildWhichIsA("BasePart", true)
end

local function glowColor(weaponId: string?): Color3
	local def = Items.Get(weaponId)
	if def and def.Colors and typeof(def.Colors.Glow) == "Color3" then
		return def.Colors.Glow
	end
	return Theme.Colors.Accent
end

local function setChargeGlow(char: Model, on: boolean, chargeTime: number?, weaponId: string?)
	local j = getJoints(char)
	if not j then
		return
	end
	if j.GlowTween then
		j.GlowTween:Cancel()
		j.GlowTween = nil
	end
	if not on then
		if j.Glow then
			local g = j.Glow
			j.Glow = nil
			local fade = TweenService:Create(g, Theme.Tweens.Fast, { Brightness = 0 })
			fade:Play()
			fade.Completed:Once(function()
				g:Destroy()
			end)
		end
		return
	end
	local part = weaponPart(char) or char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	if not part or not part:IsA("BasePart") then
		return
	end
	local light = j.Glow
	if not light or light.Parent ~= part then
		if light then
			light:Destroy()
		end
		light = Instance.new("PointLight")
		light.Name = "RiftChargeGlow"
		light.Shadows = false
		light.Parent = part
		j.Glow = light
	end
	local l = light :: PointLight
	l.Color = glowColor(weaponId)
	l.Brightness = 0.2
	l.Range = 4
	local tw = TweenService:Create(l, TweenInfo.new(math.max(0.1, chargeTime or 0.5), Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = 5, Range = 11 })
	j.GlowTween = tw
	tw:Play()
end

-- Swing sequence: windup -> strike (trail on) -> recover. `pace` scales timings.
local function playSwing(char: Model, kind: string, pace: number, onStrike: (() -> ())?)
	local j = getJoints(char)
	if not j then
		return
	end
	j.Token += 1
	local token = j.Token
	local wind, hit
	if kind == "A" then
		wind, hit = "SlashAWind", "SlashAHit"
	elseif kind == "B" then
		wind, hit = "SlashBWind", "SlashBHit"
	elseif kind == "Finisher" then
		wind, hit = "OverheadWind", "OverheadHit"
	elseif kind == "Heavy" then
		wind, hit = nil, "HeavyHit"
	elseif kind == "Special" then
		wind, hit = "SpecialWind", "SpecialHit"
	else
		wind, hit = "RangedAim", "RangedRecoil"
	end
	local windTime = 0.09 * pace
	local hitTime = 0.08 * pace
	local holdTime = 0.12 * pace
	local recoverTime = 0.22 * pace
	local ranged = kind == "Ranged"
	task.spawn(function()
		if wind then
			applyPose(char, wind, windTime, Enum.EasingStyle.Quad)
			task.wait(windTime)
			if j.Token ~= token then
				return
			end
		end
		if not ranged then
			setTrail(char, true)
		end
		applyPose(char, hit, hitTime, if ranged then Enum.EasingStyle.Quad else Enum.EasingStyle.Back)
		if onStrike then
			onStrike()
		end
		task.wait(hitTime + holdTime)
		if not ranged then
			setTrail(char, false)
		end
		if j.Token ~= token then
			return
		end
		if char:GetAttribute("Blocking") == true then
			applyPose(char, "Block", recoverTime)
		elseif char:GetAttribute("HeavyCharging") == true then
			applyPose(char, "HeavyCharge", recoverTime)
		else
			applyPose(char, nil, recoverTime, Enum.EasingStyle.Sine)
		end
	end)
end

local function holdPose(char: Model, poseName: string?, time: number)
	local j = getJoints(char)
	if not j then
		return
	end
	j.Token += 1
	applyPose(char, poseName, time)
end

------------------------------------------------------------------------------------------
-- State
------------------------------------------------------------------------------------------

local lightDown = false
local lightToken = 0
local heavyStarted = false
local heavyStartAt = 0
local heavyToken = 0
local comboIndex = 0
local lastLightAt = 0
local nextAttackAt = 0
local bufferedLight = false
local blocking = false
local nextDodgeAt = 0
local lockTarget: Model? = nil
local lockGui: BillboardGui? = nil
local lockSpin: Frame? = nil
local lockTween: Tween? = nil
local sprintHeld = false
local sprintSent = false
local sprintSentAt = 0
local moving = false
local savedAutoRotate: boolean? = nil

function CombatController:Init(registry)
	self.Registry = registry
end

function CombatController:GetLockTarget(): Model?
	return lockTarget
end

function CombatController:IsCharging(): boolean
	return heavyStarted
end

function CombatController:IsBlocking(): boolean
	return blocking
end

function CombatController:GetComboIndex(): number
	return comboIndex
end

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

local function alive(): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, root
end

function CombatController:_combat(): { [string]: any }
	local state = self.Registry.ClientState
	local c = state and state:GetCombat()
	return if type(c) == "table" then c else {}
end

function CombatController:_weaponDef()
	return Items.Get(self:_combat().WeaponId)
end

function CombatController:_aim(): Vector3?
	local input = self.Registry.InputController
	if input and input.GetAim then
		return input:GetAim()
	end
	local _, _, root = alive()
	return if root then root.Position + root.CFrame.LookVector * 20 else nil
end

function CombatController:_serverNow(): number
	local state = self.Registry.ClientState
	return if state and state.ServerNow then state:ServerNow() else workspace:GetServerTimeNow()
end

-- Turn the character toward a world point (flat). Client owns its character's physics.
local function faceToward(point: Vector3?)
	if not point then
		return
	end
	local _, hum, root = alive()
	if not hum or not root or hum.Sit or hum.PlatformStand then
		return
	end
	local flat = Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z)
	if flat.Magnitude < 0.5 then
		return
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
end

local function fire(action: string, data: { [string]: any }?)
	Net.Event("CombatAction"):FireServer(action, data)
end

function CombatController:_playSound(name: string)
	local fx = self.Registry.EffectsController
	if fx and fx.PlaySound then
		fx:PlaySound(name)
	end
end

------------------------------------------------------------------------------------------
-- Light / heavy
------------------------------------------------------------------------------------------

function CombatController:_interval(): number
	local speed = tonumber(self:_combat().WeaponAttackSpeed) or Balance.Player.UnarmedAttackSpeed
	return 1 / math.max(0.25, speed) * 1.02
end

function CombatController:_doLight()
	local char, _, _ = alive()
	if not char or blocking or heavyStarted then
		return
	end
	local now = os.clock()
	if now < nextAttackAt then
		if nextAttackAt - now <= Balance.Combo.BufferTime and not bufferedLight then
			bufferedLight = true
			task.delay(nextAttackAt - now, function()
				bufferedLight = false
				self:_doLight()
			end)
		end
		return
	end
	local interval = self:_interval()
	nextAttackAt = now + interval
	local aim = self:_aim()
	faceToward(aim)
	local combat = self:_combat()
	local pace = math.clamp(interval / 0.45, 0.55, 1.4)
	if combat.WeaponType == "Ranged" then
		fire("Fire", { Aim = aim })
		playSwing(char, "Ranged", pace)
		comboIndex = 0
	else
		local def = self:_weaponDef()
		local chain = (def and def.Combo and def.Combo.Light) or { 1, 1.1, 1.3 }
		if now - lastLightAt <= Balance.Combo.ResetTime then
			comboIndex += 1
		else
			comboIndex = 1
		end
		if comboIndex > #chain then
			comboIndex = 1
		end
		local finisher = comboIndex == #chain and #chain > 1
		fire("Light", { Aim = aim })
		playSwing(char, if finisher then "Finisher" elseif comboIndex % 2 == 1 then "A" else "B", pace)
	end
	lastLightAt = now
end

function CombatController:_startHeavy()
	local char = alive()
	if not char or heavyStarted or blocking then
		return
	end
	heavyStarted = true
	heavyStartAt = os.clock()
	heavyToken += 1
	local token = heavyToken
	fire("Heavy", { Phase = "Start" })
	local def = self:_weaponDef()
	local heavy = def and def.Combo and def.Combo.Heavy
	local chargeTime = (heavy and heavy.ChargeTime) or 0.5
	local combat = self:_combat()
	if combat.WeaponType == "Ranged" then
		holdPose(char, "RangedAim", 0.15)
	else
		holdPose(char, "HeavyCharge", 0.2)
	end
	setChargeGlow(char, true, chargeTime, combat.WeaponId)
	task.delay(chargeTime, function()
		if heavyStarted and heavyToken == token then
			local cam = self.Registry.CameraController
			if cam and cam.PunchFOV then
				cam:PunchFOV(-3, 0.25)
			end
			local fx = self.Registry.EffectsController
			local part = weaponPart(char)
			if fx and fx.Burst and part then
				fx:Burst(part.Position, glowColor(combat.WeaponId), 1.2)
			end
		end
	end)
	task.delay(Balance.Heavy.MaxHoldTime - 0.05, function()
		if heavyStarted and heavyToken == token then
			self:_releaseHeavy()
		end
	end)
end

function CombatController:_releaseHeavy()
	if not heavyStarted then
		return
	end
	heavyStarted = false
	heavyToken += 1
	local char = player.Character
	local aim = self:_aim()
	faceToward(aim)
	fire("Heavy", { Phase = "Release", Aim = aim })
	local charge = os.clock() - heavyStartAt
	local combat = self:_combat()
	if char then
		setChargeGlow(char, false)
		if charge >= Balance.Heavy.MinCharge then
			playSwing(char, if combat.WeaponType == "Ranged" then "Ranged" else "Heavy", 1.1)
		else
			playSwing(char, if combat.WeaponType == "Ranged" then "Ranged" else "A", 0.8)
		end
	end
	nextAttackAt = os.clock() + self:_interval()
	comboIndex = 0
	-- Block was pressed during the charge: raise it now.
	local input = self.Registry.InputController
	if input and input.IsHeld and input:IsHeld("Block") then
		task.delay(0.05, function()
			if input:IsHeld("Block") then
				self:_setBlock(true)
			end
		end)
	end
end

function CombatController:_cancelHeavyLocal()
	if heavyStarted then
		heavyStarted = false
		heavyToken += 1
		local char = player.Character
		if char then
			setChargeGlow(char, false)
			holdPose(char, nil, 0.2)
		end
	end
end

------------------------------------------------------------------------------------------
-- Block / dodge / special
------------------------------------------------------------------------------------------

function CombatController:_setBlock(on: boolean)
	if on then
		local char = alive()
		if not char or blocking or heavyStarted then
			return
		end
		blocking = true
		fire("Block", { On = true })
		holdPose(char, "Block", 0.12)
	else
		if not blocking then
			return
		end
		blocking = false
		fire("Block", { On = false })
		local char = player.Character
		if char then
			holdPose(char, nil, 0.18)
		end
	end
	self:_updateSprint()
end

function CombatController:_dodge()
	local char, hum, root = alive()
	if not char or not hum or not root then
		return
	end
	local now = os.clock()
	if now < nextDodgeAt then
		return
	end
	nextDodgeAt = now + Balance.Dodge.Cooldown
	local dir = hum.MoveDirection
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.1 then
		local look = root.CFrame.LookVector
		dir = Vector3.new(look.X, 0, look.Z)
	end
	if dir.Magnitude < 0.01 then
		dir = Vector3.new(0, 0, -1)
	end
	dir = dir.Unit
	-- The server cancels heavy + block on dodge; mirror it locally.
	self:_cancelHeavyLocal()
	blocking = false
	fire("Dodge", { Dir = dir })
	faceToward(root.Position + dir * 4)
	holdPose(char, "Dodge", 0.08)
	task.delay(Balance.Dodge.Duration, function()
		if char.Parent and not blocking and not heavyStarted then
			holdPose(char, nil, 0.2)
		end
	end)
	local cam = self.Registry.CameraController
	if cam and cam.PunchFOV then
		cam:PunchFOV(6, Balance.Dodge.Duration + 0.15)
	end
end

function CombatController:_special()
	local char = alive()
	if not char or blocking then
		return
	end
	local readyAt = char:GetAttribute("SpecialReadyAt")
	if type(readyAt) == "number" and readyAt > self:_serverNow() + 0.1 then
		self:_playSound("Error")
		return
	end
	self:_cancelHeavyLocal()
	local aim = self:_aim()
	faceToward(aim)
	fire("Special", { Aim = aim })
	local combat = self:_combat()
	playSwing(char, if combat.WeaponType == "Ranged" then "Ranged" else "Special", 1.15)
	nextAttackAt = os.clock() + 0.35
	comboIndex = 0
end

------------------------------------------------------------------------------------------
-- Lock-on
------------------------------------------------------------------------------------------

local function targetPart(model: Model): BasePart?
	local p = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if p and p:IsA("BasePart") then
		return p
	end
	return nil
end

local function targetAlive(model: Model): boolean
	if not model.Parent then
		return false
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then
		return false
	end
	return targetPart(model) ~= nil
end

local function findBestTarget(exclude: Model?): Model?
	local camera = workspace.CurrentCamera
	local _, _, root = alive()
	if not camera or not root then
		return nil
	end
	local range = Balance.Feel.LockOnRange
	local vp = camera.ViewportSize
	local best, bestScore = nil, math.huge
	for _, inst in ipairs(CollectionService:GetTagged("Enemy")) do
		if inst:IsA("Model") and inst ~= exclude and targetAlive(inst) then
			local part = targetPart(inst) :: BasePart
			local dist = (part.Position - root.Position).Magnitude
			if dist <= range then
				local screen, onScreen = camera:WorldToViewportPoint(part.Position)
				if onScreen and screen.Z > 0 then
					local dx = (screen.X - vp.X / 2) / math.max(1, vp.X / 2)
					local dy = (screen.Y - vp.Y / 2) / math.max(1, vp.Y / 2)
					local score = dist / range + math.sqrt(dx * dx + dy * dy) * 1.2
					if score < bestScore then
						best, bestScore = inst, score
					end
				end
			end
		end
	end
	return best
end

function CombatController:_buildLockGui(): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "RiftLockOn"
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromScale(4, 4)
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local spin = Instance.new("Frame")
	spin.Name = "Spin"
	spin.AnchorPoint = Vector2.new(0.5, 0.5)
	spin.Position = UDim2.fromScale(0.5, 0.5)
	spin.Size = UDim2.fromScale(0.62, 0.62)
	spin.BackgroundTransparency = 1
	spin.Rotation = 45
	spin.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Danger
	stroke.Thickness = 2.5
	stroke.Transparency = 0.1
	stroke.Parent = spin
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.15, 0)
	c.Parent = spin

	local dot = Instance.new("Frame")
	dot.Name = "Core"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromScale(0.14, 0.14)
	dot.BackgroundColor3 = Theme.Colors.Danger
	dot.BorderSizePixel = 0
	dot.Parent = gui
	local dc = Instance.new("UICorner")
	dc.CornerRadius = UDim.new(1, 0)
	dc.Parent = dot

	-- Four corner brackets.
	for i = 0, 3 do
		local bracket = Instance.new("Frame")
		bracket.Name = "Bracket" .. i
		bracket.AnchorPoint = Vector2.new(0.5, 0.5)
		local x = if i % 2 == 0 then 0.08 else 0.92
		local y = if i < 2 then 0.08 else 0.92
		bracket.Position = UDim2.fromScale(x, y)
		bracket.Size = UDim2.fromScale(0.16, 0.16)
		bracket.BackgroundTransparency = 1
		bracket.Parent = gui
		local bs = Instance.new("UIStroke")
		bs.Color = Theme.Colors.Warning
		bs.Thickness = 2
		bs.Parent = bracket
	end

	gui.Parent = player:WaitForChild("PlayerGui")
	lockSpin = spin
	return gui
end

function CombatController:SetLockTarget(model: Model?)
	if model ~= nil and not (typeof(model) == "Instance" and model:IsA("Model") and targetAlive(model)) then
		model = nil
	end
	lockTarget = model
	if not lockGui then
		lockGui = self:_buildLockGui()
	end
	local gui = lockGui :: BillboardGui
	if lockTween then
		lockTween:Cancel()
		lockTween = nil
	end
	local _, hum = alive()
	if model then
		gui.Adornee = targetPart(model)
		gui.Enabled = true
		if lockSpin then
			lockSpin.Rotation = 45
			lockSpin.Size = UDim2.fromScale(1, 1)
			TweenService:Create(lockSpin, Theme.Tweens.Pop, { Size = UDim2.fromScale(0.62, 0.62) }):Play()
			local spinTween = TweenService:Create(lockSpin, TweenInfo.new(2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 405 })
			lockTween = spinTween
			spinTween:Play()
		end
		if hum and savedAutoRotate == nil then
			savedAutoRotate = hum.AutoRotate
			hum.AutoRotate = false
		end
	else
		gui.Enabled = false
		gui.Adornee = nil
		if hum and savedAutoRotate ~= nil then
			hum.AutoRotate = savedAutoRotate
		end
		savedAutoRotate = nil
	end
end

function CombatController:_toggleLock()
	if lockTarget then
		self:SetLockTarget(nil)
		return
	end
	local best = findBestTarget(nil)
	if best then
		self:SetLockTarget(best)
	else
		self:_playSound("Error")
	end
end

function CombatController:_updateLock(dt: number)
	local target = lockTarget
	if not target then
		return
	end
	local _, hum, root = alive()
	if not hum or not root then
		self:SetLockTarget(nil)
		return
	end
	if not targetAlive(target) then
		-- Auto-retarget on kill.
		self:SetLockTarget(findBestTarget(target))
		return
	end
	local part = targetPart(target) :: BasePart
	if (part.Position - root.Position).Magnitude > Balance.Feel.LockOnRange * 1.4 then
		self:SetLockTarget(nil)
		return
	end
	-- Face the target while locked (not while sprinting away or sitting).
	if player:GetAttribute("Sprinting") ~= true and not hum.Sit and not hum.PlatformStand then
		local flat = Vector3.new(part.Position.X - root.Position.X, 0, part.Position.Z - root.Position.Z)
		if flat.Magnitude > 1 then
			local current = root.CFrame.LookVector
			local desired = flat.Unit
			local alpha = 1 - math.exp(-12 * dt)
			local look = Vector3.new(current.X, 0, current.Z):Lerp(desired, alpha)
			if look.Magnitude > 1e-3 then
				root.CFrame = CFrame.lookAt(root.Position, root.Position + look.Unit)
			end
		end
		hum.AutoRotate = false
	else
		hum.AutoRotate = true
	end
end

------------------------------------------------------------------------------------------
-- Sprint
------------------------------------------------------------------------------------------

function CombatController:_autoSprint(): boolean
	local state = self.Registry.ClientState
	local settings = state and state:Get("Settings")
	return type(settings) == "table" and settings.AutoSprint == true
end

function CombatController:_sendSprint(on: boolean)
	sprintSent = on
	sprintSentAt = os.clock()
	Net.Event("Sprint"):FireServer(on)
end

-- Reconciles the wanted sprint state with what the server has (Player attribute "Sprinting").
function CombatController:_updateSprint()
	local char = alive()
	local want = char ~= nil and not blocking and not heavyStarted and (sprintHeld or (self:_autoSprint() and moving))
	local serverOn = player:GetAttribute("Sprinting") == true
	local now = os.clock()
	local minGap = 1 / math.max(1, (Balance.RateLimits.Sprint or 4)) + 0.02
	if want then
		if not sprintSent then
			if now - sprintSentAt >= minGap then
				self:_sendSprint(true)
			end
		elseif not serverOn and now - sprintSentAt > 1 then
			-- Server ended sprint (exhaustion): retry once stamina has recovered.
			local stamina = char and char:GetAttribute("Stamina")
			if type(stamina) ~= "number" or stamina >= Balance.Stamina.ExhaustedRecover then
				self:_sendSprint(true)
			end
		end
	else
		if (sprintSent or serverOn) and now - sprintSentAt >= minGap then
			self:_sendSprint(false)
		end
	end
end

------------------------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------------------------

function CombatController:_onAction(action: string, state: string)
	local begin = state == "Begin"
	if action == "Light" then
		if begin then
			lightDown = true
			lightToken += 1
			local token = lightToken
			task.delay(Balance.Heavy.MinCharge, function()
				if lightDown and lightToken == token and not heavyStarted then
					self:_startHeavy()
				end
			end)
		else
			if not lightDown then
				return
			end
			lightDown = false
			lightToken += 1
			if heavyStarted then
				self:_releaseHeavy()
			else
				self:_doLight()
			end
		end
	elseif action == "Heavy" then
		if begin then
			self:_startHeavy()
		else
			self:_releaseHeavy()
		end
	elseif action == "Block" then
		self:_setBlock(begin)
	elseif action == "Dodge" then
		if begin then
			self:_dodge()
		end
	elseif action == "Special" then
		if begin then
			self:_special()
		end
	elseif action == "LockOn" then
		if begin then
			self:_toggleLock()
		end
	elseif action == "Sprint" then
		sprintHeld = begin
		self:_updateSprint()
	end
end

------------------------------------------------------------------------------------------
-- Other players (CombatFX / attributes)
------------------------------------------------------------------------------------------

function CombatController:_onCombatFX(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.Kind
	local source = payload.Source
	local extra = if type(payload.Extra) == "table" then payload.Extra else {}
	local myChar = player.Character
	if kind == "Swing" then
		if typeof(source) ~= "Instance" or not source:IsA("Model") or source == myChar then
			return
		end
		if not Players:GetPlayerFromCharacter(source) then
			return
		end
		local swingKind
		if extra.Ranged then
			swingKind = "Ranged"
		elseif extra.Heavy then
			swingKind = "Heavy"
		elseif extra.Finisher then
			swingKind = "Finisher"
		elseif (tonumber(extra.Index) or 1) % 2 == 0 then
			swingKind = "B"
		else
			swingKind = "A"
		end
		setChargeGlow(source, false)
		playSwing(source, swingKind, 1)
	elseif kind == "Special" then
		if typeof(source) == "Instance" and source:IsA("Model") and source ~= myChar and Players:GetPlayerFromCharacter(source) then
			playSwing(source, "Special", 1.15)
		end
	elseif kind == "Hit" then
		if myChar and extra.Attacker == myChar then
			pauseTweens(myChar, Balance.Combo.HitStop)
		end
	end
end

function CombatController:_watchCharacter(p: Player, char: Model)
	local isLocal = p == player
	char:GetAttributeChangedSignal("Blocking"):Connect(function()
		local on = char:GetAttribute("Blocking") == true
		if isLocal then
			if not on and blocking then
				-- Guard broken / dropped by the server while still held.
				blocking = false
				holdPose(char, nil, 0.2)
			end
		elseif on then
			holdPose(char, "Block", 0.12)
		else
			holdPose(char, nil, 0.18)
		end
	end)
	char:GetAttributeChangedSignal("HeavyCharging"):Connect(function()
		local on = char:GetAttribute("HeavyCharging") == true
		if isLocal then
			if not on and heavyStarted and os.clock() - heavyStartAt > 0.4 then
				-- Server dropped the charge (stun, dodge, auto-release).
				self:_cancelHeavyLocal()
			end
			return
		end
		if on then
			holdPose(char, "HeavyCharge", 0.2)
			setChargeGlow(char, true, 0.6, nil)
		else
			setChargeGlow(char, false)
		end
	end)
end

------------------------------------------------------------------------------------------

function CombatController:_onLocalCharacter(char: Model)
	lightDown = false
	heavyStarted = false
	blocking = false
	comboIndex = 0
	sprintSent = false
	savedAutoRotate = nil
	self:SetLockTarget(nil)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum or not hum:IsA("Humanoid") then
		return
	end
	hum:GetPropertyChangedSignal("MoveDirection"):Connect(function()
		local nowMoving = hum.MoveDirection.Magnitude > 0.1
		if nowMoving ~= moving then
			moving = nowMoving
			self:_updateSprint()
		end
	end)
	hum.Died:Connect(function()
		self:SetLockTarget(nil)
		setChargeGlow(char, false)
		heavyStarted = false
		blocking = false
	end)
end

function CombatController:Start()
	local input = self.Registry.InputController
	if input and input.Action then
		input.Action:Connect(function(action, state)
			self:_onAction(action, state)
		end)
	else
		warn("[CombatController] InputController missing; combat input disabled")
	end

	Net.Event("CombatFX").OnClientEvent:Connect(function(payload)
		self:_onCombatFX(payload)
	end)

	local function watchPlayer(p: Player)
		p.CharacterAdded:Connect(function(char)
			self:_watchCharacter(p, char)
			if p == player then
				task.spawn(function()
					self:_onLocalCharacter(char)
				end)
			end
		end)
		if p.Character then
			self:_watchCharacter(p, p.Character)
			if p == player then
				task.spawn(function()
					self:_onLocalCharacter(p.Character :: Model)
				end)
			end
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, p in ipairs(Players:GetPlayers()) do
		watchPlayer(p)
	end

	player:GetAttributeChangedSignal("Sprinting"):Connect(function()
		self:_updateSprint()
	end)

	local state = self.Registry.ClientState
	if state and state.OnChanged then
		state:OnChanged("Settings", function()
			self:_updateSprint()
		end)
	end

	RunService.Heartbeat:Connect(function(dt)
		self:_updateLock(dt)
	end)

	-- 4 Hz reconcile for sprint retries (exhaustion recovery, rate-limit spacing).
	task.spawn(function()
		while true do
			task.wait(0.25)
			self:_updateSprint()
		end
	end)
end

return CombatController
