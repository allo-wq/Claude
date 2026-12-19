--[[
	Menus/LeaderboardTab — global top lists via the GetLeaderboard RemoteFunction
	(kind "Level" / "BossKills" / "Rebirths" -> { {Name, UserId, Value} }). Results are cached on the
	client for 30 s per kind (the server caches 60 s and rate-limits to 1 call/s); the local player's
	row is highlighted.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Theme = require(Config:WaitForChild("Theme"))

local player = Players.LocalPlayer
local COLORS = Theme.Colors
local KINDS = { { "Level", "Level", "▲" }, { "BossKills", "Boss Kills", "☠" }, { "Rebirths", "Rebirths", "♻" } }
local CACHE_TIME = 30
local PODIUM = { Color3.fromRGB(251, 191, 36), Color3.fromRGB(203, 213, 225), Color3.fromRGB(217, 119, 6) }

local Tab = {
	Id = "Leaderboard",
	Title = "Leaders",
	Glyph = "♜",
	Order = 9,
	Keys = {},
}

function Tab.Build(ctx, page: Frame)
	local C = ctx.C
	local kind = (Net.Actions.GetLeaderboard or { "Level" })[1]
	local cache: { [string]: { At: number, Rows: { any } } } = {}
	local loading: { [string]: boolean } = {}

	local top = Instance.new("Frame")
	top.BackgroundTransparency = 1
	top.Size = UDim2.new(1, 0, 0, 46)
	top.Parent = page
	C.ListLayout(top, { Dir = Enum.FillDirection.Horizontal, Padding = 6, VAlign = Enum.VerticalAlignment.Center })
	local render: () -> () = function() end
	local fetch: (boolean?) -> () = function() end
	local kindButtons = {}
	for i, spec in ipairs(KINDS) do
		local _, api = C.Button({
			Parent = top,
			Text = spec[3] .. "  " .. spec[2],
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(140, 44),
			Style = "Ghost",
			LayoutOrder = i,
			HoverSound = false,
			OnClick = function()
				kind = spec[1]
				render()
				fetch(false)
			end,
		})
		kindButtons[spec[1]] = api
	end
	C.Button({
		Parent = top,
		Text = "↻ Refresh",
		TextSize = Theme.TextSize.Small,
		Size = UDim2.fromOffset(110, 44),
		Style = "Secondary",
		LayoutOrder = 10,
		OnClick = function()
			fetch(true)
		end,
	})
	local status = C.Label({ Parent = top, TextSize = Theme.TextSize.Tiny, Color = COLORS.TextMuted, Size = UDim2.fromOffset(160, 44), LayoutOrder = 11 })

	local list = C.ScrollList({ Parent = page, Size = UDim2.new(1, 0, 1, -52), Position = UDim2.fromOffset(0, 52), Padding = 4 })

	render = function()
		for k, api in pairs(kindButtons) do
			api:SetSelected(k == kind)
		end
		C.ClearChildren(list)
		local entry = cache[kind]
		if loading[kind] and not entry then
			status.Text = "Loading..."
		elseif entry then
			status.Text = string.format("Updated %ds ago", math.floor(os.clock() - entry.At))
		else
			status.Text = ""
		end
		local rows = entry and entry.Rows or {}
		if #rows == 0 then
			C.Label({ Parent = list, Text = if loading[kind] then "Loading leaderboard..." else "No entries yet.", Color = COLORS.TextMuted, Size = UDim2.new(1, 0, 0, 40) })
			return
		end
		for i, r in ipairs(rows) do
			local mine = r.UserId == player.UserId
			local row = Instance.new("Frame")
			row.Name = "Row" .. i
			row.BorderSizePixel = 0
			row.BackgroundColor3 = if mine then COLORS.AccentDark else COLORS.Panel
			row.BackgroundTransparency = if mine then 0.3 else (if i % 2 == 0 then 0.6 else 0.35)
			row.Size = UDim2.new(1, -4, 0, 38)
			row.LayoutOrder = i
			row.Parent = list
			C.Corner(row, Theme.Corner.Small)
			if i <= 3 then
				C.Stroke(row, PODIUM[i], Theme.Stroke.Normal, 0.3)
			end
			C.Label({ Parent = row, Text = "#" .. i, Font = Theme.Fonts.Title, TextSize = Theme.TextSize.Body, Color = PODIUM[i] or COLORS.TextDim, Size = UDim2.new(0, 56, 1, 0), Position = UDim2.fromOffset(10, 0) })
			local name = C.Label({ Parent = row, Text = tostring(r.Name or "?") .. (if mine then "  (you)" else ""), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, Size = UDim2.new(1, -200, 1, 0), Position = UDim2.fromOffset(70, 0) })
			name.TextTruncate = Enum.TextTruncate.AtEnd
			C.Label({ Parent = row, Text = Util.FormatComma(tonumber(r.Value) or 0), Font = Theme.Fonts.Number, TextSize = Theme.TextSize.Body, Color = COLORS.Cyan, Size = UDim2.new(0, 120, 1, 0), Position = UDim2.new(1, -12, 0, 0), AnchorPoint = Vector2.new(1, 0), XAlign = Enum.TextXAlignment.Right })
		end
	end

	fetch = function(force: boolean?)
		local k = kind
		local entry = cache[k]
		if loading[k] or (entry and not force and os.clock() - entry.At < CACHE_TIME) then
			return
		end
		if entry and force and os.clock() - entry.At < 2 then
			return
		end
		loading[k] = true
		render()
		task.spawn(function()
			local ok, result = pcall(function()
				return ctx.Invoke("GetLeaderboard", k)
			end)
			loading[k] = nil
			if ok and type(result) == "table" then
				local rows = {}
				for _, r in ipairs(result) do
					if type(r) == "table" then
						table.insert(rows, r)
					end
				end
				cache[k] = { At = os.clock(), Rows = rows }
			elseif not cache[k] then
				cache[k] = { At = os.clock() - CACHE_TIME + 3, Rows = {} }
			end
			if kind == k then
				render()
			end
		end)
	end

	return {
		Refresh = render,
		OnShow = function()
			render()
			fetch(false)
		end,
	}
end

return Tab
