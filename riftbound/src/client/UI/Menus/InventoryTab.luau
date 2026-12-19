--[[
	Menus/InventoryTab — inventory grid, equipped slots, item details with stat comparison against
	the equipped item of the same slot, and the item actions.
	Fires InventoryAction "Equip" / "Unequip" / "Salvage" (confirm dialog) / "Lock" / "Upgrade" with
	the item uid. All numbers shown are previews from Formulas; the server decides.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Config:WaitForChild("Theme"))
local Items = require(Config:WaitForChild("Items"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Balance = require(Config:WaitForChild("Balance"))

local COLORS = Theme.Colors
local SLOTS = { "Weapon", "Armor", "Trinket" }
local FILTERS = { { "All", "All" }, { "Weapon", "Weapons" }, { "Armor", "Armor" }, { "Trinket", "Trinkets" } }

local Tab = {
	Id = "Inventory",
	Title = "Inventory",
	Glyph = "▣",
	Order = 1,
	Keys = { "Inventory", "Equipped", "Level", "Currency", "Shards", "Cores", "Materials" },
}

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local left, right = C.Split(page, 0.58)

	local filter = "All"
	local sortMode = "Power"
	local selected: string? = nil

	-- Equipped row
	local equipRow = Instance.new("Frame")
	equipRow.Name = "Equipped"
	equipRow.BackgroundTransparency = 1
	equipRow.Size = UDim2.new(1, 0, 0, 92)
	equipRow.Parent = left
	C.ListLayout(equipRow, { Dir = Enum.FillDirection.Horizontal, Padding = 10, VAlign = Enum.VerticalAlignment.Center })
	local equipCells = {}
	for i, slot in ipairs(SLOTS) do
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromOffset(76, 92)
		holder.LayoutOrder = i
		holder.Parent = equipRow
		local cell = C.ItemCell({ Parent = holder, SizePx = 72 })
		C.Label({ Parent = holder, Text = string.upper(slot), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 75), XAlign = Enum.TextXAlignment.Center })
		equipCells[slot] = cell
	end
	local capacity = C.Label({
		Parent = equipRow,
		Font = Theme.Fonts.Number,
		TextSize = Theme.TextSize.Small,
		Color = COLORS.TextDim,
		Size = UDim2.new(0, 120, 0, 40),
		XAlign = Enum.TextXAlignment.Right,
		LayoutOrder = 10,
	})

	-- Filters
	local filterRow = Instance.new("Frame")
	filterRow.Name = "Filters"
	filterRow.BackgroundTransparency = 1
	filterRow.Size = UDim2.new(1, 0, 0, 46)
	filterRow.Position = UDim2.fromOffset(0, 96)
	filterRow.Parent = left
	C.ListLayout(filterRow, { Dir = Enum.FillDirection.Horizontal, Padding = 6, VAlign = Enum.VerticalAlignment.Center })
	local filterButtons = {}
	local refresh: () -> () = function() end
	for i, spec in ipairs(FILTERS) do
		local _, api = C.Button({
			Parent = filterRow,
			Text = spec[2],
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(84, 44),
			Style = "Ghost",
			LayoutOrder = i,
			HoverSound = false,
			OnClick = function()
				filter = spec[1]
				refresh()
			end,
		})
		filterButtons[spec[1]] = api
	end
	local _, sortApi = C.Button({
		Parent = filterRow,
		Text = "Sort: Power",
		TextSize = Theme.TextSize.Small,
		Size = UDim2.fromOffset(120, 44),
		Style = "Secondary",
		LayoutOrder = 10,
		OnClick = function()
			sortMode = if sortMode == "Power" then "Rarity" elseif sortMode == "Rarity" then "Level" else "Power"
			refresh()
		end,
	})

	-- Grid
	local grid = C.Grid({ Parent = left, Size = UDim2.new(1, 0, 1, -146), Position = UDim2.fromOffset(0, 146), CellSize = Theme.Sizes.InventoryCell, Padding = 8 })
	local cellPool = {}
	local emptyLabel = C.Label({ Parent = grid, Text = "No items here yet. Defeat enemies and open chests to find gear.", Wrap = true, Color = COLORS.TextMuted, Size = UDim2.new(1, -20, 0, 60), LayoutOrder = 9999 })

	-- Detail
	local detail = C.ScrollList({ Parent = right, Size = UDim2.fromScale(1, 1), Padding = 8, Inset = { L = 12, R = 14, T = 12, B = 12 } })

	local function profile()
		return state and state:Get() or {}
	end

	local function equippedSlotOf(uid: string): string?
		local eq = profile().Equipped or {}
		for slot, u in pairs(eq) do
			if u == uid then
				return slot
			end
		end
		return nil
	end

	local function statPairs(def, entry): { { any } }
		local out = {}
		if not def or not entry then
			return out
		end
		local rarity, up = entry.Rarity, entry.Upgrade or 0
		if def.Slot == "Weapon" then
			table.insert(out, { "Damage", Formulas.WeaponDamage(def, rarity, up), "%d" })
			table.insert(out, { "Attack Speed", def.AttackSpeed, "%.2f/s" })
			table.insert(out, { "Range", def.Range, "%d" })
			table.insert(out, { "Crit Chance", def.CritChance * 100, "%.1f%%" })
			table.insert(out, { "Crit Damage", def.CritMultiplier, "x%.2f" })
		elseif def.Slot == "Armor" then
			local hp, defense = Formulas.ArmorStats(def, rarity, up)
			table.insert(out, { "Max Health", hp, "%d" })
			table.insert(out, { "Defense", defense, "%d" })
		end
		table.insert(out, { "Item Power", Formulas.ItemPower(def, rarity, up), "%d" })
		return out
	end

	local function addLine(text: string, color: Color3?, order: number, font: Enum.Font?, size: number?)
		return C.Label({
			Parent = detail,
			Text = text,
			RichText = true,
			Wrap = true,
			Font = font or Theme.Fonts.Body,
			TextSize = size or Theme.TextSize.Small,
			Color = color or COLORS.Text,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
		})
	end

	local function showMaterials(order: number)
		C.Section({ Parent = detail, Text = "Materials", LayoutOrder = order })
		local mats = profile().Materials or {}
		local any = false
		for i, id in ipairs(Items.MaterialList or {}) do
			local n = mats[id] or 0
			if n > 0 then
				any = true
				local m = Items.GetMaterial(id)
				local glyph, color = C.CurrencyInfo(id)
				addLine(string.format('<font color="#%s">%s</font>  %s  <b>%s</b>', color:ToHex(), glyph, if m then m.Name else id, Util.FormatComma(n)), COLORS.Text, order + i)
			end
		end
		if not any then
			addLine("No materials yet. Harvest resource nodes and defeat enemies.", COLORS.TextMuted, order + 1)
		end
	end

	local function confirmSalvage(uid: string, entry, def)
		local shards, mats = Formulas.SalvageValue(def, entry.Rarity, entry.Upgrade or 0)
		local matText = {}
		for id, n in pairs(mats or {}) do
			local m = Items.GetMaterial(id)
			table.insert(matText, string.format("%d %s", n, if m then m.Name else id))
		end
		C.Confirm({
			Title = "Salvage item?",
			Text = string.format('<font color="#%s"><b>%s</b></font> will be destroyed for <b>%s shards</b>%s.', Theme.RarityColor(entry.Rarity):ToHex(), def.Name, Util.FormatComma(shards), if #matText > 0 then " and " .. table.concat(matText, ", ") else ""),
			ConfirmText = "Salvage",
			Danger = true,
			OnConfirm = function()
				ctx.Fire("InventoryAction", "Salvage", uid)
				if selected == uid then
					selected = nil
				end
			end,
		})
	end

	local function renderDetail()
		C.ClearChildren(detail)
		local p = profile()
		local inv = p.Inventory or {}
		local entry = selected and inv[selected]
		if not entry then
			selected = nil
			addLine("Select an item to see its stats.", COLORS.TextDim, 1, Theme.Fonts.Heading, Theme.TextSize.Body)
			showMaterials(10)
			return
		end
		local uid = selected :: string
		local def = Items.Get(entry.Id)
		if not def then
			addLine("Unknown item " .. tostring(entry.Id), COLORS.Danger, 1)
			return
		end
		local rarity = Rarities.Get(entry.Rarity)
		local rColor = Theme.RarityColor(entry.Rarity)
		local up = entry.Upgrade or 0
		local slot = equippedSlotOf(uid)

		-- Header tile + name
		local head = Instance.new("Frame")
		head.BackgroundTransparency = 1
		head.Size = UDim2.new(1, 0, 0, 76)
		head.LayoutOrder = 1
		head.Parent = detail
		local tile = C.IconTile({ Parent = head, SizePx = 72, Rarity = entry.Rarity, Glyph = C.ItemGlyph(def), Interactive = false })
		tile:SetCorner(if up > 0 then "+" .. up else "")
		C.Label({ Parent = head, Text = def.Name, Font = Theme.Fonts.Title, TextSize = Theme.TextSize.Large, Color = rColor, Size = UDim2.new(1, -84, 0, 26), Position = UDim2.fromOffset(84, 4), Wrap = true })
		C.Label({
			Parent = head,
			Text = string.format("%s %s  ·  Requires Lv %d", if rarity then rarity.Name else entry.Rarity, def.Class or def.Slot, def.MinLevel or 1),
			TextSize = Theme.TextSize.Small,
			Color = COLORS.TextDim,
			Size = UDim2.new(1, -84, 0, 18),
			Position = UDim2.fromOffset(84, 32),
		})
		C.Label({
			Parent = head,
			Text = (if slot then "● EQUIPPED" else "") .. (if entry.Locked then "   🔒 LOCKED" else ""),
			Font = Theme.Fonts.Heading,
			TextSize = Theme.TextSize.Tiny,
			Color = COLORS.Success,
			Size = UDim2.new(1, -84, 0, 16),
			Position = UDim2.fromOffset(84, 52),
		})
		if def.Description then
			addLine(def.Description, COLORS.TextDim, 2, Theme.Fonts.Light)
		end

		-- Stats with comparison to the equipped item in the same slot
		local eqUid = (p.Equipped or {})[def.Slot]
		local eqEntry = if eqUid and eqUid ~= uid then inv[eqUid] else nil
		local eqDef = eqEntry and Items.Get(eqEntry.Id)
		C.Section({ Parent = detail, Text = if eqDef then "Stats  (vs equipped)" else "Stats", LayoutOrder = 3 })
		local mine = statPairs(def, entry)
		local theirs = {}
		for _, pair in ipairs(statPairs(eqDef, eqEntry)) do
			theirs[pair[1]] = pair[2]
		end
		for i, pair in ipairs(mine) do
			local name, value, fmt = pair[1], pair[2], pair[3]
			local text = string.format("%s  <b>" .. fmt .. "</b>", name, value)
			local other = theirs[name]
			if eqDef and type(other) == "number" then
				local diff = value - other
				if math.abs(diff) > 0.005 then
					local col = if diff > 0 then COLORS.Success else COLORS.Danger
					text ..= string.format('   <font color="#%s">(%s' .. fmt .. ")</font>", col:ToHex(), if diff > 0 then "+" else "-", math.abs(diff))
				end
			end
			addLine(text, COLORS.Text, 3 + i)
		end
		local bonuses = C.ModifierLines(Formulas.ItemBonuses(def, entry.Rarity, up))
		if #bonuses > 0 then
			C.Section({ Parent = detail, Text = "Bonuses", LayoutOrder = 20 })
			for i, line in ipairs(bonuses) do
				addLine(line, COLORS.Cyan, 20 + i)
			end
		end
		if def.Special then
			C.Section({ Parent = detail, Text = "Special: " .. def.Special.Name, LayoutOrder = 40 })
			addLine(def.Special.Description or "", COLORS.TextDim, 41, Theme.Fonts.Light)
		end
		if def.OnHit or def.Proc then
			local proc = def.OnHit or def.Proc
			addLine(string.format("On hit: %d%% chance — %s", math.floor((proc.Chance or 0) * 100 + 0.5), proc.Kind), COLORS.Warning, 42)
		end

		-- Upgrade cost
		local cost = Formulas.UpgradeCost(def, entry.Rarity, up)
		local maxUp = math.min(Formulas.MaxUpgrade(entry.Rarity), Balance.Inventory.MaxUpgrade)
		C.Section({ Parent = detail, Text = string.format("Upgrade  +%d / +%d", up, maxUp), LayoutOrder = 50 })
		local affordable = false
		if cost then
			local _, ok = C.CostRow({ Parent = detail, Price = { Shards = cost.Shards, Cores = 0, Materials = cost.Materials }, Have = { Shards = p.Shards or 0, Cores = p.Cores or 0, Materials = p.Materials or {} }, LayoutOrder = 51 })
			affordable = ok
		else
			addLine("Fully upgraded.", COLORS.Success, 51)
		end

		-- Actions
		local actions = Instance.new("Frame")
		actions.Name = "Actions"
		actions.BackgroundTransparency = 1
		actions.Size = UDim2.new(1, 0, 0, 0)
		actions.AutomaticSize = Enum.AutomaticSize.Y
		actions.LayoutOrder = 60
		actions.Parent = detail
		local grid2 = Instance.new("UIGridLayout")
		grid2.CellSize = UDim2.new(0.5, -4, 0, 46)
		grid2.CellPadding = UDim2.fromOffset(8, 8)
		grid2.SortOrder = Enum.SortOrder.LayoutOrder
		grid2.Parent = actions

		local tooLow = (p.Level or 1) < (def.MinLevel or 1)
		local _, equipApi = C.Button({
			Parent = actions,
			Text = if slot then "Unequip" else (if tooLow then "Lv " .. def.MinLevel else "Equip"),
			Style = if slot then "Secondary" else "Primary",
			LayoutOrder = 1,
			ClickSound = "Equip",
			OnClick = function()
				ctx.Fire("InventoryAction", if slot then "Unequip" else "Equip", uid)
			end,
		})
		equipApi:SetEnabled(slot ~= nil or not tooLow)
		local _, upApi = C.Button({
			Parent = actions,
			Text = "Upgrade",
			Style = "Success",
			LayoutOrder = 2,
			OnClick = function()
				ctx.Fire("InventoryAction", "Upgrade", uid)
			end,
		})
		upApi:SetEnabled(cost ~= nil and affordable)
		C.Button({
			Parent = actions,
			Text = if entry.Locked then "Unlock" else "Lock",
			Style = "Ghost",
			LayoutOrder = 3,
			Tooltip = "Locked items cannot be salvaged or traded",
			OnClick = function()
				ctx.Fire("InventoryAction", "Lock", uid)
			end,
		})
		local shards = Formulas.SalvageValue(def, entry.Rarity, up)
		local _, salvageApi = C.Button({
			Parent = actions,
			Text = string.format("Salvage (%s)", Util.FormatNumber(shards)),
			Style = "Danger",
			LayoutOrder = 4,
			OnClick = function()
				confirmSalvage(uid, entry, def)
			end,
		})
		salvageApi:SetEnabled(not entry.Locked and slot == nil)
		if entry.Locked or slot then
			addLine(if entry.Locked then "Unlock this item to salvage it." else "Unequip this item to salvage it.", COLORS.TextMuted, 61, Theme.Fonts.Light, Theme.TextSize.Tiny)
		end
	end

	local function sortedUids(): { string }
		local p = profile()
		local inv = p.Inventory or {}
		local list = {}
		for uid, entry in pairs(inv) do
			local def = Items.Get(entry.Id)
			if def and (filter == "All" or def.Slot == filter) then
				table.insert(list, uid)
			end
		end
		local power = {}
		for _, uid in ipairs(list) do
			local e = inv[uid]
			power[uid] = Formulas.ItemPower(Items.Get(e.Id), e.Rarity, e.Upgrade or 0)
		end
		table.sort(list, function(a, b)
			local ea, eb = inv[a], inv[b]
			if sortMode == "Rarity" then
				local ra, rb = Rarities.Index(ea.Rarity), Rarities.Index(eb.Rarity)
				if ra ~= rb then
					return ra > rb
				end
			elseif sortMode == "Level" then
				local la, lb = (Items.Get(ea.Id) or {}).MinLevel or 0, (Items.Get(eb.Id) or {}).MinLevel or 0
				if la ~= lb then
					return la > lb
				end
			end
			if power[a] ~= power[b] then
				return power[a] > power[b]
			end
			return a < b
		end)
		return list
	end

	refresh = function()
		local p = profile()
		local inv = p.Inventory or {}
		local eq = p.Equipped or {}
		for _, slot in ipairs(SLOTS) do
			local cell = equipCells[slot]
			local uid = eq[slot]
			local entry = uid and inv[uid]
			cell:SetEntry(entry, true)
			if not entry then
				cell:SetGlyph(if slot == "Weapon" then "⚔" elseif slot == "Armor" then "⛨" else "✧", COLORS.TextMuted)
				cell:SetCaption("Empty")
			end
			cell.OnClick = function()
				if entry then
					selected = uid
					refresh()
				end
			end
			cell:SetSelected(entry ~= nil and selected == uid)
		end
		for id, api in pairs(filterButtons) do
			api:SetSelected(id == filter)
		end
		sortApi:SetText("Sort: " .. sortMode)

		local list = sortedUids()
		capacity.Text = string.format("%d / %d", Util.Count(inv), Balance.Inventory.Size)
		capacity.TextColor3 = if Util.Count(inv) >= Balance.Inventory.Size then COLORS.Danger else COLORS.TextDim
		for i, uid in ipairs(list) do
			local cell = cellPool[i]
			if not cell then
				cell = C.ItemCell({ Parent = grid, LayoutOrder = i })
				cellPool[i] = cell
			end
			cell.Button.Visible = true
			cell.Button.LayoutOrder = i
			local isEq = false
			for _, u in pairs(eq) do
				if u == uid then
					isEq = true
				end
			end
			cell:SetEntry(inv[uid], isEq)
			cell:SetSelected(uid == selected)
			cell.OnClick = function()
				selected = uid
				refresh()
			end
		end
		for i = #list + 1, #cellPool do
			cellPool[i].Button.Visible = false
		end
		emptyLabel.Visible = #list == 0
		renderDetail()
	end

	return {
		Refresh = refresh,
	}
end

return Tab
