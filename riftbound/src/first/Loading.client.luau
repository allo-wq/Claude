--[[
	Loading.client (ReplicatedFirst.RiftboundFirst) — RIFTBOUND loading screen.
	CLIENT_API.md "Loading screen".

	Removes the default loading screen immediately and shows a themed screen: an animated rift logo
	built from Frames (counter-rotating neon rings, a pulsing crystal core, a glowing rift crack and
	orbiting sparks), the title, rotating tips and a progress bar.

	Progress / completion (whichever comes first: all done, or the 25 s timeout):
	  1. game:IsLoaded()                                              25 %
	  2. workspace attribute "RiftboundReady" == true (server world)  35 %
	  3. ReplicatedStorage attribute "RiftboundClientProgress" 0..1   20 % (set by Main.client while
	     controllers start)
	  4. ReplicatedStorage attribute "RiftboundClientReady" == true   20 % (set by ClientState once the
	     GetSnapshot state is applied)
	Then it fades out and destroys itself. A Skip button (touch / click, gamepad A or B, keyboard
	Enter / Space) appears after 5 s.

	ReplicatedFirst runs before ReplicatedStorage is guaranteed to have replicated, so this script
	does not require Config.Theme; the colours below mirror Theme.Colors (Background #0B0B14,
	BackgroundAlt #12121F, Accent #8B5CF6, Blue #3B82F6, Cyan #22D3EE, Text #F1F1FA, TextDim #A5A5C8).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local TIMEOUT = 25
local SKIP_AFTER = 5

local C = {
	Background = Color3.fromHex("#0B0B14"),
	BackgroundAlt = Color3.fromHex("#12121F"),
	Panel = Color3.fromHex("#151527"),
	Stroke = Color3.fromHex("#2E2E52"),
	Accent = Color3.fromHex("#8B5CF6"),
	AccentLight = Color3.fromHex("#C4B5FD"),
	Blue = Color3.fromHex("#3B82F6"),
	Cyan = Color3.fromHex("#22D3EE"),
	Pink = Color3.fromHex("#EC4899"),
	Text = Color3.fromHex("#F1F1FA"),
	TextDim = Color3.fromHex("#A5A5C8"),
	TextMuted = Color3.fromHex("#6B6B90"),
}

local TIPS = {
	"Hold attack to charge a heavy strike — release at full glow for bonus damage.",
	"Raise your block just before a hit lands for a perfect block that stuns the attacker.",
	"Dodging grants a moment of invulnerability. Time it through enemy telegraphs.",
	"Dimension events reshape the world. Find a Shelter when the Void Storm rolls in.",
	"Rare chests respawn on timers — remember where you found them.",
	"Spend skill points in the Skills tab to unlock powerful passive nodes.",
	"Party up: allies share kill XP and shards within range.",
	"The Rift Crater hides the Void Sovereign. Bring friends.",
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local startTime = os.clock()

------------------------------------------------------------------------------------------
-- Builders
------------------------------------------------------------------------------------------

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		(inst :: any)[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(parent: Instance, radius: UDim?)
	new("UICorner", { CornerRadius = radius or UDim.new(1, 0) }, parent)
end

local function stroke(parent: Instance, color: Color3, thickness: number, transparency: number?)
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

-- Background (full screen, ignores the safe area)
local bgGui = new("ScreenGui", {
	Name = "RiftboundLoadingBackground",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	DisplayOrder = 100,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	ScreenInsets = Enum.ScreenInsets.None,
})
local bgGroup = new("CanvasGroup", {
	Name = "Group",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = C.Background,
	BorderSizePixel = 0,
}, bgGui)
new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Background),
		ColorSequenceKeypoint.new(0.55, C.BackgroundAlt),
		ColorSequenceKeypoint.new(1, Color3.fromHex("#1A1033")),
	}),
	Rotation = 90,
}, bgGroup)

-- Soft glow blobs behind the logo.
local glowA = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.42),
	Size = UDim2.fromScale(0.9, 0.9),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	BackgroundColor3 = C.Accent,
	BackgroundTransparency = 0.9,
	BorderSizePixel = 0,
}, bgGroup)
corner(glowA)
new("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, glowA)

-- Content (respects the device safe area)
local gui = new("ScreenGui", {
	Name = "RiftboundLoading",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	DisplayOrder = 101,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
})
local group = new("CanvasGroup", {
	Name = "Group",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
}, gui)
local uiScale = new("UIScale", { Scale = 1 }, group)

-- Logo
local logo = new("Frame", {
	Name = "Logo",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.36),
	Size = UDim2.fromScale(0.34, 0.34),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
	BackgroundTransparency = 1,
}, group)
new("UISizeConstraint", { MinSize = Vector2.new(120, 120), MaxSize = Vector2.new(320, 320) }, logo)

local outerRing = new("Frame", {
	Name = "OuterRing",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
}, logo)
corner(outerRing)
local outerStroke = stroke(outerRing, C.Text, 3, 0)
local outerGradient = new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Accent),
		ColorSequenceKeypoint.new(0.5, C.Cyan),
		ColorSequenceKeypoint.new(1, C.Accent),
	}),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.45, 0.1),
		NumberSequenceKeypoint.new(0.5, 1),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, outerStroke)

local midRing = new("Frame", {
	Name = "MidRing",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.76, 0.76),
	BackgroundTransparency = 1,
}, logo)
corner(midRing)
local midStroke = stroke(midRing, C.Text, 2, 0)
local midGradient = new("UIGradient", {
	Color = ColorSequence.new(C.Blue, C.Pink),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0),
		NumberSequenceKeypoint.new(0.7, 0),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, midStroke)

local hexRing = new("Frame", {
	Name = "HexFrame",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.52, 0.52),
	BackgroundColor3 = C.Panel,
	BackgroundTransparency = 0.25,
	Rotation = 45,
}, logo)
corner(hexRing, UDim.new(0.18, 0))
stroke(hexRing, C.Accent, 2, 0.2)

local core = new("Frame", {
	Name = "Core",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.3, 0.3),
	BackgroundColor3 = C.Text,
	Rotation = 45,
}, logo)
corner(core, UDim.new(0.12, 0))
local coreGradient = new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Cyan),
		ColorSequenceKeypoint.new(0.5, C.AccentLight),
		ColorSequenceKeypoint.new(1, C.Accent),
	}),
	Rotation = 45,
}, core)
local coreScale = new("UIScale", { Scale = 1 }, core)

-- The rift crack: a tall thin bright sliver through the core.
local crack = new("Frame", {
	Name = "Crack",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.05, 0.62),
	BackgroundColor3 = C.Text,
	Rotation = 12,
	ZIndex = 3,
}, logo)
corner(crack)
new("UIGradient", {
	Color = ColorSequence.new(C.Cyan, C.Text),
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Rotation = 90,
}, crack)

-- Orbiting sparks.
local sparks = {}
for i = 1, 3 do
	local s = new("Frame", {
		Name = "Spark" .. i,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.05, 0.05),
		BackgroundColor3 = if i == 2 then C.Pink else C.Cyan,
		ZIndex = 4,
	}, logo)
	corner(s)
	stroke(s, C.Text, 1, 0.4)
	sparks[i] = s
end

-- Title
local title = new("TextLabel", {
	Name = "Title",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.56),
	Size = UDim2.fromScale(0.8, 0.09),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	Text = "RIFTBOUND",
	TextColor3 = C.Text,
	TextScaled = true,
}, group)
new("UITextSizeConstraint", { MaxTextSize = 72, MinTextSize = 18 }, title)
new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Cyan),
		ColorSequenceKeypoint.new(0.5, C.Text),
		ColorSequenceKeypoint.new(1, C.Accent),
	}),
}, title)

local subtitle = new("TextLabel", {
	Name = "Subtitle",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.655),
	Size = UDim2.fromScale(0.8, 0.035),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	Text = "S U R V I V E   T H E   C O L L A P S E",
	TextColor3 = C.TextDim,
	TextScaled = true,
}, group)
new("UITextSizeConstraint", { MaxTextSize = 22, MinTextSize = 10 }, subtitle)

-- Progress bar
local barBack = new("Frame", {
	Name = "Bar",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.75),
	Size = UDim2.new(0.5, 0, 0, 10),
	BackgroundColor3 = C.Panel,
	BorderSizePixel = 0,
}, group)
new("UISizeConstraint", { MinSize = Vector2.new(200, 8), MaxSize = Vector2.new(560, 12) }, barBack)
corner(barBack)
stroke(barBack, C.Stroke, 1.5, 0.1)
local barFill = new("Frame", {
	Name = "Fill",
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = C.Text,
	BorderSizePixel = 0,
}, barBack)
corner(barFill)
local fillGradient = new("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Accent),
		ColorSequenceKeypoint.new(0.5, C.Cyan),
		ColorSequenceKeypoint.new(1, C.Accent),
	}),
}, barFill)

local status = new("TextLabel", {
	Name = "Status",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.78),
	Size = UDim2.fromScale(0.6, 0.03),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	Text = "Opening the rift…",
	TextColor3 = C.TextDim,
	TextScaled = true,
}, group)
new("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 10 }, status)

local tip = new("TextLabel", {
	Name = "Tip",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.84),
	Size = UDim2.fromScale(0.7, 0.05),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	Text = TIPS[math.random(1, #TIPS)],
	TextColor3 = C.TextMuted,
	TextScaled = true,
	TextWrapped = true,
}, group)
new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 10 }, tip)

-- Skip button (appears after SKIP_AFTER seconds)
local skip = new("TextButton", {
	Name = "Skip",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -20, 1, -20),
	Size = UDim2.fromOffset(132, 48),
	BackgroundColor3 = C.Panel,
	BackgroundTransparency = 0.1,
	AutoButtonColor = true,
	Font = Enum.Font.GothamBold,
	Text = "SKIP  ›",
	TextColor3 = C.Text,
	TextSize = 18,
	Visible = false,
	Selectable = true,
}, group)
corner(skip, UDim.new(0, 10))
stroke(skip, C.Accent, 2, 0.2)

bgGui.Parent = playerGui
gui.Parent = playerGui
ReplicatedFirst:RemoveDefaultLoadingScreen()

-- Small screens: scale the fixed-pixel pieces down a little.
local function updateScale()
	local camera = workspace.CurrentCamera
	if camera then
		local short = math.min(camera.ViewportSize.X, camera.ViewportSize.Y)
		uiScale.Scale = math.clamp(short / 720, 0.75, 1.25)
	end
end
updateScale()

------------------------------------------------------------------------------------------
-- Animation
------------------------------------------------------------------------------------------

local finished = false
local skipped = false
local spinConn = RunService.RenderStepped:Connect(function()
	local t = os.clock() - startTime
	outerRing.Rotation = (t * 70) % 360
	midRing.Rotation = -(t * 110) % 360
	hexRing.Rotation = 45 + math.sin(t * 1.4) * 8
	outerGradient.Rotation = (t * 160) % 360
	midGradient.Rotation = -(t * 90) % 360
	coreGradient.Rotation = 45 + (t * 40) % 360
	coreScale.Scale = 1 + math.sin(t * 3.2) * 0.08
	crack.BackgroundTransparency = 0.15 + (math.sin(t * 7) + 1) * 0.18
	fillGradient.Offset = Vector2.new(((t * 0.6) % 2) - 1, 0)
	for i, s in ipairs(sparks) do
		local a = t * (1.6 + i * 0.35) + i * 2.1
		local r = 0.44 + 0.05 * math.sin(t * 2 + i)
		s.Position = UDim2.fromScale(0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r)
	end
end)

task.spawn(function()
	local i = 1
	while not finished do
		task.wait(4.5)
		if finished then
			break
		end
		i = i % #TIPS + 1
		local out = TweenService:Create(tip, TweenInfo.new(0.25), { TextTransparency = 1 })
		out:Play()
		out.Completed:Wait()
		tip.Text = TIPS[i]
		TweenService:Create(tip, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
	end
end)

------------------------------------------------------------------------------------------
-- Skip
------------------------------------------------------------------------------------------

local function doSkip()
	if skip.Visible and not finished then
		skipped = true
	end
end
skip.Activated:Connect(doSkip)
local skipKeys = {
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonB] = true,
}
local inputConn = UserInputService.InputBegan:Connect(function(input)
	if skipKeys[input.KeyCode] then
		doSkip()
	end
end)
task.delay(SKIP_AFTER, function()
	if finished then
		return
	end
	skip.Visible = true
	skip.BackgroundTransparency = 1
	skip.TextTransparency = 1
	TweenService:Create(skip, TweenInfo.new(0.4), { BackgroundTransparency = 0.1, TextTransparency = 0 }):Play()
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = skip
	end
end)

------------------------------------------------------------------------------------------
-- Progress
------------------------------------------------------------------------------------------

local shown = 0
local function setProgress(p: number, text: string)
	p = math.clamp(p, 0, 1)
	if p > shown then
		shown = p
		TweenService:Create(barFill, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(p, 1) }):Play()
	end
	if status.Text ~= text then
		status.Text = text
	end
end

while true do
	local elapsed = os.clock() - startTime
	local loaded = game:IsLoaded()
	local world = workspace:GetAttribute("RiftboundReady") == true
	local clientProgress = tonumber(ReplicatedStorage:GetAttribute("RiftboundClientProgress")) or 0
	local clientReady = ReplicatedStorage:GetAttribute("RiftboundClientReady") == true

	local p = 0
	local text
	if loaded then
		p += 0.25
	end
	if world then
		p += 0.35
	end
	p += 0.2 * math.clamp(clientProgress, 0, 1)
	if clientReady then
		p += 0.2
	end
	if not loaded then
		text = "Downloading the world…"
		-- Creep forward so the bar never looks frozen.
		p = math.max(p, math.min(0.22, elapsed * 0.03))
	elseif not world then
		text = "Stabilising the rift…"
	elseif not clientReady then
		text = "Syncing your profile…"
	else
		text = "Ready"
	end
	setProgress(p, text)

	if (loaded and world and clientReady) or skipped or elapsed >= TIMEOUT then
		break
	end
	task.wait(0.1)
end

setProgress(1, if skipped then "Entering…" else "Ready")
task.wait(0.4)

------------------------------------------------------------------------------------------
-- Fade out
------------------------------------------------------------------------------------------

finished = true
inputConn:Disconnect()
if GuiService.SelectedObject == skip then
	GuiService.SelectedObject = nil
end
local info = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
TweenService:Create(uiScale, info, { Scale = uiScale.Scale * 1.08 }):Play()
TweenService:Create(group, info, { GroupTransparency = 1 }):Play()
local bgFade = TweenService:Create(bgGroup, info, { GroupTransparency = 1 })
bgFade:Play()
bgFade.Completed:Wait()
spinConn:Disconnect()
gui:Destroy()
bgGui:Destroy()
