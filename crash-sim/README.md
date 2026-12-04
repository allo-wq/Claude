# Frontal crash comparison: 20 / 40 / 80 / 100 km/h

An educational, physics-driven animation (about 85 s, 1920×1080, 30 fps, with sound).
One belted male driver in the same compact car hits the same rigid concrete
barrier at four speeds.

> Educational illustration, not a scientifically validated prediction of specific injuries.

## Running sequence

| Time | Scene |
|------|-------|
| 0:00 | Title |
| 0:04 | Test set-up: driver, belt, airbag, barrier, and kinetic energy at each speed |
| 0:10 | Each speed in turn, 14 s per speed: approach in real time, then three high-speed views: exterior side, on-board side, and anatomical x-ray with a brain inset and live charts |
| 1:06 | 2×2 side-by-side comparison at the same moment |
| 1:13 | Bar chart of energy, deceleration, head travel, neck flexion and intrusion |
| 1:19 | Takeaways and disclaimer |

## Files

| File | What it does |
|------|--------------|
| `physics.py` | Vehicle crush model plus a 3-DOF occupant model (pelvis, torso, head). It includes the lap belt, a shoulder belt with pretensioner and 5 kN load limiter, the knee bolster, the airbag, the steering-wheel rim, a neck spring and the headrest. Organs are modelled as damped oscillators driven by the acceleration of their housing (skull or torso). |
| `body.py` | Draws the driver (clothed and x-ray: skeleton and organs), the seat, belts, airbag and cabin. |
| `car.py` | Draws the car exterior with crush deformation, the lab and barrier, debris and dust. |
| `render.py` | Scenes, HUD and timeline. It renders frames in parallel and pipes them to ffmpeg. |
| `audio.py` | Generates the soundtrack procedurally, timed to the timeline. |
| `PROMPTS.md` | Prompt pack for making a photoreal version with an AI video generator. |

## Build

```bash
pip install pycairo numpy scipy        # ffmpeg must be on PATH
python3 audio.py soundtrack.wav
python3 render.py crash_comparison.mp4 soundtrack.wav
python3 render.py stills ./stills 21.5 59.0 71.0   # preview single frames (times in s)
```

## Model limitations

The model is planar (2-D) and lumped-parameter. Its stiffnesses and gains were
tuned so that the trends look plausible: for example, peak vehicle deceleration
comes out at roughly 12 / 24 / 52 / 69 g and head travel at 12 / 22 / 42 / 44 cm.
It does not reproduce any real vehicle, crash test or person. Organ motion is
exaggerated for display, and no injury criteria are computed.
