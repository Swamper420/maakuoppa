extends Node3D
## Module World: the public face. Contract in docs/ARCHITECTURE.md. The work is done in land.gd (heights, snow), forest.gd (trees),
## nav.gd (paths and sight), scatter.gd (boulders, stumps, shrubs), forage.gd and places.gd (everything people and machines built).

signal uplink_fell()
signal depot_cut()

const Land := preload("land.gd")
const Forest := preload("forest.gd")
const Nav := preload("nav.gd")
const Scatter := preload("scatter.gd")
const Forage := preload("forage.gd")
const Places := preload("places.gd")
const Sites := preload("sites.gd")
const Pencil := preload("pencil.gd")

var land := Land.new()
var forest := Forest.new()
var nav := Nav.new()
var scatter := Scatter.new()
var forage := Forage.new()
var places := Places.new()
var sites := Sites.new()
var _sites := {}
var _pit := Rect2()                # the lowered land of the dugout, world x and z
var _pit_floor := 0.0
var _built := false
var _map: Image
var _map_job := -1


func _init() -> void:
	# Heights, sites and cover answer from the first moment, before build().
	var data: Resource = load("res://world/data/land.res")
	land.load_from(data)
	forest.load_from(data)
	forage.load_from(data)
	scatter.load_from(data)
	var info: Dictionary = data.get_meta("info")
	for name: String in info.sites:
		var s: Array = info.sites[name]
		_sites[StringName(name)] = Transform3D(Basis(Vector3.UP, deg_to_rad(s[3])), Vector3(s[0], s[1], s[2]))
	_pit_floor = info.pit_floor
	var dug: Vector3 = _sites[&"dugout"].origin
	_pit = Rect2(dug.x - 3, dug.z - 3, 6, 8)
	set_meta("outer", data.get_meta("outer"))
	nav.land = land
	nav.forest = forest
	scatter.land = land
	scatter.nav = nav
	scatter.forest = forest
	scatter.forage = forage
	places.world = self
	sites.world = self
	for part: Node in [land, forest, scatter, places, sites]:
		part.name = {land: "Land", forest: "Forest", scatter: "Scatter", places: "Places", sites: "Sites"}[part]
		add_child(part)
	places.uplink_fell.connect(uplink_fell.emit)
	places.depot_cut.connect(depot_cut.emit)


func build() -> void:
	if _built:
		return
	var began := Time.get_ticks_msec()
	await land.build(snow_material())
	await places.build()
	await sites.build()
	await scatter.build()
	var job := WorkerThreadPool.add_task(nav.build.bind(_pit))
	await forest.build(get_meta("outer"))
	remove_meta("outer")
	while not WorkerThreadPool.is_task_completed(job):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(job)
	sites.blaze()
	reset_forage(1)
	_map_job = WorkerThreadPool.add_task(func() -> void: _map = Pencil.draw(self))
	_built = true
	lay_trails()
	print("world built in %d ms: %d trees" % [Time.get_ticks_msec() - began, forest.count])


func is_built() -> bool:
	return _built


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and _built:
		var eye := camera.global_position
		land.follow(eye)
		forest.follow(eye)
		scatter.follow(eye)
		places.follow(eye)


func _exit_tree() -> void:
	if _map_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_map_job)
		_map_job = -1


# ---------------------------------------------------------------- ground

func ground_height(x: float, z: float) -> float:
	return land.height(x, z)


func soil_height(x: float, z: float) -> float:
	return land.height(x, z) - land.snow(x, z)


func snow_depth(x: float, z: float) -> float:
	return land.snow(x, z)


func ground_maps() -> Dictionary:
	return land.maps()


## The vertex colour of the snow at a point: depth / 1.4, litter, lost sky, crust.
func ground_data(x: float, z: float) -> Color:
	return land.tint(x, z)


func snow_material() -> ShaderMaterial:
	return Game.ask(Game.atmosphere, &"snow_material") as ShaderMaterial


func surface_at(pos: Vector3) -> StringName:
	var under := places.floor_under(pos)
	if under != &"":
		return under
	if nav.boulder_at(pos):
		return &"rock" if land.snow(pos.x, pos.z) < .35 else &"snow"
	var snow := land.snow(pos.x, pos.z)
	if land.on_lake(pos.x, pos.z):
		return &"ice" if snow < .05 else &"crust"
	if snow < .10:
		return &"moss"
	return &"crust" if land.tint(pos.x, pos.z).a > .34 else &"snow"


func canopy(pos: Vector3) -> float:
	if nav.roofed(pos):
		return 1.0
	# Above the crowns there is nothing left overhead.
	var up := pos.y - land.height(pos.x, pos.z)
	return land.cover(pos.x, pos.z) * clampf(1.4 - up / 12.0, 0, 1)


func sight(from: Vector3, to: Vector3) -> float:
	return nav.sight(from, to)


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return nav.path(from, to)


func random_point(near: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3:
	return nav.random_point(near, radius, rng)


func walkable(pos: Vector3) -> bool:
	return nav.walkable(pos.x, pos.z)


func trees_near(pos: Vector3, radius: float) -> PackedVector3Array:
	return forest.near(pos, radius)


func on_lake(pos: Vector3) -> bool:
	return land.on_lake(pos.x, pos.z)


# ---------------------------------------------------------------- places

## Presses the old trails (his own way out, moose, hares, a fox, the walkers' ring) into snow that has just been cleared.
func lay_trails() -> void:
	if _built:
		sites.lay_trails()


## Old axe marks on trunks beside the ways from home: one cut to the cabin, the bog and the start, two to the stand and the yard, three to the mast.
func blazes() -> PackedVector3Array:
	return sites.blazes


func site(name: StringName) -> Transform3D:
	return _sites.get(name, Transform3D.IDENTITY)


## World x and z of the land lowered for the dugout: level to 1 m inside this rectangle, whole land at its edge.
func pit_rect() -> Rect2:
	return _pit


func mast_cabinet_points() -> Array[Transform3D]:
	return places.mast_cabinet_points()


func uplink_anchor(i: int) -> Node3D:
	return places.uplink_anchor(i)


func uplink_anchors_left() -> int:
	return places.uplink_anchors_left()


func depot_cabinet() -> Node3D:
	return places.depot_cabinet()


## Where drones sit: four cradles, -Z is the way they leave.
func depot_cradles() -> Array[Transform3D]:
	return places.cradles


func repair_sites() -> void:
	places.repair()


# ---------------------------------------------------------------- forage and map

func forage_near(pos: Vector3, radius: float) -> Array[Dictionary]:
	return forage.near(pos, radius)


func take_forage(id: int) -> bool:
	if not forage.take(id):
		return false
	scatter.bare(id)
	return true


func reset_forage(night: int) -> void:
	var start := site(&"start")
	var patch := start * Vector3(0, 0, -0.6)
	patch.y = soil_height(patch.x, patch.z)
	forage.reset(night, start.origin, site(&"dugout").origin, patch)
	scatter.dress()


func map_image() -> Image:
	if _map_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_map_job)
		_map_job = -1
	if _map == null:
		_map = Pencil.draw(self)
	return _map
