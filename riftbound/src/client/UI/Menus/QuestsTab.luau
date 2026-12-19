--[[
	Menus/QuestsTab — contracts: Active (progress, Track / Claim / Abandon), Available (Accept) and
	Completed. Opened by the `QuestBoard` ProximityPrompt ("Contracts") and the J key / HUD button.
	Fires QuestAction "Accept" / "Claim" / "Track" / "Abandon" with the quest id ("Track" with ""
	clears tracking). Main quests are accepted automatically by the server and cannot be abandoned.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Quests = require(Config:WaitForChild("Quests"))
local Zones = require(Config:WaitForChild("Zones"))
local Items = require(Config:WaitForChild("Items"))
local Abilities = require(Config:WaitForChild("Abilities"))

local COLORS = Theme.Colors
local CATEGORY_COLOR = { Main = COLORS.Warning, Side = COLORS.Cyan, Repeatable = COLORS.Success }
local VIEWS = { { "Active", "Active" }, { "Available", "Available" }, { "Completed", "Completed" } }

local Tab = {
	Id = "Quests",
	Title = "Quests",
	Glyph = "✎",
	Order = 5,
	Keys = { "Quests", "Level", "Discovered" },
}

local function rewardText(r): string
	if type(r) ~= "table" then
		return ""
	end
	local parts = {}
	if (r.XP or 0) > 0 then
		table.insert(parts, string.format('<font color="#%s">%s XP</font>', COLORS.XP:ToHex(), Util.FormatNumber(r.XP)))
	end
	if (r.Shards or 0) > 0 then
		table.insert(parts, string.format('<font color="#%s">◆ %s</font>', COLORS.Shards:ToHex(), Util.FormatNumber(r.Shards)))
	end
	if (r.Cores or 0) > 0 then
		table.insert(parts, string.format('<font color="#%s">⬢ %d</font>', COLORS.Cores:ToHex(), r.Cores))
	end
	for _, item in ipairs(r.Items or {}) do
		local def = Items.Get(item.Id)
		table.insert(parts, string.format('<font color="#%s">%s</font>', Theme.RarityColor(item.Rarity):ToHex(), def and def.Name or item.Id))
	end
	for id, n in pairs(r.Materials or {}) do
		local m = Items.GetMaterial(id)
		table.insert(parts, string.format("%d %s", n, m and m.Name or id))
	end
	if r.Ability then
		local a = Abilities.Get(r.Ability)
		table.insert(parts, string.format('<font color="#%s">Ability: %s</font>', COLORS.AccentLight:ToHex(), a and a.Name or r.Ability))
	end
	return table.concat(parts, "  ·  ")
end

-- The main quest whose Next is `id` (nil for the first one).
local function predecessor(id: string): string?
	for _, qid in ipairs(Quests.MainChain or {}) do
		local def = Quests.Get(qid)
		if def and def.Next == id then
			return qid
		end
	end
	return nil
end

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local view = "Active"

	local top = Instance.new("Frame")
	top.BackgroundTransparency = 1
	top.Size = UDim2.new(1, 0, 0, 46)
	top.Parent = page
	C.ListLayout(top, { Dir = Enum.FillDirection.Horizontal, Padding = 6, VAlign = Enum.VerticalAlignment.Center })
	local refresh: () -> () = function() end
	local viewButtons = {}
	for i, spec in ipairs(VIEWS) do
		local _, api = C.Button({
			Parent = top,
			Text = spec[2],
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(120, 44),
			Style = "Ghost",
			LayoutOrder = i,
			HoverSound = false,
			OnClick = function()
				view = spec[1]
				refresh()
			end,
		})
		viewButtons[spec[1]] = api
	end
	local countLabel = C.Label({ Parent = top, Font = Theme.Fonts.Number, TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Size = UDim2.fromOffset(220, 44), LayoutOrder = 10, XAlign = Enum.TextXAlignment.Right })

	local list = C.ScrollList({ Parent = page, Size = UDim2.new(1, 0, 1, -52), Position = UDim2.fromOffset(0, 52), Padding = 8 })

	local function card(def, order: number, info)
		local color = CATEGORY_COLOR[def.Category] or COLORS.Accent
		local tracked = info.Tracked
		local panel = C.Panel({ Parent = list, Name = def.Id, Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Transparency = 0.12, Glow = if tracked then COLORS.Warning else color, StrokeTransparency = if tracked then 0 else nil, LayoutOrder = order })
		C.Padding(panel, { L = 14, R = 14, T = 10, B = 10 })
		C.ListLayout(panel, { Padding = 6 })
		local titleRow = Instance.new("Frame")
		titleRow.BackgroundTransparency = 1
		titleRow.Size = UDim2.new(1, 0, 0, 24)
		titleRow.LayoutOrder = 1
		titleRow.Parent = panel
		C.Label({
			Parent = titleRow,
			RichText = true,
			Text = string.format('%s<b>%s</b>  <font color="#%s" size="12">%s%s</font>', if tracked then "✎ " else "", def.Name, color:ToHex(), string.upper(def.Category), if def.MinLevel and def.MinLevel > 1 then "  ·  LV " .. def.MinLevel else ""),
			Font = Theme.Fonts.Heading,
			TextSize = Theme.TextSize.Body,
			Size = UDim2.fromScale(1, 1),
		})
		local desc = def.Description or ""
		if def.Zone then
			local z = Zones.Get(def.Zone)
			if z then
				desc ..= string.format('  <font color="#%s">[%s]</font>', (z.Color or COLORS.Text):ToHex(), z.Name)
			end
		end
		C.Label({ Parent = panel, Text = desc, RichText = true, Wrap = true, Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
		if def.Hint and def.Hint ~= "" and info.Active then
			C.Label({ Parent = panel, Text = "Hint: " .. def.Hint, Wrap = true, Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextMuted, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3 })
		end
		if info.Active then
			local bar = C.Bar({ Parent = panel, Size = UDim2.new(1, 0, 0, 16), Color = if info.Complete then COLORS.Success else color, BackColor = COLORS.Background, LayoutOrder = 4, MaxTextSize = 12 })
			bar:Set(math.min(info.Progress, def.Amount), def.Amount, true)
			if info.Complete then
				bar:SetText("COMPLETE")
			end
		end
		C.Label({ Parent = panel, Text = "Rewards: " .. rewardText(def.Rewards), RichText = true, Wrap = true, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 5 })

		local buttons = Instance.new("Frame")
		buttons.BackgroundTransparency = 1
		buttons.Size = UDim2.new(1, 0, 0, 44)
		buttons.LayoutOrder = 6
		buttons.Parent = panel
		C.ListLayout(buttons, { Dir = Enum.FillDirection.Horizontal, Padding = 8, HAlign = Enum.HorizontalAlignment.Right })
		local function button(text: string, style: string, orderN: number, fn, enabled: boolean?, sound: string?)
			local _, api = C.Button({ Parent = buttons, Text = text, Style = style, TextSize = Theme.TextSize.Small, Size = UDim2.fromOffset(110, 44), LayoutOrder = orderN, OnClick = fn, ClickSound = sound })
			if enabled == false then
				api:SetEnabled(false)
			end
			return api
		end
		if info.Active then
			if info.Complete then
				button("Claim", "Success", 1, function()
					ctx.Fire("QuestAction", "Claim", def.Id)
				end, true, "QuestComplete")
			end
			button(if tracked then "Untrack" else "Track", "Secondary", 2, function()
				ctx.Fire("QuestAction", "Track", if tracked then "" else def.Id)
			end)
			if def.Category ~= "Main" then
				button("Abandon", "Danger", 3, function()
					C.Confirm({
						Title = "Abandon contract?",
						Text = string.format("<b>%s</b> progress will be lost.", def.Name),
						ConfirmText = "Abandon",
						Danger = true,
						OnConfirm = function()
							ctx.Fire("QuestAction", "Abandon", def.Id)
						end,
					})
				end)
			end
		elseif info.Available then
			button(if info.LevelOk then "Accept" else "Lv " .. (def.MinLevel or 1), "Primary", 1, function()
				ctx.Fire("QuestAction", "Accept", def.Id)
			end, info.LevelOk and info.Slots, "QuestAccept")
		end
	end

	refresh = function()
		local p = state and state:Get() or {}
		local q = p.Quests or {}
		local active = q.Active or {}
		local completed = q.Completed or {}
		local tracked = q.Tracked or ""
		local level = p.Level or 1
		for id, api in pairs(viewButtons) do
			api:SetSelected(id == view)
		end
		local sideActive = 0
		for id in pairs(active) do
			local def = Quests.Get(id)
			if def and def.Category ~= "Main" then
				sideActive += 1
			end
		end
		countLabel.Text = string.format("Contracts %d / %d", sideActive, Quests.MaxActive)
		local slots = sideActive < Quests.MaxActive

		C.ClearChildren(list)
		local entries = {}
		for id, def in pairs(Quests.Defs) do
			local isActive = active[id] ~= nil
			local info = {
				Active = isActive,
				Progress = active[id] or 0,
				Complete = isActive and (active[id] or 0) >= def.Amount,
				Tracked = tracked == id,
				LevelOk = level >= (def.MinLevel or 1),
				Slots = def.Category == "Main" or slots,
				Available = false,
			}
			local include = false
			if view == "Active" then
				include = isActive
			elseif view == "Completed" then
				include = completed[id] == true and not isActive
			else
				if not isActive then
					if def.Category == "Main" then
						local prev = predecessor(id)
						include = not completed[id] and (prev == nil or completed[prev] == true)
					elseif def.Repeatable or def.Category == "Repeatable" then
						include = true
					else
						include = not completed[id]
					end
					-- Hide contracts far above the player's level.
					if include and (def.MinLevel or 1) > level + 10 then
						include = false
					end
				end
				info.Available = include
			end
			if include then
				table.insert(entries, { Def = def, Info = info })
			end
		end
		local catOrder = { Main = 1, Side = 2, Repeatable = 3 }
		table.sort(entries, function(a, b)
			if a.Info.Tracked ~= b.Info.Tracked then
				return a.Info.Tracked
			end
			if a.Info.Complete ~= b.Info.Complete then
				return a.Info.Complete
			end
			local ca, cb = catOrder[a.Def.Category] or 9, catOrder[b.Def.Category] or 9
			if ca ~= cb then
				return ca < cb
			end
			if (a.Def.Order or 0) ~= (b.Def.Order or 0) then
				return (a.Def.Order or 0) < (b.Def.Order or 0)
			end
			if (a.Def.MinLevel or 1) ~= (b.Def.MinLevel or 1) then
				return (a.Def.MinLevel or 1) < (b.Def.MinLevel or 1)
			end
			return a.Def.Id < b.Def.Id
		end)
		for i, e in ipairs(entries) do
			card(e.Def, i, e.Info)
		end
		if #entries == 0 then
			C.Label({
				Parent = list,
				Text = if view == "Active" then "No active contracts. Check the Available tab or the quest board in Haven." elseif view == "Completed" then "No completed contracts yet." else "No contracts available right now. Level up to unlock more.",
				Wrap = true,
				Color = COLORS.TextMuted,
				Size = UDim2.new(1, 0, 0, 50),
			})
		end
	end

	return { Refresh = refresh }
end

return Tab
