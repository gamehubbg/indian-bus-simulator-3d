extends CharacterBody3D

## Procedural Indian traffic AI vehicle. Faces LOCAL -Z (front = -Z).
## Follows RoadNetwork lane polylines with Bezier junction connectors, obeys
## signals / rail crossings / speed bumps, avoids traffic and overtakes on right.

const MH = preload("res://scripts/utils/mesh_helper.gd")
const TF = preload("res://scripts/utils/texture_factory.gd")

var kind: String = "car"
var net: RefCounted = null
var lane_id: int = -1
var speed_ms: float = 0.0
var target_speed_ms: float = 0.0
var cruise_speed_ms: float = 14.0
var weather_speed_factor: float = 1.0
var lateral_offset: float = 0.0
var overtake_target_offset: float = 0.0
var ind_state: int = 0
var braking_now: bool = false
var headlights_on: bool = false
var neighbors: Array = []
var player_ref: Node3D = null
var state_text: String = "cruise"
var overtake_count: int = 0

var width: float = 1.65
var height: float = 1.45
var half_len: float = 1.9

var visual_root: Node3D = null
var brake_mat: StandardMaterial3D = null
var headlight_mats: Array = []
var ind_left_mat: StandardMaterial3D = null
var ind_right_mat: StandardMaterial3D = null
var police_red_mat: StandardMaterial3D = null
var police_blue_mat: StandardMaterial3D = null
var brake_lamp_meshes: Array = []

# Path buffer: entries are {"pt": Vector3, "s": float (absolute monotonic), "lane_id": int}
var buf_entries: Array = []
var cursor_s: float = 0.0
var buf_end_s: float = 0.0
var buf_end_lane_id: int = -1
var _buf_prev_road_id: String = ""

var _rng = RandomNumberGenerator.new()
var _variant_seed: int = 0
var _elapsed: float = 0.0
var _follow_slow_timer: float = 0.0
var _overtake_active: bool = false
var _overtake_timer: float = 0.0
var _merge_ind_timer: float = 0.0
var _blocking_vehicle = null
var _overtake_target = null
var _blocker_speed: float = 0.0
var _must_stop_for_signal: bool = false
var _horn_brake_timer: float = 0.0
var _honk_cooldown: float = 0.0
var _ext_fail_count: int = 0


func _ready() -> void:
	add_to_group("traffic")
	collision_layer = 2
	collision_mask = 1
	if visual_root == null:
		visual_root = Node3D.new()
		visual_root.name = "Visual"
		add_child(visual_root)
	_ensure_collision_shape()


func _ensure_collision_shape() -> void:
	var cs: CollisionShape3D = null
	for c in get_children():
		if c is CollisionShape3D:
			cs = c
			break
	if cs == null:
		cs = CollisionShape3D.new()
		cs.name = "CollisionShape3D"
		add_child(cs)
	var bs: BoxShape3D = null
	if not (cs.shape is BoxShape3D):
		bs = BoxShape3D.new()
		cs.shape = bs
	else:
		bs = cs.shape
	bs.size = Vector3(width, height, half_len * 2.0)
	cs.position = Vector3(0.0, height * 0.5, 0.0)


func setup_ai(p_net: RefCounted, p_lane_id: int, start_s: float, p_kind: String = "") -> void:
	net = p_net
	_rng.seed = int(p_lane_id) * 7919 + int(start_s * 13.0) + int(Time.get_ticks_msec())
	_variant_seed = _rng.randi()
	var lane: Dictionary = net.get_lane(p_lane_id) if net != null else {}
	var road_kind: String = String(lane.get("kind", "highway"))
	var road_limit: float = float(lane.get("speed_limit", 80.0))

	if p_kind == "":
		kind = _pick_kind(road_kind)
	else:
		kind = p_kind
	_set_dimensions()
	cruise_speed_ms = _base_cruise_speed() * clampf(min(1.1, road_limit / 60.0), 0.55, 1.12)

	if visual_root == null:
		visual_root = Node3D.new()
		visual_root.name = "Visual"
		add_child(visual_root)
	for c in visual_root.get_children():
		c.queue_free()
	brake_lamp_meshes.clear()
	headlight_mats.clear()
	brake_mat = null
	ind_left_mat = null
	ind_right_mat = null
	police_red_mat = null
	police_blue_mat = null

	_build_visual()
	_ensure_collision_shape()
	reset_to_lane(p_lane_id, start_s)


func _pick_kind(road_kind: String) -> String:
	var kinds: Array = ["car", "suv", "bike", "scooter", "auto", "truck", "tractor", "bus", "police"]
	var weights: Array = [24, 8, 15, 12, 14, 12, 5, 7, 3]
	if road_kind == "city":
		weights[6] = 2
	elif road_kind == "village" or road_kind == "rural":
		weights[6] = 8
	var total: float = 0.0
	for w in weights:
		total += float(w)
	var pick: float = _rng.randf() * total
	for i in range(kinds.size()):
		pick -= float(weights[i])
		if pick <= 0.0:
			return String(kinds[i])
	return "car"


func _set_dimensions() -> void:
	match kind:
		"car":
			width = 1.65; height = 1.45; half_len = 1.9
		"suv":
			width = 1.85; height = 1.82; half_len = 2.25
		"truck":
			width = 2.35; height = 3.05; half_len = 3.75
		"auto":
			width = 1.35; height = 1.78; half_len = 1.35
		"bike", "scooter":
			width = 0.76; height = 1.45; half_len = 0.95
		"tractor":
			width = 1.85; height = 2.15; half_len = 3.25
		"bus":
			width = 2.45; height = 3.05; half_len = 4.75
		"police":
			width = 1.80; height = 1.50; half_len = 2.2
		_:
			width = 1.65; height = 1.45; half_len = 1.9


func _accel_rate() -> float:
	match kind:
		"bike", "scooter", "police": return 2.8
		"car", "suv": return 2.4
		"auto": return 1.8
		"truck": return 1.2
		"bus": return 1.1
		"tractor": return 1.0
		_: return 2.0


func _base_cruise_speed() -> float:
	# Base m/s (on a 60 km/h reference road)
	match kind:
		"car": return _rng.randf_range(15.2, 18.8)
		"suv": return _rng.randf_range(14.5, 17.8)
		"truck": return _rng.randf_range(11.6, 14.4)
		"auto": return _rng.randf_range(7.8, 9.5)
		"bike", "scooter": return _rng.randf_range(11.0, 13.8)
		"tractor": return _rng.randf_range(6.1, 7.3)
		"bus": return _rng.randf_range(12.5, 15.2)
		"police": return _rng.randf_range(16.6, 20.8)
		_: return 14.0


func reset_to_lane(p_lane_id: int, start_s: float) -> void:
	lane_id = p_lane_id
	buf_entries.clear()
	cursor_s = 0.0
	buf_end_s = 0.0
	buf_end_lane_id = p_lane_id
	_buf_prev_road_id = ""
	_follow_slow_timer = 0.0
	_overtake_active = false
	_overtake_timer = 0.0
	_merge_ind_timer = 0.0
	ind_state = 0
	lateral_offset = 0.0
	overtake_target_offset = 0.0
	state_text = "cruise"
	_ext_fail_count = 0

	if net == null:
		return
	var lane: Dictionary = net.get_lane(p_lane_id)
	if lane.is_empty():
		return
	var pts: PackedVector3Array = lane["points"]
	var cum: PackedFloat32Array = lane["cum_dist"]
	var lane_len: float = float(lane["length"])
	var s0: float = clampf(start_s, 0.0, maxf(0.0, lane_len - 1.0))
	var adding: bool = false
	for i in range(pts.size()):
		var local_s: float = float(cum[i])
		if not adding and local_s < s0 and i < pts.size() - 1:
			continue
		adding = true
		buf_entries.append({"pt": pts[i], "s": maxf(0.0, local_s - s0), "lane_id": p_lane_id})
	buf_end_s = float(buf_entries[buf_entries.size() - 1]["s"])
	buf_end_lane_id = p_lane_id
	_buf_prev_road_id = String(lane["road_id"])

	var start_pt: Vector3 = pts[0]
	var tan: Vector3 = Vector3(0.0, 0.0, -1.0)
	for i in range(pts.size()):
		if float(cum[i]) >= s0:
			start_pt = pts[i]
			var i0: int = maxi(0, i - 1)
			var i1: int = mini(pts.size() - 1, i + 1)
			tan = (pts[i1] - pts[i0]).normalized()
			break
	global_position = start_pt
	rotation = Vector3(0.0, atan2(-tan.x, -tan.z), 0.0)
	velocity = Vector3.ZERO
	speed_ms = cruise_speed_ms * 0.7
	target_speed_ms = speed_ms
	_extend_buffer()


func _append_point(p: Vector3, p_lane_id: int) -> void:
	if buf_entries.is_empty():
		buf_end_s = 0.0
	else:
		var last_pt: Vector3 = buf_entries[buf_entries.size() - 1]["pt"]
		buf_end_s += last_pt.distance_to(p)
	buf_entries.append({"pt": p, "s": buf_end_s, "lane_id": p_lane_id})
	buf_end_lane_id = p_lane_id


func _extend_buffer() -> void:
	if net == null:
		return
	var guard: int = 0
	while (buf_end_s - cursor_s) < 210.0 and guard < 8 and buf_entries.size() < 420:
		guard += 1
		var choices: Array = net.lane_next.get(buf_end_lane_id, [])
		if choices.is_empty():
			break
		# Avoid immediate U-turn back onto road just exited when alternatives exist
		var filtered: Array = []
		for c in choices:
			var cl: Dictionary = net.get_lane(int(c))
			if cl.is_empty():
				continue
			if String(cl["road_id"]) == _buf_prev_road_id and choices.size() > 1:
				continue
			filtered.append(int(c))
		if filtered.is_empty():
			filtered = choices
		var weights: Dictionary = net.lane_weights.get(buf_end_lane_id, {})
		var total: float = 0.0
		for c in filtered:
			total += float(weights.get(c, 1.0))
		var pick: float = _rng.randf() * total
		var next_id: int = int(filtered[filtered.size() - 1])
		for c in filtered:
			pick -= float(weights.get(c, 1.0))
			if pick <= 0.0:
				next_id = int(c)
				break
		var next_lane: Dictionary = net.get_lane(next_id)
		if next_lane.is_empty():
			break
		var conn_key: String = "%d_%d" % [buf_end_lane_id, next_id]
		var conn: PackedVector3Array = net.connections.get(conn_key, PackedVector3Array())
		if conn.is_empty():
			var a: Dictionary = net.get_lane(buf_end_lane_id)
			var b: Vector3 = next_lane["points"][0]
			var p0: Vector3 = a["points"][a["points"].size() - 1]
			for k in range(1, 9):
				_append_point(p0.lerp(b, float(k) / 8.0), next_id)
		else:
			for p in conn:
				_append_point(p, next_id)
		var npts: PackedVector3Array = next_lane["points"]
		for k in range(npts.size()):
			if k == 0 and not buf_entries.is_empty():
				var prev_pt: Vector3 = buf_entries[buf_entries.size() - 1]["pt"]
				if prev_pt.distance_to(npts[0]) < 0.25:
					continue
			_append_point(npts[k], next_id)
		_buf_prev_road_id = String(next_lane["road_id"])
		if net.lane_next.get(next_id, []).is_empty():
			break


func _project_on_buffer() -> Dictionary:
	if buf_entries.is_empty():
		return {"s": cursor_s, "lane_id": lane_id, "tan": Vector3(0, 0, -1), "pos": global_position}
	var best_d2: float = INF
	var best_s: float = cursor_s
	var best_lane: int = lane_id
	var best_tan := Vector3(0.0, 0.0, -1.0)
	var best_pos: Vector3 = global_position
	var min_s: float = cursor_s - 32.0
	for i in range(1, buf_entries.size()):
		var e0: Dictionary = buf_entries[i - 1]
		var e1: Dictionary = buf_entries[i]
		var s1: float = float(e1["s"])
		if s1 < min_s:
			continue
		var a: Vector3 = e0["pt"]
		var b: Vector3 = e1["pt"]
		var ab := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var len_sq: float = ab.length_squared()
		var t: float = 0.0
		if len_sq > 0.00001:
			t = clampf(((global_position.x - a.x) * ab.x + (global_position.z - a.z) * ab.z) / len_sq, 0.0, 1.0)
		var proj := Vector3(a.x + ab.x * t, lerpf(a.y, b.y, t), a.z + ab.z * t)
		var d2: float = (global_position.x - proj.x) * (global_position.x - proj.x) + (global_position.z - proj.z) * (global_position.z - proj.z)
		if d2 < best_d2:
			best_d2 = d2
			best_s = lerpf(float(e0["s"]), s1, t)
			best_lane = int(e1["lane_id"])
			best_tan = ab.normalized() if len_sq > 0.00001 else best_tan
			best_pos = proj
	return {"s": best_s, "lane_id": best_lane, "tan": best_tan, "pos": best_pos}


func _sample_buffer_at_s(target_s: float) -> Dictionary:
	if buf_entries.is_empty():
		return {"pos": global_position, "tan": -global_transform.basis.z, "lane_id": lane_id}
	for i in range(1, buf_entries.size()):
		var e0: Dictionary = buf_entries[i - 1]
		var e1: Dictionary = buf_entries[i]
		var s1: float = float(e1["s"])
		if s1 >= target_s:
			var s0: float = float(e0["s"])
			var seg: float = maxf(0.001, s1 - s0)
			var f: float = clampf((target_s - s0) / seg, 0.0, 1.0)
			var a: Vector3 = e0["pt"]
			var b: Vector3 = e1["pt"]
			return {
				"pos": a.lerp(b, f),
				"tan": Vector3(b.x - a.x, 0.0, b.z - a.z).normalized(),
				"lane_id": int(e1["lane_id"])
			}
	var last: Dictionary = buf_entries[buf_entries.size() - 1]
	return {"pos": last["pt"], "tan": _project_on_buffer()["tan"], "lane_id": int(last["lane_id"])}


func _prune_buffer() -> void:
	if buf_entries.size() < 90:
		return
	var cutoff: float = cursor_s - 38.0
	var remove_count: int = 0
	for i in range(buf_entries.size() - 1):
		if float(buf_entries[i]["s"]) < cutoff:
			remove_count += 1
		else:
			break
	if remove_count > 0:
		buf_entries.remove_at(0)
		for k in range(1, remove_count):
			buf_entries.remove_at(0)

# ---------------------------------------------------------------------------
# Procedural exterior meshes (all face local -Z)
# ---------------------------------------------------------------------------

func _paint_color(rng: RandomNumberGenerator) -> Color:
	var cols: Array = [
		Color(0.82, 0.12, 0.12), Color(0.86, 0.86, 0.88), Color(0.95, 0.95, 0.93),
		Color(0.14, 0.34, 0.68), Color(0.58, 0.10, 0.14), Color(0.42, 0.44, 0.47),
		Color(0.12, 0.46, 0.34), Color(0.94, 0.68, 0.12), Color(0.24, 0.24, 0.28)
	]
	return _pick_col(rng, cols)


func _pick_col(rng: RandomNumberGenerator, arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]


func _build_visual() -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = _variant_seed + 1217
	_create_light_materials()

	match kind:
		"car": _build_car(rng)
		"suv": _build_suv(rng)
		"truck": _build_truck(rng)
		"auto": _build_auto(rng)
		"bike": _build_two_wheeler(rng, false)
		"scooter": _build_two_wheeler(rng, true)
		"tractor": _build_tractor(rng)
		"bus": _build_bus(rng)
		"police": _build_police(rng)
		_: _build_car(rng)


func _create_light_materials() -> void:
	brake_mat = MH.make_mat(Color(0.55, 0.05, 0.04), 0.35, 0.0, Color(1.0, 0.10, 0.05), 0.05)
	var hl: StandardMaterial3D = MH.make_mat(Color(0.96, 0.95, 0.82), 0.25, 0.1, Color(1.0, 0.96, 0.78), 0.05)
	headlight_mats = [hl]
	ind_left_mat = MH.make_mat(Color(0.85, 0.42, 0.05), 0.4, 0.0, Color(1.0, 0.55, 0.04), 0.02)
	ind_right_mat = MH.make_mat(Color(0.85, 0.42, 0.05), 0.4, 0.0, Color(1.0, 0.55, 0.04), 0.02)
	police_red_mat = MH.make_mat(Color(0.85, 0.05, 0.05), 0.3, 0.0, Color(1.0, 0.05, 0.05), 0.1)
	police_blue_mat = MH.make_mat(Color(0.05, 0.16, 0.92), 0.3, 0.0, Color(0.10, 0.35, 1.0), 0.1)


func _add_lamps(root: Node3D, front_z: float, rear_z: float, half_w: float, y_front: float, y_rear: float) -> void:
	var hl_mat: Material = headlight_mats[0]
	for s in [-1.0, 1.0]:
		MH.box(root, Vector3(0.22, 0.14, 0.05), Vector3(s * half_w * 0.68, y_front, front_z), hl_mat, Vector3.ZERO, false)
		var bl = MH.box(root, Vector3(0.24, 0.14, 0.05), Vector3(s * half_w * 0.68, y_rear, rear_z), brake_mat, Vector3.ZERO, false)
		brake_lamp_meshes.append(bl)
		var ind_mat: Material = ind_left_mat if s < 0.0 else ind_right_mat
		MH.box(root, Vector3(0.14, 0.10, 0.05), Vector3(s * half_w * 0.94, y_front - 0.02, front_z + 0.02), ind_mat, Vector3.ZERO, false)
		MH.box(root, Vector3(0.14, 0.10, 0.05), Vector3(s * half_w * 0.94, y_rear - 0.02, rear_z - 0.02), ind_mat, Vector3.ZERO, false)


func _add_wheels(root: Node3D, r: float, w: float, xs: Array, zs: Array, y: float) -> void:
	var tire: Material = MH.mat(Color(0.08, 0.08, 0.09), 0.9)
	var rim: Material = MH.mat(Color(0.65, 0.66, 0.68), 0.35, 0.65)
	for x in xs:
		for z in zs:
			MH.cyl(root, r, r, w, Vector3(float(x), y, float(z)), tire, Vector3(0.0, 0.0, 90.0), 10, false)
			MH.cyl(root, r * 0.52, r * 0.52, w + 0.02, Vector3(float(x), y, float(z)), rim, Vector3(0.0, 0.0, 90.0), 8, false)


func _build_car(rng: RandomNumberGenerator) -> void:
	var root = visual_root
	var paint: Material = MH.mat(_paint_color(rng), 0.32, 0.25)
	var glass: Material = MH.mat(Color(0.10, 0.16, 0.22), 0.12, 0.35)
	var dark: Material = MH.mat(Color(0.10, 0.10, 0.11), 0.8)
	var plate: Material = MH.mat(Color(0.96, 0.82, 0.14), 0.6)
	var L: float = half_len * 2.0
	var W: float = width
	MH.box(root, Vector3(W, 0.52, L), Vector3(0.0, 0.58, 0.0), paint)
	MH.box(root, Vector3(W - 0.20, 0.50, L * 0.54), Vector3(0.0, 1.06, 0.12), paint)
	MH.box(root, Vector3(W - 0.24, 0.30, 0.04), Vector3(0.0, 1.10, -L * 0.27 + 0.12), glass, Vector3(0.0, 0.0, 0.0), false)
	MH.box(root, Vector3(W - 0.24, 0.28, 0.04), Vector3(0.0, 1.10, L * 0.27 + 0.12), glass, Vector3.ZERO, false)
	for s in [-1.0, 1.0]:
		MH.box(root, Vector3(0.02, 0.24, L * 0.42), Vector3(s * (W * 0.5 - 0.09), 1.08, 0.12), glass, Vector3.ZERO, false)
		MH.box(root, Vector3(0.10, 0.08, 0.18), Vector3(s * (W * 0.5 + 0.07), 0.95, -0.95), dark, Vector3.ZERO, false)
	MH.box(root, Vector3(W * 0.96, 0.16, 0.10), Vector3(0.0, 0.36, -L * 0.5 - 0.03), dark, Vector3.ZERO, false)
	MH.box(root, Vector3(W * 0.96, 0.16, 0.10), Vector3(0.0, 0.36, L * 0.5 + 0.03), dark, Vector3.ZERO, false)
	MH.box(root, Vector3(0.34, 0.10, 0.02), Vector3(0.0, 0.46, -L * 0.5 - 0.08), plate, Vector3.ZERO, false)
	_add_lamps(root, -L * 0.5 - 0.06, L * 0.5 + 0.06, W * 0.5, 0.72, 0.72)
	_add_wheels(root, 0.31, 0.17, [-W * 0.5, W * 0.5], [-1.15, 1.15], 0.31)


func _build_suv(rng: RandomNumberGenerator) -> void:
	var root = visual_root
	var paint: Material = MH.mat(_paint_color(rng), 0.36, 0.22)
	var glass: Material = MH.mat(Color(0.10, 0.16, 0.22), 0.12, 0.35)
	var dark: Material = MH.mat(Color(0.09, 0.09, 0.10), 0.85)
	var L: float = half_len * 2.0
	var W: float = width
	MH.box(root, Vector3(W, 0.66, L), Vector3(0.0, 0.70, 0.0), paint)
	MH.box(root, Vector3(W - 0.14, 0.66, L * 0.66), Vector3(0.0, 1.32, 0.28), paint)
	MH.box(root, Vector3(W - 0.20, 0.38, 0.05), Vector3(0.0, 1.38, -L * 0.33 + 0.28), glass, Vector3.ZERO, false)
	MH.box(root, Vector3(W - 0.20, 0.34, 0.05), Vector3(0.0, 1.38, L * 0.33 + 0.28), glass, Vector3.ZERO, false)
	for s in [-1.0, 1.0]:
		MH.box(root, Vector3(0.02, 0.32, L * 0.52), Vector3(s * (W * 0.5 - 0.07), 1.36, 0.28), glass, Vector3.ZERO, false)
		MH.box(root, Vector3(0.05, 0.06, L * 0.55), Vector3(s * (W * 0.5 - 0.16), 1.70, 0.28), dark, Vector3.ZERO, false)
		MH.box(root, Vector3(0.12, 0.10, 0.20), Vector3(s * (W * 0.5 + 0.08), 1.10, -1.2), dark, Vector3.ZERO, false)
	MH.cyl(root, 0.30, 0.30, 0.18, Vector3(0.0, 1.18, L * 0.5 + 0.10), dark, Vector3(0.0, 0.0, 90.0), 10, false)
	MH.box(root, Vector3(W * 0.92, 0.22, 0.12), Vector3(0.0, 0.45, -L * 0.5 - 0.05), dark, Vector3.ZERO, false)
	_add_lamps(root, -L * 0.5 - 0.07, L * 0.5 + 0.07, W * 0.5, 0.88, 0.88)
	_add_wheels(root, 0.37, 0.20, [-W * 0.5, W * 0.5], [-1.42, 1.42], 0.37)


func _build_truck(rng: RandomNumberGenerator) -> void:
	var root = visual_root
	var cab_cols: Array = [Color(0.80, 0.12, 0.10), Color(0.12, 0.32, 0.70), Color(0.12, 0.52, 0.26), Color(0.95, 0.68, 0.10)]
	var cab_paint: Material = MH.mat(_pick_col(rng, cab_cols), 0.42, 0.18)
	var tarp_cols: Array = [Color(0.12, 0.42, 0.26), Color(0.12, 0.30, 0.58), Color(0.18, 0.20, 0.22)]
	var tarp: Material = MH.mat(_pick_col(rng, tarp_cols), 0.9)
	var wood: Material = MH.mat(Color(0.46, 0.30, 0.16), 0.85)
	var stripe: Material = MH.mat(Color(0.96, 0.80, 0.16), 0.6)
	var glass: Material = MH.mat(Color(0.10, 0.16, 0.22), 0.15, 0.3)
	var dark: Material = MH.mat(Color(0.10, 0.10, 0.11), 0.85)
	var W: float = width
	# Cab (front)
	MH.box(root, Vector3(W, 1.72, 2.05), Vector3(0.0, 1.15, -2.62), cab_paint)
	MH.box(root, Vector3(W - 0.22, 0.60, 0.06), Vector3(0.0, 1.62, -3.66), glass, Vector3.ZERO, false)
	for s in [-1.0, 1.0]:
		MH.box(root, Vector3(0.02, 0.55, 0.95), Vector3(s * (W * 0.5 - 0.11), 1.60, -2.85), glass, Vector3.ZERO, false)
	MH.box(root, Vector3(W * 0.96, 0.20, 0.12), Vector3(0.0, 0.42, -3.72), dark, Vector3.ZERO, false)
	# Cargo bed + tarp
	MH.box(root, Vector3(W, 1.32, 4.85), Vector3(0.0, 1.05, 1.22), wood)
	MH.box(root, Vector3(W + 0.04, 0.55, 4.80), Vector3(0.0, 2.18, 1.22), tarp)
	for s in [-1.0, 1.0]:
		MH.box(root, Vector3(0.03, 0.12, 4.70), Vector3(s * (W * 0.5 + 0.02), 1.50, 1.22), stripe, Vector3.ZERO, false)
		MH.box(root, Vector3(0.03, 0.08, 4.70), Vector3(s * (W * 0.5 + 0.02), 1.22, 1.22), cab_paint, Vector3.ZERO, false)
	MH.label3d(root, "HORN OK PLEASE", Vector3(0.0, 1.30, 3.68), 40, Color(0.98, 0.92, 0.42), Color(0, 0, 0, 1), Vector3.ZERO, 0.017, false, 6)
	_add_lamps(root, -3.74, 3.68, W * 0.5, 0.80, 0.75)
	_add_wheels(root, 0.47, 0.24, [-W * 0.5 + 0.08, W * 0.5 - 0.08], [-2.55, 1.40, 2.45], 0.47)
	for z in [1.40, 2.45]:
		for s in [-1.0, 1.0]:
			MH.box(root, Vector3(0.36, 0.42, 0.04), Vector3(s * (W * 0.5 + 0.06), 0.48, z + 0.52), dark, Vector3.ZERO, false)


func _build_auto(rng: RandomNumberGenerator) -> void:
	var root = visual_root
	var yellow: Material = MH.mat(Color(0.96, 0.74, 0.08), 0.38, 0.15)
	var canopy: Material = MH.mat(Color(0.10, 0.34, 0.18), 0.9)
	var dark: Material = MH.mat(Color(0.08, 0.08, 0.09), 0.85)
	var glass: Material = MH.mat(Color(0.14, 0.20, 0.24), 0.2, 0.25)
	var W: float = width
	MH.box(root, Vector3(W, 0.68, 2.55), Vector3(0.0, 0.56, 0.0), yellow)
	MH.box(root, Vector3(W - 0.14, 0.58, 1.72), Vector3(0.0, 1.42, 0.25), canopy)
	MH.box(root, Vector3(W + 0.04, 0.08, 1.80), Vector3(0.0, 1.72, 0.25), yellow)
	MH.box(root, Vector3(W * 0.72, 0.42, 0.05), Vector3(0.0, 1.16, -0.62), glass, Vector3.ZERO, false)
	for s in [-1.0, 1.0]:
		for z in [-0.55, 1.05]:
			MH.cyl(root, 0.025, 0.025, 0.60, Vector3(s * (W * 0.5 - 0.07), 1.12, z), dark, Vector3.ZERO, 6, false)
	MH.box(root, Vector3(0.55, 0.30, 0.22), Vector3(0.0, 0.95, -1.25), dark, Vector3.ZERO, false)
	MH.cyl(root, 0.035, 0.035, 0.62, Vector3(0.0, 0.95, -1.32), dark, Vector3(0.0, 0.0, 60.0), 6, false)
	MH.label3d(root, "AUTO", Vector3(0.0, 1.52, -1.30), 34, Color(0.10, 0.10, 0.10), Color(0.98, 0.78, 0.08, 1), Vector3(0.0, 180.0, 0.0), 0.012, false, 4)
	_add_lamps(root, -1.30, 1.30, W * 0.5, 0.68, 0.68)
	_add_wheels(root, 0.26, 0.13, [0.0], [-1.05], 0.26)
	_add_wheels(root, 0.26, 0.14, [-0.58, 0.58], [0.85], 0.26)


func _build_two_wheeler(rng: RandomNumberGenerator, is_scooter: bool) -> void:
	var root = visual_root
	var body_cols: Array = [Color(0.82, 0.10, 0.12), Color(0.12, 0.40, 0.68), Color(0.14, 0.14, 0.16), Color(0.94, 0.62, 0.10), Color(0.12, 0.52, 0.32)]
	var body: Material = MH.mat(_pick_col(rng, body_cols), 0.35, 0.25)
	var dark: Material = MH.mat(Color(0.08, 0.08, 0.09), 0.9)
	var helmet_cols: Array = [Color(0.95, 0.78, 0.10), Color(0.92, 0.20, 0.16), Color(0.16, 0.55, 0.85), Color(0.92, 0.92, 0.92)]
	var helmet: Material = MH.mat(_pick_col(rng, helmet_cols), 0.25, 0.1)
	var shirt: Material = MH.mat(_paint_color(rng), 0.8)
	var skin: Material = MH.mat(Color(0.60, 0.45, 0.34), 0.8)
	_add_wheels(root, 0.31, 0.12, [0.0], [-0.68, 0.68], 0.31)
	if is_scooter:
		MH.box(root, Vector3(0.42, 0.10, 1.05), Vector3(0.0, 0.42, 0.05), dark)
		MH.box(root, Vector3(0.48, 0.62, 0.14), Vector3(0.0, 0.72, -0.62), body, Vector3(18.0, 0.0, 0.0), false)
		MH.box(root, Vector3(0.38, 0.30, 0.60), Vector3(0.0, 0.66, 0.45), body)
	else:
		MH.box(root, Vector3(0.30, 0.30, 0.85), Vector3(0.0, 0.55, 0.0), dark)
		MH.box(root, Vector3(0.40, 0.18, 0.45), Vector3(0.0, 0.86, 0.30), body)
		MH.box(root, Vector3(0.36, 0.36, 0.28), Vector3(0.0, 0.78, -0.62), body)
	MH.box(root, Vector3(0.62, 0.06, 0.06), Vector3(0.0, 1.02, -0.76), dark, Vector3.ZERO, false)
	MH.cyl(root, 0.03, 0.03, 0.60, Vector3(0.0, 0.78, -0.70), dark, Vector3(0.0, 0.0, 55.0), 6, false)
	# Rider
	MH.box(root, Vector3(0.36, 0.48, 0.22), Vector3(0.0, 1.22, 0.18), shirt, Vector3(18.0, 0.0, 0.0), false)
	MH.sphere(root, 0.13, Vector3(0.0, 1.55, 0.05), skin)
	MH.sphere(root, 0.145, Vector3(0.0, 1.58, 0.05), helmet, Vector3(1.0, 0.85, 1.0))
	if (rng.randi() % 3) == 0:
		MH.box(root, Vector3(0.32, 0.42, 0.20), Vector3(0.0, 1.20, 0.62), shirt, Vector3(8.0, 0.0, 0.0), false)
		MH.sphere(root, 0.145, Vector3(0.0, 1.52, 0.64), helmet)
	# Lamps
	var hl: Material = headlight_mats[0]
	MH.box(root, Vector3(0.18, 0.14, 0.05), Vector3(0.0, 0.72, -0.92), hl, Vector3.ZERO, false)
	headlight_mats.append(hl)
	MH.box(root, Vector3(0.16, 0.10, 0.05), Vector3(0.0, 0.72, 0.92), brake_mat, Vector3.ZERO, false)
	brake_lamp_meshes.append(root.get_child(root.get_child_count() - 1))
	MH.box(root, Vector3(0.09, 0.08, 0.05), Vector3(-0.22, 0.72, -0.88), ind_left_mat, Vector3.ZERO, false)
	MH.box(root, Vector3(0.09, 0.08, 0.05), Vector3(0.22, 0.72, -0.88), ind_right_mat, Vector3.ZERO, false)


func _build_tractor(rng: RandomNumberGenerator) -> void:
	var root = visual_root
	var body_cols: Array = [Color(0.82, 0.10, 0.10), Color(0.10, 0.34, 0.68), Color(0.94, 0.62, 0.08)]
	var paint: Material = MH.mat(_pick_col(rng, body_cols), 0.4, 0.2)
	var dark: Material = MH.mat(Color(0.08, 0.08, 0.09), 0.9)
	var rim: Material = MH.mat(Color(0.94, 0.72, 0.12), 0.5, 0.2)
	var trolley: Material = MH.mat(Color(0.48, 0.32, 0.16), 0.85)
	# Tractor chassis & hood
	MH.box(root, Vector3(1.00, 0.55, 2.10), Vector3(0.0, 0.72, -0.80), dark)
	MH.box(root, Vector3(0.80, 0.72, 1.10), Vector3(0.0, 1.12, -2.05), paint)
	MH.cyl(root, 0.055, 0.055, 1.05, Vector3(-0.38, 1.52, -1.45), dark, Vector3.ZERO, 8, false)
	MH.box(root, Vector3(0.90, 0.20, 0.30), Vector3(0.0, 1.50, -0.05), paint)
	# Driver
	MH.box(root, Vector3(0.34, 0.42, 0.22), Vector3(0.0, 1.68, 0.10), MH.mat(Color(0.90, 0.86, 0.76), 0.8), Vector3.ZERO, false)
	MH.sphere(root, 0.13, Vector3(0.0, 1.98, 0.10), MH.mat(Color(0.60, 0.45, 0.34), 0.8))
	# Big rear wheels with lug rims, small front wheels
	for s in [-1.0, 1.0]:
		MH.cyl(root, 0.62, 0.62, 0.30, Vector3(s * 0.80, 0.62, 0.40), dark, Vector3(0.0, 0.0, 90.0), 12, false)
		MH.cyl(root, 0.36, 0.36, 0.32, Vector3(s * 0.80, 0.62, 0.40), rim, Vector3(0.0, 0.0, 90.0), 10, false)
		MH.cyl(root, 0.32, 0.32, 0.18, Vector3(s * 0.62, 0.32, -2.15), dark, Vector3(0.0, 0.0, 90.0), 10, false)
	# Hitched trolley
	MH.box(root, Vector3(1.70, 0.90, 2.75), Vector3(0.0, 1.00, 2.35), trolley)
	MH.box(root, Vector3(1.74, 0.10, 2.80), Vector3(0.0, 1.48, 2.35), paint)
	_add_wheels(root, 0.42, 0.22, [-0.82, 0.82], [2.35], 0.42)
	_add_lamps(root, -2.62, 3.76, 0.62, 1.05, 0.90)


func _build_bus(rng: RandomNumberGenerator) -> void:
	var root = visual_root
	var liveries: Array = [
		[Color(0.96, 0.94, 0.88), Color(0.92, 0.34, 0.08), Color(0.06, 0.34, 0.18), "band"],
		[Color(0.94, 0.95, 0.96), Color(0.08, 0.28, 0.62), Color(0.98, 0.62, 0.08), "stripe"],
		[Color(0.78, 0.12, 0.12), Color(0.97, 0.94, 0.86), Color(0.15, 0.15, 0.18), "double_band"]
	]
	var liv: Array = _pick_col(rng, liveries)
	var bus_mat: Material = TF.livery_material(liv[0], liv[1], liv[2], String(liv[3]))
	var glass: Material = MH.mat(Color(0.08, 0.13, 0.18), 0.12, 0.35)
	var dark: Material = MH.mat(Color(0.10, 0.10, 0.11), 0.8)
	var L: float = half_len * 2.0
	var W: float = width
	MH.box(root, Vector3(W, 2.25, L), Vector3(0.0, 1.55, 0.0), bus_mat)
	MH.box(root, Vector3(W + 0.02, 0.72, L * 0.92), Vector3(0.0, 2.12, 0.0), glass, Vector3.ZERO, false)
	MH.box(root, Vector3(W - 0.24, 0.92, 0.05), Vector3(0.0, 2.10, -L * 0.5 - 0.03), glass, Vector3.ZERO, false)
	MH.box(root, Vector3(W * 0.92, 0.16, 0.10), Vector3(0.0, 0.42, -L * 0.5 - 0.05), dark, Vector3.ZERO, false)
	MH.box(root, Vector3(W * 0.92, 0.16, 0.10), Vector3(0.0, 0.42, L * 0.5 + 0.05), dark, Vector3.ZERO, false)
	var dest: String = "EXPRESS" if (rng.randi() % 2) == 0 else "सिटी बस"
	MH.label3d(root, dest, Vector3(0.0, 2.70, -L * 0.5 - 0.07), 38, Color(0.98, 0.82, 0.16), Color(0, 0, 0, 1), Vector3(0.0, 180.0, 0.0), 0.016, false, 5)
	if (rng.randi() % 2) == 0:
		MH.box(root, Vector3(W * 0.85, 0.08, L * 0.82), Vector3(0.0, 2.72, 0.15), dark, Vector3.ZERO, false)
	_add_lamps(root, -L * 0.5 - 0.08, L * 0.5 + 0.08, W * 0.5, 0.85, 0.85)
	_add_wheels(root, 0.48, 0.25, [-W * 0.5 + 0.08, W * 0.5 - 0.08], [-3.20, 2.45], 0.48)


func _build_police(rng: RandomNumberGenerator) -> void:
	var root = visual_root
	var white: Material = MH.mat(Color(0.96, 0.96, 0.96), 0.30, 0.15)
	var blue: Material = MH.mat(Color(0.08, 0.20, 0.52), 0.4)
	var red: Material = MH.mat(Color(0.78, 0.10, 0.10), 0.4)
	var glass: Material = MH.mat(Color(0.10, 0.16, 0.22), 0.12, 0.35)
	var dark: Material = MH.mat(Color(0.10, 0.10, 0.11), 0.8)
	var L: float = half_len * 2.0
	var W: float = width
	MH.box(root, Vector3(W, 0.54, L), Vector3(0.0, 0.58, 0.0), white)
	MH.box(root, Vector3(W - 0.20, 0.52, L * 0.54), Vector3(0.0, 1.06, 0.12), white)
	MH.box(root, Vector3(W - 0.24, 0.32, 0.04), Vector3(0.0, 1.10, -L * 0.27 + 0.12), glass, Vector3.ZERO, false)
	MH.box(root, Vector3(W - 0.24, 0.30, 0.04), Vector3(0.0, 1.10, L * 0.27 + 0.12), glass, Vector3.ZERO, false)
	MH.box(root, Vector3(W + 0.01, 0.14, L * 0.98), Vector3(0.0, 0.66, 0.0), blue, Vector3.ZERO, false)
	MH.box(root, Vector3(W + 0.02, 0.06, L * 0.98), Vector3(0.0, 0.58, 0.0), red, Vector3.ZERO, false)
	for s in [-1.0, 1.0]:
		MH.label3d(root, "POLICE", Vector3(s * (W * 0.5 + 0.04), 1.05, 0.0), 34, Color(0.08, 0.18, 0.52), Color(1, 1, 1, 0), Vector3(0.0, 90.0 * s, 0.0), 0.014, false, 0)
	MH.box(root, Vector3(0.90, 0.10, 0.24), Vector3(0.0, 1.38, 0.10), dark, Vector3.ZERO, false)
	MH.box(root, Vector3(0.38, 0.14, 0.20), Vector3(-0.22, 1.46, 0.10), police_red_mat, Vector3.ZERO, false)
	MH.box(root, Vector3(0.38, 0.14, 0.20), Vector3(0.22, 1.46, 0.10), police_blue_mat, Vector3.ZERO, false)
	_add_lamps(root, -L * 0.5 - 0.06, L * 0.5 + 0.06, W * 0.5, 0.72, 0.72)
	_add_wheels(root, 0.32, 0.18, [-W * 0.5, W * 0.5], [-1.35, 1.35], 0.32)

# ---------------------------------------------------------------------------
# Driving logic
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_elapsed += delta
	_honk_cooldown = maxf(0.0, _honk_cooldown - delta)
	_horn_brake_timer = maxf(0.0, _horn_brake_timer - delta)
	if net == null or buf_entries.is_empty():
		velocity.y -= 18.0 * delta
		move_and_slide()
		return

	var fwd: Vector3 = -global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right: Vector3 = Vector3(-fwd.z, 0.0, fwd.x)

	var proj: Dictionary = _project_on_buffer()
	var proj_s: float = float(proj["s"])
	cursor_s = maxf(cursor_s + minf(speed_ms * delta * 0.35, 6.0 * delta), proj_s - 2.0)
	if proj_s > cursor_s:
		cursor_s = proj_s
	var new_lane_id: int = int(proj["lane_id"])
	if new_lane_id != lane_id:
		lane_id = new_lane_id
	_follow_slow_timer = 0.0
	_blocking_vehicle = null
	_blocker_speed = 0.0
	_must_stop_for_signal = false

	_extend_buffer()
	_prune_buffer()

	# Lateral overtake smoothing
	var lat_rate: float = 2.2 if absf(overtake_target_offset) > 0.1 else 1.6
	lateral_offset = move_toward(lateral_offset, overtake_target_offset, delta * lat_rate)

	# Lookahead steering
	var lookahead: float = clampf(speed_ms * 0.9, 6.0, 18.0)
	var sample: Dictionary = _sample_buffer_at_s(cursor_s + lookahead)
	var target_pt: Vector3 = sample["pos"]
	var seg_right: Vector3 = Vector3(-sample["tan"].z, 0.0, sample["tan"].x)
	target_pt += seg_right * lateral_offset
	var to_target: Vector3 = Vector3(target_pt.x - global_position.x, 0.0, target_pt.z - global_position.z)
	var desired_yaw: float = rotation.y
	if to_target.length_squared() > 0.01:
		var dir: Vector3 = to_target.normalized()
		desired_yaw = atan2(-dir.x, -dir.z)
	var steer_rate: float = clampf(1.8 / maxf(1.0, speed_ms * 0.25), 0.6, 2.4)
	var new_yaw: float = lerp_angle(rotation.y, desired_yaw, clampf(steer_rate * delta, 0.0, 1.0))
	rotation = Vector3(0.0, new_yaw, 0.0)
	fwd = Vector3(-sin(new_yaw), 0.0, -cos(new_yaw))
	right = Vector3(-fwd.z, 0.0, fwd.x)

	var desired: float = _compute_desired_speed(delta, fwd, right, proj)
	_try_overtake(delta, desired, fwd, right)

	braking_now = desired < speed_ms - 0.35
	target_speed_ms = desired
	var rate: float = _accel_rate() if desired > speed_ms else (7.5 if desired < speed_ms - 4.0 else 4.5)
	speed_ms = maxf(0.0, move_toward(speed_ms, desired, rate * delta))

	velocity = fwd * speed_ms
	if is_on_floor():
		velocity.y = -2.0
	else:
		velocity.y = maxf(-20.0, velocity.y - 18.0 * delta)
	move_and_slide()

	_update_lights()


func _compute_desired_speed(delta: float, fwd: Vector3, right: Vector3, proj: Dictionary) -> float:
	var lane: Dictionary = net.get_lane(lane_id)
	if lane.is_empty():
		return cruise_speed_ms * weather_speed_factor * 0.8
	var lane_limit: float = float(lane.get("speed_limit", 60.0))
	var road_factor: float = clampf(lane_limit / 70.0, 0.55, 1.12)
	var desired: float = cruise_speed_ms * weather_speed_factor * road_factor

	# Curve slowdown
	var ahead: Dictionary = _sample_buffer_at_s(cursor_s + 18.0)
	var a: Vector2 = Vector2(fwd.x, fwd.z)
	var b: Vector2 = Vector2(ahead["tan"].x, ahead["tan"].z)
	if a.length_squared() > 0.01 and b.length_squared() > 0.01:
		var ang: float = absf(a.angle_to(b.normalized()))
		if ang > 0.25:
			var curve_cap: float = lerpf(18.0, 8.0, clampf(ang / 1.2, 0.0, 1.0))
			if kind == "truck" or kind == "bus" or kind == "tractor":
				curve_cap *= 0.85
			desired = minf(desired, curve_cap)

	state_text = "cruise"

	# Traffic signal at end of current lane
	var pts: PackedVector3Array = lane["points"]
	var cum: PackedFloat32Array = lane["cum_dist"]
	if pts.size() > 1:
		var best_idx: int = 0
		var best_d2: float = INF
		for i in range(pts.size()):
			var p: Vector3 = pts[i]
			var dx: float = global_position.x - p.x
			var dz: float = global_position.z - p.z
			var d2: float = dx * dx + dz * dz
			if d2 < best_d2:
				best_d2 = d2
				best_idx = i
		var d_to_end: float = float(lane["length"]) - float(cum[best_idx])
		var end_node: String = String(lane["end_node"])
		if d_to_end < 45.0 and net.signals_by_node.has(end_node):
			var sig = net.signals_by_node[end_node]
			var tan_end: Vector3 = (pts[pts.size() - 1] - pts[maxi(0, pts.size() - 4)]).normalized()
			var green: bool = true
			if sig != null and sig.has_method("is_green_for_dir"):
				green = bool(sig.call("is_green_for_dir", tan_end))
			if not green:
				_must_stop_for_signal = true
				var allow: float = sqrt(2.0 * 3.8 * maxf(0.0, d_to_end - 10.0))
				desired = minf(desired, allow)
				if d_to_end < 14.0:
					state_text = "stop"

	# Railway crossings
	for rc in net.rail_crossings:
		if not (bool(rc.get("is_closed", false)) or bool(rc.get("approaching", false))):
			continue
		var rpos: Vector3 = rc["pos"]
		var to_rc: Vector3 = Vector3(rpos.x - global_position.x, 0.0, rpos.z - global_position.z)
		var d: float = to_rc.length()
		var stop_r: float = float(rc.get("stop_radius", 48.0))
		if d < stop_r and d > 0.01 and fwd.dot(to_rc / d) > 0.45:
			var allow: float = sqrt(2.0 * 3.8 * maxf(0.0, d - 13.0))
			desired = minf(desired, allow)
			if d < 18.0 and desired < 0.6:
				state_text = "stop"

	# Speed bumps
	for sb in net.speed_bumps:
		var bpos: Vector3 = sb["pos"]
		var to_b: Vector3 = Vector3(bpos.x - global_position.x, 0.0, bpos.z - global_position.z)
		var d: float = to_b.length()
		if d < 14.0 and d > 0.01 and fwd.dot(to_b / d) > 0.0:
			desired = minf(desired, 5.0)

	# Forward physics ray (static world + player bus)
	var space = get_world_3d().direct_space_state
	var from: Vector3 = global_position + Vector3(0.0, 0.85, 0.0)
	var ray_len: float = half_len + maxf(6.0, speed_ms * 2.2)
	var to: Vector3 = from + fwd * ray_len
	var excl: Array[RID] = [get_rid()]
	var query = PhysicsRayQueryParameters3D.create(from, to, 1, excl)
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		var hit_d: float = from.distance_to(hit["position"]) - half_len
		var gap: float = 3.5 + speed_ms * 1.1
		if hit_d < gap:
			var collider = hit["collider"]
			if collider is CharacterBody3D or collider is VehicleBody3D or collider is RigidBody3D:
				desired = minf(desired, speed_ms * clampf(hit_d / maxf(1.0, gap), 0.0, 1.0))
				if hit_d < 2.5:
					desired = 0.0
				state_text = "brake_light"
			else:
				var allow: float = sqrt(2.0 * 4.0 * maxf(0.0, hit_d - 2.0))
				desired = minf(desired, allow)
				if hit_d < 3.0:
					desired = 0.0
				state_text = "stop"

	# Neighbors: follow slower vehicles ahead in our lane
	for nb in neighbors:
		if nb == null or not is_instance_valid(nb) or nb == self:
			continue
		var nb_pos: Vector3 = nb.global_position
		var rel: Vector3 = nb_pos - global_position
		var along: float = rel.dot(fwd)
		var side: float = absf(rel.dot(right))
		var reach: float = half_len + float(nb.half_len) + maxf(5.0, speed_ms * 1.2) + 10.0
		var lat_thresh: float = width * 0.5 + float(nb.width) * 0.5 - 0.25
		if along > 0.0 and along < reach and side < lat_thresh:
			var bumper_gap: float = along - (half_len + float(nb.half_len))
			var max_gap: float = 3.5 + speed_ms * 1.1
			var v_allow: float = maxf(0.0, float(nb.speed_ms) - (max_gap - bumper_gap) * 1.4)
			if v_allow < desired:
				desired = v_allow
				_blocking_vehicle = nb
				_blocker_speed = float(nb.speed_ms)
				_follow_slow_timer += delta
				state_text = "stop" if desired < 0.6 else "follow"

	# Player bus direct avoidance
	if player_ref != null and is_instance_valid(player_ref):
		var rel_p: Vector3 = player_ref.global_position - global_position
		var along_p: float = rel_p.dot(fwd)
		var side_p: float = absf(rel_p.dot(right))
		if along_p > 0.0 and along_p < half_len + 8.0 and side_p < width * 0.5 + 1.6:
			desired = minf(desired, maxf(0.0, along_p - half_len - 2.0) * 1.2)
			if _honk_cooldown <= 0.0 and _rng.randf() < 0.35:
				_honk_cooldown = 4.0
				_play_horn()

	if _horn_brake_timer > 0.0:
		desired = minf(desired, cruise_speed_ms * 0.4)
	return maxf(0.0, desired)


func _has_oncoming_traffic(fwd: Vector3, max_dist: float) -> bool:
	for nb in neighbors:
		if nb == null or not is_instance_valid(nb) or nb == self:
			continue
		var n_fwd: Vector3 = -nb.global_transform.basis.z
		n_fwd = Vector3(n_fwd.x, 0.0, n_fwd.z).normalized()
		if n_fwd.dot(fwd) > -0.6:
			continue
		var rel: Vector3 = nb.global_position - global_position
		var along: float = rel.dot(fwd)
		var side: float = absf(rel.dot(Vector3(-fwd.z, 0.0, fwd.x)))
		if along > 0.0 and along < max_dist and side < 4.5:
			return true
	return false


func _try_overtake(delta: float, desired: float, fwd: Vector3, right: Vector3) -> void:
	if _overtake_active:
		_overtake_timer += delta
		var done: bool = _overtake_timer > 8.0
		var ref_veh = _overtake_target if (_overtake_target != null and is_instance_valid(_overtake_target)) else _blocking_vehicle
		if ref_veh != null and is_instance_valid(ref_veh):
			var rel: Vector3 = ref_veh.global_position - global_position
			if rel.dot(fwd) < -(half_len + float(ref_veh.half_len) + 3.0):
				done = true
			elif rel.dot(fwd) > (half_len + float(ref_veh.half_len) + 40.0):
				done = true
		if _must_stop_for_signal or _has_oncoming_traffic(fwd, 85.0):
			done = true
		if done:
			_overtake_active = false
			_overtake_target = null
			overtake_target_offset = 0.0
			ind_state = 1
			_merge_ind_timer = 0.0
			state_text = "merge_left"
		return

	if ind_state == 1:
		_merge_ind_timer += delta
		if absf(lateral_offset) < 0.25 or _merge_ind_timer > 3.5:
			ind_state = 0
			state_text = "cruise"

	if _must_stop_for_signal or _blocking_vehicle == null or not is_instance_valid(_blocking_vehicle):
		return
	if not (_blocker_speed < desired * 0.8 or speed_ms < 7.0):
		return
	if _follow_slow_timer < 2.2:
		return

	var lane: Dictionary = net.get_lane(lane_id)
	var road: Dictionary = net.get_road(String(lane.get("road_id", "")))
	var lanes_total: int = int(road.get("lanes", 2))
	var lane_w: float = float(road.get("lane_width", 3.4))
	var offset: float = 0.0

	if lanes_total >= 4:
		var per_dir: int = lanes_total / 2
		var li: int = int(lane.get("lane_idx", 0))
		if li == 0:
			offset = 2.2
		else:
			offset = clampf(lane_w * float(per_dir - li), 2.2, 3.6)
	else:
		# Two-lane road: only pull out if no oncoming vehicle within 115m
		if _has_oncoming_traffic(fwd, 115.0):
			return
		offset = clampf(lane_w, 2.6, 3.6)

	overtake_target_offset = offset
	_overtake_active = true
	_overtake_target = _blocking_vehicle
	_overtake_timer = 0.0
	_follow_slow_timer = 0.0
	ind_state = 2
	state_text = "overtake"
	overtake_count += 1


func set_night_mode(on: bool) -> void:
	headlights_on = on
	_update_lights()


func _update_lights() -> void:
	if brake_mat != null:
		brake_mat.emission_energy_multiplier = 2.8 if braking_now else 0.05
		brake_mat.albedo_color = Color(0.95, 0.08, 0.05) if braking_now else Color(0.48, 0.05, 0.04)
	var hl_energy: float = 2.4 if headlights_on else 0.05
	for m in headlight_mats:
		if m is StandardMaterial3D:
			m.emission_energy_multiplier = hl_energy
	var blink: bool = fmod(_elapsed * 1.5, 1.0) < 0.5
	var left_on: bool = blink and (ind_state == 1 or ind_state == 3)
	var right_on: bool = blink and (ind_state == 2 or ind_state == 3)
	if ind_left_mat != null:
		ind_left_mat.emission_energy_multiplier = 2.6 if left_on else 0.02
	if ind_right_mat != null:
		ind_right_mat.emission_energy_multiplier = 2.6 if right_on else 0.02
	if kind == "police":
		var red_on: bool = fmod(_elapsed * 3.0, 1.0) < 0.5
		if police_red_mat != null:
			police_red_mat.emission_energy_multiplier = 4.0 if red_on else 0.08
		if police_blue_mat != null:
			police_blue_mat.emission_energy_multiplier = 0.08 if red_on else 4.0


func notify_player_horn(honk_pos: Vector3) -> void:
	if global_position.distance_to(honk_pos) > 65.0 or _honk_cooldown > 0.0:
		return
	_honk_cooldown = 4.0
	if _rng.randf() < 0.35:
		_play_horn()
	var fwd: Vector3 = -global_transform.basis.z
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var to_h: Vector3 = Vector3(honk_pos.x - global_position.x, 0.0, honk_pos.z - global_position.z)
	if to_h.length() > 0.01 and fwd.dot(to_h.normalized()) > 0.35:
		_horn_brake_timer = 1.2
		if overtake_target_offset <= 0.01:
			lateral_offset = maxf(-0.6, lateral_offset - 0.5)


func _play_horn() -> void:
	var root = get_tree().root if get_tree() != null else null
	var snd = root.get_node_or_null("Sound") if root != null else null
	if snd != null and snd.has_method("play_3d"):
		snd.play_3d(self, "horn", -10.0, _rng.randf_range(0.92, 1.08), 65.0)
