--[[
	Menus/MapTab — world map built from Config.Zones (no images): every zone drawn as a tinted
	circle / box at its Center and Size inside the ±Zones.WorldBounds square (north = -Z at the top).
	Undiscovered discoverable zones are dimmed and shown as "???" (profile Discovered). Boss arenas
	(Zones.Arenas), the tracked quest's zone, party members and the local player (arrow by facing)
	are marked; markers update at 5 Hz while the tab is visible. The side list shows discovery
	state and recommended levels.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Theme = require(Config:WaitForChild("Theme"))
local Zones = require(Config:WaitForChild("Zones"))
local Bosses = require(Config:WaitForChild("Bosses"))
local Quests = require(Config:WaitForChild("Quests"))

local player = Players.LocalPlayer
local COLORS = Theme.Colors
local BOUNDS = Zones.WorldBounds or 1300

local Tab = {
	Id = "Map",
	Title = "Map",
	Glyph = "⌖",
	Order = 10,
	Keys = { "Discovered", "Quests", "Party" },
}

local function toUV(pos: Vector3): Vector2
	return Vector2.new(math.clamp((pos.X + BOUNDS) / (2 * BOUNDS), 0, 1), math.clamp((pos.Z + BOUNDS) / (2 * BOUNDS), 0, 1))
end

local function isKnown(def, discovered): boolean
	return def.Discoverable ~= true or discovered[def.Id] == true
end

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local state = ctx.State

	local mapHolder = Instance.new("Frame")
	mapHolder.BackgroundTransparency = 1
	mapHolder.Size = UDim2.new(0.64, -6, 1, 0)
	mapHolder.Parent = page
	local map = C.Panel({ Parent = mapHolder, Name = "Map", Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Color = COLORS.Background, Transparency = 0, Glow = COLORS.Cyan, Clip = true })
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = map
	-- Grid lines
	for i = 1, 7 do
		for _, vertical in ipairs({ true, false }) do
			local l = Instance.new("Frame")
			l.BorderSizePixel = 0
			l.BackgroundColor3 = COLORS.Divider
			l.BackgroundTransparency = 0.4
			l.Size = if vertical then UDim2.new(0, 1, 1, 0) else UDim2.new(1, 0, 0, 1)
			l.Position = if vertical then UDim2.fromScale(i / 8, 0) else UDim2.fromScale(0, i / 8)
			l.ZIndex = 2
			l.Parent = map
		end
	end
	C.Label({ Parent = map, Text = "N", Font = Theme.Fonts.Title, TextSize = Theme.TextSize.Body, Color = COLORS.Danger, Size = UDim2.fromOffset(20, 20), Position = UDim2.new(0.5, 0, 0, 4), AnchorPoint = Vector2.new(0.5, 0), XAlign = Enum.TextXAlignment.Center, ZIndex = 9 })

	-- Zones, largest first so small zones draw on top
	local zoneIds = table.clone(Zones.List)
	local function area(id: string): number
		local z = Zones.Get(id)
		if not z then
			return 0
		end
		if z.Shape == "Box" and z.Size then
			return z.Size.X * z.Size.Z
		end
		return math.pi * (z.Radius or 50) ^ 2
	end
	table.sort(zoneIds, function(a, b)
		return area(a) > area(b)
	end)
	local zoneViews = {}
	for i, id in ipairs(zoneIds) do
		local z = Zones.Get(id)
		if z and z.Center then
			local uv = toUV(z.Center)
			local f = Instance.new("Frame")
			f.Name = id
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromScale(uv.X, uv.Y)
			if z.Shape == "Box" and z.Size then
				f.Size = UDim2.fromScale(z.Size.X / (2 * BOUNDS), z.Size.Z / (2 * BOUNDS))
				C.Corner(f, Theme.Corner.Large)
			else
				local d = 2 * (z.Radius or 50) / (2 * BOUNDS)
				f.Size = UDim2.fromScale(d, d)
				C.Corner(f, Theme.Corner.Pill)
			end
			f.BackgroundColor3 = z.Color or COLORS.Accent
			f.BackgroundTransparency = 0.75
			f.BorderSizePixel = 0
			f.ZIndex = 3 + i
			f.Parent = map
			local stroke = C.Stroke(f, z.Color or COLORS.Accent, Theme.Stroke.Normal, 0.2)
			if z.Underground then
				-- Underground zones (Helix Labs) are drawn darker, under the surface zone.
				f.BackgroundColor3 = (z.Color or COLORS.Accent):Lerp(COLORS.Background, 0.5)
			end
			local label = C.Label({
				Parent = map,
				Name = id .. "_Label",
				Text = z.Name,
				Font = Theme.Fonts.Heading,
				TextSize = Theme.TextSize.Tiny,
				Color = COLORS.Text,
				Size = UDim2.fromOffset(140, 16),
				Position = UDim2.fromScale(uv.X, uv.Y),
				AnchorPoint = Vector2.new(0.5, 0.5),
				XAlign = Enum.TextXAlignment.Center,
				Stroke = true,
				ZIndex = 20,
			})
			C.AttachTooltip(f, function()
				local discovered = state and state:Get("Discovered") or {}
				if not isKnown(z, discovered) then
					return "Undiscovered zone"
				end
				local lvl = z.RecommendedLevel
				return string.format("<b>%s</b>\n%s%s", z.Name, z.Description or "", if lvl and not z.Safe then string.format("\nRecommended Lv %d-%d", lvl.Min, lvl.Max) else "")
			end)
			zoneViews[id] = { Frame = f, Label = label, Stroke = stroke, Def = z }
		end
	end

	-- Boss arenas
	for bossId, arena in pairs(Zones.Arenas or {}) do
		local def = Bosses.Get(bossId)
		local uv = toUV(arena.Center)
		local mark = C.Label({ Parent = map, Text = "☠", Font = Theme.Fonts.Title, TextSize = 16, Color = COLORS.Danger, Size = UDim2.fromOffset(20, 20), Position = UDim2.fromScale(uv.X, uv.Y), AnchorPoint = Vector2.new(0.5, 0.5), XAlign = Enum.TextXAlignment.Center, Stroke = true, ZIndex = 22 })
		C.AttachTooltip(mark, if def then string.format("<b>%s</b>\n%s  ·  Lv %d", def.Name, def.Title or "", def.Level or 1) else bossId)
	end

	-- Dynamic markers
	local questMark = C.Label({ Parent = map, Text = "✎", Font = Theme.Fonts.Title, TextSize = 18, Color = COLORS.Warning, Size = UDim2.fromOffset(22, 22), AnchorPoint = Vector2.new(0.5, 1), XAlign = Enum.TextXAlignment.Center, Stroke = true, ZIndex = 23 })
	questMark.Visible = false
	local partyMarks = {}
	for i = 1, 3 do
		local m = Instance.new("Frame")
		m.Name = "Party" .. i
		m.Size = UDim2.fromOffset(10, 10)
		m.AnchorPoint = Vector2.new(0.5, 0.5)
		m.BackgroundColor3 = COLORS.Party
		m.BorderSizePixel = 0
		m.ZIndex = 24
		m.Visible = false
		m.Parent = map
		C.Corner(m, Theme.Corner.Pill)
		C.Stroke(m, COLORS.Background, Theme.Stroke.Thick, 0)
		partyMarks[i] = m
	end
	local me = C.Label({ Parent = map, Text = "▲", Font = Theme.Fonts.Title, TextSize = 18, Color = COLORS.Cyan, Size = UDim2.fromOffset(20, 20), AnchorPoint = Vector2.new(0.5, 0.5), XAlign = Enum.TextXAlignment.Center, Stroke = true, ZIndex = 25 })

	-- Side list
	local side = C.Panel({ Parent = page, Name = "Legend", Size = UDim2.new(0.36, -6, 1, 0), Position = UDim2.new(0.64, 6, 0, 0), Color = COLORS.BackgroundAlt, Transparency = 0.1, Clip = true })
	local legend = C.ScrollList({ Parent = side, Size = UDim2.fromScale(1, 1), Padding = 6, Inset = { L = 10, R = 12, T = 10, B = 10 } })

	local function updateMarkers()
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			local uv = toUV(hrp.Position)
			me.Visible = true
			me.Position = UDim2.fromScale(uv.X, uv.Y)
			local look = hrp.CFrame.LookVector
			me.Rotation = math.deg(math.atan2(look.X, -look.Z))
		else
			me.Visible = false
		end
		local party = state and state.Party
		local members = {}
		if type(party) == "table" then
			for _, m in ipairs(party.Members or {}) do
				if typeof(m) == "Instance" and m ~= player and m.Parent == Players then
					table.insert(members, m)
				end
			end
		end
		for i, mark in ipairs(partyMarks) do
			local m: any = members[i]
			local mc = m and m.Character
			local root = mc and mc:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local uv = toUV(root.Position)
				mark.Position = UDim2.fromScale(uv.X, uv.Y)
				mark.Visible = true
			else
				mark.Visible = false
			end
		end
	end

	local function refresh()
		local p = state and state:Get() or {}
		local discovered = p.Discovered or {}
		local currentZone = player:GetAttribute("Zone")
		for id, v in pairs(zoneViews) do
			local known = isKnown(v.Def, discovered)
			v.Frame.BackgroundTransparency = if known then 0.72 else 0.92
			v.Stroke.Transparency = if known then 0.2 else 0.7
			v.Stroke.Color = if id == currentZone then COLORS.Text else (v.Def.Color or COLORS.Accent)
			v.Label.Text = if known then v.Def.Name else "???"
			v.Label.TextColor3 = if known then COLORS.Text else COLORS.TextMuted
		end
		local q = p.Quests or {}
		local qdef = Quests.Get(q.Tracked)
		local qzone = qdef and qdef.Zone and Zones.Get(qdef.Zone)
		if qzone and qzone.Center then
			local uv = toUV(qzone.Center)
			questMark.Position = UDim2.new(uv.X, 0, uv.Y, -10)
			questMark.Visible = true
		else
			questMark.Visible = false
		end

		C.ClearChildren(legend)
		C.Section({ Parent = legend, Text = "Zones", LayoutOrder = 0 })
		local known, total = 0, 0
		for i, id in ipairs(Zones.List) do
			local z = Zones.Get(id)
			if z then
				local isK = isKnown(z, discovered)
				if z.Discoverable then
					total += 1
					if isK then
						known += 1
					end
				end
				local lvl = z.RecommendedLevel
				local tag = if z.Safe then "SAFE" elseif z.PvP then "PVP" elseif lvl then string.format("Lv %d-%d", lvl.Min, lvl.Max) else ""
				C.Label({
					Parent = legend,
					RichText = true,
					Text = string.format('<font color="#%s">●</font>  <b>%s</b>  <font color="#%s" size="12">%s%s</font>', (z.Color or COLORS.Accent):ToHex(), if isK then z.Name else "???", COLORS.TextDim:ToHex(), tag, if id == currentZone then "  · YOU ARE HERE" else ""),
					TextSize = Theme.TextSize.Small,
					Color = if isK then COLORS.Text else COLORS.TextMuted,
					Size = UDim2.new(1, 0, 0, 24),
					LayoutOrder = i,
				})
			end
		end
		C.Label({ Parent = legend, Text = string.format("Discovered %d / %d", known, total), Font = Theme.Fonts.Number, TextSize = Theme.TextSize.Small, Color = COLORS.Cyan, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 50 })
		C.Section({ Parent = legend, Text = "Legend", LayoutOrder = 60 })
		for i, spec in ipairs({ { "▲", COLORS.Cyan, "You" }, { "●", COLORS.Party, "Party member" }, { "☠", COLORS.Danger, "Boss arena" }, { "✎", COLORS.Warning, "Tracked contract" } }) do
			C.Label({ Parent = legend, RichText = true, Text = string.format('<font color="#%s">%s</font>  %s', spec[2]:ToHex(), spec[1], spec[3]), TextSize = Theme.TextSize.Small, Color = COLORS.TextDim, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 60 + i })
		end
		updateMarkers()
	end

	local visible = false
	local token = 0
	return {
		Refresh = refresh,
		OnShow = function()
			visible = true
			token += 1
			local myToken = token
			task.spawn(function()
				while visible and myToken == token do
					updateMarkers()
					task.wait(0.2)
				end
			end)
		end,
		OnHide = function()
			visible = false
			token += 1
		end,
	}
end

return Tab
