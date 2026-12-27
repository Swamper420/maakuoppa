#!/usr/bin/env bash
# Every module test, headless and in parallel (run.sh limits how many at once). Fails if any fails.
cd "$(dirname "$0")/.."; out=$(mktemp -d); pids=()
for t in */test/*_test.gd tests/*_test.gd; do [[ -f $t ]] || continue
  ( T=${T:-110} tools/run.sh --headless --script "res://$t" >"$out/${t//\//_}.log" 2>&1; echo $? >"$out/${t//\//_}.rc" ) & done; wait
fail=0; for r in "$out"/*.rc; do l=${r%.rc}.log; n=$(grep -cE 'SCRIPT ERROR|Parse Error' "$l")
  if [[ $(<"$r") != 0 || $n != 0 ]]; then fail=1; echo "FAIL $(basename "$l" .log)"; grep -E 'SCRIPT ERROR|Parse Error|FAIL|^ERROR' "$l" | head -8; else echo "ok   $(basename "$l" .log)"; fi; done
echo "logs: $out"; exit $fail
