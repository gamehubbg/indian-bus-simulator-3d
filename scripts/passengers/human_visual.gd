extends Node3D

## Procedural low-poly Indian person (~1.68 m tall) facing LOCAL -Z.
## BodyPivot stays at the owner origin in both standing & sitting poses:
##  - standing: owner origin is ground under feet (shoes bottom ~ y = 0.0)
##  - sitting:  owner origin is the seat cushion surface (hips at y = 0.0,
##              shins/feet reach ~ y = -0.45, head top ~ y = +0.80)
## BodyOffset shifts the standing-height geometry down by hip height when sitting.

var BodyPivot: Node3D = null
var BodyOffset: Node3D = null
var HeadPivot: Node3D = null
var LegLPivot: Node3D = null
var LegRPivot: Node3D = null
var KneeLPivot: Node3D = null
var KneeRPivot: Node3D = null
var ArmLPivot: Node3D = null
var ArmRPivot: Node3D = null

var _is_sitting: bool = false
var _is_moving: bool = false
var _walk_phase: float = 0.0
var _idle_phase: float = 0.0
var _arm_mode: String = "normal"
var _role: String = "passenger"
var _seed_val: int = 0

var _arm_l_target_x: float = 0.0
var _arm_r_target_x: float = 0.0
var _arm_l_target_z: float = 0.0
var _arm_r_target_z: float = 0.0
var _leg_l_target: float = 0.0
var _leg_r_target: float = 0.0
var _knee_l_target: float = 0.0
var _knee_r_target: float = 0.0
var _body_bob: float = 0.0
var _head_sway: float = 0.0
var _seat_blend: float = 0.0

var _ticket_mesh: MeshInstance3D = null

const HIP_HEIGHT: float = 0.74


func setup_human(variant_seed: int, role: String = "passenger") -> void:
	_seed_val = variant_seed
	_role = role
	_clear_children()
	_build_body()
	set_sitting(false)
	set_arm_pose("normal")


func _clear_children() -> void:
	for c in get_children():
		c.queue_free()
	BodyPivot = null
	BodyOffset = null
	HeadPivot = null
	LegLPivot = null
	LegRPivot = null
	KneeLPivot = null
	KneeRPivot = null
	ArmLPivot = null
	ArmRPivot = null
	_ticket_mesh = null


func _rng() -> RandomNumberGenerator:
	var rng = RandomNumberGenerator.new()
	rng.seed = _seed_val + 99173
	return rng


func _pick(rng: RandomNumberGenerator, arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]


func _skin_color(rng: RandomNumberGenerator) -> Color:
	var tones: Array = [
		Color(0.82, 0.66, 0.52),
		Color(0.74, 0.57, 0.43),
		Color(0.66, 0.50, 0.38),
		Color(0.58, 0.43, 0.32),
		Color(0.50, 0.37, 0.28),
		Color(0.44, 0.32, 0.24),
		Color(0.70, 0.54, 0.42),
		Color(0.62, 0.46, 0.35)
	]
	var c: Color = _pick(rng, tones)
	var v: float = rng.randf_range(-0.03, 0.03)
	return Color(clampf(c.r + v, 0.2, 0.95), clampf(c.g + v, 0.2, 0.9), clampf(c.b + v, 0.15, 0.85))


func _hair_color(rng: RandomNumberGenerator) -> Color:
	var tones: Array = [
		Color(0.05, 0.04, 0.04),
		Color(0.10, 0.08, 0.07),
		Color(0.16, 0.12, 0.10),
		Color(0.22, 0.16, 0.12)
	]
	return _pick(rng, tones)


func _clothing_palette(rng: RandomNumberGenerator) -> Dictionary:
	if _role == "driver":
		return {
			"top": Color(0.62, 0.56, 0.42),
			"bottom": Color(0.30, 0.28, 0.24),
			"accent": Color(0.18, 0.18, 0.16),
			"style": "uniform"
		}
	if _role == "conductor":
		return {
			"top": Color(0.26, 0.38, 0.64),
			"bottom": Color(0.22, 0.24, 0.30),
			"accent": Color(0.09, 0.09, 0.10),
			"style": "conductor"
		}

	var female_like: bool = (rng.randi() % 100) < 42
	if female_like:
		var saree_tops: Array = [
			Color(0.78, 0.16, 0.22), Color(0.62, 0.10, 0.26), Color(0.12, 0.52, 0.46),
			Color(0.82, 0.20, 0.52), Color(0.90, 0.62, 0.14), Color(0.18, 0.34, 0.66)
		]
		var pallus: Array = [
			Color(0.96, 0.86, 0.52), Color(0.94, 0.94, 0.92), Color(0.96, 0.60, 0.20),
			Color(0.30, 0.70, 0.72), Color(0.92, 0.42, 0.62)
		]
		return {
			"top": _pick(rng, saree_tops),
			"bottom": _pick(rng, saree_tops),
			"accent": _pick(rng, pallus),
			"style": "saree" if (rng.randi() % 100) < 65 else "salwar"
		}
	else:
		var shirts: Array = [
			Color(0.93, 0.93, 0.90), Color(0.62, 0.80, 0.92), Color(0.96, 0.86, 0.34),
			Color(0.95, 0.56, 0.18), Color(0.28, 0.56, 0.36), Color(0.78, 0.28, 0.24),
			Color(0.34, 0.42, 0.62), Color(0.86, 0.74, 0.58)
		]
		var pants: Array = [
			Color(0.22, 0.24, 0.30), Color(0.38, 0.34, 0.28), Color(0.16, 0.24, 0.40),
			Color(0.58, 0.52, 0.44), Color(0.18, 0.18, 0.18)
		]
		return {
			"top": _pick(rng, shirts),
			"bottom": _pick(rng, pants),
			"accent": Color(0.15, 0.15, 0.15),
			"style": "shirt"
		}


func _build_body() -> void:
	var MH = load("res://scripts/utils/mesh_helper.gd")
	var rng = _rng()
	var skin: Color = _skin_color(rng)
	var hair: Color = _hair_color(rng)
	var pal: Dictionary = _clothing_palette(rng)
	var top_col: Color = pal["top"]
	var bottom_col: Color = pal["bottom"]
	var accent_col: Color = pal["accent"]
	var style: String = String(pal["style"])

	BodyPivot = Node3D.new()
	BodyPivot.name = "BodyPivot"
	add_child(BodyPivot)

	BodyOffset = Node3D.new()
	BodyOffset.name = "BodyOffset"
	BodyPivot.add_child(BodyOffset)

	var skin_mat: Material = MH.mat(skin, 0.72)
	var hair_mat: Material = MH.mat(hair, 0.9)
	var top_mat: Material = MH.mat(top_col, 0.78)
	var bottom_mat: Material = MH.mat(bottom_col, 0.82)
	var shoe_mat: Material = MH.mat(Color(0.12, 0.11, 0.10), 0.65, 0.05)
	var accent_mat: Material = MH.mat(accent_col, 0.75)
	var eye_mat: Material = MH.mat(Color(0.08, 0.07, 0.06), 0.4)

	var torso_w: float = 0.32 if (style == "saree" or style == "salwar") else 0.34
	MH.box(BodyOffset, Vector3(torso_w, 0.50, 0.20), Vector3(0.0, 1.05, 0.0), top_mat, Vector3.ZERO, false)
	MH.box(BodyOffset, Vector3(torso_w - 0.02, 0.18, 0.21), Vector3(0.0, 0.86, 0.0), top_mat, Vector3.ZERO, false)
	MH.cyl(BodyOffset, 0.055, 0.065, 0.10, Vector3(0.0, 1.34, 0.0), skin_mat, Vector3.ZERO, 8, false)

	# Head (+hair/nose) faces -Z
	HeadPivot = Node3D.new()
	HeadPivot.name = "HeadPivot"
	HeadPivot.position = Vector3(0.0, 1.53, 0.0)
	BodyOffset.add_child(HeadPivot)
	MH.sphere(HeadPivot, 0.135, Vector3.ZERO, skin_mat, Vector3(0.95, 1.0, 0.92), false)
	MH.box(HeadPivot, Vector3(0.045, 0.05, 0.05), Vector3(0.0, -0.01, -0.125), skin_mat, Vector3.ZERO, false)
	MH.box(HeadPivot, Vector3(0.03, 0.02, 0.01), Vector3(-0.045, 0.025, -0.122), eye_mat, Vector3.ZERO, false)
	MH.box(HeadPivot, Vector3(0.03, 0.02, 0.01), Vector3(0.045, 0.025, -0.122), eye_mat, Vector3.ZERO, false)
	MH.box(HeadPivot, Vector3(0.05, 0.012, 0.01), Vector3(0.0, -0.055, -0.118), MH.mat(Color(0.42, 0.24, 0.22), 0.8), Vector3.ZERO, false)

	var hair_style: int = rng.randi_range(0, 4)
	if style == "saree" and hair_style == 3:
		# Hijab / dupatta drape
		MH.sphere(HeadPivot, 0.145, Vector3(0.0, 0.01, 0.01), MH.mat(accent_col, 0.85), Vector3(1.0, 0.95, 1.05), false)
		MH.box(BodyOffset, Vector3(0.26, 0.42, 0.08), Vector3(-0.08, 0.98, 0.08), MH.mat(accent_col, 0.85), Vector3(0.0, 0.0, 18.0), false)
	elif hair_style == 0:
		MH.sphere(HeadPivot, 0.14, Vector3(0.0, 0.03, 0.015), hair_mat, Vector3(1.0, 0.75, 1.0), false)
	elif hair_style == 1:
		MH.sphere(HeadPivot, 0.142, Vector3(0.015, 0.035, 0.01), hair_mat, Vector3(1.02, 0.78, 1.02), false)
	elif hair_style == 2:
		MH.sphere(HeadPivot, 0.138, Vector3(0.0, 0.03, 0.02), hair_mat, Vector3(1.0, 0.72, 1.0), false)
		MH.sphere(HeadPivot, 0.055, Vector3(0.0, 0.06, 0.11), hair_mat, Vector3(1.0, 0.9, 1.0), false)
	else:
		MH.sphere(HeadPivot, 0.14, Vector3(0.0, 0.025, 0.03), hair_mat, Vector3(1.0, 0.74, 1.05), false)

	# Arms at shoulders
	ArmLPivot = Node3D.new()
	ArmLPivot.name = "ArmLPivot"
	ArmLPivot.position = Vector3(-0.22, 1.24, 0.0)
	BodyOffset.add_child(ArmLPivot)
	_build_arm(ArmLPivot, MH, top_mat, skin_mat, -1.0)

	ArmRPivot = Node3D.new()
	ArmRPivot.name = "ArmRPivot"
	ArmRPivot.position = Vector3(0.22, 1.24, 0.0)
	BodyOffset.add_child(ArmRPivot)
	_build_arm(ArmRPivot, MH, top_mat, skin_mat, 1.0)

	_ticket_mesh = MH.box(ArmRPivot, Vector3(0.06, 0.02, 0.08), Vector3(0.0, -0.56, -0.06), MH.mat(Color(0.95, 0.93, 0.82), 0.9), Vector3.ZERO, false)
	_ticket_mesh.visible = false

	# Legs at hips
	LegLPivot = Node3D.new()
	LegLPivot.name = "LegLPivot"
	LegLPivot.position = Vector3(-0.09, HIP_HEIGHT, 0.0)
	BodyOffset.add_child(LegLPivot)
	KneeLPivot = _build_leg(LegLPivot, MH, bottom_mat, skin_mat, shoe_mat)

	LegRPivot = Node3D.new()
	LegRPivot.name = "LegRPivot"
	LegRPivot.position = Vector3(0.09, HIP_HEIGHT, 0.0)
	BodyOffset.add_child(LegRPivot)
	KneeRPivot = _build_leg(LegRPivot, MH, bottom_mat, skin_mat, shoe_mat)

	if style == "saree":
		MH.box(BodyOffset, Vector3(0.34, 0.52, 0.22), Vector3(0.0, 0.60, 0.0), bottom_mat, Vector3.ZERO, false)
		MH.box(BodyOffset, Vector3(0.10, 0.46, 0.06), Vector3(-0.12, 1.0, -0.08), accent_mat, Vector3(0.0, 0.0, 10.0), false)
	elif style == "salwar":
		MH.box(BodyOffset, Vector3(0.36, 0.30, 0.22), Vector3(0.0, 0.72, 0.0), top_mat, Vector3.ZERO, false)
		MH.box(BodyOffset, Vector3(0.12, 0.34, 0.10), Vector3(-0.10, 0.96, -0.07), accent_mat, Vector3(0.0, 0.0, 8.0), false)
	elif style == "conductor":
		MH.box(BodyOffset, Vector3(0.05, 0.52, 0.03), Vector3(0.06, 0.98, -0.11), accent_mat, Vector3(0.0, 0.0, -28.0), false)
		MH.box(BodyOffset, Vector3(0.16, 0.18, 0.08), Vector3(-0.10, 0.80, -0.12), accent_mat, Vector3.ZERO, false)
	elif style == "uniform":
		MH.box(BodyOffset, Vector3(0.36, 0.05, 0.22), Vector3(0.0, 0.83, 0.0), accent_mat, Vector3.ZERO, false)


func _build_arm(pivot: Node3D, MH, sleeve_mat: Material, skin_mat: Material, side: float) -> void:
	MH.box(pivot, Vector3(0.10, 0.28, 0.10), Vector3(side * 0.01, -0.14, 0.0), sleeve_mat, Vector3.ZERO, false)
	MH.box(pivot, Vector3(0.085, 0.24, 0.09), Vector3(side * 0.01, -0.39, 0.0), skin_mat, Vector3.ZERO, false)
	MH.sphere(pivot, 0.055, Vector3(side * 0.01, -0.54, 0.0), skin_mat, Vector3(1.0, 0.9, 1.0), false)


func _build_leg(pivot: Node3D, MH, bottom_mat: Material, skin_mat: Material, shoe_mat: Material) -> Node3D:
	MH.box(pivot, Vector3(0.13, 0.36, 0.14), Vector3(0.0, -0.18, 0.0), bottom_mat, Vector3.ZERO, false)
	var knee: Node3D = Node3D.new()
	knee.name = "KneePivot"
	knee.position = Vector3(0.0, -0.36, 0.0)
	pivot.add_child(knee)
	MH.box(knee, Vector3(0.11, 0.32, 0.12), Vector3(0.0, -0.16, 0.0), skin_mat, Vector3.ZERO, false)
	MH.box(knee, Vector3(0.12, 0.08, 0.22), Vector3(0.0, -0.34, -0.03), shoe_mat, Vector3.ZERO, false)
	return knee


func set_sitting(sitting: bool) -> void:
	_is_sitting = sitting
	_seat_blend = 1.0 if sitting else 0.0
	if BodyPivot == null:
		return
	BodyPivot.position = Vector3.ZERO
	if BodyOffset != null:
		BodyOffset.position.y = -HIP_HEIGHT * _seat_blend
	if sitting:
		# In Godot's right-handed basis, +rotation.x maps (0,-1,0) -> (0,-cos,-sin),
		# i.e. positive rotation.x swings a downward leg toward -Z (forward).
		_leg_l_target = 1.35
		_leg_r_target = 1.35
		_knee_l_target = -1.25
		_knee_r_target = -1.25
		if LegLPivot != null:
			LegLPivot.rotation.x = _leg_l_target
		if LegRPivot != null:
			LegRPivot.rotation.x = _leg_r_target
		if KneeLPivot != null:
			KneeLPivot.rotation.x = _knee_l_target
		if KneeRPivot != null:
			KneeRPivot.rotation.x = _knee_r_target
		if ArmLPivot != null:
			ArmLPivot.rotation.x = -0.35
		if ArmRPivot != null:
			ArmRPivot.rotation.x = -0.35
	else:
		_leg_l_target = 0.0
		_leg_r_target = 0.0
		_knee_l_target = 0.0
		_knee_r_target = 0.0
		if LegLPivot != null:
			LegLPivot.rotation = Vector3.ZERO
		if LegRPivot != null:
			LegRPivot.rotation = Vector3.ZERO
		if KneeLPivot != null:
			KneeLPivot.rotation = Vector3.ZERO
		if KneeRPivot != null:
			KneeRPivot.rotation = Vector3.ZERO
		if ArmLPivot != null:
			ArmLPivot.rotation = Vector3.ZERO
		if ArmRPivot != null:
			ArmRPivot.rotation = Vector3.ZERO


func set_arm_pose(mode: String) -> void:
	_arm_mode = mode
	if mode == "paying":
		_arm_r_target_x = -1.15
		_arm_r_target_z = -0.18
		_arm_l_target_x = -0.1
		_arm_l_target_z = 0.15
	elif mode == "holding_rail":
		_arm_l_target_x = -2.35
		_arm_l_target_z = 0.2
		_arm_r_target_x = -0.2
		_arm_r_target_z = -0.1
	elif mode == "driving":
		_arm_l_target_x = -1.15
		_arm_r_target_x = -1.15
		_arm_l_target_z = 0.22
		_arm_r_target_z = -0.22
	else:
		_arm_l_target_x = 0.0
		_arm_r_target_x = 0.0
		_arm_l_target_z = 0.0
		_arm_r_target_z = 0.0


func animate_human(delta: float, moving: bool, walk_speed: float = 1.4) -> void:
	_is_moving = moving
	if BodyPivot == null:
		return
	_idle_phase += delta * 2.0
	var lerp_amt: float = clampf(delta * 8.0, 0.0, 1.0)

	if moving and not _is_sitting:
		_walk_phase += delta * walk_speed * 6.5
		var swing: float = sin(_walk_phase) * 0.55
		_leg_l_target = swing
		_leg_r_target = -swing
		_knee_l_target = maxf(0.0, -sin(_walk_phase) * 0.35)
		_knee_r_target = maxf(0.0, sin(_walk_phase) * 0.35)
		_body_bob = absf(sin(_walk_phase * 2.0)) * 0.025
		if _arm_mode == "normal":
			_arm_l_target_x = -swing * 0.7
			_arm_r_target_x = swing * 0.7
			_arm_l_target_z = 0.0
			_arm_r_target_z = 0.0
		_head_sway = sin(_walk_phase * 0.5) * 0.03
	else:
		_walk_phase = lerpf(_walk_phase, 0.0, clampf(delta * 2.0, 0.0, 1.0))
		if _is_sitting:
			_leg_l_target = 1.35
			_leg_r_target = 1.35
			_knee_l_target = -1.25
			_knee_r_target = -1.25
			_body_bob = sin(_idle_phase) * 0.004
		else:
			_leg_l_target = lerpf(_leg_l_target, 0.0, clampf(delta * 4.0, 0.0, 1.0))
			_leg_r_target = lerpf(_leg_r_target, 0.0, clampf(delta * 4.0, 0.0, 1.0))
			_knee_l_target = lerpf(_knee_l_target, 0.0, clampf(delta * 4.0, 0.0, 1.0))
			_knee_r_target = lerpf(_knee_r_target, 0.0, clampf(delta * 4.0, 0.0, 1.0))
			_body_bob = sin(_idle_phase) * 0.006
		_head_sway = sin(_idle_phase * 0.7) * 0.02
		if _arm_mode == "normal":
			_arm_l_target_x = sin(_idle_phase) * 0.03
			_arm_r_target_x = -sin(_idle_phase) * 0.03
			_arm_l_target_z = 0.03
			_arm_r_target_z = -0.03
		if _arm_mode == "holding_rail":
			_arm_l_target_x = -2.35
			_arm_l_target_z = 0.18
		elif _arm_mode == "driving":
			_arm_l_target_x = -1.15
			_arm_r_target_x = -1.15
			_arm_l_target_z = 0.22
			_arm_r_target_z = -0.22

	if LegLPivot != null:
		LegLPivot.rotation.x = lerpf(LegLPivot.rotation.x, _leg_l_target, lerp_amt)
	if LegRPivot != null:
		LegRPivot.rotation.x = lerpf(LegRPivot.rotation.x, _leg_r_target, lerp_amt)
	if KneeLPivot != null:
		KneeLPivot.rotation.x = lerpf(KneeLPivot.rotation.x, _knee_l_target, lerp_amt)
	if KneeRPivot != null:
		KneeRPivot.rotation.x = lerpf(KneeRPivot.rotation.x, _knee_r_target, lerp_amt)
	if ArmLPivot != null:
		ArmLPivot.rotation.x = lerpf(ArmLPivot.rotation.x, _arm_l_target_x, lerp_amt)
		ArmLPivot.rotation.z = lerpf(ArmLPivot.rotation.z, _arm_l_target_z, lerp_amt)
	if ArmRPivot != null:
		ArmRPivot.rotation.x = lerpf(ArmRPivot.rotation.x, _arm_r_target_x, lerp_amt)
		ArmRPivot.rotation.z = lerpf(ArmRPivot.rotation.z, _arm_r_target_z, lerp_amt)

	BodyPivot.position.y = _body_bob
	if HeadPivot != null:
		HeadPivot.rotation.y = lerpf(HeadPivot.rotation.y, _head_sway, clampf(delta * 3.0, 0.0, 1.0))
	if _ticket_mesh != null:
		_ticket_mesh.visible = (_arm_mode == "paying")
