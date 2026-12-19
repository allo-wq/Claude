--[[
	UI/Components — reusable UI builders for the RIFTBOUND client (CLIENT_API "UI").
	Everything is built from Frames, UICorner, UIStroke, UIGradient and TextLabels with built-in
	fonts (no image assets). Colours, fonts, corner radii and tweens come from Config.Theme; rarity
	colours from Config.Rarities. Every interactive element is at least Theme.Sizes.MinTouchTarget
	(44 px) and gamepad-selectable (shared SelectionImageObject).

	Setup
	  C.Init(registry)                         remembers the controller registry (sounds via EffectsController)
	  C.PlaySound(name)                        Config.Sounds name through EffectsController:PlaySound (2D)
	  C.ScreenGui(name, displayOrder) -> ScreenGui   PlayerGui child, ScreenInsets = DeviceSafeInsets
	  C.GetScale() -> number                   HUD scale for the current viewport (>= 1 on touch)
	  C.BindScale(uiScale, multiplier?)        keeps a UIScale at GetScale() * multiplier
	  C.IsCompact() -> boolean                 small (phone) viewport
	Primitives
	  C.New(className, props, children?) -> Instance
	  C.Corner(parent, udim?) / C.Stroke(parent, color?, thickness?, transparency?) -> UIStroke
	  C.Padding(parent, px | {L,R,T,B}) / C.Gradient(parent, colorA, colorB?, rotation?, transparency?)
	  C.ListLayout(parent, opts?) / C.Tween(instance, tweenInfo, goals) -> Tween
	Widgets
	  C.Panel(props) -> Frame                  glass panel (gradient + glow stroke)
	  C.Label(props) -> TextLabel
	  C.Button(props) -> (TextButton, api)     hover / press tweens; api: SetText, SetEnabled, SetColor, SetSelected
	  C.IconButton(props) -> (TextButton, api) glyph button (round or square)
	  C.Bar(props) -> api                      fill + trailing damage bar + label; api: Set(cur, max, instant?), SetColor, SetText
	  C.ProgressRing(props) -> api             radial sweep (two clipped halves); api: Set(fraction), SetColor
	  C.AttachTooltip(gui, textOrFn) / C.ShowTooltip(text, gui?) / C.HideTooltip()
	  C.Tabs(props) -> api                     scrollable tab strip; api: Select(id), Next(dir), SetBadge(id, text?), Changed Signal
	  C.ScrollList(props) -> (ScrollingFrame, UIListLayout)
	  C.Grid(props) -> (ScrollingFrame, UIGridLayout)
	  C.Modal(props) -> api                    centred dialog with buttons; api: Close()
	  C.Confirm(props)                         Modal shorthand (Title, Text, ConfirmText, Danger, OnConfirm, OnCancel)
	  C.IconTile(props) -> api                 rarity-coloured tile with text glyph
	  C.ItemCell(props) -> api                 IconTile for an inventory entry (rarity border/glow, upgrade, lock, equipped)
	  C.ItemGlyph(def) -> string
	  C.CurrencyLabel(props) -> api            Shards / Cores / material counter; api: Set(n)
	  C.Divider(props) -> Frame
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Items = require(Config:WaitForChild("Items"))
local Formulas = require(Shared:WaitForChild("Formulas"))

local Signal = require(script.Parent:WaitForChild("Signal"))

local player = Players.LocalPlayer

local C = {}
C.Theme = Theme
C.Signal = Signal

local registry: any = nil
local MIN = Theme.Sizes.MinTouchTarget

------------------------------------------------------------------------------------------
-- Setup
------------------------------------------------------------------------------------------

function C.Init(reg: any)
	registry = reg
end

function C.PlaySound(name: string)
	local fx = registry and registry.EffectsController
	if fx and type(fx.PlaySound) == "function" then
		pcall(fx.PlaySound, fx, name)
	end
end

function C.Notify(text: string, kind: string?)
	local nc = registry and registry.NotificationController
	if nc and type(nc.Push) == "function" then
		pcall(nc.Push, nc, text, kind or "Info")
	end
end

local function playerGui(): PlayerGui
	return player:WaitForChild("PlayerGui") :: PlayerGui
end

function C.ScreenGui(name: string, displayOrder: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder
	gui.Parent = playerGui()
	return gui
end

local function viewport(): Vector2
	local cam = workspace.CurrentCamera
	return if cam then cam.ViewportSize else Vector2.new(1280, 720)
end

local function touchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

function C.IsCompact(): boolean
	local vp = viewport()
	return vp.Y < 520 or vp.X < 700
end

function C.GetScale(): number
	local vp = viewport()
	local s = math.clamp(math.min(vp.Y / 760, vp.X / 1280), 0.8, 1.4)
	if touchOnly() then
		s = math.max(s, 1)
	end
	return s
end

local scaleBindings: { { Scale: UIScale, Mult: number } } = {}
local scaleConn: RBXScriptConnection? = nil

local function refreshScales()
	local s = C.GetScale()
	for i = #scaleBindings, 1, -1 do
		local b = scaleBindings[i]
		if b.Scale.Parent == nil then
			table.remove(scaleBindings, i)
		else
			b.Scale.Scale = s * b.Mult
		end
	end
end

local function hookViewport()
	if scaleConn then
		return
	end
	local function bindCamera(cam: Camera?)
		if scaleConn then
			scaleConn:Disconnect()
		end
		if cam then
			scaleConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScales)
		end
		refreshScales()
	end
	bindCamera(workspace.CurrentCamera)
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		scaleConn = nil
		bindCamera(workspace.CurrentCamera)
	end)
end

function C.BindScale(uiScale: UIScale, multiplier: number?)
	table.insert(scaleBindings, { Scale = uiScale, Mult = multiplier or 1 })
	uiScale.Scale = C.GetScale() * (multiplier or 1)
	hookViewport()
end

------------------------------------------------------------------------------------------
-- Primitives
------------------------------------------------------------------------------------------

function C.New(className: string, props: any?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for k, v in pairs(props) do
			if k == "Parent" then
				parent = v
			else
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, child in ipairs(children) do
			child.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function C.Corner(parent: Instance, radius: UDim?): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = radius or Theme.Corner.Medium
	c.Parent = parent
	return c
end

function C.Stroke(parent: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color or Theme.Colors.Stroke
	s.Thickness = thickness or Theme.Stroke.Normal
	s.Transparency = transparency or Theme.Stroke.Transparency
	s.Parent = parent
	return s
end

function C.Padding(parent: Instance, pad: any): UIPadding
	local p = Instance.new("UIPadding")
	if type(pad) == "number" then
		local u = UDim.new(0, pad)
		p.PaddingLeft, p.PaddingRight, p.PaddingTop, p.PaddingBottom = u, u, u, u
	elseif type(pad) == "table" then
		p.PaddingLeft = UDim.new(0, pad.L or pad[1] or 0)
		p.PaddingRight = UDim.new(0, pad.R or pad[2] or 0)
		p.PaddingTop = UDim.new(0, pad.T or pad[3] or 0)
		p.PaddingBottom = UDim.new(0, pad.B or pad[4] or 0)
	end
	p.Parent = parent
	return p
end

function C.Gradient(parent: Instance, a: any, b: Color3?, rotation: number?, transparency: NumberSequence?): UIGradient
	local g = Instance.new("UIGradient")
	if typeof(a) == "ColorSequence" then
		g.Color = a
	elseif typeof(a) == "Color3" then
		g.Color = ColorSequence.new(a, b or a)
	end
	g.Rotation = rotation or 90
	if transparency then
		g.Transparency = transparency
	end
	g.Parent = parent
	return g
end

function C.ListLayout(parent: Instance, opts: any?): UIListLayout
	opts = opts or {}
	local l = Instance.new("UIListLayout")
	l.FillDirection = opts.Dir or Enum.FillDirection.Vertical
	l.Padding = UDim.new(0, opts.Padding or 6)
	l.HorizontalAlignment = opts.HAlign or Enum.HorizontalAlignment.Left
	l.VerticalAlignment = opts.VAlign or Enum.VerticalAlignment.Top
	l.SortOrder = Enum.SortOrder.LayoutOrder
	if opts.Wraps ~= nil then
		l.Wraps = opts.Wraps
	end
	l.Parent = parent
	return l
end

function C.Tween(inst: Instance, info: TweenInfo, goals: { [string]: any }): Tween
	local t = TweenService:Create(inst, info, goals)
	t:Play()
	return t
end

-- Shared gamepad selection highlight (cloned by the engine for whichever object is selected).
local selectionTemplate = Instance.new("Frame")
selectionTemplate.Name = "RiftSelection"
selectionTemplate.BackgroundTransparency = 1
selectionTemplate.Size = UDim2.fromScale(1, 1)
do
	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Corner.Medium
	corner.Parent = selectionTemplate
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Cyan
	stroke.Thickness = 3
	stroke.Transparency = 0
	stroke.Parent = selectionTemplate
end
C.SelectionImage = selectionTemplate

------------------------------------------------------------------------------------------
-- Panel / Label / Divider
------------------------------------------------------------------------------------------

function C.Panel(props: any): Frame
	props = props or {}
	local f = Instance.new("Frame")
	f.Name = props.Name or "Panel"
	f.BackgroundColor3 = props.Color or Theme.Colors.Panel
	f.BackgroundTransparency = props.Transparency or Theme.Transparency.Panel
	f.BorderSizePixel = 0
	f.Size = props.Size or UDim2.fromScale(1, 1)
	f.Position = props.Position or UDim2.new()
	f.AnchorPoint = props.AnchorPoint or Vector2.zero
	f.ZIndex = props.ZIndex or 1
	f.LayoutOrder = props.LayoutOrder or 0
	f.ClipsDescendants = props.Clip == true
	if props.AutomaticSize then
		f.AutomaticSize = props.AutomaticSize
	end
	if props.Visible == false then
		f.Visible = false
	end
	C.Corner(f, props.Corner or Theme.Corner.Large)
	if props.Gradient ~= false then
		local top = props.Color or Theme.Colors.Panel
		C.Gradient(f, ColorSequence.new(Util.Lighten(top, 0.06), Util.Darken(top, 0.12)), nil, 90)
	end
	if props.Stroke ~= false then
		C.Stroke(f, props.Glow or Theme.Colors.Stroke, props.StrokeThickness or Theme.Stroke.Normal, props.StrokeTransparency or Theme.Stroke.Transparency)
	end
	if props.Padding then
		C.Padding(f, props.Padding)
	end
	if props.Parent then
		f.Parent = props.Parent
	end
	return f
end

function C.Label(props: any): TextLabel
	props = props or {}
	local l = Instance.new("TextLabel")
	l.Name = props.Name or "Label"
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Size = props.Size or UDim2.new(1, 0, 0, 20)
	l.Position = props.Position or UDim2.new()
	l.AnchorPoint = props.AnchorPoint or Vector2.zero
	l.Font = props.Font or Theme.Fonts.Body
	l.Text = props.Text or ""
	l.TextColor3 = props.Color or Theme.Colors.Text
	l.TextXAlignment = props.XAlign or Enum.TextXAlignment.Left
	l.TextYAlignment = props.YAlign or Enum.TextYAlignment.Center
	l.TextWrapped = props.Wrap == true
	l.RichText = props.RichText == true
	l.ZIndex = props.ZIndex or 1
	l.LayoutOrder = props.LayoutOrder or 0
	l.TextTransparency = props.TextTransparency or 0
	if props.AutomaticSize then
		l.AutomaticSize = props.AutomaticSize
	end
	if props.Scaled then
		l.TextScaled = true
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize = props.MaxTextSize or props.TextSize or Theme.TextSize.Heading
		c.MinTextSize = props.MinTextSize or 8
		c.Parent = l
	else
		l.TextSize = props.TextSize or Theme.TextSize.Body
	end
	if props.Stroke then
		l.TextStrokeTransparency = 0.5
		l.TextStrokeColor3 = Theme.Colors.Background
	end
	if props.Parent then
		l.Parent = props.Parent
	end
	return l
end

function C.Divider(props: any): Frame
	props = props or {}
	local d = Instance.new("Frame")
	d.Name = "Divider"
	d.BorderSizePixel = 0
	d.BackgroundColor3 = props.Color or Theme.Colors.Divider
	d.BackgroundTransparency = props.Transparency or 0
	d.Size = props.Size or UDim2.new(1, 0, 0, 1)
	d.Position = props.Position or UDim2.new()
	d.LayoutOrder = props.LayoutOrder or 0
	d.ZIndex = props.ZIndex or 1
	if props.Parent then
		d.Parent = props.Parent
	end
	return d
end

------------------------------------------------------------------------------------------
-- Tooltip
------------------------------------------------------------------------------------------

local tooltipGui: ScreenGui? = nil
local tooltipFrame: Frame? = nil
local tooltipLabel: TextLabel? = nil
local tooltipOwner: GuiObject? = nil

local function ensureTooltip()
	if tooltipFrame and tooltipFrame.Parent then
		return
	end
	local gui = C.ScreenGui("RiftTooltip", Theme.Layers.Tooltip)
	tooltipGui = gui
	local f = C.Panel({
		Name = "Tooltip",
		Parent = gui,
		Size = UDim2.fromOffset(260, 40),
		Color = Theme.Colors.BackgroundAlt,
		Transparency = 0.04,
		Glow = Theme.Colors.Accent,
		Corner = Theme.Corner.Medium,
		ZIndex = 50,
	})
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.Visible = false
	C.Padding(f, { L = 10, R = 10, T = 8, B = 8 })
	local l = C.Label({
		Parent = f,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Wrap = true,
		RichText = true,
		TextSize = Theme.TextSize.Small,
		Color = Theme.Colors.Text,
		ZIndex = 51,
		YAlign = Enum.TextYAlignment.Top,
	})
	tooltipFrame = f
	tooltipLabel = l
end

function C.ShowTooltip(text: string, anchor: GuiObject?)
	ensureTooltip()
	local f, l, gui = tooltipFrame, tooltipLabel, tooltipGui
	if not f or not l or not gui then
		return
	end
	l.Text = text
	f.Visible = true
	local inset = gui.AbsolutePosition
	local vp = gui.AbsoluteSize
	local pos: Vector2
	if anchor then
		pos = anchor.AbsolutePosition - inset + Vector2.new(anchor.AbsoluteSize.X + 8, 0)
	else
		pos = UserInputService:GetMouseLocation() - inset - Vector2.new(0, 36) + Vector2.new(16, 8)
	end
	local size = f.AbsoluteSize
	local x = math.clamp(pos.X, 4, math.max(4, vp.X - size.X - 4))
	local y = math.clamp(pos.Y, 4, math.max(4, vp.Y - size.Y - 4))
	if anchor and x < anchor.AbsolutePosition.X - inset.X + anchor.AbsoluteSize.X then
		-- No room on the right: show to the left of the anchor.
		x = math.max(4, anchor.AbsolutePosition.X - inset.X - size.X - 8)
	end
	f.Position = UDim2.fromOffset(x, y)
end

function C.HideTooltip(owner: GuiObject?)
	if owner and tooltipOwner ~= owner then
		return
	end
	tooltipOwner = nil
	if tooltipFrame then
		tooltipFrame.Visible = false
	end
end

function C.AttachTooltip(gui: GuiObject, textOrFn: any)
	local function text(): string?
		if type(textOrFn) == "function" then
			local ok, res = pcall(textOrFn)
			return if ok and type(res) == "string" and res ~= "" then res else nil
		end
		return if type(textOrFn) == "string" and textOrFn ~= "" then textOrFn else nil
	end
	gui.MouseEnter:Connect(function()
		local t = text()
		if t then
			tooltipOwner = gui
			C.ShowTooltip(t, gui)
		end
	end)
	gui.MouseLeave:Connect(function()
		C.HideTooltip(gui)
	end)
	gui.SelectionGained:Connect(function()
		local t = text()
		if t then
			tooltipOwner = gui
			C.ShowTooltip(t, gui)
		end
	end)
	gui.SelectionLost:Connect(function()
		C.HideTooltip(gui)
	end)
	gui.AncestryChanged:Connect(function()
		if not gui:IsDescendantOf(game) then
			C.HideTooltip(gui)
		end
	end)
end

------------------------------------------------------------------------------------------
-- Buttons
------------------------------------------------------------------------------------------

local STYLE = {
	Primary = { Bg = Theme.Colors.AccentDark, Stroke = Theme.Colors.Accent, Text = Theme.Colors.Text },
	Secondary = { Bg = Theme.Colors.PanelLight, Stroke = Theme.Colors.Stroke, Text = Theme.Colors.Text },
	Danger = { Bg = Color3.fromRGB(110, 18, 40), Stroke = Theme.Colors.Danger, Text = Theme.Colors.Text },
	Success = { Bg = Color3.fromRGB(18, 92, 52), Stroke = Theme.Colors.Success, Text = Theme.Colors.Text },
	Ghost = { Bg = Theme.Colors.Panel, Stroke = Theme.Colors.Stroke, Text = Theme.Colors.TextDim },
}

-- Shared hover / press / click behaviour. Returns the api table.
local function wireButton(button: GuiButton, stroke: UIStroke, scale: UIScale, props: any, baseColor: Color3)
	local api: any = { Button = button, Enabled = props.Disabled ~= true, Selected = false }
	local baseStroke = stroke.Color
	local hoverColor = Util.Lighten(baseColor, 0.12)
	local pressColor = Util.Darken(baseColor, 0.15)
	local hovering = false

	local function idleVisual()
		if not api.Enabled then
			C.Tween(button, Theme.Tweens.Fast, { BackgroundColor3 = Util.Darken(baseColor, 0.35), BackgroundTransparency = Theme.Transparency.Disabled })
			C.Tween(stroke, Theme.Tweens.Fast, { Transparency = 0.7 })
			return
		end
		C.Tween(button, Theme.Tweens.Fast, {
			BackgroundColor3 = if hovering or api.Selected then hoverColor else baseColor,
			BackgroundTransparency = props.Transparency or 0.05,
		})
		C.Tween(stroke, Theme.Tweens.Fast, {
			Transparency = if hovering or api.Selected then 0 else Theme.Stroke.Transparency,
			Color = if api.Selected then Theme.Colors.Cyan else baseStroke,
		})
	end

	button.MouseEnter:Connect(function()
		hovering = true
		if api.Enabled then
			C.Tween(scale, Theme.Tweens.Fast, { Scale = 1.04 })
			if props.HoverSound ~= false then
				C.PlaySound("UIHover")
			end
		end
		idleVisual()
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		C.Tween(scale, Theme.Tweens.Fast, { Scale = 1 })
		idleVisual()
	end)
	button.SelectionGained:Connect(function()
		hovering = true
		idleVisual()
	end)
	button.SelectionLost:Connect(function()
		hovering = false
		idleVisual()
	end)
	button.MouseButton1Down:Connect(function()
		if api.Enabled then
			C.Tween(scale, Theme.Tweens.Instant, { Scale = 0.94 })
			C.Tween(button, Theme.Tweens.Instant, { BackgroundColor3 = pressColor })
		end
	end)
	button.MouseButton1Up:Connect(function()
		C.Tween(scale, Theme.Tweens.Pop, { Scale = if hovering then 1.04 else 1 })
		idleVisual()
	end)
	button.Activated:Connect(function()
		if not api.Enabled then
			if props.DisabledSound ~= false then
				C.PlaySound("Error")
			end
			if type(props.OnDisabledClick) == "function" then
				props.OnDisabledClick()
			end
			return
		end
		if props.ClickSound ~= false then
			C.PlaySound(props.ClickSound or "UIClick")
		end
		if type(props.OnClick) == "function" then
			local ok, err = pcall(props.OnClick)
			if not ok then
				warn("[Components] button handler error: " .. tostring(err))
			end
		end
	end)

	function api.SetEnabled(_, on: boolean)
		api.Enabled = on == true
		button.AutoButtonColor = false
		idleVisual()
	end
	function api.SetColor(_, color: Color3, strokeColor: Color3?)
		baseColor = color
		hoverColor = Util.Lighten(color, 0.12)
		pressColor = Util.Darken(color, 0.15)
		baseStroke = strokeColor or baseStroke
		idleVisual()
	end
	function api.SetSelected(_, on: boolean)
		api.Selected = on == true
		idleVisual()
	end
	function api.SetText(_, text: string)
		local label = button:FindFirstChild("Text")
		if label and label:IsA("TextLabel") then
			label.Text = text
		end
	end
	function api.SetOnClick(_, fn)
		props.OnClick = fn
	end
	idleVisual()
	return api
end

function C.Button(props: any): (TextButton, any)
	props = props or {}
	local style = STYLE[props.Style or "Secondary"] or STYLE.Secondary
	local bg = props.Color or style.Bg
	local b = Instance.new("TextButton")
	b.Name = props.Name or "Button"
	b.AutoButtonColor = false
	b.Text = ""
	b.BackgroundColor3 = bg
	b.BackgroundTransparency = props.Transparency or 0.05
	b.BorderSizePixel = 0
	b.Size = props.Size or UDim2.new(0, 140, 0, MIN)
	b.Position = props.Position or UDim2.new()
	b.AnchorPoint = props.AnchorPoint or Vector2.zero
	b.LayoutOrder = props.LayoutOrder or 0
	b.ZIndex = props.ZIndex or 1
	b.Selectable = true
	b.SelectionImageObject = selectionTemplate
	if props.AutomaticSize then
		b.AutomaticSize = props.AutomaticSize
	end
	C.Corner(b, props.Corner or Theme.Corner.Medium)
	local stroke = C.Stroke(b, props.StrokeColor or style.Stroke, Theme.Stroke.Normal)
	C.Gradient(b, ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 215)), nil, 90)
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(MIN, MIN)
	limit.Parent = b
	local scale = Instance.new("UIScale")
	scale.Parent = b

	local label = C.Label({
		Name = "Text",
		Parent = b,
		Text = props.Text or "",
		Font = props.Font or Theme.Fonts.Heading,
		Size = UDim2.new(1, -12, 1, -6),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		XAlign = props.XAlign or Enum.TextXAlignment.Center,
		Color = props.TextColor or style.Text,
		Scaled = props.TextSize == nil,
		MaxTextSize = Theme.TextSize.Large,
		TextSize = props.TextSize,
		RichText = props.RichText == true,
		ZIndex = (props.ZIndex or 1) + 1,
	})
	if props.AutomaticSize then
		label.AutomaticSize = props.AutomaticSize
		label.TextScaled = false
		label.TextSize = props.TextSize or Theme.TextSize.Body
	end
	local api = wireButton(b, stroke, scale, props, bg)
	api.Label = label
	api.Stroke = stroke
	if props.Tooltip then
		C.AttachTooltip(b, props.Tooltip)
	end
	if props.Parent then
		b.Parent = props.Parent
	end
	return b, api
end

function C.IconButton(props: any): (TextButton, any)
	props = props or {}
	local size = props.SizePx or MIN + 4
	local color = props.Color or Theme.Colors.Accent
	local b = Instance.new("TextButton")
	b.Name = props.Name or "IconButton"
	b.AutoButtonColor = false
	b.Text = ""
	b.BackgroundColor3 = props.Background or Theme.Colors.Panel
	b.BackgroundTransparency = props.Transparency or Theme.Transparency.PanelSoft
	b.BorderSizePixel = 0
	b.Size = props.Size or UDim2.fromOffset(size, size)
	b.Position = props.Position or UDim2.new()
	b.AnchorPoint = props.AnchorPoint or Vector2.zero
	b.LayoutOrder = props.LayoutOrder or 0
	b.ZIndex = props.ZIndex or 1
	b.SelectionImageObject = selectionTemplate
	C.Corner(b, if props.Round then Theme.Corner.Pill else Theme.Corner.Medium)
	local stroke = C.Stroke(b, color, Theme.Stroke.Thick)
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(MIN, MIN)
	limit.Parent = b
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local glyph = C.Label({
		Name = "Glyph",
		Parent = b,
		Text = props.Glyph or "?",
		Font = Theme.Fonts.Title,
		Size = if props.Caption then UDim2.fromScale(0.9, 0.62) else UDim2.fromScale(0.8, 0.8),
		Position = if props.Caption then UDim2.fromScale(0.5, 0.38) else UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		XAlign = Enum.TextXAlignment.Center,
		Color = props.GlyphColor or color,
		Scaled = true,
		MaxTextSize = 34,
		ZIndex = (props.ZIndex or 1) + 1,
	})
	local caption: TextLabel? = nil
	if props.Caption then
		caption = C.Label({
			Name = "Caption",
			Parent = b,
			Text = props.Caption,
			Font = Theme.Fonts.Heading,
			Size = UDim2.fromScale(0.94, 0.26),
			Position = UDim2.fromScale(0.5, 0.84),
			AnchorPoint = Vector2.new(0.5, 0.5),
			XAlign = Enum.TextXAlignment.Center,
			Color = Theme.Colors.TextDim,
			Scaled = true,
			MaxTextSize = 12,
			ZIndex = (props.ZIndex or 1) + 1,
		})
	end
	local api = wireButton(b, stroke, scale, props, props.Background or Theme.Colors.Panel)
	api.Glyph = glyph
	api.Caption = caption
	api.Stroke = stroke
	function api.SetGlyph(_, text: string, glyphColor: Color3?)
		glyph.Text = text
		if glyphColor then
			glyph.TextColor3 = glyphColor
		end
	end
	if props.Tooltip then
		C.AttachTooltip(b, props.Tooltip)
	end
	if props.Parent then
		b.Parent = props.Parent
	end
	return b, api
end

------------------------------------------------------------------------------------------
-- Bar
------------------------------------------------------------------------------------------

function C.Bar(props: any): any
	props = props or {}
	local color: Color3 = props.Color or Theme.Colors.Health
	local back = Instance.new("Frame")
	back.Name = props.Name or "Bar"
	back.BackgroundColor3 = props.BackColor or Util.Darken(color, 0.75)
	back.BackgroundTransparency = props.BackTransparency or 0.15
	back.BorderSizePixel = 0
	back.Size = props.Size or UDim2.new(1, 0, 0, 14)
	back.Position = props.Position or UDim2.new()
	back.AnchorPoint = props.AnchorPoint or Vector2.zero
	back.LayoutOrder = props.LayoutOrder or 0
	back.ZIndex = props.ZIndex or 1
	back.ClipsDescendants = true
	C.Corner(back, props.Corner or Theme.Corner.Pill)
	local stroke = C.Stroke(back, props.StrokeColor or Util.Darken(color, 0.3), Theme.Stroke.Thin, 0.4)

	local z = (props.ZIndex or 1)
	local trail = Instance.new("Frame")
	trail.Name = "Trail"
	trail.BorderSizePixel = 0
	trail.BackgroundColor3 = props.TrailColor or Color3.fromRGB(255, 240, 240)
	trail.BackgroundTransparency = 0.35
	trail.Size = UDim2.fromScale(1, 1)
	trail.ZIndex = z + 1
	trail.Parent = back
	C.Corner(trail, props.Corner or Theme.Corner.Pill)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.Size = UDim2.fromScale(1, 1)
	fill.ZIndex = z + 2
	fill.Parent = back
	C.Corner(fill, props.Corner or Theme.Corner.Pill)
	local grad = C.Gradient(fill, ColorSequence.new(Util.Lighten(color, 0.2), color), nil, 90)

	-- Overlay segment (e.g. shield) drawn on top of the fill from the left.
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.BorderSizePixel = 0
	overlay.BackgroundColor3 = props.OverlayColor or Theme.Colors.Shield
	overlay.BackgroundTransparency = 0.25
	overlay.Size = UDim2.fromScale(0, 1)
	overlay.ZIndex = z + 3
	overlay.Parent = back
	C.Corner(overlay, props.Corner or Theme.Corner.Pill)

	local label: TextLabel? = nil
	if props.ShowText ~= false then
		label = C.Label({
			Name = "Text",
			Parent = back,
			Size = UDim2.new(1, -12, 1, 0),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			XAlign = props.TextAlign or Enum.TextXAlignment.Center,
			Font = Theme.Fonts.Number,
			Scaled = true,
			MaxTextSize = props.MaxTextSize or 14,
			Stroke = true,
			ZIndex = z + 4,
		})
	end

	local api: any = { Frame = back, Fill = fill, Label = label, Fraction = 1, Stroke = stroke }
	local trailToken = 0
	function api.Set(_, current: number, max: number, instant: boolean?)
		local frac = if max and max > 0 then math.clamp((current or 0) / max, 0, 1) else 0
		local prev = api.Fraction
		api.Fraction = frac
		if instant then
			fill.Size = UDim2.fromScale(frac, 1)
			trail.Size = UDim2.fromScale(frac, 1)
		else
			C.Tween(fill, Theme.Tweens.Bar, { Size = UDim2.fromScale(frac, 1) })
			if frac < prev then
				trailToken += 1
				local token = trailToken
				task.delay(0.25, function()
					if token == trailToken then
						C.Tween(trail, Theme.Tweens.BarTrail, { Size = UDim2.fromScale(frac, 1) })
					end
				end)
			else
				trail.Size = UDim2.fromScale(frac, 1)
			end
		end
		if label then
			if props.Format then
				label.Text = props.Format(current, max)
			elseif props.ShowText ~= false then
				label.Text = string.format("%s / %s", Util.FormatNumber(math.floor((current or 0) + 0.5)), Util.FormatNumber(math.floor((max or 0) + 0.5)))
			end
		end
	end
	function api.SetOverlay(_, fraction: number)
		C.Tween(overlay, Theme.Tweens.Bar, { Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1) })
	end
	function api.SetColor(_, c: Color3)
		color = c
		grad.Color = ColorSequence.new(Util.Lighten(c, 0.2), c)
	end
	function api.SetText(_, text: string)
		if label then
			label.Text = text
		end
	end
	if props.Parent then
		back.Parent = props.Parent
	end
	return api
end

------------------------------------------------------------------------------------------
-- ProgressRing (radial sweep from 12 o'clock, clockwise)
------------------------------------------------------------------------------------------

local HALF = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.501, 1),
	NumberSequenceKeypoint.new(1, 1),
})

function C.ProgressRing(props: any): any
	props = props or {}
	local holder = Instance.new("Frame")
	holder.Name = props.Name or "Ring"
	holder.BackgroundTransparency = 1
	holder.Size = props.Size or UDim2.fromScale(1, 1)
	holder.Position = props.Position or UDim2.fromScale(0.5, 0.5)
	holder.AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5)
	holder.ZIndex = props.ZIndex or 1
	local z = props.ZIndex or 1
	local color: Color3 = props.Color or Theme.Colors.Cooldown
	local transparency = props.Transparency or 0.35

	local function half(isRight: boolean)
		local clip = Instance.new("Frame")
		clip.Name = if isRight then "Right" else "Left"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromScale(0.5, 1)
		clip.Position = UDim2.fromScale(if isRight then 0.5 else 0, 0)
		clip.ZIndex = z
		clip.Parent = holder
		local disk = Instance.new("Frame")
		disk.Name = "Disk"
		disk.BorderSizePixel = 0
		disk.BackgroundColor3 = color
		disk.BackgroundTransparency = transparency
		disk.Size = UDim2.fromScale(2, 1)
		disk.Position = UDim2.fromScale(if isRight then -1 else 0, 0)
		disk.ZIndex = z
		disk.Parent = clip
		C.Corner(disk, Theme.Corner.Pill)
		local g = Instance.new("UIGradient")
		g.Transparency = HALF
		g.Parent = disk
		return clip, disk, g
	end
	local leftClip, leftDisk, leftGrad = half(false)
	local rightClip, rightDisk, rightGrad = half(true)

	if props.InnerColor then
		local inner = Instance.new("Frame")
		inner.Name = "Inner"
		inner.BorderSizePixel = 0
		inner.BackgroundColor3 = props.InnerColor
		inner.BackgroundTransparency = props.InnerTransparency or 0
		inner.AnchorPoint = Vector2.new(0.5, 0.5)
		inner.Position = UDim2.fromScale(0.5, 0.5)
		local t = props.Thickness or 0.18
		inner.Size = UDim2.fromScale(1 - t * 2, 1 - t * 2)
		inner.ZIndex = z + 1
		inner.Parent = holder
		C.Corner(inner, Theme.Corner.Pill)
	end

	local api: any = { Frame = holder, Fraction = -1 }
	function api.Set(_, fraction: number)
		local f = math.clamp(fraction or 0, 0, 1)
		if math.abs(f - api.Fraction) < 0.002 then
			return
		end
		api.Fraction = f
		holder.Visible = f > 0.001
		rightGrad.Rotation = math.min(f, 0.5) * 360
		if f > 0.5 then
			leftClip.Visible = true
			leftGrad.Rotation = 180 + (f - 0.5) * 360
		else
			leftClip.Visible = false
		end
		rightClip.Visible = f > 0.001
	end
	function api.SetColor(_, c: Color3, t: number?)
		leftDisk.BackgroundColor3 = c
		rightDisk.BackgroundColor3 = c
		if t then
			leftDisk.BackgroundTransparency = t
			rightDisk.BackgroundTransparency = t
		end
	end
	api:Set(props.Fraction or 0)
	if props.Parent then
		holder.Parent = props.Parent
	end
	return api
end

------------------------------------------------------------------------------------------
-- Scroll list / grid
------------------------------------------------------------------------------------------

local function scrollingFrame(props: any): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Name = props.Name or "Scroll"
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.Size = props.Size or UDim2.fromScale(1, 1)
	s.Position = props.Position or UDim2.new()
	s.AnchorPoint = props.AnchorPoint or Vector2.zero
	s.LayoutOrder = props.LayoutOrder or 0
	s.ZIndex = props.ZIndex or 1
	s.ScrollBarThickness = 6
	s.ScrollBarImageColor3 = Theme.Colors.Accent
	s.ScrollBarImageTransparency = 0.3
	s.CanvasSize = UDim2.new()
	s.ScrollingDirection = props.Direction or Enum.ScrollingDirection.Y
	s.AutomaticCanvasSize = if s.ScrollingDirection == Enum.ScrollingDirection.X then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
	s.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	s.Selectable = false
	s.SelectionGroup = true
	return s
end

function C.ScrollList(props: any): (ScrollingFrame, UIListLayout)
	props = props or {}
	local s = scrollingFrame(props)
	local layout = C.ListLayout(s, {
		Dir = props.Horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical,
		Padding = props.Padding or 6,
		HAlign = props.HAlign,
		VAlign = props.VAlign,
	})
	C.Padding(s, props.Inset or { L = 4, R = 10, T = 4, B = 4 })
	if props.Parent then
		s.Parent = props.Parent
	end
	return s, layout
end

function C.Grid(props: any): (ScrollingFrame, UIGridLayout)
	props = props or {}
	local s = scrollingFrame(props)
	local g = Instance.new("UIGridLayout")
	local cell = props.CellSize or Theme.Sizes.InventoryCell
	g.CellSize = UDim2.fromOffset(cell, cell)
	g.CellPadding = UDim2.fromOffset(props.Padding or 8, props.Padding or 8)
	g.SortOrder = Enum.SortOrder.LayoutOrder
	g.HorizontalAlignment = Enum.HorizontalAlignment.Left
	g.Parent = s
	C.Padding(s, props.Inset or { L = 4, R = 10, T = 4, B = 4 })
	if props.Parent then
		s.Parent = props.Parent
	end
	return s, g
end

------------------------------------------------------------------------------------------
-- Tabs
------------------------------------------------------------------------------------------

function C.Tabs(props: any): any
	props = props or {}
	local strip, layout = C.ScrollList({
		Name = props.Name or "Tabs",
		Parent = props.Parent,
		Size = props.Size or UDim2.new(1, 0, 0, MIN + 12),
		Position = props.Position,
		Horizontal = true,
		Direction = Enum.ScrollingDirection.X,
		Padding = 6,
		Inset = { L = 2, R = 2, T = 4, B = 8 },
		ZIndex = props.ZIndex,
	})
	strip.ScrollBarThickness = 3
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local api: any = { Frame = strip, Buttons = {}, Order = {}, Current = nil :: string?, Changed = Signal.new() }
	local badges: { [string]: TextLabel } = {}

	for i, tab in ipairs(props.Tabs or {}) do
		local id = tab.Id
		local button, bapi = C.Button({
			Name = "Tab_" .. id,
			Parent = strip,
			Text = (if tab.Glyph then tab.Glyph .. "  " else "") .. (tab.Title or id),
			Size = UDim2.new(0, 0, 0, MIN),
			AutomaticSize = Enum.AutomaticSize.X,
			TextSize = Theme.TextSize.Body,
			Style = "Ghost",
			LayoutOrder = i,
			ZIndex = props.ZIndex,
			HoverSound = false,
			OnClick = function()
				api:Select(id)
			end,
		})
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 14)
		pad.PaddingRight = UDim.new(0, 14)
		pad.Parent = button
		bapi.Label.Size = UDim2.new(0, 0, 1, 0)
		bapi.Label.AutomaticSize = Enum.AutomaticSize.X
		bapi.Label.Position = UDim2.fromScale(0, 0.5)
		bapi.Label.AnchorPoint = Vector2.new(0, 0.5)
		local badge = C.Label({
			Name = "Badge",
			Parent = button,
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.new(1, 8, 0, -4),
			AnchorPoint = Vector2.new(1, 0),
			XAlign = Enum.TextXAlignment.Center,
			Font = Theme.Fonts.Number,
			TextSize = Theme.TextSize.Tiny,
			Color = Theme.Colors.TextDark,
			ZIndex = (props.ZIndex or 1) + 3,
		})
		badge.BackgroundTransparency = 0
		badge.BackgroundColor3 = Theme.Colors.Warning
		badge.Visible = false
		C.Corner(badge, Theme.Corner.Pill)
		badges[id] = badge
		api.Buttons[id] = bapi
		table.insert(api.Order, id)
	end

	function api.Select(_, id: string, silent: boolean?)
		if not api.Buttons[id] then
			return
		end
		local changed = api.Current ~= id
		api.Current = id
		for tid, b in pairs(api.Buttons) do
			b:SetSelected(tid == id)
			b.Label.TextColor3 = if tid == id then Theme.Colors.Text else Theme.Colors.TextDim
		end
		-- Keep the selected tab visible in the strip.
		local button = api.Buttons[id].Button
		local left = button.AbsolutePosition.X - strip.AbsolutePosition.X + strip.CanvasPosition.X
		local right = left + button.AbsoluteSize.X
		if left < strip.CanvasPosition.X then
			strip.CanvasPosition = Vector2.new(math.max(0, left - 8), 0)
		elseif right > strip.CanvasPosition.X + strip.AbsoluteSize.X then
			strip.CanvasPosition = Vector2.new(right - strip.AbsoluteSize.X + 8, 0)
		end
		if changed and not silent then
			api.Changed:Fire(id)
		end
	end
	function api.Next(_, dir: number)
		local idx = table.find(api.Order, api.Current or "") or 1
		local n = #api.Order
		if n == 0 then
			return
		end
		local nextIdx = ((idx - 1 + dir) % n) + 1
		api:Select(api.Order[nextIdx])
	end
	function api.SetBadge(_, id: string, text: string?)
		local b = badges[id]
		if b then
			b.Visible = text ~= nil and text ~= ""
			b.Text = text or ""
		end
	end
	return api
end

------------------------------------------------------------------------------------------
-- Modal
------------------------------------------------------------------------------------------

local modalGui: ScreenGui? = nil
local modalCount = 0

function C.Modal(props: any): any
	props = props or {}
	if not modalGui or not modalGui.Parent then
		modalGui = C.ScreenGui("RiftModal", Theme.Layers.Modal)
	end
	local gui = modalGui :: ScreenGui
	modalCount += 1
	local actionName = "RiftModalCancel" .. modalCount

	local overlay = Instance.new("TextButton")
	overlay.Name = "ModalOverlay"
	overlay.Text = ""
	overlay.AutoButtonColor = false
	overlay.BackgroundColor3 = Theme.Colors.Overlay
	overlay.BackgroundTransparency = 1
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Selectable = false
	overlay.Modal = true
	overlay.ZIndex = 1
	overlay.Parent = gui

	local width = props.Width or 420
	local panel = C.Panel({
		Name = "Dialog",
		Parent = overlay,
		Size = UDim2.new(0, width, 0, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Theme.Colors.BackgroundAlt,
		Glow = props.Danger and Theme.Colors.Danger or Theme.Colors.Accent,
		StrokeTransparency = 0.1,
		ZIndex = 2,
	})
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Active = true -- clicks on the dialog itself must not reach the dismissing overlay
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(width, math.huge)
	sizeLimit.Parent = panel
	local widthScale = Instance.new("UIScale")
	widthScale.Parent = panel
	C.Padding(panel, 16)
	C.ListLayout(panel, { Padding = 10, HAlign = Enum.HorizontalAlignment.Center })

	C.Label({
		Parent = panel,
		Text = props.Title or "",
		Font = Theme.Fonts.Title,
		TextSize = Theme.TextSize.Large,
		Size = UDim2.new(1, 0, 0, 28),
		XAlign = Enum.TextXAlignment.Center,
		Color = props.Danger and Theme.Colors.Danger or Theme.Colors.AccentLight,
		LayoutOrder = 1,
		ZIndex = 3,
	})
	if props.Text then
		C.Label({
			Parent = panel,
			Text = props.Text,
			RichText = true,
			Wrap = true,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			XAlign = Enum.TextXAlignment.Center,
			Color = Theme.Colors.TextDim,
			TextSize = Theme.TextSize.Body,
			LayoutOrder = 2,
			ZIndex = 3,
		})
	end
	local content: Frame? = nil
	if props.Content then
		local holder = Instance.new("Frame")
		holder.Name = "Content"
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.new(1, 0, 0, 0)
		holder.AutomaticSize = Enum.AutomaticSize.Y
		holder.LayoutOrder = 3
		holder.ZIndex = 3
		holder.Parent = panel
		content = holder
		local ok, err = pcall(props.Content, holder)
		if not ok then
			warn("[Components] modal content error: " .. tostring(err))
		end
	end

	local row = Instance.new("Frame")
	row.Name = "Buttons"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, MIN + 4)
	row.LayoutOrder = 4
	row.ZIndex = 3
	row.Parent = panel
	C.ListLayout(row, { Dir = Enum.FillDirection.Horizontal, Padding = 10, HAlign = Enum.HorizontalAlignment.Center, VAlign = Enum.VerticalAlignment.Center })

	local api: any = { Frame = panel, Content = content, Closed = false }
	local previousSelection = GuiService.SelectedObject
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.85
	uiScale.Parent = overlay

	function api.Close(_)
		if api.Closed then
			return
		end
		api.Closed = true
		ContextActionService:UnbindAction(actionName)
		C.Tween(overlay, Theme.Tweens.PanelClose, { BackgroundTransparency = 1 })
		C.Tween(uiScale, Theme.Tweens.PanelClose, { Scale = 0.9 })
		task.delay(0.2, function()
			overlay:Destroy()
		end)
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(overlay) then
			GuiService.SelectedObject = if previousSelection and previousSelection:IsDescendantOf(game) then previousSelection else nil
		end
	end

	local buttons = props.Buttons
	if not buttons then
		buttons = {
			{ Text = props.CancelText or "Cancel", Style = "Ghost", Cancel = true, OnClick = props.OnCancel },
			{ Text = props.ConfirmText or "Confirm", Style = props.Danger and "Danger" or "Primary", OnClick = props.OnConfirm },
		}
	end
	local cancelFn: (() -> ())? = nil
	local firstButton: GuiObject? = nil
	local defaultButton: GuiObject? = nil
	for i, spec in ipairs(buttons) do
		local function run()
			api:Close()
			if type(spec.OnClick) == "function" then
				local ok, err = pcall(spec.OnClick)
				if not ok then
					warn("[Components] modal handler error: " .. tostring(err))
				end
			end
		end
		local b = C.Button({
			Parent = row,
			Text = spec.Text,
			Style = spec.Style or "Secondary",
			Size = UDim2.new(0, math.floor((width - 52) / math.max(1, #buttons)), 0, MIN),
			LayoutOrder = i,
			ZIndex = 4,
			OnClick = run,
		})
		firstButton = firstButton or b
		if spec.Cancel then
			cancelFn = run
		else
			defaultButton = b
		end
	end
	if not cancelFn then
		cancelFn = function()
			api:Close()
		end
	end

	overlay.Activated:Connect(function()
		if props.DismissOnOverlay ~= false and cancelFn then
			cancelFn()
		end
	end)
	ContextActionService:BindActionAtPriority(actionName, function(_, state)
		if state == Enum.UserInputState.Begin and cancelFn then
			cancelFn()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 50, Enum.KeyCode.ButtonB)

	-- Keep the dialog on screen on narrow phones.
	local vp = gui.AbsoluteSize
	if vp.X > 0 and vp.X < width + 24 then
		widthScale.Scale = math.max(0.6, (vp.X - 24) / width)
	end

	C.Tween(overlay, Theme.Tweens.Normal, { BackgroundTransparency = Theme.Transparency.Overlay })
	C.Tween(uiScale, Theme.Tweens.PanelOpen, { Scale = 1 })
	C.PlaySound("UIOpen")
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = defaultButton or firstButton
	end
	return api
end

function C.Confirm(props: any): any
	return C.Modal(props)
end

------------------------------------------------------------------------------------------
-- Icon tiles / item cells
------------------------------------------------------------------------------------------

local CLASS_GLYPH = {
	Blade = "†",
	Greatsword = "⚔",
	Hammer = "⚒",
	Scythe = "☾",
	Gauntlets = "✊",
	Spear = "↟",
	PulseRifle = "⌖",
	RiftBow = "➶",
	VoidCannon = "◉",
}

function C.ItemGlyph(def: any): string
	if type(def) ~= "table" then
		return "?"
	end
	if def.Slot == "Weapon" then
		return CLASS_GLYPH[def.Class] or "⚔"
	elseif def.Slot == "Armor" then
		return "⛨"
	elseif def.Slot == "Trinket" then
		return "✧"
	end
	return def.Icon or "◆"
end

function C.IconTile(props: any): any
	props = props or {}
	local size = props.SizePx or Theme.Sizes.InventoryCell
	local rarityColor = if props.Rarity then Theme.RarityColor(props.Rarity) else (props.Color or Theme.Colors.Stroke)
	local glow = if props.Rarity then Theme.RarityGlow(props.Rarity) else (props.Color or Theme.Colors.Accent)

	local b = Instance.new("TextButton")
	b.Name = props.Name or "Tile"
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Theme.Colors.PanelLight
	b.BackgroundTransparency = 0.05
	b.BorderSizePixel = 0
	b.Size = props.Size or UDim2.fromOffset(size, size)
	b.Position = props.Position or UDim2.new()
	b.AnchorPoint = props.AnchorPoint or Vector2.zero
	b.LayoutOrder = props.LayoutOrder or 0
	b.ZIndex = props.ZIndex or 1
	b.SelectionImageObject = selectionTemplate
	b.Active = props.Interactive ~= false
	b.Selectable = props.Interactive ~= false
	C.Corner(b, Theme.Corner.Medium)
	local stroke = C.Stroke(b, rarityColor, Theme.Stroke.Thick, 0.1)
	local grad = C.Gradient(b, ColorSequence.new(Util.Darken(rarityColor, 0.55), Theme.Colors.Panel), nil, 135)
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(MIN, MIN)
	limit.Parent = b
	local scale = Instance.new("UIScale")
	scale.Parent = b
	local z = (props.ZIndex or 1)

	local glyph = C.Label({
		Name = "Glyph",
		Parent = b,
		Text = props.Glyph or "",
		Font = Theme.Fonts.Title,
		Size = UDim2.fromScale(0.7, 0.6),
		Position = UDim2.fromScale(0.5, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		XAlign = Enum.TextXAlignment.Center,
		Color = props.GlyphColor or glow,
		Scaled = true,
		MaxTextSize = 40,
		ZIndex = z + 1,
	})
	local caption = C.Label({
		Name = "Caption",
		Parent = b,
		Text = props.Caption or "",
		Font = Theme.Fonts.Number,
		Size = UDim2.new(1, -6, 0.24, 0),
		Position = UDim2.new(0.5, 0, 1, -2),
		AnchorPoint = Vector2.new(0.5, 1),
		XAlign = Enum.TextXAlignment.Center,
		Color = Theme.Colors.Text,
		Scaled = true,
		MaxTextSize = 13,
		Stroke = true,
		ZIndex = z + 2,
	})
	local corner = C.Label({
		Name = "Corner",
		Parent = b,
		Text = props.CornerText or "",
		Font = Theme.Fonts.Number,
		Size = UDim2.fromScale(0.45, 0.24),
		Position = UDim2.new(1, -3, 0, 2),
		AnchorPoint = Vector2.new(1, 0),
		XAlign = Enum.TextXAlignment.Right,
		Color = Theme.Colors.Warning,
		Scaled = true,
		MaxTextSize = 13,
		Stroke = true,
		ZIndex = z + 2,
	})
	local tag = C.Label({
		Name = "Tag",
		Parent = b,
		Text = "",
		Font = Theme.Fonts.Heading,
		Size = UDim2.fromScale(0.34, 0.24),
		Position = UDim2.new(0, 3, 0, 2),
		XAlign = Enum.TextXAlignment.Left,
		Color = Theme.Colors.TextDim,
		Scaled = true,
		MaxTextSize = 13,
		Stroke = true,
		ZIndex = z + 2,
	})
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.BackgroundColor3 = Theme.Colors.Background
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.ZIndex = z + 3
	dim.Visible = false
	dim.Parent = b
	C.Corner(dim, Theme.Corner.Medium)

	local api: any = { Button = b, Frame = b, Glyph = glyph, Caption = caption, Stroke = stroke, Selected = false }
	local currentStroke = rarityColor
	local hovering = false
	local function visual()
		local on = hovering or api.Selected
		C.Tween(stroke, Theme.Tweens.Fast, {
			Color = if api.Selected then Theme.Colors.Cyan else (if hovering then glow else currentStroke),
			Thickness = if on then Theme.Stroke.Glow else Theme.Stroke.Thick,
		})
	end
	if props.Interactive ~= false then
		b.MouseEnter:Connect(function()
			hovering = true
			C.Tween(scale, Theme.Tweens.Fast, { Scale = 1.05 })
			visual()
		end)
		b.MouseLeave:Connect(function()
			hovering = false
			C.Tween(scale, Theme.Tweens.Fast, { Scale = 1 })
			visual()
		end)
		b.SelectionGained:Connect(function()
			hovering = true
			visual()
		end)
		b.SelectionLost:Connect(function()
			hovering = false
			visual()
		end)
		b.MouseButton1Down:Connect(function()
			C.Tween(scale, Theme.Tweens.Instant, { Scale = 0.93 })
		end)
		b.MouseButton1Up:Connect(function()
			C.Tween(scale, Theme.Tweens.Pop, { Scale = if hovering then 1.05 else 1 })
		end)
		b.Activated:Connect(function()
			if type(api.OnClick) == "function" then
				C.PlaySound("UIClick")
				local ok, err = pcall(api.OnClick)
				if not ok then
					warn("[Components] tile handler error: " .. tostring(err))
				end
			end
		end)
	end
	api.OnClick = props.OnClick

	function api.SetGlyph(_, text: string, color: Color3?)
		glyph.Text = text
		if color then
			glyph.TextColor3 = color
		end
	end
	function api.SetRarity(_, rarity: string?, fallback: Color3?)
		local col = if rarity then Theme.RarityColor(rarity) else (fallback or Theme.Colors.Stroke)
		glow = if rarity then Theme.RarityGlow(rarity) else (fallback or Theme.Colors.Accent)
		currentStroke = col
		grad.Color = ColorSequence.new(Util.Darken(col, 0.55), Theme.Colors.Panel)
		glyph.TextColor3 = glow
		visual()
	end
	function api.SetCaption(_, text: string)
		caption.Text = text
	end
	function api.SetCorner(_, text: string, color: Color3?)
		corner.Text = text
		if color then
			corner.TextColor3 = color
		end
	end
	function api.SetTag(_, text: string, color: Color3?)
		tag.Text = text
		if color then
			tag.TextColor3 = color
		end
	end
	function api.SetSelected(_, on: boolean)
		api.Selected = on == true
		visual()
	end
	function api.SetDim(_, on: boolean)
		dim.Visible = on == true
	end
	if props.Tooltip then
		C.AttachTooltip(b, props.Tooltip)
	end
	if props.Parent then
		b.Parent = props.Parent
	end
	return api
end

-- Tooltip text for an inventory entry.
function C.ItemTooltip(entry: any): string
	if type(entry) ~= "table" then
		return ""
	end
	local def = Items.Get(entry.Id)
	if not def then
		return tostring(entry.Id)
	end
	local rarity = entry.Rarity or "Common"
	local r = Rarities.Get(rarity)
	local color = Theme.RarityColor(rarity):ToHex()
	local lines = {
		string.format('<font color="#%s"><b>%s%s</b></font>', color, def.Name, if (entry.Upgrade or 0) > 0 then " +" .. entry.Upgrade else ""),
		string.format('<font color="#%s">%s %s</font>', color, if r then r.Name else rarity, def.Slot),
	}
	if def.Slot == "Weapon" then
		table.insert(lines, string.format("Damage %s  ·  %s/s", Util.FormatNumber(Formulas.WeaponDamage(def, rarity, entry.Upgrade or 0)), tostring(Util.Round(def.AttackSpeed, 2))))
	elseif def.Slot == "Armor" then
		local hp, defense = Formulas.ArmorStats(def, rarity, entry.Upgrade or 0)
		table.insert(lines, string.format("+%d Health  ·  +%d Defense", math.floor(hp), math.floor(defense)))
	end
	table.insert(lines, string.format("Power %d  ·  Lv %d", math.floor(Formulas.ItemPower(def, rarity, entry.Upgrade or 0)), def.MinLevel or 1))
	return table.concat(lines, "\n")
end

function C.ItemCell(props: any): any
	props = props or {}
	local api = C.IconTile({
		Parent = props.Parent,
		Name = props.Name or "Item",
		SizePx = props.SizePx,
		Size = props.Size,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
		OnClick = props.OnClick,
	})
	function api.SetEntry(_, entry: any, equipped: boolean?)
		api.Entry = entry
		if type(entry) ~= "table" then
			api:SetGlyph("")
			api:SetRarity(nil)
			api:SetCaption("")
			api:SetCorner("")
			api:SetTag("")
			return
		end
		local def = Items.Get(entry.Id)
		api:SetRarity(entry.Rarity)
		api:SetGlyph(C.ItemGlyph(def))
		api:SetCaption(if def then def.Name else tostring(entry.Id))
		api:SetCorner(if (entry.Upgrade or 0) > 0 then "+" .. entry.Upgrade else "")
		local tagText = ""
		if equipped then
			tagText = "E"
		end
		if entry.Locked then
			tagText = tagText .. "🔒"
		end
		api:SetTag(tagText, if equipped then Theme.Colors.Success else Theme.Colors.TextDim)
	end
	C.AttachTooltip(api.Button, function()
		return C.ItemTooltip(api.Entry)
	end)
	if props.Entry then
		api:SetEntry(props.Entry, props.Equipped)
	end
	return api
end

------------------------------------------------------------------------------------------
-- Currency label
------------------------------------------------------------------------------------------

function C.CurrencyInfo(kind: string): (string, Color3, string)
	if kind == "Shards" then
		return "◆", Theme.Colors.Shards, "Shards"
	elseif kind == "Cores" then
		return "⬢", Theme.Colors.Cores, "Cores"
	end
	local mat = Items.GetMaterial(kind)
	if mat then
		return mat.Icon or "◆", mat.Color or Theme.Colors.Text, mat.Name
	end
	return "•", Theme.Colors.TextDim, kind
end

function C.CurrencyLabel(props: any): any
	props = props or {}
	local glyph, color, name = C.CurrencyInfo(props.Kind or "Shards")
	local f = Instance.new("Frame")
	f.Name = props.Name or ((props.Kind or "Shards") .. "Label")
	f.BackgroundColor3 = Theme.Colors.Panel
	f.BackgroundTransparency = if props.Background == false then 1 else Theme.Transparency.PanelSoft
	f.BorderSizePixel = 0
	f.Size = props.Size or UDim2.fromOffset(120, 30)
	f.Position = props.Position or UDim2.new()
	f.AnchorPoint = props.AnchorPoint or Vector2.zero
	f.LayoutOrder = props.LayoutOrder or 0
	f.ZIndex = props.ZIndex or 1
	if props.Background ~= false then
		C.Corner(f, Theme.Corner.Pill)
		C.Stroke(f, color, Theme.Stroke.Thin, 0.5)
	end
	local z = props.ZIndex or 1
	local icon = C.Label({
		Name = "Icon",
		Parent = f,
		Text = glyph,
		Font = Theme.Fonts.Title,
		Size = UDim2.new(0, 22, 1, 0),
		Position = UDim2.fromOffset(8, 0),
		XAlign = Enum.TextXAlignment.Center,
		Color = color,
		Scaled = true,
		MaxTextSize = 18,
		ZIndex = z + 1,
	})
	local value = C.Label({
		Name = "Value",
		Parent = f,
		Text = "0",
		Font = Theme.Fonts.Number,
		Size = UDim2.new(1, -38, 1, 0),
		Position = UDim2.fromOffset(32, 0),
		Color = Theme.Colors.Text,
		Scaled = true,
		MaxTextSize = props.TextSize or 16,
		ZIndex = z + 1,
	})
	local api: any = { Frame = f, Icon = icon, Value = value, Current = 0 }
	function api.Set(_, n: number, required: number?)
		n = tonumber(n) or 0
		local prev = api.Current
		api.Current = n
		if required then
			value.Text = Util.FormatNumber(n) .. " / " .. Util.FormatNumber(required)
			value.TextColor3 = if n >= required then Theme.Colors.Success else Theme.Colors.Danger
		else
			value.Text = if props.Comma then Util.FormatComma(n) else Util.FormatNumber(n)
			if n > prev and prev > 0 then
				value.TextColor3 = Theme.Colors.Success
				C.Tween(value, Theme.Tweens.Slow, { TextColor3 = Theme.Colors.Text })
			end
		end
	end
	C.AttachTooltip(f, name)
	if props.Parent then
		f.Parent = props.Parent
	end
	return api
end

------------------------------------------------------------------------------------------
-- Stat formatting
------------------------------------------------------------------------------------------

local STAT_NAMES = {
	MaxHealth = "Max Health", Damage = "Damage", CritChance = "Crit Chance", CritMultiplier = "Crit Damage",
	Defense = "Defense", MaxStamina = "Max Stamina", StaminaRegen = "Stamina Regen", MaxEnergy = "Max Energy",
	EnergyRegen = "Energy Regen", AbilityPower = "Ability Power", CooldownReduction = "Cooldown Reduction",
	MoveSpeed = "Move Speed", LifeSteal = "Life Steal", HealthRegen = "Health Regen", AttackSpeed = "Attack Speed",
	MeleeDamage = "Melee Damage", RangedDamage = "Ranged Damage", HeavyDamage = "Heavy Damage",
	KnockbackPower = "Knockback Power", KnockbackResist = "Knockback Resist", Thorns = "Thorns",
	DotResist = "DoT Resist", VoidResist = "Void Resist", BlockReduction = "Block Reduction",
	PerfectBlockWindow = "Perfect Block Window", DodgeCostReduction = "Dodge Cost Reduction",
	DodgeIFrames = "Dodge I-Frames", DodgeDistance = "Dodge Distance", BackstabCrit = "Backstab Crit",
	ProjectileSpeed = "Projectile Speed", AbilityKillRefund = "Ability Kill Refund", AbilityDuration = "Ability Duration",
	LootLuck = "Loot Luck", ShardBonus = "Shard Bonus", XPBonus = "XP Bonus",
}

-- Stats whose value is a fraction (shown as %) or a multiplier around 1 (shown as %).
local FRACTION_STATS = {
	CritChance = true, LifeSteal = true, CooldownReduction = true, KnockbackResist = true, Thorns = true,
	DotResist = true, VoidResist = true, BlockReduction = true, DodgeCostReduction = true, BackstabCrit = true,
	AbilityKillRefund = true, ShardBonus = true, XPBonus = true,
}
local MULTIPLIER_STATS = {
	AbilityPower = true, AttackSpeed = true, MeleeDamage = true, RangedDamage = true, HeavyDamage = true,
	KnockbackPower = true, DodgeDistance = true, ProjectileSpeed = true, AbilityDuration = true, CritMultiplier = true,
}
local SECONDS_STATS = { PerfectBlockWindow = true, DodgeIFrames = true }

function C.StatName(key: string): string
	return STAT_NAMES[key] or key
end

-- Final stat value for display.
function C.FormatStat(key: string, value: number): string
	if type(value) ~= "number" then
		return tostring(value)
	end
	if FRACTION_STATS[key] then
		return Util.FormatPercent(value)
	elseif key == "CritMultiplier" then
		return string.format("x%.2f", value)
	elseif MULTIPLIER_STATS[key] then
		return string.format("x%.2f", value)
	elseif SECONDS_STATS[key] then
		return string.format("%.2fs", value)
	elseif key == "StaminaRegen" or key == "EnergyRegen" or key == "HealthRegen" then
		return string.format("%.1f/s", value)
	elseif key == "LootLuck" then
		return string.format("%.2f", value)
	end
	return Util.FormatNumber(math.floor(value + 0.5))
end

-- One modifier entry {Add?, Mul?} as "+12 Max Health" / "+5% Damage".
function C.FormatModifier(key: string, mod: any): string
	local parts = {}
	if type(mod) == "table" then
		if type(mod.Add) == "number" and mod.Add ~= 0 then
			if FRACTION_STATS[key] or MULTIPLIER_STATS[key] then
				table.insert(parts, (if mod.Add > 0 then "+" else "") .. Util.FormatPercent(mod.Add))
			elseif SECONDS_STATS[key] then
				table.insert(parts, string.format("%+.2fs", mod.Add))
			else
				table.insert(parts, Util.FormatSigned(Util.Round(mod.Add, 2)))
			end
		end
		if type(mod.Mul) == "number" and mod.Mul ~= 0 then
			table.insert(parts, (if mod.Mul > 0 then "+" else "") .. Util.FormatPercent(mod.Mul))
		end
	end
	return table.concat(parts, " ") .. " " .. C.StatName(key)
end

-- Sorted list of modifier lines for a modifier map.
function C.ModifierLines(map: any): { string }
	local lines = {}
	if type(map) ~= "table" then
		return lines
	end
	local keys = Util.Keys(map)
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, k in ipairs(keys) do
		table.insert(lines, C.FormatModifier(k, map[k]))
	end
	return lines
end

------------------------------------------------------------------------------------------
-- Section header / text input / toggle / slider / cost row
------------------------------------------------------------------------------------------

function C.Section(props: any): TextLabel
	props = props or {}
	local l = C.Label({
		Parent = props.Parent,
		Name = props.Name or "Section",
		Text = string.upper(props.Text or ""),
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Small,
		Color = props.Color or Theme.Colors.AccentLight,
		Size = props.Size or UDim2.new(1, 0, 0, 22),
		Position = props.Position,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	})
	local line = Instance.new("Frame")
	line.Name = "Underline"
	line.BorderSizePixel = 0
	line.BackgroundColor3 = props.Color or Theme.Colors.Accent
	line.BackgroundTransparency = 0.4
	line.Size = UDim2.new(1, 0, 0, 1)
	line.Position = UDim2.new(0, 0, 1, -1)
	line.ZIndex = props.ZIndex or 1
	line.Parent = l
	C.Gradient(line, ColorSequence.new(Color3.new(1, 1, 1)), nil, 0, NumberSequence.new(0, 1))
	return l
end

function C.TextInput(props: any): TextBox
	props = props or {}
	local box = Instance.new("TextBox")
	box.Name = props.Name or "Input"
	box.ClearTextOnFocus = false
	box.Text = props.Text or ""
	box.PlaceholderText = props.Placeholder or ""
	box.PlaceholderColor3 = Theme.Colors.TextMuted
	box.TextColor3 = Theme.Colors.Text
	box.Font = Theme.Fonts.Number
	box.TextSize = props.TextSize or Theme.TextSize.Body
	box.BackgroundColor3 = Theme.Colors.BackgroundAlt
	box.BorderSizePixel = 0
	box.Size = props.Size or UDim2.fromOffset(140, MIN)
	box.Position = props.Position or UDim2.new()
	box.AnchorPoint = props.AnchorPoint or Vector2.zero
	box.LayoutOrder = props.LayoutOrder or 0
	box.ZIndex = props.ZIndex or 1
	box.SelectionImageObject = selectionTemplate
	C.Corner(box, Theme.Corner.Medium)
	local stroke = C.Stroke(box, Theme.Colors.Stroke, Theme.Stroke.Normal)
	box.Focused:Connect(function()
		C.Tween(stroke, Theme.Tweens.Fast, { Color = Theme.Colors.Cyan, Transparency = 0 })
	end)
	box.FocusLost:Connect(function(enter)
		C.Tween(stroke, Theme.Tweens.Fast, { Color = Theme.Colors.Stroke, Transparency = Theme.Stroke.Transparency })
		if props.Numeric then
			local n = tonumber((string.gsub(box.Text, "[^%d]", "")))
			box.Text = if n then tostring(math.floor(n)) else ""
		end
		if type(props.OnCommit) == "function" then
			props.OnCommit(box.Text, enter)
		end
	end)
	if props.Numeric then
		box:GetPropertyChangedSignal("Text"):Connect(function()
			local cleaned = string.gsub(box.Text, "[^%d]", "")
			if cleaned ~= box.Text then
				box.Text = cleaned
			end
		end)
	end
	if props.Parent then
		box.Parent = props.Parent
	end
	return box
end

function C.Toggle(props: any): any
	props = props or {}
	local on = props.Value == true
	local b = Instance.new("TextButton")
	b.Name = props.Name or "Toggle"
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Theme.Colors.PanelLight
	b.BorderSizePixel = 0
	b.Size = props.Size or UDim2.fromOffset(84, MIN)
	b.Position = props.Position or UDim2.new()
	b.AnchorPoint = props.AnchorPoint or Vector2.zero
	b.LayoutOrder = props.LayoutOrder or 0
	b.ZIndex = props.ZIndex or 1
	b.SelectionImageObject = selectionTemplate
	C.Corner(b, Theme.Corner.Pill)
	local stroke = C.Stroke(b, Theme.Colors.Stroke, Theme.Stroke.Normal)
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.BorderSizePixel = 0
	knob.BackgroundColor3 = Theme.Colors.Text
	knob.Size = UDim2.new(0, MIN - 12, 0, MIN - 12)
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.ZIndex = (props.ZIndex or 1) + 1
	knob.Parent = b
	C.Corner(knob, Theme.Corner.Pill)
	local api: any = { Button = b, Value = on }
	local function visual(instant: boolean?)
		local goals = { Position = if api.Value then UDim2.new(1, -(MIN - 6), 0.5, 0) else UDim2.new(0, 6, 0.5, 0) }
		if instant then
			knob.Position = goals.Position
		else
			C.Tween(knob, Theme.Tweens.Fast, goals)
		end
		C.Tween(b, Theme.Tweens.Fast, { BackgroundColor3 = if api.Value then Theme.Colors.AccentDark else Theme.Colors.PanelLight })
		stroke.Color = if api.Value then Theme.Colors.Accent else Theme.Colors.Stroke
	end
	function api.Set(_, value: boolean, silent: boolean?)
		api.Value = value == true
		visual()
		if not silent and type(props.OnChanged) == "function" then
			props.OnChanged(api.Value)
		end
	end
	b.Activated:Connect(function()
		C.PlaySound("UIClick")
		api:Set(not api.Value)
	end)
	visual(true)
	if props.Parent then
		b.Parent = props.Parent
	end
	return api
end

function C.Slider(props: any): any
	props = props or {}
	local minV, maxV, step = props.Min or 0, props.Max or 1, props.Step or 0.05
	local holder = Instance.new("Frame")
	holder.Name = props.Name or "Slider"
	holder.BackgroundTransparency = 1
	holder.Size = props.Size or UDim2.fromOffset(300, MIN)
	holder.Position = props.Position or UDim2.new()
	holder.LayoutOrder = props.LayoutOrder or 0
	holder.ZIndex = props.ZIndex or 1
	local z = props.ZIndex or 1
	local api: any = { Frame = holder, Value = props.Value or minV }

	local track = Instance.new("TextButton")
	track.Name = "Track"
	track.Text = ""
	track.AutoButtonColor = false
	track.Selectable = false
	track.BackgroundTransparency = 1
	track.Size = UDim2.new(1, -(MIN * 2 + 70), 1, 0)
	track.Position = UDim2.fromOffset(MIN + 6, 0)
	track.ZIndex = z
	track.Parent = holder
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = Theme.Colors.BackgroundAlt
	bar.Size = UDim2.new(1, 0, 0, 8)
	bar.Position = UDim2.fromScale(0, 0.5)
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.ZIndex = z
	bar.Parent = track
	C.Corner(bar, Theme.Corner.Pill)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = props.Color or Theme.Colors.Accent
	fill.Size = UDim2.fromScale(0, 1)
	fill.ZIndex = z + 1
	fill.Parent = bar
	C.Corner(fill, Theme.Corner.Pill)
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.BorderSizePixel = 0
	knob.BackgroundColor3 = Theme.Colors.Text
	knob.Size = UDim2.fromOffset(22, 22)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(0, 0.5)
	knob.ZIndex = z + 2
	knob.Parent = track
	C.Corner(knob, Theme.Corner.Pill)
	C.Stroke(knob, props.Color or Theme.Colors.Accent, Theme.Stroke.Thick, 0)
	local valueLabel = C.Label({
		Parent = holder,
		Font = Theme.Fonts.Number,
		TextSize = Theme.TextSize.Body,
		Size = UDim2.fromOffset(60, MIN),
		Position = UDim2.new(1, 0, 0, 0),
		AnchorPoint = Vector2.new(1, 0),
		XAlign = Enum.TextXAlignment.Right,
		ZIndex = z,
	})

	local commitToken = 0
	local function commit()
		commitToken += 1
		local token = commitToken
		task.delay(0.35, function()
			if token == commitToken and type(props.OnChanged) == "function" then
				props.OnChanged(api.Value)
			end
		end)
	end
	local function visual()
		local frac = if maxV > minV then (api.Value - minV) / (maxV - minV) else 0
		fill.Size = UDim2.fromScale(frac, 1)
		knob.Position = UDim2.fromScale(frac, 0.5)
		valueLabel.Text = if props.Format then props.Format(api.Value) else string.format("%d%%", math.floor(api.Value * 100 + 0.5))
	end
	function api.Set(_, v: number, silent: boolean?)
		v = math.clamp(math.floor((v - minV) / step + 0.5) * step + minV, minV, maxV)
		if math.abs(v - api.Value) < 1e-6 and not silent then
			visual()
			return
		end
		api.Value = v
		visual()
		if not silent then
			commit()
		end
	end
	local function setFromX(x: number)
		local rel = (x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X)
		api:Set(minV + math.clamp(rel, 0, 1) * (maxV - minV))
	end
	local dragging: InputObject? = nil
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = input
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input == dragging) then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseButton1) then
			dragging = nil
		end
	end)
	C.IconButton({
		Parent = holder,
		Glyph = "−",
		SizePx = MIN,
		Color = props.Color or Theme.Colors.Accent,
		ZIndex = z,
		OnClick = function()
			api:Set(api.Value - step * (props.ButtonSteps or 2))
		end,
	})
	C.IconButton({
		Parent = holder,
		Glyph = "+",
		SizePx = MIN,
		Color = props.Color or Theme.Colors.Accent,
		Position = UDim2.new(1, -70, 0, 0),
		AnchorPoint = Vector2.new(1, 0),
		ZIndex = z,
		OnClick = function()
			api:Set(api.Value + step * (props.ButtonSteps or 2))
		end,
	})
	visual()
	if props.Parent then
		holder.Parent = props.Parent
	end
	return api
end

-- A row of price chips {Shards, Cores, Materials = {[id] = n}} coloured by affordability against
-- `have` = {Shards, Cores, Materials}. Returns (frame, affordable).
function C.CostRow(props: any): (Frame, boolean)
	props = props or {}
	local price = props.Price or {}
	local have = props.Have or {}
	local f = Instance.new("Frame")
	f.Name = props.Name or "Cost"
	f.BackgroundTransparency = 1
	f.Size = props.Size or UDim2.new(1, 0, 0, 26)
	f.Position = props.Position or UDim2.new()
	f.LayoutOrder = props.LayoutOrder or 0
	f.ZIndex = props.ZIndex or 1
	C.ListLayout(f, { Dir = Enum.FillDirection.Horizontal, Padding = 6, VAlign = Enum.VerticalAlignment.Center, Wraps = true })
	local ok = true
	local order = 0
	local function chip(kind: string, need: number, owned: number)
		order += 1
		local enough = owned >= need
		ok = ok and enough
		local glyph, color, name = C.CurrencyInfo(kind)
		local l = C.Label({
			Parent = f,
			Text = string.format('<font color="#%s">%s</font> %s', color:ToHex(), glyph, Util.FormatNumber(need)),
			RichText = true,
			Font = Theme.Fonts.Number,
			TextSize = props.TextSize or Theme.TextSize.Small,
			Color = if enough then Theme.Colors.Text else Theme.Colors.Danger,
			Size = UDim2.fromOffset(0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = order,
			ZIndex = props.ZIndex or 1,
		})
		l.BackgroundTransparency = 0.3
		l.BackgroundColor3 = Theme.Colors.BackgroundAlt
		C.Corner(l, Theme.Corner.Small)
		C.Padding(l, { L = 6, R = 6 })
		C.AttachTooltip(l, string.format("%s: %s / %s", name, Util.FormatComma(owned), Util.FormatComma(need)))
	end
	if (price.Shards or 0) > 0 then
		chip("Shards", price.Shards, have.Shards or 0)
	end
	if (price.Cores or 0) > 0 then
		chip("Cores", price.Cores, have.Cores or 0)
	end
	if type(price.Materials) == "table" then
		local ids = Util.Keys(price.Materials)
		table.sort(ids, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for _, id in ipairs(ids) do
			local n = price.Materials[id]
			if type(n) == "number" and n > 0 then
				chip(id, n, (have.Materials and have.Materials[id]) or 0)
			end
		end
	end
	if order == 0 then
		C.Label({ Parent = f, Text = props.FreeText or "Free", Font = Theme.Fonts.Heading, TextSize = props.TextSize or Theme.TextSize.Small, Color = Theme.Colors.Success, Size = UDim2.fromOffset(60, 24) })
	end
	if props.Parent then
		f.Parent = props.Parent
	end
	return f, ok
end

-- Removes every child except layouts / padding / constraints.
function C.ClearChildren(parent: Instance)
	for _, child in ipairs(parent:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Standard tab split: list area on the left, detail panel on the right (stacked on very narrow screens).
function C.Split(parent: Instance, leftFraction: number?): (Frame, Frame)
	local frac = leftFraction or 0.58
	local left = Instance.new("Frame")
	left.Name = "Left"
	left.BackgroundTransparency = 1
	left.Size = UDim2.new(frac, -6, 1, 0)
	left.Parent = parent
	local right = C.Panel({
		Name = "Right",
		Parent = parent,
		Size = UDim2.new(1 - frac, -6, 1, 0),
		Position = UDim2.new(frac, 6, 0, 0),
		Color = Theme.Colors.BackgroundAlt,
		Transparency = 0.1,
		Clip = true,
	})
	return left, right
end

return C
