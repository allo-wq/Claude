# SideswipeBot

Autonomous player for the Sideswipe Soccer (SS2D) Roblox client. Single file:
[`SideswipeBot.lua`](SideswipeBot.lua).

## Controls

| Key / action | Effect |
| --- | --- |
| F6 or click the panel | Toggle the bot |
| F7 | Unload completely (restores the game's input hooks) |
| F8 | Cycle play style: balanced → aggressive → defensive |
| Drag the panel | Move it |
| Touch any control | You take over instantly; the bot resumes ~0.6 s after you let go |

The panel shows the current role and action, boost, and the predicted time for
you vs. the nearest opponent to reach the ball.

## Runtime API

`getgenv().SideswipeBot` (or `_G.SideswipeBot`):

```lua
local bot = getgenv().SideswipeBot
bot.SetStyle("aggressive")          -- "balanced" | "aggressive" | "defensive"
bot.ManualOverride = false          -- never hand control back on input
bot.Config.budgetMs = 1.0           -- CPU per frame for prediction + planning
bot.Config.nearPlanInterval = 0.1   -- plan less often near the ball (low-end devices)
bot.Config.forecastHorizon = 2.5    -- seconds of ball prediction
print(bot.ExportTrace())            -- last 240 frames of state + decisions (JSON / file)
bot.Stop()
```

## What changed from 0.6.0

**Prediction**
- The ball forecast runs the game's own physics out to **2.5 s** (was 0.4 s with a
  0.5 ms cap). It is extended incrementally across frames and rebuilt when the real
  ball diverges from it (a touch) instead of every 0.18 s.
- "Who reaches the ball first" now uses the earliest *reachable point on the predicted
  path* for every car, instead of a straight-line guess at the current ball position.
- Shots on goal are detected from the forecast, so rebounds off the walls and ceiling
  trigger a save, not only direct shots.
- Save, challenge and lead targets come from the predicted path (gravity, bounces)
  instead of linear extrapolation.

**Decisions**
- Rollout planning runs at 30 Hz near the ball (was 10 Hz) under a CPU budget. It
  always tests the default action first, then cycles through the alternatives across
  frames so every option gets simulated.
- **Multi-step plans**: jump → dodge-into-ball shots, kept only if the simulation shows a
  real touch, and committed to across frames.
- **Kickoff**: the closest teammate charges at full boost and picks a flip kick by
  simulation; everyone else covers. The kickoff ends as soon as the ball is in play
  (it used to stay in "kickoff" for 1.25 s).
- **Own-goal prevention**:
  - The "cross over the ball" rule switched off right at contact distance and was
    overwritten by the challenge targets. It now applies to every role, saves included,
    whenever the path to the target runs through the ball.
  - The last-instant "avoid backward hit" reflex is now simulated and swapped for a safer
    escape if needed.
  - Rollouts are penalised for sending the ball on an arc into your own net.
  - Hop, brake and dive are always simulated near the ball.
- Small hysteresis on roles stops it switching back and forth between challenge and
  shadow every frame.
- Play styles adjust the contest, shadow and boost-reserve margins.
- Unstick: if the car makes no progress toward a distant target for 1.2 s, it hops.

**Robustness and performance**
- One `World.serialize` per frame shared by forecast, search and safety (was up to 3),
  and car presets are only re-applied to the simulation copies when they change.
- An error no longer kills the bot: that frame goes back to you, the brain resets, and
  it only unloads after 5 errors in 3 s.
- NaN or out-of-range stick output is sanitised. Candidate actions are copied before
  being modified (0.6.0 could corrupt a carried "setup" action). Missing `world.B` or
  `world.mut` no longer errors.

## Testing

The real game can't run outside Roblox, so `tests/` contains a mock of the SS2D
`World`/`Tuning` API with simple 2D physics. It is **not** the game's physics. It is
there to exercise every code path and to compare bot versions on equal terms.

```sh
lua5.1 tests/run_match.lua fuzz SideswipeBot.lua 300          # random states, expects 0 errors
lua5.1 tests/run_client.lua                                   # mocked Roblox: hooks, UI, hotkeys, override, recovery
lua5.1 tests/run_match.lua match SideswipeBot.lua tests/baseline_v0.6.0.lua 300 2 1
```

`tests/baseline_v0.6.0.lua` is the previous version, kept for head-to-head comparison.

Mock results (300 s matches, each seed played with both side assignments):

| Matchup | 1v1 goals | 2v2 goals |
| --- | --- | --- |
| 1.0.0 vs 0.6.0 (20 matches each) | **404 – 301** (57%) | **373 – 312** (54%) |
| control: 1.0.0 vs 1.0.0 (8 matches) | 328 – 325 | 229 – 207 |
| control: 0.6.0 vs 0.6.0 (8 matches) | 125 – 125 | 137 – 130 |

The new version wins every kickoff first touch in the mock. These numbers come from the
mock's physics; how it plays in the real game still needs checking in-game (use
`ExportTrace()` to capture what it did).
