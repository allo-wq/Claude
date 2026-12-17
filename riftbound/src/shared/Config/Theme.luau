--[[
	Config/Theme
	UI palette, fonts, sizes and tween presets for the dark-futuristic RIFTBOUND look. Data only.
	Rarity colours come from Config.Rarities (Theme.Rarity[id] = {Color, Glow}).
	See docs/CONFIG_REFERENCE.md for every field.
]]

local Rarities = require(script.Parent:WaitForChild("Rarities"))

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local Theme = {}

Theme.Colors = {
	Background = hex("#0B0B14"),
	BackgroundAlt = hex("#12121F"),
	Panel = hex("#151527"),
	PanelLight = hex("#1D1D33"),
	PanelHover = hex("#26264A"),
	PanelPressed = hex("#30305C"),
	Overlay = hex("#05050A"),
	Stroke = hex("#2E2E52"),
	StrokeGlow = hex("#8B5CF6"),
	Divider = hex("#23233D"),

	Accent = hex("#8B5CF6"),
	AccentDark = hex("#6D28D9"),
	AccentLight = hex("#C4B5FD"),
	Blue = hex("#3B82F6"),
	Cyan = hex("#22D3EE"),
	Pink = hex("#EC4899"),

	Text = hex("#F1F1FA"),
	TextDim = hex("#A5A5C8"),
	TextMuted = hex("#6B6B90"),
	TextDark = hex("#0B0B14"),

	Success = hex("#4ADE80"),
	Warning = hex("#FBBF24"),
	Danger = hex("#F43F5E"),
	Info = hex("#38BDF8"),

	Health = hex("#F43F5E"),
	HealthBack = hex("#3B0A16"),
	HealthLow = hex("#FF1744"),
	Shield = hex("#22D3EE"),
	Stamina = hex("#FBBF24"),
	StaminaBack = hex("#3A2A06"),
	Energy = hex("#8B5CF6"),
	EnergyBack = hex("#1E1240"),
	XP = hex("#22D3EE"),
	XPBack = hex("#0A2A33"),
	BossHealth = hex("#E11D48"),
	BossHealthBack = hex("#2A0612"),

	Shards = hex("#A78BFA"),
	Cores = hex("#FBBF24"),
	Locked = hex("#475569"),
	Cooldown = hex("#000000"),
	PvP = hex("#EF4444"),
	Party = hex("#4ADE80"),
}

-- Per Notify.Kind colours and glyphs.
Theme.NotifyKinds = {
	Info = { Color = Theme.Colors.Info, Icon = "i" },
	Success = { Color = Theme.Colors.Success, Icon = "✓" },
	Warning = { Color = Theme.Colors.Warning, Icon = "!" },
	Loot = { Color = Theme.Colors.Shards, Icon = "◆" },
	Level = { Color = Theme.Colors.Cyan, Icon = "▲" },
	Event = { Color = Theme.Colors.Accent, Icon = "✦" },
	Boss = { Color = Theme.Colors.Danger, Icon = "☠" },
	Quest = { Color = Theme.Colors.Warning, Icon = "✎" },
}

-- Per DamageNumber.Kind colours.
Theme.DamageKinds = {
	Physical = { Color = hex("#F1F1FA"), Stroke = hex("#0B0B14"), Size = 1 },
	Crit = { Color = hex("#FBBF24"), Stroke = hex("#7C2D12"), Size = 1.45 },
	Ability = { Color = hex("#C4B5FD"), Stroke = hex("#2E1065"), Size = 1.15 },
	Heal = { Color = hex("#4ADE80"), Stroke = hex("#052E16"), Size = 1 },
	Block = { Color = hex("#94A3B8"), Stroke = hex("#0F172A"), Size = 0.9 },
	Dodge = { Color = hex("#22D3EE"), Stroke = hex("#083344"), Size = 0.9 },
	Player = { Color = hex("#F43F5E"), Stroke = hex("#3B0A16"), Size = 1.05 },
}

Theme.Fonts = {
	Title = Enum.Font.GothamBlack,
	Heading = Enum.Font.GothamBold,
	Body = Enum.Font.GothamMedium,
	Light = Enum.Font.Gotham,
	Mono = Enum.Font.Code,
	Number = Enum.Font.GothamBold,
}

-- FontFace equivalents (Builder Sans) for code that prefers Font objects.
Theme.FontFaces = {
	Title = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy),
	Heading = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
	Body = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium),
	Light = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Regular),
}

Theme.TextSize = {
	Tiny = 12,
	Small = 14,
	Body = 16,
	Large = 20,
	Heading = 24,
	Title = 32,
	Huge = 48,
}

Theme.Corner = {
	Small = UDim.new(0, 6),
	Medium = UDim.new(0, 8),
	Large = UDim.new(0, 12),
	Pill = UDim.new(1, 0),
}

Theme.Stroke = {
	Thin = 1,
	Normal = 1.5,
	Thick = 2,
	Glow = 2.5,
	Transparency = 0.35,
	GlowTransparency = 0.15,
}

Theme.Padding = {
	Small = UDim.new(0, 4),
	Medium = UDim.new(0, 8),
	Large = UDim.new(0, 12),
	Huge = UDim.new(0, 20),
}

Theme.Transparency = {
	Panel = 0.08,
	PanelSoft = 0.25,
	Overlay = 0.45,
	Disabled = 0.55,
}

Theme.Sizes = {
	MinTouchTarget = 44, -- px
	HotbarSlot = 64,
	HotbarSlotMobile = 72,
	IconSmall = 24,
	Icon = 32,
	IconLarge = 48,
	InventoryCell = 72,
	MaxPanelWidth = 920,
	MaxPanelHeight = 640,
	MobileButton = 78,
	MobileButtonSmall = 58,
}

-- ZIndex / DisplayOrder layers for ScreenGuis.
Theme.Layers = {
	World = 1, -- billboards, damage numbers
	HUD = 5,
	Hotbar = 6,
	Panels = 10,
	Modal = 20,
	Notify = 30,
	Tooltip = 40,
	Loading = 100,
}

Theme.Tweens = {
	Instant = TweenInfo.new(0.08, Enum.EasingStyle.Linear),
	Fast = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Pop = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Bounce = TweenInfo.new(0.5, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
	PanelOpen = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	PanelClose = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	Bar = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	BarTrail = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Pulse = TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	Glow = TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	Spin = TweenInfo.new(4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
	DamageFloat = TweenInfo.new(0.9, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Notify = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
}

-- Seconds a Notify toast stays on screen when Duration is not given.
Theme.NotifyDuration = {
	Info = 3,
	Success = 3.5,
	Warning = 4,
	Loot = 3.5,
	Level = 5,
	Event = 6,
	Boss = 6,
	Quest = 4.5,
}

-- Rarity colour reference: Theme.Rarity[id] = {Color, Glow, Order}.
Theme.Rarity = {}
for id, def in pairs(Rarities.Defs) do
	Theme.Rarity[id] = { Color = def.Color, Glow = def.Glow, Order = def.Order }
end

function Theme.RarityColor(rarity: string?): Color3
	local def = Rarities.Get(rarity)
	return if def then def.Color else Theme.Colors.TextDim
end

function Theme.RarityGlow(rarity: string?): Color3
	local def = Rarities.Get(rarity)
	return if def then def.Glow else Theme.Colors.TextDim
end

return Theme
