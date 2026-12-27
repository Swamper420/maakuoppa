#!/usr/bin/env bash
# Runs the game off-screen on the real GPU. At most 3 instances at once on this machine; others wait their turn.
#   tools/run.sh [--headless|--vr|--scene res://x.tscn|--script res://x.gd|--size WxH] -- --user-args      T=seconds: timeout
# --headless: logic only, no GPU.  --vr: simulated OpenXR headset (needs tools/monado.sh start; one at a time)
cd "$(dirname "$0")/.."; . tools/env.sh
engine=(--display-driver wayland --xr-mode off); extra=(); size=1280x720; vr=0; gpu=1
while [[ $# -gt 0 && "$1" != "--" ]]; do case "$1" in
  --headless) engine=(--headless --xr-mode off); gpu=0;; --vr) vr=1; engine=(--display-driver wayland --xr-mode on);;
  --scene) extra+=("$2"); shift;; --script) extra+=(--script "$2"); shift;; --size) size=$2; shift;; *) extra+=("$1");; esac; shift; done
[[ "${1:-}" == "--" ]] && shift
[[ $gpu == 1 ]] && { tools/display.sh || exit 1; }
if [[ $vr == 1 ]]; then export XR_RUNTIME_JSON=$MONADO/openxr_monado-dev.json; exec 7>"$DEV/vr.lock"; flock 7; else set -- --flat "$@"; fi
while :; do for i in 1 2 3; do exec 6>"$DEV/slot$i.lock"; flock -n 6 && break 2; done; sleep .3; done
export WAYLAND_DISPLAY=$GAME_DISPLAY DISPLAY=
timeout "${T:-90}" godot "${engine[@]}" --audio-driver Dummy --resolution "$size" "${extra[@]}" -- --fresh-settings "$@"
