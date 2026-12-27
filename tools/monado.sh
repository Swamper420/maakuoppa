#!/usr/bin/env bash
# Simulated OpenXR headset and controllers with a null compositor.   start | stop
. "$(dirname "$0")/env.sh"
case "$1" in
 start) [[ -f $DEV/monado.pid ]] && kill -0 "$(cat "$DEV/monado.pid")" 2>/dev/null && { echo running; exit 0; }
   export XRT_COMPOSITOR_NULL=1 P_OVERRIDE_ACTIVE_CONFIG= SIMULATED_ENABLE=1 SIMULATED_LEFT=${LEFT:-wmr} SIMULATED_RIGHT=${RIGHT:-wmr}
   [ -p "$DEV/monado.in" ] || mkfifo "$DEV/monado.in"
   setsid nohup bash -c 'echo $$ >"$0"; exec "$@"' "$DEV/monado.pid" "$MONADO/src/xrt/targets/service/monado-service" <>"$DEV/monado.in" >"$DEV/monado.log" 2>&1 &
   sleep 2; tail -3 "$DEV/monado.log";;
 stop) kill "$(cat "$DEV/monado.pid")"; rm "$DEV/monado.pid";;
esac
