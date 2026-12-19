--[[
	MenuController (Controller, Priority 55) — one tabbed full-screen panel (CLIENT_API "UI").

	Tabs (modules in src/client/UI/Menus/<Id>Tab.luau, built lazily on first show):
	  Inventory, Skills, Abilities, Stats, Quests, Shop, Social (Party + Trade), Rebirth
	  (Rebirth / Transform), Leaderboard, Map, Settings.
	Every tab module returns {Id, Title, Glyph, Order, Keys = {ClientState keys}, Build(ctx, page) ->
	handle {Refresh(), OnShow()?, OnHide()?}}. A tab is refreshed when one of its Keys changes
	(only while visible; otherwise on the next show). ctx = {C, Registry, State, Menu, Gui, Fire}.

	Opening: InputController actions "Menu" (toggle last tab), "Inventory", "Skills", "Quests",
	"Map" (toggle that tab); HUD buttons (MenuController:Toggle(tab)); client-side ProximityPrompts on
	the `ShopTerminal` ("Open Shop" -> Shop tab) and `QuestBoard` ("Contracts" -> Quests tab) markers
	(CollectionService, StreamingEnabled-safe). Incoming trade requests / an open trade switch to the
	Social tab automatically when the menu is closed (a toast is shown by the server Notify).
	Gamepad: LB / RB switch tabs, B closes, the first control of the tab is selected on open.
	While open: InputController:SetMenuOpen(true) (combat suppressed), a Modal button frees the mouse,
	and on compact screens the HUD is hidden (HudController:SetVisible).

	API
	  MenuController:Open(tabId?)  / Close() / Toggle(tabId?) / IsOpen() -> boolean
	  MenuController:SelectTab(tabId) / GetTab() -> string
	  MenuController.PreferredTransform  string? transformation picked in the Rebirth tab (read by the HUD)
	  MenuController.Changed  Signal (open: boolean, tabId)
	Remotes: fired by the tab modules through ctx.Fire (InventoryAction, SkillAction, QuestAction,
	ShopAction, PartyAction, TradeAction, SettingsAction, RebirthAction, TransformAction, PvPToggle)
	and GetLeaderboard (RemoteFunction).
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(Config:WaitForChild("Theme"))
local Quests = require(Config:WaitForChild("Quests"))

local UI = script.Parent.Parent:WaitForChild("UI")
local C = require(UI:WaitForChild("Components"))
local Signal = require(UI:WaitForChild("Signal"))
local MenusFolder = UI:WaitForChild("Menus")

local player = Players.LocalPlayer

local MenuController = {
	Name = "MenuController",
	Priority = 55,
	PreferredTransform = nil :: string?,
	Changed = Signal.new(),
}

local TAB_MODULES = { "Inventory", "Skills", "Abilities", "Stats", "Quests", "Shop", "Social", "Rebirth", "Leaderboard", "Map", "Settings" }
local ACTION_TABS = { Inventory = "Inventory", Skills = "Skills", Quests = "Quests", Map = "Map" }

local COLORS = Theme.Colors

local gui: ScreenGui? = nil
local overlay: TextButton? = nil
local panel: Frame? = nil
local panelScale: UIScale? = nil
local content: Frame? = nil
local tabsApi: any = nil
local modalButton: TextButton? = nil

local tabDefs: { [string]: any } = {}
local tabOrder: { string } = {}
local pages: { [string]: Frame } = {}
local handles: { [string]: any } = {}
local dirty: { [string]: boolean } = {}

local isOpen = false
local currentTab = "Inventory"
local closeToken = 0
local lastFire: { [string]: number } = {}
local lastTradeStage = "Idle"

function MenuController:Init(registry)
	self.Registry = registry
	C.Init(registry)
end

------------------------------------------------------------------------------------------
-- Context for tab modules
------------------------------------------------------------------------------------------

function MenuController:_ctx()
	local ctx = {
		C = C,
		Registry = self.Registry,
		State = self.Registry and self.Registry.ClientState,
		Menu = self,
		Gui = gui,
	}
	-- Fire a C->S remote; identical calls within 0.15 s are dropped (double-click guard).
	function ctx.Fire(remote: string, ...)
		local args = table.pack(...)
		local key = remote
		for i = 1, args.n do
			key ..= "|" .. tostring(args[i])
		end
		local now = os.clock()
		if lastFire[key] and now - lastFire[key] < 0.15 then
			return
		end
		lastFire[key] = now
		Net.Event(remote):FireServer(table.unpack(args, 1, args.n))
	end
	function ctx.Invoke(remote: string, ...)
		return Net.Func(remote):InvokeServer(...)
	end
	return ctx
end

------------------------------------------------------------------------------------------
-- Build
------------------------------------------------------------------------------------------

function MenuController:_loadTabs()
	for i, id in ipairs(TAB_MODULES) do
		local module = MenusFolder:WaitForChild(id .. "Tab", 10)
		if module and module:IsA("ModuleScript") then
			local ok, def = pcall(require, module)
			if ok and type(def) == "table" and type(def.Build) == "function" then
				def.Id = def.Id or id
				def.Order = def.Order or i
				tabDefs[def.Id] = def
				table.insert(tabOrder, def.Id)
			else
				warn("[MenuController] failed to load tab " .. id .. ": " .. tostring(def))
			end
		end
	end
	table.sort(tabOrder, function(a, b)
		return tabDefs[a].Order < tabDefs[b].Order
	end)
end

function MenuController:_build()
	local g = C.ScreenGui("RiftMenu", Theme.Layers.Panels)
	g.Enabled = true
	gui = g

	local o = Instance.new("TextButton")
	o.Name = "Overlay"
	o.Text = ""
	o.AutoButtonColor = false
	o.Selectable = false
	o.BackgroundColor3 = COLORS.Overlay
	o.BackgroundTransparency = 1
	o.Size = UDim2.fromScale(1, 1)
	o.Visible = false
	o.Active = true
	o.Parent = g
	overlay = o

	-- Keep the panel clear of the Roblox top bar (the gui uses DeviceSafeInsets).
	local okInset, inset = pcall(function()
		return (GuiService:GetGuiInset())
	end)
	local topInset = if okInset and typeof(inset) == "Vector2" then inset.Y else 36
	local p = C.Panel({
		Name = "Menu",
		Parent = o,
		Size = UDim2.new(0.97, 0, 0.94, -topInset),
		Position = UDim2.new(0.5, 0, 0.5, topInset / 2),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = COLORS.Background,
		Transparency = 0.04,
		Glow = COLORS.Accent,
		StrokeTransparency = 0.2,
		StrokeThickness = Theme.Stroke.Thick,
	})
	p.Active = true
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(Theme.Sizes.MaxPanelWidth * 1.15, Theme.Sizes.MaxPanelHeight * 1.1)
	limit.Parent = p
	local s = Instance.new("UIScale")
	s.Scale = 0.92
	s.Parent = p
	panel = p
	panelScale = s

	-- Accent glow line along the top edge
	local glow = Instance.new("Frame")
	glow.Name = "TopGlow"
	glow.BorderSizePixel = 0
	glow.BackgroundColor3 = COLORS.Accent
	glow.Size = UDim2.new(1, -40, 0, 2)
	glow.Position = UDim2.fromOffset(20, 0)
	glow.ZIndex = 3
	glow.Parent = p
	C.Gradient(glow, ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.Blue),
		ColorSequenceKeypoint.new(0.5, COLORS.Accent),
		ColorSequenceKeypoint.new(1, COLORS.Cyan),
	}), nil, 0)

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, -24, 0, 48)
	header.Position = UDim2.fromOffset(12, 8)
	header.Parent = p
	local title = C.Label({
		Parent = header,
		Text = "RIFTBOUND",
		Font = Theme.Fonts.Title,
		TextSize = Theme.TextSize.Heading,
		Size = UDim2.new(0, 200, 1, 0),
		Color = COLORS.Text,
	})
	C.Gradient(title, ColorSequence.new(COLORS.AccentLight, COLORS.Cyan), nil, 0)
	local currencies = Instance.new("Frame")
	currencies.Name = "Currencies"
	currencies.BackgroundTransparency = 1
	currencies.Size = UDim2.new(1, -270, 0, 30)
	currencies.Position = UDim2.new(1, -60, 0.5, 0)
	currencies.AnchorPoint = Vector2.new(1, 0.5)
	currencies.Parent = header
	C.ListLayout(currencies, { Dir = Enum.FillDirection.Horizontal, Padding = 8, HAlign = Enum.HorizontalAlignment.Right, VAlign = Enum.VerticalAlignment.Center })
	local shards = C.CurrencyLabel({ Parent = currencies, Kind = "Shards", Size = UDim2.fromOffset(130, 30), LayoutOrder = 1 })
	local cores = C.CurrencyLabel({ Parent = currencies, Kind = "Cores", Size = UDim2.fromOffset(96, 30), LayoutOrder = 2 })
	self._shards = shards
	self._cores = cores
	C.IconButton({
		Parent = header,
		Name = "Close",
		Glyph = "✕",
		Color = COLORS.Danger,
		SizePx = 46,
		Position = UDim2.new(1, 0, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Tooltip = "Close  [B]",
		ClickSound = "UIClose",
		OnClick = function()
			self:Close()
		end,
	})

	-- Tabs
	local tabs = {}
	for _, id in ipairs(tabOrder) do
		local def = tabDefs[id]
		table.insert(tabs, { Id = id, Title = def.Title or id, Glyph = def.Glyph })
	end
	tabsApi = C.Tabs({ Parent = p, Tabs = tabs, Position = UDim2.fromOffset(10, 58), Size = UDim2.new(1, -20, 0, 58) })
	tabsApi.Changed:Connect(function(id)
		self:_show(id)
	end)

	-- Content
	local c = Instance.new("Frame")
	c.Name = "Content"
	c.BackgroundTransparency = 1
	c.Size = UDim2.new(1, -24, 1, -128)
	c.Position = UDim2.fromOffset(12, 118)
	c.ClipsDescendants = true
	c.Parent = p
	content = c

	-- Frees the mouse while the menu is open (Modal is honoured even when the camera locks it).
	local m = Instance.new("TextButton")
	m.Name = "MouseUnlock"
	m.Text = ""
	m.BackgroundTransparency = 1
	m.Size = UDim2.fromOffset(0, 0)
	m.Selectable = false
	m.Modal = true
	m.Parent = p
	modalButton = m

	-- Click / tap outside the panel closes (the panel is Active, so clicks on it are sunk).
	o.Activated:Connect(function()
		self:Close()
	end)
end

------------------------------------------------------------------------------------------
-- Pages
------------------------------------------------------------------------------------------

function MenuController:_ensurePage(id: string): any
	if handles[id] then
		return handles[id]
	end
	local def = tabDefs[id]
	if not def or not content then
		return nil
	end
	local page = Instance.new("Frame")
	page.Name = id
	page.BackgroundTransparency = 1
	page.Size = UDim2.fromScale(1, 1)
	page.Visible = false
	page.Parent = content
	pages[id] = page
	local ok, handle = pcall(def.Build, self:_ctx(), page)
	if not ok or type(handle) ~= "table" then
		warn("[MenuController] building tab " .. id .. " failed: " .. tostring(handle))
		C.Label({ Parent = page, Text = "This tab failed to load.", Color = COLORS.Danger, Size = UDim2.new(1, 0, 0, 30) })
		handle = {}
	end
	handles[id] = handle
	dirty[id] = true
	return handle
end

function MenuController:_refresh(id: string)
	local handle = handles[id]
	if handle and type(handle.Refresh) == "function" then
		local ok, err = pcall(handle.Refresh)
		if not ok then
			warn("[MenuController] refresh " .. id .. " failed: " .. tostring(err))
		end
	end
	dirty[id] = false
end

function MenuController:_show(id: string)
	if not tabDefs[id] then
		return
	end
	local previous = currentTab
	if previous ~= id and handles[previous] then
		local h = handles[previous]
		if type(h.OnHide) == "function" then
			pcall(h.OnHide)
		end
	end
	currentTab = id
	local handle = self:_ensurePage(id)
	for pid, page in pairs(pages) do
		if pid == id then
			if not page.Visible then
				page.Visible = true
				page.Position = UDim2.fromOffset(18, 0)
				C.Tween(page, Theme.Tweens.Normal, { Position = UDim2.fromOffset(0, 0) })
			end
		else
			page.Visible = false
		end
	end
	if handle then
		if dirty[id] ~= false then
			self:_refresh(id)
		end
		if type(handle.OnShow) == "function" then
			pcall(handle.OnShow)
		end
	end
	if tabsApi and tabsApi.Current ~= id then
		tabsApi:Select(id, true)
	end
	if isOpen then
		self:_selectFirst()
	end
	self.Changed:Fire(isOpen, id)
end

-- Gamepad: select the first selectable control in the current page.
function MenuController:_selectFirst()
	if not UserInputService.GamepadEnabled then
		return
	end
	local page = pages[currentTab]
	if not page then
		return
	end
	task.defer(function()
		if not isOpen then
			return
		end
		local best: GuiObject? = nil
		local bestY = math.huge
		for _, d in ipairs(page:GetDescendants()) do
			if d:IsA("GuiButton") and d.Selectable and d.Visible and d.AbsoluteSize.X > 0 then
				local y = d.AbsolutePosition.Y * 10000 + d.AbsolutePosition.X
				if y < bestY then
					best, bestY = d, y
				end
			end
		end
		if best then
			GuiService.SelectedObject = best
		end
	end)
end

------------------------------------------------------------------------------------------
-- Open / close
------------------------------------------------------------------------------------------

function MenuController:IsOpen(): boolean
	return isOpen
end

function MenuController:GetTab(): string
	return currentTab
end

function MenuController:SelectTab(id: string)
	if tabDefs[id] then
		self:_show(id)
	end
end

function MenuController:Open(id: string?)
	if not overlay or not panel or not panelScale then
		return
	end
	local target = if id and tabDefs[id] then id else currentTab
	closeToken += 1
	if not isOpen then
		isOpen = true
		overlay.Visible = true
		C.Tween(overlay, Theme.Tweens.Normal, { BackgroundTransparency = Theme.Transparency.Overlay })
		panelScale.Scale = 0.92
		C.Tween(panelScale, Theme.Tweens.PanelOpen, { Scale = 1 })
		if modalButton then
			modalButton.Visible = true
		end
		C.PlaySound("UIOpen")
		local input = self.Registry and self.Registry.InputController
		if input and type(input.SetMenuOpen) == "function" then
			input:SetMenuOpen(true)
		end
		local hud = self.Registry and self.Registry.HudController
		if hud and type(hud.SetVisible) == "function" and C.IsCompact() then
			hud:SetVisible(false)
		end
		self:_bindGamepad()
		self:_updateCurrency()
	end
	self:_show(target)
	self:_selectFirst()
end

function MenuController:Close()
	if not isOpen or not overlay or not panelScale then
		return
	end
	isOpen = false
	closeToken += 1
	local token = closeToken
	local handle = handles[currentTab]
	if handle and type(handle.OnHide) == "function" then
		pcall(handle.OnHide)
	end
	C.HideTooltip()
	C.PlaySound("UIClose")
	C.Tween(overlay, Theme.Tweens.PanelClose, { BackgroundTransparency = 1 })
	C.Tween(panelScale, Theme.Tweens.PanelClose, { Scale = 0.92 })
	task.delay(0.2, function()
		if token == closeToken and overlay then
			overlay.Visible = false
		end
	end)
	if modalButton then
		modalButton.Visible = false
	end
	if GuiService.SelectedObject and overlay and GuiService.SelectedObject:IsDescendantOf(overlay) then
		GuiService.SelectedObject = nil
	end
	local input = self.Registry and self.Registry.InputController
	if input and type(input.SetMenuOpen) == "function" then
		input:SetMenuOpen(false)
	end
	local hud = self.Registry and self.Registry.HudController
	if hud and type(hud.SetVisible) == "function" then
		hud:SetVisible(true)
	end
	self:_unbindGamepad()
	self.Changed:Fire(false, currentTab)
end

function MenuController:Toggle(id: string?)
	if isOpen and (id == nil or id == currentTab) then
		self:Close()
	else
		self:Open(id)
	end
end

------------------------------------------------------------------------------------------
-- Gamepad
------------------------------------------------------------------------------------------

function MenuController:_bindGamepad()
	ContextActionService:BindActionAtPriority("RiftMenuTabs", function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Sink
		end
		if tabsApi then
			tabsApi:Next(if input.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
	ContextActionService:BindActionAtPriority("RiftMenuClose", function(_, state)
		if state == Enum.UserInputState.Begin then
			self:Close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
end

function MenuController:_unbindGamepad()
	ContextActionService:UnbindAction("RiftMenuTabs")
	ContextActionService:UnbindAction("RiftMenuClose")
end

------------------------------------------------------------------------------------------
-- State
------------------------------------------------------------------------------------------

function MenuController:_updateCurrency()
	local state = self.Registry and self.Registry.ClientState
	if state and self._shards and self._cores then
		self._shards:Set(state:Get("Shards") or 0)
		self._cores:Set(state:Get("Cores") or 0)
	end
end

function MenuController:_onStateChanged(key: string)
	if key == "Currency" or key == "Shards" or key == "Cores" then
		self:_updateCurrency()
	end
	for id, def in pairs(tabDefs) do
		local keys = def.Keys
		if type(keys) == "table" and table.find(keys, key) then
			if handles[id] and isOpen and currentTab == id then
				self:_refresh(id)
			else
				dirty[id] = true
			end
		end
	end
	self:_updateBadges()
end

function MenuController:_updateBadges()
	if not tabsApi then
		return
	end
	local state = self.Registry and self.Registry.ClientState
	if not state or not state:IsReady() then
		return
	end
	local sp = state:Get("SkillPoints") or 0
	local st = state:Get("StatPoints") or 0
	tabsApi:SetBadge("Skills", if sp > 0 then tostring(sp) else nil)
	tabsApi:SetBadge("Stats", if st > 0 then tostring(st) else nil)
	local quests = state:Get("Quests") or {}
	local claimable = 0
	for qid, progress in pairs(quests.Active or {}) do
		local def = Quests.Get(qid)
		if def and progress >= def.Amount then
			claimable += 1
		end
	end
	tabsApi:SetBadge("Quests", if claimable > 0 then tostring(claimable) else nil)
	local trade = state.Trade
	local party = state.Party
	local invites = type(party) == "table" and type(party.Invites) == "table" and #party.Invites or 0
	local social = invites + (if trade then 1 else 0)
	tabsApi:SetBadge("Social", if social > 0 then tostring(social) else nil)
end

------------------------------------------------------------------------------------------
-- Prompts (ShopTerminal / QuestBoard)
------------------------------------------------------------------------------------------

local PROMPTS = {
	ShopTerminal = { Action = "Open Shop", Object = "Rift Exchange", Tab = "Shop" },
	QuestBoard = { Action = "Contracts", Object = "Survivor Contracts", Tab = "Quests" },
}

function MenuController:_attachPrompt(inst: Instance, tag: string)
	if not inst:IsA("BasePart") or inst:FindFirstChild("RiftMenuPrompt") then
		return
	end
	local spec = PROMPTS[tag]
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RiftMenuPrompt"
	prompt.ActionText = spec.Action
	prompt.ObjectText = spec.Object
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt.Parent = inst
	prompt.Triggered:Connect(function()
		self:Open(spec.Tab)
	end)
end

function MenuController:_watchPrompts()
	for tag in pairs(PROMPTS) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			self:_attachPrompt(inst, tag)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			self:_attachPrompt(inst, tag)
		end)
	end
end

------------------------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------------------------

function MenuController:Start()
	self:_loadTabs()
	self:_build()
	if tabOrder[1] then
		currentTab = tabOrder[1]
		tabsApi:Select(currentTab, true)
	end

	local input = self.Registry and self.Registry.InputController
	if input and input.Action then
		input.Action:Connect(function(action, state)
			if state ~= "Begin" then
				return
			end
			if action == "Menu" then
				self:Toggle(nil)
			elseif ACTION_TABS[action] then
				self:Toggle(ACTION_TABS[action])
			end
		end)
	end

	local state = self.Registry and self.Registry.ClientState
	if state then
		state.Changed:Connect(function(key, value)
			local k = if key == "*" then value else key
			if type(k) ~= "string" then
				return
			end
			self:_onStateChanged(k)
			if key == "Trade" then
				local trade = state.Trade
				local stage = if trade then trade.Stage else "Idle"
				-- A trade that just opened brings up the Social tab once.
				if stage == "Open" and lastTradeStage ~= "Open" and lastTradeStage ~= "Confirm" then
					self:Open("Social")
				end
				lastTradeStage = stage
			end
		end)
		if state:IsReady() then
			self:_updateCurrency()
			self:_updateBadges()
		end
	end

	self:_watchPrompts()

	player.CharacterAdded:Connect(function()
		-- Respawn: keep the menu state but make sure combat input is consistent.
		if input and type(input.SetMenuOpen) == "function" then
			input:SetMenuOpen(isOpen)
		end
	end)
end

return MenuController
