# Sourced by the other tools. Everything here is per machine and overridable.
: "${XDG_CACHE_HOME:=$HOME/.cache}"
DEV=${MAAKUOPPA_DEV:-$XDG_CACHE_HOME/maakuoppa-dev}; mkdir -p "$DEV"
GAME_DISPLAY=${GAME_DISPLAY:-wayland-maakuoppa}
MONADO=${MONADO:-$DEV/monado}       # build tree of Monado, for tools/monado.sh and run.sh --vr
