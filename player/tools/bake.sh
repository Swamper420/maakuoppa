#!/usr/bin/env bash
# Rebuilds player/mesh and player/tex. Needs python with numpy scipy scikit-image fast-simplification pillow.
#   PY=python XR=<godot-xr-tools>/hands player/tools/bake.sh [hands body tex]
cd "$(dirname "$0")"; PY=${PY:-python3}; W=${W:-$(mktemp -d)}; what=${*:-hands body tex}
for w in $what; do case $w in
  hands) $PY bake_hands.py "$XR" "$W" ;; body) $PY bake_body.py "$W" ;; tex) $PY bake_tex.py "$XR/textures" ../tex; $PY noise.py ../tex/noise.png ;; esac; done
cp convert.gd ../test/_convert.gd
(cd ../..; godot --headless --path . --script res://player/test/_convert.gd -- "$W" | grep -E "tris|ERROR"); rm -f ../test/_convert.gd ../test/_convert.gd.uid
