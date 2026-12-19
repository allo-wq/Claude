--[[
	Menus/SocialTab — Party + Trade + PvP.

	Party (ClientState.Party = PartyState {Members, Leader, Invites}):
	  members with Kick (leader only), Leave, incoming invites (Accept / Decline), nearby players with
	  Invite. Fires PartyAction "Invite" / "Accept" / "Decline" / "Leave" / "Kick" with the target Player.
	PvP: toggle fires PvPToggle(bool) (Player attribute "PvP" mirrors the server state).
	Trade (ClientState.Trade = TradeState, nil when Idle), full two-sided flow per Stage:
	  Idle     -> nearby players have a Trade button: TradeAction "Request" Player (pending requests
	              are shown locally until Balance.Economy.TradeRequestTimeout; "Cancel" withdraws).
	  Request  -> incoming request: "Accept" Player / "Decline" Player.
	  Open     -> both offers; "AddItem" uid / "RemoveItem" uid (own unequipped, unlocked items, up to
	              TradeMaxItems), "SetShards" n, "Ready" true/false, "Cancel".
	  Confirm  -> both ready: "Confirm" unlocks at ConfirmAt (server time, TradeConfirmDelay), shows
	              both confirmations; any offer change returns the trade to Open (server side).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))
local Items = require(Config:WaitForChild("Items"))
local Balance = require(Config:WaitForChild("Balance"))

local player = Players.LocalPlayer
local COLORS = Theme.Colors
local Econ = Balance.Economy

local Tab = {
	Id = "Social",
	Title = "Social",
	Glyph = "♛",
	Order = 7,
	Keys = { "Party", "Trade", "Inventory", "Currency", "Shards", "Level" },
}

local function rootPos(p: Player): Vector3?
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local left, right = C.Split(page, 0.44)
	right.BackgroundTransparency = 0.1

	local leftList = C.ScrollList({ Parent = left, Size = UDim2.fromScale(1, 1), Padding = 8 })
	local tradeList = C.ScrollList({ Parent = right, Size = UDim2.fromScale(1, 1), Padding = 8, Inset = { L = 12, R = 14, T = 12, B = 12 } })

	local pending: { [Player]: number } = {} -- outgoing trade requests (os.clock expiry)
	local visible = false
	local tickToken = 0
	local confirmButton: any = nil
	local confirmLabel: TextLabel? = nil
	local refresh: () -> () = function() end

	local function row(parent: Instance, order: number, height: number?): Frame
		local f = C.Panel({ Parent = parent, Size = UDim2.new(1, -4, 0, height or 56), Transparency = 0.15, Corner = Theme.Corner.Medium, LayoutOrder = order })
		return f
	end
	local function rowButtons(f: Frame): Frame
		local b = Instance.new("Frame")
		b.BackgroundTransparency = 1
		b.Size = UDim2.new(0.6, 0, 1, -8)
		b.Position = UDim2.new(1, -6, 0.5, 0)
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Parent = f
		C.ListLayout(b, { Dir = Enum.FillDirection.Horizontal, Padding = 6, HAlign = Enum.HorizontalAlignment.Right, VAlign = Enum.VerticalAlignment.Center })
		return b
	end
	local function smallButton(parent: Instance, text: string, style: string, order: number, fn, enabled: boolean?)
		local _, api = C.Button({ Parent = parent, Text = text, Style = style, TextSize = Theme.TextSize.Small, Size = UDim2.fromOffset(78, 44), LayoutOrder = order, OnClick = fn })
		if enabled == false then
			api:SetEnabled(false)
		end
		return api
	end
	local function nameLabel(f: Frame, text: string, sub: string?)
		C.Label({ Parent = f, Text = text, RichText = true, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Size = UDim2.new(0.4, 0, 0, 20), Position = UDim2.fromOffset(10, if sub then 8 else 18) })
		if sub then
			C.Label({ Parent = f, Text = sub, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextDim, Size = UDim2.new(0.4, 0, 0, 16), Position = UDim2.fromOffset(10, 30) })
		end
	end

	------------------------------------------------------------------------------------
	-- Left: party, invites, PvP, nearby players
	------------------------------------------------------------------------------------

	local function renderLeft()
		C.ClearChildren(leftList)
		local party = state and state.Party
		local members = {}
		local leader: Player? = nil
		local invites = {}
		if type(party) == "table" then
			for _, m in ipairs(party.Members or {}) do
				if typeof(m) == "Instance" and m.Parent == Players then
					table.insert(members, m)
				end
			end
			leader = party.Leader
			for _, inv in ipairs(party.Invites or {}) do
				if typeof(inv) == "Instance" and inv.Parent == Players then
					table.insert(invites, inv)
				end
			end
		end
		local inParty = #members > 1
		local iAmLeader = not inParty or leader == player
		local order = 0
		local function nextOrder()
			order += 1
			return order
		end

		C.Section({ Parent = leftList, Text = string.format("Party  %d / %d", math.max(1, #members), Balance.Party.MaxSize), Color = COLORS.Party, LayoutOrder = nextOrder() })
		if not inParty then
			C.Label({ Parent = leftList, Text = "You are solo. Invite nearby survivors to share kill XP and loot shards.", Wrap = true, Font = Theme.Fonts.Light, TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = nextOrder() })
		else
			for _, m in ipairs(members) do
				local f = row(leftList, nextOrder())
				local lvl = m:GetAttribute("Level")
				nameLabel(f, string.format("%s%s%s", if m == leader then "♛ " else "", m.DisplayName, if m == player then "  (you)" else ""), if type(lvl) == "number" then "Level " .. lvl else nil)
				local b = rowButtons(f)
				if iAmLeader and m ~= player then
					smallButton(b, "Kick", "Danger", 1, function()
						ctx.Fire("PartyAction", "Kick", m)
					end)
				end
			end
			C.Button({
				Parent = leftList,
				Text = "Leave party",
				Style = "Danger",
				Size = UDim2.new(1, -4, 0, 44),
				LayoutOrder = nextOrder(),
				OnClick = function()
					ctx.Fire("PartyAction", "Leave", nil)
				end,
			})
		end

		if #invites > 0 then
			C.Section({ Parent = leftList, Text = "Party invitations", Color = COLORS.Warning, LayoutOrder = nextOrder() })
			for _, inv in ipairs(invites) do
				local f = row(leftList, nextOrder())
				nameLabel(f, inv.DisplayName, "invited you")
				local b = rowButtons(f)
				smallButton(b, "Join", "Success", 1, function()
					ctx.Fire("PartyAction", "Accept", inv)
				end)
				smallButton(b, "Decline", "Ghost", 2, function()
					ctx.Fire("PartyAction", "Decline", inv)
				end)
			end
		end

		C.Section({ Parent = leftList, Text = "PvP", Color = COLORS.PvP, LayoutOrder = nextOrder() })
		local pvpRow = row(leftList, nextOrder())
		nameLabel(pvpRow, "Open-world PvP", if player:GetAttribute("PvPZone") == true then "You are inside a PvP zone" else "Both players must opt in")
		C.Toggle({
			Parent = pvpRow,
			Value = player:GetAttribute("PvP") == true,
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			OnChanged = function(on)
				ctx.Fire("PvPToggle", on)
			end,
		})

		C.Section({ Parent = leftList, Text = "Survivors nearby", LayoutOrder = nextOrder() })
		local myPos = rootPos(player)
		local others = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= player then
				local pos = rootPos(p)
				local dist = if pos and myPos then (pos - myPos).Magnitude else math.huge
				table.insert(others, { Player = p, Dist = dist })
			end
		end
		table.sort(others, function(a, b)
			return a.Dist < b.Dist
		end)
		if #others == 0 then
			C.Label({ Parent = leftList, Text = "No other survivors in this server.", Color = COLORS.TextMuted, TextSize = Theme.TextSize.Small, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = nextOrder() })
		end
		local trading = state and state.Trade ~= nil
		local myLevel = state and state:Get("Level") or 1
		for _, o in ipairs(others) do
			local p: Player = o.Player
			local f = row(leftList, nextOrder())
			local lvl = p:GetAttribute("Level")
			local isMember = table.find(members, p) ~= nil
			nameLabel(f, p.DisplayName .. (if isMember then "  ♛" else ""), string.format("%s%s", if type(lvl) == "number" then "Lv " .. lvl .. "  ·  " else "", if o.Dist < math.huge then math.floor(o.Dist) .. " studs" else "far away"))
			local b = rowButtons(f)
			if not isMember and iAmLeader then
				smallButton(b, "Invite", "Primary", 1, function()
					ctx.Fire("PartyAction", "Invite", p)
					C.Notify("Party invite sent to " .. p.DisplayName, "Info")
				end, #members < Balance.Party.MaxSize)
			end
			local inRange = o.Dist <= Econ.TradeRange
			local canTrade = not trading and inRange and myLevel >= Econ.TradeMinLevel and not pending[p]
			local tradeApi = smallButton(b, if pending[p] then "Sent" else "Trade", "Secondary", 2, function()
				ctx.Fire("TradeAction", "Request", p)
				pending[p] = os.clock() + Econ.TradeRequestTimeout
				refresh()
			end, canTrade)
			if not inRange then
				C.AttachTooltip(tradeApi.Button, string.format("Get within %d studs to trade", Econ.TradeRange))
			elseif myLevel < Econ.TradeMinLevel then
				C.AttachTooltip(tradeApi.Button, string.format("Trading unlocks at level %d", Econ.TradeMinLevel))
			end
		end
	end

	------------------------------------------------------------------------------------
	-- Right: trade
	------------------------------------------------------------------------------------

	local function tradeLine(text: string, color: Color3?, order: number, font: Enum.Font?, size: number?)
		return C.Label({ Parent = tradeList, Text = text, RichText = true, Wrap = true, Font = font or Theme.Fonts.Body, TextSize = size or Theme.TextSize.Small, Color = color or COLORS.Text, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
	end

	local function itemGrid(order: number, height: number): Frame
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.new(1, 0, 0, height)
		holder.LayoutOrder = order
		holder.Parent = tradeList
		local g = Instance.new("UIGridLayout")
		g.CellSize = UDim2.fromOffset(62, 62)
		g.CellPadding = UDim2.fromOffset(6, 6)
		g.SortOrder = Enum.SortOrder.LayoutOrder
		g.Parent = holder
		holder.AutomaticSize = Enum.AutomaticSize.Y
		return holder
	end

	local function renderIdle()
		tradeLine("Trading", COLORS.AccentLight, 1, Theme.Fonts.Title, Theme.TextSize.Large)
		tradeLine(string.format("Use the Trade button next to a survivor within %d studs. Both players need level %d. Up to %d items per side; shards sent are taxed %s.", Econ.TradeRange, Econ.TradeMinLevel, Econ.TradeMaxItems, Util.FormatPercent(Econ.TradeTax, 0)), COLORS.TextDim, 2, Theme.Fonts.Light)
		local now = os.clock()
		local any = false
		for p, expiry in pairs(pending) do
			if expiry <= now or p.Parent ~= Players then
				pending[p] = nil
			else
				any = true
				tradeLine(string.format("Request sent to <b>%s</b>  ·  %ds", p.DisplayName, math.ceil(expiry - now)), COLORS.Warning, 3)
			end
		end
		if any then
			C.Button({
				Parent = tradeList,
				Text = "Cancel requests",
				Style = "Ghost",
				Size = UDim2.new(1, 0, 0, 44),
				LayoutOrder = 4,
				OnClick = function()
					ctx.Fire("TradeAction", "Cancel", nil)
					table.clear(pending)
					refresh()
				end,
			})
		end
	end

	local function renderRequest(trade)
		local partner: Player? = trade.Partner
		local name = if partner then partner.DisplayName else "A survivor"
		tradeLine("Trade request", COLORS.AccentLight, 1, Theme.Fonts.Title, Theme.TextSize.Large)
		tradeLine(string.format("<b>%s</b> wants to trade with you.", name), COLORS.Text, 2, Theme.Fonts.Body, Theme.TextSize.Body)
		local buttons = Instance.new("Frame")
		buttons.BackgroundTransparency = 1
		buttons.Size = UDim2.new(1, 0, 0, 46)
		buttons.LayoutOrder = 3
		buttons.Parent = tradeList
		C.ListLayout(buttons, { Dir = Enum.FillDirection.Horizontal, Padding = 8 })
		C.Button({
			Parent = buttons,
			Text = "Accept",
			Style = "Success",
			Size = UDim2.new(0.5, -4, 0, 44),
			LayoutOrder = 1,
			ClickSound = "TradeRequest",
			OnClick = function()
				if partner then
					ctx.Fire("TradeAction", "Accept", partner)
				end
			end,
		})
		C.Button({
			Parent = buttons,
			Text = "Decline",
			Style = "Danger",
			Size = UDim2.new(0.5, -4, 0, 44),
			LayoutOrder = 2,
			OnClick = function()
				ctx.Fire("TradeAction", "Decline", partner)
			end,
		})
	end

	local function renderSession(trade)
		local p = state and state:Get() or {}
		local inv = p.Inventory or {}
		local eq = p.Equipped or {}
		local partner: Player? = trade.Partner
		local stage = trade.Stage
		local open = stage == "Open"
		local myOffer = trade.MyOffer or { Items = {}, Shards = 0 }
		local theirOffer = trade.TheirOffer or { Items = {}, Shards = 0 }
		local tax = tonumber(trade.Tax) or Econ.TradeTax

		local head = Instance.new("Frame")
		head.BackgroundTransparency = 1
		head.Size = UDim2.new(1, 0, 0, 46)
		head.LayoutOrder = 1
		head.Parent = tradeList
		C.Label({ Parent = head, Text = "Trading with " .. (if partner then partner.DisplayName else "?"), Font = Theme.Fonts.Title, TextSize = Theme.TextSize.Large, Color = COLORS.AccentLight, Size = UDim2.new(1, -100, 1, 0) })
		C.Button({
			Parent = head,
			Text = "Cancel",
			Style = "Danger",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(92, 44),
			Position = UDim2.new(1, 0, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			OnClick = function()
				ctx.Fire("TradeAction", "Cancel", nil)
			end,
		})
		local function status(ready: boolean, confirmed: boolean): string
			if confirmed then
				return string.format('<font color="#%s">✓ CONFIRMED</font>', COLORS.Success:ToHex())
			elseif ready then
				return string.format('<font color="#%s">● READY</font>', COLORS.Success:ToHex())
			end
			return string.format('<font color="#%s">○ not ready</font>', COLORS.TextMuted:ToHex())
		end
		tradeLine(string.format("Stage: <b>%s</b>   You: %s   Them: %s", string.upper(stage), status(trade.MyReady, trade.MyConfirmed == true), status(trade.TheirReady, trade.TheirConfirmed == true)), COLORS.TextDim, 2)

		-- Their offer
		C.Section({ Parent = tradeList, Text = "Their offer", Color = COLORS.Cyan, LayoutOrder = 10 })
		local theirGrid = itemGrid(11, 62)
		for i, it in ipairs(theirOffer.Items or {}) do
			local cell = C.ItemCell({ Parent = theirGrid, SizePx = 62, LayoutOrder = i })
			cell:SetEntry({ Id = it.Id, Rarity = it.Rarity, Upgrade = it.Upgrade or 0 }, false)
		end
		if #(theirOffer.Items or {}) == 0 then
			C.Label({ Parent = theirGrid, Text = "No items", Color = COLORS.TextMuted, TextSize = Theme.TextSize.Tiny, XAlign = Enum.TextXAlignment.Center })
		end
		local theirShards = theirOffer.Shards or 0
		tradeLine(string.format('Shards: <font color="#%s">◆ %s</font>  (you receive %s after %s tax)', COLORS.Shards:ToHex(), Util.FormatComma(theirShards), Util.FormatComma(math.floor(theirShards * (1 - tax))), Util.FormatPercent(tax, 0)), COLORS.Text, 12)

		-- My offer
		C.Section({ Parent = tradeList, Text = string.format("Your offer  %d / %d", #(myOffer.Items or {}), Econ.TradeMaxItems), Color = COLORS.Accent, LayoutOrder = 20 })
		local myGrid = itemGrid(21, 62)
		local offered: { [string]: boolean } = {}
		for i, uid in ipairs(myOffer.Items or {}) do
			offered[uid] = true
			local cell = C.ItemCell({ Parent = myGrid, SizePx = 62, LayoutOrder = i })
			cell:SetEntry(inv[uid], false)
			cell.OnClick = function()
				if open then
					ctx.Fire("TradeAction", "RemoveItem", uid)
				end
			end
		end
		if #(myOffer.Items or {}) == 0 then
			C.Label({ Parent = myGrid, Text = "No items", Color = COLORS.TextMuted, TextSize = Theme.TextSize.Tiny, XAlign = Enum.TextXAlignment.Center })
		end
		local shardRow = Instance.new("Frame")
		shardRow.BackgroundTransparency = 1
		shardRow.Size = UDim2.new(1, 0, 0, 46)
		shardRow.LayoutOrder = 22
		shardRow.Parent = tradeList
		C.Label({ Parent = shardRow, Text = string.format('Shards  <font color="#%s">(you have %s)</font>', COLORS.TextMuted:ToHex(), Util.FormatComma(p.Shards or 0)), RichText = true, TextSize = Theme.TextSize.Small, Size = UDim2.new(0.5, 0, 1, 0) })
		local box = C.TextInput({
			Parent = shardRow,
			Text = tostring(myOffer.Shards or 0),
			Numeric = true,
			Size = UDim2.new(0.5, 0, 0, 44),
			Position = UDim2.new(1, 0, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			OnCommit = function(text)
				local n = math.clamp(math.floor(tonumber(text) or 0), 0, math.min(p.Shards or 0, Econ.MaxShards))
				if n ~= (myOffer.Shards or 0) then
					ctx.Fire("TradeAction", "SetShards", n)
				end
			end,
		})
		box.TextEditable = open

		-- Actions
		local actions = Instance.new("Frame")
		actions.BackgroundTransparency = 1
		actions.Size = UDim2.new(1, 0, 0, 46)
		actions.LayoutOrder = 30
		actions.Parent = tradeList
		C.ListLayout(actions, { Dir = Enum.FillDirection.Horizontal, Padding = 8 })
		confirmButton = nil
		confirmLabel = nil
		if open then
			C.Button({
				Parent = actions,
				Text = if trade.MyReady then "Unready" else "Ready",
				Style = if trade.MyReady then "Ghost" else "Success",
				Size = UDim2.new(1, 0, 0, 44),
				LayoutOrder = 1,
				OnClick = function()
					ctx.Fire("TradeAction", "Ready", not trade.MyReady)
				end,
			})
		else
			local _, api = C.Button({
				Parent = actions,
				Text = "Confirm trade",
				Style = "Success",
				Size = UDim2.new(0.6, -4, 0, 44),
				LayoutOrder = 1,
				ClickSound = "Purchase",
				OnClick = function()
					ctx.Fire("TradeAction", "Confirm", nil)
				end,
			})
			C.Button({
				Parent = actions,
				Text = "Change offer",
				Style = "Ghost",
				Size = UDim2.new(0.4, -4, 0, 44),
				LayoutOrder = 2,
				OnClick = function()
					ctx.Fire("TradeAction", "Ready", false)
				end,
			})
			confirmButton = { Api = api, At = tonumber(trade.ConfirmAt) or 0, Done = trade.MyConfirmed == true }
			confirmLabel = tradeLine("", COLORS.Warning, 31, Theme.Fonts.Heading, Theme.TextSize.Small)
			tradeLine("Check both offers carefully. Confirmed trades are final.", COLORS.TextMuted, 32, Theme.Fonts.Light, Theme.TextSize.Tiny)
		end

		-- Inventory picker (only while the offer can change)
		if open then
			C.Section({ Parent = tradeList, Text = "Add from inventory  (click to offer)", LayoutOrder = 40 })
			local picker = itemGrid(41, 62)
			local equipped: { [string]: boolean } = {}
			for _, u in pairs(eq) do
				equipped[u] = true
			end
			local uids = {}
			for uid, entry in pairs(inv) do
				if not equipped[uid] and not entry.Locked and not offered[uid] and Items.Get(entry.Id) then
					table.insert(uids, uid)
				end
			end
			table.sort(uids, function(a, b)
				local ia, ib = inv[a], inv[b]
				local ra, rb = (Theme.Rarity[ia.Rarity] or {}).Order or 0, (Theme.Rarity[ib.Rarity] or {}).Order or 0
				if ra ~= rb then
					return ra > rb
				end
				return a < b
			end)
			local full = #(myOffer.Items or {}) >= Econ.TradeMaxItems
			for i, uid in ipairs(uids) do
				local cell = C.ItemCell({ Parent = picker, SizePx = 62, LayoutOrder = i })
				cell:SetEntry(inv[uid], false)
				cell:SetDim(full)
				cell.OnClick = function()
					if not full then
						ctx.Fire("TradeAction", "AddItem", uid)
					end
				end
			end
			if #uids == 0 then
				C.Label({ Parent = picker, Text = "Nothing tradable", Color = COLORS.TextMuted, TextSize = Theme.TextSize.Tiny, XAlign = Enum.TextXAlignment.Center })
			end
			tradeLine("Equipped and locked items cannot be traded.", COLORS.TextMuted, 42, Theme.Fonts.Light, Theme.TextSize.Tiny)
		end
	end

	local function renderTrade()
		C.ClearChildren(tradeList)
		confirmButton = nil
		confirmLabel = nil
		local trade = state and state.Trade
		if not trade or trade.Stage == "Idle" then
			renderIdle()
		elseif trade.Stage == "Request" then
			renderRequest(trade)
		else
			table.clear(pending)
			renderSession(trade)
		end
	end

	-- Confirm countdown + expiring requests, while the tab is visible.
	local function tick()
		local cb = confirmButton
		if cb and confirmLabel and state then
			local remaining = cb.At - state:ServerNow()
			if cb.Done then
				cb.Api:SetEnabled(false)
				cb.Api:SetText("Confirmed")
				confirmLabel.Text = "Waiting for your partner to confirm..."
			elseif remaining > 0 then
				cb.Api:SetEnabled(false)
				cb.Api:SetText(string.format("Confirm (%d)", math.ceil(remaining)))
				confirmLabel.Text = "Review both offers..."
			else
				cb.Api:SetEnabled(true)
				cb.Api:SetText("Confirm trade")
				confirmLabel.Text = "Ready to confirm."
			end
		end
	end

	refresh = function()
		renderLeft()
		renderTrade()
		tick()
	end

	local function startLoop()
		tickToken += 1
		local token = tickToken
		task.spawn(function()
			local elapsed = 0
			while visible and token == tickToken do
				task.wait(0.25)
				if not visible or token ~= tickToken then
					break
				end
				tick()
				elapsed += 0.25
				if elapsed >= 2.5 then
					elapsed = 0
					-- Distances / pending requests change without state updates.
					local selectedObj = GuiService.SelectedObject
					local navigating = selectedObj ~= nil and selectedObj:IsDescendantOf(page)
					if not navigating and not (state and state.Trade and state.Trade.Stage ~= "Request") then
						refresh()
					end
				end
			end
		end)
	end

	return {
		Refresh = refresh,
		OnShow = function()
			visible = true
			startLoop()
		end,
		OnHide = function()
			visible = false
			tickToken += 1
		end,
	}
end

return Tab
