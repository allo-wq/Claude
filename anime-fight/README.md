# Storm vs Crust

An original anime-style fight short. Vesk, a storm-caller, against Otto, a baker on his break.

- `src/core.h`, `chars.h`: distance-field maths, fighters, poses, painted materials
- `src/render.h`, `fx.h`: sky, terrain, cel shading, ink lines, effects, post
- `src/shots.h`: the fight, shot by shot
- `src/audio.py`, `titles.py`: synthesised soundtrack, title cards

Build and render (needs g++, numpy, Pillow, ffmpeg):

    mkdir -p work/a work/full && cd work
    python3 ../src/titles.py a && python3 ../src/audio.py snd.wav
    g++ -O3 -march=native -ffast-math -fopenmp -std=c++17 ../src/main.cpp -o r
    ./r a full 1920 1080 1.25 0 1117
    ffmpeg -framerate 24 -i full/f%05d.ppm -i snd.wav -c:v libx264 -crf 16 -pix_fmt yuv420p -c:a aac -shortest out.mp4
