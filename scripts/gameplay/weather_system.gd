extends Node3D

## Dynamic 24-hour Indian sky, sun angle & color, fog, monsoon rain (CPUParticles3D),
## lightning & procedural thunder, wet asphalt & puddles, grip & traffic speed factors.

signal weather_changed(kind: String)
signal time_changed(hours: float)

const TextureFactory = preload("res://scripts/utils/texture_factory.gd")

const WEATHER_ORDER := ["clear", "rain", "fog", "thunderstorm"]

var weather_kind: String = "clear"
var time_of_day: float = 9.5 # hours 0..24
var day_length_seconds: float = 0.0 # 0 = manual time only; >0 = automatic day/night progression

var world_env: WorldEnvironment = null
var env: Environment = null
var sky_mat: ProceduralSkyMaterial = null
var sun: DirectionalLight3D = null

var target_node: Node3D = null
var rain_particles: CPUParticles3D = null
var _rain_mat: StandardMaterial3D = null
var _rain_loop_player: AudioStreamPlayer = null
var puddles: Array = [] # MeshInstance3D nodes toggled with wetness

var _wetness: float = 0.0
var _wet_target: float = 0.0
var _rain_amount_target: float = 0.0
var _fog_density_cur: float = 0.0012
var _fog_target: float = 0.0012
var _thunder_timer: float = 12.0
var _flash_timer: float = 0.0
var _flash_echo: float = 0.0
var _sound_delay: float = -1.0
var _thunder_base_energy: float = 1.2
var _rng := RandomNumberGenerator.new()
var _shadows_on: bool = true

func _ready() -> void:
	_rng.seed = 424242
	_setup_environment()
	_setup_sun()
	_setup_rain()
	_setup_audio()
	_apply_weather_targets(true)
	_apply_lighting(0.016, true)

func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.52, 0.88)
	sky_mat.sky_horizon_color = Color(0.74, 0.83, 0.92)
	sky_mat.ground_bottom_color = Color(0.28, 0.26, 0.20)
	sky_mat.ground_horizon_color = Color(0.70, 0.76, 0.80)
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.82)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.82, 0.88)
	env.fog_light_energy = 1.0
	env.fog_density = _fog_density_cur
	env.fog_aerial_perspective = 0.25
	env.fog_sky_affect = 0.35
	env.glow_enabled = false # keep Intel HD Graphics fast
	env.adjustment_enabled = false
	world_env.environment = env
	add_child(world_env)

func _setup_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	add_child(sun)
	_apply_gfx_settings()

func _apply_gfx_settings() -> void:
	var g: Node = get_node_or_null("/root/Game")
	if g != null:
		var st: Dictionary = g.get("settings")
		_shadows_on = bool(st.get("shadows", true))
		sun.shadow_enabled = _shadows_on
		sun.directional_shadow_max_distance = float(st.get("shadow_dist", 90.0)) if st.has("shadow_dist") else 90.0

func _setup_rain() -> void:
	rain_particles = CPUParticles3D.new()
	rain_particles.name = "RainParticles"
	rain_particles.local_coords = false
	rain_particles.emitting = false
	rain_particles.amount = 1600
	rain_particles.lifetime = 1.35
	rain_particles.preprocess = 0.5
	rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_particles.emission_box_extents = Vector3(24.0, 1.5, 24.0)
	rain_particles.direction = Vector3(-0.18, -1.0, 0.06)
	rain_particles.spread = 4.0
	rain_particles.initial_velocity_min = 18.0
	rain_particles.initial_velocity_max = 23.0
	rain_particles.gravity = Vector3(-2.5, -16.0, 0.8)
	rain_particles.damping_min = 0.0
	rain_particles.damping_max = 0.0

	var qm := BoxMesh.new()
	qm.size = Vector3(0.022, 0.48, 0.022)
	_rain_mat = StandardMaterial3D.new()
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.albedo_color = Color(0.80, 0.87, 0.96, 0.52)
	_rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = _rain_mat
	rain_particles.mesh = qm

	rain_particles.position = Vector3(0, 15.0, 0)
	add_child(rain_particles)

func _setup_audio() -> void:
	var s: Node = get_node_or_null("/root/Sound")
	if s != null:
		_rain_loop_player = s.call("create_player", self, "rain_loop", true, "Ambience", -60.0)
		if _rain_loop_player != null and _rain_loop_player.stream != null:
			_rain_loop_player.play()

func set_weather(kind: String) -> void:
	if not WEATHER_ORDER.has(kind):
		kind = "clear"
	weather_kind = kind
	_thunder_timer = _rng.randf_range(4.0, 11.0)
	_apply_weather_targets(false)
	weather_changed.emit(weather_kind)

func cycle_weather() -> String:
	var idx := WEATHER_ORDER.find(weather_kind)
	set_weather(WEATHER_ORDER[(idx + 1) % WEATHER_ORDER.size()])
	return weather_kind

func get_weather_display_name() -> String:
	match weather_kind:
		"rain":
			return "Monsoon Rain"
		"fog":
			return "Winter Fog"
		"thunderstorm":
			return "Thunderstorm"
	return "Clear Sky"

func has_rain() -> bool:
	return weather_kind in ["rain", "thunderstorm"]

func is_night() -> bool:
	return time_of_day < 6.0 or time_of_day >= 18.8

func get_grip_multiplier() -> float:
	match weather_kind:
		"rain":
			return 0.80
		"fog":
			return 0.93
		"thunderstorm":
			return 0.69
	return 1.0

func get_speed_factor_for_traffic() -> float:
	match weather_kind:
		"rain":
			return 0.84
		"fog":
			return 0.72
		"thunderstorm":
			return 0.70
	return 1.0

func set_time_of_day(h: float) -> void:
	time_of_day = fposmod(h, 24.0)
	time_changed.emit(time_of_day)

func cycle_time_of_day() -> void:
	# Nice presets for Indian driving: morning, noon, golden hour, night, dawn
	var presets := [7.2, 12.4, 17.6, 21.6, 5.6, 9.5]
	var best_i := 0
	var best_d := 999.0
	for i in range(presets.size()):
		var d := absf(wrapf(time_of_day - float(presets[i]), -12.0, 12.0))
		if d < best_d:
			best_d = d
			best_i = i
	set_time_of_day(float(presets[(best_i + 1) % presets.size()]))

func get_clock_string() -> String:
	var total_min := int(roundf(time_of_day * 60.0)) % 1440
	var hh := int(total_min / 60)
	var mm := total_min % 60
	var ampm := "AM" if hh < 12 else "PM"
	var h12 := hh % 12
	if h12 == 0:
		h12 = 12
	return "%02d:%02d %s" % [h12, mm, ampm]

func get_wetness() -> float:
	return _wetness

func _apply_weather_targets(instant: bool) -> void:
	match weather_kind:
		"rain":
			_wet_target = 0.82
			_rain_amount_target = 0.72
			_fog_target = 0.0034
		"thunderstorm":
			_wet_target = 1.0
			_rain_amount_target = 1.0
			_fog_target = 0.0048
		"fog":
			_wet_target = 0.28
			_rain_amount_target = 0.0
			_fog_target = 0.0125
		_:
			_wet_target = 0.0
			_rain_amount_target = 0.0
			_fog_target = 0.0011
	if instant:
		_wetness = _wet_target
		_fog_density_cur = _fog_target
		TextureFactory.set_road_wetness(_wetness)
		_update_puddle_vis()

func _process(dt: float) -> void:
	if sun == null or env == null:
		return
	if day_length_seconds > 0.0 and not get_tree().paused:
		time_of_day = fposmod(time_of_day + dt * (24.0 / day_length_seconds), 24.0)

	# Rain particles follow player horizontally (local_coords=false keeps world rain steady)
	if target_node != null and is_instance_valid(target_node):
		var tp := target_node.global_position
		global_position = Vector3(tp.x, tp.y, tp.z)

	_wetness = move_toward(_wetness, _wet_target, dt * 0.08)
	TextureFactory.set_road_wetness(_wetness)
	_update_puddle_vis()

	_fog_density_cur = lerpf(_fog_density_cur, _fog_target, clampf(dt * 0.8, 0.0, 1.0))

	# Rain emission intensity
	if rain_particles != null:
		var g: Node = get_node_or_null("/root/Game")
		var qmult := 1.0
		if g != null:
			var preset := String(g.get("settings").get("graphics_preset", "Medium"))
			qmult = 0.45 if preset == "Low" else (0.75 if preset == "Medium" else 1.0)
		rain_particles.emitting = _rain_amount_target > 0.02
		var want_amt := int(roundf(1800.0 * qmult * lerpf(0.55, 1.0, _rain_amount_target)))
		want_amt = maxi(300, want_amt)
		if rain_particles.amount != want_amt and _rain_amount_target > 0.02:
			rain_particles.amount = want_amt

	if _rain_loop_player != null and is_instance_valid(_rain_loop_player):
		_rain_loop_player.volume_db = lerpf(-70.0, -5.5, _rain_amount_target)
		if _rain_amount_target < 0.02 and _rain_loop_player.playing:
			_rain_loop_player.stop()
		elif _rain_amount_target >= 0.02 and not _rain_loop_player.playing and _rain_loop_player.stream != null:
			_rain_loop_player.play()

	# Thunder & lightning during thunderstorms (occasional distant rumble during heavy rain too)
	if weather_kind == "thunderstorm":
		_thunder_timer -= dt
		if _thunder_timer <= 0.0:
			_thunder_timer = _rng.randf_range(9.0, 23.0)
			_trigger_lightning()
	elif weather_kind == "rain":
		_thunder_timer -= dt
		if _thunder_timer <= 0.0:
			_thunder_timer = _rng.randf_range(28.0, 55.0)
			_sound_delay = 0.4

	if _sound_delay >= 0.0:
		_sound_delay -= dt
		if _sound_delay < 0.0:
			var s: Node = get_node_or_null("/root/Sound")
			if s != null:
				s.call("play_sfx", "thunder", -2.5, _rng.randf_range(0.86, 1.08))

	_apply_lighting(dt, false)

func _trigger_lightning() -> void:
	_flash_timer = 0.16
	_flash_echo = 0.34
	_sound_delay = _rng.randf_range(0.5, 1.6)

func _update_puddle_vis() -> void:
	var show_p := _wetness > 0.16
	for p in puddles:
		if is_instance_valid(p):
			(p as Node3D).visible = show_p

func _apply_lighting(dt: float, snap: bool) -> void:
	# Sun elevation: peak at 12.5h, below horizon between 18.8 and 5.8
	var day_t := (time_of_day - 6.0) / 12.8 # 0 at 6:00, 1 at 18:48
	var elev_deg := sin(clampf(day_t, 0.0, 1.0) * PI) * 64.0 - 10.0
	if time_of_day > 18.8 or time_of_day < 6.0:
		# Night: place "moon" light high & cool
		elev_deg = 32.0
	day_t = clampf(day_t, 0.0, 1.0)
	var azim_deg := lerpf(75.0, 285.0, day_t)
	sun.rotation_degrees = Vector3(-maxf(8.0, elev_deg), azim_deg - 180.0, 0.0)

	# Daylight factor 0 (deep night) .. 1 (midday)
	var dl := clampf((elev_deg + 6.0) / 28.0, 0.0, 1.0) if not (time_of_day > 18.8 or time_of_day < 6.0) else 0.0
	var golden := clampf(1.0 - absf(elev_deg - 12.0) / 18.0, 0.0, 1.0) * dl
	var overcast := 1.0 - (0.42 if weather_kind == "clear" or weather_kind == "fog" else 0.68)

	var day_top := Color(0.20, 0.49, 0.86)
	var day_hor := Color(0.72, 0.82, 0.92)
	var dusk_top := Color(0.28, 0.28, 0.56)
	var dusk_hor := Color(0.98, 0.58, 0.28)
	var night_top := Color(0.025, 0.04, 0.09)
	var night_hor := Color(0.07, 0.09, 0.15)

	var sky_top := night_top.lerp(day_top, dl).lerp(dusk_top, golden * 0.55)
	var sky_hor := night_hor.lerp(day_hor, dl).lerp(dusk_hor, golden * 0.65)
	var sun_col := Color(0.45, 0.58, 0.90).lerp(Color(1.0, 0.95, 0.86), dl).lerp(Color(1.0, 0.64, 0.30), golden * 0.8)

	if weather_kind == "fog":
		sky_top = sky_top.lerp(Color(0.70, 0.73, 0.78), 0.6)
		sky_hor = sky_hor.lerp(Color(0.78, 0.80, 0.83), 0.6)
	elif weather_kind in ["rain", "thunderstorm"]:
		sky_top = sky_top.lerp(Color(0.28, 0.33, 0.40), 0.65)
		sky_hor = sky_hor.lerp(Color(0.46, 0.50, 0.56), 0.55)

	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_hor
	sky_mat.ground_horizon_color = sky_hor.lerp(Color(0.25, 0.25, 0.25), 0.35)
	sky_mat.sky_energy_multiplier = lerpf(0.45, 1.0, dl)

	sun.light_color = sun_col
	var base_e := lerpf(0.22, 1.32, dl) * overcast
	if weather_kind == "fog":
		base_e *= 0.72
	var e_target := base_e
	if _flash_timer > 0.0:
		_flash_timer -= dt
		e_target += 4.5
	elif _flash_echo > 0.0 and _flash_echo < 0.22:
		e_target += 2.8
	if _flash_echo > 0.0:
		_flash_echo -= dt

	sun.light_energy = e_target if snap else lerpf(sun.light_energy, e_target, clampf(dt * 18.0, 0.0, 1.0)) if _flash_timer <= 0.0 else e_target
	sun.shadow_enabled = _shadows_on and dl > 0.15

	env.ambient_light_color = Color(0.35, 0.44, 0.62).lerp(Color(0.72, 0.76, 0.82), dl)
	env.ambient_light_energy = lerpf(0.42, 0.68, dl) + (0.9 if _flash_timer > 0.0 else 0.0)

	# Fog colour matches horizon & weather
	var fog_c := sky_hor.lerp(Color(0.80, 0.83, 0.86), 0.35 if weather_kind == "fog" else 0.1)
	if weather_kind in ["rain", "thunderstorm"]:
		fog_c = fog_c.darkened(0.12)
	env.fog_light_color = fog_c
	env.fog_density = _fog_density_cur
	env.fog_sky_affect = 0.75 if weather_kind == "fog" else 0.3
