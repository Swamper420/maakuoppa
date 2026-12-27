#!/usr/bin/env bash
# Fails if a settings key is never referenced by a module outside the schema and the settings page.
cd "$(dirname "$0")/.."; bad=0
for k in $(grep -oE '_(b|o|r|i|e|bind|color)\("[a-z]+/[a-z_0-9]+"' core/settings_schema.gd | grep -oE '[a-z]+/[a-z_0-9]+'); do
  hits=$(grep -rlE "\"$k\"" --include=*.gd core/settings.gd core/defs.gd world atmosphere player arms machines camp ui audio 2>/dev/null | grep -v /test/ | tr '\n' ' ')
  if [[ -z $hits ]]; then echo "UNUSED  $k"; bad=$((bad+1)); elif [[ "${1:-}" == -v ]]; then echo "ok $k -> $hits"; fi
done; echo "unused: $bad"; exit $((bad>0))
