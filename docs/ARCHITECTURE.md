# Architecture and module contract

Godot 4.7.2, GDScript, **Mobile renderer**, Jolt, OpenXR. Single player, **VR-only (OpenXR)**; headless automated tests drive the same simulation through `player/bot_rig.gd`.
Read [DESIGN.md](DESIGN.md) first. It decides arguments.

## Modules: one directory, one owner

| Node | `Game.…` | Dir | Owns |
| --- | --- | --- | --- |
| World | `world` | `world/` | Land, forest, lake, sites, rocks, forage, trunk collision, paths, cover and sight queries |
| Atmosphere | `atmosphere` | `atmosphere/` | Sky, moon, fog, wind, snowfall, snow surface shader, tracks and holes in the snow, all `gfx/*` and `perf/*` render settings |
| Player | `player` | `player/` | VR rig (`vr_rig.gd`), headless test rig (`bot_rig.gd`), hands, wrist watch (`watch.gd`), stance, movement, digging, burying, eating, body simulation, carrying |
| Arms | `arms` | `arms/` | Mättääjä-3000, bolts, skillet, all loose items and salvage, upgrades |
| Machines | `machines` | `machines/` | Drones, Hunter-Killers, senses, alert, damage, wrecks |
| Camp | `camp` | `camp/` | Dugout (outside and in), hatch, slit, bench, stash, nights, tasks, save |
| UI | `ui` | `ui/` | Curved VR menus (`main`, `pause`, `settings`, `manual`, `credits`, `report`, `notebook`, `loading`, `bench`), notebook pages, captions, prompts, wrist status readout |
| Audio | `audio` | `audio/` | Every sound and voice |

`core/`, `tests/`, `tools/`, `docs/`, `project.godot` belong to the integrator. **Do not edit outside your directory.** If the contract
is wrong or lacks something, work around it and report it. Other modules are reached only through `Game.<module>`, duck typed, guarded with
`Game.ask(module, &"method", [args], fallback)` or `has_method()`: any of them may be a stub (`Node3D` with no script). Never preload another
module's files. Prefix `class_name`s with your module's name, or better, use `const X := preload(...)`.

Shared bases in core that everyone may use: `Defs`, `Item`, `Handle`, `Grab` (read them, they are short), `Events`, `Settings`.

## Rules

* 1 unit = 1 m, −Z forward, +Y up, north is −Z. Temperatures in °C, energy in kcal, time in seconds unless named otherwise.
* `ground_height` is the top of the snow. Feet sink: standing height is chosen by Player.
* Everything pauses through `SceneTree.paused`. Menus run with `PROCESS_MODE_ALWAYS`.
* Nothing may depend on frame rate. Nothing may break when `Game.xr_active` is false or the display is headless.
* Emit an `Events` signal only if you own the fact. See `core/events.gd` for every signal and its payload.
* Settings are live: `Settings.watch(key, self, callback)`. Every key you are assigned must do what its text says.

## API

Implement yours exactly. You may add more.

```gdscript
# ---------------------------------------------------------------- World
build() -> void                       # awaitable, once at boot, spread over frames; map is fixed (one seed)
is_built() -> bool
ground_height(x, z) -> float          # top of undisturbed snow
soil_height(x, z) -> float            # under the snow
snow_depth(x, z) -> float             # 0 on bare rock .. 1.4 in drifts, before digging
surface_at(pos: Vector3) -> StringName        # "snow|crust|ice|wood|rock|moss"
site(name: StringName) -> Transform3D         # Defs.SITES; level, -Z is the front
canopy(pos: Vector3) -> float                 # 0 open sky .. 1 dense spruce overhead (hides heat, stops snowfall)
sight(from: Vector3, to: Vector3) -> float    # 0 blocked .. 1 clear: terrain, trunks, rocks, buildings block; foliage dims
forage_near(pos: Vector3, radius: float) -> Array[Dictionary]   # {id, kind, pos (on the soil), amount}; hidden until dug
take_forage(id: int) -> bool ;  reset_forage(night: int)        # regrows elsewhere each night, deterministic per night
path(from: Vector3, to: Vector3) -> PackedVector3Array          # walkable for a 1 m wide biped, < 1 ms typical
random_point(near: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3   # walkable
snow_material() -> ShaderMaterial     # the one Atmosphere made, if there; World puts it on the land
ground_data(x, z) -> Color            # the snow vertex colour at any point, same meaning as Atmosphere.snow_material
ground_maps() -> Dictionary           # {height: ImageTexture RF (metres), color: ImageTexture RGBA8 (linear), origin: Vector2, cell: 1.0}
map_image() -> Image                  # 512², north up, whole playable area: R relief and contours (1 = bare paper), G forest, B lake.
trees_near(pos, radius) -> PackedVector3Array
walkable(pos) -> bool ;  on_lake(pos) -> bool ;  pit_rect()      # outer edge of the lowered land at the dugout, see below
mast_cabinet_points() / depot_cradles() -> Array[Transform3D] ;  repair_sites()      # everything breakable whole again
lay_trails() ;  blazes()                 # old footprints and animal tracks of a night ; axe cuts on the pines that mark the ways
depot_cabinet() -> Node3D ;  uplink_anchor(i) -> Node3D ;  uplink_anchors_left() -> int ;  signal depot_cut ;  signal uplink_fell

# ---------------------------------------------------------------- Atmosphere
set_weather(cfg: Dictionary, seconds := 0.0)  # {temperature, snowfall 0..1, wind 0..1, fog 0..1, cloud 0..1, moon 0..1}
temperature() -> float ;  snowfall() -> float ;  wind_at(pos: Vector3) -> Vector3
snow_material() -> ShaderMaterial             # vertex COLOR: r snow depth/1.4, g forest-floor litter, b sky lost (0 open .. 1 covered), a crust/ice
stamp(pos, radius, depth, dir := Vector3.ZERO)        # presses snow down: feet, bodies, bolts, machines
dig(pos, radius, depth) -> float                      # removes snow, returns depth now missing there
hole_depth(pos: Vector3) -> float                     # how much is missing at this point (dug or pressed)
add_track(pos, dir, weight, who: StringName)          # who "pekka|machine"; logical track, kept regardless of gfx settings
tracks_near(pos, radius, who := &"pekka") -> Array[Dictionary]  # {pos, dir, age, strength 0..1}, strength fades with snowfall
clear_tracks()
set_hour(h) ;  pile(pos, radius, height)              # clock 20..30 every frame; snow heaped up, for burying
powder(pos, dir, amount) ;  sift(pos, seconds) ;  steam(pos_or_node, dir, seconds, dark := false)   # dir carries the speed
add_searchlight(node, half_angle, range) / remove_searchlight(node) ;  lidar_fan(node, on, half_angle, range)   # radians, along -Z
light_at(pos: Vector3) -> float                       # 0 dark .. 1 in a searchlight; for hands, fear and lidar-free sight

# ---------------------------------------------------------------- Player (Pekka)
var stance: int ; var velocity: Vector3 ; var alive: bool ; var in_dugout: bool   # Camp sets in_dugout
var body: RefCounted                  # {core, energy, sweat, wet_hands, exertion, frost: Dictionary part->stage, ...}
place(xf: Transform3D, stance := Defs.Stance.STAND)   # teleport, facing -Z of xf
camera() -> Camera3D ;  head_position() / chest_position() / feet_position() -> Vector3 ;  look_dir() -> Vector3
hand_transform(i) -> Transform3D      # palm, see Item for the frame
held(i) -> Node3D ;  give(item: Item, hand := -1) -> bool ;  drop(i) ;  stow(item) -> bool
carried() -> Array[Item]              # on the body, stowed and held
strip() -> Array[Item]                # take everything off him (night over)
heat_signature() -> float             # 0 like the snow .. 1 a running man in the open; includes burial, clothing, exertion, breath.
                                      # Not canopy and not distance: those are the sensor's business
noise_level() -> float                # current continuous noise radius in metres (breath, teeth)
buried() -> float ;  twig() -> bool   # twig in the mouth
stillness() -> float                  # 0 moving .. 1 motionless for 2 s
hurt(amount: float, kind: StringName, from: Vector3)
pinned(by: Node3D) / unpinned()       # a unit holds him; Player shows it and lets him strike
warm(watts: float, seconds: float)    # bed-warmer, dugout
haptic(hand, strength, seconds)
set_control(on: bool)                 # during fades and the end of a night
calibrate_height() -> bool            # "I am standing straight": fits the eyes to vr/player_height. False, and nothing changed, if he plainly does not
save_state() -> Dictionary ;  load_state(d)

# ---------------------------------------------------------------- Arms
crossbow() -> Item ;  skillet() -> Item
spawn_item(kind: StringName, xf: Transform3D, opts := {}) -> Item    # pooled; berries, moss, salvage, bolts, twig, lighter…
remove_item(item)  ;  clear_loose()
bolts() -> Dictionary                 # head -> count in the quiver ;  add_bolts(head, n) ;  quiver_size() -> int
upgrades() -> Array[Dictionary]       # {id, name, text, cost: {kind: n}, tier, needs: id or &"", installed: bool, where: "bow|dugout|body"}
install(id: StringName) -> bool       # does not take payment, Camp does ;  has_upgrade(id) -> bool
save_state() / load_state(d)
# A collider hit by a bolt or skillet: call on_hit(info) on it, or on the Node in its meta "hit_owner". Meta "zone" names the part,
# meta "surface" the material. info: {by: "bolt|skillet", zone, pos, normal, dir, speed, energy (J), head, pierce, stun}
# on_hit returns {stop: bool, stick: bool, broke: bool, surface: StringName}

# ---------------------------------------------------------------- Machines
spawn(kind: StringName, pos: Vector3, opts := {}) -> Node3D   # "drone|hunter|sentry"; opts.route: PackedVector3Array, opts.script: bool
clear() ;  all() -> Array[Node3D] ;  count(kind := &"") -> int
alert() -> int ;  set_alert(level, why := &"")
order(machine, what: StringName, args := {})   # "goto {pos}", "patrol {route}", "stand_on_roof {pos, seconds}", "leave", "search {pos, radius}", "line {from, to}"
threat() -> float                     # 0..1 how close to being found, for audio
warm_up() -> void                     # awaitable; compile shaders and particles while loading
# machine node: kind, state: StringName, alive: bool, downed: bool, suspicion 0..1, global_position at the feet (drone: body)
#   states  drone: patrol, scan, suspicious, track, falling, dead   hunter: patrol, follow, suspicious, search, attack, pin, down, dead

# ---------------------------------------------------------------- Camp
start_night(n: int) -> void           # awaitable; loads, places everything, sets Game.state
end_night(result: Dictionary) ;  next_night() ;  retry_night() ;  quit_to_menu()
new_campaign() ;  has_save() -> bool ;  continue_campaign()
night() -> int ;  clock() -> float    # hours, 20.0 .. 30.0 ;  night_info(n) -> {name, gloss, weather, ...}
objective() -> Dictionary             # {id, type, label, text, done, progress, goal, site, night, state: "1 of 3", where: "The dugout, 140 m south-west",
                                      #  pos: Vector3 (INF: nowhere to go), how: the next step in words}
task_list() / extra_list() -> Array[Dictionary]       # {id, label, text, state, done, skipped, now}; extras are optional
supper() -> Dictionary                # {eaten, needed, hours}: food of this night and hours to 06:00
                                      # Events.objective_changed carries objective(); done = true: the one just finished, extra = true: an optional find.
                                      # Events.wrist_read: he has looked at the watch long enough to have read it.
                                      # camp/guide.gd chooses the next step and its words; tested by camp/test/guide_test.gd
stash() -> Dictionary                 # kind -> count ;  buy(upgrade_id) -> bool   # pays from the stash and installs
tally() -> Dictionary                 # campaign totals ;  journal() -> Array[Dictionary]   # {night, text} written so far
inside(pos: Vector3) -> bool          # is a point inside the dugout
sealed() -> float                     # 0 hatch or shutter wide open .. 1 shut; how well it hides heat, light and sound
hatch_node() / slit_node() -> Node3D

# ---------------------------------------------------------------- UI
open_menu(page := "main", args := {}) ;  close() ;  is_open() -> bool   # pages: main, pause, settings, manual, credits, report, notebook, loading, bench
open_notebook(page := "") ;  notebook_page(name, size: Vector2i) -> Control   # Camp shows it on the real notebook
control(role: StringName) -> String   # name of the button for "weapon", "food" or "stance" on the controllers in use, for written instructions
card_up() -> bool                     # the card of the night is still being read
night_report(result: Dictionary)      # after a night; calls Camp.next_night / retry_night / quit_to_menu

# ---------------------------------------------------------------- Audio
play(sound: StringName, pos: Vector3, volume_db := 0.0, pitch := 1.0) ;  play_ui(sound: StringName)
speak(line: StringName, source: Node3D) -> float     # Directorate line; seconds until it is over, any wait included, 0 if it will not be said. Emits Events.caption itself
speaking(source: Node3D = null) -> float             # seconds left of what this machine (or any) is saying; lines differ in length by language
line_text(line: StringName) -> String
```

### Flow
`main.gd` boots the modules, awaits `World.build()`, sets `MENU`. In MENU the player stands at site `menu` with no weapon and UI opens the main
page. `Camp.start_night(n)` sets `LOADING`, fades, places everything, sets `PLAYING`. Camp sets `DEAD` or `NIGHT_END` and calls
`UI.night_report`. `--night=N` on the command line starts night N directly.

### Numbers that several modules share
Rough, tuned later in one place each: heat signature × (1 − 0.75·canopy) at 25 m gives a drone certainty in about 2.5 s when it is 0.6, never
when it is under 0.12. A walking man is heard at 9 m in snow, crawling 3 m, running 22 m, digging 7 m, shivering 5 m, the bow 35 m, skillet on metal 60 m.
Hunter-Killers walk 1.3 m/s, 1.7 when following, run 3.4. Pekka walks 1.5, runs 3.6, crouches 0.9, crawls 0.5 m/s, all slower in deep snow.
Bolt: 60 g at 46 m/s with the first bow, 62 m/s fully upgraded. Snow stops it in 0.6 m.

### Who draws the ground
World draws the land on a 1 m grid with vertices on whole metres, each cell split along the diagonal from (x, z) to (x+1, z+1). `ground_height`
interpolates exactly those triangles, so it matches the drawn full-detail land within 1 cm. Coarser rings are allowed only beyond 40 m from the camera.
World does **not** build a dense patch. Atmosphere draws that itself: a clipmap (about 5 cm cells) around the camera that takes its base from
`ground_maps()` and displaces holes and tracks, and its `snow_material()` opens the matching gap in World's land. Atmosphere hides the patch and closes the gap
where it is not needed. Collision stays World's undisturbed height; whoever stands in a hole subtracts `hole_depth`.

### Shader globals
Declared in `project.godot` (integrator only; ask). `atmo_wind` vec4: `.x` = wind direction world X, `.y` = wind direction world **Z**, `.z` = speed in m/s, `.w` = scroll distance in metres. Use it for branches.
`lidar_a`, `lidar_b` mat4: written by Atmosphere, read only through `res://atmosphere/lidar.gdshaderinc`.
Solid surfaces outdoors (trunks, rocks, buildings, dugout roof, wrecks) show the lidar grid: `#include "res://atmosphere/lidar.gdshaderinc"`, then
`EMISSION += lidar_glow(world_position, world_normal);` in `fragment()` only.

### Light levels
The Mobile renderer keeps light in 10 bits, clamped at 2.0, tone mapped with AgX at exposure 0.85. In linear light snow is about 0.15 under cloud, 0.3 to 0.4 in
moonlight, 1 to 2 in a searchlight; lamp faces 1 to 2. Unshaded paper and panels want 0.3 to 0.5. Judge brightness only with Atmosphere loaded. Ambient light
is not darkened in the dugout, so materials in there carry their own occlusion.

### Marks in the snow
Atmosphere draws none by itself. Whoever lands a foot, bolt, item or body calls `stamp()` and `powder()`, and machines and Pekka also `add_track()`.

### Dugout geometry
Site `dugout` is level ground; origin above the middle of the room, −Z is where the slit looks. World lowers its land under
`Defs.PIT_HALF` plus `Defs.PIT_RAMP` at +Z (with 0.3 m margin, floor 0.20 m below the room's floor) in mesh, collision and `ground_height`, keeps
trees 3 m away and 14 m clear and flat in front of the slit. In site coordinates the land is fully down (2.10 m) for |x| <= 2, z -2..4 and level again at |x| = 3, z = -3 and z = 5. Camp covers all of that
opening with solid ground flush with the land, also the metre in front of the slit. Inside it `ground_height` is the pit floor, so use a ray on
`Defs.L_WORLD` for anything that stands or falls there; `path()` crosses it at roof level. Camp builds everything in it: walls, floor, ramp (at most 42°), roof with snow on top flush with
the land, and all collision. All numbers are in `camp/plan.gd`: floor at -1.90, 2.22 m under the poles at the back and 2.42 m at the slit, 2.17 m under the
beam, firing step 0.37 m, ramp 38° to z = 4.1, mound 0.7 to 0.85 m high. The roof boxes match the drawn poles, because `player/vr_rig.gd` keeps the
eyes 0.12 m from everything on `Defs.L_SOLID` (and `Defs.L_HEAD`, which stops only his head: the slit). After changing plan.gd run `camp/tools/bake.gd` and
`camp/test/headroom_test.gd`. Machines find the roof with a downward ray on `Defs.L_WORLD`, as they do for all ground close to them.

## Budget
90 Hz stereo on a Steam Frame (Snapdragon 8 Gen 3) at its preset. Whole frame: **≤ 150 draw calls, ≤ 400 k triangles, ≤ 3 ms GDScript, no
node or material created per shot, step or stroke**. Pool everything. MultiMesh for anything repeated.
* No screen/depth texture reads, no SSAO/SSR/SDFGI/volumetric fog, no full-screen quads apart from the vignette and only while it shows.
* One moon with shadows; at most one searchlight spot with shadows; other lights shadowless, at most 4 alive.
* All shaders are correct in multiview. Nothing that faces the camera rolls with the head.
* Night, but readable: the player must be able to tell trunk from gap at 15 m under a clouded moon.

## Look
A photograph taken in the forest at night. Snow is the only light source that matters: moonlight through cloud, blue-grey, low contrast, black spruces.
Against it only two colours exist: the machines' blue-white light and red optics, and the small warm things that are Pekka's. Real scanned
surfaces, real dimensions, wear on everything. No emission without a lamp in it, no floating icons, rings, arrows or numbers.

## Assets
CC0 or attribution only, listed in `<module>/CREDITS.md` with source and licence. Bakes are committed, sources are not; the script that bakes goes in
`<module>/tools/` (with a `.gdignore`). VRAM-compressed power-of-two textures, 512–1024 px, whole game under 150 MB.

## Working off-screen
Never open a window on the user's desktop.
* `tools/import.sh` after adding assets or a `class_name`.
* `tools/run.sh [--headless|--vr] [--scene res://…|--script res://…] [--size WxH] -- [args]`, `T=seconds` for the timeout. It allows three instances at once
  over all agents, so keep runs short.
* Args: `--shot=/abs.png --shot-after=5 [--shots=N --shot-every=s]`, `--cam=x,y,z,yaw,pitch[,fov]` or `--cam=site:x,y,z,yaw,pitch`, `--bench=6`,
  `--quit-after=s`, `--night=N`, `--skip=audio,ui` (stub modules), `--set=gfx/msaa:2;audio/master:0`.
* **Look at your screenshots** with the Read tool, criticise them hard, iterate.
* Tests: `<module>/test/*_test.gd`, `extends SceneTree`, headless, exit code 1 on failure, each under 30 s. `tests/` is for the integrator.
* This machine: 8 threads, integrated GPU, 14 GB shared by all. Never kill processes you did not start. GPU times are noisy, draw calls are not.
