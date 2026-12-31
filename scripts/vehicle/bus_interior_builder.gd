extends RefCounted

## Bus cabin interior: seats / sleeper berths with seat-surface anchors, floor standing anchors,
## RHD dashboard with needles & steering wheel, gear lever, grab rails, curtains, crew figures.

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")
const BusExterior = preload("res://scripts/vehicle/bus_exterior_builder.gd")

static func build_interior(root: Node3D, spec: Dictionary, liv: Dictionary, refs: Dictionary) -> void:
	var L := float(spec["length"])
	var W := float(spec["width"])
	var H := float(spec["height"])
	var style := String(spec.get("style", "city"))
	var seat_target := int(spec["seats"])
	var stand_target := int(spec["standing"])
	var door_zs: Array = spec["doors"]
	var axle_z: Array = spec["axle_z"]
	var wheel_r := float(spec["wheel_radius"])
	var wheel_w := float(spec["wheel_width"])

	var floor_y := BusExterior.floor_height_for(style)
	var belt_y := floor_y + 0.66
	if style == "coach" or style == "coach_modern" or style == "benz" or style == "luxury" or style == "sleeper":
		belt_y = floor_y + 0.74
	var ceil_y := H - 0.19
	var front_z := -L * 0.5
	var rear_z := L * 0.5
	var half_w := W * 0.5

	var is_sleeper := style == "sleeper"
	var is_coach := style in ["coach", "coach_modern", "benz", "luxury", "sleeper"]
	var two_plus_one := (style == "mini" or style == "luxury")

	# Materials (shared cached)
	var floor_mat := MeshHelper.mat(Color(0.20, 0.22, 0.25) if is_coach else Color(0.26, 0.27, 0.29), 0.88, 0.0)
	var aisle_mat := MeshHelper.mat(Color(0.16, 0.24, 0.38) if is_coach else Color(0.20, 0.32, 0.42), 0.82, 0.0)
	var inner_wall_mat := MeshHelper.mat(Color(0.86, 0.85, 0.79), 0.85, 0.0)
	var seat_fabric := MeshHelper.mat(Color(0.14, 0.28, 0.52) if style != "govt" else Color(0.55, 0.14, 0.12), 0.88, 0.0)
	if bool(spec.get("led_board", false)) and not is_coach:
		seat_fabric = MeshHelper.mat(Color(0.18, 0.38, 0.56), 0.85, 0.0)
	if is_coach:
		seat_fabric = MeshHelper.mat((liv["primary"] as Color).darkened(0.28).lerp(Color(0.16, 0.20, 0.34), 0.55), 0.85, 0.0)
	var seat_trim := MeshHelper.mat((liv["accent"] as Color), 0.7, 0.05)
	var headrest_mat := MeshHelper.mat(Color(0.94, 0.92, 0.86), 0.85, 0.0)
	var frame_mat := MeshHelper.mat(Color(0.56, 0.58, 0.62), 0.34, 0.78)
	var rail_mat := MeshHelper.mat(Color(0.95, 0.76, 0.18) if not is_coach else Color(0.78, 0.80, 0.84), 0.3, 0.65)
	var dash_mat := MeshHelper.mat(Color(0.14, 0.14, 0.16), 0.78, 0.05)
	var dash_top_mat := MeshHelper.mat(Color(0.20, 0.18, 0.15) if style == "classic" or style == "govt" else Color(0.17, 0.18, 0.20), 0.82, 0.05)
	var black_mat := MeshHelper.mat(Color(0.06, 0.06, 0.07), 0.65, 0.05)
	var chrome := MeshHelper.mat(Color(0.82, 0.84, 0.86), 0.22, 0.85)
	var cream_mat := MeshHelper.mat(Color(0.88, 0.87, 0.81), 0.86, 0.0)
	var curtain_mat := MeshHelper.mat(Color(0.72, 0.20, 0.28) if style != "sleeper" else Color(0.36, 0.14, 0.48), 0.9, 0.0)
	var pillow_mat := MeshHelper.mat(Color(0.96, 0.96, 0.94), 0.92, 0.0)
	var blanket_mat := MeshHelper.mat(Color(0.78, 0.42, 0.14) if style == "sleeper" else Color(0.45, 0.22, 0.16), 0.92, 0.0)

	# ---- Cabin floor & ceiling liner ----
	var cabin_z0 := front_z + 0.28
	var cabin_z1 := rear_z - 0.24
	var cabin_len := cabin_z1 - cabin_z0
	var cabin_cz := (cabin_z0 + cabin_z1) * 0.5
	MeshHelper.box(root, Vector3(W - 0.12, 0.08, cabin_len), Vector3(0, floor_y - 0.04, cabin_cz), floor_mat, Vector3.ZERO, false)
	MeshHelper.box(root, Vector3(0.56 if W > 2.3 else 0.40, 0.01, cabin_len - 0.3), Vector3(0, floor_y + 0.005, cabin_cz), aisle_mat, Vector3.ZERO, false)
	MeshHelper.box(root, Vector3(W - 0.16, 0.03, cabin_len), Vector3(0, ceil_y, cabin_cz), cream_mat, Vector3.ZERO, false)

	# Interior ceiling light strip material (unique per bus so interior switch works)
	var int_light_mat := MeshHelper.make_mat(Color(1.0, 0.97, 0.88), 0.4, 0.0, Color(1.0, 0.94, 0.80), 0.35)
	refs["mats"]["int_light"] = int_light_mat
	MeshHelper.box(root, Vector3(0.09, 0.02, cabin_len * 0.86), Vector3(0, ceil_y - 0.02, cabin_cz), int_light_mat, Vector3.ZERO, false)

	# Wheel arch interior boxes (over rear axles)
	for az_v in axle_z:
		var az := float(az_v)
		if az > 0.0:
			for sgn in [-1.0, 1.0]:
				MeshHelper.box(root, Vector3(wheel_w + 0.34, 0.30, wheel_r * 2.0 + 0.10), Vector3(sgn * (half_w - 0.22 - wheel_w * 0.5), floor_y + 0.15, az), floor_mat, Vector3.ZERO, false)

	# Overhead grab rails / parcel racks
	if is_coach:
		# Overhead parcel racks with metal lip & brackets
		for sgn2 in [-1.0, 1.0]:
			MeshHelper.box(root, Vector3(0.42, 0.035, cabin_len - 2.0), Vector3(sgn2 * (half_w - 0.28), belt_y + 1.02, cabin_cz + 0.4), MeshHelper.mat(Color(0.78, 0.76, 0.70), 0.5, 0.3), Vector3.ZERO, false)
			MeshHelper.cyl(root, 0.014, 0.014, cabin_len - 2.0, Vector3(sgn2 * (half_w - 0.48), belt_y + 1.12, cabin_cz + 0.4), rail_mat, Vector3(90, 0, 0), 8, false)
	else:
		for sgn3 in [-1.0, 1.0]:
			MeshHelper.cyl(root, 0.019, 0.019, cabin_len - 2.2, Vector3(sgn3 * 0.36, floor_y + 1.72, cabin_cz + 0.2), rail_mat, Vector3(90, 0, 0), 8, false)
		# Vertical stanchion poles near doors & mid cabin (leave clear 0.56m aisle)
		var pole_zs: Array = []
		for dz_v in door_zs:
			pole_zs.append(float(dz_v) + 0.85)
			pole_zs.append(float(dz_v) - 0.85)
		pole_zs.append(cabin_cz)
		for pz in pole_zs:
			if float(pz) > front_z + 2.2 and float(pz) < rear_z - 0.9:
				MeshHelper.cyl(root, 0.018, 0.018, 1.72, Vector3(-0.33, floor_y + 0.86, float(pz)), rail_mat, Vector3.ZERO, 8, false)

	# Curtains on coaches / sleepers
	if bool(spec.get("curtains", false)):
		for sgn4 in [-1.0, 1.0]:
			for k in range(7):
				var wz := front_z + 1.6 + float(k) * ((L - 3.2) / 6.0)
				if absf(wz - front_z - 1.2) < 0.8 and sgn4 < 0:
					continue
				MeshHelper.box(root, Vector3(0.05, win_top_h(belt_y, ceil_y), 0.16), Vector3(sgn4 * (half_w - 0.10), (belt_y + ceil_y) * 0.5 - 0.02, wz), curtain_mat, Vector3.ZERO, false)
			# Curtain pelmet valance along top of windows
			MeshHelper.box(root, Vector3(0.06, 0.12, cabin_len - 1.2), Vector3(sgn4 * (half_w - 0.10), ceil_y - 0.06, cabin_cz), seat_trim, Vector3.ZERO, false)

	# Driver & conductor partition bulkhead (half-height cabin back panel with glass top on coaches)
	# Dashboard & cockpit at RHD (+X)
	var drv_x := minf(0.66, half_w - 0.50)
	var drv_z := front_z + 1.12
	var dash_z := front_z + 0.44
	var dash_top_y := floor_y + 0.92

	MeshHelper.box(root, Vector3(W - 0.18, 0.30, 0.52), Vector3(0, dash_top_y - 0.15, dash_z), dash_mat, Vector3.ZERO, false)
	MeshHelper.box(root, Vector3(W - 0.16, 0.05, 0.56), Vector3(0, dash_top_y + 0.01, dash_z - 0.02), dash_top_mat, Vector3(-6, 0, 0), false)
	# Dashboard trim strip (woodgrain/ali look)
	MeshHelper.box(root, Vector3(W - 0.24, 0.045, 0.02), Vector3(0, dash_top_y - 0.10, dash_z + 0.27), chrome, Vector3.ZERO, false)
	# Assorted toggle switches & knobs on dash (little colored squares)
	var sw_cols := [Color(0.95, 0.25, 0.2), Color(0.2, 0.85, 0.3), Color(0.3, 0.6, 1.0), Color(1.0, 0.8, 0.2)]
	for si in range(8):
		var swm := MeshHelper.mat(sw_cols[si % 4], 0.5, 0.0)
		MeshHelper.box(root, Vector3(0.035, 0.035, 0.03), Vector3(drv_x - 0.36 + si * 0.10, dash_top_y - 0.18, dash_z + 0.275), swm, Vector3.ZERO, false)

	# Instrument binnacle cluster (in front of driver)
	var cluster_pos := Vector3(drv_x, dash_top_y + 0.09, dash_z + 0.06)
	MeshHelper.box(root, Vector3(0.46, 0.19, 0.14), cluster_pos, black_mat, Vector3(-12, 0, 0), false)
	# Gauge dial faces (facing driver = +Z -> cylinder axis along Z via rot x = 90)
	var dial_mat := MeshHelper.mat(Color(0.96, 0.96, 0.92), 0.6, 0.0)
	var needle_mat := MeshHelper.make_mat(Color(0.95, 0.12, 0.08), 0.4, 0.0, Color(0.95, 0.1, 0.05), 0.6)
	var tick_mat := MeshHelper.mat(Color(0.08, 0.08, 0.08), 0.7)
	var needles: Dictionary = {}
	var g_defs := [
		["speedo", Vector3(cluster_pos.x - 0.105, cluster_pos.y, cluster_pos.z + 0.075), 0.074],
		["rpm", Vector3(cluster_pos.x + 0.075, cluster_pos.y + 0.005, cluster_pos.z + 0.075), 0.056],
		["brake", Vector3(cluster_pos.x + 0.185, cluster_pos.y + 0.005, cluster_pos.z + 0.075), 0.042],
	]
	for gd in g_defs:
		var gp: Vector3 = gd[1]
		var gr: float = gd[2]
		MeshHelper.cyl(root, gr, gr, 0.015, gp, dial_mat, Vector3(90, 0, 0), 18, false)
		# Gauge tick marks around circumference
		for t in range(9):
			var ang := deg_to_rad(-210.0 + float(t) * 30.0)
			var tx := gp.x + cos(ang) * gr * 0.78
			var ty := gp.y + sin(ang) * gr * 0.78
			MeshHelper.box(root, Vector3(0.006, 0.014, 0.004), Vector3(tx, ty, gp.z + 0.009), tick_mat, Vector3(0, 0, rad_to_deg(ang) - 90.0), false)
		var npivot := Node3D.new()
		npivot.position = Vector3(gp.x, gp.y, gp.z + 0.013)
		root.add_child(npivot)
		MeshHelper.box(npivot, Vector3(0.008, gr * 0.82, 0.005), Vector3(0, gr * 0.34, 0), needle_mat, Vector3.ZERO, false)
		MeshHelper.sphere(npivot, 0.011, Vector3.ZERO, black_mat, Vector3(1, 1, 0.5), false)
		needles[String(gd[0])] = npivot
	refs["speedo_needle"] = needles["speedo"]
	refs["rpm_needle"] = needles["rpm"]
	refs["brake_needle"] = needles["brake"]

	# Small passenger ticket/prayer sticker & festive dashboard decor (Indian bus charm!)
	MeshHelper.box(root, Vector3(0.18, 0.11, 0.02), Vector3(0.12, dash_top_y + 0.06, dash_z + 0.1), MeshHelper.mat(Color(1.0, 0.82, 0.30)), Vector3(-20, 0, 0), false)
	MeshHelper.label3d(root, "शुभ यात्रा", Vector3(0.12, dash_top_y + 0.065, dash_z + 0.115), 22, Color(0.7, 0.1, 0.1), Color(0, 0, 0, 0), Vector3(0, 0, 0), 0.0011, false, 0)
	MeshHelper.cyl(root, 0.035, 0.04, 0.08, Vector3(-0.2, dash_top_y + 0.07, dash_z - 0.05), chrome, Vector3.ZERO, 10, false) # water bottle / thermos

	# Steering column & wheel
	var col_base := Vector3(drv_x, floor_y + 0.56, front_z + 0.72)
	var wheel_center := Vector3(drv_x, floor_y + 0.86, front_z + 1.02)
	var col_dir := (wheel_center - col_base).normalized()
	var col_mid := (col_base + wheel_center) * 0.5
	var col_cyl := MeshHelper.cyl(root, 0.036, 0.042, col_base.distance_to(wheel_center), col_mid, black_mat, Vector3.ZERO, 10, false)
	col_cyl.look_at_from_position(col_mid, col_mid + col_dir, Vector3.UP)
	col_cyl.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	var sw_tilt := Node3D.new()
	sw_tilt.position = wheel_center
	sw_tilt.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	root.add_child(sw_tilt)
	var sw_spin := Node3D.new()
	sw_tilt.add_child(sw_spin)
	MeshHelper.torus(sw_spin, 0.205, 0.248, Vector3.ZERO, black_mat, Vector3(90, 0, 0), false)
	MeshHelper.cyl(sw_spin, 0.055, 0.062, 0.05, Vector3(0, 0, 0.01), black_mat, Vector3(90, 0, 0), 14, false)
	# 3 spokes in wheel plane (XY)
	for spoke_deg in [90.0, 210.0, 330.0]:
		var sa := deg_to_rad(spoke_deg)
		MeshHelper.box(sw_spin, Vector3(0.028, 0.18, 0.018), Vector3(cos(sa) * 0.11, sin(sa) * 0.11, 0.01), black_mat, Vector3(0, 0, spoke_deg - 90.0), false)
	refs["steering_wheel"] = sw_spin

	# Gear lever (right floor / console near driver) with knob
	var gl_base := Vector3(drv_x - 0.36, floor_y, drv_z + 0.05)
	var gl_pivot := Node3D.new()
	gl_pivot.position = gl_base
	root.add_child(gl_pivot)
	MeshHelper.cyl(gl_pivot, 0.013, 0.016, 0.44, Vector3(0, 0.22, 0), chrome, Vector3.ZERO, 8, false)
	MeshHelper.sphere(gl_pivot, 0.034, Vector3(0, 0.45, 0), black_mat, Vector3.ONE, false)
	refs["gear_lever"] = gl_pivot

	# Parking brake hand lever + exhaust brake switch
	var hb_pivot := Node3D.new()
	hb_pivot.position = Vector3(drv_x + 0.24, floor_y + 0.06, drv_z + 0.22)
	root.add_child(hb_pivot)
	MeshHelper.box(hb_pivot, Vector3(0.035, 0.30, 0.04), Vector3(0, 0.14, 0), black_mat, Vector3(25, 0, 0), false)
	refs["handbrake_lever"] = hb_pivot

	# Driver seat (air-suspended high-back)
	_build_single_seat(root, Vector3(drv_x, floor_y + 0.46, drv_z), 0.54, seat_fabric, seat_trim, black_mat, true, true)
	# Driver seat pedestal
	MeshHelper.cyl(root, 0.13, 0.16, 0.42, Vector3(drv_x, floor_y + 0.21, drv_z), black_mat, Vector3.ZERO, 10, false)
	refs["driver_cam_pos"] = Vector3(drv_x + 0.02, floor_y + 1.24, drv_z + 0.02)
	refs["cabin_cam_pos"] = Vector3(-0.05, floor_y + 1.52, front_z + 3.8)

	# Rear view mirror inside cabin
	MeshHelper.box(root, Vector3(0.52, 0.13, 0.03), Vector3(drv_x - 0.18, ceil_y - 0.16, front_z + 0.30), black_mat, Vector3(0, -12, 0), false)
	MeshHelper.box(root, Vector3(0.48, 0.10, 0.01), Vector3(drv_x - 0.18, ceil_y - 0.16, front_z + 0.32), chrome, Vector3(0, -12, 0), false)

	# Sun visors above windshield
	for vx in [drv_x, -drv_x]:
		MeshHelper.box(root, Vector3(0.56, 0.20, 0.02), Vector3(vx, ceil_y - 0.15, front_z + 0.34), MeshHelper.mat(Color(0.25, 0.26, 0.28)), Vector3(18, 0, 0), false)

	# ---- Passenger seats / sleeper berths ----
	var seat_anchors: Array = []
	var berth_anchors: Array = []
	var stand_anchors: Array = []

	if is_sleeper:
		# 2+1 sleeper berths: lower & upper left double berths, right single berths with aisle
		var row_pitch := 1.86
		var rows := int((L - 4.2) / row_pitch)
		var created := 0
		var mattress_mat := MeshHelper.mat(Color(0.26, 0.34, 0.58), 0.92, 0.0)
		for r in range(rows + 2):
			for tier in range(2):
				var by := floor_y + (0.30 if tier == 0 else 1.30)
				if by + 0.30 > ceil_y:
					continue
				# Left double berth (2 passengers side by side along Z — lie along X? Indian sleeper berths lie ALONG Z!)
				# Passenger seated anchor sits on mattress top at cushion surface
				var z_row := front_z + 2.9 + float(r) * row_pitch
				if z_row > rear_z - 1.0:
					continue
				# Left double berth mattress (along Z length 1.72, width across X 1.12)
				if tier == 0:
					MeshHelper.box(root, Vector3(1.12, 0.12, 1.74), Vector3(-half_w + 0.68, by - 0.06, z_row), mattress_mat, Vector3.ZERO, false)
					MeshHelper.box(root, Vector3(1.12, 0.08, 0.32), Vector3(-half_w + 0.68, by + 0.04, z_row - 0.64), pillow_mat, Vector3.ZERO, false)
					MeshHelper.box(root, Vector3(1.08, 0.05, 0.85), Vector3(-half_w + 0.68, by + 0.025, z_row + 0.35), blanket_mat, Vector3.ZERO, false)
					# Upper berth frame board
					MeshHelper.box(root, Vector3(1.12, 0.05, 1.74), Vector3(-half_w + 0.68, by + 1.0 - 0.06, z_row), inner_wall_mat, Vector3.ZERO, false)
				else:
					MeshHelper.box(root, Vector3(1.12, 0.12, 1.74), Vector3(-half_w + 0.68, by - 0.06, z_row), mattress_mat, Vector3.ZERO, false)
					MeshHelper.box(root, Vector3(1.12, 0.08, 0.32), Vector3(-half_w + 0.68, by + 0.04, z_row - 0.64), pillow_mat, Vector3.ZERO, false)
					MeshHelper.box(root, Vector3(1.08, 0.05, 0.85), Vector3(-half_w + 0.68, by + 0.025, z_row + 0.35), blanket_mat, Vector3.ZERO, false)
				# Right single berth
				MeshHelper.box(root, Vector3(0.72, 0.12, 1.74), Vector3(half_w - 0.52, by - 0.06, z_row), mattress_mat, Vector3.ZERO, false)
				MeshHelper.box(root, Vector3(0.72, 0.08, 0.32), Vector3(half_w - 0.52, by + 0.04, z_row - 0.64), pillow_mat, Vector3.ZERO, false)
				# Berth side wall/panel under lower mattress
				if tier == 0:
					MeshHelper.box(root, Vector3(1.12, by - floor_y - 0.12, 1.74), Vector3(-half_w + 0.68, (floor_y + by) * 0.5 - 0.03, z_row), inner_wall_mat, Vector3.ZERO, false)
					MeshHelper.box(root, Vector3(0.72, by - floor_y - 0.12, 1.74), Vector3(half_w - 0.52, (floor_y + by) * 0.5 - 0.03, z_row), inner_wall_mat, Vector3.ZERO, false)
				# Create anchors: 2 on left double, 1 on right single = 3 per tier (6 per row)
				var ax_left1 := -half_w + 0.42
				var ax_left2 := -half_w + 0.92
				var ax_right := half_w - 0.52
				for ax_x in [ax_left1, ax_left2, ax_right]:
					if created < seat_target:
						var an := Node3D.new()
						an.position = Vector3(ax_x, by, z_row)
						root.add_child(an)
						seat_anchors.append(an)
						berth_anchors.append(an)
						created += 1
	else:
		# Seating layout: 2+2 for most, 2+1 for mini, 2+2 or 2+1 for luxury
		var seat_w := 0.43
		if style == "mini":
			seat_w = 0.41
		var x_positions: Array = []
		if two_plus_one:
			# 2 seats on left, 1 on right (behind driver)
			var lx1 := -half_w + 0.28
			var lx2 := -half_w + 0.74
			var rx1 := half_w - 0.30
			x_positions = [lx1, lx2, rx1]
		else:
			var inner_x := 0.51 if W >= 2.4 else 0.45
			var outer_x := inner_x + 0.48
			x_positions = [-outer_x, -inner_x, inner_x, outer_x]

		var seat_pitch := 0.80 if style in ["city", "govt", "classic", "staff"] else 0.90
		if style == "mini":
			seat_pitch = 0.70
		var z_start := front_z + 2.05
		# Leave extra room ahead of driver for legs/engine console
		var z_end := rear_z - 0.75
		var door_clear := 0.84

		# Collect rows of candidate positions avoiding door zones and excessive wheel-arch overlap
		var row_zs: Array = []
		var zc := z_start
		while zc <= z_end + 0.01:
			row_zs.append(zc)
			zc += seat_pitch
		# Add rear bench positions (classic Indian rear 4/5-seater bench on raised platform)
		var rear_bench_z := rear_z - 0.62

		var grid: Array = []
		for rz in row_zs:
			for xi in range(x_positions.size()):
				var px := float(x_positions[xi])
				if _is_blocked_seat(px, rz, door_zs, door_clear, front_z, rear_z, axle_z, wheel_r):
					continue
				grid.append(Vector3(px, floor_y + 0.43, rz))

		# Sort naturally by z then x (already ordered) and take first seat_target
		for p in grid:
			if seat_anchors.size() >= seat_target:
				break
			_add_passenger_seat(root, p, seat_w, is_coach, seat_fabric, seat_trim, headrest_mat, black_mat)
			var sa := Node3D.new()
			sa.position = p
			root.add_child(sa)
			seat_anchors.append(sa)

		# Fallback fill: rear bench seats if doors reduced available rows below target
		if seat_anchors.size() < seat_target:
			var bench_xs := [-0.88, -0.44, 0.0, 0.44, 0.88]
			if W < 2.3:
				bench_xs = [-0.66, -0.22, 0.22, 0.66]
			# Rear raised platform look (visual)
			MeshHelper.box(root, Vector3(W - 0.20, 0.16, 0.95), Vector3(0, floor_y + 0.08, rear_bench_z), floor_mat, Vector3.ZERO, false)
			for bx in bench_xs:
				if seat_anchors.size() >= seat_target:
					break
				var bp := Vector3(float(bx), floor_y + 0.55, rear_bench_z)
				_add_passenger_seat(root, bp, seat_w, false, seat_fabric, seat_trim, headrest_mat, black_mat)
				var ba := Node3D.new()
				ba.position = bp
				root.add_child(ba)
				seat_anchors.append(ba)

	# Guarantee exact count defensively (top up along valid aisle positions if needed)
	if seat_anchors.size() < seat_target:
		var kz := front_z + 2.4
		var kx_list := [-half_w + 0.35, half_w - 0.35]
		var idx_k := 0
		while seat_anchors.size() < seat_target and kz < rear_z - 0.4:
			var kx: float = kx_list[idx_k % kx_list.size()]
			var kp := Vector3(kx, floor_y + 0.43, kz)
			_add_passenger_seat(root, kp, 0.42, false, seat_fabric, seat_trim, headrest_mat, black_mat)
			var ka := Node3D.new()
			ka.position = kp
			root.add_child(ka)
			seat_anchors.append(ka)
			idx_k += 1
			if idx_k % 2 == 0:
				kz += 0.75

	# Standing anchors along aisle at floor height (between seats & not inside doorways)
	if stand_target > 0:
		var aisle_half := 0.12 if not two_plus_one else 0.06
		if style == "mini":
			aisle_half = 0.0
		var span_z0 := front_z + 2.4
		var span_z1 := rear_z - 1.2
		for si2 in range(stand_target):
			var frac := (float(si2) + 0.5) / float(maxi(1, stand_target))
			var sz := lerpf(span_z0, span_z1, frac)
			# Nudge away from direct door opening centers slightly (passengers stand clear of doors)
			for dz5 in door_zs:
				if absf(sz - float(dz5)) < 0.45:
					sz += 0.6
			sz = clampf(sz, front_z + 2.2, rear_z - 0.9)
			var sx := aisle_half if (si2 % 2 == 0) else -aisle_half
			if style == "mini":
				sx = 0.0
			var st_a := Node3D.new()
			st_a.position = Vector3(sx, floor_y, sz)
			root.add_child(st_a)
			stand_anchors.append(st_a)

	refs["seat_anchors"] = seat_anchors
	refs["standing_anchors"] = stand_anchors
	refs["driver_seat_local"] = Vector3(drv_x, floor_y + 0.46, drv_z)
	refs["driver_head_local"] = refs["driver_cam_pos"]
	refs["floor_y"] = floor_y
	refs["belt_y"] = belt_y

	# Interior OmniLight3D (warm cabin light at night — 1 light, no shadows, small radius)
	var cabin_light := OmniLight3D.new()
	cabin_light.position = Vector3(0, ceil_y - 0.22, 0)
	cabin_light.light_color = Color(1.0, 0.93, 0.78)
	cabin_light.light_energy = 0.0
	cabin_light.omni_range = L * 0.58
	cabin_light.shadow_enabled = false
	root.add_child(cabin_light)
	refs["cabin_light"] = cabin_light

	# Crew figures: driver & conductor (built via HumanVisual script)
	_add_crew(root, refs, "driver_root", Vector3(drv_x, floor_y + 0.46, drv_z), 11, "driver", true)
	var cond_z := front_z + 2.45 if door_zs.size() > 1 else front_z + 2.1
	_add_crew(root, refs, "conductor_root", Vector3(-0.14 if not two_plus_one else -0.05, floor_y, cond_z), 27, "conductor", false)

static func win_top_h(belt_y: float, ceil_y: float) -> float:
	return maxf(0.3, ceil_y - belt_y - 0.04)

static func _is_blocked_seat(px: float, pz: float, door_zs: Array, clear_r: float, front_z: float, rear_z: float, axle_z: Array, wheel_r: float) -> bool:
	# Doors are on left side (-X): skip left seats in door swing/queue zone
	if px < 0.0:
		for dz_v in door_zs:
			if absf(pz - float(dz_v)) < clear_r:
				return true
	# Keep clear of wheel arch humps on outer window seats
	if absf(px) > 0.75:
		for az_v in axle_z:
			var az := float(az_v)
			if absf(az) > 0.5 and absf(pz - az) < (wheel_r + 0.12):
				return true
	return false

static func _add_passenger_seat(root: Node3D, cushion_top: Vector3, w: float, high_back: bool, fabric: Material, trim: Material, head_mat: Material, frame_mat: Material) -> void:
	# Cushion top surface is at cushion_top.y; cushion box thickness 0.10
	MeshHelper.box(root, Vector3(w, 0.10, 0.43), Vector3(cushion_top.x, cushion_top.y - 0.05, cushion_top.z), fabric, Vector3.ZERO, false)
	# Backrest sits BEHIND passenger (+Z, since passenger faces -Z)
	var bh := 0.78 if high_back else 0.56
	var back_z := cushion_top.z + 0.215
	MeshHelper.box(root, Vector3(w, bh, 0.085), Vector3(cushion_top.x, cushion_top.y + bh * 0.5 - 0.04, back_z), fabric, Vector3(-5 if high_back else 0, 0, 0), false)
	if high_back:
		MeshHelper.box(root, Vector3(w * 0.86, 0.16, 0.09), Vector3(cushion_top.x, cushion_top.y + bh - 0.05, back_z - 0.01), head_mat, Vector3(-5, 0, 0), false)
	else:
		MeshHelper.box(root, Vector3(w * 0.92, 0.06, 0.09), Vector3(cushion_top.x, cushion_top.y + bh - 0.06, back_z), trim, Vector3.ZERO, false)
	# Seat legs / pedestal
	MeshHelper.box(root, Vector3(w * 0.75, 0.34, 0.06), Vector3(cushion_top.x, cushion_top.y - 0.26, cushion_top.z + 0.12), frame_mat, Vector3.ZERO, false)

static func _build_single_seat(root: Node3D, cushion_top: Vector3, w: float, fabric: Material, trim: Material, frame_mat: Material, high_back: bool, armrests: bool) -> void:
	_add_passenger_seat(root, cushion_top, w, high_back, fabric, trim, head_mat_for(trim), frame_mat)
	if armrests:
		for sgn in [-1.0, 1.0]:
			MeshHelper.box(root, Vector3(0.05, 0.06, 0.36), Vector3(cushion_top.x + sgn * (w * 0.5 + 0.02), cushion_top.y + 0.20, cushion_top.z + 0.04), frame_mat, Vector3.ZERO, false)

static func head_mat_for(m: Material) -> Material:
	return m

static func _add_crew(root: Node3D, refs: Dictionary, key: String, local_pos: Vector3, seed_v: int, role: String, sitting: bool) -> void:
	var script: Script = load("res://scripts/passengers/human_visual.gd") if ResourceLoader.exists("res://scripts/passengers/human_visual.gd") else null
	if script == null:
		return
	var h = script.new()
	h.name = role.capitalize() + "Crew"
	root.add_child(h)
	h.position = local_pos
	if h.has_method("setup_human"):
		h.setup_human(seed_v, role)
	if h.has_method("set_sitting"):
		h.set_sitting(sitting)
	if h.has_method("set_arm_pose"):
		h.set_arm_pose("driving" if sitting else "holding_rail")
	if sitting:
		# Seated at driver seat cushion height (floor_y + 0.46)
		h.position.y = local_pos.y
	refs[key] = h
