# Silver headbop

Interactive head-bob animation of the uploaded artwork. Open `index.html` in a browser.

- `src.html` is the source; `build.py` embeds `source.jpg`, `mask.png` and `plate.jpg` into it and writes `index.html`.
- `mask.png` is a cutout of the figure; `plate.jpg` is the background with the figure filled in, so only the head and hair move over a still background.
- The WebGL shader nods the head about the neck, bends each hair spike on its own (sway, wind, whip on the beat) and composites it over the plate.
