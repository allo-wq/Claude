#!/bin/sh
# Combine the parts into the single script you run inside Blender.
cd "$(dirname "$0")"
{ echo '# Robot boxing fight - paste into Blender Text Editor and press Run Script.'
  echo '# Deletes everything in the current scene first.'
  cat fighters.py scene.py main.py finish.py; } > ../fight_animation.py
