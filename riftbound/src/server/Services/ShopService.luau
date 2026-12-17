--[[
	ShopService (group P, Priority 30)
	Haven shop: ShopAction "Buy" per Config.Shop (docs/CONFIG_REFERENCE.md "Config/Shop").

	Public API:
	  Buy(player, offerId) -> boolean
	  GetPurchases(player, offerId) -> (count, periodStart)   current-period purchase count

	Purchase flow (all checks before any currency moves):
	  offer exists -> level >= MinLevel -> Limit (profile.ShopPurchases[offerId] = {Count, PeriodStart};
	  Period nil = lifetime, else the window resets once Period seconds passed) -> ability token not
	  already owned and UnlockLevel reached -> inventory space for item / crate rewards ->
	  ProgressionService:SpendCurrency(player, Price) (atomic) -> grant Gives -> record purchase.
	Crates: item by Pool Weight (Util.WeightedPick), rarity by RarityWeights (Util.WeightedKey),
	clamped into the item's allowed Rarities; fires ChestOpened at the player for the reveal UI.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Util = require(Shared:WaitForChild("Util"))
local Shop = require(Config:WaitForChild("Shop"))
local Items = require(Config:WaitForChild("Items"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Balance = require(Config:WaitForChild("Balance"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Feedback = require(Modules:WaitForChild("Progression"):WaitForChild("Feedback"))

local ShopService = {
	Name = "ShopService",
	Priority = 30,
}

local busy: { [Player]: boolean } = {}

------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------

function ShopService:_profile(player: Player)
	local D = self.Registry and self.Registry.DataService
	return D and D:GetProfile(player)
end

function ShopService:_sync(player: Player, key: string)
	local D = self.Registry.DataService
	if D then
		D:MarkDirty(player)
		D:Sync(player, key)
	end
end

function ShopService:_level(player: Player, profile): number
	local P = self.Registry.ProgressionService
	if P then
		local lvl = P:GetLevel(player)
		if type(lvl) == "number" then
			return lvl
		end
	end
	return (profile and profile.Level) or 1
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function sound(player: Player, name: string)
	local root = rootOf(player)
	if root then
		Feedback.PlaySound(name, root)
	end
end

local function fail(player: Player, text: string): boolean
	Feedback.Notify(player, text, "Warning")
	sound(player, "Error")
	return false
end

local function itemCount(gives): number
	local n = 0
	if type(gives.Items) == "table" then
		n += #gives.Items
	end
	if gives.Crate then
		n += 1
	end
	return n
end

-- Current-period purchase record, reset when the period elapsed.
local function purchaseRecord(profile, offer, now: number)
	profile.ShopPurchases = profile.ShopPurchases or {}
	local rec = profile.ShopPurchases[offer.Id]
	if type(rec) ~= "table" then
		rec = { Count = 0, PeriodStart = now }
		profile.ShopPurchases[offer.Id] = rec
	end
	rec.Count = tonumber(rec.Count) or 0
	rec.PeriodStart = tonumber(rec.PeriodStart) or now
	local limit = offer.Limit
	if limit and limit.Period and now - rec.PeriodStart >= limit.Period then
		rec.Count = 0
		rec.PeriodStart = now
	end
	return rec
end

local function rollCrate(crate): (string?, string?)
	local pick = Util.WeightedPick(crate.Pool or {}, "Weight")
	local def = pick and Items.Get(pick.Id)
	if not def then
		return nil, nil
	end
	local rarity = Util.WeightedKey(crate.RarityWeights or {}) or def.Rarities[1]
	if not Rarities.Get(rarity) then
		rarity = def.Rarities[1]
	end
	return def.Id, Rarities.Clamp(rarity, def.Rarities[1], def.Rarities[#def.Rarities])
end

local function unlockAbility(profile, abilityId: string)
	local current = profile.Abilities[abilityId]
	profile.Abilities[abilityId] = { Unlocked = true, Rank = math.max(1, (current and current.Rank) or 1) }
	if not table.find(profile.Hotbar, abilityId) then
		for i = 1, 4 do
			if profile.Hotbar[i] == nil or profile.Hotbar[i] == "" then
				profile.Hotbar[i] = abilityId
				break
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------

function ShopService:GetPurchases(player: Player, offerId: string): (number, number)
	local profile = self:_profile(player)
	local offer = Shop.Get(offerId)
	if not profile or not offer then
		return 0, 0
	end
	local rec = purchaseRecord(profile, offer, os.time())
	return rec.Count, rec.PeriodStart
end

function ShopService:Buy(player: Player, offerId: string): boolean
	local offer = Shop.Get(offerId)
	local profile = self:_profile(player)
	if not offer or not profile then
		return false
	end
	if busy[player] then
		return false
	end
	busy[player] = true
	local ok, result = pcall(self._buy, self, player, profile, offer)
	busy[player] = nil
	if not ok then
		warn("[ShopService] purchase error: " .. tostring(result))
		return false
	end
	return result == true
end

function ShopService:_buy(player: Player, profile, offer): boolean
	local level = self:_level(player, profile)
	if level < offer.MinLevel then
		return fail(player, string.format("%s requires level %d.", offer.Name, offer.MinLevel))
	end
	local now = os.time()
	local rec = purchaseRecord(profile, offer, now)
	local limit = offer.Limit
	if limit and rec.Count >= limit.Amount then
		if limit.Period then
			return fail(player, string.format("%s is sold out. Restocks in %s.", offer.Name, Util.FormatDuration(rec.PeriodStart + limit.Period - now)))
		end
		return fail(player, offer.Name .. " can only be bought " .. Util.Plural(limit.Amount, "time") .. ".")
	end

	local gives = offer.Gives or {}
	local abilityDef = nil
	if gives.Ability then
		abilityDef = Abilities.Get(gives.Ability)
		if not abilityDef then
			return false
		end
		local current = profile.Abilities[abilityDef.Id]
		if current and current.Unlocked then
			return fail(player, "You already know " .. abilityDef.Name .. ".")
		end
		if level < (abilityDef.UnlockLevel or 1) then
			return fail(player, string.format("%s requires level %d.", abilityDef.Name, abilityDef.UnlockLevel))
		end
	end

	local I = self.Registry.InventoryService
	local needSlots = itemCount(gives)
	if needSlots > 0 then
		if not I then
			return fail(player, "The shop is unavailable right now.")
		end
		if not I:HasSpace(player, needSlots) then
			return fail(player, "Not enough inventory space.")
		end
	end

	local P = self.Registry.ProgressionService
	if not P then
		return fail(player, "The shop is unavailable right now.")
	end
	local price = { Shards = offer.Price.Shards, Cores = offer.Price.Cores, Materials = offer.Price.Materials }
	if not P:SpendCurrency(player, price) then
		return fail(player, "You can't afford " .. offer.Name .. ".")
	end

	-- Paid: record first, then grant.
	rec.Count += 1
	if rec.Count == 1 then
		rec.PeriodStart = now
	end
	local D = self.Registry.DataService
	if D then
		D:MarkDirty(player)
	end

	local reason = "Shop:" .. offer.Id
	local revealed = {}
	if I and type(gives.Items) == "table" then
		for _, item in ipairs(gives.Items) do
			local uid = I:GiveItem(player, item.Id, item.Rarity)
			if uid then
				local entry = I:GetEntry(player, uid)
				table.insert(revealed, { Id = item.Id, Rarity = (entry and entry.Rarity) or item.Rarity, Uid = uid })
			end
		end
	end
	if I and gives.Crate then
		local itemId, rarity = rollCrate(gives.Crate)
		if itemId and rarity then
			local uid = I:GiveItem(player, itemId, rarity)
			if uid then
				table.insert(revealed, { Id = itemId, Rarity = rarity, Uid = uid })
				local def = Items.Get(itemId)
				local rDef = Rarities.Get(rarity)
				if def and rDef then
					local label = rDef.Name .. " " .. def.Name
					Feedback.Notify(player, offer.Name .. ": " .. label, "Loot", rarity)
					if rDef.NotifySound then
						sound(player, if rDef.Order >= 5 then "LegendaryLoot" else "RareLoot")
					end
					if rDef.Announce then
						Feedback.NotifyAll(string.format("%s pulled %s from a %s!", player.DisplayName, label, offer.Name), "Loot", rarity, nil, player)
					end
				end
			end
		end
	end
	if type(gives.Materials) == "table" then
		for id, n in pairs(gives.Materials) do
			if Items.GetMaterial(id) and type(n) == "number" and n > 0 then
				P:AddMaterial(player, id, n)
			end
		end
	end
	if type(gives.Cores) == "number" and gives.Cores > 0 then
		P:AwardCores(player, gives.Cores, reason)
	end
	if type(gives.Shards) == "number" and gives.Shards > 0 then
		P:AwardShards(player, gives.Shards, reason)
	end
	if abilityDef then
		unlockAbility(profile, abilityDef.Id)
		self:_sync(player, "Abilities")
		Feedback.Notify(player, "New ability unlocked: " .. abilityDef.Name, "Success")
		sound(player, "SkillUnlock")
	end

	if #revealed > 0 then
		local root = rootOf(player)
		Net.FireClient(player, "ChestOpened", { Pos = if root then root.Position else Vector3.zero, Items = revealed, Shards = 0 })
	end
	Feedback.Notify(player, "Purchased " .. offer.Name, "Success")
	sound(player, "Purchase")
	return true
end

------------------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------------------

function ShopService:Init(registry)
	self.Registry = registry
end

function ShopService:Start()
	Net.OnServer("ShopAction", function(player, action, offerId)
		if action == "Buy" and Shop.Get(offerId) then
			self:Buy(player, offerId)
		end
	end, { Net.V.OneOf(Net.Actions.ShopAction), Net.V.String(Balance.Validation.MaxStringLength) })

	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return ShopService
