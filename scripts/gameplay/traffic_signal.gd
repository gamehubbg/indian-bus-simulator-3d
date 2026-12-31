extends Node3D

## 4-arm Indian junction traffic signal.
## `is_green_for_dir(dir_vec)` is queried by AI vehicles via RoadNetwork.signals_by_node.
## Cycle: NS green 13s -> NS amber 2.5s -> all-red 1.5s -> EW green 13s -> EW amber 2.5s -> all-red 1.5s (34s loop)

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")

var node_id: String = ""
var phase_offset: float = 0.0
var cycle_t: float = 0.0
var lamps: Dictionary = {} # "ns_red", "ns_yel", "ns_grn", "ew_red", "ew_yel", "ew_grn" -> StandardMaterial3D
var timer_label: Label3D = null
var last_label_sec: int = -1

const G_CYCLE := 34.0

func _ready() -> void:
	cycle_t = fposmod(phase_offset, G_CYCLE)
	_build_poles()
	_apply_lamps()

func _build_poles() -> void:
	var pole_mat := MeshHelper.mat(Color(0.20, 0.22, 0.24), 0.55, 0.4)
	var box_mat := MeshHelper.mat(Color(0.07, 0.08, 0.09), 0.5, 0.1)
	var hood_mat := MeshHelper.mat(Color(0.05, 0.05, 0.06), 0.6)

	# Create unique lamp materials once per colour slot
	for prefix in ["ns", "ew"]:
		lamps[prefix + "_red"] = MeshHelper.make_mat(Color(0.35, 0.05, 0.05), 0.4, 0.0, Color(1.0, 0.1, 0.08), 0.0)
		lamps[prefix + "_yel"] = MeshHelper.make_mat(Color(0.35, 0.25, 0.03), 0.4, 0.0, Color(1.0, 0.72, 0.08), 0.0)
		lamps[prefix + "_grn"] = MeshHelper.make_mat(Color(0.04, 0.30, 0.10), 0.4, 0.0, Color(0.1, 1.0, 0.28), 0.0)

	# Four corners: offsets relative to junction centre (assume junction ~ 4 lanes wide -> 15m half-span)
	var corners := [
		{"off": Vector3(13.5, 0, -13.5), "axis": "ns", "rot": 0.0},
		{"off": Vector3(-13.5, 0, 13.5), "axis": "ns", "rot": 180.0},
		{"off": Vector3(-13.5, 0, -13.5), "axis": "ew", "rot": 90.0},
		{"off": Vector3(13.5, 0, 13.5), "axis": "ew", "rot": -90.0},
	]
	for c in corners:
		var pivot := Node3D.new()
		pivot.position = c["off"]
		pivot.rotation_degrees = Vector3(0, float(c["rot"]), 0)
		add_child(pivot)
		MeshHelper.cyl(pivot, 0.10, 0.13, 6.2, Vector3(0, 3.1, 0), pole_mat, Vector3.ZERO, 8, true)
		MeshHelper.box(pivot, Vector3(4.8, 0.12, 0.12), Vector3(2.3, 6.1, 0), pole_mat, Vector3.ZERO, false)
		var head := Node3D.new()
		head.position = Vector3(4.4, 6.0, 0)
		pivot.add_child(head)
		MeshHelper.box(head, Vector3(0.52, 1.48, 0.30), Vector3.ZERO, box_mat, Vector3.ZERO, false)
		var ax := String(c["axis"])
		var cols := [["red", 0.48], ["yel", 0.0], ["grn", -0.48]]
		for cc in cols:
			var m: Material = lamps[ax + "_" + String(cc[0])]
			MeshHelper.cyl(head, 0.17, 0.17, 0.08, Vector3(0, float(cc[1]), 0.17), m, Vector3(90, 0, 0), 12, false)
			MeshHelper.box(head, Vector3(0.42, 0.05, 0.24), Vector3(0, float(cc[1]) + 0.21, 0.24), hood_mat, Vector3(18, 0, 0), false)

	timer_label = MeshHelper.label3d(self, "", Vector3(0, 7.8, 0), 64, Color(0.2, 1.0, 0.4), Color(0, 0, 0, 1), Vector3.ZERO, 0.016, true, 10)

func is_green_for_dir(dir_vec: Vector3) -> bool:
	var st := get_state_for_dir(dir_vec)
	return st == "green" or st == "yellow"

func get_state_for_dir(dir_vec: Vector3) -> String:
	# Treat traffic moving along Z as NS axis, along X as EW axis
	var ns_axis := absf(dir_vec.z) >= absf(dir_vec.x)
	var prefix := "ns" if ns_axis else "ew"
	var t := cycle_t
	if prefix == "ns":
		if t < 13.0:
			return "green"
		elif t < 15.5:
			return "yellow"
		return "red"
	else:
		if t < 17.0:
			return "red"
		elif t < 30.0:
			return "green"
		elif t < 32.5:
			return "yellow"
		return "red"

func remaining_sec_for_dir(dir_vec: Vector3) -> float:
	var ns_axis := absf(dir_vec.z) >= absf(dir_vec.x)
	var t := cycle_t
	if ns_axis:
		if t < 13.0:
			return 13.0 - t
		elif t < 15.5:
			return 15.5 - t
		return G_CYCLE - t
	else:
		if t < 17.0:
			return 17.0 - t
		elif t < 30.0:
			return 30.0 - t
		elif t < 32.5:
			return 32.5 - t
		return G_CYCLE - t

func _process(dt: float) -> void:
	if get_tree().paused:
		return
	cycle_t = fposmod(cycle_t + dt, G_CYCLE)
	_apply_lamps()

func _apply_lamps() -> void:
	if lamps.is_empty():
		return
	var ns_st := "red"
	var ew_st := "red"
	var t := cycle_t
	if t < 13.0:
		ns_st = "green"
	elif t < 15.5:
		ns_st = "yellow"
	elif t < 17.0:
		pass
	elif t < 30.0:
		ew_st = "green"
	elif t < 32.5:
		ew_st = "yellow"

	for pair in [["ns", ns_st], ["ew", ew_st]]:
		var p := String(pair[0])
		var st := String(pair[1])
		(lamps[p + "_red"] as StandardMaterial3D).emission_energy_multiplier = 3.4 if st == "red" else 0.0
		(lamps[p + "_red"] as StandardMaterial3D).albedo_color = Color(0.95, 0.12, 0.1) if st == "red" else Color(0.28, 0.05, 0.05)
		(lamps[p + "_yel"] as StandardMaterial3D).emission_energy_multiplier = 3.4 if st == "yellow" else 0.0
		(lamps[p + "_yel"] as StandardMaterial3D).albedo_color = Color(1.0, 0.76, 0.1) if st == "yellow" else Color(0.28, 0.22, 0.04)
		(lamps[p + "_grn"] as StandardMaterial3D).emission_energy_multiplier = 3.4 if st == "green" else 0.0
		(lamps[p + "_grn"] as StandardMaterial3D).albedo_color = Color(0.15, 1.0, 0.32) if st == "green" else Color(0.04, 0.24, 0.08)

	if timer_label != null:
		var rem := int(ceilf(remaining_sec_for_dir(Vector3.FORWARD)))
		var st := get_state_for_dir(Vector3.FORWARD)
		if rem != last_label_sec:
			last_label_sec = rem
			timer_label.text = str(rem)
			timer_label.modulate = Color(0.25, 1.0, 0.4) if st == "green" else (Color(1.0, 0.8, 0.2) if st == "yellow" else Color(1.0, 0.28, 0.22))
