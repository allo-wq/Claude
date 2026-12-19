--[[
	Menus/StatsTab — attribute points (Progression.Stats: Power / Vitality / Agility / Focus) and the
	final combat stats (ClientState:GetCombat(), server computed) plus lifetime counters.
	Fires SkillAction "SpendStat" {Stat, Amount} (+1 / +5 / +all buttons).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Progression = require(Config:WaitForChild("Progression"))

local COLORS = Theme.Colors

local Tab = {
	Id = "Stats",
	Title = "Stats",
	Glyph = "⚔",
	Order = 4,
	Keys = { "Stats", "StatPoints", "Combat", "Counters", "Level", "Rebirths", "Inventory", "Skills", "Transformations" },
}

local COMBAT_ORDER = {
	"MaxHealth", "Damage", "Defense", "CritChance", "CritMultiplier", "AttackSpeed", "MoveSpeed",
	"MaxStamina", "StaminaRegen", "MaxEnergy", "EnergyRegen", "AbilityPower", "CooldownReduction",
	"LifeSteal", "HealthRegen", "MeleeDamage", "RangedDamage", "HeavyDamage", "KnockbackResist",
	"Thorns", "DotResist", "VoidResist", "BlockReduction", "DodgeCostReduction", "LootLuck",
	"ShardBonus", "XPBonus",
}

local COUNTERS = {
	{ "Kills", "Enemies defeated" },
	{ "BossKills", "Bosses defeated" },
	{ "EventsSurvived", "Events survived" },
	{ "PvPKills", "PvP kills" },
	{ "ChestsOpened", "Chests opened" },
	{ "PlayTime", "Time played" },
}

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local left, right = C.Split(page, 0.5)

	local header = C.Label({ Parent = left, RichText = true, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body, Size = UDim2.new(1, 0, 0, 28) })
	local list = C.ScrollList({ Parent = left, Size = UDim2.new(1, 0, 1, -32), Position = UDim2.fromOffset(0, 32), Padding = 8 })

	local rows = {}
	for i, stat in ipairs(Progression.StatList) do
		local def = Progression.Stats[stat]
		local card = C.Panel({ Parent = list, Name = stat, Size = UDim2.new(1, -4, 0, 118), Transparency = 0.12, Glow = def.Color, LayoutOrder = i })
		C.Label({ Parent = card, Text = def.Icon or "", Font = Theme.Fonts.Title, Color = def.Color, Size = UDim2.fromOffset(40, 40), Position = UDim2.fromOffset(10, 8), Scaled = true, MaxTextSize = 30, XAlign = Enum.TextXAlignment.Center })
		C.Label({ Parent = card, Text = def.Name, Font = Theme.Fonts.Title, TextSize = Theme.TextSize.Large, Color = def.Color, Size = UDim2.new(1, -150, 0, 24), Position = UDim2.fromOffset(58, 8) })
		local value = C.Label({ Parent = card, Font = Theme.Fonts.Number, TextSize = Theme.TextSize.Heading, Size = UDim2.fromOffset(90, 28), Position = UDim2.new(1, -12, 0, 8), AnchorPoint = Vector2.new(1, 0), XAlign = Enum.TextXAlignment.Right })
		C.Label({ Parent = card, Text = def.Description or "", Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Wrap = true, Size = UDim2.new(1, -70, 0, 30), Position = UDim2.fromOffset(58, 34), YAlign = Enum.TextYAlignment.Top })
		local buttons = Instance.new("Frame")
		buttons.BackgroundTransparency = 1
		buttons.Size = UDim2.new(1, -20, 0, 44)
		buttons.Position = UDim2.new(0, 10, 1, -52)
		buttons.Parent = card
		C.ListLayout(buttons, { Dir = Enum.FillDirection.Horizontal, Padding = 8, HAlign = Enum.HorizontalAlignment.Right })
		local apis = {}
		for j, amount in ipairs({ 1, 5, 0 }) do
			local _, api = C.Button({
				Parent = buttons,
				Text = if amount == 0 then "MAX" else "+" .. amount,
				TextSize = Theme.TextSize.Body,
				Size = UDim2.fromOffset(if amount == 0 then 70 else 58, 44),
				Style = "Primary",
				LayoutOrder = j,
				OnClick = function()
					local points = state and state:Get("StatPoints") or 0
					local n = if amount == 0 then points else math.min(amount, points)
					if n > 0 then
						ctx.Fire("SkillAction", "SpendStat", { Stat = stat, Amount = n })
					end
				end,
			})
			apis[j] = api
		end
		rows[stat] = { Value = value, Buttons = apis }
	end

	local detail = C.ScrollList({ Parent = right, Size = UDim2.fromScale(1, 1), Padding = 4, Inset = { L = 12, R = 14, T = 12, B = 12 } })

	local function refresh()
		local p = state and state:Get() or {}
		local points = p.StatPoints or 0
		local stats = p.Stats or {}
		header.Text = string.format('Stat points: <font color="#%s"><b>%d</b></font>   <font color="#%s">(max %d per attribute)</font>', COLORS.Warning:ToHex(), points, COLORS.TextMuted:ToHex(), Progression.MaxStatPerAttribute)
		for stat, row in pairs(rows) do
			local v = stats[stat] or 0
			row.Value.Text = tostring(v)
			for _, api in ipairs(row.Buttons) do
				api:SetEnabled(points > 0 and v < Progression.MaxStatPerAttribute)
			end
		end

		C.ClearChildren(detail)
		local combat = state and state:GetCombat() or {}
		C.Section({ Parent = detail, Text = "Combat stats", LayoutOrder = 0 })
		for i, key in ipairs(COMBAT_ORDER) do
			local v = combat[key]
			if type(v) == "number" then
				local row = Instance.new("Frame")
				row.BackgroundTransparency = if i % 2 == 0 then 1 else 0.85
				row.BackgroundColor3 = COLORS.PanelLight
				row.BorderSizePixel = 0
				row.Size = UDim2.new(1, 0, 0, 24)
				row.LayoutOrder = i
				row.Parent = detail
				C.Corner(row, Theme.Corner.Small)
				C.Label({ Parent = row, Text = C.StatName(key), TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Size = UDim2.new(0.6, 0, 1, 0), Position = UDim2.fromOffset(8, 0) })
				C.Label({ Parent = row, Text = C.FormatStat(key, v), Font = Theme.Fonts.Number, TextSize = Theme.TextSize.Small, Size = UDim2.new(0.4, -8, 1, 0), Position = UDim2.fromScale(0.6, 0), XAlign = Enum.TextXAlignment.Right })
			end
		end
		C.Section({ Parent = detail, Text = "Records", LayoutOrder = 100 })
		local counters = p.Counters or {}
		for i, spec in ipairs(COUNTERS) do
			local v = counters[spec[1]] or 0
			local text = if spec[1] == "PlayTime" then Util.FormatDuration(v) else Util.FormatComma(v)
			C.Label({ Parent = detail, RichText = true, Text = string.format('%s  <font color="#%s"><b>%s</b></font>', spec[2], COLORS.Text:ToHex(), text), TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 100 + i })
		end
		C.Label({ Parent = detail, RichText = true, Text = string.format('Rebirths  <font color="#%s"><b>%d</b></font>', COLORS.Text:ToHex(), p.Rebirths or 0), TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 200 })
	end

	return { Refresh = refresh }
end

return Tab
