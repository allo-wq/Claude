--[[
	Menus/AbilitiesTab — the six rift abilities: unlock / rank-up costs and hotbar assignment.
	Fires SkillAction "UpgradeAbility" {Id} (unlocks rank 1 when not unlocked, else upgrades) and
	SkillAction "SetHotbar" {Slot = 1..4, Id} (Id "" clears the slot; the server swaps duplicates).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Config:WaitForChild("Theme"))
local Abilities = require(Config:WaitForChild("Abilities"))

local COLORS = Theme.Colors

local Tab = {
	Id = "Abilities",
	Title = "Abilities",
	Glyph = "»",
	Order = 3,
	Keys = { "Abilities", "Hotbar", "Level", "Currency", "Shards", "Cores", "Materials", "Stats" },
}

-- Rank values worth showing per ability (CONFIG_REFERENCE Abilities rank keys).
local SHOW_KEYS = {
	void_dash = { "Distance", "Damage", "IFrames", "Charges" },
	energy_shield = { "ShieldFlat", "ShieldPercent", "Duration", "Reflect" },
	rift_explosion = { "Damage", "Radius", "BurnDps", "Aftershocks" },
	gravity_control = { "Radius", "Duration", "SlamDamage", "Slow" },
	shadow_clone = { "Clones", "Duration", "DamagePercent", "ExplodeDamage" },
	time_freeze = { "Radius", "Duration", "DamageAmp", "ShatterPercent" },
}

local function fmtValue(key: string, v: any): string
	if type(v) ~= "number" then
		return tostring(v)
	end
	if string.find(key, "Percent") or key == "Reflect" or key == "Slow" or key == "DamageAmp" then
		return Util.FormatPercent(v, 0)
	elseif key == "Duration" or key == "IFrames" then
		return string.format("%.1fs", v)
	end
	return Util.FormatNumber(v)
end

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State

	-- Hotbar preview strip
	local strip = C.Panel({ Parent = page, Size = UDim2.new(1, 0, 0, 74), Color = COLORS.BackgroundAlt, Transparency = 0.1 })
	C.Label({ Parent = strip, Text = "HOTBAR", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Color = COLORS.AccentLight, Size = UDim2.new(0, 90, 1, 0), Position = UDim2.fromOffset(14, 0) })
	local slotRow = Instance.new("Frame")
	slotRow.BackgroundTransparency = 1
	slotRow.Size = UDim2.new(1, -120, 1, 0)
	slotRow.Position = UDim2.fromOffset(110, 0)
	slotRow.Parent = strip
	C.ListLayout(slotRow, { Dir = Enum.FillDirection.Horizontal, Padding = 10, VAlign = Enum.VerticalAlignment.Center })
	local slotButtons = {}
	for i = 1, 4 do
		local _, api = C.IconButton({
			Parent = slotRow,
			Glyph = "",
			Caption = "SLOT " .. i,
			SizePx = 58,
			Round = false,
			LayoutOrder = i,
			Tooltip = "Click to clear this slot",
			OnClick = function()
				local hotbar = state and state:Get("Hotbar") or {}
				if hotbar[i] and hotbar[i] ~= "" then
					ctx.Fire("SkillAction", "SetHotbar", { Slot = i, Id = "" })
				end
			end,
		})
		slotButtons[i] = api
	end

	local list = C.ScrollList({ Parent = page, Size = UDim2.new(1, 0, 1, -82), Position = UDim2.fromOffset(0, 82), Padding = 8 })
	local cards = {}
	for order, id in ipairs(Abilities.List) do
		local def = Abilities.Get(id)
		if def then
			local card = C.Panel({ Parent = list, Name = id, Size = UDim2.new(1, -4, 0, 172), Transparency = 0.12, Glow = def.Color, LayoutOrder = order })
			local icon = C.IconTile({ Parent = card, SizePx = 72, Position = UDim2.fromOffset(12, 12), Color = def.Color, Glyph = def.Icon or "?", Interactive = false })
			local name = C.Label({ Parent = card, Font = Theme.Fonts.Title, TextSize = Theme.TextSize.Large, Color = def.Color, Size = UDim2.new(0.5, -100, 0, 24), Position = UDim2.fromOffset(96, 10) })
			local meta = C.Label({ Parent = card, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Size = UDim2.new(0.5, -100, 0, 16), Position = UDim2.fromOffset(96, 36) })
			local desc = C.Label({ Parent = card, Text = def.Description or "", Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Wrap = true, Size = UDim2.new(0.5, -100, 0, 54), Position = UDim2.fromOffset(96, 54), YAlign = Enum.TextYAlignment.Top })
			desc.TextTruncate = Enum.TextTruncate.AtEnd
			local stats = C.Label({ Parent = card, RichText = true, TextSize = Theme.TextSize.Tiny, Color = COLORS.Text, Wrap = true, Size = UDim2.new(0.5, -110, 0, 40), Position = UDim2.new(0, 96, 1, -44), YAlign = Enum.TextYAlignment.Top })
			local pips = Instance.new("Frame")
			pips.BackgroundTransparency = 1
			pips.Size = UDim2.fromOffset(72, 8)
			pips.Position = UDim2.fromOffset(12, 92)
			pips.Parent = card
			C.ListLayout(pips, { Dir = Enum.FillDirection.Horizontal, Padding = 3, HAlign = Enum.HorizontalAlignment.Center })
			local pipFrames = {}
			for p = 1, def.MaxRank or 5 do
				local pip = Instance.new("Frame")
				pip.BorderSizePixel = 0
				pip.Size = UDim2.fromOffset(11, 7)
				pip.LayoutOrder = p
				pip.Parent = pips
				C.Corner(pip, Theme.Corner.Pill)
				pipFrames[p] = pip
			end

			-- Right column: cost + actions
			local rightCol = Instance.new("Frame")
			rightCol.BackgroundTransparency = 1
			rightCol.Size = UDim2.new(0.5, -12, 1, -20)
			rightCol.Position = UDim2.new(0.5, 0, 0, 10)
			rightCol.Parent = card
			local costTitle = C.Label({ Parent = rightCol, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Tiny, Color = COLORS.AccentLight, Size = UDim2.new(1, 0, 0, 16) })
			local costHolder = Instance.new("Frame")
			costHolder.BackgroundTransparency = 1
			costHolder.Size = UDim2.new(1, 0, 0, 28)
			costHolder.Position = UDim2.fromOffset(0, 18)
			costHolder.Parent = rightCol
			local _, upApi = C.Button({
				Parent = rightCol,
				Text = "Upgrade",
				Style = "Primary",
				Size = UDim2.new(0.5, -4, 0, 44),
				Position = UDim2.fromOffset(0, 50),
				ClickSound = "Upgrade",
				OnClick = function()
					ctx.Fire("SkillAction", "UpgradeAbility", { Id = id })
				end,
			})
			local assignRow = Instance.new("Frame")
			assignRow.BackgroundTransparency = 1
			assignRow.Size = UDim2.new(1, 0, 0, 44)
			assignRow.Position = UDim2.new(0, 0, 1, -44)
			assignRow.Parent = rightCol
			C.ListLayout(assignRow, { Dir = Enum.FillDirection.Horizontal, Padding = 6, VAlign = Enum.VerticalAlignment.Center })
			C.Label({ Parent = assignRow, Text = "Assign", Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Size = UDim2.fromOffset(46, 44), LayoutOrder = 0 })
			local assignButtons = {}
			for s = 1, 4 do
				local _, api = C.Button({
					Parent = assignRow,
					Text = tostring(s),
					TextSize = Theme.TextSize.Body,
					Size = UDim2.fromOffset(44, 44),
					Style = "Ghost",
					LayoutOrder = s,
					HoverSound = false,
					OnClick = function()
						ctx.Fire("SkillAction", "SetHotbar", { Slot = s, Id = id })
					end,
				})
				assignButtons[s] = api
			end
			cards[id] = {
				Def = def,
				Icon = icon,
				Name = name,
				Meta = meta,
				Stats = stats,
				Pips = pipFrames,
				CostTitle = costTitle,
				CostHolder = costHolder,
				Upgrade = upApi,
				Assign = assignButtons,
				AssignRow = assignRow,
			}
		end
	end

	local function refresh()
		local p = state and state:Get() or {}
		local owned = p.Abilities or {}
		local hotbar = p.Hotbar or {}
		local level = p.Level or 1
		local combat = state and state:GetCombat() or {}
		local have = { Shards = p.Shards or 0, Cores = p.Cores or 0, Materials = p.Materials or {} }

		for i, api in ipairs(slotButtons) do
			local def = Abilities.Get(hotbar[i])
			if def then
				api:SetGlyph(def.Icon or "?", def.Color)
				api.Stroke.Color = def.Color
			else
				api:SetGlyph("+", COLORS.TextMuted)
				api.Stroke.Color = COLORS.Stroke
			end
		end

		for id, card in pairs(cards) do
			local def = card.Def
			local entry = owned[id]
			local unlocked = type(entry) == "table" and entry.Unlocked == true
			local rank = if unlocked then (entry.Rank or 1) else 0
			local maxRank = def.MaxRank or 5
			card.Name.Text = def.Name .. (if unlocked then "  ·  Rank " .. rank else "  ·  Locked")
			local showRank = math.max(rank, 1)
			card.Meta.Text = string.format("%s  ·  %d energy  ·  %ss cooldown  ·  Unlock Lv %d", def.Targeting, Formulas.AbilityEnergyCost(id, showRank), Util.FormatCooldown(Formulas.AbilityCooldown(id, showRank, combat.CooldownReduction or 0)), def.UnlockLevel or 1)
			for pIdx, pip in ipairs(card.Pips) do
				pip.BackgroundColor3 = if pIdx <= rank then def.Color else COLORS.Stroke
			end
			card.Icon:SetDim(not unlocked)

			local parts = {}
			for _, key in ipairs(SHOW_KEYS[id] or {}) do
				local cur = Abilities.RankValue(id, showRank, key)
				if cur ~= nil then
					local text = string.format("%s <b>%s</b>", key, fmtValue(key, cur))
					if rank < maxRank then
						local nextV = Abilities.RankValue(id, showRank + (if unlocked then 1 else 0), key)
						if nextV ~= nil and nextV ~= cur and unlocked then
							text ..= string.format(' <font color="#%s">→ %s</font>', COLORS.Success:ToHex(), fmtValue(key, nextV))
						end
					end
					table.insert(parts, text)
				end
			end
			card.Stats.Text = table.concat(parts, "   ")

			C.ClearChildren(card.CostHolder)
			if rank >= maxRank then
				card.CostTitle.Text = "MAX RANK"
				card.Upgrade:SetText("Maxed")
				card.Upgrade:SetEnabled(false)
			else
				local cost = Formulas.AbilityUpgradeCost(id, rank + 1)
				if cost then
					local needLevel = cost.Level or 1
					card.CostTitle.Text = string.format("%s TO RANK %d  ·  LV %d", if unlocked then "UPGRADE" else "UNLOCK", rank + 1, needLevel)
					card.CostTitle.TextColor3 = if level >= needLevel then COLORS.AccentLight else COLORS.Danger
					local _, affordable = C.CostRow({ Parent = card.CostHolder, Price = cost, Have = have })
					card.Upgrade:SetText(if unlocked then "Upgrade" else "Unlock")
					card.Upgrade:SetEnabled(affordable and level >= needLevel)
				else
					card.CostTitle.Text = ""
					card.Upgrade:SetEnabled(false)
				end
			end

			card.AssignRow.Visible = unlocked
			for s, api in ipairs(card.Assign) do
				api:SetSelected(hotbar[s] == id)
			end
		end
	end

	return { Refresh = refresh }
end

return Tab
