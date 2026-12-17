--[[
	Config/Progression
	Levels, XP curve, stat / skill points, rebirth and the starting profile. Data only.

	Progression.LevelCap                 100
	Progression.XPCurve                  {Base, Exponent, Linear, Flat}: see Formulas.XPToNext
	Progression.StatPointsPerLevel       3
	Progression.SkillPointsPerLevel      1  (+BonusSkillPointEvery: extra point every 10th level)
	Progression.StatList / Progression.Stats[stat]   the four allocatable stats and their effects
	Progression.Rebirth                  requirements, rewards, stacking permanent bonuses
	Progression.DefaultProfile           exactly ARCHITECTURE §5 (never mutate; use NewProfile)
	Progression.NewPlayer                grants applied once to a brand-new profile
	Progression.NewProfile()             deep copy of DefaultProfile
	Progression.LevelRewards[level]      one-off milestone rewards {Shards?, Cores?, Text}
]]

local Progression = {}

Progression.LevelCap = 100

-- XPToNext(level) = floor(Base * level ^ Exponent + Linear * level + Flat)
-- Level 1 -> 160, 10 -> ~2.4K, 20 -> ~6.2K, 30 -> ~11K, 40 -> ~17K, 49 -> ~22.6K. Total 1->50 ~ 455K.
Progression.XPCurve = {
	Base = 60,
	Exponent = 1.5,
	Linear = 40,
	Flat = 60,
}

Progression.StatPointsPerLevel = 3
Progression.SkillPointsPerLevel = 1
Progression.BonusSkillPointEvery = 10 -- +1 extra skill point on levels 10, 20, 30...
Progression.MaxStatPerAttribute = 150

Progression.StatList = { "Power", "Vitality", "Agility", "Focus" }

-- Effects per allocated point (shared modifier map).
Progression.Stats = {
	Power = {
		Name = "Power",
		Description = "+2% weapon damage and +0.5% crit damage per point.",
		Icon = "⚔",
		Color = Color3.fromRGB(244, 63, 94),
		PerPoint = { Damage = { Mul = 0.02 }, CritMultiplier = { Add = 0.005 } },
	},
	Vitality = {
		Name = "Vitality",
		Description = "+15 Max Health, +0.5 Defense and +0.15 health regen per point.",
		Icon = "❤",
		Color = Color3.fromRGB(74, 222, 128),
		PerPoint = { MaxHealth = { Add = 15 }, Defense = { Add = 0.5 }, HealthRegen = { Add = 0.15 } },
	},
	Agility = {
		Name = "Agility",
		Description = "+0.4% crit chance, +0.4% move speed, +0.3% attack speed and +2 Max Stamina per point.",
		Icon = "➶",
		Color = Color3.fromRGB(34, 211, 238),
		PerPoint = { CritChance = { Add = 0.004 }, MoveSpeed = { Mul = 0.004 }, AttackSpeed = { Mul = 0.003 }, MaxStamina = { Add = 2 } },
	},
	Focus = {
		Name = "Focus",
		Description = "+1.2% ability power, +2 Max Energy, +0.05 energy regen and +0.2% cooldown reduction per point.",
		Icon = "✺",
		Color = Color3.fromRGB(139, 92, 246),
		PerPoint = { AbilityPower = { Add = 0.012 }, MaxEnergy = { Add = 2 }, EnergyRegen = { Add = 0.05 }, CooldownReduction = { Add = 0.002 } },
	},
}

-- One-off rewards granted on reaching a level for the first time in the current life.
Progression.LevelRewards = {
	[5] = { Shards = 200, Text = "Energy Shield can now be unlocked." },
	[10] = { Shards = 500, Cores = 1, Text = "Bonus skill point!" },
	[15] = { Shards = 900, Cores = 1, Text = "Gravity Control can now be unlocked." },
	[20] = { Shards = 1500, Cores = 2, Text = "Bonus skill point!" },
	[25] = { Shards = 2500, Cores = 2 },
	[30] = { Shards = 4000, Cores = 3, Text = "Keystone skills unlocked. Time Freeze can now be unlocked." },
	[40] = { Shards = 7000, Cores = 4, Text = "Bonus skill point!" },
	[50] = { Shards = 12000, Cores = 6, Text = "You can now Rebirth!" },
	[75] = { Shards = 30000, Cores = 12 },
	[100] = { Shards = 80000, Cores = 30, Text = "Maximum level reached!" },
}

Progression.Rebirth = {
	MinLevel = 50, -- level required for the first rebirth
	LevelPerRebirth = 5, -- each further rebirth requires +5 levels (capped at LevelCap)
	ShardCost = 10000, -- shards spent per rebirth: ShardCost * (1 + rebirths * ShardCostGrowth)
	ShardCostGrowth = 0.5,
	MaxRebirths = 25,
	-- What a rebirth does to the profile:
	Resets = { "Level", "XP", "Stats", "StatPoints" }, -- Level -> 1, XP -> 0, Stats -> 0, StatPoints -> 0
	Keeps = { "Shards", "Cores", "Inventory", "Equipped", "Materials", "Skills", "SkillPoints", "Abilities", "Hotbar", "Quests", "Transformations", "Discovered", "Counters", "Settings" },
	-- Rewards granted on each rebirth (n = new rebirth count).
	Rewards = { Cores = 10, CoresPerRebirth = 5, SkillPoints = 3, Shards = 0 },
	-- Permanent bonuses per rebirth (stack additively with every rebirth; modifier map).
	BonusPerRebirth = {
		Damage = { Mul = 0.08 },
		MaxHealth = { Mul = 0.06 },
		AbilityPower = { Add = 0.04 },
		XPBonus = { Add = 0.1 },
		ShardBonus = { Add = 0.08 },
		LootLuck = { Add = 0.03 },
	},
	-- Extra one-off unlocks at rebirth milestones.
	Milestones = {
		[1] = { Text = "Rift Berserker transformation unlocked.", Transformation = "rift_berserker" },
		[3] = { Text = "Starting stat points +6 every life.", BonusStatPoints = 6 },
		[4] = { Text = "Chrono Wraith transformation unlocked.", Transformation = "chrono_wraith" },
		[5] = { Text = "A Legendary Void Edge is forged in your name.", Items = { { Id = "void_edge", Rarity = "Legendary" } } },
		[6] = { Text = "Cosmic Titan transformation unlocked.", Transformation = "cosmic_titan" },
		[10] = { Text = "Void Ascendant transformation unlocked.", Transformation = "void_ascendant" },
	},
	-- Title shown next to the name (leaderboard / overhead) by rebirth count.
	Titles = {
		{ Min = 1, Title = "Reborn" },
		{ Min = 3, Title = "Rift-Touched" },
		{ Min = 5, Title = "Riftwalker" },
		{ Min = 10, Title = "Void-Born" },
		{ Min = 15, Title = "Collapse Survivor" },
		{ Min = 20, Title = "Ascendant" },
		{ Min = 25, Title = "Eternal" },
	},
}

-- ARCHITECTURE §5 profile, verbatim defaults.
Progression.ProfileVersion = 1

Progression.DefaultProfile = {
	Version = 1,
	Level = 1,
	XP = 0,
	Shards = 0,
	Cores = 0,
	Rebirths = 0,
	StatPoints = 0,
	Stats = { Power = 0, Vitality = 0, Agility = 0, Focus = 0 },
	SkillPoints = 0,
	Skills = {},
	Abilities = {},
	Hotbar = { "", "", "", "" },
	Inventory = {},
	Equipped = { Weapon = "", Armor = "", Trinket = "" },
	Materials = {},
	Quests = { Active = {}, Completed = {}, Tracked = "" },
	Transformations = { Unlocked = {}, Active = "" },
	Discovered = {},
	Counters = { Kills = 0, BossKills = 0, EventsSurvived = 0, PvPKills = 0, ChestsOpened = 0, PlayTime = 0 },
	Settings = { Music = 0.6, Sfx = 0.8, Shake = true, DamageNumbers = true, Graphics = "Auto", AutoSprint = false },
}

-- Applied once to a brand-new profile by DataService (§5).
Progression.NewPlayer = {
	Items = { { Id = "rift_blade", Rarity = "Common", Equip = true } },
	Abilities = { void_dash = 1 }, -- abilityId -> rank (Unlocked = true)
	Hotbar = { "void_dash", "", "", "" },
	Quest = "q_first_steps",
	TrackQuest = true,
	Shards = 50,
	Materials = { scrap = 5 },
}

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in pairs(t) do
		out[k] = deepCopy(v)
	end
	return out
end

function Progression.NewProfile()
	return deepCopy(Progression.DefaultProfile)
end

-- Level required for the next rebirth given the current rebirth count.
function Progression.RebirthLevel(rebirths: number): number
	return math.min(Progression.LevelCap, Progression.Rebirth.MinLevel + Progression.Rebirth.LevelPerRebirth * math.max(0, rebirths))
end

function Progression.RebirthShardCost(rebirths: number): number
	local r = Progression.Rebirth
	return math.floor(r.ShardCost * (1 + math.max(0, rebirths) * r.ShardCostGrowth))
end

function Progression.RebirthTitle(rebirths: number): string
	local title = ""
	for _, t in ipairs(Progression.Rebirth.Titles) do
		if rebirths >= t.Min then
			title = t.Title
		end
	end
	return title
end

-- Total stat points owned at a level (for respec / validation), including rebirth milestone bonus.
function Progression.TotalStatPoints(level: number, rebirths: number): number
	local bonus = 0
	for n, m in pairs(Progression.Rebirth.Milestones) do
		if rebirths >= n and m.BonusStatPoints then
			bonus += m.BonusStatPoints
		end
	end
	return math.max(0, level - 1) * Progression.StatPointsPerLevel + bonus
end

-- Skill points granted for reaching `level` from level - 1.
function Progression.SkillPointsForLevel(level: number): number
	local n = Progression.SkillPointsPerLevel
	if level % Progression.BonusSkillPointEvery == 0 then
		n += 1
	end
	return n
end

return Progression
