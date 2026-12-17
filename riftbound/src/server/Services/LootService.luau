--[[
	LootService (group P, Priority 30)
	Drops, chests, resource nodes, secret areas, zone discovery and the Helix Labs lift.

	Public API (docs/SERVER_API.md):
	  RollDrop(player, dropTableId, position, extraLuck?) -> result
	      result = {Items = {{Id, Rarity, Uid}}, Shards, Cores, Materials = {[id] = n}}
	      Rolls Formulas.RollDropTable with the player's LootLuck (+ extraLuck), gives items via
	      InventoryService, shards/cores via ProgressionService, materials via
	      ProgressionService:AddMaterial; fires ChestOpened + Notify "Loot"; rarities with
	      `Announce` are announced server-wide, `BeamEffect` rarities spawn a loot pillar.
	  GiveRewardTable(player, rewards {XP, Shards, Cores, Items = {{Id, Rarity?}}, Materials}, reason)
	      -> {{Id, Rarity, Uid}} items given
	  HitResource(player, part)    called by CombatService when a weapon hits a ResourceNode
	  GetZone(player) -> zoneId     zone last resolved by the discovery loop ("wilds" if none)

	World features
	  Chests       built from parts at every `ChestSpawn` marker (attrs Zone, Tier 1-4) in
	               workspace.RiftChests; ProximityPrompt (HoldDuration Balance.Loot.ChestOpenTime);
	               per-player cooldown = Balance.Loot.ChestRespawn[tier]; drop table "chest_<tier>";
	               QuestService:Track("OpenChest", "chest_<tier>"); Counters.ChestsOpened.
	  Resources    `ResourceNode` tagged parts (attr Material). Balance.Loot.ResourceHits weapon hits
	               (per player) yield Balance.Loot.ResourceYield materials, then the node hides for
	               Balance.Loot.ResourceRespawn seconds. A "Harvest" ProximityPrompt is the fallback.
	  Secrets      `SecretArea` touch volumes (attr SecretId): once per profile
	               (Discovered["secret:"..id]) Balance.Discovery.Secret* rewards + drop table "secret".
	  Discovery    2 Hz loop: zone from `ZoneVolume` markers (smallest containing volume wins,
	               fallback Zones.FromPosition); Player attribute `Zone`; first visit of a
	               Discoverable zone grants Balance.Discovery.Zone* rewards.
	  LabEntrance  touch -> teleport to the marker's `Exit` attribute (fallback by `Direction`),
	               per-player 3 s debounce.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Items = require(Config:WaitForChild("Items"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Balance = require(Config:WaitForChild("Balance"))
local Zones = require(Config:WaitForChild("Zones"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))
local Targets = require(Modules:WaitForChild("Gameplay"):WaitForChild("Targets"))

local LootService = {
	Name = "LootService",
	Priority = 30,
}

local CHEST_FOLDER = "RiftChests"
local TIER_RARITY = { [1] = "Uncommon", [2] = "Rare", [3] = "Epic", [4] = "Legendary" }
local TIER_BODY = {
	[1] = Color3.fromRGB(58, 62, 74),
	[2] = Color3.fromRGB(30, 48, 84),
	[3] = Color3.fromRGB(52, 30, 86),
	[4] = Color3.fromRGB(78, 58, 20),
}
local TIER_NAME = { [1] = "Rift Cache", [2] = "Sealed Rift Cache", [3] = "Void Coffer", [4] = "Ascendant Vault" }
local RESOURCE_HIT_RANGE = 22
local RESOURCE_HIT_INTERVAL = 0.2
local LAB_DEBOUNCE = 3
local LAB_FALLBACK = {
	Down = Vector3.new(250, -136, -700),
	Up = Vector3.new(250, 4, -462),
}
local DISCOVERY_RATE = 0.5

local chests = {} -- marker -> chest state
local resources = {} -- node part -> resource state
local secretDebounce: { [Player]: { [string]: number } } = {}
local labDebounce: { [Player]: number } = {}
local playerZones: { [Player]: string } = {}

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function LootService:_profile(player: Player)
	local D = self.Registry and self.Registry.DataService
	return D and D:GetProfile(player)
end

function LootService:_sync(player: Player, key: string)
	local D = self.Registry.DataService
	if D then
		D:MarkDirty(player)
		D:Sync(player, key)
	end
end

function LootService:_track(player: Player, kind: string, key: string, amount: number)
	local Q = self.Registry.QuestService
	if Q then
		Q:Track(player, kind, key, amount)
	end
end

function LootService:_luck(player: Player): number
	local S = self.Registry.StatsService
	if S then
		local stats = S:GetCombatStats(player)
		if stats and type(stats.LootLuck) == "number" then
			return stats.LootLuck
		end
	end
	return 0
end

function LootService:_awardXP(player: Player, n: number, reason: string)
	if n <= 0 then
		return
	end
	local P = self.Registry.ProgressionService
	if P then
		P:AwardXP(player, n, reason)
	end
end

function LootService:_awardShards(player: Player, n: number, reason: string)
	if n <= 0 then
		return
	end
	local P = self.Registry.ProgressionService
	if P then
		P:AwardShards(player, n, reason)
		return
	end
	local profile = self:_profile(player)
	if profile then
		profile.Shards = math.min(Balance.Economy.MaxShards, (profile.Shards or 0) + math.floor(n))
		self:_sync(player, "Currency")
	end
end

function LootService:_awardCores(player: Player, n: number, reason: string)
	if n <= 0 then
		return
	end
	local P = self.Registry.ProgressionService
	if P then
		P:AwardCores(player, n, reason)
		return
	end
	local profile = self:_profile(player)
	if profile then
		profile.Cores = math.min(Balance.Economy.MaxCores, (profile.Cores or 0) + math.floor(n))
		self:_sync(player, "Currency")
	end
end

function LootService:_addMaterial(player: Player, id: string, n: number)
	if n <= 0 or not Items.GetMaterial(id) then
		return
	end
	local P = self.Registry.ProgressionService
	if P then
		P:AddMaterial(player, id, n)
		return
	end
	local profile = self:_profile(player)
	if profile then
		profile.Materials[id] = math.min(Balance.Economy.MaxMaterialStack, (profile.Materials[id] or 0) + math.floor(n))
		self:_sync(player, "Materials")
		self:_track(player, "Collect", id, n)
	end
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function prettyId(id: string): string
	local words = {}
	for w in string.gmatch(id, "[^_]+") do
		table.insert(words, string.upper(string.sub(w, 1, 1)) .. string.sub(w, 2))
	end
	return table.concat(words, " ")
end

local function playerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	while model do
		local p = Players:GetPlayerFromCharacter(model)
		if p then
			return p
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- Item drop feedback: Notify "Loot", rarity sounds, server-wide announcements, loot beam.
function LootService:_announceItem(player: Player, itemId: string, rarity: string, position: Vector3?)
	local def = Items.Get(itemId)
	local rDef = Rarities.Get(rarity)
	if not def or not rDef then
		return
	end
	local label = rDef.Name .. " " .. def.Name
	Feedback.Notify(player, "Found " .. label, "Loot", rarity)
	if rDef.NotifySound then
		local root = rootOf(player)
		if root then
			Feedback.PlaySound(if rDef.Order >= 5 then "LegendaryLoot" else "RareLoot", root)
		end
	end
	if rDef.Announce then
		Feedback.NotifyAll(string.format("%s found %s!", player.DisplayName, label), "Loot", rarity, nil, player)
	end
	if rDef.BeamEffect and position then
		Feedback.Pillar(position, rDef.Glow, 34, 4, label)
	end
end

------------------------------------------------------------------------------------------
-- Drops / rewards
------------------------------------------------------------------------------------------

function LootService:RollDrop(player: Player, dropTableId: string, position: Vector3?, extraLuck: number?)
	local result = { Items = {}, Shards = 0, Cores = 0, Materials = {} }
	if not player or player.Parent ~= Players or not self:_profile(player) then
		return result
	end
	local dropTable = Items.GetDropTable(dropTableId)
	if not dropTable then
		return result
	end
	local luck = self:_luck(player) + (tonumber(extraLuck) or 0)
	local rolled = Formulas.RollDropTable(dropTable, luck)
	local reason = "Drop:" .. tostring(dropTableId)

	local I = self.Registry.InventoryService
	for _, item in ipairs(rolled.Items) do
		if I then
			local uid = I:GiveItem(player, item.Id, item.Rarity)
			if uid then
				local entry = I:GetEntry(player, uid)
				local rarity = (entry and entry.Rarity) or item.Rarity
				table.insert(result.Items, { Id = item.Id, Rarity = rarity, Uid = uid })
				self:_announceItem(player, item.Id, rarity, position)
			end
		end
	end

	local shards = rolled.Shards or 0
	if shards > 0 then
		-- Party bonus: +ShardBonusPerPartyMember per other party member nearby.
		local Party = self.Registry.PartyService
		local root = rootOf(player)
		if Party and root then
			local near = Party:GetMembersNear(player, root.Position, Balance.Loot.PartyShareRadius)
			if type(near) == "table" and #near > 1 then
				shards = math.floor(shards * (1 + Balance.Loot.ShardBonusPerPartyMember * (#near - 1)) + 0.5)
			end
		end
		self:_awardShards(player, shards, reason)
		result.Shards = shards
	end
	if (rolled.Cores or 0) > 0 then
		self:_awardCores(player, rolled.Cores, reason)
		result.Cores = rolled.Cores
	end
	for id, n in pairs(rolled.Materials or {}) do
		if n > 0 and Items.GetMaterial(id) then
			self:_addMaterial(player, id, n)
			result.Materials[id] = n
		end
	end

	if #result.Items > 0 or result.Shards > 0 or result.Cores > 0 or next(result.Materials) ~= nil then
		local pos = position or (rootOf(player) and (rootOf(player) :: BasePart).Position) or Vector3.zero
		Net.FireClient(player, "ChestOpened", { Pos = pos, Items = result.Items, Shards = result.Shards })
	end
	return result
end

function LootService:GiveRewardTable(player: Player, rewards, reason: string?)
	local given = {}
	if type(rewards) ~= "table" or not self:_profile(player) then
		return given
	end
	local why = reason or "Reward"
	self:_awardXP(player, tonumber(rewards.XP) or 0, why)
	self:_awardShards(player, tonumber(rewards.Shards) or 0, why)
	self:_awardCores(player, tonumber(rewards.Cores) or 0, why)
	if type(rewards.Materials) == "table" then
		for id, n in pairs(rewards.Materials) do
			if type(id) == "string" and type(n) == "number" then
				self:_addMaterial(player, id, n)
			end
		end
	end
	local I = self.Registry.InventoryService
	if I and type(rewards.Items) == "table" then
		for _, item in ipairs(rewards.Items) do
			if type(item) == "table" and Items.Get(item.Id) then
				local uid = I:GiveItem(player, item.Id, item.Rarity)
				if uid then
					local entry = I:GetEntry(player, uid)
					local rarity = (entry and entry.Rarity) or item.Rarity or "Common"
					table.insert(given, { Id = item.Id, Rarity = rarity, Uid = uid })
					self:_announceItem(player, item.Id, rarity, nil)
				end
			end
		end
	end
	return given
end

------------------------------------------------------------------------------------------
-- Chests
------------------------------------------------------------------------------------------

local function chestFolder(): Folder
	local f = workspace:FindFirstChild(CHEST_FOLDER)
	if f and f:IsA("Folder") then
		return f
	end
	local nf = Instance.new("Folder")
	nf.Name = CHEST_FOLDER
	nf.Parent = workspace
	return nf
end

local function chestPart(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, collide: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

function LootService:_buildChest(marker: BasePart)
	if chests[marker] then
		return
	end
	local tier = math.clamp(math.floor(tonumber(marker:GetAttribute("Tier")) or 1), 1, 4)
	local rarity = TIER_RARITY[tier]
	local rDef = Rarities.Get(rarity)
	local trim = rDef and rDef.Color or Color3.fromRGB(139, 92, 246)
	local glow = rDef and rDef.Glow or trim
	local folder = chestFolder()

	-- Ground under the marker (markers sit ~2 studs above the floor).
	local groundY = marker.Position.Y - 2
	local hit = workspace:Raycast(marker.Position + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), Targets.WorldRayParams({ folder }))
	if hit then
		groundY = hit.Position.Y
	end
	local _, yaw, _ = marker.CFrame:ToOrientation()
	local scale = 1 + (tier - 1) * 0.15
	local w, h, d = 4.2 * scale, 2.2 * scale, 2.8 * scale
	local base = CFrame.new(marker.Position.X, groundY, marker.Position.Z) * CFrame.Angles(0, yaw, 0)

	local model = Instance.new("Model")
	model.Name = "Chest_T" .. tier
	model:SetAttribute("Tier", tier)
	model:SetAttribute("Zone", marker:GetAttribute("Zone") or "")

	local body = chestPart(model, "Body", Vector3.new(w, h, d), base * CFrame.new(0, h / 2, 0), TIER_BODY[tier], Enum.Material.Metal, true)
	chestPart(model, "Foot", Vector3.new(w + 0.3, 0.3, d + 0.3), base * CFrame.new(0, 0.15, 0), trim, Enum.Material.DiamondPlate, true)
	chestPart(model, "BandL", Vector3.new(0.3, h + 0.05, d + 0.1), base * CFrame.new(-w / 2 + 0.5, h / 2, 0), trim, Enum.Material.Metal, false)
	chestPart(model, "BandR", Vector3.new(0.3, h + 0.05, d + 0.1), base * CFrame.new(w / 2 - 0.5, h / 2, 0), trim, Enum.Material.Metal, false)
	local seam = chestPart(model, "GlowSeam", Vector3.new(w - 0.2, 0.18, d + 0.08), base * CFrame.new(0, h - 0.12, 0), glow, Enum.Material.Neon, false)

	-- Lid pivots on the back edge (+Z side).
	local lidH = 0.9 * scale
	local hinge = base * CFrame.new(0, h, d / 2)
	local lidOffset = CFrame.new(0, lidH / 2, -d / 2)
	local lid = chestPart(model, "Lid", Vector3.new(w, lidH, d), hinge * lidOffset, TIER_BODY[tier], Enum.Material.Metal, true)
	local lidTrim = chestPart(model, "LidTrim", Vector3.new(w + 0.1, 0.2, d + 0.1), hinge * lidOffset * CFrame.new(0, lidH / 2, 0), trim, Enum.Material.Metal, false)
	local lock = chestPart(model, "Lock", Vector3.new(0.7, 0.8, 0.25), base * CFrame.new(0, h - 0.1, -d / 2 - 0.1), glow, Enum.Material.Neon, false)
	local core = chestPart(model, "Core", Vector3.new(0.8, 0.8, 0.8), base * CFrame.new(0, h + lidH + 0.6, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), glow, Enum.Material.Neon, false)
	core.Transparency = 0.25

	local light = Instance.new("PointLight")
	light.Color = glow
	light.Brightness = 0.8 + tier * 0.45
	light.Range = 8 + tier * 3
	light.Shadows = false
	light.Parent = core
	if rDef and (rDef.ParticleRate or 0) > 0 and tier >= 2 then
		local e = Instance.new("ParticleEmitter")
		e.Name = "RaritySparkle"
		e.Color = ColorSequence.new(glow, Color3.new(1, 1, 1))
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, rDef.ParticleSize or 0.2), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Speed = NumberRange.new(0.6, 1.8)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = rDef.ParticleRate
		e.Parent = seam
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OpenPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = TIER_NAME[tier]
	prompt.HoldDuration = Balance.Loot.ChestOpenTime
	prompt.MaxActivationDistance = Balance.Loot.ChestPromptDistance
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder

	local state = {
		Marker = marker,
		Model = model,
		Tier = tier,
		Position = body.Position,
		Hinge = hinge,
		Lid = lid,
		LidTrim = lidTrim,
		LidOffset = lidOffset,
		LidH = lidH,
		Lock = lock,
		Cooldowns = {} :: { [number]: number },
		Animating = false,
	}
	chests[marker] = state
	prompt.Triggered:Connect(function(player)
		self:_openChest(player, state)
	end)
	marker.Destroying:Connect(function()
		chests[marker] = nil
		model:Destroy()
	end)
end

function LootService:_animateChest(state)
	if state.Animating then
		return
	end
	state.Animating = true
	local openCF = state.Hinge * CFrame.Angles(math.rad(75), 0, 0)
	local info = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(state.Lid, info, { CFrame = openCF * state.LidOffset }):Play()
	TweenService:Create(state.LidTrim, info, { CFrame = openCF * state.LidOffset * CFrame.new(0, state.LidH / 2, 0) }):Play()
	local rDef = Rarities.Get(TIER_RARITY[state.Tier])
	Feedback.Burst(state.Position + Vector3.new(0, 2, 0), rDef and rDef.Glow or Color3.fromRGB(139, 92, 246), 4 + state.Tier, 16 + state.Tier * 6)
	task.delay(2.5, function()
		if state.Lid.Parent then
			local close = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(state.Lid, close, { CFrame = state.Hinge * state.LidOffset }):Play()
			TweenService:Create(state.LidTrim, close, { CFrame = state.Hinge * state.LidOffset * CFrame.new(0, state.LidH / 2, 0) }):Play()
		end
		task.wait(0.45)
		state.Animating = false
	end)
end

function LootService:_openChest(player: Player, state)
	local alive, _, _, root = Net.IsAlive(player)
	if not alive or not root or not state.Model.Parent then
		return
	end
	if (root.Position - state.Position).Magnitude > Balance.Loot.ChestPromptDistance + 6 then
		return
	end
	local profile = self:_profile(player)
	if not profile then
		return
	end
	local now = os.time()
	local readyAt = state.Cooldowns[player.UserId]
	if readyAt and now < readyAt then
		Feedback.Notify(player, "This cache is recharging for you: " .. Util.FormatTime(readyAt - now), "Info")
		Feedback.PlaySound("Error", root)
		return
	end
	state.Cooldowns[player.UserId] = now + (Balance.Loot.ChestRespawn[state.Tier] or 300)

	Feedback.PlaySound("ChestOpen", state.Model.PrimaryPart or root)
	self:_animateChest(state)
	self:RollDrop(player, "chest_" .. state.Tier, state.Position + Vector3.new(0, 2, 0))

	profile.Counters.ChestsOpened = (profile.Counters.ChestsOpened or 0) + 1
	self:_sync(player, "Counters")
	self:_track(player, "OpenChest", "chest_" .. state.Tier, 1)
end

------------------------------------------------------------------------------------------
-- Resource nodes
------------------------------------------------------------------------------------------

local function resourceGroup(node: BasePart): { BasePart }
	local parent = node.Parent
	if parent and parent:IsA("Model") and parent.PrimaryPart == node then
		local list = {}
		for _, d in ipairs(parent:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(list, d)
			end
		end
		return list
	end
	return { node }
end

function LootService:_registerResource(node: Instance)
	if not node:IsA("BasePart") or resources[node] then
		return
	end
	local matId = node:GetAttribute("Material")
	local mat = Items.GetMaterial(matId)
	if not mat then
		return
	end
	local state = {
		Node = node,
		MaterialId = mat.Id,
		Active = true,
		Hits = {} :: { [Player]: number },
		LastHit = {} :: { [Player]: number },
		Saved = {},
	}
	resources[node] = state
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HarvestPrompt"
	prompt.ActionText = "Harvest"
	prompt.ObjectText = mat.Name
	prompt.HoldDuration = Balance.Loot.ResourceHits * 0.6
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = node
	state.Prompt = prompt
	prompt.Triggered:Connect(function(player)
		local alive, _, _, root = Net.IsAlive(player)
		if alive and root and state.Active and (root.Position - node.Position).Magnitude <= 16 then
			self:_harvest(player, state)
		end
	end)
	node.Destroying:Connect(function()
		resources[node] = nil
	end)
end

function LootService:_setResourceVisible(state, visible: boolean)
	if visible then
		for part, saved in pairs(state.Saved) do
			if part.Parent then
				part.Transparency = saved.Transparency
				part.CanCollide = saved.CanCollide
				part.CanQuery = saved.CanQuery
			end
		end
		table.clear(state.Saved)
	else
		for _, part in ipairs(resourceGroup(state.Node)) do
			state.Saved[part] = { Transparency = part.Transparency, CanCollide = part.CanCollide, CanQuery = part.CanQuery }
			part.Transparency = 1
			part.CanCollide = false
			part.CanQuery = false
		end
	end
	for _, part in ipairs(resourceGroup(state.Node)) do
		for _, d in ipairs(part:GetChildren()) do
			if d:IsA("Light") or d:IsA("ParticleEmitter") then
				d.Enabled = visible
			end
		end
	end
	if state.Prompt then
		state.Prompt.Enabled = visible
	end
end

function LootService:_harvest(player: Player, state)
	if not state.Active then
		return
	end
	state.Active = false
	table.clear(state.Hits)
	table.clear(state.LastHit)
	local mat = Items.GetMaterial(state.MaterialId)
	local amount = math.max(1, math.floor(Util.RandomRange(Balance.Loot.ResourceYield) + 0.5))
	local pos = state.Node.Position
	self:_addMaterial(player, state.MaterialId, amount)
	Feedback.PlaySound("ResourceBreak", pos)
	Feedback.Burst(pos, (mat and mat.Color) or Color3.fromRGB(139, 92, 246), 5, 20)
	Net.FireClient(player, "Interact", {
		Kind = "Resource",
		Text = string.format("+%d %s", amount, (mat and mat.Name) or state.MaterialId),
		Pos = pos,
	})
	self:_setResourceVisible(state, false)
	task.delay(Balance.Loot.ResourceRespawn, function()
		if resources[state.Node] == state and state.Node.Parent then
			self:_setResourceVisible(state, true)
			state.Active = true
		end
	end)
end

function LootService:HitResource(player: Player, part: Instance?)
	if not player or not part then
		return
	end
	local node: Instance? = part
	local state = nil
	while node and node ~= workspace do
		state = resources[node]
		if state then
			break
		end
		if node:IsA("Model") and node.PrimaryPart and resources[node.PrimaryPart] then
			state = resources[node.PrimaryPart]
			break
		end
		node = node.Parent
	end
	if not state or not state.Active then
		return
	end
	local alive, _, _, root = Net.IsAlive(player)
	if not alive or not root or (root.Position - state.Node.Position).Magnitude > RESOURCE_HIT_RANGE then
		return
	end
	local now = os.clock()
	if now - (state.LastHit[player] or 0) < RESOURCE_HIT_INTERVAL then
		return
	end
	state.LastHit[player] = now
	local hits = (state.Hits[player] or 0) + 1
	state.Hits[player] = hits
	if hits >= Balance.Loot.ResourceHits then
		self:_harvest(player, state)
	else
		local mat = Items.GetMaterial(state.MaterialId)
		Feedback.PlaySound("ResourceHit", state.Node.Position)
		Net.FireClient(player, "Interact", {
			Kind = "Resource",
			Text = string.format("%s %d/%d", (mat and mat.Name) or state.MaterialId, hits, Balance.Loot.ResourceHits),
			Pos = state.Node.Position,
		})
	end
end

------------------------------------------------------------------------------------------
-- Secret areas
------------------------------------------------------------------------------------------

function LootService:_onSecretTouched(area: BasePart, hit: BasePart)
	local player = playerFromHit(hit)
	if not player then
		return
	end
	local secretId = area:GetAttribute("SecretId")
	if type(secretId) ~= "string" or secretId == "" then
		return
	end
	local deb = secretDebounce[player]
	if not deb then
		deb = {}
		secretDebounce[player] = deb
	end
	local now = os.clock()
	if (deb[secretId] or 0) > now then
		return
	end
	deb[secretId] = now + 2
	local profile = self:_profile(player)
	if not profile or not Net.IsAlive(player) then
		return
	end
	local key = "secret:" .. secretId
	if profile.Discovered[key] then
		return
	end
	profile.Discovered[key] = true
	self:_sync(player, "Discovered")

	local D = Balance.Discovery
	local why = "Secret:" .. secretId
	self:_awardXP(player, D.SecretXP, why)
	self:_awardShards(player, D.SecretShards, why)
	self:_awardCores(player, D.SecretCores, why)
	self:RollDrop(player, "secret", area.Position)

	Net.FireClient(player, "Interact", { Kind = "Secret", Text = "Secret found: " .. prettyId(secretId), Pos = area.Position })
	local root = rootOf(player)
	if root then
		Feedback.PlaySound("SecretFound", root)
	end
	Feedback.Pillar(area.Position, Color3.fromRGB(34, 211, 238), 30, 3, "SECRET FOUND")
	self:_track(player, "Discover", key, 1)
end

------------------------------------------------------------------------------------------
-- Zone discovery
------------------------------------------------------------------------------------------

local function zoneAt(pos: Vector3): string
	local best, bestVolume = nil, math.huge
	for _, inst in ipairs(CollectionService:GetTagged("ZoneVolume")) do
		if inst:IsA("BasePart") then
			local zone = inst:GetAttribute("Zone")
			if type(zone) == "string" then
				local lp = inst.CFrame:PointToObjectSpace(pos)
				local half = inst.Size * 0.5
				if math.abs(lp.X) <= half.X and math.abs(lp.Y) <= half.Y and math.abs(lp.Z) <= half.Z then
					local vol = inst.Size.X * inst.Size.Y * inst.Size.Z
					if vol < bestVolume then
						best, bestVolume = zone, vol
					end
				end
			end
		end
	end
	return best or Zones.FromPosition(pos)
end

function LootService:GetZone(player: Player): string
	return playerZones[player] or "wilds"
end

function LootService:_discoverZone(player: Player, zoneId: string, pos: Vector3)
	local def = Zones.Get(zoneId)
	if not def or not def.Discoverable then
		return
	end
	local profile = self:_profile(player)
	if not profile or profile.Discovered[zoneId] then
		return
	end
	profile.Discovered[zoneId] = true
	self:_sync(player, "Discovered")
	local D = Balance.Discovery
	local recommended = (def.RecommendedLevel and def.RecommendedLevel.Min) or 1
	local why = "Discover:" .. zoneId
	self:_awardXP(player, D.ZoneXP + D.ZoneXPPerLevel * recommended, why)
	self:_awardShards(player, D.ZoneShards, why)
	Net.FireClient(player, "Interact", { Kind = "Discover", Text = def.Name, Pos = pos })
	local root = rootOf(player)
	if root then
		Feedback.PlaySound("Discover", root)
	end
	self:_track(player, "Discover", zoneId, 1)
end

function LootService:_discoveryTick()
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		if root and self:_profile(player) then
			local pos = root.Position
			local zone = zoneAt(pos)
			if playerZones[player] ~= zone then
				playerZones[player] = zone
				player:SetAttribute("Zone", zone)
			end
			self:_discoverZone(player, zone, pos)
		end
	end
end

------------------------------------------------------------------------------------------
-- Helix Labs lift
------------------------------------------------------------------------------------------

function LootService:_onLabTouched(marker: BasePart, hit: BasePart)
	local player = playerFromHit(hit)
	if not player then
		return
	end
	local now = os.clock()
	if (labDebounce[player] or 0) > now then
		return
	end
	local alive, character, _, root = Net.IsAlive(player)
	if not alive or not character or not root then
		return
	end
	local exit = marker:GetAttribute("Exit")
	if typeof(exit) ~= "Vector3" then
		local dir = marker:GetAttribute("Direction")
		exit = LAB_FALLBACK[if dir == "Up" then "Up" else "Down"]
	end
	labDebounce[player] = now + LAB_DEBOUNCE
	local target = exit :: Vector3
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(CFrame.lookAt(target + Vector3.new(0, 3, 0), target + Vector3.new(0, 3, 0) + flat.Unit))
	Feedback.PlaySound("Portal", root)
	Feedback.Burst(target + Vector3.new(0, 2, 0), Color3.fromRGB(34, 211, 238), 6, 20)
	local dir = marker:GetAttribute("Direction")
	Feedback.Notify(player, if dir == "Up" then "Ascending to the surface" else "Descending into Helix Labs", "Info", nil, 2.5)
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function LootService:Init(registry)
	self.Registry = registry
end

function LootService:_watchTag(tag: string, fn: (Instance) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
		task.defer(fn, inst)
	end)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		fn(inst)
	end
end

function LootService:Start()
	self:_watchTag("ChestSpawn", function(inst)
		if inst:IsA("BasePart") and inst:IsDescendantOf(workspace) then
			self:_buildChest(inst)
		end
	end)
	self:_watchTag("ResourceNode", function(inst)
		if inst:IsDescendantOf(workspace) then
			self:_registerResource(inst)
		end
	end)
	self:_watchTag("SecretArea", function(inst)
		if inst:IsA("BasePart") then
			inst.CanTouch = true
			inst.Touched:Connect(function(hit)
				self:_onSecretTouched(inst, hit)
			end)
		end
	end)
	self:_watchTag("LabEntrance", function(inst)
		if inst:IsA("BasePart") then
			inst.CanTouch = true
			inst.Touched:Connect(function(hit)
				self:_onLabTouched(inst, hit)
			end)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		secretDebounce[player] = nil
		labDebounce[player] = nil
		playerZones[player] = nil
		for _, state in pairs(resources) do
			state.Hits[player] = nil
			state.LastHit[player] = nil
		end
	end)

	task.spawn(function()
		while true do
			task.wait(DISCOVERY_RATE)
			local ok, err = pcall(self._discoveryTick, self)
			if not ok then
				warn("[LootService] discovery tick error: " .. tostring(err))
			end
		end
	end)
end

return LootService
