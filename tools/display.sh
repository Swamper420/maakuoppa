#!/usr/bin/env bash
# Invisible Wayland compositor with the real GPU, so tests never open windows on the desktop. Safe to call repeatedly.
. "$(dirname "$0")/env.sh"; exec 8>"$DEV/display.lock"; flock 8
[[ -S $XDG_RUNTIME_DIR/$GAME_DISPLAY ]] && [[ -f $DEV/kwin.pid ]] && kill -0 "$(cat "$DEV/kwin.pid")" 2>/dev/null && exit 0
env -u DISPLAY -u WAYLAND_DISPLAY setsid nohup bash -c 'echo $$ >"$0"; exec "$@"' "$DEV/kwin.pid" kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts \
  --socket "$GAME_DISPLAY" >"$DEV/kwin.log" 2>&1 8>&- &
for _ in {1..40}; do [[ -S $XDG_RUNTIME_DIR/$GAME_DISPLAY ]] && exit 0; sleep .1; done; echo "no display"; exit 1
