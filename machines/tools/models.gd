extends RefCounted
## CRUDE stand-ins, one box per part.
const B := preload("res://machines/bones.gd")
const Forge := preload("res://machines/tools/forge.gd")


func hunter(lod: int) -> ArrayMesh:
	var f := Forge.new()
	f.q = [1.0, 0.6, 0.3][lod]
	f.paint(Color(0.03, 0.03, 0.035), 0.0, 0.5, 1.0)
	var part := func(b: int, c: Vector3, s: Vector3) -> void:
		f.bone = b
		f.box(Transform3D(Basis.IDENTITY, B.REST[b] + c), s)
	part.call(B.PELVIS, Vector3(0, 0.03, 0), Vector3(0.28, 0.16, 0.2))
	part.call(B.CHEST, Vector3(0, 0.22, 0), Vector3(0.36, 0.42, 0.26))
	part.call(B.HEAD, Vector3(0, 0.12, -0.02), Vector3(0.18, 0.18, 0.26))
	part.call(B.SPIN, Vector3(0, 0, 0), Vector3(0.1, 0.1, 0.1))
	part.call(B.ANTENNA, Vector3(0, 0.25, 0), Vector3(0.012, 0.5, 0.012))
	part.call(B.DOOR, Vector3(-0.075, 0.0, 0.01), Vector3(0.15, 0.2, 0.02))
	for s in 2:
		var j := s * 3
		part.call(B.THIGH_L + j, Vector3(0, -0.24, 0), Vector3(0.12, 0.44, 0.13))
		part.call(B.SHIN_L + j, Vector3(0, -0.22, 0), Vector3(0.09, 0.42, 0.10))
		part.call(B.FOOT_L + j, Vector3(0, -0.07, 0), Vector3(0.12, 0.08, 0.24))
		part.call(B.TOE_L + s, Vector3(0, 0, -0.05), Vector3(0.12, 0.04, 0.1))
		part.call(B.UARM_L + j, Vector3(0, -0.15, 0), Vector3(0.08, 0.28, 0.08))
		part.call(B.FARM_L + j, Vector3(0, -0.15, 0), Vector3(0.07, 0.29, 0.07))
		part.call(B.HAND_L + j, Vector3(0, -0.07, 0), Vector3(0.08, 0.14, 0.05))
	for k in 5:
		var x := 0.115 + (k - 2) * 0.022
		f.weigh = func(p: Vector3) -> Array:
			var u := clampf((p.y - 0.575) / 0.17, -1.0, 1.0)
			return [B.UMB_C, B.THIGH_R if u > 0.0 else B.SHIN_R, smoothstep(0.0, 1.0, absf(u))]
		f.paint(Color(0.05, 0.05, 0.05), 0.0, 0.7)
		f.tube([Vector3(x, 0.75, 0.07), Vector3(x, 0.67, 0.15), Vector3(x, 0.575, 0.18), Vector3(x, 0.48, 0.15), Vector3(x, 0.40, 0.06)], 0.011)
	f.weigh = Callable()
	f.bone = B.HEAD
	f.paint(Color(0.5, 0.02, 0.01), 0.0, 0.2, 0.0, 0.0, 1.0)
	for x: float in [-0.045, 0.045]:
		f.lens(B.REST[B.HEAD] + Vector3(x, 0.12, -0.15), Vector3.FORWARD, 0.022, 0.01)
	return f.commit()


func optic_glow() -> ArrayMesh:
	return _quads([Vector3(-0.045, 0.12, -0.165), Vector3(0.045, 0.12, -0.165)])


func lamp_glow() -> ArrayMesh:
	return _quads([Vector3(0, 0, -0.10)])


## Quads that the shader turns to the eye. VERTEX is the lamp, UV the corner.
func _quads(at: Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var ix := PackedInt32Array()
	for p: Vector3 in at:
		var f := v.size()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(p); uv.append(c)
		ix.append_array([f, f + 1, f + 2, f, f + 2, f + 3])
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## bones: 0 body, 1 gimbal yaw, 2 camera pitch, 3..8 rotors
func drone(lod: int) -> ArrayMesh:
	var f := Forge.new()
	f.q = [1.0, 0.4][lod]
	f.paint(Color(0.42, 0.42, 0.41), 0.8, 0.45)
	f.bone = 0
	f.box(Transform3D.IDENTITY, Vector3(0.3, 0.12, 0.4))
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var d := Vector3(sin(a), 0, cos(a))
		f.bone = 0
		f.tube([d * 0.1, d * 0.37], 0.014)
		f.bone = 3 + i
		f.box(Transform3D(Basis.IDENTITY, d * 0.37 + Vector3.UP * 0.05), Vector3(0.34, 0.006, 0.03), 0.001)
	f.bone = 2
	f.box(Transform3D(Basis.IDENTITY, Vector3(0, -0.14, -0.05)), Vector3(0.12, 0.1, 0.14))
	return f.commit()


func rotor_blur() -> ArrayMesh:
	var f := Forge.new()
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var c := Vector3(sin(a), 0, cos(a)) * 0.37 + Vector3.UP * 0.055
		f.bone = 3 + i
		var n := f._v.size()
		for k in 21:
			var t := TAU * k / 20.0
			f._add(c + Vector3(cos(t), 0, sin(t)) * 0.178 if k > 0 else c, Vector3.UP, Vector2(cos(t), sin(t)) if k > 0 else Vector2.ZERO)
		for k in 20:
			f._i.append_array([n, n + 1 + k, n + 1 + (k + 1) % 20])
	return f.commit()
