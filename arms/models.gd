extends RefCounted
## Baked meshes (assets/models, made by tools/) and the one material everything in this module shares.

const DIR := "res://arms/assets/models/"
const CRUDE := {&"crossbow": Vector3(0.05, 0.06, 0.75), &"skillet": Vector3(0.26, 0.045, 0.40), &"bolt_mug": Vector3(0.013, 0.013, 0.52),
	&"battery": Vector3(0.14, 0.06, 0.10), &"hydraulic": Vector3(0.05, 0.05, 0.28), &"carbon": Vector3(0.16, 0.012, 0.22),
	&"wood": Vector3(0.04, 0.04, 0.5), &"antenna": Vector3(0.03, 0.03, 0.4), &"ration": Vector3(0.11, 0.03, 0.06),
	&"twig": Vector3(0.012, 0.012, 0.2), &"wool": Vector3(0.12, 0.05, 0.24)}

static var _mesh := {}
static var _mat: ShaderMaterial


static func mesh(kind: StringName) -> Mesh:
	if _mesh.has(kind):
		return _mesh[kind]
	var path := DIR + String(kind) + ".res"
	var m: Mesh
	if ResourceLoader.exists(path):
		m = load(path)
	else:
		var b := BoxMesh.new()
		b.size = CRUDE.get(kind, Vector3(0.05, 0.04, 0.05))
		m = b
	_mesh[kind] = m
	return m


static func has(kind: StringName) -> bool:
	return _mesh.has(kind) or ResourceLoader.exists(DIR + String(kind) + ".res")


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://arms/shaders/arms.gdshader")
		_textures(_mat)
	return _mat


## The bow bends, so it has its own copy with its own numbers. Same shader, same textures.
static func bow_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://arms/shaders/bow.gdshader")
	_textures(m)
	return m


static func _textures(m: ShaderMaterial) -> void:
	for t: String in ["color", "detail", "print"]:
		var path := "res://arms/assets/surfaces/%s.png" % t
		if ResourceLoader.exists(path):
			m.set_shader_parameter("surface_" + t, load(path))


static func clear_cache() -> void:
	_mesh.clear()
	_mat = null
