# RIFTBOUND — handoff for the next session

Branch: `claude/inspiring-babbage-rm7blm` (repo `allo-wq/Claude`, folder `riftbound/`).
Read `docs/ARCHITECTURE.md` (binding contract) and `docs/CONFIG_REFERENCE.md` first.

## Done
- Rojo project (`default.project.json`), checker `tools/check.sh` (luau-lsp + Roblox types,
  nonstrict, plus syntax compile), Rustudio push tool `tools/push.py` (turns src/ into Luau
  chunks for Rustudio's `run_luau`).
- `src/shared/`: all Config modules (Rarities, Items, Abilities, Enemies, Bosses, Events,
  Quests, SkillTree, Shop, Transformations, Progression, Zones, Sounds, Theme, Balance),
  `Net.luau`, `Util.luau`, `Formulas.luau`. Passes `tools/check.sh`.
- `src/server/Modules/`: Gameplay/Signal, Gameplay/Targets, Progression/Feedback,
  Progression/CharacterUtil (helpers only).
- `world/`: `WorldBuildLib.luau` + build scripts `01_haven.luau`, `02_neon_city.luau`
  (run in Rustudio edit mode with `run_luau` after creating `ServerStorage.WorldBuildLib`
  from WorldBuildLib.luau).
- `.claude/settings.json` pre-approves all Rustudio MCP tools.

## Not done yet (in this order)
1. Server services (ARCHITECTURE §4): Main.server.luau, DataService, ProgressionService,
   StatsService, InventoryService, LootService, QuestService, ShopService, PartyService,
   TradeService, LeaderboardService, CombatService, AbilityService, EnemyService,
   BossService, EventService, PvPService, MapService, AtmosphereService.
2. Client: Main.client.luau, ClientState, InputController, CombatController,
   AbilityController, CameraController, EffectsController, EnemyFXController,
   AtmosphereController, EventFXController, NotificationController + all UI, and
   `src/first/Loading.client.luau`.
3. World in Rustudio: Haven is built; re-run `02_neon_city.luau` (it replaces itself),
   then write/run Whisperwood (forest, Hollow Matriarch arena at -930,0,380),
   Ashen Wastes (mesas, lava, wrecks, Rift Colossus arena at 900,0,520), Helix Labs
   (underground, floor Y -140, center 250,-700, Prototype Omega arena at 330,-140,-820;
   run it in 2 smaller calls, one big call timed out), Rift Crater (Void Sovereign at
   0,0,900) and Fracture Ring PvP (420,0,-260). Markers per ARCHITECTURE §6.
4. Push all code into Rustudio with `python3 tools/push.py` + `run_luau` per chunk,
   play-test (`play`, `read_output`, `screenshot`), fix errors.
5. Save the place: ask the user to do File → Save As once in Rustudio so `session_info`
   shows a writable folder, then `save_place` after every zone.

## Notes
- The person uses Rustudio on an iPhone; keep each Rustudio call under ~60 s.
- Tool binaries: download luau-lsp, luau, rojo 7.6.1 and Roblox `globalTypes.d.luau`
  (see `tools/check.sh` for the expected folder; set `LUAU_BIN` to wherever you put them).
