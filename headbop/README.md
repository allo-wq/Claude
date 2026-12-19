# Silver headbop

Interactive head-bob animation of the uploaded artwork. Open `index.html` in a browser.

- `src.html` is the source; `build.py` embeds `source.jpg` into it and writes `index.html`.
- The picture is warped live in a WebGL shader (head rotates about the neck, hair tips lag on a spring, body breathes and dips), with a canvas layer for the glowing orbs.
