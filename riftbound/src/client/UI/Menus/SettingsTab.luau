--[[
	Menus/SettingsTab — player settings (profile Settings, whitelist Balance.Settings):
	Music / Sfx (sliders 0..1), Shake, DamageNumbers, AutoSprint (toggles), Graphics
	(Auto / Low / Medium / High option buttons). Every change fires SettingsAction {[key] = value}
	(sliders debounce until the drag settles); the server echoes StateSync "Settings" which every
	controller reads. Also shows the controls reference for keyboard / gamepad / touch.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Theme = require(Config:WaitForChild("Theme"))
local Balance = require(Config:WaitForChild("Balance"))

local COLORS = Theme.Colors
local RULES = Balance.Settings

local Tab = {
	Id = "Settings",
	Title = "Settings",
	Glyph = "⚙",
	Order = 11,
	Keys = { "Settings" },
}

local CONTROLS = {
	{ "Attack / Heavy (hold)", "LMB", "R2", "ATTACK" },
	{ "Block", "RMB / F", "L2", "BLOCK" },
	{ "Dodge", "Q / Shift tap", "B", "DODGE" },
	{ "Weapon special", "R", "Y", "SPECIAL" },
	{ "Abilities", "1 - 4", "LB/RB + face", "ability buttons" },
	{ "Sprint", "Hold Shift", "L3", "RUN" },
	{ "Transform", "T", "DPad Up", "HUD ✦" },
	{ "Lock on", "Z / MMB", "R3", "LOCK" },
	{ "Menu", "Tab", "Select", "HUD ☰" },
	{ "Inventory / Skills / Quests / Map", "I / K / J / M", "DPad L / R / Down", "HUD buttons" },
}

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local left, right = C.Split(page, 0.56)
	right.BackgroundTransparency = 0.1
	local list = C.ScrollList({ Parent = left, Size = UDim2.fromScale(1, 1), Padding = 8 })

	local function send(key: string, value: any)
		if RULES[key] then
			ctx.Fire("SettingsAction", { [key] = value })
		end
	end

	local function settingRow(order: number, title: string, desc: string): Frame
		local row = C.Panel({ Parent = list, Size = UDim2.new(1, -4, 0, 74), Transparency = 0.15, Corner = Theme.Corner.Medium, LayoutOrder = order })
		C.Label({ Parent = row, Text = title, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body, Size = UDim2.new(0.45, 0, 0, 22), Position = UDim2.fromOffset(12, 12) })
		C.Label({ Parent = row, Text = desc, Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Wrap = true, Size = UDim2.new(0.45, 0, 0, 30), Position = UDim2.fromOffset(12, 36), YAlign = Enum.TextYAlignment.Top })
		return row
	end

	C.Section({ Parent = list, Text = "Audio", LayoutOrder = 1 })
	local musicRow = settingRow(2, "Music & ambience", "Zone ambience and boss music volume.")
	local music = C.Slider({ Parent = musicRow, Min = RULES.Music.Min or 0, Max = RULES.Music.Max or 1, Step = 0.05, Size = UDim2.new(0.55, -12, 0, 44), Position = UDim2.new(0.45, 0, 0.5, -22), Color = COLORS.Accent, OnChanged = function(v)
		send("Music", v)
	end })
	local sfxRow = settingRow(3, "Sound effects", "Combat, UI and world sound volume.")
	local sfx = C.Slider({ Parent = sfxRow, Min = RULES.Sfx.Min or 0, Max = RULES.Sfx.Max or 1, Step = 0.05, Size = UDim2.new(0.55, -12, 0, 44), Position = UDim2.new(0.45, 0, 0.5, -22), Color = COLORS.Cyan, OnChanged = function(v)
		send("Sfx", v)
	end })

	C.Section({ Parent = list, Text = "Gameplay", LayoutOrder = 10 })
	local toggles = {}
	local function toggleRow(order: number, key: string, title: string, desc: string)
		local row = settingRow(order, title, desc)
		toggles[key] = C.Toggle({ Parent = row, Position = UDim2.new(1, -12, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), OnChanged = function(on)
			send(key, on)
		end })
	end
	toggleRow(11, "Shake", "Camera shake", "Screen shake on hits, explosions and bosses.")
	toggleRow(12, "DamageNumbers", "Damage numbers", "Floating numbers for damage dealt and taken.")
	toggleRow(13, "AutoSprint", "Auto sprint", "Start sprinting automatically whenever you move.")

	C.Section({ Parent = list, Text = "Graphics", LayoutOrder = 20 })
	local gfxRow = settingRow(21, "Effects quality", "Low reduces particles and lighting effects for older devices.")
	local options = Instance.new("Frame")
	options.BackgroundTransparency = 1
	options.Size = UDim2.new(0.55, -12, 0, 44)
	options.Position = UDim2.new(0.45, 0, 0.5, -22)
	options.Parent = gfxRow
	C.ListLayout(options, { Dir = Enum.FillDirection.Horizontal, Padding = 6, HAlign = Enum.HorizontalAlignment.Right })
	local gfxButtons = {}
	local optionList = RULES.Graphics.Options or { "Auto", "Low", "Medium", "High" }
	for i, opt in ipairs(optionList) do
		local _, api = C.Button({
			Parent = options,
			Text = opt,
			TextSize = Theme.TextSize.Small,
			Size = UDim2.new(1 / #optionList, -6, 0, 44),
			Style = "Ghost",
			LayoutOrder = i,
			OnClick = function()
				send("Graphics", opt)
				for o, b in pairs(gfxButtons) do
					b:SetSelected(o == opt)
				end
			end,
		})
		gfxButtons[opt] = api
	end

	-- Controls reference
	local ref = C.ScrollList({ Parent = right, Size = UDim2.fromScale(1, 1), Padding = 4, Inset = { L = 12, R = 14, T = 12, B = 12 } })
	C.Section({ Parent = ref, Text = "Controls", LayoutOrder = 0 })
	local header = Instance.new("Frame")
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 20)
	header.LayoutOrder = 1
	header.Parent = ref
	for c, text in ipairs({ "Action", "PC", "Gamepad", "Touch" }) do
		C.Label({ Parent = header, Text = text, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Tiny, Color = COLORS.AccentLight, Size = UDim2.new(if c == 1 then 0.34 else 0.22, 0, 1, 0), Position = UDim2.fromScale(if c == 1 then 0 else 0.34 + (c - 2) * 0.22, 0) })
	end
	for i, spec in ipairs(CONTROLS) do
		local row = Instance.new("Frame")
		row.BackgroundColor3 = COLORS.PanelLight
		row.BackgroundTransparency = if i % 2 == 0 then 1 else 0.8
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 34)
		row.LayoutOrder = 1 + i
		row.Parent = ref
		C.Corner(row, Theme.Corner.Small)
		for c = 1, 4 do
			local l = C.Label({ Parent = row, Text = spec[c], Font = if c == 1 then Theme.Fonts.Body else Theme.Fonts.Number, TextSize = Theme.TextSize.Tiny, Color = if c == 1 then COLORS.Text else COLORS.TextDim, Wrap = true, Size = UDim2.new(if c == 1 then 0.34 else 0.22, -4, 1, 0), Position = UDim2.new(if c == 1 then 0 else 0.34 + (c - 2) * 0.22, 4, 0, 0) })
			l.TextTruncate = Enum.TextTruncate.AtEnd
		end
	end

	local function refresh()
		local settings = state and state:Get("Settings") or {}
		music:Set(tonumber(settings.Music) or 0.6, true)
		sfx:Set(tonumber(settings.Sfx) or 0.8, true)
		for key, t in pairs(toggles) do
			t:Set(settings[key] == true, true)
		end
		for opt, b in pairs(gfxButtons) do
			b:SetSelected(opt == (settings.Graphics or "Auto"))
		end
	end

	return { Refresh = refresh }
end

return Tab
