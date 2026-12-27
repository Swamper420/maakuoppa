extends Node3D
## Snow at height 0 with a pit in it, as World reports it.
func ground_height(x: float, z: float) -> float: return -2.10 if pit_rect().has_point(Vector2(x, z)) else 0.0
func snow_depth(_x: float, _z: float) -> float: return 0.8
func surface_at(_p: Vector3) -> StringName: return &"snow"
func pit_rect() -> Rect2: return Rect2(-1.5, -1.7, 3.0, 5.6)
