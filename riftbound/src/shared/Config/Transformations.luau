--[[
	Config/Transformations
	Rare timed transformations. Data only.

	Transformations.List          ordered ids
	Transformations.Defs[id]      definition (see docs/CONFIG_REFERENCE.md)
	Transformations.Get(id)       def or nil
	Transformations.MeetsUnlock(def, profile) -> boolean   unlock check against a profile

	Unlock: a transformation is unlocked (profile.Transformations.Unlocked[id] = true) when ANY of:
	  * the player owns Unlock.Material (claiming consumes one; these materials drop from bosses:
	    titan_spark = rift_colossus, chrono_core = prototype_omega, void_heart = void_sovereign)
	  * profile.Rebirths >= Unlock.Rebirths (when given)
	and profile.Level >= Unlock.MinLevel. Transformations.MeetsUnlock implements this check.
	Modifiers use the shared modifier map ({[stat] = {Add?, Mul?}}), applied on top of every
	other source while active. Activation spends ActivationCost then starts Duration; Cooldown
	starts when the transformation ends.
]]

local Transformations = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Transformations.List = { "rift_berserker", "chrono_wraith", "cosmic_titan", "void_ascendant" }

Transformations.Defs = {
	rift_berserker = {
		Id = "rift_berserker",
		Name = "Rift Berserker",
		Description = "The rift floods your veins. Hit faster and harder, heal from every blow, and shrug off staggers.",
		Icon = "♆",
		Rarity = "Epic",
		Color = rgb(244, 63, 94),
		SecondaryColor = rgb(251, 146, 60),
		Unlock = { Rebirths = 1, MinLevel = 20, Text = "Rebirth once" },
		Duration = 20,
		Cooldown = 150,
		ActivationCost = { Energy = 60, Cores = 0 },
		Modifiers = {
			Damage = { Mul = 0.3 },
			AttackSpeed = { Mul = 0.25 },
			LifeSteal = { Add = 0.06 },
			KnockbackResist = { Add = 0.6 },
			MoveSpeed = { Mul = 0.1 },
		},
		Mechanics = { StunImmune = true },
		Visual = {
			SizeScale = 1.12,
			BodyColor = rgb(127, 29, 29),
			Material = Enum.Material.Neon,
			MaterialParts = { "UpperTorso", "LowerTorso", "Torso" }, -- parts recoloured/rematerialed
			Highlight = { FillColor = rgb(244, 63, 94), OutlineColor = rgb(254, 202, 202), FillTransparency = 0.75, OutlineTransparency = 0.2 },
			Particles = { Color = rgb(244, 63, 94), Rate = 30, Size = 0.5, Speed = 4, LightEmission = 1, Lifetime = 0.8 },
			Aura = { Color = rgb(244, 63, 94), Range = 14, Brightness = 2 },
			Trail = { Color = rgb(251, 146, 60), Lifetime = 0.25 },
			Wings = false,
			Halo = false,
		},
		Sounds = { Activate = "Transform", End = "TransformEnd" },
	},

	chrono_wraith = {
		Id = "chrono_wraith",
		Name = "Chrono Wraith",
		Description = "Slip half outside of time. Abilities recharge at a frantic pace, dodges leave time-echoes and you move like a ghost.",
		Icon = "⌛",
		Rarity = "Mythic",
		Color = rgb(45, 212, 191),
		SecondaryColor = rgb(224, 242, 254),
		Unlock = { Material = "chrono_core", Rebirths = 4, MinLevel = 32, Text = "Chrono Core (Prototype Omega) or 4 rebirths" },
		Duration = 22,
		Cooldown = 180,
		ActivationCost = { Energy = 80, Cores = 1 },
		Modifiers = {
			CooldownReduction = { Add = 0.3 },
			MoveSpeed = { Mul = 0.3 },
			DodgeIFrames = { Add = 0.15 },
			DodgeCostReduction = { Add = 0.5 },
			EnergyRegen = { Mul = 1.0 },
			AbilityPower = { Add = 0.2 },
		},
		Mechanics = { DodgeEcho = true, EchoDamagePercent = 0.6 }, -- dodging leaves an echo that explodes after 0.6 s
		Visual = {
			SizeScale = 1.0,
			BodyColor = rgb(204, 251, 241),
			Material = Enum.Material.ForceField,
			MaterialParts = { "UpperTorso", "LowerTorso", "Torso", "LeftUpperArm", "RightUpperArm", "Left Arm", "Right Arm" },
			Highlight = { FillColor = rgb(45, 212, 191), OutlineColor = rgb(224, 242, 254), FillTransparency = 0.7, OutlineTransparency = 0.1 },
			Particles = { Color = rgb(153, 246, 228), Rate = 22, Size = 0.35, Speed = 2, LightEmission = 1, Lifetime = 1.4 },
			Aura = { Color = rgb(45, 212, 191), Range = 16, Brightness = 2 },
			Trail = { Color = rgb(45, 212, 191), Lifetime = 0.5 },
			Wings = false,
			Halo = true,
		},
		Sounds = { Activate = "Freeze", End = "Shatter" },
	},

	cosmic_titan = {
		Id = "cosmic_titan",
		Name = "Cosmic Titan",
		Description = "Swell to colossal size with starlight for skin. Massive health, crushing blows and unstoppable momentum.",
		Icon = "✺",
		Rarity = "Mythic",
		Color = rgb(251, 191, 36),
		SecondaryColor = rgb(34, 211, 238),
		Unlock = { Material = "titan_spark", Rebirths = 6, MinLevel = 35, Text = "Titan Spark (Rift Colossus) or 6 rebirths" },
		Duration = 25,
		Cooldown = 210,
		ActivationCost = { Energy = 100, Cores = 1 },
		Modifiers = {
			MaxHealth = { Mul = 0.8 },
			Defense = { Mul = 0.5 },
			Damage = { Mul = 0.45 },
			HeavyDamage = { Mul = 0.25 },
			KnockbackResist = { Add = 1 },
			KnockbackPower = { Mul = 0.6 },
			MoveSpeed = { Mul = -0.1 },
			AttackSpeed = { Mul = -0.1 },
		},
		Mechanics = { StunImmune = true, HealOnActivate = 0.5, StompRadius = 10, StompDamagePercent = 0.3 }, -- heavy hits stomp
		Visual = {
			SizeScale = 1.8,
			BodyColor = rgb(30, 27, 75),
			Material = Enum.Material.Neon,
			MaterialParts = { "UpperTorso", "LowerTorso", "Torso" },
			Highlight = { FillColor = rgb(251, 191, 36), OutlineColor = rgb(34, 211, 238), FillTransparency = 0.8, OutlineTransparency = 0.1 },
			Particles = { Color = rgb(253, 230, 138), Rate = 40, Size = 0.6, Speed = 3, LightEmission = 1, Lifetime = 1.5 },
			Aura = { Color = rgb(251, 191, 36), Range = 24, Brightness = 3 },
			Trail = { Color = rgb(34, 211, 238), Lifetime = 0.4 },
			Wings = false,
			Halo = true,
		},
		Sounds = { Activate = "Transform", End = "TransformEnd" },
	},

	void_ascendant = {
		Id = "void_ascendant",
		Name = "Void Ascendant",
		Description = "Wear the Sovereign's crown. Void wings, abilities that tear reality and a body the void will not harm.",
		Icon = "♛",
		Rarity = "Cosmic",
		Color = rgb(139, 92, 246),
		SecondaryColor = rgb(196, 181, 253),
		Unlock = { Material = "void_heart", Rebirths = 10, MinLevel = 45, Text = "Void Heart (Void Sovereign) or 10 rebirths" },
		Duration = 30,
		Cooldown = 240,
		ActivationCost = { Energy = 100, Cores = 2 },
		Modifiers = {
			Damage = { Mul = 0.5 },
			AbilityPower = { Add = 0.6 },
			CritChance = { Add = 0.15 },
			CritMultiplier = { Add = 0.5 },
			MoveSpeed = { Mul = 0.2 },
			MaxEnergy = { Add = 50 },
			EnergyRegen = { Mul = 1.5 },
			VoidResist = { Add = 0.9 },
			LifeSteal = { Add = 0.05 },
		},
		Mechanics = { Hover = true, HoverHeight = 3, VoidPulseInterval = 3, VoidPulseRadius = 12, VoidPulseDamagePercent = 0.4 },
		Visual = {
			SizeScale = 1.25,
			BodyColor = rgb(17, 12, 32),
			Material = Enum.Material.Glass,
			MaterialParts = { "UpperTorso", "LowerTorso", "Torso", "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg", "Left Arm", "Right Arm", "Left Leg", "Right Leg" },
			Highlight = { FillColor = rgb(76, 29, 149), OutlineColor = rgb(196, 181, 253), FillTransparency = 0.6, OutlineTransparency = 0 },
			Particles = { Color = rgb(167, 139, 250), Rate = 45, Size = 0.5, Speed = 2.5, LightEmission = 1, Lifetime = 1.6 },
			Aura = { Color = rgb(139, 92, 246), Range = 22, Brightness = 3 },
			Trail = { Color = rgb(196, 181, 253), Lifetime = 0.6 },
			Wings = true,
			WingColor = rgb(124, 58, 237),
			Halo = true,
		},
		Sounds = { Activate = "BossRoar", End = "TransformEnd" },
	},
}

function Transformations.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Transformations.Defs[id]
end

function Transformations.MeetsUnlock(def, profile): boolean
	if not def or type(profile) ~= "table" then
		return false
	end
	local u = def.Unlock
	if (profile.Level or 1) < (u.MinLevel or 1) then
		return false
	end
	if u.Rebirths and (profile.Rebirths or 0) >= u.Rebirths then
		return true
	end
	if u.Material and profile.Materials and (profile.Materials[u.Material] or 0) >= 1 then
		return true
	end
	return false
end

return Transformations
