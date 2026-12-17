# RIFTBOUND server — cross-service API (binding, extends ARCHITECTURE §4)

Every service is `src/server/Services/<Name>.luau` (ModuleScript returning the service table,
see ARCHITECTURE §2). `src/server/Main.server.luau` already exists and boots them. Cross-calls go
through `self.Registry.<Service>` and MUST be nil-checked (`local C = self.Registry.CombatService; if C then ... end`).
Never call another service in `Init`. Use the existing helpers:
`Modules/Gameplay/Signal`, `Modules/Gameplay/Targets`, `Modules/Progression/Feedback`,
`Modules/Progression/CharacterUtil` (require via `script.Parent.Parent.Modules...`).

Require pattern inside a service:
```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Net = require(Shared:WaitForChild("Net"))
local Modules = script.Parent.Parent:WaitForChild("Modules")
local Targets = require(Modules:WaitForChild("Gameplay"):WaitForChild("Targets"))
```

## Group P — progression / economy / social

### DataService (Priority 1)
- `GetProfile(player) -> profile?`, `WaitForProfile(player, timeout?) -> profile?`
- `OnProfileLoaded(callback(player, profile))` — also called immediately for already-loaded players.
- `OnProfileReleasing(callback(player, profile))` — before final save on leave.
- `MarkDirty(player)`
- `Sync(player, key)` — fires StateSync(key, payload) built from the profile for every §5 key
  except "Cooldowns" (AbilityService sends that itself). Payloads exactly as ARCHITECTURE §5
  (`"Level"` = {Level, XP, XPToNext}, `"Stats"` = {Stats, StatPoints, Combat = StatsService:GetCombatStats}, ...).
  `SyncAll(player)` sends every key.
- Owns remotes `GetSnapshot` and `SettingsAction` (whitelist via `Balance.Settings`).
- Extra profile fields it reconciles on load (beyond §5): `ShopPurchases = {}`,
  `QuestCooldowns = {}` (questId -> os.time() when it may be accepted again),
  `TransformCooldownUntil = 0` (os.time), `PvPKillLog = {}` (victimUserId -> os.time()).
- New profiles: apply `Progression.NewPlayer` (items via InventoryService is not yet started, so
  DataService builds the inventory entries itself: `uid = Util.NewUid()`, entry
  `{Id, Rarity, Upgrade = 0, Locked = false}`, equip when `Equip`).
- In Studio without API access (`pcall` on GetDataStore / first UpdateAsync fails) it logs once and
  keeps profiles in memory. Session lock key `Lock = {JobId, Time}` inside the saved record.

### StatsService (Priority 5)
- `GetCombatStats(player) -> CombatStats` (cached; `Formulas.CombatStatsFromProfile`).
- `Refresh(player)` — recompute, apply MaxHealth (keep health fraction), WalkSpeed
  (= MoveSpeed × runtime multipliers), set character attributes `MaxStamina`, `MaxEnergy`, clamp
  `Stamina`/`Energy`; then `DataService:Sync(player, "Stats")`.
- `SpendStamina(player, n) -> bool`, `SpendEnergy(player, n) -> bool`, `GiveEnergy(player, n)`,
  `GiveStamina(player, n)`.
- `SetSpeedMultiplier(player, key, mult?)` — runtime WalkSpeed multipliers (block, heavy charge,
  frozen event, slows). nil removes. WalkSpeed = MoveSpeed × product(multipliers), min 2 (0 when rooted
  key "Root" = 0 is allowed).
- `MarkCombat(player)` — resets the out-of-combat timer (regen uses `Balance.Player`).
- One 10 Hz loop over players: stamina/energy regen with RegenDelay, health regen.
- Character attributes (server-owned numbers): `Stamina`, `MaxStamina`, `Energy`, `MaxEnergy`.

### ProgressionService (Priority 10)
- `AwardXP(player, amount, reason)` (applies `XPBonus`, party share is done by callers via
  PartyService), `AwardShards(player, n, reason)` (applies `ShardBonus` when n > 0; negative n
  spends, returns bool), `AwardCores(player, n, reason)`, `GetLevel(player)`.
- `SpendCurrency(player, {Shards, Cores, Materials}) -> bool` (atomic check then deduct),
  `CanAfford(player, price) -> bool`, `AddMaterial(player, id, n)` (also QuestService:Track("Collect")).
- Level ups: stat + skill points, `Progression.LevelRewards`, full heal, Notify "Level",
  `Feedback.LevelUpFX`, QuestService:Track(player, "Level", "*", newLevel).
- Owns remotes `SkillAction` (UnlockNode, UpgradeAbility (unlock rank 1 when not unlocked, else upgrade),
  SetHotbar {Slot=1..4, Id}, SpendStat {Stat, Amount}), `RebirthAction`, `TransformAction`.
- Transformations: `GetActiveTransformation(player) -> id?`, `IsStunImmune(player)`. Activation
  sets `profile.Transformations.Active`, Refresh stats, applies Visual on the character (Highlight,
  particles, aura light, size via Humanoid BodyScale values when R15), ends after Duration, cooldown
  stored in `TransformCooldownUntil`. Mechanics executed: HealOnActivate, StompRadius/StompDamagePercent
  (on activate, via CombatService:DealDamage), VoidPulseInterval/Radius/DamagePercent (loop while
  active), Hover (BodyPosition-free: a VectorForce lift), StunImmune / DodgeEcho read by CombatService
  through `GetActiveTransformation`.
- Rebirth per `Progression.Rebirth` (milestones grant transformations, stat points, items).

### LeaderboardService (Priority 20)
- leaderstats `Level`, `Rebirths` (IntValues) kept current; OrderedDataStores "RB_Level",
  "RB_BossKills", "RB_Rebirths" written on profile release and every 5 min; `GetLeaderboard(kind)`
  remote returns top 50 cached for 60 s (falls back to current-server players when unavailable).
- `Refresh(player)` updates leaderstats.

### PartyService (Priority 20)
- `AreAllies(a, b) -> bool` (same party; a == b is true), `GetParty(player) -> {Player}` (always
  includes player), `GetMembersNear(player, position, radius) -> {Player}`.
- Remote PartyAction / PartyState per §3.

### InventoryService (Priority 10)
- `GiveItem(player, itemId, rarity?) -> uid?` (rolls rarity when nil; when full and
  `Balance.Loot.FullInventoryShardConversion`, salvages it into shards and returns nil),
  `RemoveItem(player, uid) -> entry?` (unequips first), `GetEquipped(player, slot) -> (def, entry)?`,
  `HasSpace(player, n?)`, `GetEntry(player, uid)`.
- Owns InventoryAction (Equip/Unequip/Salvage/Lock/Upgrade).
- Builds visible weapon / armor / trinket models on spawn and on change (CONFIG_REFERENCE Items
  Visual spec, welded with CharacterUtil, folder `RiftGear` in the character). Weapon model
  is named `RiftWeapon` (Model) with an `Attachment` pair "TrailBottom"/"TrailTop" in the first part
  and a Trail child named "SwingTrail" (Enabled = false; client enables during swings) and an
  Attachment "Muzzle" when the def has `Muzzle`. Gauntlets (Dual) mirror onto LeftHand.
- Calls `StatsService:Refresh` after equip changes.

### LootService (Priority 30)
- `RollDrop(player, dropTableId, position, extraLuck?) -> result` (Formulas.RollDropTable with
  player's LootLuck; gives items via InventoryService, shards/cores via ProgressionService,
  materials via ProgressionService:AddMaterial; fires ChestOpened {Pos, Items={{Id,Rarity,Uid}}, Shards}
  and Notify "Loot" (rarity) for items; announces rarities with `Announce` server-wide.
- `GiveRewardTable(player, rewards {XP, Shards, Cores, Items={{Id,Rarity}}, Materials={[id]=n}}, reason)`.
- Chests at `ChestSpawn` markers (built from parts, ProximityPrompt HoldDuration
  `Balance.Loot.ChestOpenTime`, per-player cooldown = respawn timer per tier; drop table `chest_<Tier>`;
  QuestService:Track("OpenChest", "chest_"..tier); `Counters.ChestsOpened`).
- Resource nodes (`ResourceNode` tag, attr `Material`): hitting them with a weapon is reported by
  CombatService calling `LootService:HitResource(player, part)`; after `ResourceHits` hits it yields
  `ResourceYield` materials and hides for `ResourceRespawn`. Also ProximityPrompt "Harvest" fallback.
- Secret areas (`SecretArea`, attr `SecretId`): touch → once per profile (`Discovered["secret:"..id]`)
  rewards `Balance.Discovery.Secret*` + drop table `secret`, Interact {Kind="Secret"}, Track Discover "secret:"..id.
- Zone discovery: 2 Hz loop over players resolving zone via `ZoneVolume` markers (fallback
  `Zones.FromPosition`), sets Player attribute `Zone`, first visit of Discoverable zone → rewards
  `Balance.Discovery.Zone*`, Interact {Kind="Discover"}, Track("Discover", zoneId), Sync "Discovered".
- `LabEntrance` markers (attr `Destination`, `Direction`): touching teleports the player between the
  surface entrance (250, 0, -480) and Helix Labs floor (250, -140+4, -700 area). Put this in LootService.

### QuestService (Priority 30)
- `Track(player, kind, key, amount)` (Level: set progress = amount), `Accept/Claim/Abandon/Track`
  via QuestAction, auto-accept `Next` on claiming a main quest, repeatable cooldowns in
  `profile.QuestCooldowns`, rewards via LootService:GiveRewardTable + Ability unlock.
  Completion Notify "Quest". Max active per `Quests.MaxActive`.

### ShopService (Priority 30), TradeService (Priority 30)
- ShopAction "Buy" per CONFIG_REFERENCE Shop (limits in `profile.ShopPurchases`).
- TradeAction / TradeState per §3 with `Balance.Economy` rules; atomic swap re-validating both sides.

## Group G — gameplay

### CombatService (Priority 20)
- `DealDamage(source, targetHumanoid, amount, opts) -> number` where source is a Player, a Model
  (enemy/boss/decoy) or nil. opts: `{Kind = "Physical"|"Ability"|"Dot"|"Environment"|"True",
  Crit = bool?, Knockback = number? (studs/s), KnockbackDir = Vector3?, Stun = number?,
  IgnoreBlock = bool?, IgnoreIFrames = bool?, Melee = bool?, Position = Vector3? (damage number
  position), NoNumber = bool?, NoLifeSteal = bool?, AbilityId = string?}`. Handles: decoys/enemy
  `DamageAmp` attribute (time freeze), i-frames, shields, blocking (frontal, stamina drain,
  guard break, perfect block → stun melee attacker), PvP permission and scaling
  (`PvPService:CanDamage`, `Formulas.PvPDamage`), Juggernaut, Thorns, LifeSteal, knockback
  (resist, boss immune), stun (diminishing), DamageNumber to attacker + victim, CombatFX "Hit",
  `StatsService:MarkCombat`. Fires `CombatService.Damaged` Signal
  `(sourcePlayer?, sourceModel?, targetModel, dealt, opts)` and `CombatService.Killed` Signal
  `(sourcePlayer?, sourceModel?, targetModel)` when the hit kills.
- `Heal(targetHumanoid, amount, sourcePlayer?)` (DamageNumber Kind "Heal").
- `ApplyStatus(targetModel, kind, params, sourcePlayer?)` kinds: Burn/Poison/Rend
  ({DamagePerTick, Duration}), Slow ({Amount, Duration}), Root ({Duration}), Stun ({Duration}),
  Weaken ({Amount, Duration}), Freeze ({Duration}) — sets model attributes `Stunned`, `Rooted`,
  `Frozen`, `Slow` (number), `Weakened` (number) so AI and clients can read them.
- `IsStunned(model) -> bool`, `IsInvulnerable(model) -> bool`, `Knockback(model, dir, force)`.
- `AddShield(player, amount, duration, opts {Reflect, BreakDamage, Radius, HealOnExpire, OnEnd})`,
  `GetShield(player) -> number`. Character attribute `Shield` (number) for UI.
- `SetInvulnerable(model, seconds)`.
- Player weapon handling for CombatAction (Light/Heavy {Phase="Start"/"Release"}/Block {On}/
  Dodge {Dir}/Fire {Aim}/Special {Aim}), combos, ranged projectiles (`Modules/Gameplay/Projectiles`),
  weapon OnHit procs, trinket Proc, SkillTree mechanics (Juggernaut, Earthshaker, ShadowStep,
  Deadeye, Overload is read by AbilityService, EchoCast by AbilityService), resource hits
  (`LootService:HitResource`), Destructible hits (`AtmosphereService:DamageProp(part, amount, player)`).
- Respawn: `Players.RespawnTime = Balance.Respawn.Time`, spawn protection
  (`SetInvulnerable` InvulnerableAfterRespawn), fall damage (`Balance.FallDamage`, disabled while
  `EventService:GetActive() == "gravity_collapse"`).
- Character attribute `Blocking` (bool), `Dodging` (bool) for client animation.
- `CombatService.SpeedScale` none — speed goes through StatsService:SetSpeedMultiplier.

### Modules/Gameplay/Projectiles
- `Projectiles.Fire(spec)` spec = `{Owner = Player|Model, Team = "Player"|"Enemy", Origin, Direction,
  Speed, Gravity, Radius, Lifetime, Pierce, Homing, HomingTarget = Model?, Explode, Color, Size,
  OnHit = function(target, position) -> (), OnExpire = function(position)?}`; server simulation on
  Heartbeat with `Balance.Ranged.ProjectileStep`, world raycasts, `Targets.InRadius` with the team
  filter (Player team hits Enemies (+Players when PvP allowed, decided in OnHit), Enemy team hits
  Players + Decoys). Fires CombatFX `{Kind="Projectile", Pos=Origin, Dir=velocity, Extra={Id, Speed,
  Gravity, Lifetime, Color, Size}}` to all and `{Kind="ProjectileEnd", Pos, Extra={Id, Explode}}`.
  `Projectiles.FreezeIn(position, radius, seconds)` for time freeze rank 5.

### AbilityService (Priority 30)
- UseAbility handler, cooldowns (send StateSync "Cooldowns" {[id] = endsAtServerTime}),
  `Abilities` rank values, energy cost (Overload ×1.2, every 4th free → +35% damage), EchoCast,
  AbilityKillRefund, QuestService:Track("UseAbility", id). Implements all six abilities
  (decoy clones are Models in `Targets.DecoyFolder()` tagged "Decoy" with Humanoid and attribute
  `Owner` = UserId; EnemyService targets the nearest decoy within TauntRadius first).
- `GetCooldowns(player)`.

### PvPService (Priority 25)
- `CanDamage(attacker, victim) -> bool`, PvPToggle remote (Player attribute `PvP`),
  `IsInPvPZone(player)`, kill rewards (`Balance.PvP`), spawn protection, combat lock. Connects to
  `CombatService.Killed`.

### EnemyService (Priority 40)
- Spawns at `EnemySpawn` markers (attrs Zone, Tier) when a player is within ~250 studs; despawn
  when no player within `Balance.Enemy.DespawnDistance`. Rigs via `Modules/Gameplay/RigBuilder`
  (`RigBuilder.Build(visualSpec, name) -> Model` with HumanoidRootPart, Humanoid, Motor6Ds named
  after groups; `RigBuilder.BuildBoss` same). Enemy models: parent `Targets.EnemyFolder()`, tag
  "Enemy", attributes `EnemyId`, `Level`, `Elite`, `DisplayName`, `MaxHealth`, `State`
  ("Idle"/"Chase"/"Windup"/"Attack"), `Behavior`.
- `SpawnEnemy(enemyId, position, level?, opts {Zone, Invasion, NoLoot, Leash, Target}) -> Model`,
  `GetEnemies() -> {Model}`, `CountWhere(fn)`, `Despawn(model)`,
  `SetGlobalModifier(key, {DamageMultiplier?, SpeedMultiplier?})` (events), `RecordDamage` via
  CombatService.Damaged. Death → XP (Formulas.KillXP, party share), RollDrop, Track Kill,
  `Counters.Kills`, energy KillRefund, EnemyFX Death. Signal `EnemyService.EnemyKilled(model, enemyId, contributors)`.
- AI 8 Hz near players / 2 Hz far, one loop over enemies; attacks telegraphed with EnemyFX
  {Kind="Telegraph", Enemy, Pos, Radius, Duration, Shape, Extra?} then resolved server-side
  (Melee/Cone/Circle/Projectile/Charge/Blink/Summon). Fires EnemyFX "Attack" when resolving.

### BossService (Priority 45)
- Spawns each boss at its `BossArena` marker (void_sovereign on its SpawnInterval with warning),
  phases, enrage, BossState updates (≤ 4 Hz) to players within `Balance.Boss.HealthBarRadius`,
  arena reset, rewards to contributors (Rewards + RollDrop "boss_"..id + Track BossKill +
  Counters.BossKills), `GetActiveBossState(player) -> payload?`, `GetBosses()`. Boss attack
  shapes: Cone, Circle (Pull/Lift/Slow), Projectile, Barrage, Ring, Beam, Blink, Leap, Summon.

### EventService (Priority 50)
- Schedule per `Events.Schedule`; `GetActive() -> eventId?`, `GetActiveInfo() -> {Id, EndsAt}?`,
  `StartEvent(id)` (for testing), DimensionEvent Warn/Start/End; all six events' server gameplay
  per ARCHITECTURE §7 and `Events.Params`; completion rewards to every player alive at the end.
  Fires CombatFX kinds the client uses: "GravityPulseWarn", "GravityPulse", "MeteorWarn" (Pos,
  Extra={Radius, Time}), "MeteorImpact", "CorruptionZone" (Pos, Extra={Radius, Lifetime}),
  "Lightning" (Pos, Extra={Radius, Telegraph}), "WarmthSource" (Pos, Extra={Radius}).

## Group W — world

### MapService (Priority 0)
- If `workspace.World` exists: (re)tag only — markers already carry tags. Then ENSURE every zone
  in `Config.Zones` has at least a `ZoneVolume` marker, and generate missing gameplay markers for
  zones whose folder `workspace.World.Zones.<zoneId>` does not exist yet (simple deterministic
  fallback ground + EnemySpawn/ChestSpawn/BossArena/PvPZone/Shelter markers + a few props), so
  the game is playable before every zone is hand-built. If `workspace.World` does not exist build
  that fallback for every zone (Haven with SpawnLocations, ShopTerminal, QuestBoard).
- `GetMarkers(tag, filter?) -> {BasePart}` (filter = {[attr] = value} or function(part) -> bool).

### AtmosphereService (Priority 60)
- Lighting ClockTime cycle (dusk-heavy: 20 min cycle staying mostly between 17 and 6).
- `Destructible` props: `DamageProp(part, amount, player)`, break into debris, respawn after 60 s.
- `NeonFlicker` tagged parts: no server loop (client flickers).

## World notes (from the zone build scripts in world/)
- Zone resolution: ZoneVolume boxes overlap (fracture_ring sits inside the ashen_wastes box,
  helix_labs is under neon_city). When a point is inside several ZoneVolume markers, the one with
  the SMALLEST volume wins.
- PvPZone markers may carry a `Radius` attribute: then a point counts as inside only when it is
  inside the box AND within Radius (flat distance) of the box centre.
- LabEntrance markers carry `Exit` (Vector3): teleport the touching player to `Exit`
  (surface "Down" → lab hub floor, lab "Up" → surface). Per-player 3 s debounce.
- ResourceNode parts are visible meshes of parts (CanQuery = true) with attrs `Material`, `Zone`.
- Shelter boxes exist in Haven, Whisperwood shrines, Ashen freighter wrecks, the Helix reactor
  rooms and Rift Crater bunkers.
- Destructible props carry `Health` and `Debris` attributes.

## Sprint
- Remote `Sprint` (C->S, boolean, rate Balance.RateLimits.Sprint). StatsService:_setSprint applies speed multiplier key "Sprint", drains stamina while MoveDirection > 0.1, ends on exhaustion/respawn. `StatsService:IsSprinting(player)`; Player attribute `Sprinting`.
