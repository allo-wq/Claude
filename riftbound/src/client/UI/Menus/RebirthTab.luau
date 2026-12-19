--[[
	Menus/RebirthTab — Rebirth and Transformations.
	Rebirth (Progression.Rebirth): requirements (RebirthLevel, RebirthShardCost, MaxRebirths), what
	resets / is kept, rewards, permanent bonus per rebirth, next milestone and titles. The Rebirth
	button asks for confirmation and fires RebirthAction (no arguments).
	Transformations (Config.Transformations): unlock state (Unlocked / claimable via
	Transformations.MeetsUnlock / locked with the unlock text), stats, cost, cooldown. "Activate"
	fires TransformAction(id), "Revert" fires TransformAction(nil); "Set for [T]" stores
	MenuController.PreferredTransform (used by the HUD transformation button).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Config:WaitForChild("Theme"))
local Progression = require(Config:WaitForChild("Progression"))
local Transformations = require(Config:WaitForChild("Transformations"))
local Items = require(Config:WaitForChild("Items"))

local player = Players.LocalPlayer
local COLORS = Theme.Colors
local R = Progression.Rebirth

local Tab = {
	Id = "Rebirth",
	Title = "Rebirth",
	Glyph = "♻",
	Order = 8,
	Keys = { "Rebirths", "Level", "Currency", "Shards", "Cores", "Materials", "Transformations" },
}

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local left, right = C.Split(page, 0.46)
	right.BackgroundTransparency = 0.1
	local rebirthList = C.ScrollList({ Parent = left, Size = UDim2.fromScale(1, 1), Padding = 8 })
	local transformList = C.ScrollList({ Parent = right, Size = UDim2.fromScale(1, 1), Padding = 8, Inset = { L = 10, R = 12, T = 10, B = 10 } })

	local function line(parent: Instance, text: string, color: Color3?, order: number, font: Enum.Font?, size: number?)
		return C.Label({ Parent = parent, Text = text, RichText = true, Wrap = true, Font = font or Theme.Fonts.Body, TextSize = size or Theme.TextSize.Small, Color = color or COLORS.Text, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
	end

	local function renderRebirth()
		C.ClearChildren(rebirthList)
		local p = state and state:Get() or {}
		local rebirths = p.Rebirths or 0
		local level = p.Level or 1
		local needLevel = Progression.RebirthLevel(rebirths)
		local cost = Progression.RebirthShardCost(rebirths)
		local title = Progression.RebirthTitle(rebirths)
		local maxed = rebirths >= (R.MaxRebirths or 25)

		line(rebirthList, "Rebirth", COLORS.AccentLight, 1, Theme.Fonts.Title, Theme.TextSize.Heading)
		line(rebirthList, string.format("Rebirths: <b>%d</b> / %d%s", rebirths, R.MaxRebirths or 25, if title ~= "" then string.format('   <font color="#%s">"%s"</font>', COLORS.Warning:ToHex(), title) else ""), COLORS.Text, 2, Theme.Fonts.Heading, Theme.TextSize.Body)
		line(rebirthList, "Start over at level 1 with permanent power. Your gear, skills, abilities, quests and currencies are kept.", COLORS.TextDim, 3, Theme.Fonts.Light)

		C.Section({ Parent = rebirthList, Text = "Requirements", LayoutOrder = 10 })
		local levelOk = level >= needLevel
		local shardsOk = (p.Shards or 0) >= cost
		line(rebirthList, string.format("%s Level %d  (you are %d)", if levelOk then "✓" else "✕", needLevel, level), if levelOk then COLORS.Success else COLORS.Danger, 11)
		line(rebirthList, string.format("%s ◆ %s shards  (you have %s)", if shardsOk then "✓" else "✕", Util.FormatComma(cost), Util.FormatComma(p.Shards or 0)), if shardsOk then COLORS.Success else COLORS.Danger, 12)

		C.Section({ Parent = rebirthList, Text = "Rewards", LayoutOrder = 20 })
		local nextN = rebirths + 1
		local rw = R.Rewards or {}
		local cores = (rw.Cores or 0) + (rw.CoresPerRebirth or 0) * nextN
		line(rebirthList, string.format('<font color="#%s">⬢ %d cores</font>  ·  %d skill points%s', COLORS.Cores:ToHex(), cores, rw.SkillPoints or 0, if (rw.Shards or 0) > 0 then "  ·  ◆ " .. Util.FormatComma(rw.Shards) else ""), COLORS.Text, 21)
		line(rebirthList, "Permanent bonus per rebirth:", COLORS.TextDim, 22)
		for i, l in ipairs(C.ModifierLines(R.BonusPerRebirth)) do
			line(rebirthList, "• " .. l, COLORS.Cyan, 22 + i)
		end
		if rebirths > 0 then
			local current = C.ModifierLines(Formulas.RebirthModifiers(rebirths))
			line(rebirthList, "Current total: " .. table.concat(current, ", "), COLORS.TextMuted, 40, Theme.Fonts.Light, Theme.TextSize.Tiny)
		end

		-- Next milestone
		local nextMilestone, nextData = nil, nil
		for n, m in pairs(R.Milestones or {}) do
			if n > rebirths and (nextMilestone == nil or n < nextMilestone) then
				nextMilestone, nextData = n, m
			end
		end
		if nextMilestone and nextData then
			C.Section({ Parent = rebirthList, Text = "Next milestone", Color = COLORS.Warning, LayoutOrder = 50 })
			local extra = ""
			if nextData.Items then
				local names = {}
				for _, it in ipairs(nextData.Items) do
					local d = Items.Get(it.Id)
					table.insert(names, d and d.Name or it.Id)
				end
				extra = " (" .. table.concat(names, ", ") .. ")"
			end
			line(rebirthList, string.format("Rebirth %d: %s%s", nextMilestone, nextData.Text or "", extra), COLORS.Warning, 51)
		end
		line(rebirthList, string.format("Resets: %s", table.concat(R.Resets or {}, ", ")), COLORS.TextMuted, 60, Theme.Fonts.Light, Theme.TextSize.Tiny)

		local _, api = C.Button({
			Parent = rebirthList,
			Text = if maxed then "Max rebirths reached" else "Rebirth",
			Style = "Primary",
			Size = UDim2.new(1, -4, 0, 52),
			LayoutOrder = 70,
			ClickSound = "UIClick",
			OnClick = function()
				C.Confirm({
					Title = "Rebirth?",
					Text = string.format("You will return to <b>level 1</b> and spend <b>◆ %s</b> shards.\nYou gain %d cores, %d skill points and a permanent bonus.", Util.FormatComma(cost), cores, rw.SkillPoints or 0),
					ConfirmText = "Rebirth",
					Danger = true,
					OnConfirm = function()
						ctx.Fire("RebirthAction")
					end,
				})
			end,
		})
		api:SetEnabled(levelOk and shardsOk and not maxed)
	end

	local function renderTransforms()
		C.ClearChildren(transformList)
		local p = state and state:Get() or {}
		local tr = p.Transformations or {}
		local unlockedMap = tr.Unlocked or {}
		local activeId = player:GetAttribute("Transformation")
		local cooldownUntil = player:GetAttribute("TransformCooldownUntil")
		local cdRemaining = if type(cooldownUntil) == "number" then cooldownUntil - os.time() else 0
		line(transformList, "Transformations", COLORS.AccentLight, 1, Theme.Fonts.Title, Theme.TextSize.Heading)
		line(transformList, if cdRemaining > 0 then "Recharging: " .. Util.FormatDuration(cdRemaining) else "Press T (DPad Up) or the HUD button to transform.", if cdRemaining > 0 then COLORS.Warning else COLORS.TextDim, 2, Theme.Fonts.Light)
		local preferred = ctx.Menu and ctx.Menu.PreferredTransform
		for i, id in ipairs(Transformations.List) do
			local def = Transformations.Get(id)
			if def then
				local unlocked = unlockedMap[id] == true
				local claimable = not unlocked and Transformations.MeetsUnlock(def, p)
				local levelOk = (p.Level or 1) >= (def.Unlock and def.Unlock.MinLevel or 1)
				local color = def.Color or COLORS.Pink
				local card = C.Panel({ Parent = transformList, Name = id, Size = UDim2.new(1, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Transparency = 0.12, Glow = if activeId == id then COLORS.Success else color, StrokeTransparency = if activeId == id then 0 else nil, LayoutOrder = 10 + i })
				C.Padding(card, { L = 12, R = 12, T = 10, B = 10 })
				C.ListLayout(card, { Padding = 5 })
				local head = Instance.new("Frame")
				head.BackgroundTransparency = 1
				head.Size = UDim2.new(1, 0, 0, 56)
				head.LayoutOrder = 1
				head.Parent = card
				local tile = C.IconTile({ Parent = head, SizePx = 54, Rarity = def.Rarity, Glyph = def.Icon or "✦", Interactive = false })
				tile:SetGlyph(def.Icon or "✦", color)
				tile:SetDim(not unlocked and not claimable)
				C.Label({ Parent = head, Text = def.Name, Font = Theme.Fonts.Title, TextSize = Theme.TextSize.Large, Color = color, Size = UDim2.new(1, -66, 0, 24), Position = UDim2.fromOffset(66, 4) })
				local statusText = if activeId == id then "ACTIVE" elseif unlocked then "UNLOCKED" elseif claimable then "READY TO CLAIM" else "LOCKED"
				local statusColor = if activeId == id or unlocked then COLORS.Success elseif claimable then COLORS.Warning else COLORS.TextMuted
				C.Label({ Parent = head, Text = string.format('<font color="#%s">%s</font>  ·  %s', Theme.RarityColor(def.Rarity):ToHex(), def.Rarity or "", statusText), RichText = true, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Tiny, Color = statusColor, Size = UDim2.new(1, -66, 0, 16), Position = UDim2.fromOffset(66, 32) })
				line(card, def.Description or "", COLORS.TextDim, 2, Theme.Fonts.Light)
				local cost = def.ActivationCost or {}
				line(card, string.format("%ds duration  ·  %s cooldown  ·  %d energy%s", def.Duration or 0, Util.FormatDuration(def.Cooldown or 0), cost.Energy or 0, if (cost.Cores or 0) > 0 then string.format('  ·  <font color="#%s">⬢ %d</font>', COLORS.Cores:ToHex(), cost.Cores) else ""), COLORS.Text, 3, Theme.Fonts.Body, Theme.TextSize.Tiny)
				local mods = C.ModifierLines(def.Modifiers)
				if #mods > 0 then
					line(card, table.concat(mods, "  ·  "), COLORS.Cyan, 4, Theme.Fonts.Body, Theme.TextSize.Tiny)
				end
				if not unlocked then
					line(card, string.format("Unlock: %s  ·  Lv %d", def.Unlock and def.Unlock.Text or "", def.Unlock and def.Unlock.MinLevel or 1), if claimable then COLORS.Warning else COLORS.TextMuted, 5, Theme.Fonts.Light, Theme.TextSize.Tiny)
				end
				local buttons = Instance.new("Frame")
				buttons.BackgroundTransparency = 1
				buttons.Size = UDim2.new(1, 0, 0, 44)
				buttons.LayoutOrder = 6
				buttons.Parent = card
				C.ListLayout(buttons, { Dir = Enum.FillDirection.Horizontal, Padding = 8, HAlign = Enum.HorizontalAlignment.Right })
				if activeId == id then
					C.Button({
						Parent = buttons,
						Text = "Revert",
						Style = "Ghost",
						TextSize = Theme.TextSize.Small,
						Size = UDim2.fromOffset(120, 44),
						LayoutOrder = 1,
						OnClick = function()
							ctx.Fire("TransformAction", nil)
						end,
					})
				else
					local usable = (unlocked or claimable) and levelOk
					local _, act = C.Button({
						Parent = buttons,
						Text = if claimable then "Claim & Activate" else "Activate",
						Style = "Primary",
						TextSize = Theme.TextSize.Small,
						Size = UDim2.fromOffset(150, 44),
						LayoutOrder = 1,
						OnClick = function()
							ctx.Fire("TransformAction", id)
						end,
					})
					act:SetEnabled(usable and cdRemaining <= 0 and type(activeId) ~= "string")
					if unlocked or claimable then
						local _, pref = C.Button({
							Parent = buttons,
							Text = if preferred == id then "✓ On [T]" else "Set for [T]",
							Style = "Ghost",
							TextSize = Theme.TextSize.Small,
							Size = UDim2.fromOffset(120, 44),
							LayoutOrder = 2,
							OnClick = function()
								if ctx.Menu then
									ctx.Menu.PreferredTransform = id
								end
								renderTransforms()
							end,
						})
						pref:SetSelected(preferred == id)
					end
				end
			end
		end
	end

	local attrConns = {}
	local function refresh()
		renderRebirth()
		renderTransforms()
	end

	return {
		Refresh = refresh,
		OnShow = function()
			for _, c in ipairs(attrConns) do
				c:Disconnect()
			end
			table.clear(attrConns)
			for _, attr in ipairs({ "Transformation", "TransformCooldownUntil" }) do
				table.insert(attrConns, player:GetAttributeChangedSignal(attr):Connect(renderTransforms))
			end
		end,
		OnHide = function()
			for _, c in ipairs(attrConns) do
				c:Disconnect()
			end
			table.clear(attrConns)
		end,
	}
end

return Tab
