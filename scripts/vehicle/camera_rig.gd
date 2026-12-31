extends Node3D

## 6-mode Indian bus camera rig:
##  0 Driver Cab (RHD seat FP), 1 Chase, 2 Front Bumper, 3 Rear, 4 Side Tracking, 5 Cabin Interior.

const MODE_NAMES := ["Driver Cab", "Chase Cam", "Front Bumper", "Rear Cam", "Side Tracking", "Cabin View"]

var target: Node3D = null
var camera: Camera3D = null
var mode_index: int = 1
var mouse_sens: float = 1.0
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var shake_amt: float = 0.0
var _follow_pos: Vector3 = Vector3.ZERO
var _follow_yaw: float = 0.0
var _has_follow: bool = false
var _side_angle: float = 0.9
var _right_drag: bool = false

func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 70.0
	camera.near = 0.08
	camera.far = 1600.0
	add_child(camera)
	camera.current = true
	top_level = true

func set_target(t: Node3D) -> void:
	target = t
	_has_follow = false
	_snap_now()

func set_mode(i: int) -> void:
	mode_index = posmod(i, MODE_NAMES.size())
	look_yaw = 0.0
	look_pitch = 0.0
	_side_angle = 0.9
	if target != null and target.has_method("set_driver_view_hidden"):
		target.call("set_driver_view_hidden", mode_index == 0)
	_snap_now()

func next_mode() -> void:
	set_mode(mode_index + 1)

func get_mode_name() -> String:
	return MODE_NAMES[clampi(mode_index, 0, MODE_NAMES.size() - 1)]

func add_shake(a: float) -> void:
	shake_amt = minf(1.2, shake_amt + a)

func _snap_now() -> void:
	if target == null or camera == null or not is_instance_valid(target):
		return
	_follow_pos = target.global_position
	_follow_yaw = _bus_yaw()
	_apply_camera(0.016, true)

func _bus_yaw() -> float:
	if target == null:
		return 0.0
	var f: Vector3 = -target.global_transform.basis.z
	var flat := Vector3(f.x, 0.0, f.z)
	if flat.length_squared() < 0.0001:
		return 0.0
	return atan2(-flat.x, -flat.z)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_next"):
		next_mode()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_right_drag = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and mode_index in [0, 5]:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _right_drag:
			var gs: Node = get_node_or_null("/root/Game")
			var s := 1.0
			if gs != null:
				s = float(gs.get("settings").get("camera_sensitivity", 1.0))
			look_yaw -= mm.relative.x * 0.0028 * s
			look_pitch = clampf(look_pitch - mm.relative.y * 0.0026 * s, deg_to_rad(-55.0), deg_to_rad(50.0))
			if mode_index == 4:
				_side_angle -= mm.relative.x * 0.004 * s

func _process(dt: float) -> void:
	if target == null or not is_instance_valid(target) or camera == null:
		return
	_apply_camera(dt, false)

func _apply_camera(dt: float, snap: bool) -> void:
	var b: Transform3D = target.global_transform
	var bp := b.origin
	var fwd := -b.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var up := Vector3.UP
	var byaw := _bus_yaw()
	if snap:
		_follow_yaw = byaw
		_follow_pos = bp
	else:
		_follow_yaw = lerp_angle(_follow_yaw, byaw, clampf(dt * 5.5, 0.0, 1.0))
		_follow_pos = _follow_pos.lerp(bp, clampf(dt * 14.0, 0.0, 1.0))

	shake_amt = maxf(0.0, shake_amt - dt * 2.6)
	var shake_vec := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * shake_amt * 0.14
	var spd_kmh := 0.0
	if target.has_method("get_abs_speed_kmh"):
		spd_kmh = float(target.call("get_abs_speed_kmh"))

	var pos := Vector3.ZERO
	var basis_out := Basis.IDENTITY
	var lerp_k := 1.0 if snap else clampf(dt * 18.0, 0.0, 1.0)
	var want_fov := 70.0

	match mode_index:
		0: # Driver Cab FP
			var local_eye: Vector3 = target.call("get_driver_head_local") if target.has_method("get_driver_head_local") else Vector3(0.66, 2.05, -4.0)
			# Step slightly back from steering hub for natural seated eye point
			var L := float(target.get("spec").get("length", 10.6)) if target.get("spec") != null else 10.6
			var seat_z := -L * 0.5 + 1.34
			local_eye.z = seat_z
			local_eye.y += 0.03
			pos = target.to_global(local_eye) + shake_vec
			var base_b := Basis(Vector3.UP, byaw)
			var rot := base_b * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
			camera.global_transform = Transform3D(rot, pos)
			want_fov = 74.0
			camera.fov = lerpf(camera.fov, want_fov, lerp_k)
			return
		1: # Chase cam (collision-aware spring pull-in)
			var dist := lerpf(11.5, 13.8, clampf(spd_kmh / 100.0, 0.0, 1.0))
			var h := 4.3
			var back := Vector3(-sin(_follow_yaw), 0.0, -cos(_follow_yaw)) * -1.0 # behind bus (opposite fwd)
			# _follow_yaw is forward yaw: forward = (-sin(yaw), 0, -cos(yaw)), so behind = (sin(yaw), 0, cos(yaw))
			back = Vector3(sin(_follow_yaw), 0.0, cos(_follow_yaw))
			var pivot := _follow_pos + Vector3(0, 2.6, 0)
			var orbit := Basis(Vector3.UP, look_yaw)
			var desired_dir := (orbit * (back * cos(look_pitch) + Vector3(0, sin(-look_pitch), 0))).normalized()
			if desired_dir.length_squared() < 0.01:
				desired_dir = back
			var want_pos := pivot + desired_dir * dist + Vector3(0, h - 1.4, 0)
			want_pos = _collide_adjust(pivot, want_pos)
			pos = want_pos if snap else camera.global_position.lerp(want_pos, lerp_k)
			var look_at_pt := bp + Vector3(0, 2.1, 0) + fwd * 3.2
			camera.global_transform = Transform3D(_look_basis(pos, look_at_pt, up), pos)
			want_fov = lerpf(66.0, 78.0, clampf(spd_kmh / 105.0, 0.0, 1.0))
			camera.fov = lerpf(camera.fov, want_fov, lerp_k)
			return
		2: # Front bumper cam
			var L2 := float(target.get("spec").get("length", 10.6)) if target.get("spec") != null else 10.6
			pos = target.to_global(Vector3(0.0, 1.28, -L2 * 0.5 - 0.42)) + shake_vec
			var bb := Basis(Vector3.UP, byaw) * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch - 0.05)
			camera.global_transform = Transform3D(bb, pos)
			want_fov = lerpf(74.0, 86.0, clampf(spd_kmh / 110.0, 0.0, 1.0))
			camera.fov = lerpf(camera.fov, want_fov, lerp_k)
			return
		3: # Rear camera (looks back behind bus)
			pos = target.to_global(Vector3(0.0, 2.6, float(target.get("spec").get("length", 10.6)) * 0.5 - 0.25)) if target.get("spec") != null else target.to_global(Vector3(0, 2.6, 5.3))
			var rb := Basis(Vector3.UP, byaw + PI + look_yaw) * Basis(Vector3.RIGHT, look_pitch - 0.14)
			camera.global_transform = Transform3D(rb, pos + shake_vec)
			want_fov = 76.0
			camera.fov = lerpf(camera.fov, want_fov, lerp_k)
			return
		4: # Side tracking cinematic
			var yaw_side := byaw + _side_angle + look_yaw
			var offset := Vector3(sin(yaw_side) * -1.0, 0.0, cos(yaw_side) * -1.0) * 11.5 + Vector3(0, 2.3 + look_pitch * 4.0, 0)
			var want2 := _collide_adjust(bp + Vector3(0, 1.8, 0), bp + offset)
			pos = want2 if snap else camera.global_position.lerp(want2, lerp_k)
			var tgt2 := bp + Vector3(0, 1.9, 0) + fwd * 1.5
			camera.global_transform = Transform3D(_look_basis(pos, tgt2, up), pos)
			want_fov = 60.0
			camera.fov = lerpf(camera.fov, want_fov, lerp_k)
			return
		5: # Cabin interior view (defaults to looking down aisle at passengers)
			var local_c: Vector3 = target.call("get_cabin_cam_local") if target.has_method("get_cabin_cam_local") else Vector3(0, 2.3, -2.0)
			pos = target.to_global(local_c) + shake_vec * 0.4
			# Default faces +Z (rear aisle) in bus local space; add mouse yaw
			var cb := b.basis * Basis(Vector3.UP, PI + look_yaw) * Basis(Vector3.RIGHT, look_pitch)
			camera.global_transform = Transform3D(cb.orthonormalized(), pos)
			want_fov = 76.0
			camera.fov = lerpf(camera.fov, want_fov, lerp_k)
			return

func _look_basis(from_p: Vector3, to_p: Vector3, up_v: Vector3) -> Basis:
	var d := (to_p - from_p)
	if d.length_squared() < 0.0001:
		return Basis.IDENTITY
	var z_axis := (-d).normalized() # camera looks along -Z
	var x_axis := up_v.cross(z_axis)
	if x_axis.length_squared() < 0.0001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)

func _collide_adjust(from_pt: Vector3, to_pt: Vector3) -> Vector3:
	if not is_inside_tree():
		return to_pt
	var space := get_world_3d().direct_space_state
	if space == null:
		return to_pt
	var q := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1)
	if target is CollisionObject3D:
		q.exclude = [(target as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return to_pt
	var hp: Vector3 = hit["position"]
	return from_pt.lerp(hp, 0.88) + Vector3(0, 0.15, 0)
