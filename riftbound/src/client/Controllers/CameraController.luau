--[[
	CameraController (Controller, Priority 15). CLIENT_API.md "CameraController".

	Works on top of Roblox's default camera (CameraType Custom) instead of replacing it:
	  * Shake: an offset CFrame applied right after the default camera updates and removed right
	    before its next update, so it never drifts the player's camera rotation.
	  * FOV: base Balance.Feel.FOV, Balance.Feel.SprintFOV while the Player attribute "Sprinting"
	    (server-owned) is true, plus short FOV punches. Smoothly interpolated.
	  * Over-the-shoulder: Humanoid.CameraOffset eased to a right-shoulder offset while enabled
	    (automatically while a ranged weapon is equipped, or forced with SetShoulder).
	  * Lock-on soft follow: while CombatController:GetLockTarget() returns a model the camera yaw
	    (and a little pitch) is eased toward the target around the camera focus.

	API
	  CameraController:Shake(intensity, duration?, at?)   intensity ~0.05..1 (Balance.Feel.*Shake);
	      respects Settings.Shake; `at` (Vector3, optional) applies distance falloff
	      (Balance.Feel.ShakeFalloff studs = zero).
	  CameraController:PunchFOV(amount, duration?)        degrees added, decays over duration
	  CameraController:SetShoulder(on: boolean?)           true / false force, nil = automatic
	  CameraController:IsShoulder() -> boolean
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Balance = require(Config:WaitForChild("Balance"))

local player = Players.LocalPlayer

local CameraController = {
	Name = "CameraController",
	Priority = 15,
}

local SHOULDER_OFFSET = Vector3.new(1.9, 0.35, 0)
local MAX_SHAKE_ANGLE = math.rad(2.6)
local MAX_SHAKE_OFFSET = 0.45
local MAX_TRAUMA = 1.2
local LOCK_FOLLOW_RATE = 4 -- per second

local trauma = 0
local traumaDecay = 1.6
local shakeOffset = CFrame.identity
local shakeApplied = false
local noiseSeed = math.random() * 1000

local fovPunch = 0
local fovPunchDecay = 0
local currentFov = Balance.Feel.FOV
local shoulderForced: boolean? = nil
local shoulderAlpha = 0

function CameraController:Init(registry)
	self.Registry = registry
end

local function shakeEnabled(self): boolean
	local state = self.Registry and self.Registry.ClientState
	local settings = state and state:Get("Settings")
	if type(settings) == "table" and settings.Shake == false then
		return false
	end
	return true
end

function CameraController:Shake(intensity: number, duration: number?, at: Vector3?)
	if type(intensity) ~= "number" or intensity <= 0 then
		return
	end
	if not shakeEnabled(self) then
		return
	end
	local amount = intensity
	if at then
		local camera = workspace.CurrentCamera
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local from = if root and root:IsA("BasePart") then root.Position elseif camera then camera.Focus.Position else at
		local dist = (from - at).Magnitude
		local falloff = math.max(1, Balance.Feel.ShakeFalloff)
		amount *= math.clamp(1 - dist / falloff, 0, 1)
		if amount <= 0.005 then
			return
		end
	end
	trauma = math.min(MAX_TRAUMA, trauma + amount)
	local d = duration or 0.35
	-- Longer shakes decay more slowly.
	traumaDecay = math.clamp(trauma / math.max(0.1, d), 0.6, 6)
end

function CameraController:PunchFOV(amount: number, duration: number?)
	if type(amount) ~= "number" then
		return
	end
	fovPunch = math.clamp(fovPunch + amount, -20, 20)
	fovPunchDecay = math.abs(fovPunch) / math.max(0.05, duration or 0.25)
end

function CameraController:SetShoulder(on: boolean?)
	shoulderForced = on
end

function CameraController:IsShoulder(): boolean
	if shoulderForced ~= nil then
		return shoulderForced
	end
	local state = self.Registry and self.Registry.ClientState
	local combat = state and state:GetCombat()
	return type(combat) == "table" and combat.WeaponType == "Ranged"
end

------------------------------------------------------------------------------------------

local function noise(t: number, k: number): number
	return math.noise(noiseSeed + k * 31.7, t * 18)
end

function CameraController:_preCamera()
	-- Remove last frame's shake so the default camera reads its true rotation.
	local camera = workspace.CurrentCamera
	if camera and shakeApplied then
		camera.CFrame = camera.CFrame * shakeOffset:Inverse()
		shakeApplied = false
	end
end

function CameraController:_lockFollow(camera: Camera, dt: number)
	local combat = self.Registry and self.Registry.CombatController
	if not combat or not combat.GetLockTarget then
		return
	end
	local target = combat:GetLockTarget()
	if not target then
		return
	end
	local part = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
	if not part or not part:IsA("BasePart") then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local focus = camera.Focus.Position
	local camPos = camera.CFrame.Position
	local toTarget = part.Position - focus
	if toTarget.Magnitude < 2 then
		return
	end
	local distance = (camPos - focus).Magnitude
	local look = camera.CFrame.LookVector
	-- Desired look: toward the target, pitched slightly downward.
	local flat = Vector3.new(toTarget.X, 0, toTarget.Z)
	if flat.Magnitude < 0.1 then
		return
	end
	local pitch = math.clamp(math.atan2(toTarget.Y, flat.Magnitude) - math.rad(12), math.rad(-50), math.rad(20))
	local desired = (flat.Unit * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)).Unit
	local alpha = 1 - math.exp(-LOCK_FOLLOW_RATE * dt)
	local newLook = look:Lerp(desired, alpha)
	if newLook.Magnitude < 1e-3 then
		return
	end
	newLook = newLook.Unit
	local newPos = focus - newLook * distance
	camera.CFrame = CFrame.lookAt(newPos, newPos + newLook)
end

function CameraController:_postCamera(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end

	self:_lockFollow(camera, dt)

	-- FOV
	local sprinting = player:GetAttribute("Sprinting") == true
	local baseFov = if sprinting then Balance.Feel.SprintFOV else Balance.Feel.FOV
	if fovPunch ~= 0 then
		local step = fovPunchDecay * dt
		if math.abs(fovPunch) <= step then
			fovPunch = 0
		else
			fovPunch -= math.sign(fovPunch) * step
		end
	end
	currentFov += (baseFov - currentFov) * (1 - math.exp(-8 * dt))
	camera.FieldOfView = math.clamp(currentFov + fovPunch, 30, 110)

	-- Over-the-shoulder offset
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		local want = if self:IsShoulder() then 1 else 0
		shoulderAlpha += (want - shoulderAlpha) * (1 - math.exp(-6 * dt))
		if math.abs(want - shoulderAlpha) < 0.001 then
			shoulderAlpha = want
		end
		local zoom = (camera.CFrame.Position - camera.Focus.Position).Magnitude
		-- First person: no shoulder offset.
		local offset = if zoom < 1.5 then Vector3.zero else SHOULDER_OFFSET * shoulderAlpha
		if hum.CameraOffset ~= offset then
			hum.CameraOffset = offset
		end
	end

	-- Shake
	if trauma > 0 then
		trauma = math.max(0, trauma - traumaDecay * dt)
		local s = trauma * trauma
		local t = os.clock()
		shakeOffset = CFrame.new(noise(t, 1) * MAX_SHAKE_OFFSET * s, noise(t, 2) * MAX_SHAKE_OFFSET * s, 0)
			* CFrame.Angles(noise(t, 3) * MAX_SHAKE_ANGLE * s, noise(t, 4) * MAX_SHAKE_ANGLE * s, noise(t, 5) * MAX_SHAKE_ANGLE * 0.6 * s)
		camera.CFrame = camera.CFrame * shakeOffset
		shakeApplied = true
	else
		shakeOffset = CFrame.identity
	end
end

function CameraController:Start()
	RunService:BindToRenderStep("RiftboundCameraPre", Enum.RenderPriority.Camera.Value - 1, function()
		self:_preCamera()
	end)
	RunService:BindToRenderStep("RiftboundCameraPost", Enum.RenderPriority.Camera.Value + 1, function(dt)
		self:_postCamera(dt)
	end)

	player.CharacterAdded:Connect(function()
		trauma = 0
		fovPunch = 0
		shakeApplied = false
		shoulderAlpha = 0
	end)
end

return CameraController
