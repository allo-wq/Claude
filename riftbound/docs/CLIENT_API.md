# RIFTBOUND client — controller API (binding, extends ARCHITECTURE §1–2, §8)

Client root: `src/client` → `StarterPlayer.StarterPlayerScripts.RiftboundClient`.
`Main.client.luau` requires every ModuleScript in `Controllers`, calls `Init(registry)` on all, then
`Start()` in Priority order (each in `task.spawn` + `xpcall`). Controllers live in
`src/client/Controllers/<Name>.luau`; reusable UI code in `src/client/UI/` (ModuleScripts, required
with `script.Parent.Parent:WaitForChild("UI"):WaitForChild("X")`).
Server contracts to read: `docs/ARCHITECTURE.md` §3 (remotes), §5 (StateSync), §7 (events),
`docs/SERVER_API.md`, and the header comment of `src/server/Services/CombatService.luau`
(every CombatFX Kind + payload) and `AbilityService.luau` / `EnemyService.luau` / `BossService.luau` /
`EventService.luau` for FX they fire. Client only sends INTENT.

## ClientState (Controller, Priority 0)
Single source of truth for replicated state.
- On Start: `Net.Func("GetSnapshot"):InvokeServer()` (retry until non-nil, up to ~20 s), store
  `Profile`, `Combat`, `ActiveEvent`, `ActiveBoss`, server clock offset; then listen to StateSync
  and merge each key into `Profile` (Level → Level/XP + XPToNext; Currency → Shards/Cores;
  Stats → Stats/StatPoints + Combat; Skills; Abilities → Abilities/Hotbar; Inventory →
  Inventory/Equipped; Materials; Quests; Transformations; Rebirths; Counters; Settings;
  Discovered; Cooldowns → `ClientState.Cooldowns`).
- `ClientState:Get(key?)` (nil → whole Profile), `ClientState:GetCombat()`, `ClientState.Cooldowns`,
  `ClientState:ServerNow()`, `ClientState:IsReady()`, `ClientState:WaitReady()`.
- `ClientState.Changed` Signal `(key, value)` fired after every merge (and once per key after the
  snapshot with key = "*"). Also `ClientState:OnChanged(key, fn)` → connection.
- Also tracks `ActiveEvent` (DimensionEvent), `ActiveBoss` (BossState), `Party` (PartyState),
  `Trade` (TradeState) and fires `Changed` with keys "ActiveEvent", "ActiveBoss", "Party", "Trade".
- Client-side Signal implementation: `src/client/UI/Signal.luau` (same API as the server Signal).

## InputController (Priority 10)
Unified actions for keyboard/mouse, touch and gamepad (ContextActionService + UserInputService).
- Signals: `InputController.Action` `(actionName, inputState: "Begin"|"End")`.
  Action names: "Light", "Heavy", "Block", "Dodge", "Special", "Ability1".."Ability4",
  "Sprint", "Interact", "LockOn", "Transform", "Menu", "Inventory", "Skills", "Quests", "Map".
- Defaults: LMB Light (hold > Balance.Heavy.MinCharge → Heavy), RMB/F Block, Q or Shift-tap
  Dodge, R Special, 1–4 abilities, LeftShift hold Sprint, T Transform, Tab/M menus, I Inventory,
  K Skills, J Quests, Middle mouse / Z LockOn. Gamepad: R2 Light/Heavy, L2 Block, B Dodge,
  Y Special, L1/R1 + face buttons abilities, L3 Sprint, R3 LockOn, Select Menu.
- Touch: `InputController:CreateTouchButtons(parentFrame)` is called by the HUD; buttons
  (min 44 px, Theme.Sizes.MobileButton) for Attack (tap/hold), Block, Dodge, Special,
  4 abilities, Sprint toggle; they feed the same Action signal.
- `InputController:GetAim() -> Vector3` world aim point (mouse hit / camera centre ray on touch
  or gamepad / lock-on target), `GetAimDirection() -> Vector3`, `IsTouch()`, `IsGamepad()`.
- `InputController:SetMenuOpen(bool)` suppresses combat actions while a menu is open.

## CombatController (Priority 20)
Turns actions into CombatAction remote calls with local prediction/feel: swing animations
(code-driven Motor6D C0 tweening on the character's arms/torso), heavy charge glow, block pose,
dodge (sends {Dir}), sprint (fire `Net.Event("Sprint"):FireServer(true/false)` on Sprint press/release or toggle; never set WalkSpeed locally — StatsService applies Balance.Player.SprintSpeedMultiplier, drains SprintStaminaPerSecond while moving and stops sprint on exhaustion; the Player attribute "Sprinting" mirrors server state and drives the sprint FOV (Balance.Feel.SprintFOV); Settings.AutoSprint sends true whenever the player starts moving), weapon SwingTrail
enable during swings, lock-on target selection (nearest Enemy in view within Balance.Feel.LockOnRange).
- `CombatController:GetLockTarget() -> Model?`

## AbilityController (Priority 25)
Hotbar ability use (UseAbility with aim per Targeting: Direction → aim direction point,
Point → InputController:GetAim(), Self → nil), local cooldown display from ClientState.Cooldowns,
Point-targeting ground reticle preview while the key is held on PC (release to cast; tap on mobile).

## CameraController (Priority 15)
Over-the-shoulder-capable default camera, shake API `CameraController:Shake(intensity, duration?)`
(respects Settings.Shake and distance falloff Balance.Feel.ShakeFalloff), FOV punch, sprint FOV,
lock-on soft follow.

## EffectsController (Priority 30)
CombatFX, AbilityFX, DamageNumber (BillboardGui pool, Theme.DamageKinds, Settings.DamageNumbers,
Balance.Feel.MaxDamageNumbers), ChestOpened (loot beam + popup handled by UI), Interact
(Discover/Resource/Secret banners delegated to NotificationController), sounds via Config.Sounds
× Settings.Sfx. `EffectsController:PlaySound(name, at?)`, `EffectsController:Burst(pos, color, size?)`.
Graphics setting "Low" reduces particles.

## EnemyFXController (Priority 30)
For every model tagged "Enemy" (CollectionService, StreamingEnabled-safe): nameplate BillboardGui
(DisplayName, Level, health bar, elite/boss styling), code-driven idle/walk/attack animation of the
Motor6Ds named after groups (Torso, Head, LeftArm, RightArm, LeftLeg, RightLeg, Tail, Wings, Core)
based on HRP velocity and the `State` attribute; status visuals from attributes `Stunned`, `Rooted`,
`Frozen`, `Slow`, `Weakened`; EnemyFX Telegraph (ground decals per Shape: Circle/Cone/Melee/Charge
line/Ring/Beam/Barrage/Leap/Blink, Balance.Boss.TelegraphColor, fill over Duration), Attack, Spawn
(portal), Death (dissolve). BossState → `ClientState.ActiveBoss`.

## AtmosphereController (Priority 35)
Zone lighting from `Config.Zones[zone].Lighting` (Player attribute `Zone`, fallback
`Zones.FromPosition`), smooth tweens, ambient zone loop sounds × Settings.Music, NeonFlicker-tagged
parts flicker locally (throttled, only near the camera), underground darkness in helix_labs.

## EventFXController (Priority 40)
DimensionEvent visuals per ARCHITECTURE §7 + Events.Lighting/Visual/Sounds (overrides zone lighting
while active, restores after), event CombatFX kinds ("GravityPulseWarn", "GravityPulse", "MeteorWarn",
"MeteorImpact", "CorruptionZone", "Lightning", "WarmthSource").

## NotificationController (Priority 40)
`NotificationController:Push(text, kind, rarity?, duration?)`; listens to Notify; stacked toasts
(Theme.NotifyKinds colours/icons), level-up centre banner, zone discovery banner, boss banner,
event banner with countdown.

## UI (src/client/UI and UI controllers)
- `UI/Signal.luau`, `UI/Components.luau` (Panel, Button, IconButton, Label, Bar, ProgressRing,
  Tooltip, Tabs, ScrollList, Grid, Modal, ItemCell (rarity border/glow), CurrencyLabel, Divider)
  all built from Theme (colours, corner radii, UIStroke glow, fonts, sizes); every interactive
  element ≥ 44 px; gamepad selectable (Selectable + NextSelection via GuiService).
- `HudController` (Priority 50): health/shield/stamina/energy/XP bars, level, currencies, hotbar with
  cooldown sweeps + energy-cost dim, transformation button, quest tracker, zone label, PvP indicator,
  boss health bar (ActiveBoss), event banner/timer (ActiveEvent), mobile touch buttons
  (InputController:CreateTouchButtons), menu buttons. Safe-area aware (GuiService:GetGuiInset /
  ScreenGui.ScreenInsets = DeviceSafeInsets).
- `MenuController` (Priority 55): one tabbed full-screen panel (Inventory, Skills, Abilities, Stats,
  Quests, Shop, Social (Party + Trade), Rebirth/Transform, Leaderboard, Settings). Every action
  sends the matching remote (InventoryAction, SkillAction, QuestAction, ShopAction, PartyAction,
  TradeAction, SettingsAction, RebirthAction, TransformAction, PvPToggle, GetLeaderboard).
  Opened via InputController actions and HUD buttons; ShopTerminal / QuestBoard ProximityPrompts
  (created client-side on those markers, ActionText "Open Shop"/"Contracts") open the Shop / Quests tab.
- Loading screen: `src/first/Loading.client.luau` (ReplicatedFirst: RemoveDefaultLoadingScreen,
  themed animated screen, waits for `game:IsLoaded()` and `workspace:GetAttribute("RiftboundReady")`
  (timeout 25 s) then fades out; skippable after 5 s).
