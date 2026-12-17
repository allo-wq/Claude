# RIFTBOUND Config Reference

Exact shapes of every module under `src/shared` (`ReplicatedStorage.Riftbound`). Field names
here are the contract: code against them exactly. All Config modules are data-only (no side
effects at require time; a few normalise their own tables when required). Every module that
holds definitions also exposes a nil-safe `Get(id)`; always use it (or check the result)
before indexing with a string from the client.

```lua
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Items = require(Config:WaitForChild("Items"))
local Formulas = require(Shared:WaitForChild("Formulas"))
```

Conventions used everywhere:

- **Offset** `{x, y, z, rxDeg, ryDeg, rzDeg}`: position in studs then rotation in degrees.
  Convert with `Util.OffsetToCFrame(offset)` (`CFrame.new(x,y,z) * CFrame.Angles(rad rx, rad ry, rad rz)`)
  or `Util.ScaledOffsetToCFrame(offset, scale)`.
- **Shape** strings: `"Block"`, `"Ball"`, `"Cylinder"` (Part.Shape; cylinder axis is the part's X axis),
  `"Wedge"` (a `WedgePart`), `"CornerWedge"`. Build with `Util.NewShapePart(shape)`.
- **Range** `{Min = number, Max = number}`; roll with `Util.RandomRange(range)` / `Util.RandomInt`.
- **Modifier map** `{[statKey] = {Add = number?, Mul = number?}}`. Final stat =
  `(base + ΣAdd) * (1 + ΣMul)`, then caps (`Balance.Caps`). Used by SkillTree Effects,
  Progression stat points and rebirth bonuses, Transformation Modifiers, and (converted) item
  bonuses. See **Canonical stat keys** below.
- **Rarity ids**: `"Common","Uncommon","Rare","Epic","Legendary","Mythic","Cosmic"`.
- Colours are `Color3`, materials are `Enum.Material`, sounds are names in `Config.Sounds`.

---

## Canonical stat keys

`Formulas.ComputeCombatStats` returns every key below (all numbers, final after caps). The
first 13 are the `StatsService:GetCombatStats` contract keys.

| Key | Base | Meaning |
|---|---|---|
| MaxHealth | 100 + 10/level | max HP (integer) |
| Damage | weapon damage × level factor | final per-hit base damage before combo/heavy/type multipliers |
| CritChance | weapon CritChance | 0..0.75 |
| CritMultiplier | weapon CritMultiplier | damage multiplier on crit (cap 4) |
| Defense | 0 | see `Formulas.DamageReduction` |
| MaxStamina | 100 | integer |
| StaminaRegen | 24 | per second |
| MaxEnergy | 100 | integer |
| EnergyRegen | 4 | per second |
| AbilityPower | 1 | multiplier on ability damage/shields |
| CooldownReduction | 0 | fraction, cap 0.45 |
| MoveSpeed | 16 | final Humanoid.WalkSpeed (clamped 8..34) |
| LifeSteal | 0 | fraction of damage dealt healed (cap 0.25) |
| HealthRegen | 1 | HP/s (× `Balance.Player.OutOfCombatRegenMultiplier` out of combat) |
| AttackSpeed | 1 | multiplier on weapon AttackSpeed (0.5..2.5) |
| MeleeDamage / RangedDamage | 1 | extra multiplier for melee / ranged weapon hits |
| HeavyDamage | 1 | extra multiplier for heavy attacks |
| KnockbackPower | 1 | multiplier on knockback dealt |
| KnockbackResist | 0 | fraction of knockback ignored (1 = immune) |
| Thorns | 0 | fraction of melee damage taken reflected to the attacker |
| DotResist | 0 | fraction of burn/poison/rend damage ignored |
| VoidResist | 0 | fraction of Void Storm damage ignored |
| BlockReduction | 0 | added to `Balance.Block.DamageReduction` |
| PerfectBlockWindow | 0 | seconds added to `Balance.Block.PerfectWindow` |
| DodgeCostReduction | 0 | fraction off `Balance.Dodge.StaminaCost` |
| DodgeIFrames | 0 | seconds added to `Balance.Dodge.IFrames` |
| DodgeDistance | 1 | multiplier on `Balance.Dodge.Distance` |
| BackstabCrit | 0 | extra crit chance when hitting from behind |
| ProjectileSpeed | 1 | multiplier on projectile Speed |
| AbilityKillRefund | 0 | fraction of an ability's energy refunded when it kills |
| AbilityDuration | 1 | multiplier on ability Duration values |
| LootLuck | 0 | added to drop-table Luck |
| ShardBonus | 0 | +fraction shards from all sources |
| XPBonus | 0 | +fraction XP from all sources |

Extra non-numeric/derived fields also returned: `WeaponId` (string, "" unarmed),
`WeaponType` ("Melee"/"Ranged"/"Unarmed"), `WeaponAttackSpeed` (attacks per second, already ×
AttackSpeed), `WeaponRange` (studs).

Item bonus convention (armor `Bonus`, trinket `Passives`): keys in
`Formulas.PercentItemKeys` (`Damage`, `MoveSpeed`, `AttackSpeed`) are percentages (Mul);
every other key is additive. Positive values scale with `Formulas.PassiveScale(rarity, upgrade)`.

---

## Config/Rarities

```lua
Rarities.List : {string}                -- ordered, index = Order
Rarities.Defs[id] : RarityDef
Rarities.Get(id) -> RarityDef?
Rarities.Index(id) -> number            -- 1..7, 0 if unknown
Rarities.Clamp(id, minId?, maxId?) -> string
Rarities.Range(minId, maxId) -> {string}
```

| Field | Type | Notes |
|---|---|---|
| Id, Name | string | |
| Order | number | 1 (Common) .. 7 (Cosmic) |
| Color | Color3 | name/border colour |
| Glow | Color3 | lighter glow (UIStroke, PointLight, Highlight) |
| StatMultiplier | number | weapon damage / armor stats multiplier |
| DropWeight | number | base roll weight (see `Formulas.RarityWeights`) |
| SalvageShards | number | base salvage value |
| UpgradeCostMultiplier | number | upgrade shard cost multiplier |
| MaxUpgrade | number | max upgrade level (+N) |
| NotifySound | boolean | play RareLoot/LegendaryLoot sound on drop |
| Announce | boolean | announce drop to the whole server |
| ParticleRate, ParticleSize | number | weapon/drop sparkle ParticleEmitter (0 = none) |
| LightBrightness, LightRange | number | PointLight on weapon (0 = none) |
| BeamEffect | boolean | loot beam pillar on drops |

```lua
Legendary = { Id = "Legendary", Name = "Legendary", Order = 5, Color = Color3.fromRGB(251,191,36),
  Glow = Color3.fromRGB(253,224,71), StatMultiplier = 1.95, DropWeight = 10, SalvageShards = 160,
  UpgradeCostMultiplier = 3.0, MaxUpgrade = 9, NotifySound = true, Announce = true,
  ParticleRate = 9, ParticleSize = 0.25, LightBrightness = 1.8, LightRange = 10, BeamEffect = true }
```

StatMultiplier: Common 1.0, Uncommon 1.15, Rare 1.35, Epic 1.6, Legendary 1.95, Mythic 2.4, Cosmic 3.0.

---

## Config/Items

```lua
Items.StarterWeapon = "rift_blade"
Items.Defs[id]                 -- every equippable (Weapon, Armor, Trinket)
Items.Weapons / Items.Armor / Items.Trinkets : {string}   -- ordered id lists
Items.WeaponClasses[class]     -- class defaults (below)
Items.VisualTemplates[class](scale, extraParts?) -> Visual  -- used internally
Items.MaterialList : {string}; Items.Materials[id]
Items.DropTables[id]
Items.Get(id), Items.GetMaterial(id)
Items.GetDropTable(id)         -- also resolves "boss_<bossId>" -> Bosses.Defs[bossId].Drops
Items.IsAllowedRarity(def, rarity) -> boolean
```

### Weapon (Slot = "Weapon")

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description | string | |
| Slot | "Weapon" | |
| Type | "Melee" / "Ranged" | from class |
| Class | string | Blade, Greatsword, Hammer, Scythe, Gauntlets, Spear, PulseRifle, RiftBow, VoidCannon |
| MinLevel | number | level required to equip |
| Rarities | {string} | allowed rarities (contiguous, ascending) |
| BaseDamage | number | at Common, +0, level 1 |
| AttackSpeed | number | light attacks (or shots) per second |
| Range | number | melee reach / projectile max distance (studs) |
| CritChance, CritMultiplier | number | |
| Knockback | number | horizontal studs/s applied on hit |
| Arc | number | melee hit arc in degrees (0 for ranged) |
| HitboxDepth | number | melee box depth in front of the HRP |
| Dual | boolean | Gauntlets: mirror the model onto the left hand too |
| ArmorPierce | number? | fraction of defense ignored |
| Colors | {Primary, Accent, Glow: Color3} | colour roles for Visual parts |
| Combo | {Light: {number}, Heavy: HeavySpec} | |
| Projectile | ProjectileSpec? | ranged only |
| OnHit | OnHitSpec? | proc on hit |
| Special | SpecialSpec | the weapon's "Special" CombatAction |
| Visual | {Parts: {VisualPart}, Trail: {Bottom, Top}, Muzzle?} | weapon model spec |
| GripOffset | Offset | default `{0,0,0,-90,0,0}` (blade points forward) |

`Combo.Light` = damage multipliers per light hit in the chain (index wraps; last = finisher).
`HeavySpec = {Multiplier, ChargeTime, MaxCharge, MaxChargeBonus, Knockback, Radius}` (Radius > 0
= AoE heavy). Use `Formulas.HeavyMultiplier(def, chargeSeconds)`.

`ProjectileSpec = {Speed, Gravity, Pierce, Spread (deg), Count, Lifetime (s), Radius (hit radius),
Explode (AoE radius, 0 = none), Homing (0..1 turn strength), Size, Pull?}`.

`OnHitSpec = {Kind = "Burn"/"Poison"/"Rend"/"Chain"/"Heal"/"Echo"/"Weaken", Chance, DamagePercent?,
Duration?, Radius?, Targets?, Delay?, Amount?}`. DamagePercent is of the hit's damage
(per tick for DoTs, total for Heal/Echo/Chain).

`SpecialSpec = {Id, Name, Kind, Description, DamageMultiplier, Cooldown, StaminaCost, EnergyCost,
Range?, Radius?, Angle?, Hits?, Duration?, Knockback?, Stun?, Pull?, HealPercent?, ExecuteThreshold?,
Homing?, FireRateMultiplier?, ExtraPierce?}`. Kind ∈ `Wave` (line projectile), `Lunge`
(dash through), `Whirlwind` (spin AoE, Hits over Duration), `Cleave` (big arc), `GroundSlam`
(AoE at self), `Singularity` (pull then crush), `Reap` (circle AoE + heal), `Flurry` (Hits
quick strikes in front), `Impale` (thrust line), `Volley` (Hits projectiles or falling strikes at
Aim), `Beam` (channel/line, Hits ticks), `Overcharge` (self buff).

`VisualPart = {Name, Shape, Size: Vector3, Offset, Material, Role: "Primary"/"Accent"/"Glow",
Transparency}`. Colour = `Colors[Role]`; Glow parts should also use the rarity glow when
rarity ≥ Rare. Model space: origin = grip in palm, +Y along the blade/barrel, +Z = top side.
Weld each part to the hand with
`hand.CFrame * CFrame.new(0, -hand.Size.Y/2, 0) * Util.OffsetToCFrame(GripOffset) * Util.OffsetToCFrame(part.Offset)`
(hand = RightHand, or "Right Arm" on R6). `Trail = {Bottom = {x,y,z}, Top = {x,y,z}}` attachment
positions for the swing Trail; `Muzzle = {x,y,z}` projectile origin.

```lua
rift_blade = { Id = "rift_blade", Name = "Rift Blade", Slot = "Weapon", Type = "Melee", Class = "Blade",
  MinLevel = 1, Rarities = {"Common",...,"Legendary"}, BaseDamage = 12, AttackSpeed = 2.2, Range = 7,
  CritChance = 0.06, CritMultiplier = 1.6, Knockback = 10, Arc = 110, HitboxDepth = 6, Dual = false,
  Colors = {Primary = ..., Accent = ..., Glow = Color3.fromRGB(139,92,246)},
  Combo = {Light = {1.0, 1.1, 1.25, 1.6}, Heavy = {Multiplier = 2.2, ChargeTime = 0.45, MaxCharge = 1.0,
    MaxChargeBonus = 0.4, Knockback = 38, Radius = 0}},
  Special = {Id = "rift_slash", Name = "Rift Slash", Kind = "Wave", DamageMultiplier = 2.4, Range = 30,
    Radius = 4, Cooldown = 6, StaminaCost = 20, EnergyCost = 0, Description = "..."},
  Visual = {Parts = {...}, Trail = {Bottom = {0,0.7,0}, Top = {0,3.9,0}}}, GripOffset = {0,0,0,-90,0,0} }
```

Weapons (26): Blade rift_blade, neon_katana, ember_saber, void_edge · Greatsword scrap_cleaver,
titan_greatsword, eclipse_greatblade · Hammer shockmaul, magma_crusher, gravity_hammer · Scythe
thornreaper, voidreaper · Gauntlets pulse_knuckles, ember_fists, chrono_gauntlets · Spear
neon_pike, helix_lance, starfall_spear · PulseRifle pulse_carbine, storm_rifle, helix_repeater ·
RiftBow rift_longbow, whisper_bow, starshot_bow · VoidCannon scrap_launcher, void_annihilator.

### Armor (Slot = "Armor")

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description, Slot, MinLevel, Rarities | | as weapons |
| MaxHealth, Defense | number | at Common +0 (`Formulas.ArmorStats`) |
| Bonus | {[statKey]: number} | secondary stats (item bonus convention) |
| Visual | {Tint, Accent, Glow: Color3, Material, Parts: {ArmorPart}} | |

`ArmorPart = {Attach: R15 body part name, Shape, Size, Offset, Material, Role, Transparency}`;
weld to the named body part at `bodyPart.CFrame * Util.OffsetToCFrame(Offset)`, colour by Role
(Primary = Tint, Accent = Accent, Glow = Glow). R6 fallback: UpperTorso/LowerTorso → "Torso",
LeftUpperArm → "Left Arm", RightUpperArm → "Right Arm", Head → "Head".

```lua
neon_plating = { Id = "neon_plating", Name = "Neon Plating", Slot = "Armor", MinLevel = 6,
  Rarities = {"Common",...,"Epic"}, MaxHealth = 45, Defense = 8, Bonus = {MoveSpeed = 0.03},
  Visual = {Tint = ..., Accent = ..., Glow = ..., Material = Enum.Material.Metal, Parts = {...}} }
```

Armor (10): scavenger_vest, neon_plating, thornweave_mantle, arcanist_robes, phantom_shroud,
helix_hazard_suit, ashen_warplate, chrono_carapace, titanforge_bulwark, void_sovereign_aegis.

### Trinket (Slot = "Trinket")

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description, Slot, MinLevel, Rarities | | |
| Passives | {[statKey]: number} | item bonus convention |
| Proc | OnHitSpec? | e.g. ember_sigil Burn |
| Visual | {Color: Color3, Shape: string} | small charm on the belt/hip |

```lua
vampiric_chip = { Id = "vampiric_chip", Name = "Vampiric Chip", Slot = "Trinket", MinLevel = 5,
  Rarities = {"Uncommon",...,"Mythic"}, Passives = {LifeSteal = 0.04},
  Visual = {Color = Color3.fromRGB(220,38,38), Shape = "Block"} }
```

Trinkets (9): vampiric_chip, chrono_cog, flux_capacitor, predator_lens, titan_heart,
static_charm, rift_compass, ember_sigil, void_lantern.

### Materials (`Items.Materials[id]`, stored in `profile.Materials[id] = count`)

`{Id, Name, Description, Rarity, Color, Icon (glyph), ShardValue, MaxStack, UnlocksTransformation?}`

Ids: scrap, rift_crystal, bio_spore, ember_core, void_essence, chrono_fragment, cosmic_dust,
and the boss-only transformation keys titan_spark (→ cosmic_titan), chrono_core
(→ chrono_wraith), void_heart (→ void_ascendant).

```lua
rift_crystal = { Id = "rift_crystal", Name = "Rift Crystal", Description = "...", Rarity = "Uncommon",
  Color = Color3.fromRGB(139,92,246), Icon = "◆", ShardValue = 4, MaxStack = 99999 }
```

### DropTables (`Items.DropTables[id]`, also boss `Drops`)

| Field | Type | Notes |
|---|---|---|
| Rolls | number | pool rolls |
| ItemChance | number | chance per roll to give an item |
| Pool | {{Id, Weight}} | item pool |
| MinRarity, MaxRarity | string | rarity window (intersected with item's Rarities) |
| Luck | number | boosts higher rarities |
| Shards | Range | integer shards |
| Cores | {Chance, Min, Max}? | |
| Materials | {{Id, Chance, Min, Max}} | |
| Guaranteed | {{Id, Rarity?}}? | bosses: always given (rarity rolled if nil) |
| Rare | {{Id, Rarity, Chance}}? | bosses: independent chase drops |

Ids: neon_common, neon_elite, forest_common, forest_elite, wastes_common, wastes_elite,
labs_common, labs_elite, rift_common, rift_elite, void_wisp, chest_1..chest_4 (chest Tier),
meteor_shard, secret, event_reward, plus `boss_<bossId>`. Roll with `Formulas.RollDropTable`.

---

## Config/Abilities

```lua
Abilities.List = {"void_dash","energy_shield","rift_explosion","gravity_control","shadow_clone","time_freeze"}
Abilities.Defs[id]; Abilities.Get(id)
Abilities.RankValue(id, rank, key) -> any   -- Ranks[rank][key] falling back to def[key]
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description | string | |
| Icon | string | glyph for the hotbar |
| Color, SecondaryColor | Color3 | |
| Targeting | "Direction" / "Point" / "Self" | how `aim` is used |
| EnergyCost, Cooldown, Range | number | rank-1 defaults (Ranks override) |
| MaxRank | 5 | |
| UnlockLevel | number | |
| UnlockCost | {Shards, Cores, Materials = {[id]=n}} | |
| UpgradeCosts[rank] | {Level, Shards, Cores, Materials} | rank 2..5 |
| Ranks[rank] | table | per-rank values (keys below) |
| FX | {Kind, Phases: {string}, Description, StartSound, EndSound, HitSound?, Duration, Shake} | AbilityFX Phase values in order |

Rank keys per ability (Damage values are level-1 flat; scale with
`Formulas.AbilityDamage(base, level, AbilityPower)`):

- void_dash: Distance, Damage, Radius, IFrames, Cooldown, EnergyCost, AfterimageCount, Charges? (r5)
- energy_shield: ShieldFlat, ShieldPercent (of MaxHealth), Duration, Reflect, BreakDamage, Radius, Cooldown, EnergyCost, HealOnExpire? (r5)
- rift_explosion: Damage, Radius, Delay, Knockback, BurnDps, BurnDuration, Cooldown, EnergyCost, Aftershocks? (r5)
- gravity_control: Radius, PullStrength, Duration, LiftHeight, Damage, SlamDamage, Slow, Cooldown, EnergyCost, AffectsBosses? (r5)
- shadow_clone: Clones, Duration, DamagePercent, HealthPercent, TauntRadius, ExplodeDamage, Cooldown, EnergyCost
- time_freeze: Radius, Duration, DamageAmp, ShatterPercent, BossSlow, Cooldown, EnergyCost, FreezesProjectiles? (r5)

```lua
void_dash = { Id = "void_dash", Name = "Void Dash", Icon = "»", Targeting = "Direction",
  EnergyCost = 15, Cooldown = 5, Range = 24, MaxRank = 5, UnlockLevel = 1,
  UnlockCost = {Shards = 0, Cores = 0, Materials = {}},
  UpgradeCosts = {[2] = {Level = 5, Shards = 150, Cores = 0, Materials = {rift_crystal = 3}}, ...},
  Ranks = {{Distance = 24, Damage = 14, Radius = 4.5, IFrames = 0.3, Cooldown = 5, EnergyCost = 15, AfterimageCount = 3}, ...},
  FX = {Kind = "Dash", Phases = {"Start","End"}, StartSound = "AbilityDash", EndSound = "Whoosh", HitSound = "HitFlesh", Duration = 0.25, Shake = 0.15, Description = "..."} }
```

Unlock levels: void_dash 1, energy_shield 5, rift_explosion 8, gravity_control 15,
shadow_clone 22, time_freeze 30.

---

## Config/Enemies

```lua
Enemies.Defs[id]; Enemies.Get(id)
Enemies.ByZone[zoneId][tier] : {enemyId}   -- zone ids + "invasion" + "void_storm"
Enemies.ForZoneTier(zoneId, tier) -> {enemyId}  -- falls back to lower tiers
```

| Field | Type | Notes |
|---|---|---|
| Id, Name | string | |
| Zones | {string} | zone ids, "invasion" (Monster Invasion), "void_storm" (wisps) |
| Tier | 1..4 | matches EnemySpawn `Tier` |
| BaseLevel | number | stats below are at this level |
| ScalesToPlayer | boolean? | event/rift enemies: level = target player level + `Balance.Enemy.ScalesToPlayerOffset` |
| Health, Damage, Defense | number | use `Formulas.EnemyStats(def, level, players)` |
| WalkSpeed, AggroRange, LeashRange, AttackRange | number | |
| PreferredRange | number? | ranged/caster kiting distance |
| Behavior | "Melee"/"Ranged"/"Caster"/"Charger"/"Swarm" | AI archetype |
| KnockbackResist | number | 0..1 |
| Elite | boolean? | elite nameplate/drops |
| Attacks | {AttackSpec} | |
| XP | number | at BaseLevel |
| DropTable | string | `Items.GetDropTable` id |
| Visual | RigSpec | |

`AttackSpec = {Id, Name, Shape, Windup (telegraph seconds), DamageMultiplier, Cooldown, Weight,
Knockback?, Range?, Radius?, Angle?, Speed?, Count?, Spread?, Homing?, AtTarget?, Stun?, Root?,
Dot = {DamagePercent, Duration}?, Lifesteal?, SelfDestruct?, Summon = {EnemyId, Count}?}`.
Shape ∈ `Melee` (arc Angle, Range), `Cone` (Angle, Range), `Circle` (Radius around self, or at
target when AtTarget), `Projectile` (Speed, Count, Spread, Radius), `Charge` (dash Range, hit
Radius), `Blink` (teleport near target then Circle Radius), `Summon`. Fire `EnemyFX` Telegraph
with Shape/Radius/Duration = Windup before resolving.

`RigSpec = {Body = "Biped"/"Quadruped"/"Floating", Scale, HipHeight (unscaled), Parts = {RigPart},
Eyes = {Color, Size, Positions = {{x,y,z}}}, Light = {Color, Range, Brightness}, Particles = {Color, Rate}?}`.
`RigPart = {Name, Group, Shape, Size, Offset, Color, Material, Transparency}`. Offsets are
relative to the invisible HRP (2×2×1) before Scale (scale multiplies sizes and offset
positions). Parts sharing a Group are welded together; the first part of each Group (except
"Root") gets a Motor6D from the HRP named after the Group (Torso, Head, LeftArm, RightArm,
LeftLeg, RightLeg, Tail, Wings, Core) for code animation. Humanoid.HipHeight = HipHeight × Scale.

```lua
scrap_drone = { Id = "scrap_drone", Name = "Scrap Drone", Zones = {"neon_city"}, Tier = 1, BaseLevel = 1,
  Health = 50, Damage = 6, Defense = 0, WalkSpeed = 14, AggroRange = 55, LeashRange = 120, AttackRange = 32,
  PreferredRange = 22, Behavior = "Ranged", KnockbackResist = 0,
  Attacks = {{Id = "zap", Name = "Zap Bolt", Shape = "Projectile", Windup = 0.6, DamageMultiplier = 1.0,
    Range = 40, Radius = 1, Speed = 70, Count = 1, Spread = 0, Cooldown = 1.8, Weight = 3, Knockback = 5}, ...},
  XP = 14, DropTable = "neon_common", Visual = {Body = "Floating", Scale = 0.8, HipHeight = 5, Parts = {...}, ...} }
```

Enemies (17): neon_city scrap_drone T1, neon_stalker T1, rogue_sentry T2, chrome_brute T3 ·
whisperwood spore_crawler T1, thorn_wolf T2, blight_shaman T3, hollow_treant T4 · ashen_wastes
ash_raider T1, magma_hound T2, ember_wraith T3, dune_behemoth T4 · helix_labs lab_mutant T1,
security_mech T2, gene_horror T3 · invasion/rift_crater rift_spawn T1, rift_ravager T2,
rift_warden T3 · void_storm void_wisp T1.

---

## Config/Bosses

```lua
Bosses.List = {"hollow_matriarch","rift_colossus","prototype_omega","void_sovereign"}
Bosses.Defs[id]; Bosses.Get(id)
Bosses.PhaseFor(id, healthFraction) -> phaseIndex
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Title | string | |
| Level | number | |
| Zone, Arena | string | Arena = key in `Zones.Arenas` and the BossArena marker BossId |
| ServerWide | boolean | void_sovereign only: announced to all, timer spawn |
| SpawnInterval | Range? | server-wide boss spawn timer (s) |
| AnnounceWarning | number? | seconds of warning before a server-wide spawn |
| MaxHealth | number | solo; use `Formulas.BossStats(def, players)` |
| HealthPerExtraPlayer | number | +fraction per extra contributor |
| Damage, Defense, WalkSpeed | number | |
| AggroRadius, LeashRadius | number | |
| RespawnTime | number | seconds after death |
| KnockbackImmune | boolean | |
| Music, RoarSound | string | Sounds names |
| Attacks[attackId] | BossAttack | |
| Phases | {Phase} | |
| Enrage | {Time, DamageMultiplier, SpeedMultiplier, AttackIntervalMultiplier, Text} | Time = seconds since fight start |
| Minions | {enemyId} | |
| Rewards | {XP, Shards, Cores} | given to every contributor |
| Drops | DropTable (+ Guaranteed, Rare) | also `Items.GetDropTable("boss_"..id)` |
| Visual | RigSpec | (Enemies format) |

`BossAttack = AttackSpec fields + Shape ∈ {Cone, Circle, Projectile, Barrage, Ring, Beam, Blink,
Leap, Summon}` with: Barrage `{Count, Interval, Radius, AtTarget}` (sequential circles), Ring
`{Radius (max), Width, Count, Interval, Speed}` (expanding shockwaves), Beam `{Range, Width,
Duration, SweepAngle, TickRate, Count?}`, Leap `{Range, Radius}`, Circle extras `Pull?, Lift?,
Slow?, SlowDuration?`, Summon `{Summon = {{EnemyId, Count}}}`. Every attack has `Name, Windup,
DamageMultiplier, Description`.

`Phase = {Threshold (health fraction, phase active while hp/max <= Threshold), Name,
Attacks = {{Id, Weight}}, AttackInterval = Range, SpeedMultiplier, DamageMultiplier,
OnEnter = {Text, Summon = {{EnemyId, Count}}, Roar}?}`.

```lua
hollow_matriarch = { Id = "hollow_matriarch", Name = "The Hollow Matriarch", Title = "Mother of the Blighted Wood",
  Level = 20, Zone = "whisperwood", Arena = "hollow_matriarch", ServerWide = false, MaxHealth = 14000,
  HealthPerExtraPlayer = 0.6, Damage = 55, Defense = 15, WalkSpeed = 14, AggroRadius = 70, LeashRadius = 110,
  RespawnTime = 300, KnockbackImmune = true, Music = "BossRoar", RoarSound = "BossRoar",
  Attacks = {vine_lash = {Name = "Vine Lash", Shape = "Cone", Windup = 0.9, DamageMultiplier = 1.0, Range = 22, Angle = 100, Knockback = 40, Description = "..."}, ...},
  Phases = {{Threshold = 1.0, Name = "Awakened", Attacks = {{Id = "vine_lash", Weight = 4}, ...}, AttackInterval = {Min = 2.2, Max = 3.2}, SpeedMultiplier = 1, DamageMultiplier = 1}, ...},
  Enrage = {Time = 300, DamageMultiplier = 1.8, SpeedMultiplier = 1.3, AttackIntervalMultiplier = 0.6, Text = "..."},
  Minions = {"spore_crawler","thorn_wolf"}, Rewards = {XP = 2500, Shards = 600, Cores = 3}, Drops = {...}, Visual = {...} }
```

Transformation keys drop from bosses as Materials: rift_colossus → titan_spark (5%),
prototype_omega → chrono_core (5%), void_sovereign → void_heart (4%).

---

## Config/Events

```lua
Events.Schedule = {FirstDelay = 180, Interval = {Min = 360, Max = 540}, WarnTime = 20, NoRepeat = true, MinPlayers = 1}
Events.List = {"gravity_collapse","monster_invasion","frozen_dimension","reality_corruption","meteor_shower","void_storm"}
Events.Defs[id]; Events.Get(id)
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description, Icon | string | |
| Color | Color3 | banner colour |
| Duration | Range | seconds |
| Weight | number | random pick weight |
| WarnText, StartText, EndText | string | Notify texts |
| Params | table | server gameplay numbers (per event, below) |
| Rewards | {XP, XPPerLevel, Shards, ShardsPerLevel, Cores, DropTable} | `Formulas.EventReward(def, level)` |
| Lighting | LightingPreset | client tween targets |
| Visual | {Particles, ParticleColor, CameraSway, ScreenEffect, ...} | client hints |
| Sounds | {Warn, Start, End, Loop, ...} | Sounds names |

`LightingPreset = {TransitionTime, Ambient, OutdoorAmbient, FogColor, FogEnd, Brightness,
ColorCorrection = {TintColor, Saturation, Contrast, Brightness}, Atmosphere = {Density, Color,
Decay, Haze, Glare, Offset}, SkyTint: Color3, Bloom = {Intensity, Size, Threshold}}`.

Params per event:
- gravity_collapse: Gravity, NormalGravity, PulseInterval (Range), PulseWarn, PulseUpVelocity, PulseRandomHorizontal, PulseAffectsEnemies, FallDamage (false), JumpPowerMultiplier
- monster_invasion: XPMultiplier, WaveInterval, WaveSize (Range per player), MaxPerPlayer, MaxEnemies, SpawnRadius (Range), PortalTime, EnemyPool {{Id, Weight}}, LevelOffset (Range), BonusShardsPerKill, ExcludeSafeZones, DespawnOnEnd
- frozen_dimension: WalkSpeedMultiplier, Friction, FrictionWeight, Elasticity, Density, StillTime, MoveThreshold, CheckInterval, FrostDamagePercent, FrostSlowStacks, WarmthSources {Count, Radius, SpawnNearPlayers, MinSpacing}, HavenIsWarm, EnemySpeedMultiplier
- reality_corruption: ZoneCount, ZoneRadius, ZoneLifetime, ZoneTelegraph, ZonePlacementRadius (Range), DrainPercent, EnemyDamageMultiplier, GlitchInterval (Range), GlitchChance, GlitchDistance (Range), CorruptedLootBonus
- meteor_shower: Interval (Range), TargetRadius, DirectHitChance, ImpactRadius, TelegraphTime, FallHeight, DamagePercent, EnemyDamagePercent, Knockback, ShelterProtects, HavenProtected, MaxActive, LootChance, LootDropTable, LootLifetime
- void_storm: DamagePercent, TickInterval, VoidResistApplies, SafeTags {"Shelter"}, HavenSafe, LightningInterval (Range), LightningTelegraph, LightningRadius, LightningDamagePercent, WispInterval, WispsPerPlayer (Range), MaxWisps, WispSpawnRadius (Range), WispEnemyId, DespawnWispsOnEnd

"Percent" damage = fraction of the victim's MaxHealth (per tick for DoTs).

```lua
void_storm = { Id = "void_storm", Name = "Void Storm", Icon = "⚡", Color = Color3.fromRGB(124,58,237),
  Duration = {Min = 90, Max = 120}, Weight = 8, WarnText = "...", StartText = "...", EndText = "...",
  Params = {DamagePercent = 0.025, TickInterval = 1, SafeTags = {"Shelter"}, HavenSafe = true, ...},
  Rewards = {XP = 500, XPPerLevel = 38, Shards = 180, ShardsPerLevel = 8, Cores = 1, DropTable = "event_reward"},
  Lighting = {TransitionTime = 5, FogEnd = 160, ...}, Visual = {...}, Sounds = {Warn = "EventWarn", Start = "Thunder", ...} }
```

---

## Config/Quests

```lua
Quests.First = "q_first_steps"
Quests.Kinds = {"Kill","BossKill","EventSurvive","Collect","OpenChest","Discover","UseAbility","Level","PvPKill"}
Quests.MaxActive = 6               -- side + repeatable at once (main not counted)
Quests.MainChain / Quests.Side / Quests.Repeatable : {string}
Quests.Defs[id]; Quests.Get(id)
Quests.Matches(def, kind, key) -> boolean
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description | string | |
| Hint | string | "" if none |
| Category | "Main"/"Side"/"Repeatable" | |
| Order | number | index in MainChain (0 otherwise) |
| Kind, Key, Amount | string, string, number | objective; Key "*" = any |
| Zone | string? | waypoint zone |
| MinLevel | number | default 1 |
| Repeatable | boolean | |
| Cooldown | number | seconds before a repeatable can be accepted again |
| Rewards | {XP, Shards, Cores, Items = {{Id, Rarity}}, Materials = {[id]=n}, Ability: string?} | Ability = unlock at rank 1 |
| Next | string? | main chain successor (auto-accepted on claim) |

Track keys: Kill = enemy id, BossKill = boss id, EventSurvive = event id, Collect = material id
(amount = quantity gained), OpenChest = `"chest_<tier>"` or "*", UseAbility = ability id,
Discover = zone id for zones and `"secret:<SecretId>"` for secret areas, PvPKill = "*",
Level = "*" (progress = current level, set not added). `Quests.Matches` handles "*" (Discover
"*" counts zones only) and Key "secret" (any secret).

```lua
q_brute_force = { Id = "q_brute_force", Name = "Brute Force", Description = "...", Hint = "...", Category = "Main",
  Order = 5, Kind = "Kill", Key = "chrome_brute", Amount = 1, MinLevel = 8, Zone = "neon_city", Repeatable = false,
  Cooldown = 0, Rewards = {XP = 1300, Shards = 450, Cores = 1, Ability = "energy_shield", Items = {}, Materials = {}},
  Next = "q_into_the_woods" }
```

18 main quests (Neon Ruins → Whisperwood → Matriarch → Wastes → Colossus → Helix Labs →
Omega → Crater → Sovereign → level 50), 7 side, 17 repeatable.

---

## Config/SkillTree

```lua
SkillTree.BranchList = {"Vanguard","Phantom","Arcanist"}
SkillTree.Branches[id] = {Id, Name, Description, Color, Icon, Order}
SkillTree.Nodes[id]; SkillTree.NodeList; SkillTree.Get(id)
SkillTree.Mechanics[mechanicId] = {Description, ...numbers}
SkillTree.CanUnlock(nodeId, ownedSkills, level, skillPoints) -> (ok, reason?)
SkillTree.HasMechanic(ownedSkills, mechanicId) -> boolean
SkillTree.TotalCost() -> 69
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description, Branch | string | |
| Position | {X: -1..1, Y: 0..5} | grid within the branch column (Y = row from top) |
| Requires | {nodeId} | all required, or any one if RequiresAny |
| RequiresAny | boolean | |
| Cost | number | skill points |
| MinLevel | number | |
| Effects | modifier map | |
| Keystone | boolean | |
| Mechanic | string? | keystones: Juggernaut, Earthshaker, ShadowStep, Deadeye, Overload, EchoCast |

```lua
v_bulwark = { Id = "v_bulwark", Branch = "Vanguard", Name = "Bulwark", Description = "...",
  Position = {X = 1, Y = 2}, Requires = {"v_thick_hide"}, RequiresAny = false, Cost = 2, MinLevel = 8,
  Keystone = false, Effects = {BlockReduction = {Add = 0.1}, PerfectBlockWindow = {Add = 0.08}} }
```

Mechanic numbers (gameplay contract for G): Juggernaut {HealthThreshold 0.35, DamageTaken 0.75,
MeleeDamage 1.2}; Earthshaker {Radius 9, DamagePercent 0.45} on full-charge heavy; ShadowStep
{Window 3, BonusCritMultiplier 0.5} after a perfect dodge; Deadeye {ExtraPierce 1, Damage 1.3}
on ranged crits; Overload {EnergyCost 1.2, Damage 1.35, FreeEvery 4}; EchoCast {Chance 0.2,
Delay 0.6, Power 0.5}.

---

## Config/Shop

```lua
Shop.Categories = {"Featured","Crates","Gear","Materials","Abilities","Exchange"}
Shop.List : {offerId}; Shop.Offers[id]; Shop.Get(id)
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description, Category, Icon | string | Featured offers also show under "Featured" |
| Color | Color3 | |
| MinLevel | number | |
| Featured | boolean | |
| Price | {Shards, Cores, Materials = {[id]=n}} | all keys always present |
| Gives | {Items?, Crate?, Materials?, Cores?, Shards?, Ability?} | |
| Limit | {Amount, Period?}? | per-profile purchases; Period seconds (nil = lifetime) |

`Crate = {Pool = {{Id, Weight}}, RarityWeights = {[rarity] = weight}}`: pick an item by Weight,
roll rarity by RarityWeights (`Util.WeightedKey`), then `Rarities.Clamp(rarity, def.Rarities[1],
def.Rarities[#def.Rarities])`. `Ability` = unlock token (rank 1, still requires UnlockLevel).

```lua
rift_crate = { Id = "rift_crate", Name = "Rift Crate", Category = "Crates", Icon = "◈", Color = ..., MinLevel = 12,
  Price = {Shards = 1800, Cores = 1, Materials = {}},
  Gives = {Crate = {Pool = {{Id = "neon_katana", Weight = 10}, ...}, RarityWeights = {Uncommon = 52, Rare = 34, Epic = 11, Legendary = 3}}},
  Featured = true }
```

Limit storage is not in the §5 schema; ShopService should store counts in a profile field it
owns (suggested `profile.ShopPurchases = {[offerId] = {Count, PeriodStart}}`, reconciled on load).

---

## Config/Transformations

```lua
Transformations.List = {"rift_berserker","chrono_wraith","cosmic_titan","void_ascendant"}
Transformations.Defs[id]; Transformations.Get(id)
Transformations.MeetsUnlock(def, profile) -> boolean
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Description, Icon, Rarity | string | |
| Color, SecondaryColor | Color3 | |
| Unlock | {Material?, Rebirths?, MinLevel, Text} | any of Material owned / Rebirths reached, plus MinLevel |
| Duration, Cooldown | number | seconds; cooldown starts at end |
| ActivationCost | {Energy, Cores} | |
| Modifiers | modifier map | applied while active (`ComputeCombatStats` input.Transformation) |
| Mechanics | table | StunImmune, DodgeEcho/EchoDamagePercent, HealOnActivate, StompRadius/StompDamagePercent, Hover/HoverHeight, VoidPulseInterval/Radius/DamagePercent |
| Visual | {SizeScale, BodyColor, Material, MaterialParts, Highlight = {FillColor, OutlineColor, FillTransparency, OutlineTransparency}, Particles = {Color, Rate, Size, Speed, LightEmission, Lifetime}, Aura = {Color, Range, Brightness}, Trail = {Color, Lifetime}, Wings, WingColor?, Halo} | |
| Sounds | {Activate, End} | |

```lua
cosmic_titan = { Id = "cosmic_titan", Name = "Cosmic Titan", Rarity = "Mythic",
  Unlock = {Material = "titan_spark", Rebirths = 6, MinLevel = 35, Text = "..."},
  Duration = 25, Cooldown = 210, ActivationCost = {Energy = 100, Cores = 1},
  Modifiers = {MaxHealth = {Mul = 0.8}, Damage = {Mul = 0.45}, KnockbackResist = {Add = 1}, ...},
  Mechanics = {StunImmune = true, HealOnActivate = 0.5, StompRadius = 10, StompDamagePercent = 0.3},
  Visual = {SizeScale = 1.8, ...}, Sounds = {Activate = "Transform", End = "TransformEnd"} }
```

---

## Config/Progression

```lua
Progression.LevelCap = 100
Progression.XPCurve = {Base = 60, Exponent = 1.5, Linear = 40, Flat = 60}   -- Formulas.XPToNext
Progression.StatPointsPerLevel = 3; Progression.SkillPointsPerLevel = 1; Progression.BonusSkillPointEvery = 10
Progression.MaxStatPerAttribute = 150
Progression.StatList = {"Power","Vitality","Agility","Focus"}
Progression.Stats[stat] = {Name, Description, Icon, Color, PerPoint = modifier map}
Progression.LevelRewards[level] = {Shards?, Cores?, Text?}
Progression.Rebirth = {MinLevel = 50, LevelPerRebirth = 5, ShardCost = 10000, ShardCostGrowth = 0.5,
  MaxRebirths = 25, Resets = {...}, Keeps = {...}, Rewards = {Cores, CoresPerRebirth, SkillPoints, Shards},
  BonusPerRebirth = modifier map (× rebirth count), Milestones[n] = {Text, Transformation?, BonusStatPoints?, Items?},
  Titles = {{Min, Title}}}
Progression.ProfileVersion = 1
Progression.DefaultProfile          -- ARCHITECTURE §5 verbatim; never mutate
Progression.NewPlayer = {Items = {{Id = "rift_blade", Rarity = "Common", Equip = true}}, Abilities = {void_dash = 1},
  Hotbar = {"void_dash","","",""}, Quest = "q_first_steps", TrackQuest = true, Shards = 50, Materials = {scrap = 5}}
Progression.NewProfile() -> deep copy of DefaultProfile
Progression.RebirthLevel(rebirths) -> level needed (50, 55, ... capped 100)
Progression.RebirthShardCost(rebirths) -> shards
Progression.RebirthTitle(rebirths) -> string ("" if none)
Progression.TotalStatPoints(level, rebirths) -> number    -- for respec/validation
Progression.SkillPointsForLevel(level) -> number          -- granted on reaching `level`
```

Per point: Power {Damage Mul 0.02, CritMultiplier Add 0.005}; Vitality {MaxHealth Add 15,
Defense Add 0.5, HealthRegen Add 0.15}; Agility {CritChance Add 0.004, MoveSpeed Mul 0.004,
AttackSpeed Mul 0.003, MaxStamina Add 2}; Focus {AbilityPower Add 0.012, MaxEnergy Add 2,
EnergyRegen Add 0.05, CooldownReduction Add 0.002}.

Rebirth: resets Level→1, XP→0, Stats→0, StatPoints→0 (+milestone BonusStatPoints); keeps
everything else; grants Cores = 10 + 5·n, SkillPoints 3; permanent BonusPerRebirth per rebirth:
Damage Mul 0.08, MaxHealth Mul 0.06, AbilityPower Add 0.04, XPBonus Add 0.1, ShardBonus Add 0.08,
LootLuck Add 0.03.

XP to next level: L1 160, L10 2.4K, L20 6.2K, L30 11.1K, L40 16.8K, L49 22.6K; total to 50 ≈ 466K.

---

## Config/Zones

```lua
Zones.List = {"haven","neon_city","whisperwood","ashen_wastes","helix_labs","rift_crater","fracture_ring"}
Zones.WorldBounds = 1300
Zones.Defs[id]; Zones.Get(id)
Zones.Arenas[bossId] = {BossId, Zone, Center: Vector3, Radius}
Zones.Haven = {Center, Radius = 90, Spawn: Vector3}
Zones.FromPosition(pos) -> zoneId or "wilds"    -- geometric fallback (prefer ZoneVolume markers)
Zones.LevelForTier(zoneId, tier) -> {Min, Max}
```

| Field | Type | Notes |
|---|---|---|
| Id, Name, Subtitle, Description | string | |
| Center | Vector3 | |
| Shape | "Circle" / "Box" | |
| Radius | number | circle radius (approx half-size for boxes) |
| Size | Vector3 | box size / circle height band |
| FloorY, Entrance | number?, Vector3? | helix_labs only |
| Color | Color3 | discovery banner / map colour |
| Safe, PvP | boolean | haven Safe; fracture_ring PvP |
| EnemyLevel, RecommendedLevel | Range? | |
| TierLevels[tier] | Range | spawn level range per EnemySpawn Tier |
| Ambient | {Sound, Volume} | looped Sounds name |
| Lighting | {Ambient, OutdoorAmbient, FogColor, FogEnd, Tint, Saturation, Contrast} | zone lighting hint |
| MusicMood | string | "Calm"/"Tense"/"Eerie"/"Danger"/"Boss" |
| Discoverable | boolean | grants Discover rewards / quest progress |
| Underground | boolean? | helix_labs |

```lua
whisperwood = { Id = "whisperwood", Name = "Whisperwood", Center = Vector3.new(-700,0,150), Shape = "Circle",
  Radius = 420, Size = Vector3.new(840,300,840), Color = ..., Safe = false, PvP = false,
  EnemyLevel = {Min = 5, Max = 20}, RecommendedLevel = {Min = 6, Max = 20},
  TierLevels = {[1] = {Min = 5, Max = 10}, [2] = {Min = 9, Max = 14}, [3] = {Min = 13, Max = 18}, [4] = {Min = 17, Max = 20}},
  Ambient = {Sound = "Wind", Volume = 0.1}, Lighting = {...}, MusicMood = "Eerie", Discoverable = true }
```

---

## Config/Sounds

```lua
Sounds.Defs[name] = {Id: string, Volume: number, PlaybackSpeed: number, Looped: boolean,
  RollOffMaxDistance: number, Group: "Combat"/"UI"/"World"/"Ambient"}
Sounds.Get(name) -> SoundDef?
```

Every Id is a built-in `rbxasset://sounds/...` file. Names: Swing, SwingAlt, HeavySwing,
SpecialSwing, Unsheath, HitFlesh, HitHeavy, HitMetal, Crit, Block, PerfectBlock, GuardBreak,
Dodge, Whoosh, Hurt, Death, Stun, Burn, Poison, Heal, PulseShot, BowShot, BowDraw, CannonShot,
ChargeShot, ProjectileHit, AbilityDash, ShieldUp, Charge, Explosion, GravityPulse, Slam,
CloneSpawn, Freeze, Shatter, Glitch, Transform, TransformEnd, Telegraph, EnemyAttack,
EnemySpawn, EnemyDeath, RobotDeath, BossRoar, BossPhase, BossDefeated, EventWarn, EventStart,
EventEnd, Meteor, MeteorImpact, Thunder, GravityShift, Portal, FrostTick, Corruption, Jump,
Land, Fall, Splash, ChestOpen, ResourceHit, ResourceBreak, PropBreak, Discover, SecretFound,
Wind, StormWind, RiftHum, LabHum, FireCrackle (looped), LevelUp, Loot, RareLoot, LegendaryLoot,
Coin, Equip, Salvage, Upgrade, UpgradeFail, Purchase, QuestAccept, QuestComplete, SkillUnlock,
Rebirth, UIClick, UIHover, UIOpen, UIClose, Notify, Error, TradeRequest, PartyInvite, Countdown.

```lua
Crit = { Id = "rbxasset://sounds/hit.wav", Volume = 0.85, PlaybackSpeed = 1.45, Group = "Combat", Looped = false, RollOffMaxDistance = 140 }
```

Multiply Volume by `Settings.Sfx` (or `Settings.Music` for Group "Ambient").

---

## Config/Theme

```lua
Theme.Colors : {[name]: Color3}   -- Background #0B0B14, BackgroundAlt #12121F, Panel, PanelLight, PanelHover,
  -- PanelPressed, Overlay, Stroke, StrokeGlow, Divider, Accent #8B5CF6, AccentDark, AccentLight, Blue #3B82F6,
  -- Cyan #22D3EE, Pink, Text, TextDim, TextMuted, TextDark, Success, Warning, Danger, Info, Health, HealthBack,
  -- HealthLow, Shield, Stamina, StaminaBack, Energy, EnergyBack, XP, XPBack, BossHealth, BossHealthBack,
  -- Shards, Cores, Locked, Cooldown, PvP, Party
Theme.NotifyKinds[kind] = {Color, Icon}         -- Notify.Kind values
Theme.DamageKinds[kind] = {Color, Stroke, Size} -- DamageNumber.Kind values + "Crit"
Theme.Fonts = {Title, Heading, Body, Light, Mono, Number}        -- Enum.Font (Gotham family)
Theme.FontFaces = {Title, Heading, Body, Light}                  -- Font (Builder Sans)
Theme.TextSize = {Tiny 12, Small 14, Body 16, Large 20, Heading 24, Title 32, Huge 48}
Theme.Corner = {Small = UDim(0,6), Medium = UDim(0,8), Large = UDim(0,12), Pill = UDim(1,0)}
Theme.Stroke = {Thin 1, Normal 1.5, Thick 2, Glow 2.5, Transparency 0.35, GlowTransparency 0.15}
Theme.Padding = {Small, Medium, Large, Huge}   -- UDim offsets 4/8/12/20
Theme.Transparency = {Panel 0.08, PanelSoft 0.25, Overlay 0.45, Disabled 0.55}
Theme.Sizes = {MinTouchTarget 44, HotbarSlot 64, HotbarSlotMobile 72, IconSmall 24, Icon 32, IconLarge 48,
  InventoryCell 72, MaxPanelWidth 920, MaxPanelHeight 640, MobileButton 78, MobileButtonSmall 58}
Theme.Layers = {World 1, HUD 5, Hotbar 6, Panels 10, Modal 20, Notify 30, Tooltip 40, Loading 100}  -- DisplayOrder
Theme.Tweens = {Instant, Fast, Normal, Slow, Pop, Bounce, PanelOpen, PanelClose, Bar, BarTrail, Pulse, Glow, Spin, DamageFloat, Notify} -- TweenInfo
Theme.NotifyDuration[kind] = seconds
Theme.Rarity[rarity] = {Color, Glow, Order}
Theme.RarityColor(rarity) -> Color3; Theme.RarityGlow(rarity) -> Color3
```

---

## Config/Balance

All tuning constants; numbers documented inline in the file. Sections and keys:

- `Player`: BaseMaxHealth, HealthPerLevel, BaseDefense, BaseMaxStamina, BaseStaminaRegen, BaseMaxEnergy, BaseEnergyRegen, BaseHealthRegen, OutOfCombatRegenMultiplier, OutOfCombatDelay, BaseWalkSpeed, SprintSpeedMultiplier, SprintStaminaPerSecond, MaxWalkSpeed, BaseCritChance, BaseCritMultiplier, UnarmedDamage, UnarmedAttackSpeed, UnarmedRange, LevelDamagePerLevel, AbilityDamagePerLevel
- `Caps[statKey]`: CritChance, CritMultiplier, CooldownReduction, LifeSteal, DamageReduction, DotResist, KnockbackResist, BlockReduction, DodgeCostReduction, MoveSpeed, AttackSpeed, VoidResist, Thorns
- `Stamina`: RegenDelay, LightAttackCost, HeavyAttackCost, RangedShotCost, SpecialDefaultCost, ExhaustedThreshold, ExhaustedRecover
- `Energy`: RegenDelay, KillRefund, HitRefund
- `Dodge`: StaminaCost 22, IFrames 0.32, Distance 16, Duration 0.28, Cooldown 0.55, PerfectDodgeWindow, PerfectDodgeEnergy
- `Block`: DamageReduction 0.65, FrontalAngle, StaminaPerDamage, MinStamina, GuardBreakStun, PerfectWindow 0.22, PerfectReduction, PerfectStun, PerfectStaminaRefund, PerfectEnergy, MoveSpeedMultiplier, RaiseCooldown, MaxHold
- `Combo`: ResetTime 1.1, BufferTime, FinisherKnockbackMultiplier, HitStop, MaxTargetsPerSwing, RangeTolerance, AngleTolerance
- `Heavy`: MinCharge, MaxHoldTime, MoveSpeedMultiplier
- `Crit`: BaseChance, BaseMultiplier, BackstabBonusChance
- `Knockback`: BaseForce, UpwardFactor, PlayerResistance, BossImmune, MaxVelocity
- `Stun`: MaxDuration, DiminishWindow · `StatusEffects`: Burn/Poison/Rend {TickInterval, MaxStacks}, Slow {MaxSlow}, Root {MaxDuration}, Weaken {MaxStacks}
- `Ranged`: MaxSimulatedProjectiles, MaxAimDeviation, MuzzleTolerance, ProjectileStep, HeadshotMultiplier
- `PvP`: DamageScale 0.4, AbilityDamageScale, CritMultiplierScale, LifeStealScale, StunScale, SpawnProtection 10, ToggleCooldown, ToggleOffCombatLock, KillShards, KillShardsPerLevel, KillXP, KillStreakBonus, SameVictimCooldown
- `Respawn`: Time 5, DeathShardLossPercent, InvulnerableAfterRespawn · `FallDamage`: Enabled, MinVelocity, DamagePerVelocity, MaxPercent
- `Enemy`: HealthGrowth 1.09, DamageGrowth 1.07, DefenseGrowth, XPGrowth 1.08, ExtraPlayerHealth, ExtraPlayerRadius, LevelVariance, ScalesToPlayerOffset, AIUpdateRate, FarUpdateRate, DespawnDistance, RespawnTime, MaxPerSpawnPoint, MaxEnemies, EliteHealthMultiplier, TelegraphMinimum, CorpseTime, DamageCreditWindow, MinContributionPercent, OverLevelXPPenalty, UnderLevelXPBonus
- `Boss`: ContributionMinPercent, ArenaLeaveReset, HealthBarRadius, ServerWideAnnounce, TelegraphColor
- `Loot`: PickupRadius, AutoPickup, FullInventoryShardConversion, LuckPerPoint, ChestRespawn[tier], ChestPromptDistance, ChestOpenTime, ResourceRespawn, ResourceHits, ResourceYield, ShardBonusPerPartyMember, PartyShareRadius
- `Inventory`: Size 60, MaxUpgrade 12, UpgradeDamagePerLevel, UpgradeArmorPerLevel, UpgradePassivePerLevel, UpgradeBaseShards, UpgradeShardGrowth, UpgradeLevelFactor, UpgradeMaterial {{MaxUpgrade, Id, Base, PerLevel}}, SalvageUpgradeRefund
- `Economy`: MaxShards, MaxCores, MaxMaterialStack, TradeTax, TradeMinLevel, TradeMaxItems, TradeRange, TradeConfirmDelay, TradeRequestTimeout
- `Party`: MaxSize 4, InviteTimeout, XPShare · `Discovery`: ZoneXP, ZoneXPPerLevel, ZoneShards, SecretXP, SecretShards, SecretCores · `Autosave`: Interval 120, PlayTimeTick
- `Settings[key] = {Type, Min?, Max?, Options?}` whitelist for SettingsAction (Music, Sfx, Shake, DamageNumbers, Graphics, AutoSprint)
- `RateLimits[remoteName]` calls/second (Default 5): CombatAction 14, UseAbility 6, InventoryAction 8, SkillAction 6, QuestAction 4, ShopAction 3, PartyAction 3, TradeAction 8, SettingsAction 3, RebirthAction 0.5, TransformAction 1, PvPToggle 1, GetSnapshot 1, GetLeaderboard 1
- `Validation`: MaxVectorMagnitude, MaxStringLength, MaxUidLength, MaxTableKeys, MaxAimDistance
- `Feel`: HitShake, CritShake, HeavyShake, BossShake, ShakeFalloff, DamageNumberLifetime, MaxDamageNumbers, LockOnRange, FOV, SprintFOV

---

## Net

```lua
Net.Events : {string}; Net.Functions = {"GetSnapshot","GetLeaderboard"}
Net.Actions[remote] : {string}     -- CombatAction, InventoryAction, SkillAction, QuestAction, ShopAction,
                                    -- PartyAction, TradeAction, GetLeaderboard
Net.Kinds = {DamageNumber, EnemyFX, DimensionEvent, Notify, Interact, TradeStage}
Net.StateKeys : {string}           -- §5 StateSync keys
Net.Setup()                        -- server, idempotent; creates Riftbound.Remotes
Net.Event(name) -> RemoteEvent     -- client WaitForChild; server create-on-demand (name must be known)
Net.Func(name) -> RemoteFunction
Net.OnServer(name, handler(player, ...), validators?, ratePerSecond?) -> RBXScriptConnection
Net.OnServerInvoke(name, handler(player, ...) -> ..., validators?, ratePerSecond?)
Net.RateLimit(player, key, perSecond) -> boolean
Net.FireClient(player, name, ...); Net.FireAll(name, ...); Net.FireList(players, name, ...)
Net.FireAllExcept(player?, name, ...); Net.FireNear(position, radius, name, payload)
Net.PlayersNear(position, radius) -> {Player}
Net.IsAlive(player) -> (alive, character?, humanoid?, rootPart?)
Net.isFiniteNumber(v, min?, max?); Net.isVector3(v, maxMagnitude?); Net.isString(v, maxLength?)
Net.isOneOf(v, list); Net.isBoolean(v); Net.isPlayer(v)
Net.V.Number(min?, max?), Net.V.Integer(min?, max?), Net.V.Vector3(maxMag?), Net.V.String(maxLen?),
Net.V.OneOf(list), Net.V.Boolean(), Net.V.Player(), Net.V.Table(maxKeys?), Net.V.Any(), Net.V.Optional(v)
```

`validators` is either an array (index = argument position; extra arguments beyond the array
length reject the call) or one `function(player, ...) -> boolean`. Rejected / rate-limited
calls are dropped silently (functions return nil). Example:

```lua
Net.OnServer("UseAbility", function(player, abilityId, aim) ... end,
  { Net.V.String(32), Net.V.Optional(Net.V.Vector3()) })
Net.OnServer("CombatAction", handler, { Net.V.OneOf(Net.Actions.CombatAction), Net.V.Optional(Net.V.Table(4)) })
```

---

## Util

```lua
Util.DeepCopy(v); Util.ShallowCopy(v); Util.Reconcile(target, defaults) -> target; Util.Merge(a?, b?)
Util.Count(t?); Util.Keys(t); Util.Contains(list, v); Util.Shuffle(list, rng?)
Util.WeightedPick(list, weightKey? = "Weight", rng?) -> (entry?, index?)
Util.WeightedKey(map, rng?) -> key?          -- {[key] = weight}
Util.RandomRange(range, rng?); Util.RandomInt(min, max, rng?); Util.Chance(p, rng?)
Util.RandomPointInCircle(center, minR, maxR, rng?) -> Vector3
Util.Round(n, decimals?); Util.Lerp; Util.InverseLerp; Util.Clamp01; Util.ApproxEqual; Util.IsFinite
Util.FlatDistance(a, b); Util.FlatDirection(a, b)
Util.FormatNumber(n)   -- 950 "950", 1234 "1.2K", 15300 "15.3K", 3400000 "3.4M"
Util.FormatComma(n)    -- "1,234,567"
Util.FormatTime(s)     -- "1:05", "1:02:05"
Util.FormatDuration(s) -- "45s", "2m 5s", "1h 2m", "1d 1h"
Util.FormatCooldown(s) -- "4.3", "12"
Util.FormatPercent(fraction, decimals? = 1) -- "15.3%"
Util.FormatSigned(n, decimals?) -- "+5"
Util.Plural(n, word, plural?)
Util.OffsetToCFrame(offset); Util.ScaledOffsetToCFrame(offset, scale); Util.CFrameToOffset(cf)
Util.PartTypeFor(shape) -> Enum.PartType; Util.NewShapePart(shape) -> BasePart (unparented)
Util.LerpColor(a, b, t); Util.Darken(c, amount); Util.Lighten(c, amount)
Util.NewUid() -> 16 hex chars
```

---

## Formulas

```lua
Formulas.XPToNext(level) -> number (math.huge at cap); Formulas.TotalXPToReach(level)
Formulas.KillXP(baseXP, enemyLevel, playerLevel)
Formulas.LevelDamageFactor(level)                       -- 1 + 0.03 (level-1)
Formulas.MaxUpgrade(rarity)
Formulas.WeaponDamage(def, rarity, upgrade)             -- BaseDamage × StatMultiplier × (1 + 0.08 upgrade)
Formulas.ArmorStats(def, rarity, upgrade) -> (maxHealth, defense)
Formulas.PassiveScale(rarity, upgrade)
Formulas.ItemBonuses(def, rarity, upgrade) -> modifier map
Formulas.ItemPower(def, rarity, upgrade) -> number
Formulas.UpgradeCost(def, rarity, upgrade) -> {Shards, Materials}?   -- cost of upgrade -> upgrade+1; nil at max
Formulas.SalvageValue(def, rarity, upgrade) -> (shards, materials)
Formulas.DamageReduction(defense, attackerLevel)        -- def / (def + 30 + 5 lvl), cap 0.75
Formulas.ApplyDefense(damage, defense, attackerLevel, armorPierce?)
Formulas.RollCrit(chance, multiplier, rng?) -> (isCrit, multiplier)
Formulas.ComboMultiplier(weaponDef, index); Formulas.HeavyMultiplier(weaponDef, chargeSeconds)
Formulas.IsFullCharge(weaponDef, chargeSeconds)
Formulas.DodgeStaminaCost(stats); Formulas.DodgeIFrames(stats); Formulas.DodgeDistance(stats)
Formulas.BlockReduction(stats); Formulas.PerfectBlockWindow(stats)
Formulas.PvPDamage(amount, isAbility?)
Formulas.AbilityValue(id, rank, key); Formulas.AbilityDamage(base, level, abilityPower?)  -- base × (1 + 0.06 (lvl-1)) × AP
Formulas.AbilityCooldown(id, rank, cdr?); Formulas.AbilityEnergyCost(id, rank)
Formulas.AbilityUpgradeCost(id, toRank) -> {Level, Shards, Cores, Materials}?
Formulas.NewAccumulator(); Formulas.ApplyModifierMap(acc, map, times?)
Formulas.RebirthModifiers(rebirths) -> modifier map; Formulas.RebirthMultiplier(rebirths, statKey?)
Formulas.StatBase : {[statKey]: number}
Formulas.PercentItemKeys : {[statKey]: true}
Formulas.ComputeCombatStats({Level, Rebirths?, Stats?, Skills?, Transformation?, Weapon?, Armor?, Trinket?}) -> CombatStats
Formulas.CombatStatsFromProfile(profile, transformationId?) -> CombatStats
Formulas.EnemyStats(def, level?, playerCount?) -> {Level, Health, Damage, Defense, XP}
Formulas.EnemyLevelFor(zoneId, tier, rng?) -> number
Formulas.BossStats(def, playerCount?) -> {Level, MaxHealth, Damage, Defense}
Formulas.EventReward(eventDef, level) -> {XP, Shards, Cores, DropTable}
Formulas.RarityWeights(minRarity?, maxRarity?, luck?) -> {[rarity]: weight}
Formulas.RollRarity(minRarity?, maxRarity?, luck?, rng?) -> rarity
Formulas.RollItemRarity(itemDef, minRarity?, maxRarity?, luck?, rng?) -> rarity
Formulas.RollDropTable(dropTable, extraLuck?, rng?) -> {Items = {{Id, Rarity}}, Shards, Cores, Materials = {[id]=n}}
```

Damage pipeline (recommended for CombatService): `raw = stats.Damage × ComboMultiplier or
HeavyMultiplier × (MeleeDamage or RangedDamage) × (HeavyDamage if heavy)`, crit via
`RollCrit(stats.CritChance (+BackstabCrit/backstab), stats.CritMultiplier)`, then
`ApplyDefense(raw, target defense, attacker level, weapon.ArmorPierce)`, then block/PvP scaling.
Apply `XPBonus` / `ShardBonus` when awarding (`amount × (1 + bonus)`).
