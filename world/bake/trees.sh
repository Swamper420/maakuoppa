#!/usr/bin/env bash
# Rebuilds everything about the trees.   world/bake/trees.sh CACHE_DIR WORK_DIR PYTHON [skip]     skip: keep the branches
set -e; cd "$(dirname "$0")/../.."; mkdir -p "$2"
[[ "${4:-}" == skip ]] || { "$3" -I world/tools/bake_branches.py "$1" world/assets/trees; tools/import.sh; }
T=110 tools/run.sh --script res://world/bake/bake_trees.gd -- --out="$2" 2>&1 | grep -v "get_setting\|hand_track\|Vulkan\|Godot"
"$3" -I world/tools/finish_trees.py "$2" world/assets/trees; tools/import.sh
