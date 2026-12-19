# Head bop studio

An interactive head-bop animation of `tools/source.jpg`. The picture is cut into
layers and rigged on a deformable mesh with bones (like a Live2D or Spine puppet),
so the head nods to a beat, each hair spike flicks on its own and the back bounces.
Nothing is redrawn: the still frame is the original image, pixel for pixel.

Open `index.html` through any static web server, for example:

```
python3 -m http.server 8000 --directory headbop
```

## Controls

- **Rhythm**: tempo, swing, downbeat accent, snap, nod on every beat / half time / double time, tap tempo
- **Head and body**: intensity, head tilt (swaps sides every beat), neck reach, body bounce, body lag, sway, breathing
- **Hair**: hair bounce, spike flick (11 spikes, each on its own spring bone), hair stiffness, aura wind
- **Effects**: camera punch, camera tilt, shake, aura pulse, beat flash, RGB split, impact blur, orb drift, orb glow, rising sparks, color grade (crimson, gold, ice, violet, black and white, or switch every 2 bars)
- **Layers**: show or hide the background, the figure, the rim light and the orbs
- **Sound**: built-in drum beat (phonk, boom bap, house), volume, or load your own song; its tempo and beat grid are detected and the head locks to them
- **Breakdown**: a 7.8 s tour of the rig. The pieces fly apart and snap back, then the mesh, the hair points and the bones are drawn over the moving figure
- Presets (Chill, Groove, Hype, Headbang, Phonk edit, Pure), Surprise me, Hold for original, Show rig, drag the head to pull it
- Keys: Space play, T tap, B sound, R rig, X breakdown, hold O for the original

## Rebuilding the assets

`tools/build_assets.py` makes everything in `assets/` from `tools/source.jpg`
(needs numpy, opencv-python-headless, scipy and pillow). It checks that the layers
recombine to the source exactly:

```
figure.a * figure.rgb + (1 - figure.a) * plate + halo + orbs == source
```

| File | What it holds |
| --- | --- |
| `figure.webp` | the character, with a hard alpha edge |
| `plate.webp` | the background with the character filled in |
| `halo.webp` | the white rim light, added on top |
| `aura.webp` | the glow map that pulses on the beat |
| `orbs.webp` | the floating orbs, packed in an atlas |
| `rig.png` | spine, head and hair-lag weights on the mesh grid |
| `spikes.png` | which hair spike owns each grid point, and how much it bends |
| `parts.png` | the pieces the breakdown pulls apart |
| `rig.json` | bone pivots, spike bones, pieces, orb positions and the drawn mesh |

`tools/model_mask.png` is a cached figure mask from the isnet-anime model; it seeds
the segmentation. The hair spikes are found on the head's outline and checked by hand
(`KEEP` in the script lists the tips).
