--[[
	Formulas
	Pure damage / stat / XP / loot math shared by the server (authoritative) and the UI (previews).
	No side effects at require time. Every number comes from Config modules.

	Progression:  XPToNext(level), TotalXPToReach(level), KillXP(baseXP, enemyLevel, playerLevel)
	Items:        WeaponDamage(def, rarity, upgrade), ArmorStats(def, rarity, upgrade) -> (maxHealth, defense),
	              PassiveScale(rarity, upgrade), ItemBonuses(def, rarity, upgrade) -> modifier map,
	              ItemPower(def, rarity, upgrade), MaxUpgrade(rarity), UpgradeCost(def, rarity, upgrade),
	              SalvageValue(def, rarity, upgrade) -> (shards, materials)
	Combat:       DamageReduction(defense, attackerLevel), ApplyDefense(damage, defense, attackerLevel, pierce?),
	              RollCrit(chance, multiplier, rng?) -> (crit, multiplier), ComboMultiplier(weaponDef, index),
	              HeavyMultiplier(weaponDef, chargeSeconds), DodgeStaminaCost(stats), BlockReduction(stats),
	              PvPDamage(amount, isAbility?), LevelDamageFactor(level)
	Abilities:    AbilityValue(id, rank, key), AbilityDamage(baseDamage, level, abilityPower),
	              AbilityCooldown(id, rank, cooldownReduction), AbilityEnergyCost(id, rank),
	              AbilityUpgradeCost(id, toRank)
	Rebirth:      RebirthModifiers(rebirths), RebirthMultiplier(rebirths, statKey)
	Stats:        ComputeCombatStats(input), CombatStatsFromProfile(profile, transformationId?),
	              ApplyModifierMap(accumulator, map, times?)
	Enemies:      EnemyStats(def, level, playerCount), EnemyLevelFor(zoneId, tier, rng?),
	              BossStats(def, playerCount), EventReward(eventDef, level)
	Loot:         RarityWeights(minRarity, maxRarity, luck), RollRarity(minRarity, maxRarity, luck, rng?),
	              RollItemRarity(itemDef, minRarity, maxRarity, luck, rng?), RollDropTable(table, luck, rng?)
]]

local Config = script.Parent:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Items = require(Config:WaitForChild("Items"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Balance = require(Config:WaitForChild("Balance"))
local Progression = require(Config:WaitForChild("Progression"))
local SkillTree = require(Config:WaitForChild("SkillTree"))
local Transformations = require(Config:WaitForChild("Transformations"))
local Zones = require(Config:WaitForChild("Zones"))

local Formulas = {}

export type ModifierMap = { [string]: { Add: number?, Mul: number? } }
export type Accumulator = { Add: { [string]: number }, Mul: { [string]: number } }

export type CombatStats = {
	MaxHealth: number,
	Damage: number,
	CritChance: number,
	CritMultiplier: number,
	Defense: number,
	MaxStamina: number,
	StaminaRegen: number,
	MaxEnergy: number,
	EnergyRegen: number,
	AbilityPower: number,
	CooldownReduction: number,
	MoveSpeed: number,
	LifeSteal: number,
	[string]: number,
}

------------------------------------------------------------------------------------------
-- Progression
------------------------------------------------------------------------------------------

function Formulas.XPToNext(level: number): number
	local c = Progression.XPCurve
	local l = math.max(1, math.floor(level))
	if l >= Progression.LevelCap then
		return math.huge
	end
	return math.floor(c.Base * l ^ c.Exponent + c.Linear * l + c.Flat)
end

-- Total XP needed to go from level 1 to `level`.
function Formulas.TotalXPToReach(level: number): number
	local total = 0
	for l = 1, math.min(level, Progression.LevelCap) - 1 do
		total += Formulas.XPToNext(l)
	end
	return total
end

-- XP for a kill adjusted by the level gap (over-levelled players get less, under-levelled more).
function Formulas.KillXP(baseXP: number, enemyLevel: number, playerLevel: number): number
	local e = Balance.Enemy
	local gap = playerLevel - enemyLevel
	local mult = 1
	if gap > 5 then
		mult = math.max(0.1, 1 - (gap - 5) * e.OverLevelXPPenalty)
	elseif gap < 0 then
		mult = math.min(1.5, 1 + (-gap) * e.UnderLevelXPBonus)
	end
	return math.max(1, math.floor(baseXP * mult + 0.5))
end

function Formulas.LevelDamageFactor(level: number): number
	return 1 + Balance.Player.LevelDamagePerLevel * (math.max(1, level) - 1)
end

------------------------------------------------------------------------------------------
-- Items
------------------------------------------------------------------------------------------

local function rarityDef(rarity: string?)
	return Rarities.Get(rarity) or Rarities.Defs.Common
end

function Formulas.MaxUpgrade(rarity: string?): number
	return math.min(rarityDef(rarity).MaxUpgrade, Balance.Inventory.MaxUpgrade)
end

local function clampUpgrade(upgrade: number?, rarity: string?): number
	return math.clamp(math.floor(tonumber(upgrade) or 0), 0, Formulas.MaxUpgrade(rarity))
end

function Formulas.WeaponDamage(def, rarity: string?, upgrade: number?): number
	if not def or not def.BaseDamage then
		return Balance.Player.UnarmedDamage
	end
	local u = clampUpgrade(upgrade, rarity)
	return def.BaseDamage * rarityDef(rarity).StatMultiplier * (1 + Balance.Inventory.UpgradeDamagePerLevel * u)
end

function Formulas.ArmorStats(def, rarity: string?, upgrade: number?): (number, number)
	if not def then
		return 0, 0
	end
	local u = clampUpgrade(upgrade, rarity)
	local m = rarityDef(rarity).StatMultiplier * (1 + Balance.Inventory.UpgradeArmorPerLevel * u)
	return math.floor((def.MaxHealth or 0) * m + 0.5), math.floor((def.Defense or 0) * m * 10 + 0.5) / 10
end

-- Scale for armor Bonus / trinket Passives: half the rarity multiplier's growth plus upgrades.
function Formulas.PassiveScale(rarity: string?, upgrade: number?): number
	local u = clampUpgrade(upgrade, rarity)
	return 1 + (rarityDef(rarity).StatMultiplier - 1) * 0.5 + Balance.Inventory.UpgradePassivePerLevel * u
end

-- Item bonus keys that are percentages (go into the Mul bucket); every other key is additive.
Formulas.PercentItemKeys = { Damage = true, MoveSpeed = true, AttackSpeed = true }

-- Modifier map for an item's secondary stats (armor Bonus, trinket Passives) at rarity/upgrade.
-- Armor MaxHealth/Defense main stats and trinket flat stats are included.
function Formulas.ItemBonuses(def, rarity: string?, upgrade: number?): ModifierMap
	local out: ModifierMap = {}
	if not def then
		return out
	end
	local scale = Formulas.PassiveScale(rarity, upgrade)
	local function addKey(key: string, value: number)
		local v = if value > 0 then value * scale else value -- penalties do not scale
		local entry = out[key] or {}
		if Formulas.PercentItemKeys[key] then
			entry.Mul = (entry.Mul or 0) + v
		else
			entry.Add = (entry.Add or 0) + v
		end
		out[key] = entry
	end
	if def.Slot == "Armor" then
		local hp, defense = Formulas.ArmorStats(def, rarity, upgrade)
		out.MaxHealth = { Add = hp }
		out.Defense = { Add = defense }
		for key, value in pairs(def.Bonus or {}) do
			addKey(key, value)
		end
	elseif def.Slot == "Trinket" then
		for key, value in pairs(def.Passives or {}) do
			addKey(key, value)
		end
	end
	return out
end

-- Single comparable number for sorting / UI ("Power").
function Formulas.ItemPower(def, rarity: string?, upgrade: number?): number
	if not def then
		return 0
	end
	if def.Slot == "Weapon" then
		local dmg = Formulas.WeaponDamage(def, rarity, upgrade)
		local crit = 1 + (def.CritChance or 0) * ((def.CritMultiplier or 1.5) - 1)
		return math.floor(dmg * (def.AttackSpeed or 1) * crit * 4 + 0.5)
	elseif def.Slot == "Armor" then
		local hp, defense = Formulas.ArmorStats(def, rarity, upgrade)
		local bonus = 0
		for _, v in pairs(def.Bonus or {}) do
			if v > 0 then
				bonus += 1
			end
		end
		return math.floor(hp * 0.6 + defense * 5 + bonus * 15 * Formulas.PassiveScale(rarity, upgrade) + 0.5)
	end
	local count = 0
	for _ in pairs(def.Passives or {}) do
		count += 1
	end
	return math.floor((60 + (def.MinLevel or 1) * 4 + count * 20) * Formulas.PassiveScale(rarity, upgrade) + 0.5)
end

-- Cost to go from `upgrade` to `upgrade + 1`. Returns nil at max.
function Formulas.UpgradeCost(def, rarity: string?, upgrade: number?): { Shards: number, Materials: { [string]: number } }?
	local u = math.max(0, math.floor(tonumber(upgrade) or 0))
	if not def or u >= Formulas.MaxUpgrade(rarity) then
		return nil
	end
	local inv = Balance.Inventory
	local shards = inv.UpgradeBaseShards * inv.UpgradeShardGrowth ^ u * rarityDef(rarity).UpgradeCostMultiplier * (1 + (def.MinLevel or 1) * inv.UpgradeLevelFactor)
	local nextLevel = u + 1
	local materials = {}
	for _, band in ipairs(inv.UpgradeMaterial) do
		if nextLevel <= band.MaxUpgrade then
			local prevMax = 0
			for _, b in ipairs(inv.UpgradeMaterial) do
				if b.MaxUpgrade < band.MaxUpgrade then
					prevMax = math.max(prevMax, b.MaxUpgrade)
				end
			end
			materials[band.Id] = band.Base + band.PerLevel * (nextLevel - prevMax - 1)
			break
		end
	end
	return { Shards = math.floor(shards / 5 + 0.5) * 5, Materials = materials }
end

function Formulas.SalvageValue(def, rarity: string?, upgrade: number?): (number, { [string]: number })
	local r = rarityDef(rarity)
	local shards = r.SalvageShards * (1 + ((def and def.MinLevel) or 1) * 0.03)
	local u = math.max(0, math.floor(tonumber(upgrade) or 0))
	for i = 0, u - 1 do
		local cost = Formulas.UpgradeCost(def, rarity, i)
		if cost then
			shards += cost.Shards * Balance.Inventory.SalvageUpgradeRefund
		end
	end
	local materials: { [string]: number } = { scrap = r.Order * 2 }
	if r.Order >= 3 then
		materials.rift_crystal = r.Order - 2
	end
	if r.Order >= 6 then
		materials.void_essence = r.Order - 5
	end
	return math.floor(shards + 0.5), materials
end

------------------------------------------------------------------------------------------
-- Combat
------------------------------------------------------------------------------------------

function Formulas.DamageReduction(defense: number, attackerLevel: number): number
	local d = math.max(0, defense)
	local k = 30 + 5 * math.max(1, attackerLevel)
	return math.clamp(d / (d + k), 0, Balance.Caps.DamageReduction)
end

-- Damage after defense. armorPierce (0..1) ignores that fraction of defense.
function Formulas.ApplyDefense(damage: number, defense: number, attackerLevel: number, armorPierce: number?): number
	local effective = defense * (1 - math.clamp(armorPierce or 0, 0, 1))
	return damage * (1 - Formulas.DamageReduction(effective, attackerLevel))
end

function Formulas.RollCrit(chance: number, multiplier: number, rng: Random?): (boolean, number)
	local c = math.clamp(chance, 0, Balance.Caps.CritChance)
	local roll = if rng then rng:NextNumber() else math.random()
	if roll < c then
		return true, math.clamp(multiplier, 1, Balance.Caps.CritMultiplier)
	end
	return false, 1
end

-- Light-attack chain multiplier for the 1-based combo index (wraps around the chain).
function Formulas.ComboMultiplier(weaponDef, index: number): number
	local chain = weaponDef and weaponDef.Combo and weaponDef.Combo.Light
	if not chain or #chain == 0 then
		return 1
	end
	local i = ((math.max(1, math.floor(index)) - 1) % #chain) + 1
	return chain[i]
end

-- Heavy attack multiplier for a charge time (seconds held).
-- Below ChargeTime: ramps from 1.2 to Multiplier. Past ChargeTime: up to Multiplier + MaxChargeBonus at MaxCharge.
function Formulas.HeavyMultiplier(weaponDef, charge: number): number
	local heavy = weaponDef and weaponDef.Combo and weaponDef.Combo.Heavy
	if not heavy then
		return 1.5
	end
	local c = math.max(0, charge)
	if c < heavy.ChargeTime then
		return 1.2 + (heavy.Multiplier - 1.2) * (c / heavy.ChargeTime)
	end
	local span = math.max(0.01, heavy.MaxCharge - heavy.ChargeTime)
	return heavy.Multiplier + heavy.MaxChargeBonus * math.clamp((c - heavy.ChargeTime) / span, 0, 1)
end

function Formulas.IsFullCharge(weaponDef, charge: number): boolean
	local heavy = weaponDef and weaponDef.Combo and weaponDef.Combo.Heavy
	return heavy ~= nil and charge >= heavy.MaxCharge
end

function Formulas.DodgeStaminaCost(stats): number
	local red = math.clamp((stats and stats.DodgeCostReduction) or 0, 0, Balance.Caps.DodgeCostReduction)
	return Balance.Dodge.StaminaCost * (1 - red)
end

function Formulas.DodgeIFrames(stats): number
	return Balance.Dodge.IFrames + ((stats and stats.DodgeIFrames) or 0)
end

function Formulas.DodgeDistance(stats): number
	return Balance.Dodge.Distance * ((stats and stats.DodgeDistance) or 1)
end

function Formulas.BlockReduction(stats): number
	return math.clamp(Balance.Block.DamageReduction + ((stats and stats.BlockReduction) or 0), 0, Balance.Caps.BlockReduction)
end

function Formulas.PerfectBlockWindow(stats): number
	return Balance.Block.PerfectWindow + ((stats and stats.PerfectBlockWindow) or 0)
end

function Formulas.PvPDamage(amount: number, isAbility: boolean?): number
	local scale = if isAbility then Balance.PvP.AbilityDamageScale else Balance.PvP.DamageScale
	return amount * scale
end

------------------------------------------------------------------------------------------
-- Abilities
------------------------------------------------------------------------------------------

function Formulas.AbilityValue(id: string, rank: number, key: string): any
	return Abilities.RankValue(id, rank, key)
end

function Formulas.AbilityDamage(baseDamage: number, level: number, abilityPower: number?): number
	return baseDamage * (1 + Balance.Player.AbilityDamagePerLevel * (math.max(1, level) - 1)) * (abilityPower or 1)
end

function Formulas.AbilityCooldown(id: string, rank: number, cooldownReduction: number?): number
	local cd = tonumber(Abilities.RankValue(id, rank, "Cooldown")) or 0
	return cd * (1 - math.clamp(cooldownReduction or 0, 0, Balance.Caps.CooldownReduction))
end

function Formulas.AbilityEnergyCost(id: string, rank: number): number
	return tonumber(Abilities.RankValue(id, rank, "EnergyCost")) or 0
end

-- Cost to reach `toRank` (2..MaxRank); toRank 1 returns the unlock cost.
function Formulas.AbilityUpgradeCost(id: string, toRank: number)
	local def = Abilities.Get(id)
	if not def then
		return nil
	end
	if toRank <= 1 then
		return { Level = def.UnlockLevel, Shards = def.UnlockCost.Shards or 0, Cores = def.UnlockCost.Cores or 0, Materials = def.UnlockCost.Materials or {} }
	end
	return def.UpgradeCosts[toRank]
end

------------------------------------------------------------------------------------------
-- Modifiers / combat stats
------------------------------------------------------------------------------------------

function Formulas.NewAccumulator(): Accumulator
	return { Add = {}, Mul = {} }
end

function Formulas.ApplyModifierMap(acc: Accumulator, map: ModifierMap?, times: number?)
	if not map then
		return
	end
	local n = times or 1
	for key, mod in pairs(map) do
		if type(mod) == "table" then
			if mod.Add then
				acc.Add[key] = (acc.Add[key] or 0) + mod.Add * n
			end
			if mod.Mul then
				acc.Mul[key] = (acc.Mul[key] or 0) + mod.Mul * n
			end
		end
	end
end

function Formulas.RebirthModifiers(rebirths: number): ModifierMap
	local out: ModifierMap = {}
	local n = math.max(0, math.floor(rebirths or 0))
	for key, mod in pairs(Progression.Rebirth.BonusPerRebirth) do
		out[key] = { Add = mod.Add and mod.Add * n, Mul = mod.Mul and mod.Mul * n }
	end
	return out
end

-- Multiplier (Mul stats) or added amount (Add stats) from rebirths for one stat key.
-- RebirthMultiplier(3, "Damage") -> 1.24 ; RebirthMultiplier(3, "XPBonus") -> 0.3
function Formulas.RebirthMultiplier(rebirths: number, statKey: string?): number
	local mod = Progression.Rebirth.BonusPerRebirth[statKey or "Damage"]
	local n = math.max(0, math.floor(rebirths or 0))
	if not mod then
		return 1
	end
	if mod.Mul then
		return 1 + mod.Mul * n
	end
	return (mod.Add or 0) * n
end

-- Base values for every canonical stat key (before modifiers).
Formulas.StatBase = {
	MaxHealth = 0, -- filled from level
	Damage = 0, -- filled from weapon
	CritChance = 0,
	CritMultiplier = 0,
	Defense = Balance.Player.BaseDefense,
	MaxStamina = Balance.Player.BaseMaxStamina,
	StaminaRegen = Balance.Player.BaseStaminaRegen,
	MaxEnergy = Balance.Player.BaseMaxEnergy,
	EnergyRegen = Balance.Player.BaseEnergyRegen,
	AbilityPower = 1,
	CooldownReduction = 0,
	MoveSpeed = Balance.Player.BaseWalkSpeed,
	LifeSteal = 0,
	HealthRegen = Balance.Player.BaseHealthRegen,
	AttackSpeed = 1,
	MeleeDamage = 1,
	RangedDamage = 1,
	HeavyDamage = 1,
	KnockbackPower = 1,
	KnockbackResist = 0,
	Thorns = 0,
	DotResist = 0,
	VoidResist = 0,
	BlockReduction = 0,
	PerfectBlockWindow = 0,
	DodgeCostReduction = 0,
	DodgeIFrames = 0,
	DodgeDistance = 1,
	BackstabCrit = 0,
	ProjectileSpeed = 1,
	AbilityKillRefund = 0,
	AbilityDuration = 1,
	LootLuck = 0,
	ShardBonus = 0,
	XPBonus = 0,
}

--[[
	input = {
		Level: number, Rebirths: number?, Stats: {Power, Vitality, Agility, Focus}?,
		Skills: {[nodeId]: boolean}?, Transformation: string?,
		Weapon / Armor / Trinket: inventory entry {Id, Rarity, Upgrade}? (or nil),
	}
	Returns CombatStats with every key of Formulas.StatBase plus:
	  WeaponId, WeaponType ("Melee"/"Ranged"/"Unarmed"), WeaponAttackSpeed (attacks / s), WeaponRange
	All numbers are final (caps applied). Damage already includes level, Power and every bonus;
	MeleeDamage / RangedDamage / HeavyDamage are extra multipliers to apply per attack type.
]]
function Formulas.ComputeCombatStats(input): CombatStats
	local level = math.max(1, math.floor(input.Level or 1))
	local acc = Formulas.NewAccumulator()
	local base = table.clone(Formulas.StatBase)

	base.MaxHealth = Balance.Player.BaseMaxHealth + Balance.Player.HealthPerLevel * (level - 1)

	-- Weapon
	local weaponEntry = input.Weapon
	local weaponDef = weaponEntry and Items.Get(weaponEntry.Id)
	if weaponDef and weaponDef.Slot ~= "Weapon" then
		weaponDef = nil
	end
	if weaponDef then
		base.Damage = Formulas.WeaponDamage(weaponDef, weaponEntry.Rarity, weaponEntry.Upgrade) * Formulas.LevelDamageFactor(level)
		base.CritChance = weaponDef.CritChance or Balance.Crit.BaseChance
		base.CritMultiplier = weaponDef.CritMultiplier or Balance.Crit.BaseMultiplier
	else
		base.Damage = Balance.Player.UnarmedDamage * Formulas.LevelDamageFactor(level)
		base.CritChance = Balance.Player.BaseCritChance
		base.CritMultiplier = Balance.Player.BaseCritMultiplier
	end

	-- Armor / trinket
	for _, slot in ipairs({ "Armor", "Trinket" }) do
		local entry = input[slot]
		local def = entry and Items.Get(entry.Id)
		if def and def.Slot == slot then
			Formulas.ApplyModifierMap(acc, Formulas.ItemBonuses(def, entry.Rarity, entry.Upgrade))
		end
	end

	-- Stat points
	if input.Stats then
		for _, stat in ipairs(Progression.StatList) do
			local points = math.clamp(math.floor(tonumber(input.Stats[stat]) or 0), 0, Progression.MaxStatPerAttribute)
			if points > 0 then
				Formulas.ApplyModifierMap(acc, Progression.Stats[stat].PerPoint, points)
			end
		end
	end

	-- Skill tree
	if input.Skills then
		for nodeId, owned in pairs(input.Skills) do
			local node = owned and SkillTree.Nodes[nodeId]
			if node then
				Formulas.ApplyModifierMap(acc, node.Effects)
			end
		end
	end

	-- Rebirths
	if input.Rebirths and input.Rebirths > 0 then
		Formulas.ApplyModifierMap(acc, Formulas.RebirthModifiers(input.Rebirths))
	end

	-- Transformation
	local tdef = input.Transformation and Transformations.Get(input.Transformation)
	if tdef then
		Formulas.ApplyModifierMap(acc, tdef.Modifiers)
	end

	local out = {}
	for key, b in pairs(base) do
		local v = (b + (acc.Add[key] or 0)) * (1 + (acc.Mul[key] or 0))
		local cap = Balance.Caps[key]
		if cap then
			v = math.min(v, cap)
		end
		out[key] = math.max(0, v)
	end
	-- Keys only present in modifiers (future-proof): base 0.
	for key, a in pairs(acc.Add) do
		if out[key] == nil then
			out[key] = a * (1 + (acc.Mul[key] or 0))
		end
	end

	out.MaxHealth = math.floor(math.max(1, out.MaxHealth))
	out.MaxStamina = math.floor(out.MaxStamina)
	out.MaxEnergy = math.floor(out.MaxEnergy)
	out.MoveSpeed = math.clamp(out.MoveSpeed, 8, Balance.Caps.MoveSpeed)
	out.AttackSpeed = math.clamp(out.AttackSpeed, 0.5, Balance.Caps.AttackSpeed)

	out.WeaponId = if weaponDef then weaponDef.Id else ""
	out.WeaponType = if weaponDef then weaponDef.Type else "Unarmed"
	out.WeaponAttackSpeed = (if weaponDef then weaponDef.AttackSpeed else Balance.Player.UnarmedAttackSpeed) * out.AttackSpeed
	out.WeaponRange = if weaponDef then weaponDef.Range else Balance.Player.UnarmedRange
	return out :: any
end

-- Resolves profile.Equipped uids and calls ComputeCombatStats. transformationId overrides
-- profile.Transformations.Active (pass "" to ignore an active transformation).
function Formulas.CombatStatsFromProfile(profile, transformationId: string?): CombatStats
	local inv = profile.Inventory or {}
	local eq = profile.Equipped or {}
	local transform = transformationId
	if transform == nil then
		transform = profile.Transformations and profile.Transformations.Active or ""
	end
	return Formulas.ComputeCombatStats({
		Level = profile.Level,
		Rebirths = profile.Rebirths,
		Stats = profile.Stats,
		Skills = profile.Skills,
		Transformation = if transform ~= "" then transform else nil,
		Weapon = eq.Weapon and inv[eq.Weapon],
		Armor = eq.Armor and inv[eq.Armor],
		Trinket = eq.Trinket and inv[eq.Trinket],
	})
end

------------------------------------------------------------------------------------------
-- Enemies / bosses / events
------------------------------------------------------------------------------------------

function Formulas.EnemyStats(def, level: number?, playerCount: number?)
	local e = Balance.Enemy
	local lvl = math.max(1, math.floor(level or def.BaseLevel or 1))
	local dl = lvl - (def.BaseLevel or 1)
	local players = math.max(1, math.floor(playerCount or 1))
	local health = def.Health * e.HealthGrowth ^ dl * (1 + e.ExtraPlayerHealth * (players - 1))
	if def.Elite then
		health *= e.EliteHealthMultiplier
	end
	return {
		Level = lvl,
		Health = math.max(1, math.floor(health + 0.5)),
		Damage = math.max(1, def.Damage * e.DamageGrowth ^ dl),
		Defense = (def.Defense or 0) * e.DefenseGrowth ^ dl,
		XP = math.max(1, math.floor(def.XP * e.XPGrowth ^ dl + 0.5)),
	}
end

-- Random spawn level for a zone tier.
function Formulas.EnemyLevelFor(zoneId: string, tier: number, rng: Random?): number
	local r = Zones.LevelForTier(zoneId, tier)
	local g = rng or Random.new()
	return g:NextInteger(r.Min, math.max(r.Min, r.Max))
end

function Formulas.BossStats(def, playerCount: number?)
	local players = math.max(1, math.floor(playerCount or 1))
	return {
		Level = def.Level,
		MaxHealth = math.floor(def.MaxHealth * (1 + (def.HealthPerExtraPlayer or 0.5) * (players - 1)) + 0.5),
		Damage = def.Damage,
		Defense = def.Defense or 0,
	}
end

function Formulas.EventReward(eventDef, level: number)
	local r = eventDef.Rewards
	local l = math.max(1, level)
	return {
		XP = math.floor(r.XP + r.XPPerLevel * l),
		Shards = math.floor(r.Shards + r.ShardsPerLevel * l),
		Cores = r.Cores or 0,
		DropTable = r.DropTable,
	}
end

------------------------------------------------------------------------------------------
-- Loot
------------------------------------------------------------------------------------------

-- {[rarity] = weight} for rarities in [minRarity, maxRarity]; luck boosts higher tiers.
function Formulas.RarityWeights(minRarity: string?, maxRarity: string?, luck: number?): { [string]: number }
	local out = {}
	local l = math.max(0, luck or 0)
	local lo = math.max(1, Rarities.Index(minRarity or "Common"))
	local hi = Rarities.Index(maxRarity or "Cosmic")
	if hi == 0 then
		hi = #Rarities.List
	end
	for i = lo, math.max(lo, hi) do
		local id = Rarities.List[i]
		out[id] = Rarities.Defs[id].DropWeight * (1 + l * 0.75) ^ (i - 1)
	end
	return out
end

local function weightedKey(map: { [string]: number }, rng: Random): string?
	local total = 0
	for _, id in ipairs(Rarities.List) do
		total += map[id] or 0
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	local acc = 0
	local last = nil
	for _, id in ipairs(Rarities.List) do
		local w = map[id]
		if w and w > 0 then
			acc += w
			last = id
			if roll <= acc then
				return id
			end
		end
	end
	return last
end

function Formulas.RollRarity(minRarity: string?, maxRarity: string?, luck: number?, rng: Random?): string
	return weightedKey(Formulas.RarityWeights(minRarity, maxRarity, luck), rng or Random.new()) or (minRarity or "Common")
end

-- Rolls a rarity for a specific item inside both the table range and the item's allowed range.
function Formulas.RollItemRarity(itemDef, minRarity: string?, maxRarity: string?, luck: number?, rng: Random?): string
	local allowed = itemDef and itemDef.Rarities or Rarities.List
	local lo = math.max(Rarities.Index(minRarity or "Common"), Rarities.Index(allowed[1]))
	local hi = math.min(if maxRarity then Rarities.Index(maxRarity) else #Rarities.List, Rarities.Index(allowed[#allowed]))
	if hi < lo then
		-- table and item ranges do not overlap: use the nearest allowed rarity
		return Rarities.Clamp(minRarity or "Common", allowed[1], allowed[#allowed])
	end
	return Formulas.RollRarity(Rarities.List[lo], Rarities.List[hi], luck, rng)
end

--[[
	Rolls a DropTable (Config/Items DropTables or a boss Drops table).
	Returns { Items = {{Id, Rarity}}, Shards = n, Cores = n, Materials = {[id] = n} }.
	luck adds to the table's own Luck (player LootLuck stat, events...).
]]
function Formulas.RollDropTable(dropTable, luck: number?, rng: Random?)
	local g = rng or Random.new()
	local result = { Items = {}, Shards = 0, Cores = 0, Materials = {} }
	if not dropTable then
		return result
	end
	local totalLuck = (dropTable.Luck or 0) + (luck or 0)

	-- Pool rolls
	local pool = dropTable.Pool or {}
	for _ = 1, dropTable.Rolls or 1 do
		if #pool > 0 and g:NextNumber() < (dropTable.ItemChance or 0) then
			local total = 0
			for _, e in ipairs(pool) do
				total += e.Weight or 1
			end
			local roll = g:NextNumber() * total
			local acc = 0
			local picked = pool[#pool]
			for _, e in ipairs(pool) do
				acc += e.Weight or 1
				if roll <= acc then
					picked = e
					break
				end
			end
			local def = Items.Get(picked.Id)
			if def then
				table.insert(result.Items, { Id = picked.Id, Rarity = Formulas.RollItemRarity(def, dropTable.MinRarity, dropTable.MaxRarity, totalLuck, g) })
			end
		end
	end

	-- Guaranteed
	for _, gEntry in ipairs(dropTable.Guaranteed or {}) do
		local def = Items.Get(gEntry.Id)
		if def then
			local rarity = gEntry.Rarity or Formulas.RollItemRarity(def, dropTable.MinRarity, dropTable.MaxRarity, totalLuck, g)
			table.insert(result.Items, { Id = gEntry.Id, Rarity = Rarities.Clamp(rarity, def.Rarities[1], def.Rarities[#def.Rarities]) })
		end
	end

	-- Rare chase drops (chance scaled by 1 + luck)
	for _, rEntry in ipairs(dropTable.Rare or {}) do
		local def = Items.Get(rEntry.Id)
		if def and g:NextNumber() < rEntry.Chance * (1 + (luck or 0)) then
			table.insert(result.Items, { Id = rEntry.Id, Rarity = Rarities.Clamp(rEntry.Rarity, def.Rarities[1], def.Rarities[#def.Rarities]) })
		end
	end

	-- Currency
	if dropTable.Shards then
		result.Shards = g:NextInteger(dropTable.Shards.Min, math.max(dropTable.Shards.Min, dropTable.Shards.Max))
	end
	if dropTable.Cores and g:NextNumber() < (dropTable.Cores.Chance or 1) then
		result.Cores = g:NextInteger(dropTable.Cores.Min, math.max(dropTable.Cores.Min, dropTable.Cores.Max))
	end

	-- Materials
	for _, m in ipairs(dropTable.Materials or {}) do
		if Items.GetMaterial(m.Id) and g:NextNumber() < (m.Chance or 1) then
			result.Materials[m.Id] = (result.Materials[m.Id] or 0) + g:NextInteger(m.Min or 1, math.max(m.Min or 1, m.Max or 1))
		end
	end
	return result
end

return Formulas
