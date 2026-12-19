--[[
	NotificationController (client, Priority 40)
	Toasts and banners (CLIENT_API "NotificationController").

	Public API
	  NotificationController:Push(text, kind?, rarity?, duration?)
	      Stacked toast (Theme.NotifyKinds colour + glyph; rarity colour for Loot). At most MAX_VISIBLE
	      on screen, the rest queue; identical text within 1 s merges into one toast with a "x2" badge.
	      Tap / click a toast to dismiss it.
	  Extras used by EffectsController / EventFX (not in CLIENT_API, additive):
	  NotificationController:Banner(title, subtitle?, color?, duration?)   generic centre banner
	  NotificationController:LevelUp(level)                               level-up centre banner
	  NotificationController:DiscoverBanner(zoneNameOrId)                 zone discovery banner
	  NotificationController:BossBanner(text, duration?)                  red boss banner
	  NotificationController:LootFanfare(items, shards?)                  chest / reveal reward card

	Remotes listened to:
	  Notify {Text, Kind, Rarity?, Duration?}  -> toast ("Boss" kind -> boss banner; "Loot" toasts that
	      duplicate a just-shown loot card are folded into it)
	  DimensionEvent {Id, Phase, Duration, EndsAt} -> event banner (Warn with live countdown, Start,
	      End)
	  ChestOpened {Pos, Items, Shards} -> loot fanfare card
	Also: ClientState "Level" increases -> level-up banner; Player attribute Zone changes -> small
	"entering" banner (skipped when a discovery banner for that zone is showing).
	Fires nothing. Layout: ScreenGui with ScreenInsets = DeviceSafeInsets, UIScale from viewport size,
	toasts top-right on wide screens and top-centre on narrow / touch screens.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Items = require(Config:WaitForChild("Items"))
local Zones = require(Config:WaitForChild("Zones"))
local Events = require(Config:WaitForChild("Events"))

local LocalPlayer = Players.LocalPlayer

local NotificationController = {
	Name = "NotificationController",
	Priority = 40,
}

local MAX_VISIBLE = 5
local TOAST_WIDTH = 340
local TOAST_MIN_HEIGHT = 52
local MERGE_WINDOW = 1
local LOOT_FOLD_WINDOW = 1.5
local WHITE = Color3.new(1, 1, 1)
local C = Theme.Colors

local gui: ScreenGui? = nil
local uiScale: UIScale? = nil
local toastList: Frame? = nil
local bannerArea: Frame? = nil
local lootArea: Frame? = nil

local visible = {} :: { any }
local queue = {} :: { any }
local bannerQueue = {} :: { any }
local currentBanner: any = nil
local lastLootCardAt = 0
local lootCardItems: { [string]: boolean } = {}
local lastLevel: number? = nil
local discoverShownAt = 0
local lastZone: string? = nil
local orderCounter = 0

------------------------------------------------------------------------------------------
-- UI helpers
------------------------------------------------------------------------------------------

local function tween(inst: Instance, info: TweenInfo | number, props)
	local ti = if typeof(info) == "TweenInfo" then info else TweenInfo.new(info :: number, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tw = TweenService:Create(inst, ti, props)
	tw:Play()
	return tw
end

local function corner(parent: Instance, r: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = r
	c.Parent = parent
	return c
end

local function stroke(parent: Instance, color: Color3, thickness: number, transparency: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function label(parent: Instance, text: string, font: Enum.Font, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.TextWrapped = true
	l.Parent = parent
	return l
end

local function glassPanel(parent: Instance, accent: Color3): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = C.Panel
	f.BackgroundTransparency = Theme.Transparency.Panel
	f.BorderSizePixel = 0
	f.Parent = parent
	corner(f, Theme.Corner.Medium)
	stroke(f, accent, Theme.Stroke.Normal, Theme.Stroke.Transparency)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(C.PanelLight, C.Background)
	g.Rotation = 90
	g.Parent = f
	return f
end

function NotificationController:_sound(name: string)
	local fx = self.Registry and self.Registry.EffectsController
	if fx and fx.PlaySound then
		fx:PlaySound(name)
	end
end

local function isNarrow(): boolean
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	return vp.X < 900 or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
end

function NotificationController:_layout()
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	if uiScale then
		uiScale.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.7, 1.35)
	end
	local list = toastList
	if list then
		if isNarrow() then
			list.AnchorPoint = Vector2.new(0.5, 0)
			list.Position = UDim2.new(0.5, 0, 0, 56)
		else
			list.AnchorPoint = Vector2.new(1, 0)
			list.Position = UDim2.new(1, -16, 0, 64)
		end
	end
end

------------------------------------------------------------------------------------------
-- Toasts
------------------------------------------------------------------------------------------

local function kindStyle(kind: string, rarity: string?)
	local style = Theme.NotifyKinds[kind] or Theme.NotifyKinds.Info
	local color: Color3 = style.Color
	local r = rarity and Rarities.Get(rarity)
	if r then
		color = r.Color
	end
	return color, style.Icon
end

function NotificationController:_buildToast(entry)
	local list = toastList
	if not list then
		return
	end
	local color, icon = kindStyle(entry.Kind, entry.Rarity)
	orderCounter += 1

	local holder = Instance.new("Frame")
	holder.Name = "Toast"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, TOAST_MIN_HEIGHT)
	holder.LayoutOrder = orderCounter
	holder.ClipsDescendants = false
	holder.Parent = list

	local button = Instance.new("TextButton")
	button.Name = "Slide"
	button.Text = ""
	button.AutoButtonColor = false
	button.Selectable = false
	button.BackgroundColor3 = C.Panel
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.Size = UDim2.fromScale(1, 1)
	button.Position = UDim2.new(0, TOAST_WIDTH + 40, 0, 0)
	button.Parent = holder

	local panel = glassPanel(button, color)
	panel.Size = UDim2.fromScale(1, 1)
	panel.Active = false

	local bar = Instance.new("Frame")
	bar.Name = "Accent"
	bar.BackgroundColor3 = color
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(0, 4, 1, -12)
	bar.Position = UDim2.fromOffset(6, 6)
	bar.Parent = panel
	corner(bar, Theme.Corner.Pill)

	local iconBg = Instance.new("Frame")
	iconBg.Name = "Icon"
	iconBg.AnchorPoint = Vector2.new(0, 0.5)
	iconBg.Position = UDim2.new(0, 16, 0.5, 0)
	iconBg.Size = UDim2.fromOffset(30, 30)
	iconBg.BackgroundColor3 = color
	iconBg.BackgroundTransparency = 0.75
	iconBg.Parent = panel
	corner(iconBg, Theme.Corner.Pill)
	stroke(iconBg, color, 1, 0.2)
	local glyph = label(iconBg, icon, Theme.Fonts.Heading, 16, color)
	glyph.Size = UDim2.fromScale(1, 1)

	local text = label(panel, entry.Text, Theme.Fonts.Body, Theme.TextSize.Body - 1, C.Text)
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Center
	text.Position = UDim2.fromOffset(56, 6)
	text.Size = UDim2.new(1, -96, 1, -12)
	text.RichText = false

	local badge = label(panel, "", Theme.Fonts.Number, 13, color)
	badge.AnchorPoint = Vector2.new(1, 0.5)
	badge.Position = UDim2.new(1, -10, 0.5, 0)
	badge.Size = UDim2.fromOffset(32, 20)
	badge.TextXAlignment = Enum.TextXAlignment.Right

	local timer = Instance.new("Frame")
	timer.Name = "Timer"
	timer.BackgroundColor3 = color
	timer.BackgroundTransparency = 0.3
	timer.BorderSizePixel = 0
	timer.AnchorPoint = Vector2.new(0, 1)
	timer.Position = UDim2.new(0, 10, 1, -3)
	timer.Size = UDim2.new(1, -20, 0, 2)
	timer.Parent = panel

	-- Height: grow for long text.
	local lines = math.max(1, math.ceil(#entry.Text / 38))
	local height = math.max(TOAST_MIN_HEIGHT, 18 + lines * 18)
	holder.Size = UDim2.new(1, 0, 0, height)

	entry.Holder = holder
	entry.Slide = button
	entry.Badge = badge
	entry.Timer = timer
	entry.Label = text

	button.Activated:Connect(function()
		self:_dismiss(entry)
	end)
	tween(button, Theme.Tweens.Notify, { Position = UDim2.new() })
	self:_restartTimer(entry)
end

function NotificationController:_restartTimer(entry)
	entry.Token = (entry.Token or 0) + 1
	local token = entry.Token
	local duration = entry.Duration
	if entry.Timer then
		entry.Timer.Size = UDim2.new(1, -20, 0, 2)
		tween(entry.Timer, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 2) })
	end
	task.delay(duration, function()
		if entry.Token == token then
			self:_dismiss(entry)
		end
	end)
end

function NotificationController:_dismiss(entry)
	if entry.Dismissed then
		return
	end
	entry.Dismissed = true
	local idx = table.find(visible, entry)
	if idx then
		table.remove(visible, idx)
	end
	local holder: Frame? = entry.Holder
	local slide: GuiObject? = entry.Slide
	if holder and slide then
		tween(slide, Theme.Tweens.PanelClose, { Position = UDim2.new(0, TOAST_WIDTH + 40, 0, 0) })
		task.delay(0.18, function()
			tween(holder, 0.18, { Size = UDim2.new(1, 0, 0, 0) })
			task.delay(0.2, function()
				holder:Destroy()
			end)
		end)
	end
	self:_drainQueue()
end

function NotificationController:_drainQueue()
	while #visible < MAX_VISIBLE and #queue > 0 do
		local entry = table.remove(queue, 1)
		table.insert(visible, entry)
		self:_buildToast(entry)
	end
end

function NotificationController:Push(text: string, kind: string?, rarity: string?, duration: number?)
	if type(text) ~= "string" or text == "" then
		return
	end
	local k = if type(kind) == "string" and Theme.NotifyKinds[kind] then kind else "Info"
	local d = math.clamp(tonumber(duration) or Theme.NotifyDuration[k] or 4, 1, 30)
	local now = os.clock()
	-- Merge duplicates.
	for _, e in ipairs(visible) do
		if e.Text == text and now - e.At <= MERGE_WINDOW + e.Duration then
			e.Count += 1
			e.At = now
			if e.Badge then
				e.Badge.Text = "x" .. tostring(e.Count)
			end
			if e.Slide then
				e.Slide.Position = UDim2.fromOffset(-8, 0)
				tween(e.Slide, Theme.Tweens.Pop, { Position = UDim2.new() })
			end
			self:_restartTimer(e)
			return
		end
	end
	for _, e in ipairs(queue) do
		if e.Text == text then
			e.Count += 1
			return
		end
	end
	local entry = { Text = text, Kind = k, Rarity = rarity, Duration = d, At = now, Count = 1 }
	table.insert(queue, entry)
	self:_drainQueue()
	if k ~= "Loot" then
		self:_sound(if k == "Warning" then "Error" elseif k == "Quest" then "QuestComplete" else "Notify")
	end
end

------------------------------------------------------------------------------------------
-- Banners
------------------------------------------------------------------------------------------

function NotificationController:_showNextBanner()
	if currentBanner or #bannerQueue == 0 then
		return
	end
	local b = table.remove(bannerQueue, 1)
	currentBanner = b
	local ok, err = pcall(b.Build, b)
	if not ok then
		warn("[NotificationController] banner error: " .. tostring(err))
		currentBanner = nil
		self:_showNextBanner()
	end
end

function NotificationController:_finishBanner(b)
	if b.Done then
		return
	end
	b.Done = true
	local root: GuiObject? = b.Root
	if root then
		tween(root, Theme.Tweens.PanelClose, { Position = root.Position - UDim2.fromOffset(0, 20) })
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("TextLabel") then
				tween(d, 0.2, { TextTransparency = 1, TextStrokeTransparency = 1 })
			elseif d:IsA("Frame") then
				tween(d, 0.2, { BackgroundTransparency = 1 })
			elseif d:IsA("UIStroke") then
				tween(d, 0.2, { Transparency = 1 })
			end
		end
		if root:IsA("Frame") then
			tween(root, 0.2, { BackgroundTransparency = 1 })
		end
		task.delay(0.25, function()
			root:Destroy()
		end)
	end
	if currentBanner == b then
		currentBanner = nil
	end
	task.delay(0.15, function()
		self:_showNextBanner()
	end)
end

-- Enqueue a banner. `build(banner)` creates banner.Root inside bannerArea and returns nothing.
function NotificationController:_enqueueBanner(priority: number, duration: number, build: (any) -> ())
	local b = { Priority = priority, Duration = duration }
	b.Build = function(selfBanner)
		build(selfBanner)
		local root: GuiObject? = selfBanner.Root
		if root then
			local target = root.Position
			root.Position = target + UDim2.fromOffset(0, -24)
			tween(root, Theme.Tweens.PanelOpen, { Position = target })
		end
		task.delay(selfBanner.Duration, function()
			self:_finishBanner(selfBanner)
		end)
	end
	-- Higher priority goes first; a strictly higher one replaces a lower running banner.
	local inserted = false
	for i, q in ipairs(bannerQueue) do
		if priority > q.Priority then
			table.insert(bannerQueue, i, b)
			inserted = true
			break
		end
	end
	if not inserted then
		table.insert(bannerQueue, b)
	end
	if #bannerQueue > 6 then
		table.remove(bannerQueue)
	end
	if currentBanner and priority > currentBanner.Priority then
		self:_finishBanner(currentBanner)
	else
		self:_showNextBanner()
	end
	return b
end

local function bannerFrame(accent: Color3, height: number): Frame
	local f = Instance.new("Frame")
	f.Name = "Banner"
	f.AnchorPoint = Vector2.new(0.5, 0)
	f.Position = UDim2.fromScale(0.5, 0)
	f.Size = UDim2.new(0, 520, 0, height)
	f.BackgroundColor3 = C.Background
	f.BackgroundTransparency = 0.2
	f.BorderSizePixel = 0
	corner(f, Theme.Corner.Large)
	stroke(f, accent, Theme.Stroke.Glow, Theme.Stroke.GlowTransparency)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C.Background),
		ColorSequenceKeypoint.new(0.5, Util.Darken(accent, 0.65)),
		ColorSequenceKeypoint.new(1, C.Background),
	})
	g.Parent = f
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(560, height)
	size.MinSize = Vector2.new(260, 0)
	size.Parent = f
	-- Neon underline.
	local line = Instance.new("Frame")
	line.Name = "Line"
	line.AnchorPoint = Vector2.new(0.5, 1)
	line.Position = UDim2.new(0.5, 0, 1, -6)
	line.Size = UDim2.new(0.6, 0, 0, 2)
	line.BackgroundColor3 = accent
	line.BorderSizePixel = 0
	line.Parent = f
	local lg = Instance.new("UIGradient")
	lg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
	lg.Parent = line
	return f
end

local function shine(parent: Frame)
	local s = Instance.new("Frame")
	s.Name = "Shine"
	s.Size = UDim2.fromScale(1, 1)
	s.BackgroundColor3 = WHITE
	s.BackgroundTransparency = 0.82
	s.BorderSizePixel = 0
	s.ZIndex = 3
	s.Parent = parent
	corner(s, Theme.Corner.Large)
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 1),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Rotation = 20
	g.Offset = Vector2.new(-1, 0)
	g.Parent = s
	tween(g, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Offset = Vector2.new(1, 0) })
end

function NotificationController:Banner(title: string, subtitle: string?, color: Color3?, duration: number?)
	local accent = color or C.Accent
	self:_enqueueBanner(2, duration or 3.5, function(b)
		local f = bannerFrame(accent, if subtitle and subtitle ~= "" then 84 else 60)
		local t = label(f, string.upper(title or ""), Theme.Fonts.Title, 26, WHITE)
		t.Position = UDim2.fromOffset(12, 8)
		t.Size = UDim2.new(1, -24, 0, 32)
		t.TextStrokeTransparency = 0.6
		t.TextStrokeColor3 = accent
		if subtitle and subtitle ~= "" then
			local s = label(f, subtitle, Theme.Fonts.Body, 16, C.TextDim)
			s.Position = UDim2.fromOffset(12, 42)
			s.Size = UDim2.new(1, -24, 0, 30)
		end
		f.Parent = bannerArea
		shine(f)
		b.Root = f
	end)
end

function NotificationController:LevelUp(level: number)
	self:_enqueueBanner(4, 3.6, function(b)
		local accent = C.Cyan
		local f = bannerFrame(accent, 110)
		local rays = Instance.new("Frame")
		rays.Name = "Rays"
		rays.AnchorPoint = Vector2.new(0.5, 0.5)
		rays.Position = UDim2.fromScale(0.5, 0.45)
		rays.Size = UDim2.fromOffset(150, 150)
		rays.BackgroundTransparency = 1
		rays.ZIndex = 0
		rays.Parent = f
		for i = 1, 6 do
			local ray = Instance.new("Frame")
			ray.AnchorPoint = Vector2.new(0.5, 0.5)
			ray.Position = UDim2.fromScale(0.5, 0.5)
			ray.Size = UDim2.new(0, 6, 1, 0)
			ray.Rotation = i * 30
			ray.BackgroundColor3 = accent
			ray.BackgroundTransparency = 0.8
			ray.BorderSizePixel = 0
			ray.Parent = rays
		end
		tween(rays, TweenInfo.new(3.6, Enum.EasingStyle.Linear), { Rotation = 120 })
		local t = label(f, "LEVEL UP", Theme.Fonts.Title, 40, WHITE)
		t.Position = UDim2.fromOffset(0, 10)
		t.Size = UDim2.new(1, 0, 0, 46)
		local tg = Instance.new("UIGradient")
		tg.Color = ColorSequence.new(C.Cyan, C.Accent)
		tg.Parent = t
		local s = label(f, "Level " .. tostring(level), Theme.Fonts.Heading, 22, C.AccentLight)
		s.Position = UDim2.fromOffset(0, 58)
		s.Size = UDim2.new(1, 0, 0, 28)
		local scale = Instance.new("UIScale")
		scale.Scale = 0.6
		scale.Parent = f
		f.Parent = bannerArea
		tween(scale, Theme.Tweens.Bounce, { Scale = 1 })
		shine(f)
		b.Root = f
	end)
end

function NotificationController:DiscoverBanner(nameOrId: string)
	discoverShownAt = os.clock()
	local def = Zones.Get(nameOrId)
	if not def then
		for _, id in ipairs(Zones.List) do
			local z = Zones.Get(id)
			if z and z.Name == nameOrId then
				def = z
				break
			end
		end
	end
	local name = if def then def.Name else tostring(nameOrId)
	local color = if def and def.Color then def.Color else C.Cyan
	local sub = if def and def.Subtitle then def.Subtitle else ""
	self:_enqueueBanner(3, 4, function(b)
		local f = bannerFrame(color, 104)
		local k = label(f, "ZONE DISCOVERED", Theme.Fonts.Heading, 14, color)
		k.Position = UDim2.fromOffset(0, 8)
		k.Size = UDim2.new(1, 0, 0, 18)
		local t = label(f, string.upper(name), Theme.Fonts.Title, 34, WHITE)
		t.Position = UDim2.fromOffset(10, 26)
		t.Size = UDim2.new(1, -20, 0, 40)
		t.TextStrokeColor3 = color
		t.TextStrokeTransparency = 0.5
		local s = label(f, sub, Theme.Fonts.Body, 15, C.TextDim)
		s.Position = UDim2.fromOffset(10, 68)
		s.Size = UDim2.new(1, -20, 0, 20)
		f.Parent = bannerArea
		shine(f)
		b.Root = f
	end)
end

function NotificationController:_zoneEnterBanner(zoneId: string)
	local def = Zones.Get(zoneId)
	if not def then
		return
	end
	self:_enqueueBanner(1, 2.4, function(b)
		local f = bannerFrame(def.Color or C.Accent, 56)
		f.Size = UDim2.new(0, 360, 0, 56)
		local k = label(f, if def.Safe then "SAFE ZONE" elseif def.PvP then "PVP ZONE" else "ENTERING", Theme.Fonts.Heading, 12, def.Color or C.Accent)
		k.Position = UDim2.fromOffset(0, 6)
		k.Size = UDim2.new(1, 0, 0, 14)
		local t = label(f, def.Name, Theme.Fonts.Heading, 22, WHITE)
		t.Position = UDim2.fromOffset(10, 20)
		t.Size = UDim2.new(1, -20, 0, 26)
		f.Parent = bannerArea
		b.Root = f
	end)
end

function NotificationController:BossBanner(text: string, duration: number?)
	local accent = C.Danger
	self:_enqueueBanner(5, duration or 5, function(b)
		local f = bannerFrame(accent, 76)
		local icon = label(f, Theme.NotifyKinds.Boss.Icon, Theme.Fonts.Title, 30, accent)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 14, 0.5, -3)
		icon.Size = UDim2.fromOffset(40, 40)
		local t = label(f, text, Theme.Fonts.Heading, 20, WHITE)
		t.Position = UDim2.fromOffset(62, 8)
		t.Size = UDim2.new(1, -76, 1, -22)
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextStrokeColor3 = accent
		t.TextStrokeTransparency = 0.6
		f.Parent = bannerArea
		local stroke0 = f:FindFirstChildOfClass("UIStroke")
		if stroke0 then
			tween(stroke0, Theme.Tweens.Pulse, { Transparency = 0.6 })
		end
		b.Root = f
	end)
end

function NotificationController:_eventBanner(data)
	local def = Events.Get(data.Id)
	if not def then
		return
	end
	local color: Color3 = def.Color or C.Accent
	local phase = data.Phase
	local endsAt = tonumber(data.EndsAt) or 0
	if phase == "Warn" then
		local remaining = math.max(1, endsAt - self:_serverNow())
		self:_enqueueBanner(6, math.min(remaining, 25), function(b)
			local f = bannerFrame(color, 96)
			local k = label(f, "⚠  DIMENSION EVENT INCOMING", Theme.Fonts.Heading, 14, Theme.Colors.Warning)
			k.Position = UDim2.fromOffset(0, 8)
			k.Size = UDim2.new(1, 0, 0, 18)
			local t = label(f, string.format("%s  %s", def.Icon or "", string.upper(def.Name)), Theme.Fonts.Title, 28, WHITE)
			t.Position = UDim2.fromOffset(10, 26)
			t.Size = UDim2.new(1, -20, 0, 34)
			t.TextStrokeColor3 = color
			t.TextStrokeTransparency = 0.5
			local cd = label(f, "", Theme.Fonts.Number, 18, color)
			cd.Position = UDim2.fromOffset(10, 62)
			cd.Size = UDim2.new(1, -20, 0, 22)
			f.Parent = bannerArea
			b.Root = f
			task.spawn(function()
				while not b.Done and f.Parent do
					local left = math.max(0, endsAt - self:_serverNow())
					cd.Text = "Begins in " .. Util.FormatTime(math.ceil(left))
					if left <= 0 then
						break
					end
					task.wait(0.25)
				end
			end)
		end)
	elseif phase == "Start" then
		self:_enqueueBanner(6, 5, function(b)
			local f = bannerFrame(color, 104)
			local t = label(f, string.format("%s  %s", def.Icon or "", string.upper(def.Name)), Theme.Fonts.Title, 30, WHITE)
			t.Position = UDim2.fromOffset(10, 8)
			t.Size = UDim2.new(1, -20, 0, 36)
			t.TextStrokeColor3 = color
			t.TextStrokeTransparency = 0.4
			local s = label(f, def.Description or "", Theme.Fonts.Body, 14, C.TextDim)
			s.Position = UDim2.fromOffset(16, 46)
			s.Size = UDim2.new(1, -32, 0, 44)
			f.Parent = bannerArea
			shine(f)
			b.Root = f
		end)
	elseif phase == "End" then
		self:Banner(def.Name .. " ended", "The dimension stabilises. Survivors are rewarded.", color, 3.5)
	end
end

function NotificationController:_serverNow(): number
	local cs = self.Registry and self.Registry.ClientState
	if cs and cs.ServerNow then
		local ok, t = pcall(cs.ServerNow, cs)
		if ok and type(t) == "number" then
			return t
		end
	end
	return workspace:GetServerTimeNow()
end

------------------------------------------------------------------------------------------
-- Loot fanfare
------------------------------------------------------------------------------------------

function NotificationController:LootFanfare(items: any, shards: number?)
	local area = lootArea
	if not area then
		return
	end
	local list = {}
	local best, bestOrder = nil, 0
	if type(items) == "table" then
		for _, it in ipairs(items) do
			if type(it) == "table" and type(it.Id) == "string" then
				table.insert(list, it)
				local r = Rarities.Get(it.Rarity)
				if r and r.Order > bestOrder then
					best, bestOrder = r, r.Order
				end
			end
		end
	end
	local sh = tonumber(shards) or 0
	if #list == 0 then
		-- Shard-only drops (every kill) are shown by the HUD currency counter, not a card.
		return
	end
	lastLootCardAt = os.clock()
	table.clear(lootCardItems)
	local accent = if best then best.Color else C.Shards
	local rows = math.min(#list, 5)
	local height = 52 + rows * 26 + (if sh > 0 then 26 else 0)

	local card = glassPanel(area, accent)
	card.Name = "LootCard"
	card.AnchorPoint = Vector2.new(0.5, 1)
	card.Position = UDim2.new(0.5, 0, 1, 40)
	card.Size = UDim2.new(0, 320, 0, height)
	card.BackgroundTransparency = 1
	local cardStroke = card:FindFirstChildOfClass("UIStroke")
	if cardStroke then
		cardStroke.Thickness = if bestOrder >= 5 then Theme.Stroke.Glow else Theme.Stroke.Thick
		cardStroke.Transparency = 0.1
	end
	local title = label(card, if bestOrder >= 5 then "LEGENDARY LOOT!" elseif bestOrder >= 3 then "RARE LOOT" else "LOOT", Theme.Fonts.Title, 20, accent)
	title.Position = UDim2.fromOffset(0, 8)
	title.Size = UDim2.new(1, 0, 0, 26)
	local y = 40
	for i = 1, rows do
		local it = list[i]
		local def = Items.Get(it.Id)
		local r = Rarities.Get(it.Rarity)
		local name = if def then def.Name else it.Id
		local row = Instance.new("Frame")
		row.BackgroundColor3 = (r and r.Color) or C.TextDim
		row.BackgroundTransparency = 0.85
		row.BorderSizePixel = 0
		row.Position = UDim2.fromOffset(12, y)
		row.Size = UDim2.new(1, -24, 0, 22)
		row.Parent = card
		corner(row, Theme.Corner.Small)
		local n = label(row, name, Theme.Fonts.Heading, 15, (r and r.Color) or C.Text)
		n.TextXAlignment = Enum.TextXAlignment.Left
		n.Position = UDim2.fromOffset(8, 0)
		n.Size = UDim2.new(0.65, 0, 1, 0)
		n.TextTruncate = Enum.TextTruncate.AtEnd
		local rl = label(row, (r and r.Name) or tostring(it.Rarity or ""), Theme.Fonts.Body, 12, C.TextDim)
		rl.TextXAlignment = Enum.TextXAlignment.Right
		rl.AnchorPoint = Vector2.new(1, 0)
		rl.Position = UDim2.new(1, -8, 0, 0)
		rl.Size = UDim2.new(0.35, 0, 1, 0)
		row.Position = UDim2.fromOffset(-30, y)
		row.BackgroundTransparency = 1
		task.delay(0.12 * i, function()
			tween(row, Theme.Tweens.Pop, { Position = UDim2.fromOffset(12, y), BackgroundTransparency = 0.85 })
		end)
		lootCardItems[name] = true
		y += 26
	end
	if #list > rows then
		title.Text ..= string.format("  (+%d more)", #list - rows)
	end
	if sh > 0 then
		local s = label(card, string.format("◆ +%s Shards", Util.FormatNumber(sh)), Theme.Fonts.Number, 16, C.Shards)
		s.Position = UDim2.fromOffset(0, y)
		s.Size = UDim2.new(1, 0, 0, 22)
	end
	tween(card, Theme.Tweens.PanelOpen, { Position = UDim2.new(0.5, 0, 1, 0), BackgroundTransparency = Theme.Transparency.Panel })
	shine(card)
	if not (best and best.NotifySound) then
		-- Rare+ drops already get RareLoot / LegendaryLoot from the server (LootService).
		self:_sound("Loot")
	end
	task.delay(3.8, function()
		if card.Parent then
			tween(card, Theme.Tweens.PanelClose, { Position = UDim2.new(0.5, 0, 1, 60) })
			for _, d in ipairs(card:GetDescendants()) do
				if d:IsA("TextLabel") then
					tween(d, 0.2, { TextTransparency = 1 })
				end
			end
			task.delay(0.25, function()
				card:Destroy()
			end)
		end
	end)
end

------------------------------------------------------------------------------------------
-- Remote handlers
------------------------------------------------------------------------------------------

function NotificationController:_onNotify(data)
	if type(data) ~= "table" or type(data.Text) ~= "string" then
		return
	end
	local kind = data.Kind
	if kind == "Boss" then
		self:BossBanner(data.Text, tonumber(data.Duration))
		return
	end
	if kind == "Loot" and string.sub(data.Text, 1, 6) == "Found " then
		-- LootService sends "Found <Rarity> <Name>" just before ChestOpened; wait briefly and fold it
		-- into the loot card when that card lists the item.
		task.delay(0.3, function()
			if os.clock() - lastLootCardAt <= LOOT_FOLD_WINDOW then
				for name in pairs(lootCardItems) do
					if string.find(data.Text, name, 1, true) then
						return
					end
				end
			end
			self:Push(data.Text, kind, data.Rarity, tonumber(data.Duration))
		end)
		return
	end
	self:Push(data.Text, kind, data.Rarity, tonumber(data.Duration))
end

function NotificationController:_onLevelChanged()
	local cs = self.Registry and self.Registry.ClientState
	if not cs or not cs.Get then
		return
	end
	local ok, level = pcall(cs.Get, cs, "Level")
	if not ok or type(level) ~= "number" then
		return
	end
	if lastLevel and level > lastLevel then
		self:LevelUp(level)
	end
	lastLevel = level
end

function NotificationController:_onZoneChanged()
	local z = LocalPlayer:GetAttribute("Zone")
	if type(z) ~= "string" or z == lastZone then
		return
	end
	local first = lastZone == nil
	lastZone = z
	if first then
		return
	end
	task.delay(0.5, function()
		if LocalPlayer:GetAttribute("Zone") ~= z then
			return
		end
		if os.clock() - discoverShownAt < 2 then
			return
		end
		-- HudController shows its own zone title popup on every Zone change; avoid a second banner.
		local hud = self.Registry and self.Registry.HudController
		if hud and hud.ShowZonePopup then
			return
		end
		self:_zoneEnterBanner(z)
	end)
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function NotificationController:_buildGui()
	local pg = LocalPlayer:WaitForChild("PlayerGui")
	local g = Instance.new("ScreenGui")
	g.Name = "RiftNotify"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = false
	g.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	g.DisplayOrder = Theme.Layers.Notify
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local scale = Instance.new("UIScale")
	scale.Parent = g
	uiScale = scale

	local list = Instance.new("Frame")
	list.Name = "Toasts"
	list.BackgroundTransparency = 1
	list.Size = UDim2.new(0, TOAST_WIDTH, 0.7, 0)
	list.Parent = g
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = list
	toastList = list

	local banners = Instance.new("Frame")
	banners.Name = "Banners"
	banners.BackgroundTransparency = 1
	banners.AnchorPoint = Vector2.new(0.5, 0)
	banners.Position = UDim2.new(0.5, 0, 0.16, 0)
	banners.Size = UDim2.new(0.9, 0, 0, 120)
	banners.Parent = g
	bannerArea = banners

	local loot = Instance.new("Frame")
	loot.Name = "Loot"
	loot.BackgroundTransparency = 1
	loot.AnchorPoint = Vector2.new(0.5, 1)
	loot.Position = UDim2.new(0.5, 0, 0.74, 0)
	loot.Size = UDim2.new(0, 320, 0, 220)
	loot.ClipsDescendants = false
	loot.Parent = g
	lootArea = loot

	g.Parent = pg
	gui = g
	self:_layout()
end

function NotificationController:Init(registry)
	self.Registry = registry
end

function NotificationController:Start()
	self:_buildGui()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			self:_layout()
		end)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local c = workspace.CurrentCamera
		if c then
			c:GetPropertyChangedSignal("ViewportSize"):Connect(function()
				self:_layout()
			end)
			self:_layout()
		end
	end)

	Net.Event("Notify").OnClientEvent:Connect(function(data)
		local ok, err = pcall(self._onNotify, self, data)
		if not ok then
			warn("[NotificationController] Notify error: " .. tostring(err))
		end
	end)
	Net.Event("DimensionEvent").OnClientEvent:Connect(function(data)
		if type(data) == "table" and type(data.Id) == "string" then
			local ok, err = pcall(self._eventBanner, self, data)
			if not ok then
				warn("[NotificationController] event banner error: " .. tostring(err))
			end
		end
	end)
	Net.Event("ChestOpened").OnClientEvent:Connect(function(data)
		if type(data) == "table" then
			self:LootFanfare(data.Items, tonumber(data.Shards))
		end
	end)

	lastZone = nil
	self:_onZoneChanged()
	LocalPlayer:GetAttributeChangedSignal("Zone"):Connect(function()
		self:_onZoneChanged()
	end)

	local cs = self.Registry and self.Registry.ClientState
	if cs and cs.OnChanged then
		pcall(cs.OnChanged, cs, "Level", function()
			self:_onLevelChanged()
		end)
		task.spawn(function()
			if cs.WaitReady then
				pcall(cs.WaitReady, cs, 20)
			end
			if lastLevel == nil then
				local ok, level = pcall(cs.Get, cs, "Level")
				if ok and type(level) == "number" then
					lastLevel = level
				end
			end
		end)
	end
	if gui == nil then
		warn("[NotificationController] GUI unavailable")
	end
end

return NotificationController
