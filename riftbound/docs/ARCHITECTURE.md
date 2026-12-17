# RIFTBOUND: Survive the Collapse — Architecture Contract

Every module MUST follow this document. It is the contract between the shared, server,
client, UI and world code. If something here is ambiguous, choose the simplest reading and
document it at the top of your module.

## 1. Project layout (Rojo, see default.project.json)

```
src/shared  -> ReplicatedStorage.Riftbound          (ModuleScripts, required by both sides)
  Config/        data-only modules (no side effects)
    Rarities.luau  Items.luau  Abilities.luau  Enemies.luau  Bosses.luau  Events.luau
    Quests.luau  SkillTree.luau  Shop.luau  Transformations.luau  Progression.luau
    Zones.luau  Sounds.luau  Theme.luau  Balance.luau
  Net.luau       remote names + helpers (see §3)
  Util.luau      small pure helpers (formatting, weighted random, table copy, etc.)
  Formulas.luau  pure damage / stat / XP math used by server (and by UI for previews)
src/server  -> ServerScriptService.RiftboundServer
  Main.server.luau        boots services (see §2)
  Services/<Name>.luau    one ModuleScript per service
  Modules/...             helpers used only by the server (rig builders, AI, etc.)
src/client  -> StarterPlayer.StarterPlayerScripts.RiftboundClient
  Main.client.luau        boots controllers (see §2)
  Controllers/<Name>.luau one ModuleScript per controller
  UI/...                  UI building blocks used by UI controllers
src/first   -> ReplicatedFirst.RiftboundFirst
  Loading.client.luau     loading screen (removes default loading screen)
```

File naming: `X.server.luau` = Script, `X.client.luau` = LocalScript, `X.luau` = ModuleScript.
Require shared modules with
`local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Riftbound")` then
`require(Shared:WaitForChild("Config"):WaitForChild("Items"))` etc. (Server may use
`Shared.Config.Items` directly.) Use `--!strict` only where it passes the checker cleanly;
`--!nocheck` is not allowed. Every file must pass `tools/check.sh`.

## 2. Service / controller framework

A service (server) or controller (client) is a ModuleScript returning a table:

```lua
local MyService = {
	Name = "MyService",
	Priority = 50,          -- lower Start()s first (MapService = 0, DataService = 1)
}
function MyService:Init(registry) -- store registry; no yielding, no cross-calls yet
	self.Registry = registry
end
function MyService:Start()       -- may connect events / spawn loops; may yield briefly
end
return MyService
```

`Main.server.luau` requires every ModuleScript directly inside `Services`, calls `Init(registry)`
on all (registry is a table name -> service), then `Start()` in Priority order, each wrapped
in `task.spawn` + `xpcall` with error logging so one failing service never stops the others.
`Main.client.luau` does the same with `Controllers`. Cross-module calls go through the
registry: `self.Registry.DataService:GetProfile(player)`. Always nil-check a service you
call that is owned by another module group, and degrade gracefully.

## 3. Networking (`Shared/Net.luau`)

All remotes live in `ReplicatedStorage.Riftbound.Remotes` (Folder). The server calls
`Net.Setup()` at the very start of Main.server.luau, which creates every remote below.
Clients use `Net.Event(name)` / `Net.Func(name)` which WaitForChild.
Server helpers: `Net.OnServer(name, handler)` wraps `OnServerEvent` with: argument type
validation via an optional validator table, per-player rate limiting
(`Net.RateLimit(player, key, maxPerSecond)`), and pcall + error logging.

RemoteEvents (direction, payload):
| Name | Dir | Payload |
|---|---|---|
| CombatAction | C→S | action: "Light"/"Heavy"/"Block"/"Dodge"/"Fire"/"Special", data: table? (Block: {On=bool}; Dodge: {Dir=Vector3}; Fire/Special: {Aim=Vector3}) |
| UseAbility | C→S | abilityId: string, aim: Vector3? |
| DamageNumber | S→C | {Pos=Vector3, Amount=number, Crit=bool, Kind="Physical"/"Ability"/"Heal"/"Block"/"Dodge"/"Player"} |
| CombatFX | S→C | {Kind=string, Source=Instance?, Pos=Vector3?, Dir=Vector3?, Extra=table?} |
| AbilityFX | S→C | {Id=string, Caster=Model, Pos=Vector3?, Dir=Vector3?, Rank=number, Phase=string?} |
| EnemyFX | S→C | {Kind="Telegraph"/"Attack"/"Spawn"/"Death", Enemy=Model?, Pos=Vector3?, Radius=number?, Duration=number?, Shape=string?} |
| StateSync | S→C | key: string, value: any (keys in §5) |
| DimensionEvent | S→C | {Id=string, Phase="Warn"/"Start"/"End", Duration=number, EndsAt=number(workspace:GetServerTimeNow())} |
| BossState | S→C | {BossId=string, Model=Model?, Health=number, MaxHealth=number, Phase=number, Active=bool, Name=string} |
| Notify | S→C | {Text=string, Kind="Info"/"Success"/"Warning"/"Loot"/"Level"/"Event"/"Boss"/"Quest", Rarity=string?, Duration=number?} |
| ChestOpened | S→C | {Pos=Vector3, Items={{Id,Rarity,Uid}}, Shards=number} |
| InventoryAction | C→S | action: "Equip"/"Unequip"/"Salvage"/"Lock"/"Upgrade", uid: string |
| SkillAction | C→S | action: "UnlockNode"/"UpgradeAbility"/"SetHotbar"/"SpendStat", data: table |
| QuestAction | C→S | action: "Accept"/"Claim"/"Track"/"Abandon", questId: string |
| ShopAction | C→S | action: "Buy", offerId: string |
| PartyAction | C→S | action: "Invite"/"Accept"/"Decline"/"Leave"/"Kick", target: Player? |
| PartyState | S→C | {Members={Player}, Leader=Player, Invites={Player}} |
| TradeAction | C→S | action: "Request"/"Accept"/"Decline"/"AddItem"/"RemoveItem"/"SetShards"/"Ready"/"Confirm"/"Cancel", data: any |
| TradeState | S→C | {Partner=Player?, MyOffer={Items={uid},Shards=n}, TheirOffer={Items={{Uid,Id,Rarity}},Shards=n}, MyReady=bool, TheirReady=bool, Stage="Idle"/"Request"/"Open"/"Confirm"} |
| SettingsAction | C→S | settings: table (whitelisted keys, see §5) |
| RebirthAction | C→S | (none) |
| TransformAction | C→S | transformId: string? (nil = revert) |
| PvPToggle | C→S | on: boolean |
| Interact | S→C | {Kind="Discover"/"Resource"/"Secret", Text=string, Pos=Vector3?} |

RemoteFunctions (C→S): `GetSnapshot()` → full state table (§5); `GetLeaderboard(kind)` →
`{ {Name, UserId, Value} }` for kind "Level"/"BossKills"/"Rebirths".

Rules: the client only sends INTENT. The server decides damage, hits, rewards, cooldowns,
costs, drops and currency. Validate every argument's type and range, rate-limit every
remote, check the player's character is alive, check distances, and never index tables
with unchecked client strings without checking they exist in Config.

## 4. Server services and their public APIs

Owner groups: **P** = progression/economy/social, **G** = gameplay (combat, abilities,
enemies, bosses, events, PvP), **W** = world/map/atmosphere.

- `DataService` (P, Priority 1): `GetProfile(player) -> profile?`, `WaitForProfile(player, timeout) -> profile?`,
  `OnProfileLoaded(callback(player, profile))`, `MarkDirty(player)`. Session locking via
  UpdateAsync with a lock key + timestamp, autosave every 120 s, save on leave and
  BindToClose, retries with backoff, schema migration via `Version`. If DataStores are
  unavailable (Studio without API access) it logs once and runs in-memory.
- `ProgressionService` (P): `AwardXP(player, amount, reason)`, `AwardShards(player, n, reason)`,
  `AwardCores(player, n, reason)`, `GetLevel(player)`. Handles level ups (stat + skill points,
  full heal, `Notify` Level), rebirth, transformations.
- `StatsService` (P): `GetCombatStats(player) -> {MaxHealth, Damage, CritChance, CritMultiplier,
  Defense, MaxStamina, StaminaRegen, MaxEnergy, EnergyRegen, AbilityPower, CooldownReduction,
  MoveSpeed, LifeSteal}`; applies MaxHealth/WalkSpeed to the character and keeps character
  attributes `Stamina`, `MaxStamina`, `Energy`, `MaxEnergy` (numbers, server-owned) updated.
  `SpendStamina(player, n) -> bool`, `SpendEnergy(player, n) -> bool`. `Refresh(player)`.
- `InventoryService` (P): `GiveItem(player, itemId, rarity?) -> uid?`, `GetEquipped(player, slot)
  -> (itemDef, entry)?` (slot "Weapon"/"Armor"/"Trinket"), `HasSpace(player)`. Builds the
  visible weapon model on the character from `Items` visual spec (welded parts, glow by rarity).
- `LootService` (P): `RollDrop(player, dropTableId, position)` (gives items + shards, fires
  ChestOpened/Notify), chests (`ChestSpawn` tagged points, ProximityPrompt, respawn timer,
  rarity-tiered chests), resource nodes (`ResourceNode`), secret areas (`SecretArea` touch →
  reward once per profile).
- `QuestService` (P): `Track(player, kind, key, amount)` where kind ∈ "Kill","BossKill",
  "EventSurvive","Collect","OpenChest","Discover","UseAbility","Level","PvPKill" and key is
  an enemy/boss/event/material/zone id or "*".
- `ShopService`, `PartyService` (`AreAllies(a, b) -> bool`, `GetParty(player)`),
  `TradeService`, `LeaderboardService` (leaderstats Level/Rebirths + OrderedDataStores) (P).
- `CombatService` (G): handles CombatAction. `DealDamage(sourcePlayerOrModel, targetHumanoid,
  amount, opts {Kind, Crit, Knockback, Stun, IgnoreBlock}) -> number dealt`. Weapon swing hit
  detection server-side (GetPartBoundsInBox / spherecast in front of the HRP), blocking
  (stamina drain, damage reduction, perfect-block window), dodge (i-frames, stamina cost),
  crits, knockback, stun, combo chains, ranged projectiles simulated on the server.
- `AbilityService` (G): handles UseAbility; reads profile `Abilities` (unlocked, rank); costs
  energy; cooldowns with CooldownReduction; implements the six abilities' gameplay.
- `EnemyService` (G): spawns enemies at `EnemySpawn` points by zone/tier, server AI with
  throttled updates, telegraphed attacks, death → `ProgressionService:AwardXP`,
  `LootService:RollDrop`, `QuestService:Track`. Credits damage to every contributing player.
  Enemies live in `workspace.Enemies` with CollectionService tag "Enemy" and attributes
  `EnemyId`, `Level`.
- `BossService` (G): bosses with phases, arenas (`BossArena` tagged parts with attribute
  `BossId`), respawn timers, server-wide boss event (announced to all), `BossState` updates,
  shared rewards to all contributors.
- `EventService` (G): dimension events on a timer (first one ~3 min after server start, then
  every 6–9 min, 90–150 s long, 20 s warning). `GetActive() -> eventId?`. Server-side gameplay
  for each event (see §7). Fires DimensionEvent; W's client controller does visuals.
- `PvPService` (G): `CanDamage(attackerPlayer, victimPlayer) -> bool`: both inside a `PvPZone`
  part OR both have PvP toggled on (attribute `PvP` on Player) and are not allies; spawn
  protection; PvP kill credit.
- `MapService` (W, Priority 0): builds the world in `workspace.World` deterministically
  (fixed seed) at server start unless `workspace.World` already exists (then it only
  (re)tags). Creates tagged markers (§6). `GetMarkers(tag, filter?) -> {BasePart}`.
- `AtmosphereService` (W): server-side ambient lighting time-of-day cycle (ClockTime),
  destructible props (`Destructible` tag: health attribute, break into debris, respawn).

## 5. Player profile schema (DataService) and StateSync keys

```lua
{
	Version = 1,
	Level = 1, XP = 0, Shards = 0, Cores = 0, Rebirths = 0,
	StatPoints = 0, Stats = { Power = 0, Vitality = 0, Agility = 0, Focus = 0 },
	SkillPoints = 0, Skills = {} :: {[string]: boolean},        -- SkillTree node ids
	Abilities = {} :: {[string]: {Unlocked: boolean, Rank: number}},
	Hotbar = {"", "", "", ""},                                    -- 4 ability ids
	Inventory = {} :: {[string]: {Id: string, Rarity: string, Upgrade: number, Locked: boolean}},
	Equipped = { Weapon = "", Armor = "", Trinket = "" },        -- inventory uids
	Materials = {} :: {[string]: number},
	Quests = { Active = {} :: {[string]: number}, Completed = {} :: {[string]: boolean}, Tracked = "" },
	Transformations = { Unlocked = {} :: {[string]: boolean}, Active = "" },
	Discovered = {} :: {[string]: boolean},                       -- zones + secrets
	Counters = { Kills = 0, BossKills = 0, EventsSurvived = 0, PvPKills = 0, ChestsOpened = 0, PlayTime = 0 },
	Settings = { Music = 0.6, Sfx = 0.8, Shake = true, DamageNumbers = true, Graphics = "Auto", AutoSprint = false },
}
```
New players start with the starter weapon `rift_blade` (Common) equipped, `void_dash`
unlocked at rank 1 and on hotbar slot 1, and quest `q_first_steps` active.

`GetSnapshot()` returns `{Profile = <deep copy of profile>, Combat = StatsService:GetCombatStats(player),
ServerTime = workspace:GetServerTimeNow(), ActiveEvent = {Id, EndsAt}?, ActiveBoss = <BossState payload>?}`.
StateSync keys (server sends the whole sub-table each time it changes):
`"Level"` {Level, XP, XPToNext}, `"Currency"` {Shards, Cores}, `"Stats"` {Stats, StatPoints, Combat},
`"Skills"` {Skills, SkillPoints}, `"Abilities"` {Abilities, Hotbar}, `"Inventory"` {Inventory, Equipped},
`"Materials"` Materials, `"Quests"` Quests, `"Transformations"` Transformations,
`"Rebirths"` number, `"Counters"` Counters, `"Settings"` Settings, `"Discovered"` Discovered,
`"Cooldowns"` {[abilityId] = endsAtServerTime}.

## 6. World layout (W builds it; everyone else reads markers)

Units are studs, ground plane at Y = 0 (terrain surface). World fits in ±1300 on X/Z.
| Zone id | Name | Center | Size / notes | Enemy level |
|---|---|---|---|---|
| haven | Haven Outpost (safe hub, spawn) | (0, 0, 0) | radius 90, no enemies, no PvP, shop terminal, quest board | – |
| neon_city | Neon Ruins (abandoned futuristic city) | (0, 0, -650) | 900 × 600, skyscrapers, streets, neon signs | 1–15 |
| whisperwood | Whisperwood (corrupted forest) | (-700, 0, 150) | radius 420 | 5–20 |
| ashen_wastes | Ashen Wastes (dangerous wasteland) | (720, 0, 180) | radius 450, canyons, wrecks | 15–35 |
| helix_labs | Helix Labs (underground laboratories) | under neon_city, floor Y = -140, center (250, -140, -700) | 320 × 320 rooms + corridors; entrance elevator/ramp at (250, 0, -480) | 20–40 |
| rift_crater | The Rift Crater (world boss) | (0, 0, 900) | radius 160 crater | 40+ |
| fracture_ring | Fracture Ring (PvP arena) | (420, 0, -260) | radius 70 ring, `PvPZone` box part | – |

Boss arenas (`BossArena` part, attribute `BossId`): `rift_colossus` Ashen Wastes (900, 0, 520);
`hollow_matriarch` Whisperwood (-930, 0, 380); `prototype_omega` Helix Labs (330, -140, -820);
`void_sovereign` Rift Crater (0, 0, 900) — the server-wide boss.

Tagged markers (CollectionService tags on invisible, anchored, CanCollide=false parts in
`workspace.World.Markers`): `PlayerSpawn` (Haven), `EnemySpawn` (attrs `Zone`, `Tier` 1–4),
`ChestSpawn` (attrs `Zone`, `Tier` 1–4), `ResourceNode` (attr `Material`; these are visible
crystal/scrap/plant models instead), `BossArena` (attrs `BossId`, `Radius`), `PvPZone`
(box volume), `Shelter` (box volume: safe from Void Storm / Meteor Shower), `SecretArea`
(attr `SecretId`, touch volume), `ZoneVolume` (attr `Zone`, box volume used to know which
zone a player is in), `ShopTerminal`, `QuestBoard`, and props tagged `Destructible`
(attrs `Health`, `Debris` count). SpawnLocations are placed in Haven.

## 7. Dimension events (G = gameplay, W = visuals/sound)

| Id | Gameplay (server) | Visuals (client) |
|---|---|---|
| gravity_collapse | workspace.Gravity 196.2 → ~45 with periodic gravity pulses that launch players/enemies; fall damage disabled | sky tint violet, floating debris particles, camera sway |
| monster_invasion | waves of rift-spawned enemies near players, +50% XP | red fog, rift portals, war drums |
| frozen_dimension | slippery ground (low friction CustomPhysicalProperties on player HRP), −25% WalkSpeed, frost damage when standing still outside warmth sources | white-blue lighting, snow, frost vignette |
| reality_corruption | random corrupted zones that drain health, enemies gain +30% damage, random short glitch teleports of enemies | chromatic glitch, color shifts, static |
| meteor_shower | telegraphed meteors that deal AoE damage and leave loot shards; Shelter protects | orange sky, falling meteor trails, impact flashes |
| void_storm | damage over time outside `Shelter` volumes and Haven, reduced visibility, void wisps spawn | near-black fog, purple lightning, heavy wind |

Each event gives completion rewards (XP + shards, `QuestService:Track(player, "EventSurvive", id, 1)`)
to players alive at the end, and `Counters.EventsSurvived += 1`.

## 8. Style and quality rules

- Dark futuristic theme: background #0B0B14 / #12121F, panels with 6–12 px corner radius and
  UIStroke glow, accent purple #8B5CF6, blue #3B82F6, cyan #22D3EE; rarity colours from
  `Config.Rarities`. Fonts: GothamBold/GothamMedium (Enum.Font) or Builder Sans if available.
- Mobile, PC and console: every action reachable by touch buttons, keyboard/mouse and gamepad.
  UI uses Scale + UIAspectRatio/UISizeConstraint, respects GuiService:GetGuiInset and
  the safe area, minimum touch target 44 px.
- Performance: no per-frame server loops over all parts; throttle AI to 5–10 Hz; reuse FX
  parts where practical; Debris for cleanup; limit particles on "Low" graphics; StreamingEnabled
  friendly (WaitForChild on map content, never assume a part is streamed in on the client).
- No TODOs or placeholder stubs for promised features. No external asset IDs you have not
  verified; for sounds use `Config.Sounds` (built-in `rbxasset://sounds/...` files only).
  Visuals are built from parts, Beams, Trails, ParticleEmitters (default texture is fine),
  Highlights, PointLights and TweenService.
- Animations: code-driven (Motor6D C0 tweening / CFrame interpolation) — no animation asset IDs.
