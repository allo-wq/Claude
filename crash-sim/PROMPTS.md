# Photoreal prompt pack (for an AI video generator)

The rendered `crash_comparison.mp4` is a physics-driven scientific animation.
If you want a photoreal version later, generate these shots with an
image-to-video model and cut them over the same timeline/labels. The motion
cues in each prompt come from this project's simulation (`physics.py`), so the
four speeds stay consistent with the animation.

**Budget note:** on Higgsfield, Seedance 2.5 at 720p cost about 105 credits per
15 s clip when checked. A 60–90 s film is roughly 400–630 credits, plus retries.

## 1. Lock the look first (two reference stills)

Generate these once and use them as the image reference for **every** shot,
so the driver, car and barrier never change.

**Driver reference**
> Photorealistic studio portrait, side profile, of a man in his 30s, about 1.78 m tall, short dark-brown hair, clean-shaven, wearing a plain navy long-sleeve shirt and dark jeans. He sits upright in the driver's seat of a modern silver compact hatchback, hands on the steering wheel at 9 and 3, with the three-point seatbelt correctly worn across his shoulder and pelvis. Neutral expression, soft even lab lighting, 85 mm lens, sharp detail.

**Vehicle + barrier reference**
> Photorealistic crash-test laboratory. A modern silver 5-door compact car (≈1,500 kg) with yellow-and-black circular crash-test target markers on its side, positioned on a straight grey test track 6 m in front of a massive rigid grey concrete barrier block with flat, unpainted faces. Overhead strip lights, measurement grid board on the back wall, a yellow guide line on the floor. Wide side view, 35 mm lens, documentary realism.

## 2. Shot list (repeat shots B–D for each speed)

Global suffix for every prompt:
> Photorealistic scientific documentary, high-speed camera footage, crisp detail, neutral colour grade, no blood, no gore, no visible injuries, no text.

| # | Shot | Length | Prompt |
|---|------|--------|--------|
| A | Establishing | 5 s | Slow dolly along the side of the silver compact car parked in the crash lab, the driver seated and belted inside, ending on the concrete barrier. Calm, clinical atmosphere. |
| B | Exterior impact, side view | 5 s | Locked-off side view at bumper height. The silver car drives left-to-right into the rigid concrete barrier at **{SPEED} km/h**, full frontal overlap. Shown in extreme slow motion (1,000 fps look): the front end crumples **{CRUSH}**, small plastic fragments and dust burst from the bumper, the car stops in about 60 ms and rebounds slightly. |
| C | On-board, door removed | 5 s | Camera fixed to the car looking at the driver from the passenger side, door removed for visibility. Extreme slow motion of a **{SPEED} km/h** frontal impact: the seatbelt locks and tightens across chest and pelvis; {AIRBAG}; the torso pitches forward **{TORSO}**, the head moves forward **{HEAD} cm** and the neck flexes **{NECK}**, then the body settles back into the seat. Hands slip off the wheel. |
| D | Anatomical x-ray overlay | 5 s | Same on-board framing, rendered as a semi-transparent medical visualisation: translucent blue skin, white skeleton (skull, cervical spine, ribcage, pelvis, limbs), and softly coloured organs (brain, heart, lungs, liver, stomach, intestines). During the **{SPEED} km/h** slow-motion impact the skeleton is held by the belt while the organs keep moving forward slightly and then spring back; the brain shifts and lags inside the skull. Clean, educational, no gore. |
| E | Closing | 5 s | Slow push-in on the stationary crash-tested car, with the driver sitting calmly with the seatbelt on; airbag fabric hangs deflated. Hopeful, informative tone. |

### Per-speed values (from the simulation)

| Speed | {CRUSH} | {AIRBAG} | {TORSO} | {HEAD} | {NECK} |
|------|---------|----------|---------|--------|--------|
| 20 km/h | slightly, the bumper only (≈20 cm) | the airbag does **not** deploy | barely, a few degrees | 12 | about 30° |
| 40 km/h | clearly, the bumper and front structure (≈40 cm) | the steering-wheel airbag inflates in ~30 ms and cushions the face | moderately | 22 | about 40° |
| 80 km/h | severely, the bonnet buckles (≈80 cm), the footwell starts to intrude | the airbag fires early and the head presses deep into it | strongly | 42 | about 50° |
| 100 km/h | to the A-pillar (≈1 m), the windscreen cracks, the footwell intrudes ≈25 cm | the airbag fires immediately; the chest and head compress it to the wheel rim | very strongly | 44 | about 70° |

## 3. Assembly

1. Order: A → (B, C, D at 20) → (B, C, D at 40) → (B, C, D at 80) → (B, C, D at 100) → E. That is 14 shots × 5 s, about 70 s.
2. Add the labels in the edit rather than asking the generator to draw text: the speed badge "{SPEED} km/h", the "HIGH-SPEED CAMERA · ×1/24" tag, and this disclaimer:
   *"Educational illustration — not a scientifically validated prediction of specific injuries."*
3. The comparison grid, the bar chart and the end card from `crash_comparison.mp4` can be reused as they are.
