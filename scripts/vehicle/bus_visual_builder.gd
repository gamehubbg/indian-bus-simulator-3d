extends RefCounted

## Orchestrates full procedural bus visual build & per-frame animation updates.
## Coordinate convention: origin y=0 on road surface under bus centre, forward = -Z,
## left (kerb / passenger doors) = -X, right (RHD driver) = +X.

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")
const BusCatalog = preload("res://scripts/data/bus_catalog.gd")
const BusExterior = preload("res://scripts/vehicle/bus_exterior_builder.gd")
const BusInterior = preload("res://scripts/vehicle/bus_interior_builder.gd")

static func build_all(bus: Node3D, spec: Dictionary, livery_index: int) -> Dictionary:
	var refs := {
		"seat_anchors": [],
		"standing_anchors": [],
		"berth_anchors": [],
		"doors": [],
		"wipers": [],
		"headlight_spots": [],
		"interior_lights": [],
		"steering_wheel": null,
		"gear_lever": null,
		"handbrake_lever": null,
		"speedo_needle": null,
		"rpm_needle": null,
		"brake_needle": null,
		"driver_root": null,
		"conductor_root": null,
		"mats": {},
	}

	var vis_root := Node3D.new()
	vis_root.name = "VisualRoot"
	bus.add_child(vis_root)
	refs["visual_root"] = vis_root

	var liv := BusCatalog.get_livery(spec, livery_index)
	BusExterior.build_exterior(vis_root, spec, liv, refs)
	BusInterior.build_interior(vis_root, spec, liv, refs)

	_build_doors(vis_root, spec, refs)
	_build_wipers(vis_root, spec, refs)
	_build_headlight_spots(vis_root, spec, refs)
	_build_wheel_visuals(bus, spec, refs)

	refs["spec"] = spec
	return refs

static func _build_doors(root: Node3D, spec: Dictionary, refs: Dictionary) -> void:
	var W := float(spec["width"])
	var half_w := W * 0.5
	var style := String(spec.get("style", "city"))
	var door_zs: Array = spec["doors"]
	var is_coach_door := style in ["coach", "coach_modern", "benz", "luxury", "sleeper"]
	var p_mat := MeshHelper.mat(Color(0.92, 0.92, 0.90), 0.4, 0.1)
	var trim_mat := MeshHelper.mat(Color(0.12, 0.12, 0.14), 0.6, 0.05)
	var glass_mat: Material = refs.get("glass_mat", MeshHelper.make_mat(Color(0.2, 0.32, 0.42, 0.22), 0.08, 0.2, Color.BLACK, 1.0, true))
	# Tint door leaves toward livery primary so they blend into side paint
	p_mat = MeshHelper.mat(Color(0.86, 0.86, 0.86), 0.42, 0.08)

	for dz_v in door_zs:
		var dz := float(dz_v)
		var dw := 1.12 if style != "mini" else 0.94
		if is_coach_door:
			# Single outward-swinging coach door hinged at its forward edge
			var hinge := Node3D.new()
			hinge.position = Vector3(-half_w + 0.03, 0.0, dz - dw * 0.5)
			root.add_child(hinge)
			var leaf_w := dw - 0.06
			var h_door := 2.05
			MeshHelper.box(hinge, Vector3(0.05, 0.78, leaf_w), Vector3(0, 0.40 + 0.39, leaf_w * 0.5), trim_mat, Vector3.ZERO, false)
			MeshHelper.box(hinge, Vector3(0.04, h_door - 0.80, 0.06), Vector3(0, (h_door + 0.80) * 0.5 - 0.02, 0.04), trim_mat, Vector3.ZERO, false)
			MeshHelper.box(hinge, Vector3(0.04, h_door - 0.80, 0.06), Vector3(0, (h_door + 0.80) * 0.5 - 0.02, leaf_w - 0.04), trim_mat, Vector3.ZERO, false)
			MeshHelper.box(hinge, Vector3(0.04, 0.07, leaf_w), Vector3(0, h_door + 0.36, leaf_w * 0.5), trim_mat, Vector3.ZERO, false)
			MeshHelper.box(hinge, Vector3(0.03, h_door - 0.86, leaf_w - 0.14), Vector3(0.005, (h_door + 0.80) * 0.5, leaf_w * 0.5), glass_mat, Vector3.ZERO, false)
			# Yellow handrail grab bar inside door
			MeshHelper.cyl(hinge, 0.018, 0.018, 1.25, Vector3(0.09, 1.25, leaf_w - 0.10), MeshHelper.mat(Color(0.95, 0.78, 0.16)), Vector3.ZERO, 8, false)
			refs["doors"].append({"kind": "swing", "hinge": hinge, "sign": 1.0})
		else:
			# Twin inward/gliding-leaf city doors: two leaves sliding apart along Z
			var l_a := Node3D.new()
			var l_b := Node3D.new()
			root.add_child(l_a)
			root.add_child(l_b)
			var lw := dw * 0.5 - 0.03
			for pair in [[l_a, dz - dw * 0.25], [l_b, dz + dw * 0.25]]:
				var nd: Node3D = pair[0]
				var bz: float = pair[1]
				nd.position = Vector3(-half_w + 0.04, 0.0, bz)
				MeshHelper.box(nd, Vector3(0.05, 0.62, lw), Vector3(0, 0.40 + 0.31, 0), p_mat, Vector3.ZERO, false)
				MeshHelper.box(nd, Vector3(0.05, 0.06, lw), Vector3(0, 2.36, 0), trim_mat, Vector3.ZERO, false)
				MeshHelper.box(nd, Vector3(0.03, 1.32, lw - 0.09), Vector3(0.008, 1.66, 0), glass_mat, Vector3.ZERO, false)
				for ez in [-lw * 0.5 + 0.025, lw * 0.5 - 0.025]:
					MeshHelper.box(nd, Vector3(0.055, 1.98, 0.05), Vector3(0, 1.39, ez), trim_mat, Vector3.ZERO, false)
			refs["doors"].append({
				"kind": "slide",
				"a": l_a,
				"b": l_b,
				"base_a": Vector3(-half_w + 0.04, 0.0, dz - dw * 0.25),
				"base_b": Vector3(-half_w + 0.04, 0.0, dz + dw * 0.25),
				"slide": lw * 0.92,
			})

static func _build_wipers(root: Node3D, spec: Dictionary, refs: Dictionary) -> void:
	var L := float(spec["length"])
	var W := float(spec["width"])
	var style := String(spec.get("style", "city"))
	var floor_y := BusExterior.floor_height_for(style)
	var wind_bot := floor_y + 0.42
	var front_z := -L * 0.5
	var mat_w := MeshHelper.mat(Color(0.06, 0.06, 0.07), 0.6)
	for wx in [-W * 0.24, W * 0.24]:
		var p := Node3D.new()
		p.position = Vector3(wx, wind_bot + 0.05, front_z - 0.02)
		root.add_child(p)
		MeshHelper.box(p, Vector3(0.026, 0.72, 0.028), Vector3(0, 0.35, 0), mat_w, Vector3.ZERO, false)
		MeshHelper.box(p, Vector3(0.03, 0.62, 0.02), Vector3(0.02, 0.38, -0.015), mat_w, Vector3.ZERO, false)
		refs["wipers"].append(p)

static func _build_headlight_spots(root: Node3D, spec: Dictionary, refs: Dictionary) -> void:
	var L := float(spec["length"])
	var W := float(spec["width"])
	var half_w := W * 0.5
	var front_z := -L * 0.5
	for sx in [-1.0, 1.0]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx * (half_w - 0.28), 0.96, front_z - 0.10)
		sp.light_color = Color(1.0, 0.96, 0.85)
		sp.light_energy = 2.4
		sp.spot_range = 55.0
		sp.spot_angle = 36.0
		sp.spot_attenuation = 1.2
		sp.shadow_enabled = false
		sp.visible = false
		root.add_child(sp)
		refs["headlight_spots"].append(sp)

static func _build_wheel_visuals(bus: Node3D, spec: Dictionary, refs: Dictionary) -> void:
	var wheel_r := float(spec["wheel_radius"])
	var wheel_w := float(spec["wheel_width"])
	var tyre_mat := MeshHelper.mat(Color(0.09, 0.09, 0.10), 0.88, 0.0)
	var rim_mat := MeshHelper.mat(Color(0.84, 0.85, 0.86) if String(spec.get("style", "")) != "classic" else Color(0.72, 0.16, 0.12), 0.34, 0.65)
	var hub_mat := MeshHelper.mat(Color(0.24, 0.25, 0.27), 0.45, 0.6)
	var lug_mat := MeshHelper.mat(Color(0.62, 0.64, 0.68), 0.3, 0.8)

	for w in bus.get_children():
		if w is VehicleWheel3D:
			var holder := Node3D.new()
			holder.name = "WheelVisual"
			w.add_child(holder)
			# Tyre cylinder axis along X (rotate Z by 90)
			MeshHelper.cyl(holder, wheel_r, wheel_r, wheel_w, Vector3.ZERO, tyre_mat, Vector3(0, 0, 90), 20, true)
			# Sidewall shoulder rings for chunkier bus tyre profile
			MeshHelper.torus(holder, wheel_r * 0.78, wheel_r * 0.99, Vector3(wheel_w * 0.42, 0, 0), tyre_mat, Vector3(0, 90, 0), false)
			MeshHelper.torus(holder, wheel_r * 0.78, wheel_r * 0.99, Vector3(-wheel_w * 0.42, 0, 0), tyre_mat, Vector3(0, 90, 0), false)
			# Steel rim dish & hub
			MeshHelper.cyl(holder, wheel_r * 0.56, wheel_r * 0.56, wheel_w + 0.012, Vector3.ZERO, rim_mat, Vector3(0, 0, 90), 16, false)
			var sx := -1.0 if w.position.x < 0.0 else 1.0
			MeshHelper.cyl(holder, wheel_r * 0.28, wheel_r * 0.30, 0.08, Vector3(sx * (wheel_w * 0.5 + 0.01), 0, 0), hub_mat, Vector3(0, 0, 90), 12, false)
			# Lug nuts / hub ring detail so wheel rotation is visible
			for li in range(6):
				var a := float(li) * TAU / 6.0
				MeshHelper.cyl(holder, 0.024, 0.024, 0.04, Vector3(sx * (wheel_w * 0.5 + 0.025), cos(a) * wheel_r * 0.40, sin(a) * wheel_r * 0.40), lug_mat, Vector3(0, 0, 90), 6, false)
			refs["wheels"] = refs.get("wheels", []) + [holder]

static func update_visuals(bus: Node3D, refs: Dictionary, dt: float, state: Dictionary) -> void:
	if refs.is_empty():
		return
	var mats: Dictionary = refs.get("mats", {})
	var hl_mode := int(state.get("headlight_mode", 0))
	var braking := bool(state.get("braking", false))
	var rev := bool(state.get("reversing", false))
	var ind_mode := int(state.get("indicator_mode", 0))
	var ind_on := bool(state.get("indicator_blink_on", false))
	var night := bool(state.get("night", false))

	# Headlights & lamps
	if mats.has("headlight"):
		(mats["headlight"] as StandardMaterial3D).emission_energy_multiplier = 3.2 if hl_mode > 0 else 0.0
		(mats["headlight"] as StandardMaterial3D).emission_enabled = hl_mode > 0
	if mats.has("park"):
		(mats["park"] as StandardMaterial3D).emission_enabled = hl_mode > 0
		(mats["park"] as StandardMaterial3D).emission_energy_multiplier = 2.2
	if mats.has("tail"):
		(mats["tail"] as StandardMaterial3D).emission_enabled = true
		(mats["tail"] as StandardMaterial3D).emission_energy_multiplier = 3.0 if braking else (0.85 if hl_mode > 0 or night else 0.25)
	if mats.has("reverse"):
		(mats["reverse"] as StandardMaterial3D).emission_enabled = rev
		(mats["reverse"] as StandardMaterial3D).emission_energy_multiplier = 2.6 if rev else 0.0
	if mats.has("ind_l"):
		(mats["ind_l"] as StandardMaterial3D).emission_enabled = (ind_mode == 1 or ind_mode == 3) and ind_on
		(mats["ind_l"] as StandardMaterial3D).emission_energy_multiplier = 3.5
	if mats.has("ind_r"):
		(mats["ind_r"] as StandardMaterial3D).emission_enabled = (ind_mode == 2 or ind_mode == 3) and ind_on
		(mats["ind_r"] as StandardMaterial3D).emission_energy_multiplier = 3.5
	if mats.has("neon"):
		(mats["neon"] as StandardMaterial3D).emission_enabled = hl_mode > 0 or night
	if mats.has("int_light"):
		(mats["int_light"] as StandardMaterial3D).emission_energy_multiplier = 1.6 if night or bool(state.get("cabin_light_on", false)) else 0.35
	if refs.get("cabin_light") != null and is_instance_valid(refs["cabin_light"]):
		(refs["cabin_light"] as OmniLight3D).light_energy = 1.15 if (night or bool(state.get("cabin_light_on", false))) else 0.0

	# Headlight SpotLight3D cones only on High/Ultra shadowless light budget or night
	var spots_on := hl_mode > 0 and (night or bool(state.get("allow_day_spots", false)))
	for sp in refs.get("headlight_spots", []):
		if is_instance_valid(sp):
			(sp as SpotLight3D).visible = spots_on
			(sp as SpotLight3D).light_energy = 3.6 if hl_mode == 2 else 2.2
			(sp as SpotLight3D).spot_angle = 28.0 if hl_mode == 2 else 40.0
			(sp as SpotLight3D).spot_range = 95.0 if hl_mode == 2 else 60.0

	# Steering wheel & gauges
	var sw = refs.get("steering_wheel")
	if sw != null and is_instance_valid(sw):
		sw.rotation.z = float(state.get("steer_angle_rad", 0.0)) * 5.2

	var max_spd := maxf(40.0, float(state.get("top_speed_kmh", 90.0)))
	var max_rpm := maxf(1500.0, float(state.get("max_rpm", 2600.0)))
	_set_needle(refs.get("speedo_needle"), clampf(float(state.get("speed_kmh", 0.0)) / max_spd, 0.0, 1.0))
	_set_needle(refs.get("rpm_needle"), clampf(float(state.get("rpm", 800.0)) / max_rpm, 0.0, 1.0))
	_set_needle(refs.get("brake_needle"), clampf(float(state.get("air_bar", 8.0)) / 10.0, 0.0, 1.0))

	var gl = refs.get("gear_lever")
	if gl != null and is_instance_valid(gl):
		var gear_i := int(state.get("gear", 1))
		var gx := 0.0
		var gz := 0.0
		if gear_i < 0:
			gx = -0.28
			gz = -0.25
		elif gear_i == 0:
			gx = 0.0
		else:
			var col := (gear_i - 1) % 3
			var row := int((gear_i - 1) / 3)
			gx = (-0.32 + float(col) * 0.32)
			gz = -0.28 if row == 0 else 0.28
		gl.rotation = gl.rotation.lerp(Vector3(gz, 0.0, -gx), clampf(dt * 14.0, 0.0, 1.0))

	var hb = refs.get("handbrake_lever")
	if hb != null and is_instance_valid(hb):
		hb.rotation.x = lerpf(hb.rotation.x, -0.35 if bool(state.get("handbrake", false)) else 0.35, clampf(dt * 10.0, 0.0, 1.0))

	# Doors animation
	var dfrac := clampf(float(state.get("door_frac", 0.0)), 0.0, 1.0)
	for d in refs.get("doors", []):
		if String(d["kind"]) == "swing":
			var hinge: Node3D = d["hinge"]
			if is_instance_valid(hinge):
				# Rotate outward (-X side): negative Y rotation swings leaf (+Z offset) toward -X? Let's check:
				# In Godot, rotation.y = theta maps local +Z to (sin(theta), 0, cos(theta)). For -X we want sin(theta) < 0 -> theta negative.
				hinge.rotation.y = -dfrac * deg_to_rad(82.0)
		else:
			var a: Node3D = d["a"]
			var b: Node3D = d["b"]
			var ba: Vector3 = d["base_a"]
			var bb: Vector3 = d["base_b"]
			var sl := float(d["slide"])
			if is_instance_valid(a):
				a.position = ba + Vector3(-0.12 * dfrac, 0.0, -sl * dfrac)
			if is_instance_valid(b):
				b.position = bb + Vector3(-0.12 * dfrac, 0.0, sl * dfrac)

	# Wipers sweep when raining
	var wipers_on := bool(state.get("wipers", false))
	var wp_t := float(state.get("wiper_phase", 0.0))
	var wi := 0
	for wp in refs.get("wipers", []):
		if is_instance_valid(wp):
			var target_z := (sin(wp_t * 3.2 + float(wi) * 0.4) * 0.65 - 0.25) if wipers_on else -0.62
			wp.rotation.z = lerpf(wp.rotation.z, target_z, clampf(dt * 18.0, 0.0, 1.0))
		wi += 1

static func _set_needle(n, frac: float) -> void:
	if n != null and is_instance_valid(n):
		n.rotation.z = deg_to_rad(120.0 - frac * 240.0)
