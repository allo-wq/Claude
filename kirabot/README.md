# KiraBot for Turbo Soccer

Neural-network autoplay for the Roblox game Turbo Soccer (place 101880234193261). `KiraBot.lua` is a
replacement for `KIRABOT_MENU_MODIFIE.lua.txt`: same menu, same global functions, and two networks, Kira's and that of
`WolvotFree.lua`.

## Start

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/allo-wq/Claude/refs/heads/claude/tender-franklin-4wqmlj/kirabot/KiraBot.lua"))()
```

The script is 0.13 MB. On the first start it downloads the two networks, `Wolvot.model` (10.8 MB) and `KiraBot.model`
(3.9 MB), and keeps them in the executor's workspace folder as `Wolvot-59d95a80.model` and `KiraBot-bb8b5bd5.model`.
Later starts do not download them again. An executor that cannot write files downloads them every time. The menu is
there before the download and shows its progress. A damaged or incomplete file is noticed and downloaded again.

| Key | Action |
| --- | --- |
| F4 | practice: musty, flip reset, off (free play only) |
| F6 | start / stop |
| F7 | unload (removes the hooks and the menu) |
| F8 | hide / show the menu |

The title bar and the round K button can be dragged with the mouse or a finger. The status line shows what the
bot is doing. In `Playing - 60 FPS - 2.4 ms per decision - 100% on time` the last number is the share of
decisions that were ready on the right tick. If it stays well below 100%, the device is too slow for the
current graphics settings.

## The two networks

Wolvot's network has 7.6 million numbers, Kira's 2.7 million. Goals in simulated matches of Wolvot's against Kira's,
both with the timing of this script:

| Mode | Wolvot - Kira |
| --- | --- |
| 1v1, 128 minutes | 284 - 72 |
| 2v2, 240 minutes | 199 - 195 |
| 3v3, 160 minutes | 89 - 126 |
| Free play, 64 minutes each | 822 and 805 |

So in 1v1 (after the kickoff, see below) and free play Wolvot's network plays alone. None of eight tested mixtures beat it in 1v1. With more cars
the outputs of both networks are added up, with a share of 70% for Wolvot's in 2v2 and 30% in 3v3:

| Mode | The mixture - Wolvot alone | The mixture - Kira alone |
| --- | --- | --- |
| 2v2, 176 minutes each | 171 - 109 | 188 - 150 |
| 3v3, 118 minutes each | 103 - 44 | 93 - 83 (no clear difference) |

These matches were played after the shares had been chosen. The number of cars in the match decides which row applies.

### Kickoffs

At a kickoff Wolvot's network holds back and lets the opponent touch the ball first. In matches the script therefore mixes
30% Wolvot with 70% Kira until somebody has touched the ball. In simulated 1v1 kickoffs:

| Opponent | | Wolvot alone | With the kickoff mixture |
| --- | --- | --- | --- |
| Wolvot | first touch | 51%, after 3.1 s | 100%, after 2.4 s |
| | goals within 8 s, 432 kickoffs each | 3 - 2 | 14 - 24 |
| Kira | first touch | 0% | 33% |
| | goals within 8 s, 434 kickoffs each | 32 - 17 | 48 - 3 |
| A simple script that drives straight at the ball and flips | first touch | 0% | 56% |
| | goals within 8 s, about 150 kickoffs each | 97 - 1 | 65 - 0 |

Over whole matches it makes no measurable difference: 237 - 227 in 1v1 and 218 - 211 in 2v2 against the version without it
(234 minutes each).

Wolvot's network depends on its timing: in 1v1, an action that starts 8 instead of 7 ticks after the look already
loses against Kira's.

## Free play

The bot also plays in free play; the status line then shows `Playing in free play`. Free play does not use the
game's match system. The game steps a physics world of its own on the player's computer there
(`Shared.Sim.World`), and the script hooks that. A match always comes first. After a match it takes about a
second until the bot goes on in free play.

The network never trained alone, and an empty place for the opponent confuses it. Without an opponent it is
therefore shown a car that is parked behind it, at the bot's own goal. In simulated solo play that raised Kira's network
from 1.6 to 13 goals a minute (about 190 minutes each).

The names of the world's fields come from the source of
[Nightline Research: Turbo Soccer](https://etherealhub.cc/research/turbo-soccer) by Night Studios
(CC BY-NC-SA 4.0), an open-source bot that also drives in free play. Only the names were taken over, no code.

## Musty flicks

In free play, when the ball is close in front of the car and the way to the goal is good, the bot jumps, turns the nose up and
back under boost, and backflips so that the tail whips the ball away. The status line shows `MUSTY FLICK`
meanwhile. There is no key for it: the bot decides on its own.

The network does not know the move, so it is planned separately. On every tick the bot tries out several ways to
fly it in a small copy of the physics and flies the best one. If the ball gets out of reach before the backflip,
the network takes over again.

In matches it is switched off, because it costs goals: in 240 simulated minutes of 1v1 the bot with mustys lost
138 - 437 against the one without. In 64 simulated minutes of free play it made 295 jumps, 51 mustys (all with the
tail) and 790 goals; without them it scored 822. The move costs about 0.2 ms per physics tick while it is flown. With Kira's
network it also worked in the simulator with gravity 5%, jump 7% and boost 10% weaker or stronger, with half the extra push on the ball, and with three other
car bodies.

### Musty practice

In normal play the bot mostly shoots before a musty is possible. F4 or the button PRACTICE turns on a
practice mode for free play (the first setting): whenever the car drives toward the goal, the script puts the ball in front of it, and
a musty follows. The status line counts, for example `Musty practice - 5 of 7 hit with the tail` (of all jumps). In
simulated free play 895 jumps in 64 minutes gave 656 hits, 564 of them with the tail. In matches it does nothing.

The practice mode writes the ball's `pos`, `vel` and `angVel` in the free play world. A screen recording from the live
game (Delta on an iPhone, 24 December 2026) shows that the game accepts it. If it stops doing so, the mode turns itself
off and the status line says "Musty practice does not work here".

The values for car, ball and arena are at the top of `Musty` in the source. They come from RocketSim and were not
measured in Turbo Soccer.

## Flip resets, dashes and air dribbles

The networks do these moves on their own. In 64 simulated minutes of 1v1 against each other:

| | Wolvot | Kira |
| --- | --- | --- |
| Flip resets (all wheels on the ball in the air) | 30 | 66 |
| ... with the flip used afterwards | 19 | 60 |
| Dashes (a flip at most 0.2 s before landing) | 152 | 69 |
| Air dribbles (3 touches above 400 units) | 22 | 22 |

"Dashes" covers wavedashes and zap dashes; they were not told apart. In free play both networks did no flip reset in 32
minutes, because they shoot from the ground.

The second setting of F4 or the button PRACTICE is flip reset practice, for free play only: when the car drives
toward the goal, the script pops the ball up in front of it, and Kira's network flies up to it. In 160 simulated
minutes 904 balls gave 580 flip resets. In 530 of them the bot used the flip, and in 327 it then hit the ball with
it. The status line counts, for example `Flip reset practice - 6 resets from 7 balls`. It moves the ball the same
way as musty practice does, but it has not been seen in the live game.

## What is different from the original

**Playing**

- It also plays in free play. The original only knows matches.
- It has a second network, see above.
- It does musty flicks in free play and has two practice modes.
- An action now starts exactly 7 physics ticks after the look it is based on, at any frame rate, as long as the
  device can finish the decision in that time. In the original the delay depended on the speed of the device.
- At a kickoff the first action starts on the first live tick.
- In 2v2 and 3v3 the network, which has room for one opponent, is shown the opponent that can reach the ball
  first. The original always showed the one with the lowest number.
- When the server corrects the game and recent ticks are simulated again, they repeat the input that was sent
  for them.
- When the game's jump timer cannot be read, the script counts the time itself. The original raised an error
  and let go of the controls in the air.

**Speed**

- The networks are stored with 8 bits per weight instead of 32 and in files of their own. Wolvot's played 297 - 289 against
  the exact weights in 320 simulated minutes of 1v1, which is no measurable difference.
- The script skips every multiplication by zero, which is about two thirds of them. The work is spread over
  the frames that are left before the action is due.
- The original hooked the game again and scanned the whole memory every few seconds while it waited for a match.
  This version hooks again only when the game has replaced its modules.

**Menu**

- Real status instead of "SYSTEM ONLINE": loading progress, waiting, playing, errors.
- F6 / F7 / F8, dragging, an UNLOAD button, and a readable size on phones.

## Measurements

Both complete scripts in Luau 0.751 on a 2.1 GHz server CPU:

| | Original | This version |
| --- | --- | --- |
| Download, first start | 34.7 MB | 14.9 MB |
| Download, later starts | 34.7 MB | 0.13 MB |
| Memory kept after loading | 48 MB | about 65 MB |
| Work per decision, interpreter | 15 - 18 ms | about 9 ms, 12 ms in 2v2 and 3v3 |
| Work per decision, native code | 13 - 14 ms | about 2 ms, 3 ms in 2v2 and 3v3 |

Decisions stay on time up to about 40 ms of work at 60 FPS. Native code needs an executor that supports `--!native`. Without it the script runs in the interpreter.

Goals in simulated matches (RocketSim physics) of this version against the original, when both used Kira's network. Both players are C++ copies. In replays the copies sent the same input as the real scripts on every
tick; for the original that was checked at 60 FPS (8, 12, 20 and 40 ms), 30 FPS (20 ms), 144 and 240 FPS (7 ms).
The first column is what the original needs per decision on the device. Lines with about 250 goals are accurate
to 6 percentage points:

| Device | Mode | This version - original |
| --- | --- | --- |
| 60 FPS, 7 ms | 1v1 | 152 - 108 |
| 60 FPS, 11 ms | 1v1 | 159 - 86 |
| 60 FPS, 20 ms | 1v1 | 701 - 727 (no difference: here the original happens to act after 6 ticks) |
| 60 FPS, 33 ms | 1v1 | 245 - 46 |
| 144 FPS, 7 ms | 1v1 | 171 - 91 |
| 240 FPS, 7 ms | 1v1 | 188 - 78 |
| 30 FPS, 20 ms | 1v1 | 388 - 7 |
| 60 FPS, 11 ms | 2v2 | 304 - 55 |
| 60 FPS, 20 ms | 2v2 | 321 - 88 |
| 60 FPS, 20 ms | 3v3 | 159 - 35 |

## What was tested, and what was not

The complete script was run outside the game, against a stand-in for Roblox and for the game's modules that
plays back simulated matches and free play sessions. Its input was the same as that of a reference player on
every tick, at 30 to 240 FPS, for both teams, in 1v1, 2v2, 3v3 and free play. The same was true when the script
ran as native code.

The recording mentioned above shows the bot loading, driving, scoring and flying a musty in free play, with
Kira's network and before the planner preferred tail hits. **Nothing else was observed in the live game, matches included.** The names of the game's modules and fields were taken over from
the original script and, for free play, from the Nightline source. If an update of the game has changed them, the
status line shows "Data error" with the reason or "Free play not found", or it stays at "Waiting for match" during
a match or free play. That the game's physics behaves like RocketSim is an assumption.

## Changing the code

Edit `src/KiraBot.code.lua`, then run `python3 build.py`. It writes `KiraBot.lua` and puts the size, checksum and id
of both models into it. `python3 build.py PART1 PART2 PART3 PART4` makes `Wolvot.model` again from the four `.b64`
files that `WolvotFree.lua` downloads and needs numpy. The address of the models is `MODEL_URL` at the top of the source.
