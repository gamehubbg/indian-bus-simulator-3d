extends CharacterBody3D

## Roadside Indian pedestrian strolling along the footpath / shoulder.

const HumanVisualScript = preload("res://scripts/passengers/human_visual.gd")

var net: RefCounted = null
var home_pos: Vector3 = Vector3.ZERO
var shoulder_offset: float = 6.0
var pause_walking: bool = false
var wait_timer: float = 0.0
var stroll_targets: Array = []
var target_idx: int = 0
var human: Node3D = null

var _side_dir: Vector3 = Vector3.RIGHT
var _variant_seed: int = 0
var _surprise_timer: float = 0.0
var _rng = RandomNumberGenerator.new()
var _despawn_check: float = 0.0


func _ready() -> void:
	add_to_group("pedestrians")
	collision_layer = 4
	collision_mask = 1
	_ensure_collision_shape()
	if human == null or not is_instance_valid(human):
		_build_human(_variant_seed)


func _ensure_collision_shape() -> void:
	var has_shape: bool = false
	for c in get_children():
		if c is CollisionShape3D:
			has_shape = true
			break
	if has_shape:
		return
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.65
	cs.shape = cap
	cs.position = Vector3(0.0, 0.825, 0.0)
	add_child(cs)


func _build_human(variant_seed: int) -> void:
	human = HumanVisualScript.new()
	human.name = "HumanVisual"
	add_child(human)
	human.setup_human(variant_seed, "pedestrian")


func setup_pedestrian(p_net: RefCounted, home_world_pos: Vector3, variant_seed: int = 0) -> void:
	net = p_net
	_variant_seed = variant_seed
	_rng.seed = variant_seed + 314159
	global_position = home_world_pos
	home_pos = home_world_pos
	_build_human(variant_seed)
	_ensure_collision_shape()
	pause_walking = false
	wait_timer = 0.0
	_surprise_timer = 0.0

	if net != null:
		var cp: Dictionary = net.closest_road_point(home_world_pos)
		var center: Vector3 = cp["pos"]
		var left: Vector3 = cp["left"]
		var tangent: Vector3 = cp["tangent"]
		var rel: Vector3 = Vector3(home_world_pos.x - center.x, 0.0, home_world_pos.z - center.z)
		var lat: float = absf(rel.dot(left))
		shoulder_offset = maxf(6.0, lat)
		if rel.length() > 0.2:
			_side_dir = rel.normalized()
		else:
			var sign_v: float = 1.0 if ((variant_seed % 2) == 0) else -1.0
			_side_dir = (left * sign_v).normalized()
	else:
		_side_dir = Vector3.RIGHT
		shoulder_offset = 6.0

	stroll_targets.clear()
	for i in range(3):
		stroll_targets.append(_pick_shoulder_point(home_world_pos, _rng.randf_range(-18.0, 18.0)))
	target_idx = 0


func _pick_shoulder_point(near_pos: Vector3, along_shift: float) -> Vector3:
	if net == null:
		return near_pos + Vector3(_rng.randf_range(-6.0, 6.0), 0.0, _rng.randf_range(-6.0, 6.0))
	var cp: Dictionary = net.closest_road_point(near_pos)
	var center: Vector3 = cp["pos"]
	var left: Vector3 = cp["left"]
	var tangent: Vector3 = cp["tangent"]
	var rel: Vector3 = Vector3(near_pos.x - center.x, 0.0, near_pos.z - center.z)
	var side: Vector3 = _side_dir
	if rel.length() > 0.2:
		side = rel.normalized()
	elif absf(side.dot(left)) < 0.5:
		side = left
	var out: Vector3 = center + side * shoulder_offset + tangent * along_shift
	var out_cp: Dictionary = net.closest_road_point(out)
	if float(out_cp["dist"]) < shoulder_offset - 1.5:
		var s2: Vector3 = Vector3(out.x - out_cp["pos"].x, 0.0, out.z - out_cp["pos"].z)
		if s2.length() < 0.1:
			s2 = side
		out = Vector3(out_cp["pos"].x, out_cp["pos"].y, out_cp["pos"].z) + s2.normalized() * shoulder_offset
	return out


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0

	var moving: bool = false
	if _surprise_timer > 0.0:
		_surprise_timer = maxf(0.0, _surprise_timer - delta)
		velocity.x = 0.0
		velocity.z = 0.0
	elif pause_walking or stroll_targets.is_empty():
		velocity.x = 0.0
		velocity.z = 0.0
	elif wait_timer > 0.0:
		wait_timer = maxf(0.0, wait_timer - delta)
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		var target: Vector3 = stroll_targets[target_idx % stroll_targets.size()]
		var to_t: Vector3 = Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
		var dist: float = to_t.length()
		if dist < 0.8:
			wait_timer = _rng.randf_range(2.0, 6.0)
			target_idx = (target_idx + 1) % stroll_targets.size()
			stroll_targets[target_idx] = _pick_shoulder_point(global_position, _rng.randf_range(-18.0, 18.0))
			velocity.x = 0.0
			velocity.z = 0.0
		else:
			var dir: Vector3 = to_t / dist
			var step_vec: Vector3 = dir * 1.15 * delta
			var next_pos: Vector3 = global_position + step_vec
			if net != null:
				var cp_next: Dictionary = net.closest_road_point(next_pos)
				if float(cp_next["dist"]) < shoulder_offset - 1.2:
					# Stay outside the carriageway: follow the road tangent instead.
					var tan: Vector3 = cp_next["tangent"]
					var sign_t: float = 1.0 if dir.dot(tan) >= 0.0 else -1.0
					dir = (tan * sign_t).normalized()
					step_vec = dir * 1.15 * delta
			velocity.x = step_vec.x / maxf(delta, 0.0001)
			velocity.z = step_vec.z / maxf(delta, 0.0001)
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 6.0, 0.0, 1.0))
			moving = true

	move_and_slide()
	if human != null and is_instance_valid(human):
		human.animate_human(delta, moving, 1.15)


func react_to_horn(honk_pos: Vector3) -> void:
	if global_position.distance_to(honk_pos) > 22.0:
		return
	_surprise_timer = 1.0
	if net != null:
		var cp: Dictionary = net.closest_road_point(global_position)
		var away: Vector3 = Vector3(global_position.x - cp["pos"].x, 0.0, global_position.z - cp["pos"].z)
		if away.length_squared() < 0.01:
			away = cp["left"]
		away = away.normalized()
		global_position += away * 1.2
		rotation.y = atan2(-away.x, -away.z)
		_side_dir = away
		shoulder_offset = maxf(shoulder_offset + 1.2, float(cp["dist"]) + 1.0)
	velocity.x = 0.0
	velocity.z = 0.0
