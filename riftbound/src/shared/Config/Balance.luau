--[[
	Config/Balance
	Global tuning numbers for combat, movement, economy, scaling and anti-abuse. Data only.
	Every server system reads its constants from here so tuning is one-file.
	See docs/CONFIG_REFERENCE.md for every field.
]]

local Balance = {}

-- Base player stats at level 1 before stat points, gear, skills and rebirths.
-- Keys are the canonical combat stat keys (see Formulas.StatDefaults / CONFIG_REFERENCE).
Balance.Player = {
	BaseMaxHealth = 100,
	HealthPerLevel = 10,
	BaseDefense = 0,
	BaseMaxStamina = 100,
	BaseStaminaRegen = 24, -- per second
	BaseMaxEnergy = 100,
	BaseEnergyRegen = 4, -- per second
	BaseHealthRegen = 1, -- per second, only out of combat
	OutOfCombatRegenMultiplier = 4, -- HealthRegen multiplier after OutOfCombatDelay
	OutOfCombatDelay = 6, -- seconds since last damage dealt/taken
	BaseWalkSpeed = 16,
	SprintSpeedMultiplier = 1.45,
	SprintStaminaPerSecond = 9,
	MaxWalkSpeed = 34,
	BaseCritChance = 0.05, -- used when no weapon is equipped
	BaseCritMultiplier = 1.5,
	UnarmedDamage = 6,
	UnarmedAttackSpeed = 2,
	UnarmedRange = 5,
	LevelDamagePerLevel = 0.03, -- weapon damage *= 1 + this * (level - 1)
	AbilityDamagePerLevel = 0.06, -- ability damage *= 1 + this * (level - 1)
}

-- Hard caps applied by Formulas.ComputeCombatStats.
Balance.Caps = {
	CritChance = 0.75,
	CritMultiplier = 4,
	CooldownReduction = 0.45,
	LifeSteal = 0.25,
	DamageReduction = 0.75,
	DotResist = 0.75,
	KnockbackResist = 1,
	BlockReduction = 0.95,
	DodgeCostReduction = 0.6,
	MoveSpeed = 34,
	AttackSpeed = 2.5, -- multiplier on weapon AttackSpeed
	VoidResist = 0.9,
	Thorns = 1,
}

Balance.Stamina = {
	RegenDelay = 0.8, -- seconds after spending before regen resumes
	LightAttackCost = 4,
	HeavyAttackCost = 14,
	RangedShotCost = 0,
	SpecialDefaultCost = 20,
	ExhaustedThreshold = 0, -- at or below: cannot dodge/heavy; light attacks still allowed
	ExhaustedRecover = 25, -- must regen to this before dodging again after exhaustion
}

Balance.Energy = {
	RegenDelay = 0.5,
	KillRefund = 3, -- energy on killing an enemy
	HitRefund = 0.5, -- energy per weapon hit (max once per swing)
}

Balance.Dodge = {
	StaminaCost = 22,
	IFrames = 0.32, -- seconds of invulnerability
	Distance = 16, -- studs
	Duration = 0.28, -- seconds of dash movement
	Cooldown = 0.55,
	PerfectDodgeWindow = 0.2, -- dodging within this of an enemy hit landing = "perfect"
	PerfectDodgeEnergy = 8,
}

Balance.Block = {
	DamageReduction = 0.65, -- fraction of incoming damage removed while blocking (frontal)
	FrontalAngle = 120, -- degrees: attacks from outside this arc are not blocked
	StaminaPerDamage = 0.35, -- stamina drained per point of damage blocked
	MinStamina = 5, -- guard breaks when stamina would drop below this
	GuardBreakStun = 1.1,
	PerfectWindow = 0.22, -- seconds after raising block
	PerfectReduction = 1, -- perfect block negates all damage
	PerfectStun = 1.2, -- stun applied to the melee attacker
	PerfectStaminaRefund = 12,
	PerfectEnergy = 6,
	MoveSpeedMultiplier = 0.45,
	RaiseCooldown = 0.35, -- min seconds between block raises (prevents perfect-block spam)
	MaxHold = 8,
}

Balance.Combo = {
	ResetTime = 1.1, -- seconds without a light attack resets the chain
	BufferTime = 0.25, -- input buffer window before the next swing is allowed
	FinisherKnockbackMultiplier = 2.2, -- last hit of a light chain
	HitStop = 0.05, -- client-side hit pause (seconds)
	MaxTargetsPerSwing = 8,
	RangeTolerance = 3, -- extra studs accepted for server hit validation (latency)
	AngleTolerance = 15, -- extra degrees for arc validation
}

Balance.Heavy = {
	MinCharge = 0.15, -- seconds; releasing earlier performs a light attack instead
	MaxHoldTime = 3, -- auto-release
	MoveSpeedMultiplier = 0.6,
}

Balance.Crit = {
	BaseChance = 0.05,
	BaseMultiplier = 1.5,
	BackstabBonusChance = 0.15, -- attacking from behind (angle > 120 from target facing)
}

Balance.Knockback = {
	BaseForce = 1, -- weapon Knockback values are studs/s of horizontal velocity
	UpwardFactor = 0.35,
	PlayerResistance = 0.6, -- knockback multiplier applied to players
	BossImmune = true,
	MaxVelocity = 140,
}

Balance.Stun = {
	MaxDuration = 2.5,
	DiminishWindow = 6, -- repeated stuns within this window are halved each time
}

Balance.StatusEffects = {
	Burn = { TickInterval = 0.5, MaxStacks = 3 },
	Poison = { TickInterval = 1, MaxStacks = 5 },
	Rend = { TickInterval = 0.5, MaxStacks = 1 },
	Slow = { MaxSlow = 0.7 },
	Root = { MaxDuration = 2.5 },
	Weaken = { MaxStacks = 3 },
}

Balance.Ranged = {
	MaxSimulatedProjectiles = 300, -- server-wide cap; oldest are culled
	MaxAimDeviation = 25, -- degrees between client Aim and character facing allowed
	MuzzleTolerance = 8, -- studs between claimed origin and the HRP
	ProjectileStep = 1 / 30, -- simulation step seconds
	HeadshotMultiplier = 1.25,
}

Balance.PvP = {
	DamageScale = 0.4, -- all player-vs-player damage is multiplied by this
	AbilityDamageScale = 0.35,
	CritMultiplierScale = 0.8,
	LifeStealScale = 0.5,
	StunScale = 0.5,
	SpawnProtection = 10, -- seconds after spawning
	ToggleCooldown = 15, -- seconds between PvPToggle changes
	ToggleOffCombatLock = 10, -- cannot toggle off within this many seconds of PvP combat
	KillShards = 40,
	KillShardsPerLevel = 2,
	KillXP = 120,
	KillStreakBonus = 0.1, -- +10% kill reward per streak level (max 10)
	SameVictimCooldown = 300, -- no rewards for killing the same player again within this
}

Balance.Respawn = {
	Time = 5, -- Players.RespawnTime
	DeathShardLossPercent = 0, -- no shard loss on death (casual-friendly)
	InvulnerableAfterRespawn = 3,
}

Balance.FallDamage = {
	Enabled = true,
	MinVelocity = 90, -- studs/s downward before damage
	DamagePerVelocity = 0.9, -- percent of MaxHealth per studs/s over the minimum ( * 0.01)
	MaxPercent = 0.6,
}

-- Enemy scaling (used by Formulas.EnemyStats).
Balance.Enemy = {
	HealthGrowth = 1.09, -- per level above/below BaseLevel (multiplicative)
	DamageGrowth = 1.07,
	DefenseGrowth = 1.05,
	XPGrowth = 1.08,
	ExtraPlayerHealth = 0.35, -- +35% health per additional nearby player
	ExtraPlayerRadius = 80,
	LevelVariance = 2, -- spawned level = zone tier level +- this
	ScalesToPlayerOffset = { Min = -1, Max = 2 }, -- ScalesToPlayer enemies: nearest player level + this
	AIUpdateRate = 8, -- Hz
	FarUpdateRate = 2, -- Hz when no player within AggroRange * 2
	DespawnDistance = 400, -- no player within this: despawn and free the spawn point
	RespawnTime = { Min = 12, Max = 22 },
	MaxPerSpawnPoint = 1,
	MaxEnemies = 140, -- server-wide hard cap
	EliteHealthMultiplier = 1,
	TelegraphMinimum = 0.35, -- windups shorter than this are raised to it
	CorpseTime = 2.5,
	DamageCreditWindow = 30, -- seconds a contributor stays eligible for rewards
	MinContributionPercent = 0.05, -- of max health, to receive XP/loot
	OverLevelXPPenalty = 0.08, -- per level the player is above enemy level + 5 (min 10% XP)
	UnderLevelXPBonus = 0.05, -- per level the enemy is above the player (max +50%)
}

Balance.Boss = {
	ContributionMinPercent = 0.02, -- of max health
	ArenaLeaveReset = 20, -- seconds with no player in the arena before reset + full heal
	HealthBarRadius = 200, -- BossState is sent to players within this
	ServerWideAnnounce = true,
	TelegraphColor = Color3.fromRGB(244, 63, 94),
}

-- Loot / economy.
Balance.Loot = {
	PickupRadius = 12,
	AutoPickup = true, -- drops go straight to inventory (ChestOpened / Notify show them)
	FullInventoryShardConversion = true, -- items are salvaged automatically when full
	LuckPerPoint = 1, -- Luck adds to rarity weight exponent (see Formulas.RarityWeights)
	ChestRespawn = { [1] = 180, [2] = 300, [3] = 480, [4] = 900 },
	ChestPromptDistance = 10,
	ChestOpenTime = 1.2, -- ProximityPrompt HoldDuration
	ResourceRespawn = 90,
	ResourceHits = 3,
	ResourceYield = { Min = 1, Max = 3 },
	ShardBonusPerPartyMember = 0.05,
	PartyShareRadius = 120,
}

Balance.Inventory = {
	Size = 60,
	MaxUpgrade = 12, -- absolute cap; per-rarity cap is Rarities.Defs[r].MaxUpgrade
	UpgradeDamagePerLevel = 0.08, -- weapon damage +8% per upgrade level
	UpgradeArmorPerLevel = 0.07,
	UpgradePassivePerLevel = 0.04,
	UpgradeBaseShards = 60, -- Formulas.UpgradeCost
	UpgradeShardGrowth = 1.45,
	UpgradeLevelFactor = 0.04, -- cost * (1 + MinLevel * this)
	UpgradeMaterial = { -- material per upgrade tier band
		{ MaxUpgrade = 3, Id = "scrap", Base = 4, PerLevel = 3 },
		{ MaxUpgrade = 6, Id = "rift_crystal", Base = 2, PerLevel = 1 },
		{ MaxUpgrade = 9, Id = "void_essence", Base = 1, PerLevel = 1 },
		{ MaxUpgrade = 12, Id = "cosmic_dust", Base = 1, PerLevel = 1 },
	},
	SalvageUpgradeRefund = 0.4, -- fraction of shard upgrade cost refunded on salvage
}

Balance.Economy = {
	MaxShards = 999999999,
	MaxCores = 999999,
	MaxMaterialStack = 99999,
	TradeTax = 0.05, -- shards removed from traded shard amounts
	TradeMinLevel = 5,
	TradeMaxItems = 8,
	TradeRange = 30,
	TradeConfirmDelay = 3, -- seconds the Confirm stage must stay open before Confirm works
	TradeRequestTimeout = 20,
}

Balance.Party = {
	MaxSize = 4,
	InviteTimeout = 30,
	XPShare = 0.5, -- party members within PartyShareRadius get this share of kill XP
}

Balance.Discovery = {
	ZoneXP = 150,
	ZoneXPPerLevel = 15, -- times zone recommended min level
	ZoneShards = 50,
	SecretXP = 600,
	SecretShards = 300,
	SecretCores = 1,
}

Balance.Autosave = {
	Interval = 120,
	PlayTimeTick = 60,
}

Balance.Settings = {
	-- Whitelisted SettingsAction keys and their allowed types/ranges.
	Music = { Type = "number", Min = 0, Max = 1 },
	Sfx = { Type = "number", Min = 0, Max = 1 },
	Shake = { Type = "boolean" },
	DamageNumbers = { Type = "boolean" },
	Graphics = { Type = "string", Options = { "Auto", "Low", "Medium", "High" } },
	AutoSprint = { Type = "boolean" },
}

-- Max calls per second per player for each remote (token bucket burst = rate, min 1).
Balance.RateLimits = {
	CombatAction = 14,
	UseAbility = 6,
	InventoryAction = 8,
	SkillAction = 6,
	QuestAction = 4,
	ShopAction = 3,
	PartyAction = 3,
	TradeAction = 8,
	SettingsAction = 3,
	RebirthAction = 0.5,
	TransformAction = 1,
	PvPToggle = 1,
	Sprint = 4,
	GetSnapshot = 1,
	GetLeaderboard = 1,
	Default = 5,
}

-- Validation bounds for remote arguments.
Balance.Validation = {
	MaxVectorMagnitude = 20000,
	MaxStringLength = 64,
	MaxUidLength = 48,
	MaxTableKeys = 32,
	MaxAimDistance = 600,
}

-- Camera / feel numbers shared by client controllers.
Balance.Feel = {
	HitShake = 0.12,
	CritShake = 0.22,
	HeavyShake = 0.3,
	BossShake = 0.6,
	ShakeFalloff = 80, -- studs
	DamageNumberLifetime = 0.9,
	MaxDamageNumbers = 40,
	LockOnRange = 60,
	FOV = 70,
	SprintFOV = 78,
}

return Balance
