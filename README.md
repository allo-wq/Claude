# IN THIS TOWN... (Blender short)

`in_this_town.py` builds a 20-second vertical (1080×1920, 24 fps) 3D comedy short entirely from code:
a pastel toy town, four blocky avatar characters, five camera shots with cuts, pop-up captions, and a
synthesized soundtrack (music + sound effects). No external assets.

> *"In this town... we NEVER step on the crack."* — *"...except Kevin."*

## Run it

1. Open Blender **4.2+** (developed and tested on 5.x; written to also run in Blender on iPhone/iPad) with a new file.
2. **Scripting** workspace → **Open** → `in_this_town.py` → **Run Script**.
3. Press **Space** to preview in the viewport, or **Render → Render Animation** (Ctrl+F12).
   The MP4 (with audio) lands in an `in_this_town` folder: next to your .blend if saved, otherwise
   in Documents (on iPhone/iPad: the Blender app's Documents folder, usually visible in the Files app).

Headless:

```bash
blender -b -P in_this_town.py -- --render            # full quality
blender -b -P in_this_town.py -- --render --preview  # half-res quick test
blender -b -P in_this_town.py -- --render --cycles   # Cycles instead of EEVEE
```

## Tweak it

Everything you'd want to change is at the top of the script: `TOWN_NAME`, `OUT_DIR`, `PREVIEW`,
`RENDER_ENGINE`, `MAKE_AUDIO`. Captions are in `build_cameras()`, the cast/timing in `main()`.

| Frames  | Shot                                   | Caption                        |
|---------|----------------------------------------|--------------------------------|
| 1–96    | Drone swoop over town                  | IN THIS TOWN...                |
| 97–200  | Everyone hops over the crack           | WE NEVER STEP ON THE CRACK.    |
| 201–272 | Kevin struts in, whistling             | ...EXCEPT KEVIN.               |
| 273–352 | Kevin steps on it. Hole. Stare. Drop.  | —                              |
| 353–480 | Aftermath / manhole surprise           | WE DON'T TALK ABOUT KEVIN. / (HE'S FINE.) |
