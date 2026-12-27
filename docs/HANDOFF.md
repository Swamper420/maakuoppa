# Project Status & Handoff

Maakuoppa is a **VR-only (OpenXR)** first-person survival game built in Godot 4.7.2 (Mobile renderer, Jolt). All eight modules are integrated and run together in VR and in headless automated tests.

## Completed Systems
* **VR Player Rig (`player/vr_rig.gd`, `player/vr_controller.gd`, `player/vr_actions.gd`)**: OpenXR tracking, room-scale + stick movement, snap/smooth/off turning, physical + button stance (short-press crouch / hold prone), hand tracking, digging/burying, shivering, mittens toggle, physical wrist watch & strap thermometer (`player/watch.gd`), and `player/bot_rig.gd` for headless test automation only.
* **World & Atmosphere (`world/`, `atmosphere/`)**: Kainuu terrain, snow clipmap with tracks/holes, wind/snowfall, moon/searchlight/lidar lighting, and lazy-follow 3D performance overlay (`atmosphere/overlay.gd`).
* **Arms (`arms/`)**: Mättääjä-3000 crossbow (two-handed spanning + assisted hold-to-load), bolts with ceramic/carbon/cell heads, cast-iron skillet, loose items/salvage, and workbench upgrades.
* **Machines (`machines/`)**: Thermal drones, Hunter-Killers, lidar sweeps, track-following, audio/thermal sensing, weak points, alert escalation, and sweep lines.
* **Camp (`camp/`)**: Dugout interior/exterior, hatch, firing slit, workbench, bunk, food tin, stash, journal, and Nights 1–8+ campaign flow with save/load.
* **VR UI (`ui/`)**: Curved OpenXR laser & poke menu panel (~62° FOV), release-to-click buttons, smooth slider dragging, hover highlights, centered title screen, scannable workbench page, field manual with synced cold chart and VR control reference, lazy-follow captions, and forearm `aid/status` readout.
* **Audio (`audio/`)**: Positional SFX, forest ambience, and Directorate voice lines.

## Verification & Testing
```bash
# Headless module & campaign tests (parallel)
bash tests/all.sh

# Verify every setting in core/settings_schema.gd is consumed
bash tests/check_settings.sh

# Targeted UI tests
tools/run.sh --headless --script res://ui/test/compile_test.gd
tools/run.sh --headless --script res://ui/test/panel_test.gd

# Off-screen VR run via simulated Monado OpenXR runtime
tools/monado.sh start
tools/run.sh --vr -- --night=1 --shot=/tmp/night1.png --shot-after=5
```

## Working Here
Read [DESIGN.md](DESIGN.md) and [ARCHITECTURE.md](ARCHITECTURE.md). `tools/run.sh` renders off-screen through `kwin_wayland`; `tools/monado.sh start` provides a simulated OpenXR headset if `~/.cache/maakuoppa-dev/monado` holds a Monado build. Baking scripts under `<module>/tools/` require Python with numpy, scipy, pillow, and soundfile.
