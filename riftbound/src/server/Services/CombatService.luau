--[[
	CombatService (group G, Priority 20)
	Server-authoritative damage pipeline and player weapon combat.

	Public API (SERVER_API.md)
	  DealDamage(source, targetHumanoid, amount, opts) -> number dealt
	      source: Player | Model (enemy / boss / decoy; a decoy credits its Owner player) | nil
	      opts: {Kind = "Physical"|"Ability"|"Dot"|"Environment"|"True", Crit, Knockback, KnockbackDir,
	             Stun, IgnoreBlock, IgnoreIFrames, Melee, Position, NoNumber, NoLifeSteal, AbilityId,
	             ArmorPierce? (extra: fraction of defense ignored), DefenseApplied? (extra: caller already
	             applied Formulas.ApplyDefense, e.g. EnemyAttacks), Reflected? (internal: no thorns/reflect)}
	      `amount` is the raw attack damage; defense (Formulas.ApplyDefense with the attacker's level)
	      is applied here for Physical and Ability damage. Dot / Environment / True skip defense.
	  Heal(targetHumanoid, amount, sourcePlayer?) -> healed
	  ApplyStatus(targetModel, kind, params, sourcePlayer?) -> bool   (Modules/Gameplay/Status)
	  IsStunned(model), IsInvulnerable(model), Knockback(model, dir, force), SetInvulnerable(model, seconds)
	  AddShield(player, amount, duration, opts {Reflect, BreakDamage, Radius, HealOnExpire, OnEnd,
	            OnAbsorb? (extra: function(absorbed, remaining))}), GetShield(player)
	      OnEnd(reason "Break"|"Expire"|"Replaced"|"Death", remaining)
	  Signals: CombatService.Damaged(sourcePlayer?, sourceModel?, targetModel, dealt, opts)
	           CombatService.Killed(sourcePlayer?, sourceModel?, targetModel)
	  Extras (not in SERVER_API, used by AbilityService): Dash(model, dir, distance, duration) -> endPos,
	           CanHitTarget(player, targetEntry) -> bool, IsDodging(model) -> bool.

	Remote owned: CombatAction (C->S) action, data:
	  "Light"   {Aim=Vector3?}            light combo swing (ranged weapons fire instead)
	  "Heavy"   {Phase="Start"|"Release", Aim=Vector3?}   charge then release
	  "Block"   {On=bool}
	  "Dodge"   {Dir=Vector3}
	  "Fire"    {Aim=Vector3}             ranged shot
	  "Special" {Aim=Vector3?}            weapon special
	  Aim is a world-space target point; a vector of magnitude <= 1.01 is read as a direction.

	Character attributes written: Blocking (bool), Dodging (bool), Shield (number),
	  SpecialReadyAt (workspace:GetServerTimeNow() when the weapon special is ready again),
	  HeavyCharging (bool), Overcharged (bool). Status attributes come from Modules/Gameplay/Status.

	CombatFX payloads ({Kind, Source, Pos, Dir, Extra}); fired to players near the event:
	  "Swing"          Source=character, Pos=root, Dir=look, Extra={Index, Heavy, WeaponId, Finisher, Count,
	                   Ranged, Charge, Sound}
	  "HeavyCharge"    Source=character, Extra={WeaponId, ChargeTime, MaxCharge}       (charge started)
	  "HeavyCancel"    Source=character                                               (charge dropped)
	  "Hit"            Source=victim model, Pos, Extra={Amount, Crit, DamageKind, Attacker=model?, Sound}
	  "Special"        Source=character, Pos=root, Dir=aim, Extra={Id, Kind, Radius, Range, Duration,
	                   Hits, Angle, WeaponId, Target=Vector3?, EndPos=Vector3? (Lunge)}
	  "SpecialHit"     Pos, Extra={Id, Kind, Radius, Index}   one impact / tick of a multi-hit special
	                   (Volley strike, Whirlwind/Reap/GroundSlam pulse, Singularity crush, Beam tick
	                   with Extra.EndPos)
	  "Dodge"          Source=character, Pos=start, Dir=dir, Extra={Distance, Duration, EndPos}
	  "PerfectDodge"   Source=character, Pos
	  "Block"          Source=blocker, Pos, Extra={Amount (blocked)}
	  "PerfectBlock"   Source=blocker, Pos, Extra={Attacker=model?}
	  "GuardBreak"     Source=blocker, Pos
	  "Shockwave"      Pos, Extra={Radius, Color?}       Earthshaker / titan stomp / heavy AoE / shield break
	  "Chain"          Pos, Extra={Points={Vector3}}     chain lightning proc
	  "Echo"           Pos, Source=target                Echo proc / dodge echo detonation
	  "ShieldBreak"    Source=character, Pos, Extra={Radius}
	  "Projectile" / "ProjectileEnd" / "ProjectileFreeze"  from Modules/Gameplay/Projectiles
	DamageNumber {Pos, Amount, Crit, Kind} goes to the attacking player (and a decoy's owner) and to
	  a damaged player. Kinds: Physical, Ability, Player (damage taken), Heal, Block, Dodge.

	Respawn: Players.RespawnTime = Balance.Respawn.Time; spawn protection SetInvulnerable
	(Balance.Respawn.InvulnerableAfterRespawn); fall damage from freefall height (Balance.FallDamage),
	disabled during gravity_collapse and while a Hover transformation is active.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Balance = require(Config:WaitForChild("Balance"))
local Items = require(Config:WaitForChild("Items"))
local Enemies = require(Config:WaitForChild("Enemies"))
local Bosses = require(Config:WaitForChild("Bosses"))
local SkillTree = require(Config:WaitForChild("SkillTree"))
local Transformations = require(Config:WaitForChild("Transformations"))

local Modules = script.Parent.Parent:WaitForChild("Modules")
local Gameplay = Modules:WaitForChild("Gameplay")
local Signal = require(Gameplay:WaitForChild("Signal"))
local Targets = require(Gameplay:WaitForChild("Targets"))
local Projectiles = require(Gameplay:WaitForChild("Projectiles"))
local Status = require(Gameplay:WaitForChild("Status"))

local CombatService = {
	Name = "CombatService",
	Priority = 20,
}

CombatService.Damaged = Signal.new()
CombatService.Killed = Signal.new()

local FX_RADIUS = 260
local SWING_DELAY = 0.06
local UNARMED = {
	Range = Balance.Player.UnarmedRange,
	Arc = 90,
	HitboxDepth = 4,
	Knockback = 6,
	Combo = { Light = { 1, 1.1, 1.3 } },
}
local DEFAULT_PROJECTILE = { Speed = 160, Gravity = 0, Pierce = 0, Spread = 1, Count = 1, Lifetime = 1, Radius = 0.6, Explode = 0, Homing = 0, Size = 0.35 }
local DODGE_ECHO_RADIUS = 9
local DODGE_ECHO_DELAY = 0.6

local rng = Random.new()

-- Per-player combat state.
local states: { [Player]: any } = {}
-- model -> os.clock() until which it ignores damage
local invulnerable: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
-- player -> shield record
local shields: { [Player]: any } = {}
-- model -> cached defense
local defenseCache: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

------------------------------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------------------------------

local function now(): number
	return os.clock()
end

local function isNum(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatUnit(v: Vector3, fallback: Vector3): Vector3
	local f = flat(v)
	if f.Magnitude < 1e-3 then
		return fallback
	end
	return f.Unit
end

local function fx(pos: Vector3, payload)
	Net.FireNear(pos, FX_RADIUS, "CombatFX", payload)
end

local function getState(player: Player)
	local st = states[player]
	if not st then
		st = {
			ComboIndex = 0,
			LastLightAt = 0,
			NextAttackAt = 0,
			Buffered = false,
			HeavyStart = nil,
			HeavyToken = 0,
			Blocking = false,
			BlockRaisedAt = 0,
			LastBlockRaise = -10,
			BlockToken = 0,
			DodgeStart = -10,
			DodgeUntil = 0,
			IFramesUntil = 0,
			NextDodgeAt = 0,
			PerfectDodgeUsed = false,
			ShadowStepUntil = 0,
			SpecialReadyAt = 0,
			BusyUntil = 0,
			OverchargeUntil = 0,
			OverchargeRate = 1,
			OverchargePierce = 0,
		}
		states[player] = st
	end
	return st
end

local function modelOfHumanoid(h: Humanoid?): Model?
	if not h then
		return nil
	end
	local p = h.Parent
	if p and p:IsA("Model") then
		return p
	end
	return nil
end

local function ownerOfDecoy(model: Model): Player?
	local id = model:GetAttribute("Owner")
	if type(id) == "number" then
		return Players:GetPlayerByUserId(id)
	end
	return nil
end

------------------------------------------------------------------------------------------
-- Registry accessors
------------------------------------------------------------------------------------------

function CombatService:_stats(player: Player)
	local StatsService = self.Registry.StatsService
	if StatsService then
		local ok, stats = pcall(StatsService.GetCombatStats, StatsService, player)
		if ok and stats then
			return stats
		end
	end
	local DataService = self.Registry.DataService
	local profile = DataService and DataService:GetProfile(player)
	if profile then
		return Formulas.CombatStatsFromProfile(profile)
	end
	return Formulas.ComputeCombatStats({ Level = 1 })
end

function CombatService:_profile(player: Player)
	local DataService = self.Registry.DataService
	return DataService and DataService:GetProfile(player)
end

function CombatService:_level(player: Player): number
	local ProgressionService = self.Registry.ProgressionService
	if ProgressionService then
		local ok, lvl = pcall(ProgressionService.GetLevel, ProgressionService, player)
		if ok and isNum(lvl) then
			return lvl
		end
	end
	local profile = self:_profile(player)
	return (profile and profile.Level) or 1
end

function CombatService:_hasMechanic(player: Player?, mechanic: string): boolean
	if not player then
		return false
	end
	local profile = self:_profile(player)
	return profile ~= nil and SkillTree.HasMechanic(profile.Skills, mechanic)
end

function CombatService:_transformation(player: Player)
	local ProgressionService = self.Registry.ProgressionService
	if not ProgressionService then
		return nil
	end
	local ok, id = pcall(ProgressionService.GetActiveTransformation, ProgressionService, player)
	if ok and type(id) == "string" and id ~= "" then
		return Transformations.Get(id)
	end
	return nil
end

function CombatService:_spendStamina(player: Player, n: number): boolean
	local StatsService = self.Registry.StatsService
	if not StatsService or n <= 0 then
		return true
	end
	return StatsService:SpendStamina(player, n)
end

function CombatService:_giveStamina(player: Player, n: number)
	local StatsService = self.Registry.StatsService
	if StatsService and n > 0 then
		StatsService:GiveStamina(player, n)
	end
end

function CombatService:_spendEnergy(player: Player, n: number): boolean
	local StatsService = self.Registry.StatsService
	if not StatsService or n <= 0 then
		return true
	end
	return StatsService:SpendEnergy(player, n)
end

function CombatService:_giveEnergy(player: Player, n: number)
	local StatsService = self.Registry.StatsService
	if StatsService and n > 0 then
		StatsService:GiveEnergy(player, n)
	end
end

function CombatService:_isExhausted(player: Player): boolean
	local StatsService = self.Registry.StatsService
	if StatsService and StatsService.IsExhausted then
		return StatsService:IsExhausted(player)
	end
	return false
end

function CombatService:_speed(player: Player, key: string, mult: number?)
	local StatsService = self.Registry.StatsService
	if StatsService then
		StatsService:SetSpeedMultiplier(player, key, mult)
	end
end

function CombatService:_markCombat(player: Player?)
	local StatsService = self.Registry.StatsService
	if player and StatsService then
		StatsService:MarkCombat(player)
	end
end

------------------------------------------------------------------------------------------
-- Model properties (defense, level, knockback resist)
------------------------------------------------------------------------------------------

local function modelLevel(model: Model?): number
	local l = model and model:GetAttribute("Level")
	if isNum(l) then
		return l
	end
	return 1
end

local function modelDefense(model: Model): number
	local attr = model:GetAttribute("Defense")
	if isNum(attr) then
		return attr
	end
	local cached = defenseCache[model]
	if cached then
		return cached
	end
	local d = 0
	local bossId = model:GetAttribute("BossId")
	local boss = type(bossId) == "string" and Bosses.Get(bossId)
	if boss then
		d = boss.Defense or 0
	else
		local enemyId = model:GetAttribute("EnemyId")
		local def = type(enemyId) == "string" and Enemies.Get(enemyId)
		if def then
			d = Formulas.EnemyStats(def, modelLevel(model), 1).Defense
		end
	end
	defenseCache[model] = d
	return d
end

local function modelKnockbackResist(model: Model): number
	local attr = model:GetAttribute("KnockbackResist")
	if isNum(attr) then
		return math.clamp(attr, 0, 1)
	end
	local enemyId = model:GetAttribute("EnemyId")
	local def = type(enemyId) == "string" and Enemies.Get(enemyId)
	if def then
		return math.clamp(def.KnockbackResist or 0, 0, 1)
	end
	return 0
end

------------------------------------------------------------------------------------------
-- Movement helpers
------------------------------------------------------------------------------------------

-- Drives an assembly with a LinearVelocity for `duration` (replicates to client-owned characters).
local function driveVelocity(root: BasePart, velocity: Vector3, duration: number, name: string, keepVertical: boolean?)
	if root.Anchored then
		return
	end
	local old = root:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local att = Instance.new("Attachment")
	att.Name = name
	local lv = Instance.new("LinearVelocity")
	lv.Name = "Drive"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	if keepVertical then
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
		lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
		lv.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	else
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.VectorVelocity = velocity
	end
	lv.MaxForce = math.max(1, root.AssemblyMass) * 6000
	lv.Parent = att
	att.Parent = root
	Debris:AddItem(att, duration)
	-- Keep the momentum after the drive ends (server-owned assemblies).
	task.delay(duration, function()
		if root.Parent and not root.Anchored and keepVertical then
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X * 0.3, v.Y, v.Z * 0.3)
		end
	end)
end

-- Clamped travel distance along dir before a wall.
local function clearDistance(from: Vector3, dir: Vector3, distance: number, ignore: { Instance }?): number
	local params = Targets.WorldRayParams(ignore)
	local hit = workspace:Raycast(from, dir * distance, params)
	if hit then
		return math.max(0, (hit.Position - from).Magnitude - 2)
	end
	return distance
end

function CombatService:Dash(model: Model, dir: Vector3, distance: number, duration: number): Vector3?
	local root = Targets.RootOf(model)
	if not root or not isNum(distance) or not isNum(duration) or duration <= 0 then
		return nil
	end
	local d = flatUnit(dir, flatUnit(root.CFrame.LookVector, Vector3.new(0, 0, -1)))
	local dist = clearDistance(root.Position, d, math.max(0, distance), { model })
	if dist <= 0.5 then
		return root.Position
	end
	driveVelocity(root, d * (dist / duration), duration, "RiftDash", true)
	return root.Position + d * dist
end

function CombatService:Knockback(model: Model?, dir: Vector3?, force: number?)
	if not model or not force or not isNum(force) or force <= 0 then
		return
	end
	local root = Targets.RootOf(model)
	if not root or root.Anchored then
		return
	end
	local kind, player = Targets.Classify(model)
	if kind == "Boss" and Balance.Knockback.BossImmune then
		return
	end
	if kind == "Boss" then
		local bossId = model:GetAttribute("BossId")
		local boss = type(bossId) == "string" and Bosses.Get(bossId)
		if boss and boss.KnockbackImmune then
			return
		end
	end
	local resist = 0
	local scale = Balance.Knockback.BaseForce
	if player then
		resist = math.clamp(self:_stats(player).KnockbackResist or 0, 0, 1)
		scale *= Balance.Knockback.PlayerResistance
	else
		resist = modelKnockbackResist(model)
	end
	local f = force * scale * (1 - resist)
	if f <= 1 then
		return
	end
	local d = flatUnit(dir or Vector3.zero, flatUnit(-root.CFrame.LookVector, Vector3.new(0, 0, 1)))
	local v = d * f + Vector3.new(0, f * Balance.Knockback.UpwardFactor, 0)
	if v.Magnitude > Balance.Knockback.MaxVelocity then
		v = v.Unit * Balance.Knockback.MaxVelocity
	end
	driveVelocity(root, v, 0.14, "RiftKnock", false)
end

------------------------------------------------------------------------------------------
-- Status / invulnerability
------------------------------------------------------------------------------------------

function CombatService:ApplyStatus(targetModel: Model?, kind: string, params, sourcePlayer: Player?): boolean
	if type(kind) ~= "string" then
		return false
	end
	return Status.Apply(targetModel, kind, params, sourcePlayer, if sourcePlayer then sourcePlayer.Character else nil)
end

function CombatService:IsStunned(model: Model?): boolean
	return Status.IsStunned(model)
end

function CombatService:SetInvulnerable(model: Model?, seconds: number)
	if not model or not isNum(seconds) or seconds <= 0 then
		return
	end
	invulnerable[model] = math.max(invulnerable[model] or 0, now() + seconds)
end

function CombatService:IsDodging(model: Model?): boolean
	local player = model and Players:GetPlayerFromCharacter(model)
	if not player then
		return false
	end
	local st = states[player]
	return st ~= nil and st.DodgeUntil > now()
end

function CombatService:IsInvulnerable(model: Model?): boolean
	if not model then
		return false
	end
	if (invulnerable[model] or 0) > now() then
		return true
	end
	local player = Players:GetPlayerFromCharacter(model)
	local st = player and states[player]
	return st ~= nil and st.IFramesUntil > now()
end

------------------------------------------------------------------------------------------
-- Shields
------------------------------------------------------------------------------------------

function CombatService:GetShield(player: Player): number
	local s = shields[player]
	if s and s.EndsAt > now() then
		return s.Amount
	end
	return 0
end

local function setShieldAttr(player: Player, amount: number)
	local char = player.Character
	if char then
		char:SetAttribute("Shield", if amount > 0 then math.floor(amount + 0.5) else 0)
	end
end

function CombatService:_endShield(player: Player, reason: string)
	local s = shields[player]
	if not s then
		return
	end
	shields[player] = nil
	setShieldAttr(player, 0)
	local alive, char, hum, root = Net.IsAlive(player)
	if reason ~= "Replaced" and reason ~= "Death" and alive and root then
		if s.BreakDamage > 0 and s.Radius > 0 then
			fx(root.Position, { Kind = "ShieldBreak", Source = char, Pos = root.Position, Extra = { Radius = s.Radius } })
			self:_damageArea(player, root.Position, s.Radius, s.BreakDamage, {
				Kind = "Ability",
				AbilityId = "energy_shield",
				Knockback = 30,
			})
		end
		if reason == "Expire" and s.HealOnExpire > 0 and hum then
			self:Heal(hum, s.Max * s.HealOnExpire, player)
		end
	end
	if type(s.OnEnd) == "function" then
		task.spawn(s.OnEnd, reason, s.Amount)
	end
end

function CombatService:AddShield(player: Player, amount: number, duration: number, opts)
	if not isNum(amount) or amount <= 0 or not isNum(duration) or duration <= 0 then
		return
	end
	local o = if type(opts) == "table" then opts else {}
	if shields[player] then
		self:_endShield(player, "Replaced")
	end
	local token = {}
	local s = {
		Amount = amount,
		Max = amount,
		EndsAt = now() + duration,
		Reflect = if isNum(o.Reflect) then o.Reflect else 0,
		BreakDamage = if isNum(o.BreakDamage) then o.BreakDamage else 0,
		Radius = if isNum(o.Radius) then o.Radius else 0,
		HealOnExpire = if isNum(o.HealOnExpire) then o.HealOnExpire else 0,
		OnEnd = o.OnEnd,
		OnAbsorb = o.OnAbsorb,
		Token = token,
	}
	shields[player] = s
	setShieldAttr(player, amount)
	task.delay(duration, function()
		local cur = shields[player]
		if cur and cur.Token == token then
			self:_endShield(player, "Expire")
		end
	end)
end

------------------------------------------------------------------------------------------
-- Damage pipeline
------------------------------------------------------------------------------------------

local function damageNumber(player: Player?, pos: Vector3, amount: number, crit: boolean, kind: string)
	if player and player.Parent == Players then
		Net.FireClient(player, "DamageNumber", { Pos = pos, Amount = math.floor(amount + 0.5), Crit = crit, Kind = kind })
	end
end

-- Resolves (sourcePlayer, sourceModel) from a DealDamage source.
local function resolveSource(source: any): (Player?, Model?)
	if typeof(source) ~= "Instance" then
		return nil, nil
	end
	if source:IsA("Player") then
		return source, source.Character
	end
	if source:IsA("Model") then
		local player = Players:GetPlayerFromCharacter(source)
		if player then
			return player, source
		end
		if CollectionService:HasTag(source, "Decoy") then
			return ownerOfDecoy(source), source
		end
		return nil, source
	end
	return nil, nil
end

-- Is `target` (Targets entry) a valid hit for `player`'s attacks?
function CombatService:CanHitTarget(player: Player, entry): boolean
	if not entry or not entry.Model then
		return false
	end
	if entry.Kind == "Enemy" or entry.Kind == "Boss" then
		return true
	end
	if entry.Kind == "Player" then
		local victim = entry.Player
		if not victim or victim == player then
			return false
		end
		local PvPService = self.Registry.PvPService
		return PvPService ~= nil and PvPService:CanDamage(player, victim) == true
	end
	return false
end

-- Whether sourcePlayer/sourceModel may hurt the target at all (team rules).
function CombatService:_allowed(sourcePlayer: Player?, sourceModel: Model?, targetModel: Model, targetKind: string?, targetPlayer: Player?): boolean
	if sourceModel and sourceModel == targetModel then
		return false
	end
	local sourceKind = if sourceModel then (Targets.Classify(sourceModel)) else nil
	local fromPlayerSide = sourcePlayer ~= nil or sourceKind == "Player" or sourceKind == "Decoy"
	local fromEnemySide = sourceKind == "Enemy" or sourceKind == "Boss"
	if fromEnemySide then
		return targetKind == "Player" or targetKind == "Decoy"
	end
	if fromPlayerSide then
		if targetKind == "Enemy" or targetKind == "Boss" then
			return true
		end
		if targetKind == "Player" then
			if not sourcePlayer or not targetPlayer or sourcePlayer == targetPlayer then
				return false
			end
			local PvPService = self.Registry.PvPService
			return PvPService ~= nil and PvPService:CanDamage(sourcePlayer, targetPlayer) == true
		end
		return false
	end
	return true
end

function CombatService:DealDamage(source: any, targetHumanoid: Humanoid?, amount: number, opts): number
	if typeof(targetHumanoid) ~= "Instance" or not targetHumanoid:IsA("Humanoid") then
		return 0
	end
	local hum = targetHumanoid :: Humanoid
	if hum.Health <= 0 or not isNum(amount) or amount <= 0 then
		return 0
	end
	local targetModel = modelOfHumanoid(hum)
	if not targetModel or not targetModel.Parent then
		return 0
	end
	local o = if type(opts) == "table" then opts else {}
	local kind = if type(o.Kind) == "string" then o.Kind else "Physical"
	local sourcePlayer, sourceModel = resolveSource(source)
	local targetKind, targetPlayer = Targets.Classify(targetModel)
	if not self:_allowed(sourcePlayer, sourceModel, targetModel, targetKind, targetPlayer) then
		return 0
	end
	local t = now()
	local targetRoot = Targets.RootOf(targetModel)
	local pos = if typeof(o.Position) == "Vector3" then o.Position elseif targetRoot then targetRoot.Position else targetModel:GetPivot().Position
	local sourceRoot = sourceModel and Targets.RootOf(sourceModel)

	-- Invulnerability (spawn protection, ability i-frames).
	if kind ~= "True" and (invulnerable[targetModel] or 0) > t then
		return 0
	end
	-- Dodge i-frames.
	local tState = targetPlayer and states[targetPlayer]
	if tState and not o.IgnoreIFrames and kind ~= "True" and tState.IFramesUntil > t then
		if kind ~= "Dot" and kind ~= "Environment" then
			damageNumber(targetPlayer, pos, 0, false, "Dodge")
			if not tState.PerfectDodgeUsed and t - tState.DodgeStart <= Balance.Dodge.PerfectDodgeWindow + 0.1 then
				tState.PerfectDodgeUsed = true
				self:_perfectDodge(targetPlayer :: Player, tState)
			end
		end
		return 0
	end

	local dmg = amount
	local crit = o.Crit == true

	-- Attacker modifiers.
	if sourceModel then
		local weaken = Status.GetWeaken(sourceModel)
		if weaken > 0 then
			dmg *= math.max(0.1, 1 - weaken)
		end
	end
	if o.Melee and sourcePlayer and sourceModel and Players:GetPlayerFromCharacter(sourceModel) == sourcePlayer then
		local sh = Targets.HumanoidOf(sourceModel)
		if sh and sh.MaxHealth > 0 and sh.Health / sh.MaxHealth <= SkillTree.Mechanics.Juggernaut.HealthThreshold and self:_hasMechanic(sourcePlayer, "Juggernaut") then
			dmg *= SkillTree.Mechanics.Juggernaut.MeleeDamage
		end
	end
	-- Target modifiers.
	local amp = targetModel:GetAttribute("DamageAmp")
	if isNum(amp) and amp > 0 then
		dmg *= 1 + amp
	end

	-- Defense.
	local attackerLevel = if sourcePlayer then self:_level(sourcePlayer) else modelLevel(sourceModel)
	local targetStats = if targetPlayer then self:_stats(targetPlayer) else nil
	if (kind == "Physical" or kind == "Ability") and not o.DefenseApplied then
		local defense = if targetStats then (targetStats.Defense or 0) elseif targetModel then modelDefense(targetModel) else 0
		dmg = Formulas.ApplyDefense(dmg, defense, attackerLevel, if isNum(o.ArmorPierce) then o.ArmorPierce else nil)
	elseif kind == "Dot" and targetStats then
		dmg *= 1 - math.clamp(targetStats.DotResist or 0, 0, Balance.Caps.DotResist)
	end

	-- PvP scaling.
	local pvp = sourcePlayer ~= nil and targetPlayer ~= nil
	if pvp then
		dmg = Formulas.PvPDamage(dmg, kind == "Ability")
	end

	-- Juggernaut (damage taken).
	if targetPlayer and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth <= SkillTree.Mechanics.Juggernaut.HealthThreshold and self:_hasMechanic(targetPlayer, "Juggernaut") then
		dmg *= SkillTree.Mechanics.Juggernaut.DamageTaken
	end

	-- Blocking.
	local blockable = kind == "Physical" or kind == "Ability"
	if tState and tState.Blocking and blockable and not o.IgnoreBlock then
		local frontal = true
		if sourceRoot and targetRoot then
			local toAttacker = flat(sourceRoot.Position - targetRoot.Position)
			if toAttacker.Magnitude > 0.5 then
				local look = flatUnit(targetRoot.CFrame.LookVector, Vector3.new(0, 0, -1))
				local angle = math.deg(math.acos(math.clamp(toAttacker.Unit:Dot(look), -1, 1)))
				frontal = angle <= Balance.Block.FrontalAngle / 2
			end
		end
		if frontal then
			local perfectWindow = Formulas.PerfectBlockWindow(targetStats)
			if t - tState.BlockRaisedAt <= perfectWindow then
				local blocked = dmg * math.clamp(Balance.Block.PerfectReduction, 0, 1)
				dmg -= blocked
				self:_perfectBlock(targetPlayer :: Player, targetModel, sourceModel, o.Melee == true, pos)
				damageNumber(targetPlayer, pos, blocked, false, "Block")
				damageNumber(sourcePlayer, pos, blocked, false, "Block")
			else
				local blocked = dmg * Formulas.BlockReduction(targetStats)
				local drain = blocked * Balance.Block.StaminaPerDamage
				local StatsService = self.Registry.StatsService
				local ok = self:_spendStamina(targetPlayer :: Player, drain)
				local exhausted = StatsService ~= nil and StatsService.IsExhausted ~= nil and StatsService:IsExhausted(targetPlayer)
				if ok and not exhausted then
					dmg -= blocked
					fx(pos, { Kind = "Block", Source = targetModel, Pos = pos, Extra = { Amount = math.floor(blocked + 0.5), Sound = "Block" } })
					damageNumber(targetPlayer, pos, blocked, false, "Block")
				else
					self:_guardBreak(targetPlayer :: Player, targetModel, pos)
				end
			end
		end
	end

	-- Shields (players).
	if targetPlayer and dmg > 0 then
		local s = shields[targetPlayer]
		if s and s.EndsAt > t then
			local absorbed = math.min(s.Amount, dmg)
			s.Amount -= absorbed
			dmg -= absorbed
			setShieldAttr(targetPlayer, s.Amount)
			if type(s.OnAbsorb) == "function" then
				task.spawn(s.OnAbsorb, absorbed, s.Amount)
			end
			if s.Reflect > 0 and sourceModel and not o.Reflected and kind ~= "Dot" then
				local sh = Targets.HumanoidOf(sourceModel)
				if sh then
					task.defer(function()
						self:DealDamage(targetPlayer, sh, absorbed * s.Reflect, { Kind = "True", Reflected = true, NoLifeSteal = true })
					end)
				end
			end
			if s.Amount <= 0.5 then
				task.defer(function()
					if shields[targetPlayer] == s then
						self:_endShield(targetPlayer :: Player, "Break")
					end
				end)
			end
		end
	end

	if dmg <= 0 then
		self:_markCombat(targetPlayer)
		self:_markCombat(sourcePlayer)
		return 0
	end

	-- Apply.
	local before = hum.Health
	local dealt = math.min(before, dmg)
	hum.Health = math.max(0, before - dmg)
	local killed = before > 0 and hum.Health <= 0

	self:_markCombat(targetPlayer)
	self:_markCombat(sourcePlayer)

	-- Life steal (players only, not from DoTs / reflections).
	if sourcePlayer and not o.NoLifeSteal and kind ~= "Dot" and kind ~= "Environment" and kind ~= "True" then
		local ls = math.clamp(self:_stats(sourcePlayer).LifeSteal or 0, 0, Balance.Caps.LifeSteal)
		if pvp then
			ls *= Balance.PvP.LifeStealScale
		end
		if ls > 0 and sourceModel == sourcePlayer.Character then
			local sh = sourceModel and Targets.HumanoidOf(sourceModel)
			if sh and sh.Health > 0 then
				sh.Health = math.min(sh.MaxHealth, sh.Health + dealt * ls)
			end
		end
	end

	-- Thorns.
	if targetStats and o.Melee and not o.Reflected and sourceModel then
		local thorns = math.clamp(targetStats.Thorns or 0, 0, Balance.Caps.Thorns)
		local sh = Targets.HumanoidOf(sourceModel)
		if thorns > 0 and sh then
			task.defer(function()
				self:DealDamage(targetPlayer, sh, dealt * thorns, { Kind = "True", Reflected = true, NoLifeSteal = true })
			end)
		end
	end

	-- Knockback + stun.
	if not killed then
		if isNum(o.Knockback) and o.Knockback > 0 then
			local dir = o.KnockbackDir
			if typeof(dir) ~= "Vector3" then
				dir = if sourceRoot and targetRoot then targetRoot.Position - sourceRoot.Position else nil
			end
			self:Knockback(targetModel, dir, o.Knockback)
		end
		if isNum(o.Stun) and o.Stun > 0 then
			local stun = o.Stun
			if pvp then
				stun *= Balance.PvP.StunScale
			end
			Status.Apply(targetModel, "Stun", { Duration = stun }, sourcePlayer, sourceModel)
		end
	end

	-- Feedback.
	if not o.NoNumber then
		local numKind = if kind == "Ability" then "Ability" else "Physical"
		damageNumber(sourcePlayer, pos, dealt, crit, numKind)
		if targetPlayer and targetPlayer ~= sourcePlayer then
			damageNumber(targetPlayer, pos, dealt, crit, "Player")
		end
	end
	if kind ~= "Dot" then
		local sound = if crit then "Crit" elseif targetKind == "Enemy" and targetModel:GetAttribute("Behavior") == "Ranged" then "HitMetal" else "HitFlesh"
		fx(pos, { Kind = "Hit", Source = targetModel, Pos = pos, Extra = { Amount = math.floor(dealt + 0.5), Crit = crit, DamageKind = kind, Attacker = sourceModel, Sound = sound } })
	end

	self.Damaged:Fire(sourcePlayer, sourceModel, targetModel, dealt, o)
	if killed then
		self.Killed:Fire(sourcePlayer, sourceModel, targetModel)
	end
	return dealt
end

function CombatService:Heal(targetHumanoid: Humanoid?, amount: number, sourcePlayer: Player?): number
	if typeof(targetHumanoid) ~= "Instance" or not (targetHumanoid :: Instance):IsA("Humanoid") then
		return 0
	end
	local hum = targetHumanoid :: Humanoid
	if hum.Health <= 0 or not isNum(amount) or amount <= 0 then
		return 0
	end
	local healed = math.min(amount, hum.MaxHealth - hum.Health)
	if healed <= 0 then
		return 0
	end
	hum.Health += healed
	local model = modelOfHumanoid(hum)
	local root = model and Targets.RootOf(model)
	local pos = if root then root.Position else Vector3.zero
	local targetPlayer = model and Players:GetPlayerFromCharacter(model)
	damageNumber(targetPlayer, pos, healed, false, "Heal")
	if sourcePlayer and sourcePlayer ~= targetPlayer then
		damageNumber(sourcePlayer, pos, healed, false, "Heal")
	end
	return healed
end

-- Area damage on behalf of a player (enemies + PvP players).
function CombatService:_damageArea(player: Player, center: Vector3, radius: number, damage: number, opts, exclude: { Model }?)
	local char = player.Character
	local ex = { char }
	if exclude then
		for _, m in ipairs(exclude) do
			table.insert(ex, m)
		end
	end
	local hits = Targets.InRadius(center, radius, { Enemies = true, Players = true, Exclude = ex })
	local total = 0
	for _, e in ipairs(hits) do
		if self:CanHitTarget(player, e) then
			local o = table.clone(opts)
			if o.Knockback and not o.KnockbackDir then
				o.KnockbackDir = e.Root.Position - center
			end
			o.Position = e.Root.Position
			total += self:DealDamage(player, e.Humanoid, damage, o)
		end
	end
	return total, hits
end

------------------------------------------------------------------------------------------
-- Block / dodge reactions
------------------------------------------------------------------------------------------

function CombatService:_perfectBlock(player: Player, model: Model, attacker: Model?, melee: boolean, pos: Vector3)
	fx(pos, { Kind = "PerfectBlock", Source = model, Pos = pos, Extra = { Attacker = attacker, Sound = "PerfectBlock" } })
	self:_giveStamina(player, Balance.Block.PerfectStaminaRefund)
	self:_giveEnergy(player, Balance.Block.PerfectEnergy)
	if melee and attacker then
		Status.Apply(attacker, "Stun", { Duration = Balance.Block.PerfectStun }, player, model)
	end
end

function CombatService:_guardBreak(player: Player, model: Model, pos: Vector3)
	self:_setBlocking(player, false)
	fx(pos, { Kind = "GuardBreak", Source = model, Pos = pos, Extra = { Sound = "GuardBreak" } })
	Status.Apply(model, "Stun", { Duration = Balance.Block.GuardBreakStun }, nil, nil)
end

function CombatService:_perfectDodge(player: Player, st)
	local char = player.Character
	local root = char and Targets.RootOf(char)
	local pos = if root then root.Position else Vector3.zero
	fx(pos, { Kind = "PerfectDodge", Source = char, Pos = pos, Extra = { Sound = "Whoosh" } })
	self:_giveEnergy(player, Balance.Dodge.PerfectDodgeEnergy)
	if self:_hasMechanic(player, "ShadowStep") then
		st.ShadowStepUntil = now() + SkillTree.Mechanics.ShadowStep.Window
	end
end

------------------------------------------------------------------------------------------
-- Weapon helpers
------------------------------------------------------------------------------------------

function CombatService:_weapon(player: Player, stats)
	local def = stats.WeaponId ~= "" and Items.Get(stats.WeaponId) or nil
	if def and def.Slot == "Weapon" then
		return def
	end
	return nil
end

local function aimDirection(root: BasePart, aim: any): Vector3
	local look = root.CFrame.LookVector
	if typeof(aim) ~= "Vector3" or not Net.isVector3(aim) then
		return look
	end
	local dir
	if aim.Magnitude <= 1.01 then
		dir = aim
	else
		dir = aim - root.Position
		if dir.Magnitude > Balance.Validation.MaxAimDistance then
			dir = dir.Unit * Balance.Validation.MaxAimDistance
		end
	end
	if dir.Magnitude < 1e-3 then
		return look
	end
	dir = dir.Unit
	-- Server authority: horizontal aim may deviate from the facing by MaxAimDeviation (+ tolerance).
	local fLook = flatUnit(look, Vector3.new(0, 0, -1))
	local fDir = flatUnit(dir, fLook)
	local maxDev = math.rad(Balance.Ranged.MaxAimDeviation + Balance.Combo.AngleTolerance)
	local ang = math.acos(math.clamp(fLook:Dot(fDir), -1, 1))
	if ang > maxDev then
		local sign = if fLook:Cross(fDir).Y >= 0 then 1 else -1
		fDir = (CFrame.fromAxisAngle(Vector3.yAxis, sign * maxDev) * fLook).Unit
	end
	local pitch = math.clamp(math.asin(math.clamp(dir.Y, -1, 1)), math.rad(-60), math.rad(60))
	return (fDir * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)).Unit
end

local function aimPoint(root: BasePart, aim: any, maxRange: number): Vector3
	local dir = aimDirection(root, aim)
	if typeof(aim) == "Vector3" and aim.Magnitude > 1.01 and Net.isVector3(aim) then
		local d = (aim - root.Position).Magnitude
		return root.Position + dir * math.min(d, maxRange)
	end
	return root.Position + dir * maxRange
end

local function muzzleOrigin(char: Model, root: BasePart): Vector3
	local gear = char:FindFirstChild("RiftGear")
	local weapon = gear and gear:FindFirstChild("RiftWeapon")
	if weapon then
		for _, d in ipairs(weapon:GetDescendants()) do
			if d:IsA("Attachment") and d.Name == "Muzzle" then
				local p = d.WorldPosition
				if (p - root.Position).Magnitude <= Balance.Ranged.MuzzleTolerance then
					return p
				end
				break
			end
		end
	end
	return root.Position + root.CFrame.LookVector * 2 + Vector3.new(0, 1.5, 0)
end

-- Melee targets in front of the root: InCone union InBox, filtered and capped.
function CombatService:_meleeTargets(player: Player, char: Model, root: BasePart, range: number, arc: number, depth: number)
	local filter = { Enemies = true, Players = true, Exclude = { char } }
	local tol = Balance.Combo.RangeTolerance
	local seen = {}
	local out = {}
	local function add(list)
		for _, e in ipairs(list) do
			if #out >= Balance.Combo.MaxTargetsPerSwing then
				return
			end
			if not seen[e.Model] and self:CanHitTarget(player, e) then
				seen[e.Model] = true
				table.insert(out, e)
			end
		end
	end
	add(Targets.InCone(root.CFrame, range + tol, arc, filter, Balance.Combo.AngleTolerance))
	local halfArc = math.rad(math.min(arc, 170) / 2)
	local width = math.max(4, 2 * range * math.sin(halfArc))
	local d = math.max(depth, 2) + tol
	add(Targets.InBox(root.CFrame * CFrame.new(0, 0, -d / 2), Vector3.new(width, 7, d), filter))
	return out
end

-- Resource nodes / destructible props in the swing volume.
function CombatService:_hitWorldProps(player: Player, char: Model, cf: CFrame, size: Vector3, damage: number)
	local LootService = self.Registry.LootService
	local AtmosphereService = self.Registry.AtmosphereService
	if not LootService and not AtmosphereService then
		return
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, Targets.EnemyFolder(), Targets.DecoyFolder(), Targets.FxFolder() }
	params.MaxParts = 60
	local done = {}
	for _, part in ipairs(workspace:GetPartBoundsInBox(cf, size, params)) do
		local cur: Instance? = part
		for _ = 1, 4 do
			if not cur or cur == workspace then
				break
			end
			if not done[cur] then
				if CollectionService:HasTag(cur, "ResourceNode") then
					done[cur] = true
					if LootService then
						LootService:HitResource(player, part)
					end
					break
				elseif CollectionService:HasTag(cur, "Destructible") then
					done[cur] = true
					if AtmosphereService then
						AtmosphereService:DamageProp(if cur:IsA("BasePart") then cur else part, damage, player)
					end
					break
				end
			end
			cur = cur.Parent
		end
	end
end

-- Weapon OnHit / trinket Proc.
function CombatService:_proc(player: Player, spec, entry, hitDamage: number)
	if type(spec) ~= "table" or not entry or hitDamage <= 0 then
		return
	end
	if rng:NextNumber() >= (spec.Chance or 0) then
		return
	end
	local kind = spec.Kind
	local model = entry.Model
	if kind == "Burn" or kind == "Poison" or kind == "Rend" then
		Status.Apply(model, kind, { DamagePerTick = hitDamage * (spec.DamagePercent or 0.1), Duration = spec.Duration or 3 }, player, player.Character)
	elseif kind == "Weaken" then
		Status.Apply(model, "Weaken", { Amount = spec.Amount or 0.1, Duration = spec.Duration or 3 }, player, player.Character)
	elseif kind == "Heal" then
		local hum = player.Character and Targets.HumanoidOf(player.Character)
		if hum then
			self:Heal(hum, hitDamage * (spec.DamagePercent or 0.1), player)
		end
	elseif kind == "Chain" then
		local origin = entry.Root.Position
		local points = { origin }
		local hits = Targets.InRadius(origin, spec.Radius or 12, { Enemies = true, Players = true, Exclude = { model, player.Character } })
		local n = 0
		for _, e in ipairs(hits) do
			if n >= (spec.Targets or 2) then
				break
			end
			if self:CanHitTarget(player, e) then
				n += 1
				table.insert(points, e.Root.Position)
				self:DealDamage(player, e.Humanoid, hitDamage * (spec.DamagePercent or 0.4), { Kind = "Ability", Position = e.Root.Position, NoLifeSteal = true })
			end
		end
		if n > 0 then
			fx(origin, { Kind = "Chain", Pos = origin, Extra = { Points = points, Sound = "Thunder" } })
		end
	elseif kind == "Echo" then
		local hum = entry.Humanoid
		task.delay(spec.Delay or 0.4, function()
			if hum.Health > 0 and model.Parent then
				local root = Targets.RootOf(model)
				if root then
					fx(root.Position, { Kind = "Echo", Source = model, Pos = root.Position })
				end
				self:DealDamage(player, hum, hitDamage * (spec.DamagePercent or 0.5), { Kind = "Physical", IgnoreBlock = true, NoLifeSteal = true })
			end
		end)
	end
end

function CombatService:_procs(player: Player, def, entry, hitDamage: number)
	if def and def.OnHit then
		self:_proc(player, def.OnHit, entry, hitDamage)
	end
	local InventoryService = self.Registry.InventoryService
	if InventoryService then
		local tdef = InventoryService:GetEquipped(player, "Trinket")
		if tdef and tdef.Proc then
			self:_proc(player, tdef.Proc, entry, hitDamage)
		end
	end
end

-- Crit roll with backstab + ShadowStep. Returns (isCrit, multiplier).
function CombatService:_rollCrit(player: Player, st, stats, attackerRoot: BasePart, targetRoot: BasePart?, extraChance: number?)
	local chance = (stats.CritChance or 0) + (extraChance or 0)
	local mult = stats.CritMultiplier or Balance.Crit.BaseMultiplier
	if targetRoot then
		local toAttacker = flat(attackerRoot.Position - targetRoot.Position)
		if toAttacker.Magnitude > 0.1 then
			local facing = flatUnit(targetRoot.CFrame.LookVector, Vector3.new(0, 0, -1))
			local angle = math.deg(math.acos(math.clamp(toAttacker.Unit:Dot(facing), -1, 1)))
			if angle > 120 then
				chance += Balance.Crit.BackstabBonusChance + (stats.BackstabCrit or 0)
			end
		end
	end
	if st.ShadowStepUntil > now() then
		st.ShadowStepUntil = 0
		return true, math.min(Balance.Caps.CritMultiplier, mult + SkillTree.Mechanics.ShadowStep.BonusCritMultiplier)
	end
	return Formulas.RollCrit(chance, mult, rng)
end

-- One melee hit on a target entry. Returns damage dealt.
function CombatService:_meleeHit(player: Player, st, stats, def, root: BasePart, entry, raw: number, knockback: number, extra)
	local crit, mult = self:_rollCrit(player, st, stats, root, entry.Root)
	local pvp = entry.Kind == "Player"
	if crit and pvp then
		mult = 1 + (mult - 1) * Balance.PvP.CritMultiplierScale
	end
	local dealt = self:DealDamage(player, entry.Humanoid, raw * mult, {
		Kind = (extra and extra.Kind) or "Physical",
		Crit = crit,
		Knockback = knockback * (stats.KnockbackPower or 1),
		KnockbackDir = (extra and extra.KnockbackDir) or (entry.Root.Position - root.Position),
		Stun = extra and extra.Stun,
		Melee = true,
		Position = entry.Root.Position,
		ArmorPierce = def and def.ArmorPierce,
	})
	if dealt > 0 then
		self:_procs(player, def, entry, dealt)
	end
	return dealt
end

------------------------------------------------------------------------------------------
-- Action gating
------------------------------------------------------------------------------------------

function CombatService:_canAct(player: Player, st)
	local alive, char, hum, root = Net.IsAlive(player)
	if not alive or not char or not hum or not root then
		return nil
	end
	if Status.IsStunned(char) then
		return nil
	end
	local t = now()
	if st.DodgeUntil > t or st.BusyUntil > t then
		return nil
	end
	return char, hum, root
end

function CombatService:_attackInterval(stats, st): number
	local aps = math.max(0.2, stats.WeaponAttackSpeed or 1)
	if st.OverchargeUntil > now() then
		aps *= st.OverchargeRate
	end
	return 1 / aps
end

-- Attack-speed gate with an input buffer. Returns true to run now; schedules a buffered run otherwise.
function CombatService:_gate(player: Player, st, run: () -> ()): boolean
	local t = now()
	if t >= st.NextAttackAt then
		return true
	end
	if st.Buffered or st.NextAttackAt - t > Balance.Combo.BufferTime then
		return false
	end
	st.Buffered = true
	task.delay(st.NextAttackAt - t, function()
		st.Buffered = false
		if states[player] == st then
			run()
		end
	end)
	return false
end

------------------------------------------------------------------------------------------
-- Light / heavy melee
------------------------------------------------------------------------------------------

function CombatService:_light(player: Player, data)
	local st = getState(player)
	local function run()
		local char, _, root = self:_canAct(player, st)
		if not char or not root or st.Blocking or st.HeavyStart then
			return
		end
		local stats = self:_stats(player)
		local def = self:_weapon(player, stats)
		if def and def.Type == "Ranged" then
			self:_fire(player, data, nil, true)
			return
		end
		local t = now()
		st.NextAttackAt = t + self:_attackInterval(stats, st)
		self:_spendStamina(player, Balance.Stamina.LightAttackCost)
		local w = def or UNARMED
		local chain = (w.Combo and w.Combo.Light) or UNARMED.Combo.Light
		if t - st.LastLightAt > Balance.Combo.ResetTime then
			st.ComboIndex = 0
		end
		st.ComboIndex = (st.ComboIndex % #chain) + 1
		st.LastLightAt = t
		local index = st.ComboIndex
		local finisher = index == #chain
		fx(root.Position, {
			Kind = "Swing",
			Source = char,
			Pos = root.Position,
			Dir = root.CFrame.LookVector,
			Extra = { Index = index, Heavy = false, WeaponId = stats.WeaponId, Finisher = finisher, Count = #chain, Sound = if index % 2 == 0 then "SwingAlt" else "Swing" },
		})
		self:_markCombat(player)
		task.delay(SWING_DELAY, function()
			local alive, c2, _, r2 = Net.IsAlive(player)
			if not alive or c2 ~= char or not r2 or Status.IsStunned(char) then
				return
			end
			local mult = if def then Formulas.ComboMultiplier(def, index) else chain[index]
			local raw = stats.Damage * mult * (stats.MeleeDamage or 1)
			local kb = (w.Knockback or 0) * (if finisher then Balance.Combo.FinisherKnockbackMultiplier else 1)
			local targets = self:_meleeTargets(player, char, r2, w.Range, w.Arc, w.HitboxDepth)
			local any = false
			for _, e in ipairs(targets) do
				if self:_meleeHit(player, st, stats, def, r2, e, raw, kb, nil) > 0 then
					any = true
				end
			end
			if any then
				self:_giveEnergy(player, Balance.Energy.HitRefund)
			end
			local depth = math.max(w.HitboxDepth, 2)
			self:_hitWorldProps(player, char, r2.CFrame * CFrame.new(0, 0, -depth / 2), Vector3.new(math.max(4, w.Range), 7, depth + Balance.Combo.RangeTolerance), raw)
		end)
	end
	if self:_gate(player, st, run) then
		run()
	end
end

function CombatService:_cancelHeavy(player: Player, st, silent: boolean?)
	if not st.HeavyStart then
		return
	end
	st.HeavyStart = nil
	st.HeavyToken += 1
	self:_speed(player, "Heavy", nil)
	local char = player.Character
	if char then
		char:SetAttribute("HeavyCharging", false)
		if not silent then
			local root = Targets.RootOf(char)
			if root then
				fx(root.Position, { Kind = "HeavyCancel", Source = char, Pos = root.Position })
			end
		end
	end
end

function CombatService:_heavy(player: Player, data)
	local st = getState(player)
	local phase = type(data) == "table" and data.Phase or nil
	if phase == "Start" then
		local char, _, root = self:_canAct(player, st)
		if not char or not root or st.Blocking or st.HeavyStart then
			return
		end
		if self:_isExhausted(player) then
			return
		end
		local stats = self:_stats(player)
		local def = self:_weapon(player, stats)
		st.HeavyStart = now()
		st.HeavyToken += 1
		local token = st.HeavyToken
		self:_speed(player, "Heavy", Balance.Heavy.MoveSpeedMultiplier)
		char:SetAttribute("HeavyCharging", true)
		local heavy = def and def.Combo and def.Combo.Heavy
		fx(root.Position, {
			Kind = "HeavyCharge",
			Source = char,
			Pos = root.Position,
			Extra = { WeaponId = stats.WeaponId, ChargeTime = heavy and heavy.ChargeTime or 0.5, MaxCharge = heavy and heavy.MaxCharge or 1, Sound = "Charge" },
		})
		task.delay(Balance.Heavy.MaxHoldTime, function()
			if st.HeavyStart and st.HeavyToken == token then
				self:_releaseHeavy(player, st, nil)
			end
		end)
	elseif phase == "Release" then
		if not st.HeavyStart then
			return
		end
		self:_releaseHeavy(player, st, data and data.Aim)
	end
end

function CombatService:_releaseHeavy(player: Player, st, aim)
	local start = st.HeavyStart
	self:_cancelHeavy(player, st, true)
	if not start then
		return
	end
	local charge = now() - start
	if charge < Balance.Heavy.MinCharge then
		self:_light(player, { Aim = aim })
		return
	end
	local char, _, root = self:_canAct(player, st)
	if not char or not root then
		return
	end
	if not self:_spendStamina(player, Balance.Stamina.HeavyAttackCost) then
		self:_light(player, { Aim = aim })
		return
	end
	local stats = self:_stats(player)
	local def = self:_weapon(player, stats)
	local mult = Formulas.HeavyMultiplier(def, charge)
	local full = def ~= nil and Formulas.IsFullCharge(def, charge)
	local heavy = def and def.Combo and def.Combo.Heavy
	st.NextAttackAt = now() + self:_attackInterval(stats, st) * 1.4
	st.ComboIndex = 0
	self:_markCombat(player)

	if def and def.Type == "Ranged" then
		fx(root.Position, { Kind = "Swing", Source = char, Pos = root.Position, Dir = root.CFrame.LookVector, Extra = { Index = 1, Heavy = true, WeaponId = stats.WeaponId, Ranged = true, Charge = charge, Sound = "ChargeShot" } })
		self:_fire(player, { Aim = aim }, { Multiplier = mult, Full = full, Radius = heavy and heavy.Radius or 0, Knockback = heavy and heavy.Knockback or 0 }, false)
		return
	end

	fx(root.Position, { Kind = "Swing", Source = char, Pos = root.Position, Dir = root.CFrame.LookVector, Extra = { Index = 1, Heavy = true, WeaponId = stats.WeaponId, Charge = charge, Full = full, Sound = "HeavySwing" } })
	task.delay(SWING_DELAY * 1.5, function()
		local alive, c2, _, r2 = Net.IsAlive(player)
		if not alive or c2 ~= char or not r2 then
			return
		end
		local w = def or UNARMED
		local raw = stats.Damage * mult * (stats.MeleeDamage or 1) * (stats.HeavyDamage or 1)
		local kb = (heavy and heavy.Knockback) or 20
		local radius = (heavy and heavy.Radius) or 0
		local impact = r2.Position + r2.CFrame.LookVector * math.min(w.Range * 0.6, 6) - Vector3.new(0, 2.5, 0)
		local targets
		if radius > 0 then
			targets = {}
			for _, e in ipairs(Targets.InRadius(impact, radius, { Enemies = true, Players = true, Exclude = { char } })) do
				if self:CanHitTarget(player, e) and #targets < Balance.Combo.MaxTargetsPerSwing * 2 then
					table.insert(targets, e)
				end
			end
			fx(impact, { Kind = "Shockwave", Pos = impact, Extra = { Radius = radius, Sound = "Slam" } })
		else
			targets = self:_meleeTargets(player, char, r2, w.Range + 1, w.Arc, w.HitboxDepth + 1)
		end
		local any = false
		for _, e in ipairs(targets) do
			local dir = if radius > 0 then e.Root.Position - impact else e.Root.Position - r2.Position
			if self:_meleeHit(player, st, stats, def, r2, e, raw, kb, { KnockbackDir = dir }) > 0 then
				any = true
			end
		end
		if any then
			self:_giveEnergy(player, Balance.Energy.HitRefund)
		end
		self:_hitWorldProps(player, char, r2.CFrame * CFrame.new(0, 0, -w.HitboxDepth / 2), Vector3.new(math.max(4, w.Range), 7, w.HitboxDepth + 2), raw)
		-- Earthshaker keystone: full charge releases a shockwave.
		if full and self:_hasMechanic(player, "Earthshaker") then
			local m = SkillTree.Mechanics.Earthshaker
			fx(impact, { Kind = "Shockwave", Pos = impact, Extra = { Radius = m.Radius, Sound = "Slam" } })
			self:_damageArea(player, impact, m.Radius, raw * m.DamagePercent, { Kind = "Physical", Knockback = 30, NoLifeSteal = true })
		end
		-- Transformation stomp (e.g. Cosmic Titan): heavy hits stomp.
		local tdef = self:_transformation(player)
		local mech = tdef and tdef.Mechanics
		if mech and isNum(mech.StompRadius) and isNum(mech.StompDamagePercent) then
			fx(impact, { Kind = "Shockwave", Pos = impact, Extra = { Radius = mech.StompRadius, Color = tdef.Color, Sound = "Slam" } })
			self:_damageArea(player, impact, mech.StompRadius, raw * mech.StompDamagePercent, { Kind = "Physical", Knockback = 25, NoLifeSteal = true })
		end
	end)
end

------------------------------------------------------------------------------------------
-- Ranged
------------------------------------------------------------------------------------------

-- heavySpec = {Multiplier, Full, Radius, Knockback}? ; fromLight = called from a Light action
function CombatService:_fire(player: Player, data, heavySpec, fromLight: boolean?)
	local st = getState(player)
	local function run()
		local char, _, root = self:_canAct(player, st)
		if not char or not root or st.Blocking or (st.HeavyStart and not heavySpec) then
			return
		end
		local stats = self:_stats(player)
		local def = self:_weapon(player, stats)
		if not def or def.Type ~= "Ranged" then
			if not heavySpec and not fromLight then
				self:_light(player, data)
			end
			return
		end
		if not heavySpec then
			st.NextAttackAt = now() + self:_attackInterval(stats, st)
			self:_spendStamina(player, Balance.Stamina.RangedShotCost)
			fx(root.Position, { Kind = "Swing", Source = char, Pos = root.Position, Dir = root.CFrame.LookVector, Extra = { Index = 1, Heavy = false, WeaponId = def.Id, Ranged = true, Sound = if def.Class == "RiftBow" then "BowShot" elseif def.Class == "VoidCannon" then "CannonShot" else "PulseShot" } })
		end
		self:_markCombat(player)
		local spec = def.Projectile or DEFAULT_PROJECTILE
		local aim = type(data) == "table" and data.Aim or nil
		local dir = aimDirection(root, aim)
		local origin = muzzleOrigin(char, root)
		local overcharged = st.OverchargeUntil > now()
		local raw = stats.Damage * (stats.RangedDamage or 1)
		local pierce = (spec.Pierce or 0) + (if overcharged then st.OverchargePierce else 0)
		local explode = spec.Explode or 0
		local knockback = def.Knockback or 0
		if heavySpec then
			raw *= heavySpec.Multiplier * (stats.HeavyDamage or 1)
			knockback = heavySpec.Knockback
			if heavySpec.Radius > 0 then
				explode = math.max(explode, heavySpec.Radius)
			end
			if heavySpec.Full then
				pierce += 1
			end
		end
		local count = math.max(1, spec.Count or 1)
		local spread = spec.Spread or 0
		for i = 1, count do
			local yaw = 0
			if count > 1 then
				yaw = (i - (count + 1) / 2) * spread
			end
			local jitter = (rng:NextNumber() - 0.5) * spread
			local shotDir = (CFrame.fromAxisAngle(Vector3.yAxis, math.rad(yaw + jitter)) * dir).Unit
			self:_launch(player, st, stats, def, origin, shotDir, {
				Raw = raw,
				Pierce = pierce,
				Explode = explode,
				Knockback = knockback,
				Speed = (spec.Speed or 160) * (stats.ProjectileSpeed or 1),
				Gravity = spec.Gravity or 0,
				Radius = spec.Radius or 0.6,
				Lifetime = spec.Lifetime or 1,
				Homing = spec.Homing or 0,
				Size = (spec.Size or 0.35) * (if heavySpec then 1.6 else 1),
				Pull = spec.Pull,
				Heavy = heavySpec ~= nil,
			})
		end
	end
	if heavySpec then
		run()
	elseif self:_gate(player, st, run) then
		run()
	end
end

-- Launches one player projectile with the weapon damage pipeline in OnHit.
function CombatService:_launch(player: Player, st, stats, def, origin: Vector3, dir: Vector3, p)
	local color = (def and def.Colors and def.Colors.Glow) or Color3.fromRGB(139, 92, 246)
	local deadeye = self:_hasMechanic(player, "Deadeye")
	local hitAny = false
	Projectiles.Fire({
		Owner = player,
		Team = "Player",
		Origin = origin,
		Direction = dir,
		Speed = p.Speed,
		Gravity = p.Gravity,
		Radius = p.Radius,
		Lifetime = p.Lifetime,
		Pierce = p.Pierce,
		Homing = p.Homing,
		HomingTarget = p.HomingTarget,
		Explode = p.Explode,
		Color = color,
		Size = p.Size,
		Extra = { WeaponId = def and def.Id, Heavy = p.Heavy, SpecialId = p.SpecialId },
		CanHit = function(e)
			return self:CanHitTarget(player, e)
		end,
		OnHit = function(e, position, isExplosion, proj)
			local alive, _, _, root = Net.IsAlive(player)
			local attackerRoot = root or e.Root
			local crit, mult = self:_rollCrit(player, st, stats, attackerRoot, e.Root, nil)
			if not alive then
				crit, mult = false, 1
			end
			local dmg = p.Raw
			if crit then
				if e.Kind == "Player" then
					mult = 1 + (mult - 1) * Balance.PvP.CritMultiplierScale
				end
				dmg *= mult
				if deadeye and not isExplosion then
					dmg *= SkillTree.Mechanics.Deadeye.Damage
					proj.Pierce += SkillTree.Mechanics.Deadeye.ExtraPierce
				end
			end
			if isExplosion then
				dmg *= 0.75
			end
			local kbDir = if p.Pull and p.Pull > 0 and isExplosion then position - e.Root.Position else e.Root.Position - position
			local kb = if p.Pull and p.Pull > 0 and isExplosion then p.Pull else p.Knockback * (stats.KnockbackPower or 1)
			local kind = if p.Kind then p.Kind else "Physical"
			local dealt = self:DealDamage(player, e.Humanoid, dmg, {
				Kind = kind,
				Crit = crit,
				Knockback = kb,
				KnockbackDir = kbDir,
				Position = position,
				ArmorPierce = def and def.ArmorPierce,
				Stun = p.Stun,
			})
			if dealt > 0 then
				if not hitAny then
					hitAny = true
					self:_giveEnergy(player, Balance.Energy.HitRefund)
				end
				if not isExplosion and not p.NoProcs then
					self:_procs(player, def, e, dealt)
				end
			end
		end,
		OnExpire = function(position)
			if p.Pull and p.Pull > 0 and p.Explode > 0 then
				-- Pull spec: drag everything in the blast toward the impact.
				for _, e in ipairs(Targets.InRadius(position, p.Explode, { Enemies = true, Players = true, Exclude = { player.Character } })) do
					if self:CanHitTarget(player, e) then
						self:Knockback(e.Model, position - e.Root.Position, p.Pull)
					end
				end
			end
		end,
	})
end

------------------------------------------------------------------------------------------
-- Block / dodge
------------------------------------------------------------------------------------------

function CombatService:_setBlocking(player: Player, on: boolean)
	local st = getState(player)
	local char = player.Character
	if on == st.Blocking then
		return
	end
	st.Blocking = on
	st.BlockToken += 1
	if char then
		char:SetAttribute("Blocking", on)
	end
	if on then
		local t = now()
		st.BlockRaisedAt = t
		st.LastBlockRaise = t
		self:_speed(player, "Block", Balance.Block.MoveSpeedMultiplier)
		local token = st.BlockToken
		task.delay(Balance.Block.MaxHold, function()
			if st.Blocking and st.BlockToken == token then
				self:_setBlocking(player, false)
			end
		end)
	else
		self:_speed(player, "Block", nil)
	end
end

function CombatService:_block(player: Player, data)
	local on = type(data) == "table" and data.On == true
	local st = getState(player)
	if not on then
		self:_setBlocking(player, false)
		return
	end
	local char = self:_canAct(player, st)
	if not char or st.HeavyStart then
		return
	end
	if now() - st.LastBlockRaise < Balance.Block.RaiseCooldown then
		return
	end
	if self:_isExhausted(player) then
		return
	end
	local StatsService = self.Registry.StatsService
	local stamina = char:GetAttribute("Stamina")
	if StatsService and isNum(stamina) and stamina < Balance.Block.MinStamina then
		return
	end
	self:_setBlocking(player, true)
end

function CombatService:_dodge(player: Player, data)
	local st = getState(player)
	local alive, char, _, root = Net.IsAlive(player)
	if not alive or not char or not root then
		return
	end
	local t = now()
	if Status.IsRooted(char) or t < st.NextDodgeAt or st.DodgeUntil > t or st.BusyUntil > t then
		return
	end
	if self:_isExhausted(player) then
		return
	end
	local stats = self:_stats(player)
	if not self:_spendStamina(player, Formulas.DodgeStaminaCost(stats)) then
		return
	end
	self:_cancelHeavy(player, st, false)
	self:_setBlocking(player, false)
	local dirIn = type(data) == "table" and data.Dir or nil
	local dir = if typeof(dirIn) == "Vector3" and Net.isVector3(dirIn) then flatUnit(dirIn, Vector3.zero) else Vector3.zero
	if dir.Magnitude < 0.5 then
		dir = flatUnit(root.CFrame.LookVector, Vector3.new(0, 0, -1))
	end
	local duration = Balance.Dodge.Duration
	local start = root.Position
	local endPos = self:Dash(char, dir, Formulas.DodgeDistance(stats), duration) or start
	st.DodgeStart = t
	st.DodgeUntil = t + duration
	st.IFramesUntil = t + Formulas.DodgeIFrames(stats)
	st.NextDodgeAt = t + Balance.Dodge.Cooldown
	st.PerfectDodgeUsed = false
	char:SetAttribute("Dodging", true)
	task.delay(duration, function()
		if char.Parent and st.DodgeUntil <= now() + 0.01 then
			char:SetAttribute("Dodging", false)
		end
	end)
	fx(start, { Kind = "Dodge", Source = char, Pos = start, Dir = dir, Extra = { Distance = (endPos - start).Magnitude, Duration = duration, EndPos = endPos, Sound = "Dodge" } })

	-- Chrono Wraith DodgeEcho: an echo at the start point detonates shortly after.
	local tdef = self:_transformation(player)
	local mech = tdef and tdef.Mechanics
	if mech and mech.DodgeEcho then
		local damage = stats.Damage * 2 * (mech.EchoDamagePercent or 0.5)
		task.delay(DODGE_ECHO_DELAY, function()
			if player.Parent ~= Players then
				return
			end
			fx(start, { Kind = "Echo", Source = char, Pos = start, Extra = { Radius = DODGE_ECHO_RADIUS, Color = tdef.Color, Sound = "Glitch" } })
			self:_damageArea(player, start, DODGE_ECHO_RADIUS, damage, { Kind = "Ability", Knockback = 20, AbilityId = "dodge_echo" })
		end)
	end
end

------------------------------------------------------------------------------------------
-- Weapon specials
------------------------------------------------------------------------------------------

function CombatService:_special(player: Player, data)
	local st = getState(player)
	local char, _, root = self:_canAct(player, st)
	if not char or not root or st.Blocking or st.HeavyStart then
		return
	end
	local stats = self:_stats(player)
	local def = self:_weapon(player, stats)
	local spec = def and def.Special
	if not spec then
		return
	end
	local t = now()
	if t < st.SpecialReadyAt then
		return
	end
	local staminaCost = spec.StaminaCost or Balance.Stamina.SpecialDefaultCost
	local energyCost = spec.EnergyCost or 0
	if not self:_spendStamina(player, staminaCost) then
		return
	end
	if not self:_spendEnergy(player, energyCost) then
		self:_giveStamina(player, staminaCost)
		return
	end
	st.SpecialReadyAt = t + (spec.Cooldown or 6)
	char:SetAttribute("SpecialReadyAt", workspace:GetServerTimeNow() + (spec.Cooldown or 6))
	st.NextAttackAt = t + 0.35
	st.ComboIndex = 0
	self:_markCombat(player)

	local aim = type(data) == "table" and data.Aim or nil
	local dir = aimDirection(root, aim)
	local flatDir = flatUnit(dir, flatUnit(root.CFrame.LookVector, Vector3.new(0, 0, -1)))
	local raw = stats.Damage * (spec.DamageMultiplier or 1) * (if def.Type == "Ranged" then (stats.RangedDamage or 1) else (stats.MeleeDamage or 1))
	local ctx = {
		Player = player,
		St = st,
		Stats = stats,
		Def = def,
		Spec = spec,
		Char = char,
		Root = root,
		Dir = dir,
		FlatDir = flatDir,
		Raw = raw,
		Aim = aim,
	}
	local handler = self["_special" .. tostring(spec.Kind)]
	if type(handler) ~= "function" then
		return
	end
	local payload = {
		Kind = "Special",
		Source = char,
		Pos = root.Position,
		Dir = dir,
		Extra = { Id = spec.Id, Kind = spec.Kind, Radius = spec.Radius, Range = spec.Range, Duration = spec.Duration, Hits = spec.Hits, Angle = spec.Angle, WeaponId = def.Id, Sound = "SpecialSwing" },
	}
	handler(self, ctx, payload)
end

-- Hits every valid target in `list` once with special damage.
function CombatService:_specialHits(ctx, list, raw: number, extra)
	local total = 0
	for _, e in ipairs(list) do
		if Targets.IsAlive(e.Model) and self:CanHitTarget(ctx.Player, e) then
			local kb = (extra and extra.Knockback) or ctx.Spec.Knockback or 15
			local dir = (extra and extra.Center and (e.Root.Position - extra.Center)) or (e.Root.Position - ctx.Root.Position)
			total += self:_meleeHit(ctx.Player, ctx.St, ctx.Stats, ctx.Def, ctx.Root, e, raw, kb, {
				KnockbackDir = (extra and extra.KnockbackDir) or dir,
				Stun = (extra and extra.Stun) or ctx.Spec.Stun,
			})
		end
	end
	return total
end

local function areaFilter(ctx)
	return { Enemies = true, Players = true, Exclude = { ctx.Char } }
end

local function player_left(player: Player): boolean
	return player.Parent ~= Players
end

local function stillValid(ctx): boolean
	local alive, c = Net.IsAlive(ctx.Player)
	return alive and c == ctx.Char and not Status.IsStunned(ctx.Char)
end

function CombatService:_specialWave(ctx, payload)
	local spec = ctx.Spec
	local range = spec.Range or 30
	local speed = 90
	fx(ctx.Root.Position, payload)
	self:_launch(ctx.Player, ctx.St, ctx.Stats, ctx.Def, ctx.Root.Position + ctx.FlatDir * 2, ctx.FlatDir, {
		Raw = ctx.Raw,
		Pierce = 99,
		Explode = 0,
		Knockback = spec.Knockback or 20,
		Speed = speed,
		Gravity = 0,
		Radius = spec.Radius or 4,
		Lifetime = range / speed,
		Homing = 0,
		Size = spec.Radius or 4,
		Kind = "Physical",
		SpecialId = spec.Id,
		NoProcs = false,
	})
end

function CombatService:_specialLunge(ctx, payload)
	local spec = ctx.Spec
	local duration = 0.25
	local start = ctx.Root.Position
	self:SetInvulnerable(ctx.Char, duration + 0.05)
	ctx.St.BusyUntil = now() + duration
	local endPos = self:Dash(ctx.Char, ctx.FlatDir, spec.Range or 18, duration) or start
	payload.Extra.EndPos = endPos
	fx(start, payload)
	task.delay(duration, function()
		if not stillValid(ctx) then
			return
		end
		local hits = Targets.InCapsule(start, endPos, spec.Radius or 5, areaFilter(ctx))
		self:_specialHits(ctx, hits, ctx.Raw, { KnockbackDir = ctx.FlatDir })
	end)
end

function CombatService:_specialWhirlwind(ctx, payload)
	local spec = ctx.Spec
	local hits = math.max(1, spec.Hits or 4)
	local duration = spec.Duration or 1.2
	ctx.St.BusyUntil = now() + duration
	self:_speed(ctx.Player, "Special", 0.7)
	fx(ctx.Root.Position, payload)
	task.spawn(function()
		for i = 1, hits do
			task.wait(duration / hits)
			if not stillValid(ctx) then
				break
			end
			local root = Targets.RootOf(ctx.Char)
			if not root then
				break
			end
			fx(root.Position, { Kind = "SpecialHit", Pos = root.Position, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = spec.Radius, Index = i } })
			local list = Targets.InRadius(root.Position, spec.Radius or 10, areaFilter(ctx))
			self:_specialHits(ctx, list, ctx.Raw, { Center = root.Position, Knockback = if i == hits then 25 else 4 })
		end
		self:_speed(ctx.Player, "Special", nil)
	end)
end

function CombatService:_specialCleave(ctx, payload)
	local spec = ctx.Spec
	fx(ctx.Root.Position, payload)
	local range = spec.Range or spec.Radius or 11
	local function strike()
		if not stillValid(ctx) then
			return
		end
		local root = Targets.RootOf(ctx.Char)
		if not root then
			return
		end
		local cf = CFrame.lookAt(root.Position, root.Position + ctx.FlatDir)
		local list = Targets.InCone(cf, range + Balance.Combo.RangeTolerance, spec.Angle or 160, areaFilter(ctx), Balance.Combo.AngleTolerance)
		self:_specialHits(ctx, list, ctx.Raw, { Knockback = spec.Knockback or 30 })
	end
	if spec.Pull and spec.Pull > 0 then
		ctx.St.BusyUntil = now() + 0.4
		for _, e in ipairs(Targets.InRadius(ctx.Root.Position, range * 1.6, areaFilter(ctx))) do
			if self:CanHitTarget(ctx.Player, e) then
				self:Knockback(e.Model, ctx.Root.Position - e.Root.Position, spec.Pull)
			end
		end
		task.delay(0.35, strike)
	else
		task.delay(SWING_DELAY * 2, strike)
	end
end

function CombatService:_specialGroundSlam(ctx, payload)
	local spec = ctx.Spec
	local hits = math.max(1, spec.Hits or 1)
	local duration = spec.Duration or 0
	fx(ctx.Root.Position, payload)
	ctx.St.BusyUntil = now() + math.min(0.5, duration + 0.2)
	task.spawn(function()
		task.wait(0.15)
		for i = 1, hits do
			if i > 1 then
				task.wait(duration / hits)
			end
			local root = Targets.RootOf(ctx.Char)
			if not root or not Targets.IsAlive(ctx.Char) then
				break
			end
			local center = root.Position - Vector3.new(0, 2.5, 0)
			if hits > 1 then
				-- Multi-hit slams (eruptions) burst under the nearest enemies inside the radius.
				local list = Targets.InRadius(center, spec.Radius or 14, areaFilter(ctx))
				local target = list[1]
				if target and i > 1 then
					center = target.Root.Position
				end
				fx(center, { Kind = "SpecialHit", Pos = center, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = (spec.Radius or 14) * (if i > 1 then 0.5 else 1), Index = i } })
				local area = if i > 1 then Targets.InRadius(center, (spec.Radius or 14) * 0.5, areaFilter(ctx)) else list
				self:_specialHits(ctx, area, ctx.Raw, { Center = center, Knockback = spec.Knockback })
			else
				fx(center, { Kind = "SpecialHit", Pos = center, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = spec.Radius, Index = i } })
				self:_specialHits(ctx, Targets.InRadius(center, spec.Radius or 14, areaFilter(ctx)), ctx.Raw, { Center = center, Knockback = spec.Knockback })
			end
		end
	end)
end

function CombatService:_specialSingularity(ctx, payload)
	local spec = ctx.Spec
	local radius = spec.Radius or 20
	local center = aimPoint(ctx.Root, ctx.Aim, spec.Range or radius)
	local ground = Targets.GroundAt(center)
	if ground then
		center = ground + Vector3.new(0, 2, 0)
	end
	payload.Extra.Target = center
	fx(center, payload)
	local duration = spec.Duration or 1.5
	task.spawn(function()
		local ticks = math.max(1, math.floor(duration / 0.25))
		for _ = 1, ticks do
			task.wait(duration / ticks)
			for _, e in ipairs(Targets.InRadius(center, radius, areaFilter(ctx))) do
				if self:CanHitTarget(ctx.Player, e) then
					local dist = (e.Root.Position - center).Magnitude
					if dist > 2 then
						self:Knockback(e.Model, center - e.Root.Position, math.min(spec.Pull or 40, dist * 4))
					end
				end
			end
		end
		if player_left(ctx.Player) then
			return
		end
		fx(center, { Kind = "SpecialHit", Pos = center, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = radius * 0.6, Index = 1 } })
		self:_specialHits(ctx, Targets.InRadius(center, radius * 0.6, areaFilter(ctx)), ctx.Raw, { Center = center, Knockback = 10, Stun = 0.5 })
	end)
end

function CombatService:_specialReap(ctx, payload)
	local spec = ctx.Spec
	local hits = math.max(1, spec.Hits or 1)
	fx(ctx.Root.Position, payload)
	ctx.St.BusyUntil = now() + 0.3 * hits
	task.spawn(function()
		local total = 0
		for i = 1, hits do
			task.wait(if i == 1 then 0.12 else 0.35)
			if not stillValid(ctx) then
				break
			end
			local root = Targets.RootOf(ctx.Char)
			if not root then
				break
			end
			fx(root.Position, { Kind = "SpecialHit", Pos = root.Position, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = spec.Radius, Index = i } })
			for _, e in ipairs(Targets.InRadius(root.Position, spec.Radius or 12, areaFilter(ctx))) do
				if self:CanHitTarget(ctx.Player, e) then
					local threshold = spec.ExecuteThreshold
					if threshold and e.Kind == "Enemy" and e.Humanoid.MaxHealth > 0 and e.Humanoid.Health / e.Humanoid.MaxHealth <= threshold then
						total += self:DealDamage(ctx.Player, e.Humanoid, e.Humanoid.Health + 1, { Kind = "True", Position = e.Root.Position, NoLifeSteal = true, Crit = true })
					else
						total += self:_meleeHit(ctx.Player, ctx.St, ctx.Stats, ctx.Def, root, e, ctx.Raw, spec.Knockback or 12, { KnockbackDir = e.Root.Position - root.Position })
					end
				end
			end
		end
		local hum = Targets.HumanoidOf(ctx.Char)
		if hum and total > 0 and spec.HealPercent then
			self:Heal(hum, total * spec.HealPercent, ctx.Player)
		end
	end)
end

function CombatService:_specialFlurry(ctx, payload)
	local spec = ctx.Spec
	local hits = math.max(1, spec.Hits or 6)
	local duration = spec.Duration or 1
	ctx.St.BusyUntil = now() + duration
	self:_speed(ctx.Player, "Special", 0.5)
	fx(ctx.Root.Position, payload)
	task.spawn(function()
		for i = 1, hits do
			task.wait(duration / hits)
			if not stillValid(ctx) then
				break
			end
			local root = Targets.RootOf(ctx.Char)
			if not root then
				break
			end
			local last = i == hits
			local cf = CFrame.lookAt(root.Position, root.Position + ctx.FlatDir)
			local list = Targets.InCone(cf, (spec.Range or 6) + Balance.Combo.RangeTolerance, 100, areaFilter(ctx), Balance.Combo.AngleTolerance)
			fx(root.Position, { Kind = "SpecialHit", Pos = root.Position + ctx.FlatDir * 3, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = spec.Radius, Index = i } })
			self:_specialHits(ctx, list, ctx.Raw, { Knockback = if last then (spec.Knockback or 40) else 2, KnockbackDir = ctx.FlatDir + Vector3.new(0, if last then 1 else 0, 0) })
		end
		self:_speed(ctx.Player, "Special", nil)
	end)
end

function CombatService:_specialImpale(ctx, payload)
	local spec = ctx.Spec
	fx(ctx.Root.Position, payload)
	local start = ctx.Root.Position
	local range = spec.Range or 16
	local dist = clearDistance(start, ctx.FlatDir, range, { ctx.Char })
	local finish = start + ctx.FlatDir * math.max(dist, 3)
	local lineRadius = math.min(spec.Radius or 3, 3)
	task.delay(SWING_DELAY * 2, function()
		if not stillValid(ctx) then
			return
		end
		local list = Targets.InCapsule(start, finish, lineRadius, areaFilter(ctx))
		self:_specialHits(ctx, list, ctx.Raw, { KnockbackDir = ctx.FlatDir, Knockback = spec.Knockback or 20 })
		-- Large-radius impales with a Duration leave a toxic cloud at the first target hit.
		if spec.Duration and (spec.Radius or 0) > lineRadius then
			local first = list[1]
			local center = if first then first.Root.Position else finish
			fx(center, { Kind = "SpecialHit", Pos = center, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = spec.Radius, Index = 1, Lifetime = spec.Duration } })
			for _, e in ipairs(Targets.InRadius(center, spec.Radius, areaFilter(ctx))) do
				if self:CanHitTarget(ctx.Player, e) then
					Status.Apply(e.Model, "Poison", { DamagePerTick = ctx.Raw * 0.12, Duration = spec.Duration }, ctx.Player, ctx.Char)
				end
			end
		end
	end)
end

function CombatService:_specialVolley(ctx, payload)
	local spec = ctx.Spec
	local hits = math.max(1, spec.Hits or 5)
	local def = ctx.Def
	if spec.Duration then
		-- Falling strikes around the aimed point.
		local center = aimPoint(ctx.Root, ctx.Aim, spec.Range or 45)
		local ground = Targets.GroundAt(center)
		if ground then
			center = ground
		end
		payload.Extra.Target = center
		fx(center, payload)
		local strikeRadius = math.max(3, (spec.Radius or 9) * 0.45)
		task.spawn(function()
			task.wait(0.35)
			for i = 1, hits do
				if player_left(ctx.Player) then
					break
				end
				local offset = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
				if offset.Magnitude > 1 then
					offset = offset.Unit
				end
				local pos = center + offset * (spec.Radius or 9) * 0.8
				fx(pos, { Kind = "SpecialHit", Pos = pos, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = strikeRadius, Index = i } })
				self:_specialHits(ctx, Targets.InRadius(pos, strikeRadius, areaFilter(ctx)), ctx.Raw, { Center = pos, Knockback = 8 })
				task.wait(spec.Duration / hits)
			end
		end)
		return
	end
	-- Fan of projectiles.
	fx(ctx.Root.Position, payload)
	local proj = (def and def.Projectile) or DEFAULT_PROJECTILE
	local origin = muzzleOrigin(ctx.Char, ctx.Root)
	local fan = math.min(80, 8 * hits)
	local homing = spec.Homing or proj.Homing or 0
	local targetsForHoming = {}
	if homing > 0 then
		for _, e in ipairs(Targets.InRadius(ctx.Root.Position, spec.Range or 100, { Enemies = true, Players = true, Exclude = { ctx.Char } })) do
			if self:CanHitTarget(ctx.Player, e) then
				table.insert(targetsForHoming, e.Model)
			end
		end
	end
	local explode = if (proj.Explode or 0) > 0 then (spec.Radius or proj.Explode) else 0
	for i = 1, hits do
		local yaw = if hits > 1 then (i - (hits + 1) / 2) * (fan / (hits - 1)) else 0
		local dir = (CFrame.fromAxisAngle(Vector3.yAxis, math.rad(yaw)) * ctx.Dir).Unit
		local homingTarget = if #targetsForHoming > 0 then targetsForHoming[((i - 1) % #targetsForHoming) + 1] else nil
		self:_launch(ctx.Player, ctx.St, ctx.Stats, def, origin, dir, {
			Raw = ctx.Raw,
			Pierce = (proj.Pierce or 0) + (spec.ExtraPierce or 0),
			Explode = explode,
			Knockback = spec.Knockback or def.Knockback or 10,
			Speed = (proj.Speed or 160) * (ctx.Stats.ProjectileSpeed or 1),
			Gravity = proj.Gravity or 0,
			Radius = if explode > 0 then (proj.Radius or 1) else (spec.Radius or proj.Radius or 0.6),
			Lifetime = math.max(proj.Lifetime or 1, (spec.Range or 60) / math.max(1, proj.Speed or 160)),
			Homing = homing,
			HomingTarget = homingTarget,
			Size = proj.Size or 0.35,
			Pull = proj.Pull,
			SpecialId = spec.Id,
			NoProcs = true,
		})
	end
end

function CombatService:_specialBeam(ctx, payload)
	local spec = ctx.Spec
	local hits = math.max(1, spec.Hits or 1)
	local duration = spec.Duration or 0
	local range = spec.Range or 70
	ctx.St.BusyUntil = now() + duration
	if duration > 0 then
		self:_speed(ctx.Player, "Special", 0.4)
	end
	fx(ctx.Root.Position, payload)
	task.spawn(function()
		for i = 1, hits do
			if i > 1 then
				task.wait(duration / hits)
			elseif duration <= 0 then
				task.wait(0.1)
			end
			if not stillValid(ctx) then
				break
			end
			local root = Targets.RootOf(ctx.Char)
			if not root then
				break
			end
			-- Channelled beams follow the character's facing.
			local dir = if duration > 0 then aimDirection(root, nil) else ctx.Dir
			local origin = muzzleOrigin(ctx.Char, root)
			local dist = clearDistance(origin, dir, range, { ctx.Char })
			local finish = origin + dir * dist
			fx(origin, { Kind = "SpecialHit", Pos = origin, Extra = { Id = spec.Id, Kind = spec.Kind, Radius = spec.Radius, Index = i, EndPos = finish } })
			local list = Targets.InCapsule(origin, finish, spec.Radius or 2.5, areaFilter(ctx))
			for _, e in ipairs(list) do
				if self:CanHitTarget(ctx.Player, e) then
					local crit, mult = self:_rollCrit(ctx.Player, ctx.St, ctx.Stats, root, e.Root, nil)
					self:DealDamage(ctx.Player, e.Humanoid, ctx.Raw * mult, {
						Kind = "Physical",
						Crit = crit,
						Knockback = if hits == 1 then (spec.Knockback or 30) else 0,
						KnockbackDir = dir,
						Position = e.Root.Position,
						ArmorPierce = ctx.Def.ArmorPierce,
					})
				end
			end
		end
		self:_speed(ctx.Player, "Special", nil)
	end)
end

function CombatService:_specialOvercharge(ctx, payload)
	local spec = ctx.Spec
	local duration = spec.Duration or 4
	local st = ctx.St
	st.OverchargeUntil = now() + duration
	st.OverchargeRate = spec.FireRateMultiplier or 2
	st.OverchargePierce = spec.ExtraPierce or 1
	ctx.Char:SetAttribute("Overcharged", true)
	fx(ctx.Root.Position, payload)
	local untilT = st.OverchargeUntil
	task.delay(duration, function()
		if st.OverchargeUntil == untilT and ctx.Char.Parent then
			ctx.Char:SetAttribute("Overcharged", false)
		end
	end)
end

------------------------------------------------------------------------------------------
-- Remote + lifecycle
------------------------------------------------------------------------------------------

local function validData(action: string, data): boolean
	if data == nil then
		return action ~= "Heavy"
	end
	if type(data) ~= "table" then
		return false
	end
	for k, v in pairs(data) do
		if k == "Aim" or k == "Dir" then
			if not Net.isVector3(v) then
				return false
			end
		elseif k == "On" then
			if type(v) ~= "boolean" then
				return false
			end
		elseif k == "Phase" then
			if v ~= "Start" and v ~= "Release" then
				return false
			end
		else
			return false
		end
	end
	return true
end

function CombatService:_onAction(player: Player, action: string, data)
	if not validData(action, data) then
		return
	end
	if action == "Light" then
		self:_light(player, data)
	elseif action == "Heavy" then
		self:_heavy(player, data)
	elseif action == "Block" then
		self:_block(player, data)
	elseif action == "Dodge" then
		self:_dodge(player, data)
	elseif action == "Fire" then
		self:_fire(player, data, nil, false)
	elseif action == "Special" then
		self:_special(player, data)
	end
end

function CombatService:_fallDamageEnabled(player: Player): boolean
	if not Balance.FallDamage.Enabled then
		return false
	end
	local EventService = self.Registry.EventService
	if EventService then
		local ok, active = pcall(EventService.GetActive, EventService)
		if ok and active == "gravity_collapse" then
			return false
		end
	end
	local tdef = self:_transformation(player)
	if tdef and tdef.Mechanics and tdef.Mechanics.Hover then
		return false
	end
	return true
end

function CombatService:_onCharacter(player: Player, char: Model)
	-- Fresh combat state per life.
	local old = states[player]
	if old and old.HeavyStart then
		old.HeavyStart = nil
	end
	states[player] = nil
	local st = getState(player)
	if shields[player] then
		self:_endShield(player, "Death")
	end
	char:SetAttribute("Blocking", false)
	char:SetAttribute("Dodging", false)
	char:SetAttribute("Shield", 0)
	char:SetAttribute("SpecialReadyAt", 0)
	self:SetInvulnerable(char, Balance.Respawn.InvulnerableAfterRespawn)

	local hum = char:WaitForChild("Humanoid", 10)
	if not hum or not hum:IsA("Humanoid") then
		return
	end
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not root or not root:IsA("BasePart") then
		return
	end
	local fallStartY: number? = nil
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Freefall then
			fallStartY = root.Position.Y
		elseif new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			local startY = fallStartY
			fallStartY = nil
			if not startY or hum.Health <= 0 then
				return
			end
			local height = startY - root.Position.Y
			if height <= 0 then
				return
			end
			local velocity = math.sqrt(2 * workspace.Gravity * height)
			local fd = Balance.FallDamage
			if velocity > fd.MinVelocity and self:_fallDamageEnabled(player) then
				local percent = math.min(fd.MaxPercent, (velocity - fd.MinVelocity) * fd.DamagePerVelocity * 0.01)
				self:DealDamage(nil, hum, hum.MaxHealth * percent, { Kind = "Environment", IgnoreIFrames = true, NoLifeSteal = true })
				fx(root.Position, { Kind = "Hit", Source = char, Pos = root.Position, Extra = { Amount = 0, Crit = false, DamageKind = "Environment", Sound = "Land" } })
			end
		end
	end)
	hum.Died:Connect(function()
		if states[player] == st then
			self:_cancelHeavy(player, st, true)
			st.Blocking = false
		end
		if shields[player] then
			self:_endShield(player, "Death")
		end
		Status.Clear(char, nil)
	end)
end

function CombatService:Init(registry)
	self.Registry = registry
end

function CombatService:Start()
	Players.RespawnTime = Balance.Respawn.Time

	Status.Setup({
		Damage = function(sourcePlayer, sourceModel, humanoid, amount, _kind)
			return self:DealDamage(sourcePlayer or sourceModel, humanoid, amount, { Kind = "Dot", NoLifeSteal = true, IgnoreBlock = true, IgnoreIFrames = true })
		end,
		SetPlayerSpeed = function(player, key, mult)
			self:_speed(player, key, mult)
		end,
		IsStunImmune = function(model)
			local player = Players:GetPlayerFromCharacter(model)
			local ProgressionService = self.Registry.ProgressionService
			if player and ProgressionService then
				local ok, immune = pcall(ProgressionService.IsStunImmune, ProgressionService, player)
				return ok and immune == true
			end
			return false
		end,
	})

	Net.OnServer("CombatAction", function(player, action, data)
		self:_onAction(player, action, data)
	end, { Net.V.OneOf(Net.Actions.CombatAction), Net.V.Optional(Net.V.Table(4)) })

	local function hook(player: Player)
		player.CharacterAdded:Connect(function(char)
			self:_onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(self._onCharacter, self, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, p in ipairs(Players:GetPlayers()) do
		hook(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		shields[player] = nil
	end)
end

return CombatService
