--[[
	Menus/ShopTab — the Rift Exchange (Config.Shop). Category strip (Shop.Categories; Featured shows
	offers flagged Featured), offer cards with price chips coloured by affordability, level gate,
	purchase limit and crate odds tooltip. Buying asks for confirmation and fires
	ShopAction "Buy" offerId. Opened by the `ShopTerminal` ProximityPrompt ("Open Shop").
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Shop = require(Config:WaitForChild("Shop"))
local Items = require(Config:WaitForChild("Items"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Rarities = require(Config:WaitForChild("Rarities"))

local COLORS = Theme.Colors

local Tab = {
	Id = "Shop",
	Title = "Shop",
	Glyph = "◈",
	Order = 6,
	Keys = { "Currency", "Shards", "Cores", "Materials", "Level", "Abilities" },
}

local function givesText(gives): string
	if type(gives) ~= "table" then
		return ""
	end
	local parts = {}
	for _, item in ipairs(gives.Items or {}) do
		local def = Items.Get(item.Id)
		table.insert(parts, string.format('<font color="#%s">%s</font>', Theme.RarityColor(item.Rarity):ToHex(), def and def.Name or item.Id))
	end
	if gives.Crate then
		table.insert(parts, "1 random item from the crate pool")
	end
	for id, n in pairs(gives.Materials or {}) do
		local m = Items.GetMaterial(id)
		table.insert(parts, string.format("%s %s", Util.FormatNumber(n), m and m.Name or id))
	end
	if (gives.Shards or 0) > 0 then
		table.insert(parts, string.format('<font color="#%s">◆ %s</font>', COLORS.Shards:ToHex(), Util.FormatNumber(gives.Shards)))
	end
	if (gives.Cores or 0) > 0 then
		table.insert(parts, string.format('<font color="#%s">⬢ %d</font>', COLORS.Cores:ToHex(), gives.Cores))
	end
	if gives.Ability then
		local a = Abilities.Get(gives.Ability)
		table.insert(parts, "Ability unlock: " .. (a and a.Name or gives.Ability))
	end
	return table.concat(parts, ", ")
end

local function crateOdds(crate): string
	if type(crate) ~= "table" or type(crate.RarityWeights) ~= "table" then
		return ""
	end
	local total = 0
	for _, w in pairs(crate.RarityWeights) do
		total += w
	end
	local lines = { "<b>Rarity odds</b>" }
	for _, r in ipairs(Rarities.List) do
		local w = crate.RarityWeights[r]
		if w and total > 0 then
			table.insert(lines, string.format('<font color="#%s">%s</font>  %s', Theme.RarityColor(r):ToHex(), r, Util.FormatPercent(w / total)))
		end
	end
	local names = {}
	for _, e in ipairs(crate.Pool or {}) do
		local def = Items.Get(e.Id)
		table.insert(names, def and def.Name or e.Id)
	end
	table.insert(lines, "\n<b>Pool</b>: " .. table.concat(names, ", "))
	return table.concat(lines, "\n")
end

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local category = Shop.Categories[1] or "Featured"

	local cats = Instance.new("Frame")
	cats.BackgroundTransparency = 1
	cats.Size = UDim2.new(1, 0, 0, 46)
	cats.Parent = page
	local catStrip = C.ScrollList({ Parent = cats, Size = UDim2.fromScale(1, 1), Horizontal = true, Direction = Enum.ScrollingDirection.X, Padding = 6, Inset = { L = 0, R = 0, T = 1, B = 1 } })
	catStrip.ScrollBarThickness = 2
	local refresh: () -> () = function() end
	local catButtons = {}
	for i, cat in ipairs(Shop.Categories) do
		local _, api = C.Button({
			Parent = catStrip,
			Text = cat,
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(112, 44),
			Style = "Ghost",
			LayoutOrder = i,
			HoverSound = false,
			OnClick = function()
				category = cat
				refresh()
			end,
		})
		catButtons[cat] = api
	end

	local grid = Instance.new("ScrollingFrame")
	grid.Name = "Offers"
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Size = UDim2.new(1, 0, 1, -52)
	grid.Position = UDim2.fromOffset(0, 52)
	grid.ScrollBarThickness = 6
	grid.ScrollBarImageColor3 = COLORS.Accent
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.ScrollingDirection = Enum.ScrollingDirection.Y
	grid.SelectionGroup = true
	grid.Parent = page
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.5, -8, 0, 200)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	C.Padding(grid, { L = 2, R = 10, T = 2, B = 2 })
	local function relayout()
		local w = grid.AbsoluteSize.X
		local cols = if w > 900 then 3 elseif w > 520 then 2 else 1
		layout.CellSize = UDim2.new(1 / cols, -8, 0, 200)
	end
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	relayout()

	local function confirmBuy(offer)
		C.Confirm({
			Title = "Confirm purchase",
			Text = string.format("Buy <b>%s</b>?\n%s", offer.Name, givesText(offer.Gives)),
			ConfirmText = "Buy",
			OnConfirm = function()
				ctx.Fire("ShopAction", "Buy", offer.Id)
			end,
		})
	end

	refresh = function()
		local p = state and state:Get() or {}
		local level = p.Level or 1
		local have = { Shards = p.Shards or 0, Cores = p.Cores or 0, Materials = p.Materials or {} }
		for cat, api in pairs(catButtons) do
			api:SetSelected(cat == category)
		end
		C.ClearChildren(grid)
		local order = 0
		for _, id in ipairs(Shop.List) do
			local offer = Shop.Get(id)
			if offer and (offer.Category == category or (category == "Featured" and offer.Featured)) then
				order += 1
				local color = offer.Color or COLORS.Accent
				local card = C.Panel({ Parent = grid, Name = id, Transparency = 0.1, Color = color:Lerp(COLORS.Panel, 0.86), Glow = color, LayoutOrder = order })
				local tile = C.IconTile({ Parent = card, SizePx = 64, Position = UDim2.fromOffset(12, 12), Color = color, Glyph = offer.Icon or "◆", Interactive = false })
				tile:SetGlyph(offer.Icon or "◆", color)
				C.Label({ Parent = card, Text = offer.Name, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body, Wrap = true, Size = UDim2.new(1, -96, 0, 40), Position = UDim2.fromOffset(86, 10), YAlign = Enum.TextYAlignment.Top })
				local metaParts = {}
				if (offer.MinLevel or 1) > 1 then
					table.insert(metaParts, "Lv " .. offer.MinLevel)
				end
				if offer.Limit then
					table.insert(metaParts, string.format("Limit %d%s", offer.Limit.Amount, if offer.Limit.Period then " / " .. Util.FormatDuration(offer.Limit.Period) else ""))
				end
				C.Label({ Parent = card, Text = table.concat(metaParts, "  ·  "), TextSize = Theme.TextSize.Tiny, Color = if level >= (offer.MinLevel or 1) then COLORS.TextDim else COLORS.Danger, Size = UDim2.new(1, -96, 0, 16), Position = UDim2.fromOffset(86, 52) })
				local desc = C.Label({ Parent = card, Text = offer.Description or "", Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Wrap = true, Size = UDim2.new(1, -24, 0, 46), Position = UDim2.fromOffset(12, 82), YAlign = Enum.TextYAlignment.Top })
				desc.TextTruncate = Enum.TextTruncate.AtEnd
				local _, affordable = C.CostRow({ Parent = card, Price = offer.Price, Have = have, Size = UDim2.new(1, -24, 0, 26), Position = UDim2.new(0, 12, 1, -84) })
				local levelOk = level >= (offer.MinLevel or 1)
				local owned = false
				if offer.Gives and offer.Gives.Ability then
					local entry = (p.Abilities or {})[offer.Gives.Ability]
					owned = type(entry) == "table" and entry.Unlocked == true
				end
				local _, buy = C.Button({
					Parent = card,
					Text = if owned then "Owned" elseif not levelOk then "Lv " .. (offer.MinLevel or 1) else "Buy",
					Style = "Primary",
					Size = UDim2.new(1, -24, 0, 44),
					Position = UDim2.new(0, 12, 1, -54),
					ClickSound = "UIClick",
					Tooltip = if offer.Gives and offer.Gives.Crate then crateOdds(offer.Gives.Crate) else givesText(offer.Gives),
					OnClick = function()
						confirmBuy(offer)
					end,
				})
				buy:SetEnabled(affordable and levelOk and not owned)
			end
		end
		if order == 0 then
			C.Label({ Parent = grid, Text = "Nothing in this category yet.", Color = COLORS.TextMuted, Size = UDim2.new(1, 0, 0, 40) })
		end
	end

	return { Refresh = refresh }
end

return Tab
