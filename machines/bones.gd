extends RefCounted
## The Hunter-Killer's parts and where they sit when it stands to attention. Feet at the origin, facing -Z.
## Every bone's rest pose is a pure translation, so a bone's skin transform is simply Transform3D(B, o - B * REST).

enum {
	PELVIS, CHEST, HEAD, SPIN, ANTENNA, DOOR, DENT,
	THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R,
	UARM_L, FARM_L, HAND_L, UARM_R, FARM_R, HAND_R,
	PROBE, UMB_A, UMB_B, UMB_C,
	KNEE_CYL_L, KNEE_ROD_L, KNEE_CYL_R, KNEE_ROD_R,
	HIP_CYL_L, HIP_ROD_L, HIP_CYL_R, HIP_ROD_R,
	ELB_CYL_L, ELB_ROD_L, ELB_CYL_R, ELB_ROD_R,
	TOE_L, TOE_R, BATTERY, PLATE, OPTIC, COUNT,
}

const HIP_X := 0.115
const HIP_Y := 1.05
const KNEE_Y := 0.57
const ANKLE_Y := 0.11
const THIGH := 0.48
const SHIN := 0.46
const SHOULDER := Vector3(0.245, 0.355, 0.0)   # in the chest's frame
const UARM := 0.30
const FARM := 0.31
const WAIST_UP := 0.11                          # pelvis to chest origin
const NECK_UP := 0.505                          # chest origin to head origin
const DOME := Vector3(0, 0.210, 0.0)               # middle of the lidar, in the head's frame
const OPTIC_X := 0.074                          # the sensors sit wide apart: a long base line for depth
const TOE := Vector3(0, -0.085, -0.115)         # in the foot's frame
const UMB_REST := Vector3(0.115, 0.575, 0.165)  # middle of the bundle, behind the right knee

# ram ends: [bone, point in the standing pose]
const KNEE_RAM_TOP := Vector3(0.052, 0.90, -0.078)     # mirrored for the left; x is outward from the leg's middle
const KNEE_RAM_END := Vector3(0.052, 0.500, -0.070)
const HIP_RAM_TOP := Vector3(0.075, 1.135, 0.105)      # x from the body's middle
const HIP_RAM_END := Vector3(0.0, 0.775, 0.078)
const ELB_RAM_TOP := Vector3(0.0, -0.045, 0.052)       # from the shoulder
const ELB_RAM_END := Vector3(0.0, -0.355, 0.050)

static var REST := _rest()


static func _rest() -> PackedVector3Array:
	var r := PackedVector3Array()
	r.resize(COUNT)
	r[PELVIS] = Vector3(0, HIP_Y, 0)
	r[CHEST] = Vector3(0, HIP_Y + WAIST_UP, 0)
	r[HEAD] = r[CHEST] + Vector3(0, NECK_UP, 0)
	r[SPIN] = r[HEAD] + DOME
	r[ANTENNA] = r[CHEST] + Vector3(-0.135, 0.40, 0.135)
	r[DOOR] = r[CHEST] + Vector3(0.075, 0.21, 0.168)
	r[DENT] = r[HEAD]
	r[BATTERY] = r[CHEST]
	r[PLATE] = r[CHEST]
	r[OPTIC] = r[HEAD]
	for s in 2:
		var x := -1.0 if s == 0 else 1.0
		r[THIGH_L + s * 3] = Vector3(HIP_X * x, HIP_Y, 0)
		r[SHIN_L + s * 3] = Vector3(HIP_X * x, KNEE_Y, 0)
		r[FOOT_L + s * 3] = Vector3(HIP_X * x, ANKLE_Y, 0)
		r[TOE_L + s] = r[FOOT_L + s * 3] + TOE
		var sh := r[CHEST] + Vector3(SHOULDER.x * x, SHOULDER.y, SHOULDER.z)
		r[UARM_L + s * 3] = sh
		r[FARM_L + s * 3] = sh - Vector3(0, UARM, 0)
		r[HAND_L + s * 3] = sh - Vector3(0, UARM + FARM, 0)
		r[KNEE_CYL_L + s * 2] = Vector3((HIP_X + KNEE_RAM_TOP.x) * x, KNEE_RAM_TOP.y, KNEE_RAM_TOP.z)
		r[KNEE_ROD_L + s * 2] = Vector3((HIP_X + KNEE_RAM_END.x) * x, KNEE_RAM_END.y, KNEE_RAM_END.z)
		r[HIP_CYL_L + s * 2] = Vector3(HIP_RAM_TOP.x * x, HIP_RAM_TOP.y, HIP_RAM_TOP.z)
		r[HIP_ROD_L + s * 2] = Vector3(HIP_X * x, HIP_RAM_END.y, HIP_RAM_END.z)
		r[ELB_CYL_L + s * 2] = sh + ELB_RAM_TOP
		r[ELB_ROD_L + s * 2] = sh + ELB_RAM_END
	r[PROBE] = r[HAND_L]
	r[UMB_A] = UMB_REST
	r[UMB_B] = UMB_REST
	r[UMB_C] = UMB_REST
	return r
