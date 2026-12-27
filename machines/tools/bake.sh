#!/usr/bin/env bash
# Rebuilds machines/gen/*.res from tools/models.gd
cd "$(dirname "$0")/../.." && T=120 tools/run.sh --headless --script res://machines/tools/bake.gd 2>&1 | grep -vE "^$|Godot Engine|Jolt|OpenXR"
