extends Node3D

## A single bus passenger: waits at stop, boards, pays, sits/stands, alights.
## Driven by PassengerSystem via the public API below.

const HumanVisualScript = preload("res://scripts/passengers/human_visual.gd")

signal walk_finished(p: Node3D)

var p_id: int = 0
var origin_stop_idx: int = 0
var dest_stop_idx: int = 0
var dest_name: String = ""
var fare: float = 10.0
var state: String = "waiting"
var ticket_paid: bool = false
var patience: float = 100.0
var is_standing: bool = false
var assigned_anchor: Node3D = null
var bus_ref: Node3D = null
var walk_speed: float = 1.7
var walking: bool = false
var on_bus: bool = false

var human: Node3D = null

var _waypoints: Array = []
var _wp_idx: int = 0
var after_walk_state: String = ""
var last_bus_xform: Transform3D = Transform3D.IDENTITY
var _pay_pose: bool = false


func _ready() -> void:
	if human == null or not is_instance_valid(human):
		_build_human(p_id + 101)


func _build_human(variant_seed: int) -> void:
	for c in get_children():
		c.queue_free()
	human = HumanVisualScript.new()
	human.name = "HumanVisual"
	add_child(human)
	human.setup_human(variant_seed, "passenger")


func setup_passenger(p_id_v: int, origin_idx: int, dest_idx: int, dest_name_v: String, fare_v: float, variant_seed: int) -> void:
	p_id = p_id_v
	origin_stop_idx = origin_idx
	dest_stop_idx = dest_idx
	dest_name = dest_name_v
	fare = fare_v
	_build_human(variant_seed)
	var rng = RandomNumberGenerator.new()
	rng.seed = variant_seed + 5531
	walk_speed = rng.randf_range(1.5, 2.0)
	patience = 100.0
	ticket_paid = false
	is_standing = false
	walking = false
	on_bus = false
	_waypoints.clear()
	_wp_idx = 0
	after_walk_state = ""
	human.set_sitting(false)
	human.set_arm_pose("normal")


func spawn_waiting(world_pos: Vector3, yaw_rad: float) -> void:
	global_position = world_pos
	rotation = Vector3(0.0, yaw_rad, 0.0)
	state = "waiting"
	walking = false
	on_bus = false
	_waypoints.clear()
	if human != null and is_instance_valid(human):
		human.set_sitting(false)
		human.set_arm_pose("normal")


func walk_to_points(points: Array, speed: float = 1.7, next_state: String = "") -> void:
	stop_walking()
	_waypoints = points.duplicate()
	_wp_idx = 0
	walk_speed = maxf(0.2, speed)
	after_walk_state = next_state
	if not _waypoints.is_empty():
		walking = true
	else:
		if next_state != "":
			state = next_state
		walk_finished.emit(self)


func stop_walking() -> void:
	_waypoints.clear()
	_wp_idx = 0
	walking = false
	after_walk_state = ""


func attach_to_bus(bus: Node3D) -> void:
	bus_ref = bus
	if is_instance_valid(bus):
		last_bus_xform = bus.global_transform
	on_bus = true


func detach_from_bus() -> void:
	on_bus = false
	bus_ref = null


func assign_seat(anchor: Node3D, standing: bool = false) -> void:
	assigned_anchor = anchor
	is_standing = standing
	if human != null and is_instance_valid(human):
		human.set_sitting(not standing)
		human.set_arm_pose("holding_rail" if standing else "normal")


func _bus_forward_yaw() -> float:
	if bus_ref == null or not is_instance_valid(bus_ref):
		return rotation.y
	var fwd: Vector3 = -bus_ref.global_transform.basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	if flat.length_squared() < 0.0001:
		return rotation.y
	flat = flat.normalized()
	return atan2(-flat.x, -flat.z)


func snap_to_assigned_seat() -> void:
	if assigned_anchor != null and is_instance_valid(assigned_anchor):
		global_position = assigned_anchor.global_position
	rotation = Vector3(0.0, _bus_forward_yaw(), 0.0)
	state = "seated"
	walking = false
	if on_bus and bus_ref != null and is_instance_valid(bus_ref):
		last_bus_xform = bus_ref.global_transform


func set_paying_pose(active: bool) -> void:
	_pay_pose = active
	if human != null and is_instance_valid(human):
		human.set_arm_pose("paying" if active else ("holding_rail" if is_standing else "normal"))


func _physics_process(delta: float) -> void:
	# Patience drains slowly while waiting to pay or standing inside the bus.
	if state == "paying":
		patience = maxf(0.0, patience - 1.5 * delta)
	elif state == "seated" and is_standing:
		patience = maxf(0.0, patience - 0.6 * delta)

	# Carry with moving bus.
	if on_bus and bus_ref != null and is_instance_valid(bus_ref) and bus_ref.is_inside_tree():
		var delta_xf: Transform3D = bus_ref.global_transform * last_bus_xform.affine_inverse()
		global_transform = delta_xf * global_transform
		last_bus_xform = bus_ref.global_transform

	if state == "seated" and assigned_anchor != null and is_instance_valid(assigned_anchor) and not walking:
		var target_pos: Vector3 = assigned_anchor.global_position
		global_position = global_position.lerp(target_pos, clampf(delta * 14.0, 0.0, 1.0))
		if on_bus:
			rotation.y = _bus_forward_yaw()
		if human != null and is_instance_valid(human):
			human.animate_human(delta, false)
		return

	if walking and _wp_idx < _waypoints.size():
		var wp: Vector3 = _waypoints[_wp_idx]
		var to_wp: Vector3 = wp - global_position
		var horiz := Vector3(to_wp.x, 0.0, to_wp.z)
		var dist: float = horiz.length()
		var step: float = walk_speed * delta
		if dist <= step or dist < 0.06:
			global_position = wp
			_wp_idx += 1
			if _wp_idx >= _waypoints.size():
				walking = false
				_waypoints.clear()
				if after_walk_state != "":
					state = after_walk_state
					after_walk_state = ""
				if human != null and is_instance_valid(human):
					human.animate_human(delta, false)
				walk_finished.emit(self)
			else:
				if human != null and is_instance_valid(human):
					human.animate_human(delta, true, walk_speed)
		else:
			var dir: Vector3 = horiz / dist
			var move_step: Vector3 = dir * step
			move_step.y = (to_wp.y) * clampf(delta * 6.0, 0.0, 1.0)
			global_position += move_step
			var yaw: float = atan2(-dir.x, -dir.z)
			rotation.y = lerp_angle(rotation.y, yaw, clampf(delta * 10.0, 0.0, 1.0))
			if human != null and is_instance_valid(human):
				human.animate_human(delta, true, walk_speed)
		return

	if human != null and is_instance_valid(human):
		human.animate_human(delta, false)
