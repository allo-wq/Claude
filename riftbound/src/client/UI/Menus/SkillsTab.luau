--[[
	Menus/SkillsTab — the passive skill tree (Config.SkillTree): three branch columns with node
	buttons laid out by node Position and connector lines for Requires. Node states: owned (branch
	colour), available (SkillTree.CanUnlock, pulsing), locked (dim). The detail panel shows effects,
	cost, level and requirements and fires SkillAction "UnlockNode" {Id = nodeId}.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Theme = require(Config:WaitForChild("Theme"))
local SkillTree = require(Config:WaitForChild("SkillTree"))

local COLORS = Theme.Colors
local COL_WIDTH = 250
local ROW_HEIGHT = 92
local NODE = 58
local TOP = 64

local Tab = {
	Id = "Skills",
	Title = "Skills",
	Glyph = "✺",
	Order = 2,
	Keys = { "Skills", "SkillPoints", "Level" },
}

local function nodeCenter(def): Vector2
	local branch = SkillTree.Branches[def.Branch]
	local col = (branch and branch.Order or 1) - 1
	local x = col * COL_WIDTH + COL_WIDTH / 2 + (def.Position and def.Position.X or 0) * 74
	local y = TOP + (def.Position and def.Position.Y or 0) * ROW_HEIGHT + NODE / 2
	return Vector2.new(x, y)
end

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State
	local left, right = C.Split(page, 0.64)
	local selected: string? = nil

	local header = C.Label({ Parent = left, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body, Size = UDim2.new(1, 0, 0, 26), RichText = true })
	local tree = Instance.new("ScrollingFrame")
	tree.Name = "Tree"
	tree.BackgroundTransparency = 1
	tree.BorderSizePixel = 0
	tree.Size = UDim2.new(1, 0, 1, -30)
	tree.Position = UDim2.fromOffset(0, 30)
	tree.ScrollBarThickness = 6
	tree.ScrollBarImageColor3 = COLORS.Accent
	tree.ScrollingDirection = Enum.ScrollingDirection.XY
	local maxRow = 0
	for _, id in ipairs(SkillTree.NodeList) do
		local def = SkillTree.Get(id)
		if def and def.Position then
			maxRow = math.max(maxRow, def.Position.Y)
		end
	end
	tree.CanvasSize = UDim2.fromOffset(COL_WIDTH * #SkillTree.BranchList, TOP + (maxRow + 1) * ROW_HEIGHT + 20)
	tree.Parent = left

	-- Branch headers and column backdrops
	for _, branchId in ipairs(SkillTree.BranchList) do
		local b = SkillTree.Branches[branchId]
		local col = (b.Order or 1) - 1
		local back = Instance.new("Frame")
		back.Name = branchId
		back.BackgroundColor3 = b.Color
		back.BackgroundTransparency = 0.93
		back.BorderSizePixel = 0
		back.Size = UDim2.new(0, COL_WIDTH - 12, 1, -8)
		back.Position = UDim2.fromOffset(col * COL_WIDTH + 6, 4)
		back.Parent = tree
		C.Corner(back, Theme.Corner.Large)
		C.Stroke(back, b.Color, Theme.Stroke.Thin, 0.7)
		local title = C.Label({
			Parent = back,
			Text = string.format("%s  %s", b.Icon or "", string.upper(b.Name)),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.Body,
			Color = b.Color,
			Size = UDim2.new(1, 0, 0, 24),
			Position = UDim2.fromOffset(0, 6),
			XAlign = Enum.TextXAlignment.Center,
		})
		C.AttachTooltip(title, b.Description or "")
	end

	-- Connector lines
	local lines = {}
	for _, id in ipairs(SkillTree.NodeList) do
		local def = SkillTree.Get(id)
		if def then
			for _, req in ipairs(def.Requires or {}) do
				local rdef = SkillTree.Get(req)
				if rdef then
					local a, b = nodeCenter(rdef), nodeCenter(def)
					local d = b - a
					local line = Instance.new("Frame")
					line.Name = "Line_" .. req .. "_" .. id
					line.BorderSizePixel = 0
					line.BackgroundColor3 = COLORS.Stroke
					line.AnchorPoint = Vector2.new(0.5, 0.5)
					line.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
					line.Size = UDim2.fromOffset(d.Magnitude, 3)
					line.Rotation = math.deg(math.atan2(d.Y, d.X))
					line.ZIndex = 2
					line.Parent = tree
					table.insert(lines, { Frame = line, From = req, To = id, Branch = def.Branch })
				end
			end
		end
	end

	-- Nodes
	local nodes = {}
	local refresh: () -> () = function() end
	for _, id in ipairs(SkillTree.NodeList) do
		local def = SkillTree.Get(id)
		if def then
			local center = nodeCenter(def)
			local branch = SkillTree.Branches[def.Branch]
			local button, api = C.IconButton({
				Parent = tree,
				Name = id,
				Glyph = if def.Keystone then "✪" else (branch and branch.Icon or "◆"),
				Color = branch and branch.Color or COLORS.Accent,
				SizePx = if def.Keystone then NODE + 8 else NODE,
				Round = true,
				Background = COLORS.BackgroundAlt,
				Transparency = 0.05,
				Position = UDim2.fromOffset(center.X, center.Y),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 4,
				HoverSound = false,
				Tooltip = function()
					return string.format("<b>%s</b>\n%s", def.Name, def.Description or "")
				end,
				OnClick = function()
					selected = id
					refresh()
				end,
			})
			local cost = C.Label({
				Parent = button,
				Text = tostring(def.Cost or 1),
				Font = Theme.Fonts.Number,
				TextSize = Theme.TextSize.Tiny,
				Color = COLORS.TextDark,
				Size = UDim2.fromOffset(18, 18),
				Position = UDim2.new(1, 2, 1, 2),
				AnchorPoint = Vector2.new(1, 1),
				XAlign = Enum.TextXAlignment.Center,
				ZIndex = 7,
			})
			cost.BackgroundTransparency = 0
			cost.BackgroundColor3 = COLORS.Warning
			C.Corner(cost, Theme.Corner.Pill)
			nodes[id] = { Button = button, Api = api, Cost = cost, Def = def }
		end
	end

	-- Detail
	local detail = C.ScrollList({ Parent = right, Size = UDim2.fromScale(1, 1), Padding = 8, Inset = { L = 12, R = 14, T = 12, B = 12 } })
	local function line(text: string, color: Color3?, order: number, font: Enum.Font?, size: number?)
		return C.Label({ Parent = detail, Text = text, RichText = true, Wrap = true, Font = font or Theme.Fonts.Body, TextSize = size or Theme.TextSize.Small, Color = color or COLORS.Text, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
	end

	local function renderDetail(owned, level: number, points: number)
		C.ClearChildren(detail)
		local def = selected and SkillTree.Get(selected)
		if not def then
			line("Skill Tree", COLORS.AccentLight, 1, Theme.Fonts.Title, Theme.TextSize.Large)
			line("Spend skill points (1 per level, bonus every 10 levels) on permanent passive bonuses. Keystones (✪) grant unique mechanics.", COLORS.TextDim, 2, Theme.Fonts.Light)
			for i, branchId in ipairs(SkillTree.BranchList) do
				local b = SkillTree.Branches[branchId]
				local count, total = 0, 0
				for _, id in ipairs(SkillTree.NodeList) do
					local n = SkillTree.Get(id)
					if n and n.Branch == branchId then
						total += 1
						if owned[id] then
							count += 1
						end
					end
				end
				line(string.format('<font color="#%s"><b>%s %s</b></font>  %d / %d\n%s', b.Color:ToHex(), b.Icon or "", b.Name, count, total, b.Description or ""), COLORS.TextDim, 2 + i)
			end
			return
		end
		local nodeId = selected :: string
		local branch = SkillTree.Branches[def.Branch]
		local color = branch and branch.Color or COLORS.Accent
		line(def.Name, color, 1, Theme.Fonts.Title, Theme.TextSize.Large)
		line(string.format("%s%s  ·  Cost %d  ·  Lv %d", branch and branch.Name or def.Branch, if def.Keystone then "  ·  KEYSTONE" else "", def.Cost or 1, def.MinLevel or 1), COLORS.TextDim, 2)
		line(def.Description or "", COLORS.Text, 3)
		local effects = C.ModifierLines(def.Effects)
		if #effects > 0 then
			C.Section({ Parent = detail, Text = "Effects", LayoutOrder = 4 })
			for i, l in ipairs(effects) do
				line(l, COLORS.Cyan, 4 + i)
			end
		end
		if def.Mechanic and SkillTree.Mechanics[def.Mechanic] then
			C.Section({ Parent = detail, Text = "Mechanic: " .. def.Mechanic, LayoutOrder = 20, Color = COLORS.Warning })
			line(SkillTree.Mechanics[def.Mechanic].Description or "", COLORS.Warning, 21)
		end
		if def.Requires and #def.Requires > 0 then
			C.Section({ Parent = detail, Text = if def.RequiresAny then "Requires any of" else "Requires", LayoutOrder = 30 })
			for i, req in ipairs(def.Requires) do
				local r = SkillTree.Get(req)
				line(string.format("%s %s", if owned[req] then "✓" else "✕", r and r.Name or req), if owned[req] then COLORS.Success else COLORS.Danger, 30 + i)
			end
		end
		local ok, reason = SkillTree.CanUnlock(nodeId, owned, level, points)
		local _, api = C.Button({
			Parent = detail,
			Text = if owned[nodeId] then "Unlocked" else string.format("Unlock  (%d SP)", def.Cost or 1),
			Style = "Primary",
			Size = UDim2.new(1, 0, 0, 48),
			LayoutOrder = 50,
			ClickSound = "SkillUnlock",
			OnClick = function()
				ctx.Fire("SkillAction", "UnlockNode", { Id = nodeId })
			end,
		})
		api:SetEnabled(ok and not owned[nodeId])
		if not ok and not owned[nodeId] and reason then
			line(reason, COLORS.TextMuted, 51, Theme.Fonts.Light, Theme.TextSize.Tiny)
		end
	end

	refresh = function()
		local p = state and state:Get() or {}
		local owned = p.Skills or {}
		local level = p.Level or 1
		local points = p.SkillPoints or 0
		header.Text = string.format('Skill points: <font color="#%s"><b>%d</b></font>', COLORS.Warning:ToHex(), points)
		for id, n in pairs(nodes) do
			local branch = SkillTree.Branches[n.Def.Branch]
			local color = branch and branch.Color or COLORS.Accent
			local can = SkillTree.CanUnlock(id, owned, level, points)
			if owned[id] then
				n.Api:SetColor(color:Lerp(COLORS.Background, 0.55), color)
				n.Api.Stroke.Color = color
				n.Api.Glyph.TextColor3 = COLORS.Text
				n.Cost.Visible = false
			elseif can then
				n.Api:SetColor(COLORS.PanelLight, color)
				n.Api.Stroke.Color = color
				n.Api.Glyph.TextColor3 = color
				n.Cost.Visible = true
			else
				n.Api:SetColor(COLORS.BackgroundAlt, COLORS.Stroke)
				n.Api.Stroke.Color = COLORS.Stroke
				n.Api.Glyph.TextColor3 = COLORS.TextMuted
				n.Cost.Visible = true
			end
			n.Api:SetSelected(id == selected)
		end
		for _, l in ipairs(lines) do
			local branch = SkillTree.Branches[l.Branch]
			l.Frame.BackgroundColor3 = if owned[l.From] and owned[l.To] then (branch and branch.Color or COLORS.Accent) elseif owned[l.From] then COLORS.TextMuted else COLORS.Stroke
		end
		renderDetail(owned, level, points)
	end

	return { Refresh = refresh }
end

return Tab
