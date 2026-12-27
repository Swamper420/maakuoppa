#!/usr/bin/env bash
# (Re)import assets and refresh the class cache. Serialised: safe to call from several agents.
cd "$(dirname "$0")/.."; mkdir -p .godot; exec 9>.godot/import.lock; flock 9
WAYLAND_DISPLAY= DISPLAY= timeout 900 godot --headless --import 2>&1 | grep -E "ERROR|SCRIPT|Parse|WARNING: .*res://|error" | head -"${1:-40}"; echo "import done"
