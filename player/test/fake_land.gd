extends Node3D
## Stand-in for World: rolling snow, one trunk, a wooden floor, forage. Used by the tests and by player_yard.tscn.

const Body := preload("res://player/body.gd")
var snow := 0.6
var flat := false
var forage: Array[Dictionary] = [{id = 1, kind = &"puolukka", pos = Vector3(0, 0, -0.6), amount = 2}]


func _ready() -> void:
	_box(Vector3(0.36, 8, 0.36), Vector3(3, 4, 0), Defs.L_TRUNK, Color(0.05, 0.045, 0.04), &"wood")
	_box(Vector3(3, 0.3, 3), Vector3(-5, 0.75, 0), Defs.L_WORLD, Color(0.2, 0.15, 0.1), &"wood")
	_box(Vector3(3, 0.1, 5.6), Vector3(10, snow - 1.75 - 0.05, 11.1), Defs.L_WORLD, Color(0.2, 0.15, 0.1), &"wood")       # room
	_box(Vector3(3, 0.1, 3.4), Vector3(10, snow - 0.05, 10), Defs.L_WORLD, Color(0.8, 0.85, 0.9), &"snow")                # roof
	var m := MeshInstance3D.new(); var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in 65:
		for x in 65: st.add_vertex(Vector3(x - 32, ground_height(x - 32, z - 32), z - 32))
	for z in 64:
		for x in 64:
			var a := z * 65 + x
			for i in [a, a + 1, a + 65, a + 1, a + 66, a + 65]: st.add_index(i)
	st.generate_normals(); m.mesh = st.commit()
	var mt := StandardMaterial3D.new(); mt.albedo_color = Color(0.78, 0.82, 0.9); mt.roughness = 1.0; m.material_override = mt; add_child(m)
	for k in 26:
		if k % 26 == 0: continue
		var a := k * 2.4; var r := 4.0 + k * 0.8
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.length() > 4.5: _box(Vector3(0.24, 10, 0.24), Vector3(p.x, ground_height(p.x, p.z) + 4.8, p.z), Defs.L_TRUNK, Color(0.05, 0.045, 0.04), &"wood")


func _box(size: Vector3, at: Vector3, layer: int, col: Color, s: StringName) -> void:
	var b := StaticBody3D.new(); b.collision_layer = layer; b.position = at; b.set_meta(&"surface", s)
	var c := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = size; c.shape = sh; b.add_child(c)
	var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; m.mesh = bm
	var mt := StandardMaterial3D.new(); mt.albedo_color = col; mt.roughness = 1.0; m.material_override = mt; b.add_child(m); add_child(b)


func build() -> void: await get_tree().process_frame
func is_built() -> bool: return true
func ground_height(x: float, z: float) -> float:
	if pit_rect().has_point(Vector2(x, z)): return snow - 2.10
	return snow + (0.0 if flat else 0.5 * sin(x * 0.21) * cos(z * 0.17))
func pit_rect() -> Rect2: return Rect2(8.5, 8.3, 3.0, 5.6)
func soil_height(x: float, z: float) -> float: return ground_height(x, z) - snow
func snow_depth(_x: float, _z: float) -> float: return snow
func surface_at(_p: Vector3) -> StringName: return &"snow"
func canopy(_p: Vector3) -> float: return 0.2
func site(_n: StringName) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, ground_height(0, 0), 0))
func forage_near(p: Vector3, r: float) -> Array:
	return forage.filter(func(f: Dictionary) -> bool: return Vector2(f.pos.x - p.x, f.pos.z - p.z).length() < r).map(func(f: Dictionary) -> Dictionary:
		var g := f.duplicate(); g.pos.y = soil_height(f.pos.x, f.pos.z); return g)
func take_forage(id: int) -> bool:
	for f in forage:
		if f.id == id: forage.erase(f); return true
	return false
