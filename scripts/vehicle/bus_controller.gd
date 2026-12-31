extends VehicleBody3D

## Drivable RHD Indian bus physics, interior animation, lights, doors, audio & damage.
## Uses empirically verified Godot 4.8 VehicleBody3D/VehicleWheel3D behaviour:
##  - Visual front = -Z, left = -X, RHD driver = +X.
##  - Negative engine_force drives toward -Z (forward). Positive reverses (+Z).
##  - Positive `steering` turns LEFT while moving forward.

signal door_toggled(open: bool)
signal horn_sounded
signal gear_changed(gear: int)
signal collided(impact_speed: float)
signal engine_toggled(running: bool)
signal headlight_changed(mode: int)
signal indicator_changed(mode: int)
signal transmission_changed(mode: String)
signal low_fuel_warning

const BusCatalog = preload("res://scripts/data/bus_catalog.gd")
const BusVisualBuilder = preload("res://scripts/vehicle/bus_visual_builder.gd")

@export var bus_id: String = "tata_starbus"
@export var livery_index: int = 0

var spec: Dictionary = {}
var _built: bool = false
var refs: Dictionary = {}
var seat_anchors: Array = []
var stand_anchors: Array = []

# Powertrain
var engine_running: bool = true
var transmission_mode: String = "auto"
var gear: int = 1 # -1 = R, 0 = N, 1..N = forward gears
var gear_ratios: Array = []
var reverse_ratio: float = 6.6
var final_drive: float = 5.2
var idle_rpm: float = 760.0
var max_rpm: float = 2600.0
var shift_rpm: float = 2050.0
var rpm: float = 780.0
var clutch_pedal: float = 0.0
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_on: bool = false
var manual_handbrake_latch: bool = false
var controls_enabled: bool = true
var distance_scale: float = 1.0 # route_scale so real-km fuel burn & odometer match route km
var odometer_real_km: float = 0.0

# Fuel / condition / air brakes
var fuel_capacity: float = 180.0
var fuel_l: float = 180.0
var fuel_burned_l: float = 0.0
var condition: float = 100.0
var air_bar: float = 8.4
var brake_temp_c: float = 32.0
var brake_fade_resist: float = 0.0
var _low_fuel_warned: bool = false
var _brake_hot_warned: bool = false
var _air_low_warned: bool = false

# Doors / lights / indicators / wipers
var doors_open: bool = false
var door_target: int = 0
var door_open_frac: float = 0.0
var headlight_mode: int = 0 # 0 off, 1 low, 2 high
var indicator_mode: int = 0 # 0 off, 1 left, 2 right, 3 hazard
var indicator_blink_on: bool = false
var cabin_light_on: bool = false
var wipers_on: bool = false
var audio_enabled: bool = true
var night_active: bool = false
var allow_day_spots: bool = false

# Internals
var _wheel_nodes: Array = []
var _wheel_mounts: Array = []
var _grip_mult: float = 1.0
var _tyre_bonus: float = 1.0
var _shift_timer: float = 0.0
var _shift_cd: float = 0.0
var _brake_hold_time: float = 0.0
var _reverse_active: bool = false
var _ind_timer: float = 0.0
var _wiper_phase: float = 0.0
var _collision_cd: float = 0.0
var _last_vel: Vector3 = Vector3.ZERO
var _has_last_vel: bool = false
var _steer_angle_cur: float = 0.0
var _door_sound_played_open: bool = false
var _door_sound_played_close: bool = true
var _horn_prev: bool = false
var _brake_prev_high: bool = false
var _toast_cd: float = 0.0
var _test_override: bool = false
var _ov_throttle: float = 0.0
var _ov_brake: float = 0.0
var _ov_steer: float = 0.0
var _ov_hb: bool = false

# Audio players
var _eng_players: Array = [] # idle, low, mid, high
var _wind_player: AudioStreamPlayer = null
var _horn_player: AudioStreamPlayer = null
var _murmur_player: AudioStreamPlayer = null

func _ready() -> void:
	if not _built:
		_build()

## Safe to call BEFORE add_child (showroom, gameplay spawner) or after (re-skin).
func configure(p_bus_id: String, p_livery: int = 0) -> void:
	bus_id = p_bus_id if BusCatalog.has_id(p_bus_id) else "tata_starbus"
	livery_index = maxi(0, p_livery)
	spec = BusCatalog.get_by_id(bus_id).duplicate(true)
	if is_inside_tree():
		_build()

## Apply career spec (upgrades) + stored wear/fuel; call before or right after add_child.
func configure_career(p_bus_id: String, p_livery: int, modified_spec: Dictionary, cond_pct: float, fuel_litres: float) -> void:
	bus_id = p_bus_id if BusCatalog.has_id(p_bus_id) else "tata_starbus"
	livery_index = maxi(0, p_livery)
	spec = modified_spec.duplicate(true)
	if is_inside_tree():
		_build()
	condition = clampf(cond_pct, 5.0, 100.0)
	fuel_capacity = float(spec.get("fuel_capacity", 180.0))
	fuel_l = clampf(fuel_litres, 0.0, fuel_capacity)
	condition = clampf(cond_pct, 5.0, 100.0)
	fuel_l = clampf(fuel_litres, 0.0, fuel_capacity)

func _build() -> void:
	spec = BusCatalog.get_by_id(bus_id).duplicate(true) if spec.is_empty() or String(spec.get("id", "")) != bus_id else spec
	if spec.is_empty():
		spec = BusCatalog.get_all()[0].duplicate(true)
	livery_index = clampi(livery_index, 0, maxi(0, (spec.get("liveries", []) as Array).size() - 1))

	# Clear previous visual root, wheels & shapes on rebuild
	for c in get_children():
		if c is VehicleWheel3D or c is CollisionShape3D or c.name == "VisualRoot":
			c.free()
	_wheel_nodes.clear()
	_wheel_mounts.clear()

	mass = float(spec["mass"])
	collision_layer = 1
	collision_mask = 1
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.62, 0.15)
	linear_damp = 0.018
	angular_damp = 0.55
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8

	var L := float(spec["length"])
	var W := float(spec["width"])
	var H := float(spec["height"])

	var cs := CollisionShape3D.new()
	cs.name = "BusCollision"
	var bs := BoxShape3D.new()
	var box_h := H - 0.44
	bs.size = Vector3(W - 0.08, box_h, L - 0.12)
	cs.shape = bs
	cs.position = Vector3(0.0, 0.44 + box_h * 0.5, 0.0)
	add_child(cs)

	# VehicleWheel3D calibrated on Godot 4.8 probes
	var wr := float(spec["wheel_radius"])
	var rest_l := float(spec.get("susp_rest", 0.38))
	var travel := float(spec.get("susp_travel", 0.28))
	var stiff_scale := clampf(float(spec.get("susp_stiffness", 42.0)) / 42.0, 0.7, 1.7)
	var stiffness := 110.0 * (mass / 11800.0) * stiff_scale
	var max_force := maxf(110000.0, mass * 12.5)
	var damp_c := 6.0 * (float(spec.get("susp_damp_c", 4.5)) / 4.5)
	var damp_r := 8.0 * (float(spec.get("susp_damp_r", 5.5)) / 5.5)
	var track := float(spec["track_width"])
	var axle_z: Array = spec["axle_z"]
	var drive_axles: Array = spec.get("drive_axle_indices", [axle_z.size() - 1])
	_tyres_setup(track, axle_z, drive_axles, wr, rest_l, travel, stiffness, max_force, damp_c, damp_r)

	# Interior / exterior visuals
	refs = BusVisualBuilder.build_all(self, spec, livery_index)
	seat_anchors = refs.get("seat_anchors", [])
	stand_anchors = refs.get("standing_anchors", [])

	# Powertrain params
	gear_ratios = []
	for g in spec["gear_ratios"]:
		gear_ratios.append(float(g))
	reverse_ratio = float(spec.get("reverse_ratio", 6.6))
	final_drive = float(spec.get("final_drive", 5.2))
	idle_rpm = float(spec.get("idle_rpm", 760.0))
	max_rpm = float(spec.get("max_rpm", 2600.0))
	shift_rpm = float(spec.get("shift_rpm", 2050.0))
	fuel_capacity = float(spec.get("fuel_capacity", 180.0))
	fuel_l = fuel_capacity
	condition = 100.0
	rpm = idle_rpm
	air_bar = 8.4
	brake_temp_c = 32.0
	brake_fade_resist = float(spec.get("brake_fade_resist", 0.0))
	_tyres_apply_grip()

	# Audio loops (from pre-generated WAVs via Sound autoload)
	_setup_audio()

	_built = true
	_last_vel = linear_velocity
	_has_last_vel = true

func _tyres_setup(track: float, axle_z: Array, drive_axles: Array, wr: float, rest_l: float, travel: float, stiffness: float, max_force: float, damp_c: float, damp_r: float) -> void:
	for ai in range(axle_z.size()):
		var az := float(axle_z[ai])
		var is_drive := drive_axles.has(ai)
		for sx in [-1.0, 1.0]:
			var w := VehicleWheel3D.new()
			w.name = "Wheel_%d_%s" % [ai, "L" if sx < 0 else "R"]
			var mount_pos := Vector3(sx * track * 0.5, wr + rest_l, az)
			w.position = mount_pos
			w.wheel_radius = wr
			w.wheel_rest_length = rest_l
			w.suspension_travel = travel
			w.suspension_stiffness = stiffness
			w.suspension_max_force = max_force
			w.damping_compression = damp_c
			w.damping_relaxation = damp_r
			w.wheel_friction_slip = 4.4
			w.wheel_roll_influence = 0.03
			w.use_as_traction = is_drive
			w.use_as_steering = (ai == 0)
			add_child(w)
			_wheel_nodes.append(w)
			_wheel_mounts.append(mount_pos)

func _tyres_apply_grip() -> void:
	_tyre_bonus = float(spec.get("tyre_grip_bonus", 1.0))
	var slip := 4.4 * _grip_mult * _tyre_bonus
	for w in _wheel_nodes:
		if is_instance_valid(w):
			(w as VehicleWheel3D).wheel_friction_slip = slip

func set_grip_multiplier(g: float) -> void:
	_grip_mult = clampf(g, 0.4, 1.3)
	_tyres_apply_grip()

func _setup_audio() -> void:
	for p in _eng_players:
		if is_instance_valid(p):
			p.queue_free()
	_eng_players.clear()
	# `Sound` autoload via get_node so this script stays compilable without global lookup issues
	var sound: Node = get_node_or_null("/root/Sound")
	if sound == null:
		return
	var names := ["engine_idle", "engine_low", "engine_mid", "engine_high"]
	for i in range(4):
		var pl := AudioStreamPlayer.new()
		pl.name = "EngLoop%d" % i
		pl.bus = "Engine"
		pl.volume_db = -80.0
		var st: AudioStream = sound.call("get_stream", names[i], true)
		pl.stream = st
		add_child(pl)
		if st != null:
			pl.play()
		_eng_players.append(pl)
	_wind_player = sound.call("create_player", self, "road_wind", true, "Ambience", -40.0)
	if _wind_player != null and _wind_player.stream != null:
		_wind_player.play()
	_horn_player = sound.call("create_player", self, "horn", true, "SFX", -4.0)
	_murmur_player = sound.call("create_player", self, "passenger_murmur", true, "Ambience", -40.0)
	if _murmur_player != null and _murmur_player.stream != null:
		_murmur_player.play()

# ---------------- Public controls / HUD getters ----------------

func get_forward_speed_ms() -> float:
	if not is_inside_tree():
		return 0.0
	var f: Vector3 = -global_transform.basis.z
	return f.dot(linear_velocity)

func get_speed_kmh() -> float:
	return get_forward_speed_ms() * 3.6

func get_abs_speed_kmh() -> float:
	return absf(get_speed_kmh())

func get_rpm() -> float:
	return rpm

func get_gear_display() -> String:
	if gear < 0:
		return "R"
	if gear == 0:
		return "N"
	return str(gear)

func get_fuel_l() -> float:
	return fuel_l

func get_fuel_frac() -> float:
	return clampf(fuel_l / maxf(1.0, fuel_capacity), 0.0, 1.0)

func get_condition() -> float:
	return condition

func get_air_bar() -> float:
	return air_bar

func get_brake_temp_c() -> float:
	return brake_temp_c

func get_max_steer_deg() -> float:
	return float(spec.get("steer_max_deg", 38.0))

func set_test_inputs(enable: bool, thr: float = 0.0, brk: float = 0.0, st: float = 0.0, hb: bool = false) -> void:
	_test_override = enable
	_ov_throttle = thr
	_ov_brake = brk
	_ov_steer = st
	_ov_hb = hb

func set_transmission(mode: String) -> void:
	transmission_mode = "manual" if mode == "manual" else "auto"
	if transmission_mode == "auto":
		_reverse_active = false
		if gear < 1:
			gear = 1
	transmission_changed.emit(transmission_mode)

func toggle_transmission() -> void:
	set_transmission("manual" if transmission_mode == "auto" else "auto")
	notify_toast("Transmission: " + ("MANUAL (Q/E shift, Shift clutch)" if transmission_mode == "manual" else "AUTOMATIC"), Color(0.7, 0.9, 1.0))

func shift_gear_up() -> void:
	if transmission_mode != "manual":
		return
	var max_g := gear_ratios.size()
	if gear < max_g:
		gear += 1
		_after_manual_shift()

func shift_gear_down() -> void:
	if transmission_mode != "manual":
		return
	if gear > -1:
		gear -= 1
		_after_manual_shift()

func _after_manual_shift() -> void:
	_shift_timer = 0.38
	_shift_cd = 0.5
	play_sfx("gear_shift", -6.0, 1.0)
	gear_changed.emit(gear)

func toggle_engine() -> void:
	if engine_running:
		engine_running = false
		play_sfx("air_brake", -10.0, 0.75)
	else:
		engine_running = true
		play_sfx("gear_shift", -5.0, 0.7)
	notify_toast("Engine " + ("STARTED" if engine_running else "OFF"), Color(0.75, 1.0, 0.75))
	engine_toggled.emit(engine_running)

func toggle_doors() -> bool:
	if doors_open or door_target == 1:
		door_target = 0
		doors_open = false
		door_toggled.emit(false)
		return true
	if get_abs_speed_kmh() > 5.0:
		notify_toast("Stop the bus below 5 km/h before opening doors!", Color(1.0, 0.45, 0.35))
		return false
	door_target = 1
	doors_open = true
	door_toggled.emit(true)
	return true

func set_doors_open(v: bool) -> void:
	if doors_open == v and door_target == (1 if v else 0):
		return
	if v:
		toggle_doors()
	else:
		door_target = 0
		doors_open = false
		door_toggled.emit(false)

func set_headlight_mode(m: int) -> void:
	headlight_mode = posmod(m, 3)
	headlight_changed.emit(headlight_mode)

func cycle_headlights() -> void:
	set_headlight_mode(headlight_mode + 1)
	notify_toast("Headlights: " + ["OFF", "LOW BEAM", "HIGH BEAM"][headlight_mode], Color(1.0, 0.95, 0.65))

func set_indicator(m: int) -> void:
	indicator_mode = posmod(m, 4)
	_ind_timer = 0.0
	indicator_changed.emit(indicator_mode)

func set_manual_handbrake(v: bool) -> void:
	manual_handbrake_latch = v

func refuel(litres: float) -> void:
	fuel_l = clampf(fuel_l + litres, 0.0, fuel_capacity)
	if fuel_l > fuel_capacity * 0.2:
		_low_fuel_warned = false

func repair(amount_pct: float) -> void:
	condition = clampf(condition + amount_pct, 0.0, 100.0)

func notify_toast(msg: String, col: Color = Color(1.0, 0.86, 0.4)) -> void:
	var g: Node = get_node_or_null("/root/Game")
	if g != null:
		g.call("toast", msg, col)

func play_sfx(sfx_name: String, vol_db: float = -4.0, pitch: float = 1.0) -> void:
	var sound: Node = get_node_or_null("/root/Sound")
	if sound != null:
		sound.call("play_3d", self, sfx_name, vol_db, pitch, 120.0)

func set_driver_view_hidden(hide_driver: bool) -> void:
	var dr = refs.get("driver_root")
	if dr != null and is_instance_valid(dr):
		dr.visible = not hide_driver

func get_driver_head_local() -> Vector3:
	if refs.has("driver_cam_pos"):
		return refs["driver_cam_pos"]
	return Vector3(0.66, 2.05, float(spec.get("length", 10.0)) * -0.5 + 1.2)

func get_cabin_cam_local() -> Vector3:
	if refs.has("cabin_cam_pos"):
		return refs["cabin_cam_pos"]
	return Vector3(0.0, 2.3, -1.5)

## Outside kerb positions & inner doorway points for each passenger door.
func get_door_world_info() -> Array:
	var out: Array = []
	if spec.is_empty():
		return out
	var W := float(spec["width"])
	var dzs: Array = spec.get("doors", [-4.0])
	var floor_y := 0.78
	if refs.has("floor_y"):
		floor_y = float(refs["floor_y"])
	for dz_v in dzs:
		var dz := float(dz_v)
		out.append({
			"outside": to_global(Vector3(-W * 0.5 - 0.85, -0.05, dz)),
			"step": to_global(Vector3(-W * 0.5 - 0.25, 0.25, dz)),
			"inside": to_global(Vector3(-W * 0.5 + 0.62, floor_y, dz)),
			"local_z": dz,
		})
	return out

## World target for an anchor (used for walking/larp to seats).
func recover_to_road(pos: Vector3, yaw_rad: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw_rad), pos + Vector3(0, 0.45, 0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	engine_force = 0.0
	brake = 40.0
	steering = 0.0
	_last_vel = Vector3.ZERO
	_has_last_vel = false

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled or get_tree().paused:
		return
	if event.is_action_pressed("doors"):
		toggle_doors()
	elif event.is_action_pressed("headlights"):
		cycle_headlights()
	elif event.is_action_pressed("ind_left"):
		set_indicator(0 if indicator_mode == 1 else 1)
	elif event.is_action_pressed("ind_right"):
		set_indicator(0 if indicator_mode == 2 else 2)
	elif event.is_action_pressed("hazard"):
		set_indicator(0 if indicator_mode == 3 else 3)
	elif event.is_action_pressed("engine_switch"):
		toggle_engine()
	elif event.is_action_pressed("toggle_transmission"):
		toggle_transmission()
	elif event.is_action_pressed("gear_up"):
		shift_gear_up()
	elif event.is_action_pressed("gear_down"):
		shift_gear_down()

func _physics_process(dt: float) -> void:
	if not _built or spec.is_empty():
		return
	_toast_cd = maxf(0.0, _toast_cd - dt)
	_collision_cd = maxf(0.0, _collision_cd - dt)
	_shift_cd = maxf(0.0, _shift_cd - dt)
	_shift_timer = maxf(0.0, _shift_timer - dt)
	_ind_timer += dt
	if _ind_timer >= 0.42:
		_ind_timer -= 0.42
		indicator_blink_on = not indicator_blink_on
		if indicator_mode != 0 and controls_enabled:
			play_sfx("indicator_tick", -14.0, 1.0)

	# Detect external collision impulses from velocity jump since last physics step end
	if _has_last_vel:
		var dvx := linear_velocity.x - _last_vel.x
		var dvz := linear_velocity.z - _last_vel.z
		var dv_horiz := sqrt(dvx * dvx + dvz * dvz)
		if dv_horiz > 1.9 and _collision_cd <= 0.0:
			_collision_cd = 1.25
			_register_collision(dv_horiz)

	# Gather inputs
	if controls_enabled:
		throttle_input = Input.get_action_strength("throttle")
		brake_input = Input.get_action_strength("brake")
		steer_input = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
		clutch_pedal = Input.get_action_strength("clutch")
		handbrake_on = Input.is_action_pressed("handbrake")
	else:
		throttle_input = 0.0
		brake_input = 0.0
		steer_input = 0.0
		clutch_pedal = 0.0
		handbrake_on = manual_handbrake_latch
	if _test_override:
		throttle_input = _ov_throttle
		brake_input = _ov_brake
		steer_input = _ov_steer
		handbrake_on = _ov_hb
		clutch_pedal = 0.0
	if manual_handbrake_latch:
		handbrake_on = true

	var fwd_speed := get_forward_speed_ms()
	var spd_kmh := absf(fwd_speed) * 3.6

	# Auto gearbox reverse logic (S brakes to stop, keep holding S to reverse; W to go forward again)
	if transmission_mode == "auto":
		if _reverse_active:
			if throttle_input > 0.15:
				_reverse_active = false
				gear = 1
			elif fwd_speed < -0.3:
				# Moving backward: S is now reverse throttle, W is brake
				pass
			if _reverse_active and brake_input > 0.2 and fwd_speed < -0.2:
				# Holding S keeps reversing; releasing S coasts/stops slowly
				pass
		else:
			if brake_input > 0.3 and spd_kmh < 1.5 and throttle_input < 0.1:
				_brake_hold_time += dt
				if _brake_hold_time > 0.38 and door_target == 0 and door_open_frac < 0.05:
					_reverse_active = true
					gear = -1
					_brake_hold_time = 0.0
					play_sfx("gear_shift", -8.0, 0.85)
					gear_changed.emit(gear)
			else:
				_brake_hold_time = 0.0
	else:
		# Manual transmission: pedal roles swap when gear == -1? Keep S = brake always & R via gear -1!
		# Standard sim: S is service brake, gear -1 drives backward on throttle (W). Auto: S reverses.
		_reverse_active = false

	# Door interlock & animation
	var prev_frac := door_open_frac
	if door_target == 1 and get_abs_speed_kmh() < 8.0:
		door_open_frac = minf(1.0, door_open_frac + dt * 0.68)
	else:
		door_open_frac = maxf(0.0, door_open_frac - dt * 0.78)
	if door_open_frac < prev_frac and prev_frac >= 1.0 and _door_sound_played_open:
		play_sfx("door_close", -4.0, 1.0)
		_door_sound_played_open = false
	elif door_open_frac > prev_frac and prev_frac <= 0.0 and not _door_sound_played_open:
		play_sfx("door_open", -4.0, 1.0)
		_door_sound_played_open = true
	var doors_blocking := door_open_frac > 0.05 or door_target == 1

	# Engine & gear management
	if not engine_running or fuel_l <= 0.001:
		if engine_running and fuel_l <= 0.001:
			engine_running = false
			notify_toast("Out of diesel! Refuel at a petrol pump (F).", Color(1.0, 0.4, 0.3))
		air_bar = maxf(0.0, air_bar - dt * 0.05)
	else:
		air_bar = minf(8.5, air_bar + dt * (0.32 if brake_input < 0.2 else 0.06))

	# Automatic shifting
	if transmission_mode == "auto" and engine_running and not _reverse_active:
		if gear < 1:
			gear = 1
		if _shift_cd <= 0.0 and door_open_frac < 0.1 and _shift_timer <= 0.0:
			if rpm > shift_rpm and gear < gear_ratios.size() and throttle_input > 0.1 and spd_kmh > 8.0:
				gear += 1
				_shift_timer = 0.28
				_shift_cd = 1.15
				play_sfx("gear_shift", -9.0, 1.05)
				gear_changed.emit(gear)
			elif rpm < idle_rpm + 150.0 and gear > 1 and spd_kmh < float(gear_ratios[gear - 2]) * 0.0 + _gear_down_speed(gear):
				gear -= 1
				_shift_timer = 0.22
				_shift_cd = 0.9
				gear_changed.emit(gear)

	# RPM calculation (clutch decouples engine from wheels)
	var coupled := (gear != 0) and clutch_pedal < 0.45 and _shift_timer <= 0.0
	var target_rpm := idle_rpm
	if coupled:
		var ratio: float = absf(float(gear_ratios[maxi(0, gear - 1)])) if gear > 0 else absf(reverse_ratio)
		var wheel_rps := absf(fwd_speed) / maxf(0.2, TAU * float(spec["wheel_radius"]))
		var raw_rpm := wheel_rps * 60.0 * ratio * final_drive
		target_rpm = maxf(idle_rpm, raw_rpm)
		# Slipping clutch at very low speed / creep keeps idle smooth
		if target_rpm < idle_rpm + 260.0 and throttle_input > 0.05:
			target_rpm = lerpf(idle_rpm, idle_rpm + 420.0, throttle_input)
		target_rpm = minf(max_rpm * 1.02, target_rpm)
	else:
		target_rpm = idle_rpm + throttle_input * (max_rpm - idle_rpm) * 0.88
	if not engine_running:
		target_rpm = 0.0
	rpm = move_toward(rpm, target_rpm, dt * (2100.0 if target_rpm > rpm else 1650.0))

	# Drive force (negative engine_force = forward toward -Z)
	var max_drive_force := float(spec["engine_force_base"]) * 2.35
	var max_spd_kmh := float(spec.get("top_speed_kmh", 85.0))
	var cond_factor := lerpf(0.48, 1.0, clampf((condition - 10.0) / 90.0, 0.0, 1.0)) if condition < 40.0 else 1.0
	var rpm_factor := _torque_curve(rpm)
	var gear_mult := 1.0
	if gear > 0:
		gear_mult = float(gear_ratios[gear - 1]) / float(gear_ratios[0])
	elif gear < 0:
		gear_mult = absf(reverse_ratio) / float(gear_ratios[0])

	var eff_throttle := throttle_input
	if transmission_mode == "auto" and _reverse_active:
		eff_throttle = maxf(throttle_input, brake_input)
		brake_input = 0.0 if fwd_speed < -0.2 else minf(brake_input, 0.35)

	var force_n := 0.0
	if engine_running and fuel_l > 0.001 and not doors_blocking:
		if coupled:
			if _reverse_active or gear < 0:
				# Reverse: cap ~13 km/h
				var rev_lim := clampf((13.5 - absf(fwd_speed) * 3.6) / 4.0, 0.0, 1.0)
				var r_force := max_drive_force * gear_mult * 0.85 * eff_throttle * rpm_factor * cond_factor * rev_lim
				if eff_throttle < 0.05 and fwd_speed > -0.3:
					r_force = 0.0
				engine_force = r_force # positive -> backward (+Z)
			else:
				var spd_ratio := clampf(fwd_speed * 3.6 / max_spd_kmh, 0.0, 1.25)
				var lim := clampf((1.0 - spd_ratio) / 0.14, 0.0, 1.0) if spd_ratio > 0.86 else 1.0
				# Smooth torque converter take-up at standstill
				force_n = -max_drive_force * gear_mult * eff_throttle * rpm_factor * cond_factor * lim
				engine_force = force_n
		else:
			engine_force = 0.0
	else:
		engine_force = 0.0
		# Auto-shift back to forward gear if reversing fails due to interlock
		if _reverse_active and doors_blocking:
			_reverse_active = false
			gear = 1

	# Service brakes (positive brake units; 350 units ~ 7.3 m/s2 on 11.8t)
	var brake_units_full := float(spec.get("brake_base", 2100.0)) / 6.5
	# Brake fade above 105 C
	var fade := 1.0
	if brake_temp_c > 105.0:
		fade = clampf(1.0 - (brake_temp_c - 105.0) / 95.0 * (1.0 - brake_fade_resist * 0.6), 0.38, 1.0)
		if not _brake_hot_warned:
			_brake_hot_warned = true
			notify_toast("BRAKE OVERHEAT! Use lower gear / engine braking!", Color(1.0, 0.45, 0.2))
	elif brake_temp_c < 85.0:
		_brake_hot_warned = false

	var air_factor := clampf(air_bar / 3.5, 0.25, 1.0)
	var apply_brake := brake_input * brake_units_full * fade * air_factor

	# In auto reverse, pressing W while moving backward brakes to stop (handled via throttle? W exits reverse -> engine drives forward + brake lightly)
	if transmission_mode == "auto" and not _reverse_active and throttle_input > 0.2 and fwd_speed < -0.8:
		apply_brake = maxf(apply_brake, throttle_input * brake_units_full * 0.7)

	# Hill hold / door interlock brake when nearly stopped
	if doors_blocking:
		apply_brake = maxf(apply_brake, brake_units_full * 0.85)
	if absf(fwd_speed) < 0.32 and (brake_input > 0.4 or handbrake_on or doors_blocking):
		apply_brake = maxf(apply_brake, brake_units_full * 0.8)

	var hb_units := float(spec.get("handbrake_force", 3800.0)) / 7.0
	var hb_now := handbrake_on or (air_bar < 1.0)
	brake = apply_brake
	if hb_now:
		brake = maxf(brake, hb_units)

	# Air pressure consumption & brake heat
	if brake_input > 0.15:
		air_bar = maxf(1.2, air_bar - brake_input * dt * 0.28)
		brake_temp_c += brake_input * maxf(2.0, absf(fwd_speed)) * dt * 2.45
		if brake_input > 0.65:
			_brake_prev_high = true
	else:
		if _brake_prev_high and spd_kmh > 4.0:
			play_sfx("air_brake", -8.0, randf_range(0.92, 1.08))
		_brake_prev_high = false
		brake_temp_c -= (2.8 + absf(fwd_speed) * 0.32) * dt
	brake_temp_c = clampf(brake_temp_c, 26.0, 185.0)
	if air_bar < 3.0 and not _air_low_warned:
		_air_low_warned = true
		notify_toast("Low air pressure — brakes weak until compressor builds up!", Color(1.0, 0.6, 0.2))
	elif air_bar > 4.5:
		_air_low_warned = false

	# Steering (positive = left). Speed-sensitive lock with smooth return.
	var max_steer_rad := deg_to_rad(get_max_steer_deg())
	var speed_f := clampf(absf(fwd_speed) / 24.0, 0.0, 1.0)
	var sens := 1.0
	var gs: Node = get_node_or_null("/root/Game")
	if gs != null:
		sens = float(gs.get("settings").get("steer_sensitivity", 1.0))
	var steer_limit := max_steer_rad * lerpf(1.0, 0.26, speed_f) * clampf(sens, 0.4, 2.0)
	_steer_angle_cur = move_toward(_steer_angle_cur, steer_input * steer_limit, dt * (max_steer_rad * (2.2 if absf(steer_input) < 0.05 else 1.45)))
	steering = _steer_angle_cur

	# Fuel burn scaled to real route distance
	if engine_running and fuel_l > 0.0:
		var fuel_rate := float(spec.get("fuel_rate", 24.0)) # L per 100 real km
		var km_this_step := (absf(fwd_speed) * dt / 1000.0) * maxf(0.05, distance_scale)
		var load_f := clampf(0.55 + 0.75 * (rpm / max_rpm) + throttle_input * 0.35, 0.4, 1.9)
		var burn := km_this_step * (fuel_rate / 100.0) * load_f
		burn += dt * (0.055 + 0.09 * (rpm / max_rpm)) # idle & auxiliary burn L/s (~0.2 L/min at idle? keep modest)
		burn *= 0.35 # scale idle accessory draw to realistic ~0.7 L/h
		fuel_l = maxf(0.0, fuel_l - burn)
		fuel_burned_l += burn
		odometer_real_km += km_this_step
		if fuel_l < fuel_capacity * 0.15 and not _low_fuel_warned:
			_low_fuel_warned = true
			low_fuel_warning.emit()
			notify_toast("Fuel below 15%! Find a petrol pump.", Color(1.0, 0.65, 0.2))

	_last_vel = linear_velocity
	_has_last_vel = true

func _gear_down_speed(g: int) -> float:
	# Speed (km/h) below which gear g should downshift to g-1
	if g <= 1 or g - 2 >= gear_ratios.size():
		return 0.0
	var r_cur := float(gear_ratios[g - 1])
	var top_ms := (max_rpm * 0.62) / 60.0 * (TAU * float(spec["wheel_radius"])) / (r_cur * final_drive)
	return top_ms * 3.6

func _torque_curve(rpm_v: float) -> float:
	if rpm_v < idle_rpm * 0.85:
		return 0.78
	var n := (rpm_v - 1100.0) / maxf(400.0, shift_rpm - 1100.0)
	if n < 0.0:
		return lerpf(0.80, 1.0, clampf((rpm_v - idle_rpm * 0.85) / maxf(200.0, 1100.0 - idle_rpm * 0.85), 0.0, 1.0))
	if n <= 1.0:
		return 1.0
	return lerpf(1.0, 0.62, clampf((rpm_v - shift_rpm) / maxf(200.0, max_rpm - shift_rpm), 0.0, 1.0))

func _register_collision(dv: float) -> void:
	var dmg := clampf((dv - 1.3) * 2.3, 0.4, 28.0)
	condition = maxf(0.0, condition - dmg)
	collided.emit(dv)
	var career: Node = get_node_or_null("/root/Career")
	if career != null:
		career.call("record_collision")
	var game: Node = get_node_or_null("/root/Game")
	if game != null:
		game.call("rumble", clampf(dv * 0.08, 0.2, 1.0), clampf(dv * 0.12, 0.3, 1.0), 0.35)

func _process(dt: float) -> void:
	if not _built or refs.is_empty():
		return
	# Wiper flag updated externally via set_wipers()
	if wipers_on:
		_wiper_phase += dt

	BusVisualBuilder.update_visuals(self, refs, dt, {
		"headlight_mode": headlight_mode,
		"braking": brake_input > 0.12 or handbrake_on or doors_open,
		"reversing": (gear < 0 or _reverse_active) and (throttle_input > 0.05 or brake_input > 0.05) and get_forward_speed_ms() < 0.4,
		"indicator_mode": indicator_mode,
		"indicator_blink_on": indicator_blink_on,
		"night": night_active,
		"cabin_light_on": cabin_light_on,
		"steer_angle_rad": steering,
		"top_speed_kmh": float(spec.get("top_speed_kmh", 85.0)),
		"max_rpm": max_rpm,
		"speed_kmh": get_abs_speed_kmh(),
		"rpm": rpm,
		"air_bar": air_bar,
		"gear": gear,
		"handbrake": handbrake_on,
		"door_frac": door_open_frac,
		"wipers": wipers_on,
		"wiper_phase": _wiper_phase,
		"allow_day_spots": allow_day_spots,
	})

	# Crew idle/driving animation
	var drv = refs.get("driver_root")
	if drv != null and is_instance_valid(drv) and drv.visible:
		drv.call("animate_human", dt, false)
	var cond = refs.get("conductor_root")
	if cond != null and is_instance_valid(cond):
		cond.call("animate_human", dt, false)

	# Engine sound crossfade across 4 loops (muted in showroom/freeze)
	if freeze or not audio_enabled:
		for p in _eng_players:
			if is_instance_valid(p):
				(p as AudioStreamPlayer).volume_db = -80.0
		if _wind_player != null and is_instance_valid(_wind_player):
			_wind_player.volume_db = -80.0
		if _murmur_player != null and is_instance_valid(_murmur_player):
			_murmur_player.volume_db = -80.0
		if _horn_player != null and is_instance_valid(_horn_player) and _horn_player.playing:
			_horn_player.stop()
		return

	# Engine sound crossfade across 4 loops
	if _eng_players.size() == 4:
		var rn := clampf((rpm - idle_rpm) / maxf(600.0, max_rpm - idle_rpm), 0.0, 1.05)
		var centers := [0.0, 0.30, 0.60, 0.95]
		var widths := [0.34, 0.36, 0.36, 0.42]
		var base_db := -8.0
		for i in range(4):
			var pl: AudioStreamPlayer = _eng_players[i]
			if not is_instance_valid(pl) or pl.stream == null:
				continue
			if not engine_running or fuel_l <= 0.001:
				pl.volume_db = -80.0
				continue
			var w := clampf(1.0 - absf(rn - float(centers[i])) / float(widths[i]), 0.0, 1.0)
			if w <= 0.01:
				pl.volume_db = -80.0
			else:
				pl.volume_db = linear_to_db(maxf(0.001, w * 0.78)) + base_db
			pl.pitch_scale = lerpf(0.84, 1.24, rn) if i != 0 else lerpf(0.86, 1.18, clampf(rn * 3.0, 0.0, 1.0))

	if _wind_player != null and is_instance_valid(_wind_player) and _wind_player.stream != null:
		var sfrac := clampf(get_abs_speed_kmh() / 95.0, 0.0, 1.2)
		_wind_player.volume_db = linear_to_db(maxf(0.0005, sfrac * sfrac * 0.35)) - 4.0
		_wind_player.pitch_scale = lerpf(0.8, 1.3, sfrac)

	# Horn loop while pressed
	var honking := controls_enabled and not get_tree().paused and Input.is_action_pressed("horn") and engine_running
	if honking and not _horn_prev:
		horn_sounded.emit()
		var career: Node = get_node_or_null("/root/Career")
		if career != null:
			career.call("record_horn_press")
	if _horn_player != null and is_instance_valid(_horn_player) and _horn_player.stream != null:
		if honking and not _horn_player.playing:
			_horn_player.play()
		elif not honking and _horn_player.playing:
			_horn_player.stop()
	_horn_prev = honking

	# Interior passenger murmur audible faintly outside/inside cabin when loaded
	if _murmur_player != null and is_instance_valid(_murmur_player) and _murmur_player.stream != null:
		var occ := 0
		for a in seat_anchors:
			if a.get_meta("occupied", false):
				occ += 1
		_murmur_player.volume_db = lerpf(-38.0, -22.0, clampf(float(occ) / maxf(1.0, float(seat_anchors.size())), 0.0, 1.0))

func set_wipers(on: bool) -> void:
	wipers_on = on
