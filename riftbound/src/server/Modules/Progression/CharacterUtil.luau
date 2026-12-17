--[[
	Modules/Progression/CharacterUtil
	R15 / R6 agnostic body-part lookup and small helpers for welding cosmetic parts.

	CharacterUtil.IsR15(character) -> boolean
	CharacterUtil.GetPart(character, r15Name) -> BasePart?   R15 name with R6 fallback
	CharacterUtil.GetHand(character, side "Right"/"Left") -> BasePart?
	CharacterUtil.WaitForPart(character, r15Name, timeout?) -> BasePart?
	CharacterUtil.Cosmetic(part)       makes a part massless / non-colliding / non-queryable
	CharacterUtil.Weld(part0, part1, c0, c1?) -> Weld
]]

local CharacterUtil = {}

local R6_FALLBACK = {
	UpperTorso = "Torso",
	LowerTorso = "Torso",
	Head = "Head",
	LeftUpperArm = "Left Arm",
	LeftLowerArm = "Left Arm",
	LeftHand = "Left Arm",
	RightUpperArm = "Right Arm",
	RightLowerArm = "Right Arm",
	RightHand = "Right Arm",
	LeftUpperLeg = "Left Leg",
	LeftLowerLeg = "Left Leg",
	LeftFoot = "Left Leg",
	RightUpperLeg = "Right Leg",
	RightLowerLeg = "Right Leg",
	RightFoot = "Right Leg",
	HumanoidRootPart = "HumanoidRootPart",
}

function CharacterUtil.IsR15(character: Model): boolean
	local hum = character:FindFirstChildOfClass("Humanoid")
	if hum then
		return hum.RigType == Enum.HumanoidRigType.R15
	end
	return character:FindFirstChild("UpperTorso") ~= nil
end

function CharacterUtil.GetPart(character: Model, r15Name: string): BasePart?
	local p = character:FindFirstChild(r15Name)
	if p and p:IsA("BasePart") then
		return p
	end
	local fallback = R6_FALLBACK[r15Name]
	if fallback then
		local f = character:FindFirstChild(fallback)
		if f and f:IsA("BasePart") then
			return f
		end
	end
	return nil
end

function CharacterUtil.GetHand(character: Model, side: string): BasePart?
	return CharacterUtil.GetPart(character, side .. "Hand")
end

function CharacterUtil.WaitForPart(character: Model, r15Name: string, timeout: number?): BasePart?
	local deadline = os.clock() + (timeout or 5)
	repeat
		local p = CharacterUtil.GetPart(character, r15Name)
		if p then
			return p
		end
		task.wait(0.1)
	until os.clock() > deadline or not character.Parent
	return nil
end

function CharacterUtil.Cosmetic(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
end

function CharacterUtil.Weld(part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame?): Weld
	local w = Instance.new("Weld")
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = c0
	w.C1 = c1 or CFrame.identity
	part1.CFrame = part0.CFrame * c0 * (c1 or CFrame.identity):Inverse()
	w.Parent = part1
	return w
end

return CharacterUtil
