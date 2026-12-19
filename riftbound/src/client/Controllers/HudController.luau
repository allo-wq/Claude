--[[
	HudController (Controller, Priority 50) — the in-game HUD (CLIENT_API "UI" / HudController).

	ScreenGui "RiftHUD" (DisplayOrder Theme.Layers.HUD, ScreenInsets = DeviceSafeInsets). Clusters are
	anchored to the screen edges by Scale and sized in offsets under a UIScale bound to
	Components.GetScale() (>= 1 on touch so every button stays >= 44 px).

	  Top-left   player panel: level badge, name/title, health bar (+ Shield overlay from the
	             character attribute "Shield"), stamina and energy bars (character attributes
	             Stamina/MaxStamina/Energy/MaxEnergy), transformation meter + button.
	             Party frames below it (ClientState.Party; member health polled at 4 Hz).
	  Top-centre zone label + PvP indicator (Player attributes Zone, PvP, PvPZone; the chip toggles
	             PvP with the PvPToggle remote), compass strip (cardinals, zone directions, tracked
	             quest zone), active dimension event chip with countdown (ClientState.ActiveEvent),
	             boss health bar (ClientState.ActiveBoss).
	  Top-right  currencies (Shards, Cores) and menu buttons (Inventory, Skills, Quests, Map, Menu)
	             that open MenuController tabs.
	  Right      quest tracker (profile Quests.Tracked); click opens the Quests tab.
	  Bottom     hotbar (4 ability slots with radial cooldown sweeps from ClientState.Cooldowns,
	             energy-cost dim, rank pips; click casts via AbilityController:Cast) and the XP bar.
	             On touch the hotbar hides (InputController's touch ability buttons replace it).
	  Centre     zone name popup when the Player attribute "Zone" changes.
	  Touch      full-screen frame handed to InputController:CreateTouchButtons.

	API
	  HudController:SetVisible(visible)        fade the whole HUD (MenuController hides it on compact screens)
	  HudController:GetScreenGui() -> ScreenGui?
	  HudController:GetTouchFrame() -> Frame?
	  HudController:ShowZonePopup(zoneId)      big zone title popup
	Remotes fired: TransformAction (transformation button), PvPToggle (PvP chip). Listens through
	ClientState (StateSync / DimensionEvent / BossState / PartyState) only.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Config:WaitForChild("Theme"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Zones = require(Config:WaitForChild("Zones"))
local Events = require(Config:WaitForChild("Events"))
local Bosses = require(Config:WaitForChild("Bosses"))
local Quests = require(Config:WaitForChild("Quests"))
local Transformations = require(Config:WaitForChild("Transformations"))

local UI = script.Parent.Parent:WaitForChild("UI")
local C = require(UI:WaitForChild("Components"))

local player = Players.LocalPlayer

local HudController = {
	Name = "HudController",
	Priority = 50,
}

local COLORS = Theme.Colors

-- UI references (filled by _build)
local gui: ScreenGui? = nil
local root: Frame? = nil
local touchFrame: Frame? = nil
local refs: { [string]: any } = {}
local hotbarSlots: { any } = {}
local partyRows: { any } = {}
local compassItems: { any } = {}
local visible = true

local charConns: { RBXScriptConnection } = {}

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function HudController:Init(registry)
	self.Registry = registry
	C.Init(registry)
end

function HudController:_state()
	return self.Registry and self.Registry.ClientState
end

function HudController:_menu(tab: string?)
	local menu = self.Registry and self.Registry.MenuController
	if menu and type(menu.Toggle) == "function" then
		menu:Toggle(tab)
	end
end

-- Height of the Roblox top bar (the HUD uses DeviceSafeInsets, so top clusters sit below it).
local function topInset(): number
	local ok, inset = pcall(function()
		return (GuiService:GetGuiInset())
	end)
	return if ok and typeof(inset) == "Vector2" then inset.Y else 36
end

-- compactMult: extra scale on phone-sized viewports so the top clusters never overlap.
local function cluster(name: string, anchor: Vector2, position: UDim2, size: Vector2, parent: Instance, compactMult: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.AnchorPoint = anchor
	f.Position = position
	f.Size = UDim2.fromOffset(size.X, size.Y)
	f.Parent = parent
	local s = Instance.new("UIScale")
	s.Parent = f
	C.BindScale(s, if C.IsCompact() then (compactMult or 1) else 1)
	return f
end

------------------------------------------------------------------------------------------
-- Build: player panel
------------------------------------------------------------------------------------------

function HudController:_buildPlayerPanel(parent: Frame)
	local panel = cluster("PlayerPanel", Vector2.new(0, 0), UDim2.fromOffset(10, topInset() + 6), Vector2.new(300, 132), parent, 0.8)
	local bg = C.Panel({
		Parent = panel,
		Size = UDim2.new(1, 0, 0, 104),
		Transparency = Theme.Transparency.PanelSoft,
		Glow = COLORS.Accent,
	})

	-- Level badge with XP ring
	local badge = Instance.new("Frame")
	badge.Name = "LevelBadge"
	badge.Size = UDim2.fromOffset(62, 62)
	badge.Position = UDim2.fromOffset(10, 10)
	badge.BackgroundColor3 = COLORS.XPBack
	badge.BorderSizePixel = 0
	badge.ZIndex = 2
	badge.Parent = bg
	C.Corner(badge, Theme.Corner.Pill)
	C.Stroke(badge, COLORS.XP, Theme.Stroke.Thick, 0.2)
	local ring = C.ProgressRing({ Parent = badge, Size = UDim2.fromScale(1, 1), Color = COLORS.XP, Transparency = 0.1, InnerColor = COLORS.Background, Thickness = 0.1, ZIndex = 3 })
	local levelText = C.Label({
		Parent = badge,
		Text = "1",
		Font = Theme.Fonts.Title,
		Size = UDim2.fromScale(0.7, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		XAlign = Enum.TextXAlignment.Center,
		Scaled = true,
		MaxTextSize = 26,
		ZIndex = 5,
	})
	C.Label({
		Parent = badge,
		Text = "LV",
		Font = Theme.Fonts.Heading,
		Size = UDim2.fromScale(0.5, 0.2),
		Position = UDim2.fromScale(0.5, 0.78),
		AnchorPoint = Vector2.new(0.5, 0.5),
		XAlign = Enum.TextXAlignment.Center,
		Color = COLORS.XP,
		Scaled = true,
		MaxTextSize = 11,
		ZIndex = 5,
	})
	C.AttachTooltip(badge, function()
		local state = self:_state()
		if not state then
			return ""
		end
		return string.format("Level %d\n%s / %s XP", state:Get("Level") or 1, Util.FormatComma(state:Get("XP") or 0), Util.FormatComma(state.XPToNext or 0))
	end)

	local name = C.Label({
		Parent = bg,
		Text = player.DisplayName,
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Body,
		Size = UDim2.new(1, -94, 0, 18),
		Position = UDim2.fromOffset(84, 8),
		ZIndex = 2,
	})
	name.TextTruncate = Enum.TextTruncate.AtEnd

	local health = C.Bar({ Parent = bg, Size = UDim2.new(1, -94, 0, 20), Position = UDim2.fromOffset(84, 30), Color = COLORS.Health, BackColor = COLORS.HealthBack, OverlayColor = COLORS.Shield, ZIndex = 2, MaxTextSize = 13 })
	local stamina = C.Bar({ Parent = bg, Size = UDim2.new(1, -94, 0, 12), Position = UDim2.fromOffset(84, 55), Color = COLORS.Stamina, BackColor = COLORS.StaminaBack, ZIndex = 2, MaxTextSize = 10 })
	local energy = C.Bar({ Parent = bg, Size = UDim2.new(1, -94, 0, 12), Position = UDim2.fromOffset(84, 71), Color = COLORS.Energy, BackColor = COLORS.EnergyBack, ZIndex = 2, MaxTextSize = 10 })
	C.AttachTooltip(health.Frame, "Health (Shield shown in cyan)")
	C.AttachTooltip(stamina.Frame, "Stamina: attacks, dodges, blocking and sprinting")
	C.AttachTooltip(energy.Frame, "Energy: spent by abilities and transformations")

	local shieldText = C.Label({
		Parent = bg,
		Text = "",
		Font = Theme.Fonts.Number,
		TextSize = Theme.TextSize.Tiny,
		Color = COLORS.Shield,
		Size = UDim2.new(0, 80, 0, 14),
		Position = UDim2.new(1, -10, 0, 8),
		AnchorPoint = Vector2.new(1, 0),
		XAlign = Enum.TextXAlignment.Right,
		ZIndex = 2,
	})

	-- Transformation meter + button
	local trButton, trApi = C.IconButton({
		Parent = panel,
		Name = "Transform",
		Glyph = "✦",
		Color = COLORS.Pink,
		SizePx = 56,
		Round = true,
		Position = UDim2.fromOffset(0, 80),
		Tooltip = function()
			return self:_transformTooltip()
		end,
		OnClick = function()
			self:_onTransformClick()
		end,
	})
	trButton.ZIndex = 4
	local trMeter = C.Bar({
		Parent = panel,
		Size = UDim2.new(1, -70, 0, 14),
		Position = UDim2.fromOffset(64, 102),
		Color = COLORS.Pink,
		BackColor = COLORS.Background,
		MaxTextSize = 10,
		Format = function()
			return ""
		end,
	})
	local trLabel = C.Label({
		Parent = panel,
		Text = "",
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Tiny,
		Color = COLORS.TextDim,
		Size = UDim2.new(1, -70, 0, 14),
		Position = UDim2.fromOffset(66, 117),
		Stroke = true,
	})

	refs.Level = levelText
	refs.XPRing = ring
	refs.Name = name
	refs.Health = health
	refs.Stamina = stamina
	refs.Energy = energy
	refs.ShieldText = shieldText
	refs.TransformButton = trApi
	refs.TransformMeter = trMeter
	refs.TransformLabel = trLabel

	-- Party frames
	local party = Instance.new("Frame")
	party.Name = "Party"
	party.BackgroundTransparency = 1
	party.Size = UDim2.fromOffset(220, 170)
	party.Position = UDim2.fromOffset(0, 140)
	party.Parent = panel
	C.ListLayout(party, { Padding = 6 })
	refs.Party = party
	for i = 1, 3 do
		local row = C.Panel({ Parent = party, Name = "Member" .. i, Size = UDim2.new(1, 0, 0, 46), Transparency = Theme.Transparency.PanelSoft, Glow = COLORS.Party, LayoutOrder = i, Visible = false })
		local nameLabel = C.Label({ Parent = row, Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(8, 4), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small })
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		local bar = C.Bar({ Parent = row, Size = UDim2.new(1, -16, 0, 12), Position = UDim2.fromOffset(8, 26), Color = COLORS.Party, BackColor = COLORS.HealthBack, MaxTextSize = 10 })
		partyRows[i] = { Frame = row, Name = nameLabel, Bar = bar, Player = nil :: Player? }
	end
end

------------------------------------------------------------------------------------------
-- Build: top centre (zone, compass, event, boss)
------------------------------------------------------------------------------------------

local COMPASS_WIDTH = 380
local CARDINALS = { { "N", 0 }, { "NE", 45 }, { "E", 90 }, { "SE", 135 }, { "S", 180 }, { "SW", 225 }, { "W", 270 }, { "NW", 315 } }

function HudController:_buildTopCentre(parent: Frame)
	local top = cluster("TopCentre", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, topInset() + 4), Vector2.new(560, 200), parent, 0.6)

	-- Zone label + PvP chip
	local zoneRow = Instance.new("Frame")
	zoneRow.Name = "ZoneRow"
	zoneRow.BackgroundTransparency = 1
	zoneRow.Size = UDim2.new(1, 0, 0, 24)
	zoneRow.Parent = top
	local zoneLabel = C.Label({
		Parent = zoneRow,
		Text = "",
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Body,
		Size = UDim2.fromScale(1, 1),
		XAlign = Enum.TextXAlignment.Center,
		Stroke = true,
	})
	local pvpButton, pvpApi = C.Button({
		Parent = zoneRow,
		Name = "PvP",
		Text = "PVP OFF",
		TextSize = Theme.TextSize.Tiny,
		Size = UDim2.fromOffset(74, 44),
		Position = UDim2.new(1, 0, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Style = "Ghost",
		Tooltip = "Toggle open-world PvP (always on inside the Fracture Ring)",
		OnClick = function()
			local on = player:GetAttribute("PvP") == true
			Net.Event("PvPToggle"):FireServer(not on)
		end,
	})
	pvpButton.Size = UDim2.fromOffset(74, 44)
	refs.ZoneLabel = zoneLabel
	refs.PvP = pvpApi

	-- Compass
	local compass = C.Panel({
		Parent = top,
		Name = "Compass",
		Size = UDim2.fromOffset(COMPASS_WIDTH, 26),
		Position = UDim2.new(0.5, 0, 0, 28),
		AnchorPoint = Vector2.new(0.5, 0),
		Transparency = 0.35,
		Corner = Theme.Corner.Pill,
		Clip = true,
		Gradient = false,
	})
	C.Gradient(compass, ColorSequence.new(COLORS.Panel), nil, 0, NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.2),
		NumberSequenceKeypoint.new(0.85, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	}))
	local tick = Instance.new("Frame")
	tick.Name = "Centre"
	tick.BackgroundColor3 = COLORS.Cyan
	tick.BorderSizePixel = 0
	tick.Size = UDim2.new(0, 2, 1, -6)
	tick.Position = UDim2.fromScale(0.5, 0.5)
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.ZIndex = 4
	tick.Parent = compass
	for _, card in ipairs(CARDINALS) do
		local main = #card[1] == 1
		local l = C.Label({
			Parent = compass,
			Text = card[1],
			Font = if main then Theme.Fonts.Title else Theme.Fonts.Body,
			TextSize = if main then 15 else 11,
			Color = if card[1] == "N" then COLORS.Danger else (if main then COLORS.Text else COLORS.TextDim),
			Size = UDim2.fromOffset(30, 26),
			AnchorPoint = Vector2.new(0.5, 0),
			XAlign = Enum.TextXAlignment.Center,
			ZIndex = 3,
		})
		table.insert(compassItems, { Label = l, Angle = card[2] })
	end
	for _, zoneId in ipairs(Zones.List) do
		local z = Zones.Get(zoneId)
		if z and z.Center then
			local l = C.Label({
				Parent = compass,
				Text = "▼",
				Font = Theme.Fonts.Title,
				TextSize = 10,
				Color = z.Color or COLORS.Accent,
				Size = UDim2.fromOffset(16, 12),
				AnchorPoint = Vector2.new(0.5, 0),
				XAlign = Enum.TextXAlignment.Center,
				ZIndex = 3,
			})
			table.insert(compassItems, { Label = l, Zone = zoneId, Center = z.Center })
		end
	end
	local questMark = C.Label({
		Parent = compass,
		Text = "✎",
		Font = Theme.Fonts.Title,
		TextSize = 14,
		Color = COLORS.Warning,
		Size = UDim2.fromOffset(18, 16),
		Position = UDim2.fromOffset(0, 10),
		AnchorPoint = Vector2.new(0.5, 0),
		XAlign = Enum.TextXAlignment.Center,
		ZIndex = 3,
	})
	questMark.Visible = false
	refs.CompassQuest = { Label = questMark, Center = nil :: Vector3? }
	refs.Compass = compass

	-- Event chip
	local eventChip = C.Panel({
		Parent = top,
		Name = "EventChip",
		Size = UDim2.fromOffset(300, 30),
		Position = UDim2.new(0.5, 0, 0, 60),
		AnchorPoint = Vector2.new(0.5, 0),
		Transparency = 0.15,
		Corner = Theme.Corner.Pill,
		Glow = COLORS.Accent,
		StrokeTransparency = 0,
		Visible = false,
	})
	local eventLabel = C.Label({
		Parent = eventChip,
		Text = "",
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Small,
		Size = UDim2.new(1, -16, 1, 0),
		Position = UDim2.fromOffset(8, 0),
		XAlign = Enum.TextXAlignment.Center,
		RichText = true,
	})
	refs.EventChip = eventChip
	refs.EventLabel = eventLabel
	C.AttachTooltip(eventChip, function()
		local state = self:_state()
		local ev = state and state.ActiveEvent
		local def = ev and Events.Get(ev.Id)
		return if def then def.Description else ""
	end)

	-- Boss bar
	local boss = Instance.new("Frame")
	boss.Name = "BossBar"
	boss.BackgroundTransparency = 1
	boss.Size = UDim2.fromOffset(520, 56)
	boss.Position = UDim2.new(0.5, 0, 0, 96)
	boss.AnchorPoint = Vector2.new(0.5, 0)
	boss.Visible = false
	boss.Parent = top
	local bossName = C.Label({
		Parent = boss,
		Text = "",
		Font = Theme.Fonts.Title,
		TextSize = Theme.TextSize.Large,
		Color = COLORS.Text,
		Size = UDim2.new(1, 0, 0, 22),
		XAlign = Enum.TextXAlignment.Center,
		Stroke = true,
		RichText = true,
	})
	local bossBar = C.Bar({
		Parent = boss,
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.fromOffset(0, 26),
		Color = COLORS.BossHealth,
		BackColor = COLORS.BossHealthBack,
		Corner = Theme.Corner.Small,
		MaxTextSize = 13,
	})
	local bossPhase = C.Label({
		Parent = boss,
		Text = "",
		Font = Theme.Fonts.Body,
		TextSize = Theme.TextSize.Tiny,
		Color = COLORS.TextDim,
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.fromOffset(0, 45),
		XAlign = Enum.TextXAlignment.Center,
		Stroke = true,
	})
	refs.Boss = boss
	refs.BossName = bossName
	refs.BossBar = bossBar
	refs.BossPhase = bossPhase
	refs.TopCentre = top
end

------------------------------------------------------------------------------------------
-- Build: top right (currencies, menu buttons) and quest tracker
------------------------------------------------------------------------------------------

local MENU_BUTTONS = {
	{ Tab = "Inventory", Glyph = "▣", Caption = "BAG", Color = COLORS.Cyan, Key = "I" },
	{ Tab = "Skills", Glyph = "✺", Caption = "SKILLS", Color = COLORS.Accent, Key = "K" },
	{ Tab = "Quests", Glyph = "✎", Caption = "QUESTS", Color = COLORS.Warning, Key = "J" },
	{ Tab = "Map", Glyph = "⌖", Caption = "MAP", Color = COLORS.Success, Key = "M" },
	{ Tab = nil, Glyph = "☰", Caption = "MENU", Color = COLORS.Text, Key = "Tab" },
}

function HudController:_buildTopRight(parent: Frame)
	local tr = cluster("TopRight", Vector2.new(1, 0), UDim2.new(1, -10, 0, topInset() + 6), Vector2.new(300, 120), parent, 0.8)
	local currencies = Instance.new("Frame")
	currencies.Name = "Currencies"
	currencies.BackgroundTransparency = 1
	currencies.Size = UDim2.new(1, 0, 0, 30)
	currencies.Parent = tr
	C.ListLayout(currencies, { Dir = Enum.FillDirection.Horizontal, Padding = 8, HAlign = Enum.HorizontalAlignment.Right })
	refs.Shards = C.CurrencyLabel({ Parent = currencies, Kind = "Shards", Size = UDim2.fromOffset(130, 30), LayoutOrder = 1 })
	refs.Cores = C.CurrencyLabel({ Parent = currencies, Kind = "Cores", Size = UDim2.fromOffset(96, 30), LayoutOrder = 2 })

	local buttons = Instance.new("Frame")
	buttons.Name = "MenuButtons"
	buttons.BackgroundTransparency = 1
	buttons.Size = UDim2.new(1, 0, 0, 56)
	buttons.Position = UDim2.fromOffset(0, 38)
	buttons.Parent = tr
	C.ListLayout(buttons, { Dir = Enum.FillDirection.Horizontal, Padding = 6, HAlign = Enum.HorizontalAlignment.Right })
	refs.MenuButtons = {}
	for i, spec in ipairs(MENU_BUTTONS) do
		local _, api = C.IconButton({
			Parent = buttons,
			Name = "Menu_" .. (spec.Tab or "Main"),
			Glyph = spec.Glyph,
			Caption = spec.Caption,
			Color = spec.Color,
			SizePx = 56,
			LayoutOrder = i,
			Tooltip = string.format("%s  [%s]", spec.Tab or "Menu", spec.Key),
			OnClick = function()
				self:_menu(spec.Tab)
			end,
		})
		refs.MenuButtons[spec.Tab or "Main"] = api
	end
	-- Notification dot on the Skills button when points are unspent.
	local skills = refs.MenuButtons.Skills
	if skills then
		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.Size = UDim2.fromOffset(12, 12)
		dot.Position = UDim2.new(1, -4, 0, 4)
		dot.AnchorPoint = Vector2.new(1, 0)
		dot.BackgroundColor3 = COLORS.Warning
		dot.BorderSizePixel = 0
		dot.ZIndex = 5
		dot.Visible = false
		dot.Parent = skills.Button
		C.Corner(dot, Theme.Corner.Pill)
		refs.SkillDot = dot
	end

	-- Quest tracker
	local tracker = Instance.new("Frame")
	tracker.Name = "QuestTracker"
	tracker.BackgroundTransparency = 1
	tracker.AnchorPoint = Vector2.new(1, 0)
	tracker.Size = UDim2.fromOffset(260, 96)
	tracker.Position = UDim2.new(1, 0, 0, 104)
	tracker.Parent = tr
	local panel = C.Panel({ Parent = tracker, Transparency = Theme.Transparency.PanelSoft, Glow = COLORS.Warning, Visible = false })
	local button = Instance.new("TextButton")
	button.Name = "Open"
	button.Text = ""
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromScale(1, 1)
	button.ZIndex = 5
	button.SelectionImageObject = C.SelectionImage
	button.Parent = panel
	button.Activated:Connect(function()
		C.PlaySound("UIClick")
		self:_menu("Quests")
	end)
	C.Label({ Parent = panel, Text = "✎ TRACKED", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Tiny, Color = COLORS.Warning, Size = UDim2.new(1, -16, 0, 14), Position = UDim2.fromOffset(8, 6) })
	local qName = C.Label({ Parent = panel, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Size = UDim2.new(1, -16, 0, 18), Position = UDim2.fromOffset(8, 22) })
	qName.TextTruncate = Enum.TextTruncate.AtEnd
	local qDesc = C.Label({ Parent = panel, Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Size = UDim2.new(1, -16, 0, 30), Position = UDim2.fromOffset(8, 40), Wrap = true, YAlign = Enum.TextYAlignment.Top })
	qDesc.TextTruncate = Enum.TextTruncate.AtEnd
	local qBar = C.Bar({ Parent = panel, Size = UDim2.new(1, -16, 0, 12), Position = UDim2.new(0, 8, 1, -18), Color = COLORS.Warning, BackColor = COLORS.Background, MaxTextSize = 10 })
	refs.Quest = { Panel = panel, Name = qName, Desc = qDesc, Bar = qBar }
end

------------------------------------------------------------------------------------------
-- Build: hotbar + XP bar
------------------------------------------------------------------------------------------

function HudController:_buildBottom(parent: Frame)
	local slotSize = Theme.Sizes.HotbarSlot
	local hb = cluster("Hotbar", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -18), Vector2.new(4 * (slotSize + 12) + 12, slotSize + 26), parent)
	C.ListLayout(hb, { Dir = Enum.FillDirection.Horizontal, Padding = 12, HAlign = Enum.HorizontalAlignment.Center, VAlign = Enum.VerticalAlignment.Top })
	refs.Hotbar = hb
	for i = 1, 4 do
		local holder = Instance.new("Frame")
		holder.Name = "Slot" .. i
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(slotSize, slotSize + 20)
		holder.LayoutOrder = i
		holder.Parent = hb
		local button, api = C.IconButton({
			Parent = holder,
			Glyph = "",
			SizePx = slotSize,
			Round = true,
			Color = COLORS.Stroke,
			Transparency = 0.15,
			Background = COLORS.BackgroundAlt,
			ClickSound = false,
			Tooltip = function()
				return self:_slotTooltip(i)
			end,
			OnClick = function()
				self:_onSlotClick(i)
			end,
		})
		local ring = C.ProgressRing({ Parent = button, Size = UDim2.fromScale(1, 1), Color = COLORS.Cooldown, Transparency = 0.3, ZIndex = 4 })
		local cdText = C.Label({
			Parent = button,
			Text = "",
			Font = Theme.Fonts.Number,
			Size = UDim2.fromScale(0.6, 0.4),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			XAlign = Enum.TextXAlignment.Center,
			Scaled = true,
			MaxTextSize = 22,
			Stroke = true,
			ZIndex = 6,
		})
		local key = C.Label({
			Parent = holder,
			Text = tostring(i),
			Font = Theme.Fonts.Heading,
			TextSize = Theme.TextSize.Tiny,
			Color = COLORS.TextDim,
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.fromOffset(-2, -2),
			XAlign = Enum.TextXAlignment.Center,
			ZIndex = 7,
		})
		key.BackgroundTransparency = 0.1
		key.BackgroundColor3 = COLORS.Panel
		C.Corner(key, Theme.Corner.Pill)
		local pips = Instance.new("Frame")
		pips.Name = "Pips"
		pips.BackgroundTransparency = 1
		pips.Size = UDim2.new(1, 0, 0, 6)
		pips.Position = UDim2.fromOffset(0, slotSize + 6)
		pips.Parent = holder
		C.ListLayout(pips, { Dir = Enum.FillDirection.Horizontal, Padding = 3, HAlign = Enum.HorizontalAlignment.Center })
		local pipFrames = {}
		for p = 1, 5 do
			local pip = Instance.new("Frame")
			pip.Size = UDim2.fromOffset(8, 5)
			pip.BorderSizePixel = 0
			pip.BackgroundColor3 = COLORS.Stroke
			pip.LayoutOrder = p
			pip.Parent = pips
			C.Corner(pip, Theme.Corner.Pill)
			pipFrames[p] = pip
		end
		hotbarSlots[i] = { Button = button, Api = api, Ring = ring, Text = cdText, Key = key, Pips = pipFrames, Id = nil :: string?, Ready = true }
	end

	-- XP bar (full width, bottom edge)
	local xp = C.Bar({
		Parent = parent,
		Name = "XPBar",
		Size = UDim2.new(1, -20, 0, 8),
		Position = UDim2.new(0.5, 0, 1, -5),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = COLORS.XP,
		BackColor = COLORS.XPBack,
		ShowText = false,
	})
	local xpText = C.Label({
		Parent = parent,
		Name = "XPText",
		Text = "",
		Font = Theme.Fonts.Number,
		TextSize = Theme.TextSize.Tiny,
		Color = COLORS.XP,
		Size = UDim2.new(0, 300, 0, 14),
		Position = UDim2.new(1, -12, 1, -14),
		AnchorPoint = Vector2.new(1, 1),
		XAlign = Enum.TextXAlignment.Right,
		Stroke = true,
	})
	refs.XPBar = xp
	refs.XPText = xpText
end

------------------------------------------------------------------------------------------
-- Build: zone popup
------------------------------------------------------------------------------------------

function HudController:_buildZonePopup(parent: Frame)
	local popup = Instance.new("Frame")
	popup.Name = "ZonePopup"
	popup.BackgroundTransparency = 1
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Position = UDim2.fromScale(0.5, 0.3)
	popup.Size = UDim2.new(0.8, 0, 0, 90)
	popup.Visible = false
	popup.Parent = parent
	local title = C.Label({
		Parent = popup,
		Font = Theme.Fonts.Title,
		Size = UDim2.new(1, 0, 0, 52),
		XAlign = Enum.TextXAlignment.Center,
		Scaled = true,
		MaxTextSize = Theme.TextSize.Huge,
		Stroke = true,
	})
	local line = Instance.new("Frame")
	line.BorderSizePixel = 0
	line.BackgroundColor3 = COLORS.Accent
	line.Size = UDim2.new(0, 0, 0, 2)
	line.Position = UDim2.new(0.5, 0, 0, 56)
	line.AnchorPoint = Vector2.new(0.5, 0)
	line.Parent = popup
	C.Gradient(line, ColorSequence.new(COLORS.Text), nil, 0, NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	}))
	local sub = C.Label({
		Parent = popup,
		Font = Theme.Fonts.Body,
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.fromOffset(0, 62),
		XAlign = Enum.TextXAlignment.Center,
		Color = COLORS.TextDim,
		Scaled = true,
		MaxTextSize = Theme.TextSize.Large,
		Stroke = true,
	})
	refs.ZonePopup = { Frame = popup, Title = title, Line = line, Sub = sub, Token = 0 }
end

------------------------------------------------------------------------------------------
-- Build all
------------------------------------------------------------------------------------------

function HudController:_build()
	local g = C.ScreenGui("RiftHUD", Theme.Layers.HUD)
	gui = g
	local r = Instance.new("Frame")
	r.Name = "Root"
	r.BackgroundTransparency = 1
	r.Size = UDim2.fromScale(1, 1)
	r.Parent = g
	root = r

	local t = Instance.new("Frame")
	t.Name = "Touch"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.ZIndex = 1
	t.Parent = g
	touchFrame = t

	self:_buildPlayerPanel(r)
	self:_buildTopCentre(r)
	self:_buildTopRight(r)
	self:_buildBottom(r)
	self:_buildZonePopup(r)
end

------------------------------------------------------------------------------------------
-- Updates: state driven
------------------------------------------------------------------------------------------

function HudController:_updateLevel()
	local state = self:_state()
	if not state then
		return
	end
	local level = state:Get("Level") or 1
	local xp = state:Get("XP") or 0
	local toNext = state.XPToNext or Formulas.XPToNext(level)
	local frac = if toNext > 0 and toNext < math.huge then math.clamp(xp / toNext, 0, 1) else 1
	local prevLevel = tonumber(refs.Level.Text)
	refs.Level.Text = tostring(level)
	refs.XPRing:Set(frac)
	refs.XPBar:Set(xp, if toNext < math.huge then toNext else xp)
	refs.XPText.Text = if toNext < math.huge then string.format("LV %d  ·  %s / %s XP", level, Util.FormatComma(math.floor(xp)), Util.FormatComma(math.floor(toNext))) else string.format("LV %d  ·  MAX", level)
	if prevLevel and level > prevLevel then
		local s = Instance.new("UIScale")
		s.Scale = 1.5
		s.Parent = refs.Level
		C.Tween(s, Theme.Tweens.Bounce, { Scale = 1 })
		task.delay(0.6, function()
			s:Destroy()
		end)
	end
	local rebirths = state:Get("Rebirths") or 0
	local title = player:GetAttribute("Title")
	refs.Name.Text = if type(title) == "string" and title ~= "" then string.format("%s  ·  %s", player.DisplayName, title) else (if rebirths > 0 then string.format("%s  ·  R%d", player.DisplayName, rebirths) else player.DisplayName)
end

function HudController:_updateCurrency()
	local state = self:_state()
	if not state then
		return
	end
	refs.Shards:Set(state:Get("Shards") or 0)
	refs.Cores:Set(state:Get("Cores") or 0)
end

function HudController:_updatePoints()
	local state = self:_state()
	if not state or not refs.SkillDot then
		return
	end
	local sp = state:Get("SkillPoints") or 0
	local st = state:Get("StatPoints") or 0
	refs.SkillDot.Visible = sp > 0 or st > 0
end

function HudController:_refreshHotbar()
	local state = self:_state()
	if not state then
		return
	end
	local hotbar = state:Get("Hotbar") or {}
	local owned = state:Get("Abilities") or {}
	for i, slot in ipairs(hotbarSlots) do
		local id = hotbar[i]
		local def = Abilities.Get(id)
		local entry = def and owned[id]
		local unlocked = def ~= nil and type(entry) == "table" and entry.Unlocked == true
		slot.Id = if unlocked then id else nil
		if unlocked and def then
			slot.Api:SetGlyph(def.Icon or string.sub(def.Name, 1, 1), def.Color or COLORS.Text)
			slot.Api.Stroke.Color = def.Color or COLORS.Accent
			local rank = entry.Rank or 1
			for p, pip in ipairs(slot.Pips) do
				pip.Visible = p <= (def.MaxRank or 5)
				pip.BackgroundColor3 = if p <= rank then (def.Color or COLORS.Accent) else COLORS.Stroke
			end
		else
			slot.Api:SetGlyph("+", COLORS.TextMuted)
			slot.Api.Stroke.Color = COLORS.Stroke
			slot.Ring:Set(0)
			slot.Text.Text = ""
			for _, pip in ipairs(slot.Pips) do
				pip.Visible = false
			end
		end
	end
end

function HudController:_updateQuest()
	local state = self:_state()
	local q = refs.Quest
	if not state or not q then
		return
	end
	local quests = state:Get("Quests") or {}
	local tracked = quests.Tracked
	local def = Quests.Get(tracked)
	local active = quests.Active or {}
	-- On phone-sized touch screens the tracker would sit under the touch controls.
	if not def or active[tracked] == nil or (self:_isTouch() and C.IsCompact()) then
		q.Panel.Visible = false
		refs.CompassQuest.Center = nil
		return
	end
	q.Panel.Visible = true
	q.Name.Text = def.Name
	q.Desc.Text = if def.Hint and def.Hint ~= "" then def.Hint else def.Description
	local progress = math.min(active[tracked] or 0, def.Amount)
	q.Bar:Set(progress, def.Amount)
	q.Bar:SetColor(if progress >= def.Amount then COLORS.Success else COLORS.Warning)
	if progress >= def.Amount then
		q.Bar:SetText("COMPLETE · CLAIM")
	end
	local zone = def.Zone and Zones.Get(def.Zone)
	refs.CompassQuest.Center = if zone then zone.Center else nil
end

function HudController:_updateZone()
	local zoneId = player:GetAttribute("Zone")
	local z = Zones.Get(zoneId)
	if z then
		refs.ZoneLabel.Text = z.Name
		refs.ZoneLabel.TextColor3 = z.Color or COLORS.Text
	else
		refs.ZoneLabel.Text = "The Wilds"
		refs.ZoneLabel.TextColor3 = COLORS.TextDim
	end
	self:_updatePvP()
end

function HudController:_updatePvP()
	local toggled = player:GetAttribute("PvP") == true
	local inZone = player:GetAttribute("PvPZone") == true
	local api = refs.PvP
	if not api then
		return
	end
	if inZone then
		api:SetText("⚔ PVP ZONE")
		api:SetColor(Color3.fromRGB(110, 18, 30), COLORS.PvP)
		api.Label.TextColor3 = COLORS.Text
	elseif toggled then
		api:SetText("⚔ PVP ON")
		api:SetColor(Color3.fromRGB(90, 16, 26), COLORS.PvP)
		api.Label.TextColor3 = COLORS.Text
	else
		api:SetText("PVP OFF")
		api:SetColor(COLORS.Panel, COLORS.Stroke)
		api.Label.TextColor3 = COLORS.TextDim
	end
end

function HudController:_updateBoss()
	local state = self:_state()
	local boss = state and state.ActiveBoss
	local frame = refs.Boss
	if not boss or boss.Active == false then
		if frame.Visible then
			frame.Visible = false
		end
		return
	end
	local def = Bosses.Get(boss.BossId)
	local wasHidden = not frame.Visible
	frame.Visible = true
	local title = def and def.Title or ""
	refs.BossName.Text = string.format("☠ %s%s", boss.Name or (def and def.Name) or "Boss", if title ~= "" then string.format('  <font color="#%s" size="13">%s</font>', COLORS.TextDim:ToHex(), title) else "")
	refs.BossBar:Set(boss.Health or 0, boss.MaxHealth or 1, wasHidden)
	local phaseName = ""
	if def and def.Phases and boss.Phase and def.Phases[boss.Phase] then
		phaseName = def.Phases[boss.Phase].Name or ""
	end
	refs.BossPhase.Text = string.format("PHASE %d%s", boss.Phase or 1, if phaseName ~= "" then "  ·  " .. string.upper(phaseName) else "")
	if wasHidden then
		local s = Instance.new("UIScale")
		s.Scale = 0.8
		s.Parent = frame
		C.Tween(s, Theme.Tweens.PanelOpen, { Scale = 1 })
		task.delay(0.4, function()
			s:Destroy()
		end)
	end
end

function HudController:_updateEvent()
	local state = self:_state()
	local ev = state and state.ActiveEvent
	local chip = refs.EventChip
	local def = ev and Events.Get(ev.Id)
	if not def then
		chip.Visible = false
		return
	end
	if not chip.Visible then
		chip.Visible = true
		local s = Instance.new("UIScale")
		s.Scale = 0.6
		s.Parent = chip
		C.Tween(s, Theme.Tweens.PanelOpen, { Scale = 1 })
		task.delay(0.4, function()
			s:Destroy()
		end)
	end
	local stroke = chip:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = def.Color or COLORS.Accent
	end
	local remaining = 0
	if type(ev.EndsAt) == "number" and state then
		remaining = math.max(0, ev.EndsAt - state:ServerNow())
	end
	local hex = (def.Color or COLORS.Accent):ToHex()
	if ev.Phase == "Warn" then
		refs.EventLabel.Text = string.format('<font color="#%s">%s %s</font>  incoming  <b>%s</b>', hex, def.Icon or "✦", string.upper(def.Name), Util.FormatTime(remaining))
	else
		refs.EventLabel.Text = string.format('<font color="#%s">%s %s</font>  <b>%s</b>', hex, def.Icon or "✦", string.upper(def.Name), Util.FormatTime(remaining))
	end
end

function HudController:_updateParty()
	local state = self:_state()
	local party = state and state.Party
	local members = {}
	if type(party) == "table" and type(party.Members) == "table" then
		for _, m in ipairs(party.Members) do
			if typeof(m) == "Instance" and m ~= player and m.Parent == Players then
				table.insert(members, m)
			end
		end
	end
	for i, row in ipairs(partyRows) do
		local m = members[i]
		row.Player = m
		row.Frame.Visible = m ~= nil
		if m then
			local leader = type(party) == "table" and party.Leader == m
			row.Name.Text = (if leader then "♛ " else "") .. m.DisplayName
		end
	end
end

function HudController:_pollParty()
	for _, row in ipairs(partyRows) do
		local m: Player? = row.Player
		if m then
			local char = m.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum then
				row.Bar:Set(hum.Health, hum.MaxHealth)
				row.Bar:SetColor(if hum.Health <= 0 then COLORS.TextMuted else COLORS.Party)
			else
				row.Bar:Set(0, 1)
				row.Bar:SetText("—")
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Character bars
------------------------------------------------------------------------------------------

function HudController:_bindCharacter(char: Model)
	for _, c in ipairs(charConns) do
		c:Disconnect()
	end
	table.clear(charConns)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum or not hum:IsA("Humanoid") then
		return
	end
	local function health()
		local hp, max = hum.Health, math.max(1, hum.MaxHealth)
		refs.Health:Set(hp, max)
		local low = hp / max < 0.3
		refs.Health:SetColor(if low then COLORS.HealthLow else COLORS.Health)
		local shield = char:GetAttribute("Shield")
		local s = if type(shield) == "number" then shield else 0
		refs.Health:SetOverlay(s / max)
		refs.ShieldText.Text = if s > 0 then string.format("⛨ %s", Util.FormatNumber(math.floor(s))) else ""
	end
	local function stamina()
		local cur, max = char:GetAttribute("Stamina"), char:GetAttribute("MaxStamina")
		refs.Stamina:Set(if type(cur) == "number" then cur else 0, if type(max) == "number" then max else 100)
		refs.Stamina:SetColor(if char:GetAttribute("Exhausted") == true then COLORS.Danger else COLORS.Stamina)
	end
	local function energy()
		local cur, max = char:GetAttribute("Energy"), char:GetAttribute("MaxEnergy")
		refs.Energy:Set(if type(cur) == "number" then cur else 0, if type(max) == "number" then max else 100)
	end
	table.insert(charConns, hum.HealthChanged:Connect(health))
	table.insert(charConns, hum:GetPropertyChangedSignal("MaxHealth"):Connect(health))
	table.insert(charConns, char:GetAttributeChangedSignal("Shield"):Connect(health))
	table.insert(charConns, char:GetAttributeChangedSignal("Stamina"):Connect(stamina))
	table.insert(charConns, char:GetAttributeChangedSignal("MaxStamina"):Connect(stamina))
	table.insert(charConns, char:GetAttributeChangedSignal("Exhausted"):Connect(stamina))
	table.insert(charConns, char:GetAttributeChangedSignal("Energy"):Connect(energy))
	table.insert(charConns, char:GetAttributeChangedSignal("MaxEnergy"):Connect(energy))
	health()
	stamina()
	energy()
end

------------------------------------------------------------------------------------------
-- Hotbar / transformation interaction
------------------------------------------------------------------------------------------

function HudController:_slotTooltip(i: number): string
	local slot = hotbarSlots[i]
	local def = slot and Abilities.Get(slot.Id)
	if not def then
		return "Empty slot — assign abilities in the Abilities tab"
	end
	local state = self:_state()
	local owned = state and state:Get("Abilities") or {}
	local rank = owned[def.Id] and owned[def.Id].Rank or 1
	local combat = state and state:GetCombat() or {}
	return string.format("<b>%s</b>  (Rank %d)\n%s\n%d energy  ·  %ss cooldown", def.Name, rank, def.Description or "", Formulas.AbilityEnergyCost(def.Id, rank), Util.FormatCooldown(Formulas.AbilityCooldown(def.Id, rank, combat.CooldownReduction or 0)))
end

function HudController:_onSlotClick(i: number)
	local slot = hotbarSlots[i]
	if not slot or not slot.Id then
		self:_menu("Abilities")
		return
	end
	local ac = self.Registry and self.Registry.AbilityController
	if ac and type(ac.Cast) == "function" then
		ac:Cast(i)
	end
end

-- The transformation the button would activate (mirrors AbilityController's choice, preferring
-- the one picked in the Rebirth/Transform menu).
function HudController:_chooseTransform(): any
	local state = self:_state()
	if not state then
		return nil
	end
	local profile = state:Get()
	local tr = type(profile.Transformations) == "table" and profile.Transformations or {}
	local unlocked = type(tr.Unlocked) == "table" and tr.Unlocked or {}
	local menu = self.Registry and self.Registry.MenuController
	local preferred = menu and menu.PreferredTransform
	local pdef = Transformations.Get(preferred)
	if pdef and (unlocked[pdef.Id] or Transformations.MeetsUnlock(pdef, profile)) then
		return pdef
	end
	for i = #Transformations.List, 1, -1 do
		local def = Transformations.Get(Transformations.List[i])
		if def and (unlocked[def.Id] or Transformations.MeetsUnlock(def, profile)) then
			return def
		end
	end
	return nil
end

function HudController:_transformTooltip(): string
	local active = Transformations.Get(player:GetAttribute("Transformation"))
	if active then
		return string.format("<b>%s</b> active — tap to revert  [T]", active.Name)
	end
	local def = self:_chooseTransform()
	if not def then
		return "Transformations unlock through rebirths and rare boss materials  [T]"
	end
	local cost = def.ActivationCost or {}
	return string.format("<b>%s</b>\n%s\nCost: %d energy%s  [T]", def.Name, def.Description or "", cost.Energy or 0, if (cost.Cores or 0) > 0 then string.format(", %d cores", cost.Cores) else "")
end

function HudController:_onTransformClick()
	if type(player:GetAttribute("Transformation")) == "string" then
		Net.Event("TransformAction"):FireServer(nil)
		return
	end
	local cooldownUntil = player:GetAttribute("TransformCooldownUntil")
	if type(cooldownUntil) == "number" and cooldownUntil > os.time() then
		C.Notify("Transformation recharging: " .. Util.FormatDuration(cooldownUntil - os.time()), "Warning")
		C.PlaySound("Error")
		return
	end
	local def = self:_chooseTransform()
	if not def then
		C.Notify("No transformation unlocked yet", "Info")
		self:_menu("Rebirth")
		return
	end
	Net.Event("TransformAction"):FireServer(def.Id)
end

------------------------------------------------------------------------------------------
-- Per-tick updates (throttled)
------------------------------------------------------------------------------------------

function HudController:_tickHotbar()
	local state = self:_state()
	if not state or not state:IsReady() then
		return
	end
	local ac = self.Registry and self.Registry.AbilityController
	local owned = state:Get("Abilities") or {}
	local combat = state:GetCombat() or {}
	local char = player.Character
	local energy = char and char:GetAttribute("Energy")
	for _, slot in ipairs(hotbarSlots) do
		local id = slot.Id
		if id then
			local remaining, total = 0, 0
			if ac and type(ac.GetCooldown) == "function" then
				remaining, total = ac:GetCooldown(id)
			else
				local rank = owned[id] and owned[id].Rank or 1
				total = Formulas.AbilityCooldown(id, rank, combat.CooldownReduction or 0)
				local endsAt = state.Cooldowns[id]
				remaining = if type(endsAt) == "number" then math.max(0, endsAt - state:ServerNow()) else 0
			end
			if remaining > 0.05 and total > 0 then
				slot.Ring:Set(remaining / total)
				slot.Text.Text = Util.FormatCooldown(remaining)
				slot.Ready = false
			else
				slot.Ring:Set(0)
				slot.Text.Text = ""
				if not slot.Ready then
					slot.Ready = true
					-- Ready flash
					local s = Instance.new("UIScale")
					s.Scale = 1.18
					s.Parent = slot.Api.Glyph
					C.Tween(s, Theme.Tweens.Pop, { Scale = 1 })
					task.delay(0.4, function()
						s:Destroy()
					end)
				end
			end
			local rank = owned[id] and owned[id].Rank or 1
			local lacksEnergy = type(energy) == "number" and energy + 0.01 < Formulas.AbilityEnergyCost(id, rank)
			slot.Api.Glyph.TextTransparency = if lacksEnergy then 0.6 else 0
			slot.Button.BackgroundColor3 = if lacksEnergy then COLORS.EnergyBack else COLORS.BackgroundAlt
		end
	end
end

function HudController:_tickTransform()
	local meter, label, button = refs.TransformMeter, refs.TransformLabel, refs.TransformButton
	if not meter then
		return
	end
	local activeId = player:GetAttribute("Transformation")
	local active = Transformations.Get(activeId)
	if active then
		local endsAt = player:GetAttribute("TransformEndsAt")
		local remaining = if type(endsAt) == "number" then math.max(0, endsAt - workspace:GetServerTimeNow()) else 0
		meter:SetColor(active.Color or COLORS.Pink)
		meter:Set(remaining, active.Duration or 1, true)
		label.Text = string.format("%s  %s", string.upper(active.Name), Util.FormatCooldown(remaining))
		label.TextColor3 = active.Color or COLORS.Pink
		button:SetGlyph(active.Icon or "✦", active.Color)
		button.Stroke.Color = active.Color or COLORS.Pink
		return
	end
	local def = self:_chooseTransform()
	local cooldownUntil = player:GetAttribute("TransformCooldownUntil")
	local now = os.time()
	if def then
		button:SetGlyph(def.Icon or "✦", def.Color)
		button.Stroke.Color = def.Color or COLORS.Pink
	else
		button:SetGlyph("✦", COLORS.TextMuted)
		button.Stroke.Color = COLORS.Stroke
	end
	if type(cooldownUntil) == "number" and cooldownUntil > now and def then
		local remaining = cooldownUntil - now
		meter:SetColor(COLORS.TextMuted)
		meter:Set(math.max(0, def.Cooldown - remaining), def.Cooldown, true)
		label.Text = "RECHARGING  " .. Util.FormatDuration(remaining)
		label.TextColor3 = COLORS.TextMuted
	elseif def then
		meter:SetColor(def.Color or COLORS.Pink)
		meter:Set(1, 1, true)
		label.Text = string.upper(def.Name) .. "  READY"
		label.TextColor3 = def.Color or COLORS.Pink
	else
		meter:Set(0, 1, true)
		label.Text = "NO TRANSFORMATION"
		label.TextColor3 = COLORS.TextMuted
	end
end

local function normalizeDeg(a: number): number
	a = a % 360
	if a > 180 then
		a -= 360
	end
	return a
end

function HudController:_tickCompass()
	local cam = workspace.CurrentCamera
	if not cam or not refs.Compass or not refs.Compass.Visible then
		return
	end
	local look = cam.CFrame.LookVector
	-- Heading in degrees, 0 = north (-Z), 90 = east (+X).
	local heading = math.deg(math.atan2(look.X, -look.Z))
	local camPos = cam.CFrame.Position
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local origin = if hrp and hrp:IsA("BasePart") then hrp.Position else camPos
	local currentZone = player:GetAttribute("Zone")
	local function place(label: TextLabel, angle: number)
		local delta = normalizeDeg(angle - heading)
		if math.abs(delta) > 85 then
			label.Visible = false
			return
		end
		label.Visible = true
		label.Position = UDim2.new(0.5 + delta / 180, 0, 0, label.Position.Y.Offset)
		label.TextTransparency = math.clamp((math.abs(delta) - 55) / 30, 0, 1)
	end
	for _, item in ipairs(compassItems) do
		if item.Center then
			local d = item.Center - origin
			if item.Zone == currentZone or Vector2.new(d.X, d.Z).Magnitude < 40 then
				item.Label.Visible = false
			else
				place(item.Label, math.deg(math.atan2(d.X, -d.Z)))
			end
		else
			place(item.Label, item.Angle)
		end
	end
	local q = refs.CompassQuest
	if q.Center then
		local d = q.Center - origin
		if Vector2.new(d.X, d.Z).Magnitude < 60 then
			q.Label.Visible = false
		else
			place(q.Label, math.deg(math.atan2(d.X, -d.Z)))
		end
	else
		q.Label.Visible = false
	end
end

------------------------------------------------------------------------------------------
-- Zone popup
------------------------------------------------------------------------------------------

function HudController:ShowZonePopup(zoneId: string)
	local z = Zones.Get(zoneId)
	local p = refs.ZonePopup
	if not z or not p then
		return
	end
	p.Token += 1
	local token = p.Token
	p.Title.Text = string.upper(z.Name)
	p.Title.TextColor3 = z.Color or COLORS.Text
	p.Sub.Text = z.Subtitle or ""
	p.Line.BackgroundColor3 = z.Color or COLORS.Accent
	p.Title.TextTransparency = 1
	p.Sub.TextTransparency = 1
	p.Line.Size = UDim2.new(0, 0, 0, 2)
	p.Frame.Visible = true
	C.Tween(p.Title, Theme.Tweens.Slow, { TextTransparency = 0 })
	C.Tween(p.Sub, Theme.Tweens.Slow, { TextTransparency = 0 })
	C.Tween(p.Line, Theme.Tweens.Slow, { Size = UDim2.new(0.5, 0, 0, 2) })
	task.delay(3, function()
		if token ~= p.Token then
			return
		end
		C.Tween(p.Title, Theme.Tweens.Slow, { TextTransparency = 1 })
		C.Tween(p.Sub, Theme.Tweens.Slow, { TextTransparency = 1 })
		C.Tween(p.Line, Theme.Tweens.Slow, { Size = UDim2.new(0, 0, 0, 2) })
		task.delay(0.5, function()
			if token == p.Token then
				p.Frame.Visible = false
			end
		end)
	end)
end

------------------------------------------------------------------------------------------
-- Visibility / input kind
------------------------------------------------------------------------------------------

function HudController:SetVisible(on: boolean)
	visible = on == true
	if not root then
		return
	end
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("GuiObject") and child.Name ~= "ZonePopup" then
			child.Visible = visible and (child.Name ~= "Hotbar" or not self:_isTouch())
		end
	end
	if visible then
		self:_updateParty()
	end
end

function HudController:GetScreenGui(): ScreenGui?
	return gui
end

function HudController:GetTouchFrame(): Frame?
	return touchFrame
end

function HudController:_isTouch(): boolean
	local input = self.Registry and self.Registry.InputController
	if input and type(input.IsTouch) == "function" then
		return input:IsTouch()
	end
	return false
end

function HudController:_applyInputKind()
	if refs.Hotbar then
		refs.Hotbar.Visible = visible and not self:_isTouch()
	end
	if refs.Quest then
		self:_updateQuest()
	end
	local gamepad = false
	local input = self.Registry and self.Registry.InputController
	if input and type(input.IsGamepad) == "function" then
		gamepad = input:IsGamepad()
	end
	local hints = if gamepad then { "LB+X", "LB+Y", "LB+B", "LB+A" } else { "1", "2", "3", "4" }
	for i, slot in ipairs(hotbarSlots) do
		slot.Key.Text = hints[i]
		slot.Key.Size = UDim2.fromOffset(if gamepad then 36 else 18, 18)
	end
end

------------------------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------------------------

function HudController:Start()
	self:_build()
	local state = self:_state()

	-- Touch controls
	local input = self.Registry and self.Registry.InputController
	if input and type(input.CreateTouchButtons) == "function" and touchFrame then
		local ok, err = pcall(input.CreateTouchButtons, input, touchFrame)
		if not ok then
			warn("[HudController] CreateTouchButtons failed: " .. tostring(err))
		end
	end
	if input and input.InputTypeChanged then
		input.InputTypeChanged:Connect(function()
			self:_applyInputKind()
		end)
	end
	self:_applyInputKind()

	-- Character
	if player.Character then
		task.spawn(function()
			self:_bindCharacter(player.Character)
		end)
	end
	player.CharacterAdded:Connect(function(char)
		self:_bindCharacter(char)
	end)

	-- Player attributes
	player:GetAttributeChangedSignal("Zone"):Connect(function()
		self:_updateZone()
		local zoneId = player:GetAttribute("Zone")
		if type(zoneId) == "string" then
			self:ShowZonePopup(zoneId)
		end
	end)
	player:GetAttributeChangedSignal("PvP"):Connect(function()
		self:_updatePvP()
	end)
	player:GetAttributeChangedSignal("PvPZone"):Connect(function()
		self:_updatePvP()
	end)
	player:GetAttributeChangedSignal("Title"):Connect(function()
		self:_updateLevel()
	end)
	self:_updateZone()

	-- State
	if state then
		local handlers = {
			Level = function()
				self:_updateLevel()
			end,
			XP = function()
				self:_updateLevel()
			end,
			Rebirths = function()
				self:_updateLevel()
			end,
			Currency = function()
				self:_updateCurrency()
			end,
			Shards = function()
				self:_updateCurrency()
			end,
			Cores = function()
				self:_updateCurrency()
			end,
			Abilities = function()
				self:_refreshHotbar()
			end,
			Hotbar = function()
				self:_refreshHotbar()
			end,
			Quests = function()
				self:_updateQuest()
			end,
			Skills = function()
				self:_updatePoints()
			end,
			SkillPoints = function()
				self:_updatePoints()
			end,
			Stats = function()
				self:_updatePoints()
			end,
			StatPoints = function()
				self:_updatePoints()
			end,
			ActiveBoss = function()
				self:_updateBoss()
			end,
			ActiveEvent = function()
				self:_updateEvent()
			end,
			Party = function()
				self:_updateParty()
				self:_pollParty()
			end,
		}
		state.Changed:Connect(function(key, value)
			local k = if key == "*" then value else key
			local fn = handlers[k]
			if fn then
				fn()
			end
		end)
		if state:IsReady() then
			for _, fn in pairs(handlers) do
				fn()
			end
		end
	end

	-- Throttled updaters: hotbar/transform 12 Hz, compass 30 Hz, event 2 Hz, party 4 Hz.
	local acc12, acc30, acc2, acc4 = 0, 0, 0, 0
	RunService.Heartbeat:Connect(function(dt)
		if not visible then
			return
		end
		acc12 += dt
		acc30 += dt
		acc2 += dt
		acc4 += dt
		if acc30 >= 1 / 30 then
			acc30 = 0
			self:_tickCompass()
		end
		if acc12 >= 1 / 12 then
			acc12 = 0
			self:_tickHotbar()
			self:_tickTransform()
		end
		if acc4 >= 0.25 then
			acc4 = 0
			self:_pollParty()
		end
		if acc2 >= 0.5 then
			acc2 = 0
			self:_updateEvent()
		end
	end)
end

return HudController
