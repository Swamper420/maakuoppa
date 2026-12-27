# Handoff, 2026-12-27

Eight agents built one module each and were stopped mid-work to save tokens. Continue from the files; do not start over.

## Checked at the stop
* All eight modules boot together on desktop, title screen and first 22 s of night 1, with no script or shader errors.
* Module tests pass (`tests/all.sh`; Player's walk test after repairing a half-finished edit in `player/desk_rig.gd`). They cover parts, not a whole night.

## Not checked
* **Nobody has played a night through.** Food, ridge, roof, shot, skillet, wreck and bunk are only covered by Camp's test with fakes.
* Nights 2 to 7, the economy, the look of the dugout, machines and crossbow in the integrated game, the sound of anything, frame rate, exports, CI.

## Missing or broken, most important first
1. **VR: `player/vr_rig.gd` does not exist**, so the game fails with a headset. `player/player.gd:82` loads it; `desk_rig.gd` shows the interface. Base it on
   `godot-vr-steam-frame/player/vr_rig.gd`, which has the real headset fixes. The unused `vr/*`, `ctl/deadzone` and `access/no_shake` settings belong to it.
2. A bot playthrough of night 1 (`Player.bot_input`, `Camp.skip_to`), then nights 2 to 7.
3. `tests/check_settings.sh` fails until the VR rig is there, and so will CI. `game/difficulty` and `gfx/preset` are false alarms: core uses them.
4. `CREDITS.md` is missing in audio, arms, atmosphere, camp, player and ui. **Write them before making the repo public.** Audio's sources are in
   `audio/tools/sources.py` (bigsoundbank.com, noted there as CC0, and US National Park Service); check those licences.
5. Interrupted: Player, the watch glance pose and more visible knitted cuffs. Arms, print atlas not bound on the ski paint, banding in the tar. Camp, first look at the room.
   UI, bowstring in the manual's plate, the cold chart, the loading card. Audio, first working version landed, quality not reviewed. World, place models and near trees.
6. Seen in screenshots: a hard dark vertical edge at the left of the gap in the buried view. Title screen brightness and faint grey text need another look.
7. Budgets are unmeasured in the integrated game (`--bench=6`).

## Working here
[DESIGN.md](DESIGN.md), then [ARCHITECTURE.md](ARCHITECTURE.md). `tools/run.sh` renders off-screen through `kwin_wayland`; `tools/monado.sh start` gives a simulated headset
if `~/.cache/maakuoppa-dev/monado` holds a Monado build. Baking scripts need Python with numpy, scipy, pillow and soundfile.
