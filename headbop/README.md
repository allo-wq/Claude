# Head bop studio

An interactive head-bop animation of `tools/source.jpg`. The picture is cut into
layers and rigged on a deformable mesh with bones (like a Live2D or Spine puppet),
so the head nods to a beat, the hair springs and the back bounces. Nothing is
redrawn: the still frame is the original image, pixel for pixel.

Open `index.html` through any static web server, for example:

```
python3 -m http.server 8000 --directory headbop
```

## Controls

- **Rhythm**: tempo, swing, downbeat accent, snap, nod on every beat / half time / double time, tap tempo
- **Head and body**: intensity, neck reach, body bounce, body lag, sway, breathing
- **Hair**: hair bounce, hair stiffness, aura wind
- **Effects**: camera punch, shake, aura pulse, beat flash, RGB split, impact blur, orb drift, orb glow, rising sparks
- **Sound**: built-in drum beat (phonk, boom bap, house), volume, or load your own song; its tempo and beat grid are detected and the head locks to them
- Presets (Chill, Groove, Hype, Headbang, Pure), Surprise me, Hold for original, Show rig, drag the head to pull it
- Keys: Space play, T tap, B sound, R rig, hold O for the original

## Rebuilding the assets

`tools/build_assets.py` makes everything in `assets/` from `tools/source.jpg`
(needs numpy, opencv-python-headless, scipy and pillow). It checks that the layers
recombine to the source exactly:

```
figure.a * figure.rgb + (1 - figure.a) * plate + halo + orbs == source
```

`tools/model_mask.png` is a cached figure mask from the isnet-anime model; it seeds
the segmentation.
