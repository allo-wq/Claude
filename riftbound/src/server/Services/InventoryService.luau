--[[
	InventoryService (group P, Priority 10)
	Owns profile.Inventory / profile.Equipped and the InventoryAction remote.

	Public API (docs/SERVER_API.md):
	  GiveItem(player, itemId, rarity?) -> uid?     rolls rarity when nil (player LootLuck); when the
	                                                 bag is full and Balance.Loot.FullInventoryShardConversion
	                                                 is on, salvages the item into shards and returns nil
	  RemoveItem(player, uid) -> entry?              unequips first
	  GetEquipped(player, slot) -> (def, entry)?     slot "Weapon"/"Armor"/"Trinket"
	  HasSpace(player, n?) -> boolean
	  GetEntry(player, uid) -> entry?
	  RefreshGear(player)                            rebuilds the visible gear on the character

	Visible gear (CONFIG_REFERENCE Items Visual spec): folder `RiftGear` in the character holding
	  RiftWeapon (Model)        weapon parts welded to RightHand ("Right Arm" on R6) with
	                            hand.CFrame * CFrame.new(0, -hand.Size.Y/2, 0) * Offset(GripOffset) * Offset(part.Offset)
	                            first part holds Attachments TrailBottom/TrailTop (+ Muzzle) and the
	                            Trail "SwingTrail" (Enabled = false; the client enables it during swings)
	  RiftWeaponLeft (Model)    Dual weapons (Gauntlets) mirrored onto LeftHand, same children
	  RiftArmor (Model)         armor parts welded to their R15 body part (R6 fallback via CharacterUtil)
	  RiftTrinket (Model)       small charm on the right hip
	Glow-role parts use the rarity glow from Rare upwards; rarity PointLight / sparkles per Config.Rarities.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Items = require(Config:WaitForChild("Items"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Balance = require(Config:WaitForChild("Balance"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local CharacterUtil = require(Modules:WaitForChild("Progression"):WaitForChild("CharacterUtil"))
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local InventoryService = {
	Name = "InventoryService",
	Priority = 10,
}

local SLOTS = { "Weapon", "Armor", "Trinket" }
local GEAR_FOLDER = "RiftGear"

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function InventoryService:_profile(player: Player)
	local D = self.Registry and self.Registry.DataService
	if not D then
		return nil
	end
	return D:GetProfile(player)
end

function InventoryService:_sync(player: Player, ...)
	local D = self.Registry.DataService
	if not D then
		return
	end
	D:MarkDirty(player)
	for _, key in ipairs({ ... }) do
		D:Sync(player, key)
	end
end

function InventoryService:_level(player: Player, profile): number
	local P = self.Registry.ProgressionService
	if P then
		local lvl = P:GetLevel(player)
		if type(lvl) == "number" then
			return lvl
		end
	end
	return (profile and profile.Level) or 1
end

function InventoryService:_luck(player: Player): number
	local S = self.Registry.StatsService
	if S then
		local stats = S:GetCombatStats(player)
		if stats and type(stats.LootLuck) == "number" then
			return stats.LootLuck
		end
	end
	return 0
end

local function sound(player: Player, name: string)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		Feedback.PlaySound(name, root)
	end
end

local function rarityName(rarity: string): string
	local r = Rarities.Get(rarity)
	return r and r.Name or rarity
end

local function itemLabel(def, entry): string
	local s = rarityName(entry.Rarity) .. " " .. def.Name
	if (entry.Upgrade or 0) > 0 then
		s ..= " +" .. tostring(entry.Upgrade)
	end
	return s
end

local function countInventory(profile): number
	return Util.Count(profile.Inventory)
end

local function slotOf(profile, uid: string): string?
	for _, slot in ipairs(SLOTS) do
		if profile.Equipped[slot] == uid then
			return slot
		end
	end
	return nil
end

-- Atomic shard/material spend through ProgressionService, with a local fallback.
function InventoryService:_spend(player: Player, profile, price): boolean
	local P = self.Registry.ProgressionService
	if P then
		return P:SpendCurrency(player, price) == true
	end
	local shards = price.Shards or 0
	local cores = price.Cores or 0
	if (profile.Shards or 0) < shards or (profile.Cores or 0) < cores then
		return false
	end
	for id, n in pairs(price.Materials or {}) do
		if (profile.Materials[id] or 0) < n then
			return false
		end
	end
	profile.Shards -= shards
	profile.Cores -= cores
	for id, n in pairs(price.Materials or {}) do
		profile.Materials[id] -= n
	end
	self:_sync(player, "Currency", "Materials")
	return true
end

function InventoryService:_awardShards(player: Player, profile, n: number, reason: string)
	if n <= 0 then
		return
	end
	local P = self.Registry.ProgressionService
	if P then
		P:AwardShards(player, n, reason)
	else
		profile.Shards = math.min(Balance.Economy.MaxShards, (profile.Shards or 0) + n)
		self:_sync(player, "Currency")
	end
end

function InventoryService:_addMaterial(player: Player, profile, id: string, n: number)
	if n <= 0 then
		return
	end
	local P = self.Registry.ProgressionService
	if P then
		P:AddMaterial(player, id, n)
	else
		local mat = Items.GetMaterial(id)
		local cap = math.min(Balance.Economy.MaxMaterialStack, (mat and mat.MaxStack) or Balance.Economy.MaxMaterialStack)
		profile.Materials[id] = math.min(cap, (profile.Materials[id] or 0) + n)
		self:_sync(player, "Materials")
	end
end

------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------

function InventoryService:HasSpace(player: Player, n: number?): boolean
	local profile = self:_profile(player)
	if not profile then
		return false
	end
	return countInventory(profile) + (n or 1) <= Balance.Inventory.Size
end

function InventoryService:GetEntry(player: Player, uid: string)
	local profile = self:_profile(player)
	if not profile or type(uid) ~= "string" then
		return nil
	end
	return profile.Inventory[uid]
end

function InventoryService:GetEquipped(player: Player, slot: string)
	local profile = self:_profile(player)
	if not profile or type(slot) ~= "string" then
		return nil
	end
	local uid = profile.Equipped[slot]
	if type(uid) ~= "string" or uid == "" then
		return nil
	end
	local entry = profile.Inventory[uid]
	if not entry then
		return nil
	end
	local def = Items.Get(entry.Id)
	if not def then
		return nil
	end
	return def, entry
end

function InventoryService:GiveItem(player: Player, itemId: string, rarity: string?): string?
	local profile = self:_profile(player)
	local def = Items.Get(itemId)
	if not profile or not def then
		return nil
	end
	local r: string
	if type(rarity) == "string" and Rarities.Get(rarity) then
		r = Rarities.Clamp(rarity, def.Rarities[1], def.Rarities[#def.Rarities])
	else
		r = Formulas.RollItemRarity(def, nil, nil, self:_luck(player))
	end
	if countInventory(profile) >= Balance.Inventory.Size then
		if Balance.Loot.FullInventoryShardConversion then
			local shards = Formulas.SalvageValue(def, r, 0)
			self:_awardShards(player, profile, shards, "InventoryFull")
			Feedback.Notify(player, string.format("Inventory full: %s %s salvaged for %s shards", rarityName(r), def.Name, Util.FormatNumber(shards)), "Warning")
		else
			Feedback.Notify(player, string.format("Inventory full: %s %s was lost", rarityName(r), def.Name), "Warning")
		end
		return nil
	end
	local uid = Util.NewUid()
	while profile.Inventory[uid] do
		uid = Util.NewUid()
	end
	profile.Inventory[uid] = { Id = def.Id, Rarity = r, Upgrade = 0, Locked = false }
	self:_sync(player, "Inventory")
	return uid
end

function InventoryService:RemoveItem(player: Player, uid: string)
	local profile = self:_profile(player)
	if not profile or type(uid) ~= "string" then
		return nil
	end
	local entry = profile.Inventory[uid]
	if not entry then
		return nil
	end
	local slot = slotOf(profile, uid)
	if slot then
		profile.Equipped[slot] = ""
	end
	profile.Inventory[uid] = nil
	self:_sync(player, "Inventory")
	if slot then
		self:_afterEquipChange(player)
	end
	return entry
end

------------------------------------------------------------------------------------------
-- Gear visuals
------------------------------------------------------------------------------------------

local function mirrorX(cf: CFrame): CFrame
	-- Reflect across the hand's YZ plane: M * cf * M with M = diag(-1, 1, 1).
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local function addRarityFX(part: BasePart, rarity: string, glow: Color3)
	local r = Rarities.Get(rarity)
	if not r then
		return
	end
	if (r.LightBrightness or 0) > 0 and (r.LightRange or 0) > 0 then
		local light = Instance.new("PointLight")
		light.Name = "RarityLight"
		light.Color = glow
		light.Brightness = r.LightBrightness
		light.Range = r.LightRange
		light.Shadows = false
		light.Parent = part
	end
	if (r.ParticleRate or 0) > 0 then
		local e = Instance.new("ParticleEmitter")
		e.Name = "RaritySparkle"
		e.Color = ColorSequence.new(glow, Color3.new(1, 1, 1))
		e.LightEmission = 1
		e.LightInfluence = 0
		local size = r.ParticleSize or 0.2
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(0.5, 1.5)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = r.ParticleRate
		e.Parent = part
	end
end

local function makePart(spec, color: Color3, material: Enum.Material?): BasePart
	local p = Util.NewShapePart(spec.Shape or "Block")
	p.Name = spec.Name or "Part"
	p.Size = spec.Size
	p.Color = color
	p.Material = material or spec.Material or Enum.Material.SmoothPlastic
	p.Transparency = spec.Transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	CharacterUtil.Cosmetic(p)
	return p
end

local function buildWeaponModel(def, entry, hand: BasePart, mirrored: boolean, modelName: string): Model?
	local visual = def.Visual
	if not visual or not visual.Parts or #visual.Parts == 0 then
		return nil
	end
	local rarity = entry.Rarity
	local rDef = Rarities.Get(rarity)
	local useRarityGlow = Rarities.Index(rarity) >= 3
	local glowColor = if useRarityGlow and rDef then rDef.Glow else def.Colors.Glow
	local model = Instance.new("Model")
	model.Name = modelName
	model:SetAttribute("ItemId", def.Id)
	model:SetAttribute("Rarity", rarity)
	local base = CFrame.new(0, -hand.Size.Y / 2, 0) * Util.OffsetToCFrame(def.GripOffset)
	local firstPart: BasePart? = nil
	local firstOffset = CFrame.identity
	local glowPart: BasePart? = nil
	for _, spec in ipairs(visual.Parts) do
		local color = def.Colors[spec.Role] or def.Colors.Primary
		if spec.Role == "Glow" then
			color = glowColor
		end
		local p = makePart(spec, color, nil)
		local partOffset = Util.OffsetToCFrame(spec.Offset)
		local c0 = base * partOffset
		if mirrored then
			c0 = mirrorX(c0)
		end
		p.Parent = model
		CharacterUtil.Weld(hand, p, c0)
		if not firstPart then
			firstPart = p
			firstOffset = partOffset
		end
		if not glowPart and spec.Role == "Glow" then
			glowPart = p
		end
	end
	local first = firstPart :: BasePart
	model.PrimaryPart = first
	-- Trail / muzzle attachments live in the first part, positioned in grip (model) space.
	local function attach(name: string, pos: { number })
		local a = Instance.new("Attachment")
		a.Name = name
		if mirrored then
			-- mirror(A * B) = mirror(A) * mirror(B), so work in mirrored grip space
			a.CFrame = mirrorX(firstOffset):Inverse() * CFrame.new(-pos[1], pos[2], pos[3])
		else
			a.CFrame = firstOffset:Inverse() * CFrame.new(pos[1], pos[2], pos[3])
		end
		a.Parent = first
		return a
	end
	local trail = visual.Trail or { Bottom = { 0, 0, 0 }, Top = { 0, 2, 0 } }
	local a0 = attach("TrailBottom", trail.Bottom)
	local a1 = attach("TrailTop", trail.Top)
	if visual.Muzzle then
		attach("Muzzle", visual.Muzzle)
	end
	local t = Instance.new("Trail")
	t.Name = "SwingTrail"
	t.Attachment0 = a0
	t.Attachment1 = a1
	t.Color = ColorSequence.new(glowColor, def.Colors.Accent or glowColor)
	t.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	t.Lifetime = 0.2
	t.MinLength = 0.05
	t.LightEmission = 1
	t.LightInfluence = 0
	t.FaceCamera = false
	t.Enabled = false
	t.Parent = first
	addRarityFX(glowPart or first, rarity, glowColor)
	return model
end

local ARMOR_ROLE = { Primary = "Tint", Accent = "Accent", Glow = "Glow" }

local function buildArmorModel(character: Model, def, entry): Model?
	local visual = def.Visual
	if not visual or not visual.Parts then
		return nil
	end
	local rarity = entry.Rarity
	local rDef = Rarities.Get(rarity)
	local glowColor = if Rarities.Index(rarity) >= 3 and rDef then rDef.Glow else visual.Glow
	local model = Instance.new("Model")
	model.Name = "RiftArmor"
	model:SetAttribute("ItemId", def.Id)
	model:SetAttribute("Rarity", rarity)
	local glowPart: BasePart? = nil
	for _, spec in ipairs(visual.Parts) do
		local bodyPart = CharacterUtil.GetPart(character, spec.Attach)
		if bodyPart then
			local key = ARMOR_ROLE[spec.Role] or "Tint"
			local color = if spec.Role == "Glow" then glowColor else (visual[key] or visual.Tint)
			local p = makePart(spec, color, spec.Material or visual.Material)
			p.Name = (spec.Attach or "Armor") .. "_" .. (spec.Role or "Part")
			p.Parent = model
			CharacterUtil.Weld(bodyPart, p, Util.OffsetToCFrame(spec.Offset))
			if not glowPart and spec.Role == "Glow" then
				glowPart = p
			end
		end
	end
	if #model:GetChildren() == 0 then
		model:Destroy()
		return nil
	end
	if glowPart then
		addRarityFX(glowPart, rarity, glowColor)
	end
	return model
end

local function buildTrinketModel(character: Model, def, entry): Model?
	local visual = def.Visual or {}
	local isR15 = CharacterUtil.IsR15(character)
	local attachTo = CharacterUtil.GetPart(character, "LowerTorso")
	if not attachTo then
		return nil
	end
	local rarity = entry.Rarity
	local rDef = Rarities.Get(rarity)
	local color = visual.Color or (rDef and rDef.Color) or Color3.new(1, 1, 1)
	local glow = (rDef and rDef.Glow) or color
	local model = Instance.new("Model")
	model.Name = "RiftTrinket"
	model:SetAttribute("ItemId", def.Id)
	model:SetAttribute("Rarity", rarity)
	local hip = if isR15 then CFrame.new(attachTo.Size.X / 2 + 0.05, -0.05, -0.2) else CFrame.new(attachTo.Size.X / 2 + 0.05, -0.75, -0.2)
	local chain = makePart({ Name = "Chain", Shape = "Block", Size = Vector3.new(0.08, 0.45, 0.08) }, Color3.fromRGB(148, 163, 184), Enum.Material.Metal)
	chain.Parent = model
	CharacterUtil.Weld(attachTo, chain, hip * CFrame.new(0, -0.1, 0))
	local charm = makePart({ Name = "Charm", Shape = visual.Shape or "Ball", Size = Vector3.new(0.42, 0.42, 0.42) }, color, Enum.Material.Neon)
	charm.Parent = model
	CharacterUtil.Weld(attachTo, charm, hip * CFrame.new(0, -0.45, 0) * CFrame.Angles(0, math.rad(45), 0))
	local rim = makePart({ Name = "Rim", Shape = "Cylinder", Size = Vector3.new(0.1, 0.55, 0.55) }, glow, Enum.Material.Metal)
	rim.Parent = model
	CharacterUtil.Weld(attachTo, rim, hip * CFrame.new(0, -0.45, 0) * CFrame.Angles(0, math.rad(90), 0))
	addRarityFX(charm, rarity, glow)
	return model
end

function InventoryService:RefreshGear(player: Player)
	local character = player.Character
	if not character or not character.Parent then
		return
	end
	local profile = self:_profile(player)
	if not profile then
		return
	end
	local old = character:FindFirstChild(GEAR_FOLDER)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = GEAR_FOLDER

	local wDef, wEntry = self:GetEquipped(player, "Weapon")
	if wDef and wEntry and wDef.Slot == "Weapon" then
		local right = CharacterUtil.GetHand(character, "Right")
		if right then
			local m = buildWeaponModel(wDef, wEntry, right, false, "RiftWeapon")
			if m then
				m.Parent = folder
			end
		end
		if wDef.Dual then
			local left = CharacterUtil.GetHand(character, "Left")
			if left then
				local m = buildWeaponModel(wDef, wEntry, left, true, "RiftWeaponLeft")
				if m then
					m.Parent = folder
				end
			end
		end
	end
	local aDef, aEntry = self:GetEquipped(player, "Armor")
	if aDef and aEntry and aDef.Slot == "Armor" then
		local m = buildArmorModel(character, aDef, aEntry)
		if m then
			m.Parent = folder
		end
	end
	local tDef, tEntry = self:GetEquipped(player, "Trinket")
	if tDef and tEntry and tDef.Slot == "Trinket" then
		local m = buildTrinketModel(character, tDef, tEntry)
		if m then
			m.Parent = folder
		end
	end
	folder.Parent = character
	character:SetAttribute("WeaponId", if wDef then wDef.Id else "")
end

function InventoryService:_afterEquipChange(player: Player)
	local S = self.Registry.StatsService
	if S then
		S:Refresh(player)
	end
	self:RefreshGear(player)
end

function InventoryService:_onCharacter(player: Player, character: Model)
	local D = self.Registry.DataService
	if D then
		D:WaitForProfile(player, 30)
	end
	CharacterUtil.WaitForPart(character, "RightHand", 10)
	CharacterUtil.WaitForPart(character, "LowerTorso", 5)
	if player.Character ~= character or not character.Parent then
		return
	end
	self:RefreshGear(player)
end

------------------------------------------------------------------------------------------
-- InventoryAction
------------------------------------------------------------------------------------------

function InventoryService:_equip(player: Player, profile, uid: string)
	local entry = profile.Inventory[uid]
	local def = entry and Items.Get(entry.Id)
	if not entry or not def then
		return
	end
	local level = self:_level(player, profile)
	if level < (def.MinLevel or 1) then
		Feedback.Notify(player, string.format("Requires level %d to equip %s", def.MinLevel, def.Name), "Warning")
		sound(player, "Error")
		return
	end
	if profile.Equipped[def.Slot] == uid then
		return
	end
	profile.Equipped[def.Slot] = uid
	self:_sync(player, "Inventory")
	self:_afterEquipChange(player)
	sound(player, if def.Slot == "Weapon" then "Unsheath" else "Equip")
end

function InventoryService:_unequip(player: Player, profile, uid: string)
	local slot = slotOf(profile, uid)
	if not slot then
		return
	end
	profile.Equipped[slot] = ""
	self:_sync(player, "Inventory")
	self:_afterEquipChange(player)
	sound(player, "Equip")
end

function InventoryService:_salvage(player: Player, profile, uid: string)
	local entry = profile.Inventory[uid]
	local def = entry and Items.Get(entry.Id)
	if not entry or not def then
		return
	end
	if entry.Locked then
		Feedback.Notify(player, "That item is locked. Unlock it before salvaging.", "Warning")
		sound(player, "Error")
		return
	end
	if slotOf(profile, uid) then
		Feedback.Notify(player, "Unequip the item before salvaging it.", "Warning")
		sound(player, "Error")
		return
	end
	local shards, materials = Formulas.SalvageValue(def, entry.Rarity, entry.Upgrade)
	profile.Inventory[uid] = nil
	self:_sync(player, "Inventory")
	self:_awardShards(player, profile, shards, "Salvage")
	for id, n in pairs(materials) do
		if Items.GetMaterial(id) then
			self:_addMaterial(player, profile, id, n)
		end
	end
	Feedback.Notify(player, string.format("Salvaged %s for %s shards", itemLabel(def, entry), Util.FormatNumber(shards)), "Success")
	sound(player, "Salvage")
end

function InventoryService:_lock(player: Player, profile, uid: string)
	local entry = profile.Inventory[uid]
	if not entry then
		return
	end
	entry.Locked = not entry.Locked
	self:_sync(player, "Inventory")
	sound(player, "UIClick")
end

function InventoryService:_upgrade(player: Player, profile, uid: string)
	local entry = profile.Inventory[uid]
	local def = entry and Items.Get(entry.Id)
	if not entry or not def then
		return
	end
	local cost = Formulas.UpgradeCost(def, entry.Rarity, entry.Upgrade)
	if not cost then
		Feedback.Notify(player, def.Name .. " is already at max upgrade.", "Warning")
		sound(player, "UpgradeFail")
		return
	end
	local price = { Shards = cost.Shards, Cores = 0, Materials = cost.Materials }
	if not self:_spend(player, profile, price) then
		local parts = { Util.FormatNumber(cost.Shards) .. " shards" }
		for id, n in pairs(cost.Materials) do
			local mat = Items.GetMaterial(id)
			table.insert(parts, string.format("%d %s", n, mat and mat.Name or id))
		end
		Feedback.Notify(player, "Not enough resources. Upgrade needs " .. table.concat(parts, ", "), "Warning")
		sound(player, "UpgradeFail")
		return
	end
	-- Entry may have been removed while spending yielded (it does not, but stay safe).
	if profile.Inventory[uid] ~= entry then
		return
	end
	entry.Upgrade = (entry.Upgrade or 0) + 1
	self:_sync(player, "Inventory")
	if slotOf(profile, uid) then
		local S = self.Registry.StatsService
		if S then
			S:Refresh(player)
		end
	end
	Feedback.Notify(player, "Upgraded " .. itemLabel(def, entry), "Success", entry.Rarity)
	sound(player, "Upgrade")
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local r = Rarities.Get(entry.Rarity)
		Feedback.Burst(root.Position, r and r.Glow or Color3.fromRGB(139, 92, 246), 5, 18)
	end
end

function InventoryService:_onAction(player: Player, action: string, uid: string)
	local profile = self:_profile(player)
	if not profile then
		return
	end
	if action ~= "Unequip" and not profile.Inventory[uid] then
		return
	end
	if action == "Equip" then
		self:_equip(player, profile, uid)
	elseif action == "Unequip" then
		self:_unequip(player, profile, uid)
	elseif action == "Salvage" then
		self:_salvage(player, profile, uid)
	elseif action == "Lock" then
		self:_lock(player, profile, uid)
	elseif action == "Upgrade" then
		self:_upgrade(player, profile, uid)
	end
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function InventoryService:Init(registry)
	self.Registry = registry
end

function InventoryService:Start()
	Net.OnServer("InventoryAction", function(player, action, uid)
		self:_onAction(player, action, uid)
	end, { Net.V.OneOf(Net.Actions.InventoryAction), Net.V.String(Balance.Validation.MaxUidLength) })

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			self:_onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(function()
				self:_onCharacter(player, player.Character :: Model)
			end)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in ipairs(Players:GetPlayers()) do
		onPlayer(p)
	end

	local D = self.Registry.DataService
	if D then
		D:OnProfileLoaded(function(player)
			if player.Character then
				self:RefreshGear(player)
			end
		end)
	end
end

return InventoryService
