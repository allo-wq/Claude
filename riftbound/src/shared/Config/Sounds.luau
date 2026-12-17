--[[
	Config/Sounds
	Named sound definitions. Data only. Every Id is a built-in rbxasset://sounds/ file that
	ships with the Roblox client; distinct named sounds are made by varying PlaybackSpeed and
	Volume. Never add an external asset id here.

	Sounds.Defs[name] = { Id: string, Volume: number, PlaybackSpeed: number, Looped: boolean?,
	                      RollOffMaxDistance: number?, Group: "Combat"|"UI"|"World"|"Ambient" }
	Sounds.Get(name) -> def or nil (no fallback; callers should nil-check)

	Play 3D sounds by parenting a Sound (or an Attachment holding one) to the source part;
	play 2D/UI sounds from SoundService:PlayLocalSound or a Sound in PlayerGui. Multiply
	Volume by the player's Settings.Sfx (or Settings.Music for Group "Ambient").
]]

local Sounds = {}

local BASE = "rbxasset://sounds/"

local SLASH = BASE .. "swordslash.wav"
local LUNGE = BASE .. "swordlunge.wav"
local UNSHEATH = BASE .. "unsheath.wav"
local PING = BASE .. "electronicpingshort.wav"
local ROCKET_SHOT = BASE .. "Rocket shot.wav"
local ROCKET_WHOOSH = BASE .. "Rocket whoosh 01.wav"
local LAUNCH = BASE .. "Launching rocket.wav"
local COLLIDE = BASE .. "collide.wav"
local HIT = BASE .. "hit.wav"
local CLICK = BASE .. "clickfast.wav"
local GLASS = BASE .. "glassbreak.wav"
local SPLAT = BASE .. "splat.wav"
local UUHHH = BASE .. "uuhhh.mp3"
local JUMP = BASE .. "action_jump.mp3"
local FALLING = BASE .. "action_falling.mp3"
local GET_UP = BASE .. "action_get_up.mp3"
local WATER = BASE .. "impact_water.mp3"

export type SoundDef = {
	Id: string,
	Volume: number,
	PlaybackSpeed: number,
	Looped: boolean?,
	RollOffMaxDistance: number?,
	Group: string,
}

local function s(id: string, volume: number, speed: number, group: string, extra: { [string]: any }?): SoundDef
	local def: SoundDef = {
		Id = id,
		Volume = volume,
		PlaybackSpeed = speed,
		Group = group,
		Looped = false,
		RollOffMaxDistance = 140,
	}
	if extra then
		for k, v in pairs(extra) do
			(def :: any)[k] = v
		end
	end
	return def
end

Sounds.Defs = {
	-- Combat: melee ----------------------------------------------------------------------
	Swing = s(SLASH, 0.5, 1.15, "Combat"),
	SwingAlt = s(SLASH, 0.5, 1.3, "Combat"),
	HeavySwing = s(LUNGE, 0.65, 0.8, "Combat"),
	SpecialSwing = s(LUNGE, 0.7, 1.1, "Combat"),
	Unsheath = s(UNSHEATH, 0.5, 1, "Combat"),
	HitFlesh = s(HIT, 0.55, 1.05, "Combat"),
	HitHeavy = s(HIT, 0.75, 0.7, "Combat"),
	HitMetal = s(COLLIDE, 0.6, 1.4, "Combat"),
	Crit = s(HIT, 0.85, 1.45, "Combat"),
	Block = s(COLLIDE, 0.6, 1.2, "Combat"),
	PerfectBlock = s(PING, 0.8, 0.8, "Combat"),
	GuardBreak = s(GLASS, 0.6, 1.3, "Combat"),
	Dodge = s(ROCKET_WHOOSH, 0.35, 2.2, "Combat"),
	Whoosh = s(ROCKET_WHOOSH, 0.4, 1.6, "Combat"),
	Hurt = s(UUHHH, 0.45, 1.1, "Combat"),
	Death = s(UUHHH, 0.7, 0.75, "Combat"),
	Stun = s(PING, 0.5, 0.55, "Combat"),
	Burn = s(ROCKET_WHOOSH, 0.3, 0.6, "Combat"),
	Poison = s(SPLAT, 0.35, 0.8, "Combat"),
	Heal = s(PING, 0.4, 1.6, "Combat"),

	-- Combat: ranged ---------------------------------------------------------------------
	PulseShot = s(ROCKET_SHOT, 0.35, 2.4, "Combat"),
	BowShot = s(ROCKET_WHOOSH, 0.45, 2.8, "Combat"),
	BowDraw = s(UNSHEATH, 0.35, 0.6, "Combat"),
	CannonShot = s(ROCKET_SHOT, 0.7, 0.85, "Combat"),
	ChargeShot = s(LAUNCH, 0.55, 1.4, "Combat"),
	ProjectileHit = s(COLLIDE, 0.45, 1.7, "Combat"),

	-- Abilities --------------------------------------------------------------------------
	AbilityDash = s(ROCKET_WHOOSH, 0.6, 1.9, "Combat"),
	ShieldUp = s(PING, 0.6, 0.65, "Combat"),
	Charge = s(LAUNCH, 0.55, 0.7, "Combat"),
	Explosion = s(ROCKET_SHOT, 0.9, 0.55, "Combat", { RollOffMaxDistance = 260 }),
	GravityPulse = s(LAUNCH, 0.6, 0.45, "Combat"),
	Slam = s(COLLIDE, 0.9, 0.5, "Combat", { RollOffMaxDistance = 220 }),
	CloneSpawn = s(ROCKET_WHOOSH, 0.5, 0.75, "Combat"),
	Freeze = s(GLASS, 0.6, 0.55, "Combat"),
	Shatter = s(GLASS, 0.8, 1.05, "Combat"),
	Glitch = s(PING, 0.5, 2.6, "Combat"),
	Transform = s(LAUNCH, 0.8, 0.6, "Combat", { RollOffMaxDistance = 220 }),
	TransformEnd = s(ROCKET_WHOOSH, 0.5, 0.5, "Combat"),

	-- Enemies & bosses -------------------------------------------------------------------
	Telegraph = s(PING, 0.35, 0.45, "Combat"),
	EnemyAttack = s(SLASH, 0.45, 0.8, "Combat"),
	EnemySpawn = s(ROCKET_WHOOSH, 0.4, 0.9, "Combat"),
	EnemyDeath = s(SPLAT, 0.5, 0.9, "Combat"),
	RobotDeath = s(COLLIDE, 0.6, 0.6, "Combat"),
	BossRoar = s(UUHHH, 1, 0.35, "Combat", { RollOffMaxDistance = 600 }),
	BossPhase = s(LAUNCH, 0.9, 0.4, "Combat", { RollOffMaxDistance = 600 }),
	BossDefeated = s(GLASS, 1, 0.45, "UI"),

	-- World / events ---------------------------------------------------------------------
	EventWarn = s(PING, 0.8, 0.5, "UI"),
	EventStart = s(LAUNCH, 0.7, 0.5, "UI"),
	EventEnd = s(PING, 0.6, 1.2, "UI"),
	Meteor = s(LAUNCH, 0.8, 0.8, "World", { RollOffMaxDistance = 300 }),
	MeteorImpact = s(ROCKET_SHOT, 1, 0.45, "World", { RollOffMaxDistance = 300 }),
	Thunder = s(ROCKET_SHOT, 0.9, 0.3, "World", { RollOffMaxDistance = 500 }),
	GravityShift = s(LAUNCH, 0.7, 0.35, "World"),
	Portal = s(ROCKET_WHOOSH, 0.6, 0.45, "World"),
	FrostTick = s(GLASS, 0.25, 1.8, "World"),
	Corruption = s(PING, 0.4, 3.0, "World"),
	Jump = s(JUMP, 0.4, 1, "World"),
	Land = s(GET_UP, 0.4, 1, "World"),
	Fall = s(FALLING, 0.4, 1, "World"),
	Splash = s(WATER, 0.6, 1, "World"),
	ChestOpen = s(UNSHEATH, 0.7, 0.7, "World"),
	ResourceHit = s(COLLIDE, 0.5, 1.6, "World"),
	ResourceBreak = s(GLASS, 0.5, 1.4, "World"),
	PropBreak = s(COLLIDE, 0.7, 0.75, "World"),
	Discover = s(PING, 0.7, 0.9, "UI"),
	SecretFound = s(PING, 0.8, 1.3, "UI"),

	-- Ambient loops ----------------------------------------------------------------------
	Wind = s(ROCKET_WHOOSH, 0.25, 0.35, "Ambient", { Looped = true }),
	StormWind = s(ROCKET_WHOOSH, 0.5, 0.25, "Ambient", { Looped = true }),
	RiftHum = s(LAUNCH, 0.18, 0.3, "Ambient", { Looped = true }),
	LabHum = s(LAUNCH, 0.15, 0.4, "Ambient", { Looped = true }),
	FireCrackle = s(ROCKET_WHOOSH, 0.2, 0.5, "Ambient", { Looped = true }),

	-- Progression / loot / UI ------------------------------------------------------------
	LevelUp = s(PING, 0.9, 0.75, "UI"),
	Loot = s(PING, 0.5, 1.4, "UI"),
	RareLoot = s(PING, 0.65, 1.1, "UI"),
	LegendaryLoot = s(GLASS, 0.8, 0.7, "UI"),
	Coin = s(CLICK, 0.4, 1.6, "UI"),
	Equip = s(UNSHEATH, 0.55, 1.2, "UI"),
	Salvage = s(COLLIDE, 0.5, 1.1, "UI"),
	Upgrade = s(PING, 0.7, 1.25, "UI"),
	UpgradeFail = s(COLLIDE, 0.5, 0.6, "UI"),
	Purchase = s(CLICK, 0.6, 0.8, "UI"),
	QuestAccept = s(PING, 0.5, 1.0, "UI"),
	QuestComplete = s(PING, 0.8, 1.15, "UI"),
	SkillUnlock = s(PING, 0.7, 0.95, "UI"),
	Rebirth = s(LAUNCH, 0.9, 0.5, "UI"),
	UIClick = s(CLICK, 0.45, 1, "UI"),
	UIHover = s(CLICK, 0.18, 1.6, "UI"),
	UIOpen = s(ROCKET_WHOOSH, 0.25, 2.6, "UI"),
	UIClose = s(ROCKET_WHOOSH, 0.2, 3.0, "UI"),
	Notify = s(PING, 0.45, 1.25, "UI"),
	Error = s(COLLIDE, 0.4, 0.55, "UI"),
	TradeRequest = s(PING, 0.6, 1.5, "UI"),
	PartyInvite = s(PING, 0.6, 1.35, "UI"),
	Countdown = s(CLICK, 0.6, 0.7, "UI"),
}

function Sounds.Get(name: string?): SoundDef?
	if type(name) ~= "string" then
		return nil
	end
	return Sounds.Defs[name]
end

return Sounds
