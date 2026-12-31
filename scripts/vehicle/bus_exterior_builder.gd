extends RefCounted

## Exterior shell for Indian buses: real window & door openings, livery paint with continuous
## side UVs, roof pods/racks, plates, LED/Hindi boards, wheel visuals.
## Local frame: front = -Z, left (door side) = -X, right (driver RHD) = +X, y=0 road contact.

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")
const TextureFactory = preload("res://scripts/utils/texture_factory.gd")
const BusCatalog = preload("res://scripts/data/bus_catalog.gd")

static func build_exterior(root: Node3D, spec: Dictionary, liv: Dictionary, refs: Dictionary) -> void:
	var L := float(spec["length"])
	var W := float(spec["width"])
	var H := float(spec["height"])
	var style := String(spec.get("style", "city"))
	var wheel_r := float(spec["wheel_radius"])
	var wheel_w := float(spec["wheel_width"])
	var track := float(spec["track_width"])
	var axle_z: Array = spec["axle_z"]
	var door_zs: Array = spec["doors"]

	var col_p: Color = liv["primary"]
	var col_s: Color = liv["secondary"]
	var col_a: Color = liv["accent"]
	var pattern := String(liv.get("pattern", "stripe"))

	var floor_y := floor_height_for(style)
	var belt_y := floor_y + 0.66
	if style == "coach" or style == "coach_modern" or style == "benz" or style == "luxury" or style == "sleeper":
		belt_y = floor_y + 0.74
	var roof_y := H - 0.14
	var front_z := -L * 0.5
	var rear_z := L * 0.5
	var half_w := W * 0.5
	var win_top := roof_y - 0.06

	var liv_mat := TextureFactory.livery_material(col_p, col_s, col_a, pattern).duplicate() as StandardMaterial3D
	liv_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	liv_mat.roughness = 0.32
	liv_mat.metallic = 0.18

	var p_mat := MeshHelper.mat(col_p, 0.34, 0.15)
	var s_mat := MeshHelper.mat(col_s, 0.38, 0.1)
	var a_mat := MeshHelper.mat(col_a, 0.36, 0.12)
	var roof_mat := MeshHelper.mat(col_p.lightened(0.22) if col_p.get_luminance() < 0.55 else col_p, 0.42, 0.1)
	var dark := MeshHelper.mat(Color(0.14, 0.15, 0.17), 0.72, 0.15)
	var chrome := MeshHelper.mat(Color(0.80, 0.82, 0.85), 0.24, 0.82)
	var black_trim := MeshHelper.mat(Color(0.07, 0.07, 0.08), 0.62, 0.05)
	var glass := MeshHelper.make_mat(Color(0.20, 0.32, 0.42, 0.20), 0.06, 0.2, Color(0, 0, 0), 1.0, true)

	# Unique per-bus lamp materials
	var hl_mat := MeshHelper.make_mat(Color(0.98, 0.97, 0.88), 0.2, 0.0, Color(1.0, 0.95, 0.78), 0.0)
	var park_mat := MeshHelper.make_mat(Color(1.0, 0.85, 0.40), 0.2, 0.0, Color(1.0, 0.72, 0.2), 0.0)
	var tail_mat := MeshHelper.make_mat(Color(0.72, 0.06, 0.06), 0.25, 0.0, Color(1.0, 0.08, 0.05), 0.25)
	var ind_l_mat := MeshHelper.make_mat(Color(0.95, 0.55, 0.06), 0.25, 0.0, Color(1.0, 0.55, 0.04), 0.0)
	var ind_r_mat := MeshHelper.make_mat(Color(0.95, 0.55, 0.06), 0.25, 0.0, Color(1.0, 0.55, 0.04), 0.0)
	var rev_mat := MeshHelper.make_mat(Color(0.85, 0.86, 0.88), 0.25, 0.0, Color(1.0, 1.0, 1.0), 0.0)
	var neon_mat := MeshHelper.make_mat(col_a, 0.3, 0.0, col_a, 2.2)
	var mats: Dictionary = refs["mats"]
	mats["headlight"] = hl_mat
	mats["park"] = park_mat
	mats["tail"] = tail_mat
	mats["ind_l"] = ind_l_mat
	mats["ind_r"] = ind_r_mat
	mats["reverse"] = rev_mat
	mats["neon"] = neon_mat
	refs["hl_mat"] = hl_mat
	refs["tail_mat"] = tail_mat
	refs["glass_mat"] = glass

	# ---- Build holes for left & right side walls (z, y rects) ----
	var win_holes_l: Array = []
	var win_holes_r: Array = []
	var side_holes_l: Array = []
	var side_holes_r: Array = []

	# Door cutouts on LEFT (-X) only (Indian kerb side)
	for dz_v in door_zs:
		var dz := float(dz_v)
		var dw := 1.12 if style != "mini" else 0.94
		var door_rect := {"z0": dz - dw * 0.5, "z1": dz + dw * 0.5, "y0": 0.40, "y1": win_top - 0.06}
		side_holes_l.append(door_rect)
		if not refs.has("door_holes"):
			refs["door_holes"] = []
		refs["door_holes"].append({"z": dz, "w": dw, "y_top": win_top - 0.06, "y_bot": 0.40})

	# Window bays: compute evenly spaced window openings between front header and rear corner,
	# skipping door spans. Use regular pitch per category for clean Indian bus window rhythm.
	var pitch := 1.42
	if style == "mini":
		pitch = 1.08
	elif style == "coach" or style == "coach_modern" or style == "benz":
		pitch = 1.36
	elif style == "luxury":
		pitch = 1.44
	elif style == "sleeper":
		pitch = 1.22

	var win_margin_front := front_z + 1.05
	if bool(spec.get("twin_windshield", false)):
		win_margin_front = front_z + 0.42
	var win_margin_rear := rear_z - 0.36

	# Collect blocked z-ranges (doors + wheel arches don't block windows, only skirts)
	var blocked_z: Array = []
	for dz2 in door_zs:
		var dw2 := 1.12 if style != "mini" else 0.94
		blocked_z.append([float(dz2) - dw2 * 0.5 - 0.06, float(dz2) + dw2 * 0.5 + 0.06])

	var z_cursor := win_margin_front
	while z_cursor + pitch <= win_margin_rear + 0.05:
		var wz0 := z_cursor + 0.08
		var wz1 := z_cursor + pitch - 0.09
		var overlaps := false
		for bz in blocked_z:
			if wz1 > float(bz[0]) - 0.04 and wz0 < float(bz[1]) + 0.04:
				overlaps = true
				break
		if not overlaps and wz1 - wz0 > 0.42:
			var wh := {"z0": wz0, "z1": wz1, "y0": belt_y, "y1": win_top - 0.04}
			win_holes_l.append(wh)
			win_holes_r.append(wh.duplicate())
		z_cursor += pitch

	# Extra wider coach panorama windows on right if door skipped left alignment nicely
	if win_holes_r.is_empty():
		win_holes_r.append({"z0": front_z + 1.0, "z1": rear_z - 0.5, "y0": belt_y, "y1": win_top - 0.04})

	for wh_l in win_holes_l:
		side_holes_l.append(wh_l)
	for wh_r in win_holes_r:
		side_holes_r.append(wh_r)

	# Wheel arch cutouts in lower skirt (both sides)
	var skirt_y0 := 0.38
	for az_v in axle_z:
		var az := float(az_v)
		var arch_w := wheel_w * 0.5 + 0.26
		var arch_top := minf(belt_y - 0.06, wheel_r * 2.0 + 0.11)
		var arch := {"z0": az - arch_w, "z1": az + arch_w, "y0": skirt_y0 - 0.02, "y1": arch_top}
		side_holes_l.append(arch)
		side_holes_r.append(arch.duplicate())

	# Build livery side walls with all cutouts in one mesh each
	var left_wall := _wall_mesh_with_holes(side_holes_l, 0.38, win_top, -half_w + 0.03, front_z + 0.18, rear_z - 0.18, -1.0, L, belt_y)
	left_wall.material_override = liv_mat
	root.add_child(left_wall)
	var right_wall := _wall_mesh_with_holes(side_holes_r, 0.38, win_top, half_w - 0.03, front_z + 0.18, rear_z - 0.18, 1.0, L, belt_y)
	right_wall.material_override = liv_mat
	root.add_child(right_wall)

	# Window glass panes (thin quads inside openings) & 3D black window rubber seals
	for side_i in range(2):
		var sgn := -1.0 if side_i == 0 else 1.0
		var holes: Array = win_holes_l if side_i == 0 else win_holes_r
		for wh in holes:
			var z0 := float(wh["z0"])
			var z1 := float(wh["z1"])
			var y0 := float(wh["y0"])
			var y1 := float(wh["y1"])
			var g := MeshHelper.box(root, Vector3(0.025, y1 - y0 - 0.03, z1 - z0 - 0.03), Vector3(sgn * (half_w - 0.03), (y0 + y1) * 0.5, (z0 + z1) * 0.5), glass, Vector3.ZERO, false)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Rubber seal strips
			MeshHelper.box(root, Vector3(0.04, 0.035, z1 - z0 + 0.03), Vector3(sgn * (half_w - 0.025), y0, (z0 + z1) * 0.5), black_trim, Vector3.ZERO, false)
			MeshHelper.box(root, Vector3(0.04, 0.035, z1 - z0 + 0.03), Vector3(sgn * (half_w - 0.025), y1, (z0 + z1) * 0.5), black_trim, Vector3.ZERO, false)
		# Accent belt rail above windows / below windows (nice chrome or accent trim line)
		MeshHelper.box(root, Vector3(0.03, 0.045, L - 0.42), Vector3(sgn * (half_w - 0.01), belt_y - 0.03, 0.0), chrome, Vector3.ZERO, false)
		# Door vertical jambs on left
		if side_i == 0:
			for dz_v2 in door_zs:
				var dz3 := float(dz_v2)
				var dw3 := 1.12 if style != "mini" else 0.94
				for edge in [-1.0, 1.0]:
					MeshHelper.box(root, Vector3(0.09, win_top - 0.38, 0.06), Vector3(sgn * (half_w - 0.03), (win_top + 0.38) * 0.5, dz3 + edge * (dw3 * 0.5 + 0.03)), black_trim, Vector3.ZERO, false)
				# Entry steps visible inside open doorway
				MeshHelper.box(root, Vector3(0.28, 0.05, dw3 - 0.06), Vector3(-half_w + 0.18, 0.50, dz3), dark, Vector3.ZERO, false)
				MeshHelper.box(root, Vector3(0.32, 0.05, dw3 - 0.06), Vector3(-half_w + 0.38, 0.64, dz3), dark, Vector3.ZERO, false)
				MeshHelper.box(root, Vector3(0.045, 0.02, dw3 - 0.08), Vector3(-half_w + 0.29, 0.53, dz3), MeshHelper.mat(Color(1.0, 0.8, 0.1)), Vector3.ZERO, false)

	# Luggage bay seams & chrome handles on coaches (below window line)
	if bool(spec.get("luggage_bays", false)):
		for bz in range(int(front_z + 1.6), int(rear_z - 1.4)):
			var zz := float(bz) + 0.2
			var skip := false
			for az_v2 in axle_z:
				if absf(zz - float(az_v2)) < 0.95:
					skip = true
			for dz4 in door_zs:
				if absf(zz - float(dz4)) < 0.8:
					skip = true
			if not skip:
				for sgn2 in [-1.0, 1.0]:
					MeshHelper.box(root, Vector3(0.015, belt_y - 0.46, 0.018), Vector3(sgn2 * (half_w - 0.005), (belt_y + 0.38) * 0.5, zz - 0.55), black_trim, Vector3.ZERO, false)
					MeshHelper.box(root, Vector3(0.02, 0.03, 0.22), Vector3(sgn2 * (half_w - 0.002), belt_y - 0.12, zz), chrome, Vector3.ZERO, false)

	# ---- Roof cap ----
	MeshHelper.box(root, Vector3(W - 0.04, 0.16, L - 0.04), Vector3(0, H - 0.08, 0), roof_mat, Vector3.ZERO, true)
	if bool(spec.get("ac_roof", false)):
		var ac_len := L * 0.36
		MeshHelper.box(root, Vector3(W * 0.66, 0.24, ac_len), Vector3(0, H + 0.11, -L * 0.10), MeshHelper.mat(Color(0.88, 0.89, 0.90), 0.4, 0.2), Vector3.ZERO, true)
		MeshHelper.box(root, Vector3(W * 0.58, 0.08, ac_len * 0.9), Vector3(0, H + 0.26, -L * 0.10), dark, Vector3.ZERO, false)
		MeshHelper.box(root, Vector3(W * 0.56, 0.18, 1.5), Vector3(0, H + 0.09, rear_z - 2.2), MeshHelper.mat(Color(0.86, 0.87, 0.88)), Vector3.ZERO, false)
	else:
		# Emergency roof hatches & ventilator
		MeshHelper.box(root, Vector3(0.72, 0.06, 0.72), Vector3(0, H + 0.03, front_z + 3.4), MeshHelper.mat(Color(0.86, 0.86, 0.84)), Vector3.ZERO, false)
		MeshHelper.cyl(root, 0.22, 0.26, 0.20, Vector3(0, H + 0.10, -0.4), chrome, Vector3.ZERO, 10, false)

	if bool(spec.get("roof_rack", false)):
		_build_roof_rack(root, L, W, H, chrome, dark)

	# ---- Front face (z = front_z) ----
	# Front apron below windshield (solid painted nose)
	var wind_bot := floor_y + 0.42
	MeshHelper.box(root, Vector3(W - 0.04, wind_bot - 0.56, 0.14), Vector3(0, (wind_bot + 0.56) * 0.5, front_z + 0.07), p_mat)
	# Saffron/secondary nose band
	MeshHelper.box(root, Vector3(W - 0.02, 0.12, 0.155), Vector3(0, wind_bot - 0.05, front_z + 0.065), s_mat, Vector3.ZERO, false)
	# Windshield top header (holds LED destination board)
	var head_h := H - 0.13 - (win_top - 0.04)
	MeshHelper.box(root, Vector3(W - 0.04, maxf(0.16, head_h + 0.10), 0.14), Vector3(0, (H - 0.13 + win_top) * 0.5 + 0.02, front_z + 0.07), s_mat)
	# A-pillars left/right
	for sx in [-1.0, 1.0]:
		MeshHelper.box(root, Vector3(0.11, win_top - wind_bot + 0.05, 0.15), Vector3(sx * (half_w - 0.055), (win_top + wind_bot) * 0.5, front_z + 0.07), p_mat)

	# Windshield glass (slightly sloped for coach aerodynamic feel)
	var ws_h := win_top - wind_bot
	var ws_cy := (win_top + wind_bot) * 0.5
	var ws_tilt := -7.0 if (style != "city" and style != "govt" and style != "mini") else -2.5
	if bool(spec.get("twin_windshield", false)):
		for sx2 in [-1.0, 1.0]:
			MeshHelper.box(root, Vector3(W * 0.44, ws_h - 0.04, 0.035), Vector3(sx2 * W * 0.232, ws_cy, front_z + 0.035), glass, Vector3(ws_tilt, 0, 0), false)
		MeshHelper.box(root, Vector3(0.065, ws_h, 0.09), Vector3(0, ws_cy, front_z + 0.05), black_trim, Vector3(ws_tilt, 0, 0), false)
	else:
		MeshHelper.box(root, Vector3(W - 0.26, ws_h - 0.04, 0.035), Vector3(0, ws_cy, front_z + 0.035), glass, Vector3(ws_tilt, 0, 0), false)

	# Wipers (black thin bars on windshield)
	for wx in [-W * 0.23, W * 0.23]:
		MeshHelper.box(root, Vector3(0.025, ws_h * 0.62, 0.03), Vector3(wx, wind_bot + ws_h * 0.28, front_z - 0.005), black_trim, Vector3(ws_tilt, 0, -18 if wx < 0 else 18), false)

	# Destination LED / painted board on forehead
	var board_bg := Color(0.08, 0.09, 0.10) if bool(spec.get("led_board", false)) else Color(0.97, 0.82, 0.22)
	var board_fg := Color(1.0, 0.70, 0.14) if bool(spec.get("led_board", false)) else Color(0.08, 0.08, 0.08)
	if bool(spec.get("led_board", false)):
		MeshHelper.box(root, Vector3(W * 0.78, 0.40, 0.06), Vector3(0, H - 0.34, front_z + 0.01), black_trim, Vector3.ZERO, false)
		var eng_l := MeshHelper.label3d(root, String(spec["board_english"]), Vector3(0, H - 0.25, front_z - 0.03), 44, board_fg, Color(0, 0, 0, 0), Vector3(0, 180, 0), 0.0042, false, 0)
		_fit_label_width(eng_l, W * 0.70)
		var hin_l := MeshHelper.label3d(root, String(spec["board_hindi"]), Vector3(0, H - 0.44, front_z - 0.03), 40, Color(1.0, 0.88, 0.45), Color(0, 0, 0, 0), Vector3(0, 180, 0), 0.0038, false, 0)
		_fit_label_width(hin_l, W * 0.70)
	else:
		MeshHelper.sign_board(root, Vector3(0, H - 0.32, front_z - 0.015), 180.0, Vector2(W * 0.76, 0.34), String(spec["board_hindi"]), board_bg, board_fg, 40, col_a)

	# Grille & brand badge
	MeshHelper.box(root, Vector3(W * 0.38, 0.26, 0.05), Vector3(0, 0.92, front_z - 0.01), dark, Vector3.ZERO, false)
	for gi in range(4):
		MeshHelper.box(root, Vector3(W * 0.35, 0.022, 0.06), Vector3(0, 0.82 + gi * 0.065, front_z - 0.02), chrome, Vector3.ZERO, false)
	MeshHelper.cyl(root, 0.075, 0.075, 0.04, Vector3(0, 1.12, front_z - 0.03), chrome, Vector3(90, 0, 0), 14, false)

	# Front bumper (heavy steel with overriders) + plate
	MeshHelper.box(root, Vector3(W + 0.04, 0.26, 0.30), Vector3(0, 0.54, front_z - 0.07), dark)
	MeshHelper.box(root, Vector3(W + 0.05, 0.045, 0.31), Vector3(0, 0.68, front_z - 0.07), chrome, Vector3.ZERO, false)
	_add_plate(root, Vector3(0, 0.54, front_z - 0.23), true, String(spec["plate_prefix"]), L)

	# Headlights, parking lamps, front indicators
	var round_l := bool(spec.get("round_lights", false))
	var hx := half_w - 0.28
	for sx3 in [-1.0, 1.0]:
		if round_l:
			MeshHelper.cyl(root, 0.135, 0.135, 0.08, Vector3(sx3 * hx, 0.95, front_z - 0.02), chrome, Vector3(90, 0, 0), 16, false)
			MeshHelper.cyl(root, 0.112, 0.112, 0.06, Vector3(sx3 * hx, 0.95, front_z - 0.05), hl_mat, Vector3(90, 0, 0), 16, false)
			MeshHelper.cyl(root, 0.07, 0.07, 0.05, Vector3(sx3 * (hx - 0.26), 0.95, front_z - 0.04), park_mat, Vector3(90, 0, 0), 12, false)
		else:
			MeshHelper.box(root, Vector3(0.34, 0.20, 0.06), Vector3(sx3 * hx, 0.96, front_z - 0.02), chrome, Vector3.ZERO, false)
			MeshHelper.box(root, Vector3(0.29, 0.15, 0.06), Vector3(sx3 * hx, 0.96, front_z - 0.04), hl_mat, Vector3.ZERO, false)
			MeshHelper.box(root, Vector3(0.12, 0.12, 0.05), Vector3(sx3 * (hx - 0.26), 0.95, front_z - 0.03), park_mat, Vector3.ZERO, false)
		var imat: Material = ind_l_mat if sx3 < 0 else ind_r_mat
		MeshHelper.box(root, Vector3(0.28, 0.08, 0.06), Vector3(sx3 * hx, 0.77, front_z - 0.03), imat, Vector3.ZERO, false)
		# Fog lamps
		MeshHelper.cyl(root, 0.055, 0.055, 0.05, Vector3(sx3 * (half_w - 0.42), 0.53, front_z - 0.225), hl_mat, Vector3(90, 0, 0), 10, false)

	# Decorative flag / ribbon above windshield (subtle saffron/green motif strip)
	MeshHelper.box(root, Vector3(W * 0.62, 0.05, 0.03), Vector3(0, H - 0.13, front_z - 0.015), MeshHelper.mat(Color(1.0, 0.55, 0.1)), Vector3.ZERO, false)

	# ---- Rear face (z = rear_z) ----
	var rear_win_y0 := belt_y + 0.12
	var rear_win_y1 := win_top - 0.08
	MeshHelper.box(root, Vector3(W - 0.04, rear_win_y0 - 0.56, 0.14), Vector3(0, (rear_win_y0 + 0.56) * 0.5, rear_z - 0.07), p_mat)
	MeshHelper.box(root, Vector3(W - 0.04, H - 0.13 - rear_win_y1 + 0.06, 0.14), Vector3(0, (H - 0.13 + rear_win_y1) * 0.5, rear_z - 0.07), s_mat)
	for sx4 in [-1.0, 1.0]:
		MeshHelper.box(root, Vector3(0.14, rear_win_y1 - rear_win_y0 + 0.05, 0.14), Vector3(sx4 * (half_w - 0.07), (rear_win_y1 + rear_win_y0) * 0.5, rear_z - 0.07), p_mat)
	MeshHelper.box(root, Vector3(W - 0.36, rear_win_y1 - rear_win_y0 - 0.04, 0.035), Vector3(0, (rear_win_y1 + rear_win_y0) * 0.5, rear_z - 0.04), glass, Vector3.ZERO, false)
	# Engine door louvers
	MeshHelper.box(root, Vector3(W * 0.48, 0.42, 0.03), Vector3(0, 1.15, rear_z + 0.005), dark, Vector3.ZERO, false)
	for li in range(5):
		MeshHelper.box(root, Vector3(W * 0.45, 0.025, 0.04), Vector3(0, 0.98 + li * 0.08, rear_z + 0.012), chrome, Vector3.ZERO, false)
	# Rear bumper & tail lamps
	MeshHelper.box(root, Vector3(W + 0.04, 0.26, 0.28), Vector3(0, 0.54, rear_z + 0.06), dark)
	_add_plate(root, Vector3(0, 0.55, rear_z + 0.21), false, String(spec["plate_prefix"]), L)
	for sx5 in [-1.0, 1.0]:
		MeshHelper.box(root, Vector3(0.24, 0.42, 0.06), Vector3(sx5 * (half_w - 0.22), 0.96, rear_z + 0.01), black_trim, Vector3.ZERO, false)
		MeshHelper.box(root, Vector3(0.19, 0.18, 0.06), Vector3(sx5 * (half_w - 0.22), 1.07, rear_z + 0.025), tail_mat, Vector3.ZERO, false)
		var imat2: Material = ind_l_mat if sx5 < 0 else ind_r_mat
		MeshHelper.box(root, Vector3(0.19, 0.10, 0.06), Vector3(sx5 * (half_w - 0.22), 0.94, rear_z + 0.025), imat2, Vector3.ZERO, false)
		MeshHelper.box(root, Vector3(0.19, 0.07, 0.06), Vector3(sx5 * (half_w - 0.22), 0.85, rear_z + 0.025), rev_mat, Vector3.ZERO, false)
		MeshHelper.box(root, Vector3(0.38, 0.32, 0.03), Vector3(sx5 * track * 0.5, 0.28, float(axle_z[axle_z.size() - 1]) + wheel_r + 0.12), black_trim, Vector3.ZERO, false)

	# Rear Hindi slogan board ("HORN OK PLEASE" style Indian bus charm)
	var slogan := "हॉर्न ओके प्लीज़" if style != "luxury" and style != "coach" else "धन्यवाद • THANK YOU"
	MeshHelper.sign_board(root, Vector3(0, rear_win_y0 - 0.16, rear_z + 0.015), 0.0, Vector2(W * 0.56, 0.20), slogan, Color(0.98, 0.86, 0.20), Color(0.08, 0.08, 0.08), 30, col_s)

	# Neon trim strip (private luxury / sleeper coaches)
	if bool(spec.get("neon_trim", false)):
		for sgn3 in [-1.0, 1.0]:
			MeshHelper.box(root, Vector3(0.03, 0.035, L - 0.9), Vector3(sgn3 * (half_w + 0.006), win_top + 0.03, 0), neon_mat, Vector3.ZERO, false)
			MeshHelper.box(root, Vector3(0.03, 0.03, L - 0.9), Vector3(sgn3 * (half_w + 0.006), belt_y - 0.06, 0), neon_mat, Vector3.ZERO, false)

	# Side destination board (near front above windows) in Hindi/English
	var side_txt := String(spec["board_hindi"])
	for sgn4 in [-1.0, 1.0]:
		MeshHelper.sign_board(root, Vector3(sgn4 * (half_w + 0.008), win_top + 0.01, front_z + 2.6), -90.0 if sgn4 < 0 else 90.0, Vector2(2.1, 0.23), side_txt, Color(0.12, 0.12, 0.14), Color(1.0, 0.85, 0.3), 30, col_a)

	# Side mirrors on curved-out arms
	for sx6 in [-1.0, 1.0]:
		var mx: float = sx6 * (half_w + 0.30)
		MeshHelper.box(root, Vector3(0.34, 0.035, 0.035), Vector3(sx6 * (half_w + 0.15), win_top - 0.04, front_z + 0.34), chrome, Vector3.ZERO, false)
		MeshHelper.box(root, Vector3(0.035, 0.55, 0.035), Vector3(mx, win_top - 0.30, front_z + 0.34), chrome, Vector3.ZERO, false)
		MeshHelper.box(root, Vector3(0.09, 0.44, 0.22), Vector3(mx, win_top - 0.36, front_z + 0.36), black_trim, Vector3.ZERO, false)
		MeshHelper.box(root, Vector3(0.012, 0.39, 0.19), Vector3(mx - sx6 * 0.05, win_top - 0.36, front_z + 0.36), chrome, Vector3.ZERO, false)

	# Kerb mirror on right front fender (driver sees front-left/right kerb)
	MeshHelper.cyl(root, 0.11, 0.11, 0.04, Vector3(half_w - 0.12, win_top - 0.22, front_z - 0.02), black_trim, Vector3(20, 0, 0), 12, false)

static func floor_height_for(style: String) -> float:
	match style:
		"mini":
			return 0.58
		"sleeper":
			return 1.26
		"coach", "coach_modern", "benz", "luxury":
			return 0.98
		_:
			return 0.78

static func _fit_label_width(lbl: Label3D, max_w: float) -> void:
	if lbl == null or lbl.font == null:
		return
	var w: float = lbl.font.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.font_size).x * lbl.pixel_size
	if w > max_w and w > 0.001:
		lbl.pixel_size = lbl.pixel_size * (max_w / w)

static func _add_plate(parent: Node3D, pos: Vector3, front: bool, prefix: String, L: float) -> void:
	var suffix := " KA 4821"
	var h := absi(prefix.hash()) % 90 + 10
	suffix = " K%d %d" % [h % 10, 1000 + (absi(prefix.hash() * 7) % 8999)]
	var txt := prefix + suffix
	MeshHelper.sign_board(parent, pos, 180.0 if front else 0.0, Vector2(0.58, 0.14), txt, Color(0.98, 0.78, 0.06), Color(0.04, 0.04, 0.04), 32, Color(0.1, 0.1, 0.1))

static func _build_roof_rack(root: Node3D, L: float, W: float, H: float, chrome: Material, dark: Material) -> void:
	var rw := W * 0.88
	var rl := L * 0.64
	var rz0 := -L * 0.08
	var rail_mat := MeshHelper.mat(Color(0.68, 0.70, 0.72), 0.35, 0.7)
	# Side rails (top & mid)
	for sx in [-1.0, 1.0]:
		MeshHelper.cyl(root, 0.022, 0.022, rl, Vector3(sx * rw * 0.5, H + 0.24, rz0), rail_mat, Vector3(90, 0, 0), 8, false)
		MeshHelper.cyl(root, 0.018, 0.018, rl, Vector3(sx * rw * 0.5, H + 0.11, rz0), rail_mat, Vector3(90, 0, 0), 8, false)
		# Stanchions
		for k in range(7):
			var zz := rz0 - rl * 0.5 + float(k) * rl / 6.0
			MeshHelper.cyl(root, 0.018, 0.018, 0.24, Vector3(sx * rw * 0.5, H + 0.12, zz), rail_mat, Vector3.ZERO, 6, false)
	# Cross bars & bows
	for k2 in range(9):
		var zz2 := rz0 - rl * 0.5 + float(k2) * rl / 8.0
		MeshHelper.cyl(root, 0.016, 0.016, rw, Vector3(0, H + 0.04, zz2), rail_mat, Vector3(0, 0, 90), 6, false)
		if k2 == 0 or k2 == 8:
			MeshHelper.cyl(root, 0.02, 0.02, rw, Vector3(0, H + 0.24, zz2), rail_mat, Vector3(0, 0, 90), 8, false)

	# Colourful Indian luggage: duffel bags, suitcases, bedrolls & sacks
	var bag_colors := [
		Color(0.76, 0.18, 0.14), Color(0.16, 0.36, 0.62), Color(0.92, 0.68, 0.16),
		Color(0.24, 0.50, 0.26), Color(0.52, 0.24, 0.56), Color(0.85, 0.82, 0.76),
		Color(0.36, 0.24, 0.16), Color(0.90, 0.42, 0.12),
	]
	var idx := 0
	for row in range(2):
		for k3 in range(5):
			var col: Color = bag_colors[idx % bag_colors.size()]
			var bm := MeshHelper.mat(col, 0.85, 0.0)
			var px := (-0.52 if row == 0 else 0.52) * (rw / 2.2)
			var pz := rz0 - rl * 0.36 + float(k3) * (rl * 0.18) + (0.15 if row == 1 else 0.0)
			var is_roll := (idx % 3 == 0)
			if is_roll:
				MeshHelper.cyl(root, 0.16, 0.16, 0.78, Vector3(px, H + 0.19, pz), bm, Vector3(0, 0, 90), 10, false)
			else:
				MeshHelper.box(root, Vector3(0.66, 0.30, 0.72), Vector3(px, H + 0.20, pz), bm, Vector3(0, (idx % 5 - 2) * 4.0, 0), true)
			# Rope strap
			MeshHelper.box(root, Vector3(0.68, 0.32, 0.03), Vector3(px, H + 0.20, pz), dark, Vector3.ZERO, false)
			idx += 1

## Sweep-slab exact rectangle subtraction to create a side wall mesh with clean door,
## window & wheel-arch cutouts. UVs continuous across full bus length for livery waves.
static func _wall_mesh_with_holes(holes: Array, y0: float, y1: float, x: float, z0: float, z1: float, normal_x: float, L: float, belt_y: float) -> MeshInstance3D:
	var zcuts: Array = [z0, z1]
	for h in holes:
		var hz0 := maxf(z0, float(h["z0"]))
		var hz1 := minf(z1, float(h["z1"]))
		if hz1 > hz0:
			zcuts.append(hz0)
			zcuts.append(hz1)
	zcuts.sort()

	# Unique cut points
	var cuts: Array = []
	for zc in zcuts:
		if cuts.is_empty() or absf(float(zc) - float(cuts[cuts.size() - 1])) > 0.001:
			cuts.append(zc)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idxs := PackedInt32Array()
	var nvec := Vector3(normal_x, 0, 0)
	var v_top_ref := belt_y + 0.08
	var v_span := maxf(0.5, v_top_ref - 0.38)

	for i in range(cuts.size() - 1):
		var za := float(cuts[i])
		var zb := float(cuts[i + 1])
		if zb - za < 0.002:
			continue
		var zm := (za + zb) * 0.5
		var yints: Array = []
		for h in holes:
			if zm > float(h["z0"]) and zm < float(h["z1"]):
				yints.append([maxf(y0, float(h["y0"])), minf(y1, float(h["y1"]))])
		yints.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		# Merge overlapping y intervals
		var merged: Array = []
		for iv in yints:
			if merged.is_empty() or float(iv[0]) > float(merged[merged.size() - 1][1]) + 0.001:
				merged.append(iv.duplicate())
			else:
				merged[merged.size() - 1][1] = maxf(float(merged[merged.size() - 1][1]), float(iv[1]))
		# Complement inside [y0, y1]
		var cur_y := y0
		var solids: Array = []
		for m in merged:
			if float(m[0]) > cur_y + 0.002:
				solids.append([cur_y, float(m[0])])
			cur_y = maxf(cur_y, float(m[1]))
		if y1 > cur_y + 0.002:
			solids.append([cur_y, y1])

		for s in solids:
			var ya := float(s[0])
			var yb := float(s[1])
			if yb - ya < 0.002:
				continue
			var base := verts.size()
			verts.append(Vector3(x, ya, za))
			verts.append(Vector3(x, ya, zb))
			verts.append(Vector3(x, yb, zb))
			verts.append(Vector3(x, yb, za))
			for k in range(4):
				norms.append(nvec)
			uvs.append(Vector2((za + L * 0.5) / L, clampf((v_top_ref - ya) / v_span, 0.0, 1.0)))
			uvs.append(Vector2((zb + L * 0.5) / L, clampf((v_top_ref - ya) / v_span, 0.0, 1.0)))
			uvs.append(Vector2((zb + L * 0.5) / L, clampf((v_top_ref - yb) / v_span, 0.0, 1.0)))
			uvs.append(Vector2((za + L * 0.5) / L, clampf((v_top_ref - yb) / v_span, 0.0, 1.0)))
			# Winding so front face points along normal_x
			if normal_x > 0.0:
				idxs.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
			else:
				idxs.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idxs
	var mesh := ArrayMesh.new()
	if verts.size() > 0:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi
