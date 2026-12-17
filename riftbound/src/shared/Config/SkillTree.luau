--[[
	Config/SkillTree
	Three passive skill branches. Data only.

	SkillTree.Branches[id]    {Id, Name, Description, Color, Icon, Order}
	SkillTree.BranchList      ordered branch ids
	SkillTree.Nodes[id]       node definition (see docs/CONFIG_REFERENCE.md)
	SkillTree.NodeList        ordered node ids (branch order, then row)
	SkillTree.Get(id)         node or nil
	SkillTree.CanUnlock(nodeId, ownedSkills, level, skillPoints) -> (ok: boolean, reason: string?)
	SkillTree.HasMechanic(ownedSkills, mechanic) -> boolean

	Effects use the shared modifier map: { [statKey] = { Add = number?, Mul = number? } }.
	Final stat = (base + sum(Add)) * (1 + sum(Mul)). Stat keys are listed in
	CONFIG_REFERENCE.md ("Canonical stat keys"). Requires: all listed nodes must be owned, or
	any one of them when RequiresAny = true. Keystones carry a Mechanic id whose gameplay is
	implemented by CombatService / AbilityService (semantics in Mechanics below).
]]

local SkillTree = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

SkillTree.BranchList = { "Vanguard", "Phantom", "Arcanist" }

SkillTree.Branches = {
	Vanguard = { Id = "Vanguard", Name = "Vanguard", Description = "Melee power and unbreakable defense.", Color = rgb(244, 63, 94), Icon = "⛨", Order = 1 },
	Phantom = { Id = "Phantom", Name = "Phantom", Description = "Speed, evasion and lethal critical strikes.", Color = rgb(34, 211, 238), Icon = "✧", Order = 2 },
	Arcanist = { Id = "Arcanist", Name = "Arcanist", Description = "Rift abilities, energy and cooldown mastery.", Color = rgb(139, 92, 246), Icon = "✺", Order = 3 },
}

-- Keystone mechanic semantics (numbers are the gameplay contract for G).
SkillTree.Mechanics = {
	Juggernaut = { Description = "Below 35% health: take 25% less damage and deal 20% more melee damage.", HealthThreshold = 0.35, DamageTaken = 0.75, MeleeDamage = 1.2 },
	Earthshaker = { Description = "Fully charged heavy attacks release a shockwave dealing 45% of the hit's damage in a 9 stud radius.", Radius = 9, DamagePercent = 0.45 },
	ShadowStep = { Description = "A perfect dodge makes your next hit within 3 s a guaranteed critical hit with +50% crit damage.", Window = 3, BonusCritMultiplier = 0.5 },
	Deadeye = { Description = "Ranged critical hits pierce one extra enemy and deal 30% more damage.", ExtraPierce = 1, Damage = 1.3 },
	Overload = { Description = "Abilities cost 20% more energy but deal 35% more damage. Every 4th ability cast is free.", EnergyCost = 1.2, Damage = 1.35, FreeEvery = 4 },
	EchoCast = { Description = "Damaging abilities have a 20% chance to recast 0.6 s later at 50% power for free.", Chance = 0.2, Delay = 0.6, Power = 0.5 },
}

SkillTree.Nodes = {
	------------------------------------------------------------------ VANGUARD
	v_iron_will = { Branch = "Vanguard", Name = "Iron Will", Description = "+40 Max Health.", Position = { X = 0, Y = 0 }, Requires = {}, Cost = 1, MinLevel = 2, Effects = { MaxHealth = { Add = 40 } } },
	v_brawler = { Branch = "Vanguard", Name = "Brawler", Description = "+6% melee damage.", Position = { X = -1, Y = 1 }, Requires = { "v_iron_will" }, Cost = 1, MinLevel = 4, Effects = { MeleeDamage = { Mul = 0.06 } } },
	v_thick_hide = { Branch = "Vanguard", Name = "Thick Hide", Description = "+8 Defense.", Position = { X = 1, Y = 1 }, Requires = { "v_iron_will" }, Cost = 1, MinLevel = 4, Effects = { Defense = { Add = 8 } } },
	v_heavy_hands = { Branch = "Vanguard", Name = "Heavy Hands", Description = "+15% heavy attack damage and +10% knockback.", Position = { X = -1, Y = 2 }, Requires = { "v_brawler" }, Cost = 2, MinLevel = 8, Effects = { HeavyDamage = { Mul = 0.15 }, KnockbackPower = { Mul = 0.1 } } },
	v_bulwark = { Branch = "Vanguard", Name = "Bulwark", Description = "Blocking removes 10% more damage and the perfect-block window is 0.08 s longer.", Position = { X = 1, Y = 2 }, Requires = { "v_thick_hide" }, Cost = 2, MinLevel = 8, Effects = { BlockReduction = { Add = 0.1 }, PerfectBlockWindow = { Add = 0.08 } } },
	v_second_wind = { Branch = "Vanguard", Name = "Second Wind", Description = "+2 health regen/s and +4 stamina regen/s.", Position = { X = 0, Y = 3 }, Requires = { "v_heavy_hands", "v_bulwark" }, RequiresAny = true, Cost = 2, MinLevel = 14, Effects = { HealthRegen = { Add = 2 }, StaminaRegen = { Add = 4 } } },
	v_bloodlust = { Branch = "Vanguard", Name = "Bloodlust", Description = "+3% life steal and +5% melee damage.", Position = { X = -1, Y = 4 }, Requires = { "v_second_wind" }, Cost = 3, MinLevel = 20, Effects = { LifeSteal = { Add = 0.03 }, MeleeDamage = { Mul = 0.05 } } },
	v_fortress = { Branch = "Vanguard", Name = "Fortress", Description = "+12% Max Health and +30% knockback resistance.", Position = { X = 1, Y = 4 }, Requires = { "v_second_wind" }, Cost = 3, MinLevel = 20, Effects = { MaxHealth = { Mul = 0.12 }, KnockbackResist = { Add = 0.3 } } },
	v_juggernaut = { Branch = "Vanguard", Name = "Juggernaut", Description = SkillTree.Mechanics.Juggernaut.Description, Position = { X = -1, Y = 5 }, Requires = { "v_bloodlust" }, Cost = 4, MinLevel = 30, Keystone = true, Mechanic = "Juggernaut", Effects = { MaxHealth = { Mul = 0.05 } } },
	v_earthshaker = { Branch = "Vanguard", Name = "Earthshaker", Description = SkillTree.Mechanics.Earthshaker.Description, Position = { X = 1, Y = 5 }, Requires = { "v_fortress" }, Cost = 4, MinLevel = 30, Keystone = true, Mechanic = "Earthshaker", Effects = { HeavyDamage = { Mul = 0.1 } } },

	------------------------------------------------------------------ PHANTOM
	p_quick_feet = { Branch = "Phantom", Name = "Quick Feet", Description = "+5% movement speed.", Position = { X = 0, Y = 0 }, Requires = {}, Cost = 1, MinLevel = 2, Effects = { MoveSpeed = { Mul = 0.05 } } },
	p_keen_eye = { Branch = "Phantom", Name = "Keen Eye", Description = "+4% critical chance.", Position = { X = -1, Y = 1 }, Requires = { "p_quick_feet" }, Cost = 1, MinLevel = 4, Effects = { CritChance = { Add = 0.04 } } },
	p_light_step = { Branch = "Phantom", Name = "Light Step", Description = "Dodging costs 15% less stamina. +15 Max Stamina.", Position = { X = 1, Y = 1 }, Requires = { "p_quick_feet" }, Cost = 1, MinLevel = 4, Effects = { DodgeCostReduction = { Add = 0.15 }, MaxStamina = { Add = 15 } } },
	p_lethal_precision = { Branch = "Phantom", Name = "Lethal Precision", Description = "+25% critical damage.", Position = { X = -1, Y = 2 }, Requires = { "p_keen_eye" }, Cost = 2, MinLevel = 8, Effects = { CritMultiplier = { Add = 0.25 } } },
	p_evasion = { Branch = "Phantom", Name = "Evasion", Description = "+0.08 s dodge invulnerability and +15% dodge distance.", Position = { X = 1, Y = 2 }, Requires = { "p_light_step" }, Cost = 2, MinLevel = 8, Effects = { DodgeIFrames = { Add = 0.08 }, DodgeDistance = { Mul = 0.15 } } },
	p_flurry = { Branch = "Phantom", Name = "Flurry", Description = "+8% attack speed.", Position = { X = 0, Y = 3 }, Requires = { "p_lethal_precision", "p_evasion" }, RequiresAny = true, Cost = 2, MinLevel = 14, Effects = { AttackSpeed = { Mul = 0.08 } } },
	p_assassin = { Branch = "Phantom", Name = "Assassin", Description = "+5% critical chance and +20% backstab critical chance.", Position = { X = -1, Y = 4 }, Requires = { "p_flurry" }, Cost = 3, MinLevel = 20, Effects = { CritChance = { Add = 0.05 }, BackstabCrit = { Add = 0.2 } } },
	p_marksman = { Branch = "Phantom", Name = "Marksman", Description = "+12% ranged damage and +10% projectile speed.", Position = { X = 1, Y = 4 }, Requires = { "p_flurry" }, Cost = 3, MinLevel = 20, Effects = { RangedDamage = { Mul = 0.12 }, ProjectileSpeed = { Mul = 0.1 } } },
	p_shadow_step = { Branch = "Phantom", Name = "Shadow Step", Description = SkillTree.Mechanics.ShadowStep.Description, Position = { X = -1, Y = 5 }, Requires = { "p_assassin" }, Cost = 4, MinLevel = 30, Keystone = true, Mechanic = "ShadowStep", Effects = { CritMultiplier = { Add = 0.1 } } },
	p_deadeye = { Branch = "Phantom", Name = "Deadeye", Description = SkillTree.Mechanics.Deadeye.Description, Position = { X = 1, Y = 5 }, Requires = { "p_marksman" }, Cost = 4, MinLevel = 30, Keystone = true, Mechanic = "Deadeye", Effects = { CritChance = { Add = 0.03 } } },

	------------------------------------------------------------------ ARCANIST
	a_attunement = { Branch = "Arcanist", Name = "Rift Attunement", Description = "+20 Max Energy.", Position = { X = 0, Y = 0 }, Requires = {}, Cost = 1, MinLevel = 2, Effects = { MaxEnergy = { Add = 20 } } },
	a_potency = { Branch = "Arcanist", Name = "Potency", Description = "+8% ability power.", Position = { X = -1, Y = 1 }, Requires = { "a_attunement" }, Cost = 1, MinLevel = 4, Effects = { AbilityPower = { Add = 0.08 } } },
	a_flow = { Branch = "Arcanist", Name = "Flow", Description = "+1.5 energy regen/s.", Position = { X = 1, Y = 1 }, Requires = { "a_attunement" }, Cost = 1, MinLevel = 4, Effects = { EnergyRegen = { Add = 1.5 } } },
	a_amplify = { Branch = "Arcanist", Name = "Amplify", Description = "+12% ability power.", Position = { X = -1, Y = 2 }, Requires = { "a_potency" }, Cost = 2, MinLevel = 8, Effects = { AbilityPower = { Add = 0.12 } } },
	a_haste = { Branch = "Arcanist", Name = "Haste", Description = "+6% cooldown reduction.", Position = { X = 1, Y = 2 }, Requires = { "a_flow" }, Cost = 2, MinLevel = 8, Effects = { CooldownReduction = { Add = 0.06 } } },
	a_overflow = { Branch = "Arcanist", Name = "Overflow", Description = "+30 Max Energy and +15% energy regen.", Position = { X = 0, Y = 3 }, Requires = { "a_amplify", "a_haste" }, RequiresAny = true, Cost = 2, MinLevel = 14, Effects = { MaxEnergy = { Add = 30 }, EnergyRegen = { Mul = 0.15 } } },
	a_resonance = { Branch = "Arcanist", Name = "Resonance", Description = "+15% ability power and abilities refund 10% energy on kill.", Position = { X = -1, Y = 4 }, Requires = { "a_overflow" }, Cost = 3, MinLevel = 20, Effects = { AbilityPower = { Add = 0.15 }, AbilityKillRefund = { Add = 0.1 } } },
	a_chrono_mastery = { Branch = "Arcanist", Name = "Chrono Mastery", Description = "+8% cooldown reduction and +10% ability duration.", Position = { X = 1, Y = 4 }, Requires = { "a_overflow" }, Cost = 3, MinLevel = 20, Effects = { CooldownReduction = { Add = 0.08 }, AbilityDuration = { Mul = 0.1 } } },
	a_overload = { Branch = "Arcanist", Name = "Rift Overload", Description = SkillTree.Mechanics.Overload.Description, Position = { X = -1, Y = 5 }, Requires = { "a_resonance" }, Cost = 4, MinLevel = 30, Keystone = true, Mechanic = "Overload", Effects = { AbilityPower = { Add = 0.05 } } },
	a_echo_cast = { Branch = "Arcanist", Name = "Echo Caster", Description = SkillTree.Mechanics.EchoCast.Description, Position = { X = 1, Y = 5 }, Requires = { "a_chrono_mastery" }, Cost = 4, MinLevel = 30, Keystone = true, Mechanic = "EchoCast", Effects = { CooldownReduction = { Add = 0.02 } } },
}

SkillTree.NodeList = {}
do
	for _, branch in ipairs(SkillTree.BranchList) do
		local ids = {}
		for id, node in pairs(SkillTree.Nodes) do
			if node.Branch == branch then
				table.insert(ids, id)
			end
		end
		table.sort(ids, function(a, b)
			local na, nb = SkillTree.Nodes[a], SkillTree.Nodes[b]
			if na.Position.Y ~= nb.Position.Y then
				return na.Position.Y < nb.Position.Y
			end
			return na.Position.X < nb.Position.X
		end)
		for _, id in ipairs(ids) do
			table.insert(SkillTree.NodeList, id)
		end
	end
	for id, node in pairs(SkillTree.Nodes) do
		node.Id = id
		node.Keystone = node.Keystone == true
		node.RequiresAny = node.RequiresAny == true
	end
end

function SkillTree.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return SkillTree.Nodes[id]
end

function SkillTree.CanUnlock(nodeId: string, owned: { [string]: boolean }, level: number, skillPoints: number): (boolean, string?)
	local node = SkillTree.Get(nodeId)
	if not node then
		return false, "Unknown skill"
	end
	if owned[nodeId] then
		return false, "Already unlocked"
	end
	if level < node.MinLevel then
		return false, "Requires level " .. node.MinLevel
	end
	if skillPoints < node.Cost then
		return false, "Not enough skill points"
	end
	if #node.Requires > 0 then
		local have = 0
		for _, req in ipairs(node.Requires) do
			if owned[req] then
				have += 1
			end
		end
		if node.RequiresAny then
			if have == 0 then
				return false, "Requires a connected skill"
			end
		elseif have < #node.Requires then
			return false, "Requires previous skills"
		end
	end
	return true, nil
end

function SkillTree.HasMechanic(owned: { [string]: boolean }?, mechanic: string): boolean
	if not owned then
		return false
	end
	for id, has in pairs(owned) do
		if has then
			local node = SkillTree.Nodes[id]
			if node and node.Mechanic == mechanic then
				return true
			end
		end
	end
	return false
end

-- Total points needed to unlock every node.
function SkillTree.TotalCost(): number
	local n = 0
	for _, node in pairs(SkillTree.Nodes) do
		n += node.Cost
	end
	return n
end

return SkillTree
