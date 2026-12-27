#!/usr/bin/env bash
# world/test/shots.sh OUT_DIR name=cam[;args] ...    several looks, two at a time
cd "$(dirname "$0")/../.."; out=$1; shift; mkdir -p "$out"; n=0
for s in "$@"; do name=${s%%=*}; rest=${s#*=}; cam=${rest%%;*}; more=${rest#*;}; [[ $more == "$rest" ]] && more=
  T=70 tools/run.sh --size ${SIZE:-1280x720} --scene res://world/test/look.tscn -- --cam=$cam --shot="$out/$name.png" --shot-after=${AFTER:-3.5} $more 2>&1 | grep -i "error\|at:.*world/\|built" & n=$((n+1)); ((n%2==0)) && wait; done; wait
