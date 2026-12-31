extends Node3D

## Level crossing with animated boom barriers, flashing red lamps, bell, passing train
## and shared state dictionary in `net.rail_crossings` used by AI traffic.

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")

var net: RefCounted = null
var crossing_pos: Vector3 = Vector3.ZERO
var track_dir: Vector3 = Vector3.RIGHT # direction along railway track (horizontal)
var cross_index: int = 0

var cycle_time: float = 78.0
var timer: float = 12.0 # start open with 12s left until warning
var is_closed: bool = false
var approaching: bool = false
var open_frac: float = 1.0 # 1 = fully raised, 0 = fully down

var arms: Array = [] # Node3D hinge pivots
var arm_bodies: Array = [] # StaticBody3D collision bodies
var red_mats: Array = [] # blinking lamp mats
var train_root: Node3D = null
var _bell_cd: float = 0.0
var _blink_t: float = 0.0

func setup_crossing(p_net: RefCounted, pos: Vector3, p_track_dir: Vector3, phase_s: float = 12.0) -> void:
	net = p_net
	crossing_pos = pos
	track_dir = Vector3(p_track_dir.x, 0.0, p_track_dir.z).normalized()
	timer = phase_s
	_build_visuals()
	_register_net()

func _register_net() -> void:
	if net == null:
		return
	var entry := {
		"pos": crossing_pos,
		"is_closed": is_closed,
		"approaching": approaching,
		"stop_radius": 52.0,
		"controller": self,
	}
	# Avoid duplicate entries when world rebuilt
	for i in range(net.rail_crossings.size()):
		if Vector3(net.rail_crossings[i]["pos"]).distance_to(crossing_pos) < 5.0:
			net.rail_crossings[i] = entry
			return
	net.rail_crossings.append(entry)

func _build_visuals() -> void:
	name = "RailCrossing"
	rotation.y = atan2(-track_dir.x, -track_dir.z) # local -Z along track_dir? atan2 gives -Z = (sin,cos); set basis directly instead:
	var x_axis := track_dir.normalized() # local X = along track
	var y_axis := Vector3.UP
	var z_axis := x_axis.cross(y_axis).normalized() # local Z = cross track? x cross y = z
	basis = Basis(x_axis, y_axis, z_axis).orthonormalized()
	position = crossing_pos

	# Railway ballast bed + sleepers + twin steel rails (local X axis = track direction)
	var ballast := MeshHelper.mat(Color(0.34, 0.32, 0.30), 0.95)
	var sleeper_m := MeshHelper.mat(Color(0.28, 0.20, 0.13), 0.9)
	var rail_m := MeshHelper.mat(Color(0.62, 0.64, 0.66), 0.32, 0.85)
	MeshHelper.box(self, Vector3(680.0, 0.22, 4.6), Vector3(0, 0.02, 0), ballast, Vector3.ZERO, false)
	for i in range(-68, 69):
		MeshHelper.box(self, Vector3(0.24, 0.08, 2.6), Vector3(float(i) * 5.0, 0.15, 0), sleeper_m, Vector3.ZERO, false)
	for rz in [-0.76, 0.76]:
		MeshHelper.box(self, Vector3(680.0, 0.14, 0.09), Vector3(0, 0.25, rz), rail_m, Vector3.ZERO, false)

	# Two gate posts on left kerb of each approach (left-hand traffic).
	# Approach from local z = side*9.2 travels toward -side*Z; its LEFT kerb is at local x = -side*7.8.
	var post_mat := MeshHelper.mat(Color(0.95, 0.72, 0.12), 0.45, 0.1)
	var dark := MeshHelper.mat(Color(0.1, 0.1, 0.12), 0.6)
	var gate_red_white := MeshHelper.mat(Color(0.92, 0.92, 0.92), 0.5)
	var red_paint := MeshHelper.mat(Color(0.86, 0.12, 0.10), 0.5)

	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var gz: float = side * 9.2
		var px: float = -side * 7.8
		var base := Node3D.new()
		base.position = Vector3(px, 0.0, gz)
		add_child(base)
		MeshHelper.cyl(base, 0.18, 0.22, 1.35, Vector3(0, 0.68, 0), dark, Vector3.ZERO, 10, true)
		MeshHelper.box(base, Vector3(0.62, 0.62, 0.42), Vector3(0, 1.45, 0), post_mat, Vector3.ZERO, true)
		MeshHelper.box(base, Vector3(1.15, 0.14, 0.04), Vector3(0, 2.35, 0), gate_red_white, Vector3(0, 0, 38), false)
		MeshHelper.box(base, Vector3(1.15, 0.14, 0.04), Vector3(0, 2.35, 0), gate_red_white, Vector3(0, 0, -38), false)

		for lx in [-0.24, 0.24]:
			var lm := MeshHelper.make_mat(Color(0.4, 0.05, 0.05), 0.3, 0.0, Color(1, 0.05, 0.05), 0.0)
			red_mats.append(lm)
			MeshHelper.cyl(base, 0.14, 0.14, 0.08, Vector3(lx, 1.78, 0.23), lm, Vector3(90, 0, 0), 10, false)

		# Arm extends from left kerb toward road centre (local +side * X direction)
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 1.05, 0)
		base.add_child(hinge)
		for seg in range(9):
			var seg_m: Material = red_paint if seg % 2 == 0 else gate_red_white
			MeshHelper.box(hinge, Vector3(0.82, 0.11, 0.09), Vector3(side * (0.42 + float(seg) * 0.82), 0, 0), seg_m, Vector3.ZERO, false)

		var sb := StaticBody3D.new()
		sb.collision_layer = 0
		sb.collision_mask = 0
		add_child(sb)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(7.4, 0.28, 0.28)
		cs.shape = box
		sb.add_child(cs)
		arm_bodies.append({"body": sb, "hinge": hinge, "base": base, "side": side})
		arms.append(hinge)

	# Build train (hidden until approaching/closed): locomotive + 8 coaches along local X
	train_root = Node3D.new()
	train_root.name = "Train"
	add_child(train_root)
	var eng_col := MeshHelper.mat(Color(0.16, 0.36, 0.72), 0.4, 0.2)
	var eng_band := MeshHelper.mat(Color(0.95, 0.95, 0.95), 0.4)
	var coach_col := MeshHelper.mat(Color(0.74, 0.16, 0.14), 0.45, 0.15) # Rajdhani red / ICF red
	var roof_m := MeshHelper.mat(Color(0.72, 0.73, 0.75), 0.5, 0.3)
	var win_m := MeshHelper.mat(Color(0.12, 0.18, 0.26), 0.2, 0.4)
	MeshHelper.box(train_root, Vector3(17.0, 3.6, 3.1), Vector3(0, 2.35, 0), eng_col, Vector3.ZERO, false)
	MeshHelper.box(train_root, Vector3(17.1, 0.35, 3.14), Vector3(0, 2.4, 0), eng_band, Vector3.ZERO, false)
	MeshHelper.box(train_root, Vector3(4.0, 1.1, 3.2), Vector3(-6.0, 4.1, 0), eng_col, Vector3.ZERO, false)
	MeshHelper.box(train_root, Vector3(1.2, 0.5, 2.2), Vector3(8.5, 2.6, 0), win_m, Vector3.ZERO, false)
	for ci in range(8):
		var cx := -19.5 - float(ci) * 19.2
		MeshHelper.box(train_root, Vector3(18.4, 3.1, 3.05), Vector3(cx, 2.2, 0), coach_col, Vector3.ZERO, false)
		MeshHelper.box(train_root, Vector3(18.5, 0.35, 2.85), Vector3(cx, 3.85, 0), roof_m, Vector3.ZERO, false)
		MeshHelper.box(train_root, Vector3(16.5, 0.65, 3.1), Vector3(cx, 2.65, 0), win_m, Vector3.ZERO, false)
		MeshHelper.box(train_root, Vector3(18.4, 0.45, 2.4), Vector3(cx, 0.7, 0), dark, Vector3.ZERO, false)
	train_root.position = Vector3(-620.0, 0.0, 0.0)
	train_root.visible = false

func _process(dt: float) -> void:
	if get_tree().paused:
		return
	timer += dt
	if timer >= cycle_time:
		timer -= cycle_time

	# Timeline: 0..34 open (34s), 34..44 approaching (10s warning before closing), 44..72 closed (28s train passes), 72..78 gates lifting (6s)
	if timer < 34.0:
		approaching = false
		is_closed = false
	elif timer < 44.0:
		approaching = true
		is_closed = false
	elif timer < 72.0:
		approaching = true
		is_closed = true
	else:
		approaching = false
		is_closed = false

	var target_open := 0.0 if (is_closed or (approaching and timer >= 39.0)) else 1.0
	open_frac = move_toward(open_frac, target_open, dt * 0.28)

	# Animate arm hinges: arm extends along local X of base; rotating around local Z lifts tip up in Y
	# For side=1 arm is at -X: rotate Z by -open_frac*85deg lifts -X tip up? Let's check: (x=-L,y=0) rotated by theta around Z -> (x cos - y sin, x sin + y cos) -> y = -L*sin(theta).
	# For -X tip, y > 0 requires sin(theta) < 0 -> theta negative. For +X tip (side=-1), theta positive lifts tip.
	for i in range(arms.size()):
		var side: float = float(arm_bodies[i]["side"])
		# Arm extends along local +side*X; rotating around Z by +side*theta lifts +X tip up (y = x*sin(theta)).
		(arms[i] as Node3D).rotation.z = side * open_frac * deg_to_rad(85.0)
		var info: Dictionary = arm_bodies[i]
		var sb: StaticBody3D = info["body"]
		var hinge: Node3D = info["hinge"]
		sb.global_position = hinge.to_global(Vector3(side * 3.7, 0, 0))
		sb.global_rotation = hinge.global_rotation
		sb.collision_layer = 1 if open_frac < 0.35 else 0

	# Flashing red lights & bell while closing/closed
	_blink_t += dt
	var flash_on := (int(_blink_t * 2.2) % 2) == 0
	for i in range(red_mats.size()):
		var m: StandardMaterial3D = red_mats[i]
		var lit := (approaching or is_closed) and ((flash_on and i % 2 == 0) or (not flash_on and i % 2 == 1))
		m.emission_enabled = lit
		m.emission_energy_multiplier = 4.0 if lit else 0.0
		m.albedo_color = Color(1.0, 0.08, 0.06) if lit else Color(0.35, 0.05, 0.05)

	if approaching or is_closed:
		_bell_cd -= dt
		if _bell_cd <= 0.0:
			_bell_cd = 1.05
			var s: Node = get_node_or_null("/root/Sound")
			if s != null and global_position.distance_to(get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() != null else global_position) < 180.0:
				s.call("play_3d", self, "indicator_tick", -4.0, 0.65, 170.0)

	# Train movement: crosses during timer 46..70 (24s) from x=-420 to x=+420
	if timer >= 44.0 and timer <= 73.5:
		train_root.visible = true
		var u := clampf((timer - 44.0) / 29.5, 0.0, 1.0)
		train_root.position.x = lerpf(-560.0, 560.0, u)
		# Keep coaches above track surface (train_root is child of rotated crossing root, local Z=0 on track)
	else:
		train_root.visible = false

	# Sync shared net dictionary so AI traffic reacts
	if net != null:
		for rc in net.rail_crossings:
			if Vector3(rc["pos"]).distance_to(crossing_pos) < 5.0:
				rc["is_closed"] = is_closed
				rc["approaching"] = approaching
