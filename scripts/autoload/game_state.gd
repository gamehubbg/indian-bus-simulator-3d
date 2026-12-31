extends Node

## Global autoload "Game": settings, input map (keyboard + controller + wheel),
## graphics presets, Indian number formatting, session handoff and scene navigation.

signal settings_changed
signal graphics_changed
signal toast_requested(message: String, color: Color)

const RouteCatalog = preload("res://scripts/data/route_catalog.gd")
const ModeCatalog = preload("res://scripts/data/mode_catalog.gd")
const BusCatalog = preload("res://scripts/data/bus_catalog.gd")

const GRAPHICS_PRESETS := {
	"Low": {"traffic_density": 0.55, "vegetation": 0.45, "shadows": false, "draw_distance": 0.65, "msaa": 0, "scale": 0.85, "shadow_dist": 40.0},
	"Medium": {"traffic_density": 1.0, "vegetation": 0.8, "shadows": true, "draw_distance": 1.0, "msaa": 0, "scale": 1.0, "shadow_dist": 90.0},
	"High": {"traffic_density": 1.3, "vegetation": 1.15, "shadows": true, "draw_distance": 1.3, "msaa": 0, "scale": 1.0, "shadow_dist": 170.0},
	"Ultra": {"traffic_density": 1.65, "vegetation": 1.5, "shadows": true, "draw_distance": 1.6, "msaa": 1, "scale": 1.0, "shadow_dist": 260.0},
}

const ACTION_DEFAULTS := {
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"horn": [KEY_H],
	"camera_next": [KEY_C, KEY_TAB],
	"gear_up": [KEY_E],
	"gear_down": [KEY_Q],
	"clutch": [KEY_SHIFT],
	"ind_left": [KEY_Z],
	"ind_right": [KEY_X],
	"hazard": [KEY_G],
	"headlights": [KEY_L],
	"doors": [KEY_O],
	"engine_switch": [KEY_I],
	"ticket": [KEY_B],
	"interact": [KEY_F],
	"announce": [KEY_N],
	"recover": [KEY_R],
	"pause": [KEY_ESCAPE, KEY_P],
	"toggle_transmission": [KEY_T],
	"map": [KEY_M],
	"weather_cycle": [KEY_F5],
	"time_cycle": [KEY_F6],
}

const REBINDABLE := [
	["throttle", "Accelerate"], ["brake", "Brake"], ["steer_left", "Steer Left"], ["steer_right", "Steer Right"],
	["handbrake", "Parking Brake"], ["horn", "Horn"], ["doors", "Doors"], ["headlights", "Headlights"],
	["ind_left", "Left Indicator"], ["ind_right", "Right Indicator"], ["ticket", "Punch Ticket"], ["camera_next", "Change Camera"],
]

var settings: Dictionary = {}
var settings_path: String = "user://settings.cfg"
var session_config: Dictionary = {}
var menu_initial_tab: String = ""
var software_cursor_hint_shown: bool = false

func _enter_tree() -> void:
	setup_input_map()

func _ready() -> void:
	_init_default_settings()
	_auto_detect_preset()
	load_settings()
	apply_graphics_settings()

func _init_default_settings() -> void:
	settings = {
		"graphics_preset": "Medium",
		"traffic_density": 1.0,
		"vegetation": 0.8,
		"shadows": true,
		"draw_distance": 1.0,
		"master_volume": 0.85,
		"engine_volume": 0.85,
		"sfx_volume": 0.9,
		"music_volume": 0.45,
		"transmission": "auto",
		"steer_sensitivity": 1.0,
		"camera_sensitivity": 1.0,
		"units_kmh": true,
		"hindi_signs": true,
		"auto_conductor": false,
		"mouse_steer": false,
		"keybinds": {},
	}

func _auto_detect_preset() -> void:
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	if gpu.contains("intel") and (gpu.contains("hd graphics") or gpu.contains("uhd")):
		settings["graphics_preset"] = "Low"
		_apply_preset_fields("Low")

func apply_preset(name: String) -> void:
	if not GRAPHICS_PRESETS.has(name):
		return
	settings["graphics_preset"] = name
	_apply_preset_fields(name)
	apply_graphics_settings()
	save_settings()
	settings_changed.emit()
	graphics_changed.emit()

func _apply_preset_fields(name: String) -> void:
	var p: Dictionary = GRAPHICS_PRESETS[name]
	settings["traffic_density"] = p["traffic_density"]
	settings["vegetation"] = p["vegetation"]
	settings["shadows"] = p["shadows"]
	settings["draw_distance"] = p["draw_distance"]

func current_preset() -> Dictionary:
	return GRAPHICS_PRESETS.get(String(settings.get("graphics_preset", "Medium")), GRAPHICS_PRESETS["Medium"])

func apply_graphics_settings() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var p := current_preset()
	vp.scaling_3d_scale = float(settings.get("scale_override", p["scale"]))
	if settings["graphics_preset"] == "Ultra":
		vp.msaa_3d = Viewport.MSAA_2X
	else:
		vp.msaa_3d = Viewport.MSAA_DISABLED
	var atlas := 1024 if String(settings["graphics_preset"]) == "Low" else 2048
	if String(settings["graphics_preset"]) == "Ultra":
		atlas = 4096
	RenderingServer.directional_shadow_atlas_set_size(atlas, true)

func setup_input_map() -> void:
	for action in ACTION_DEFAULTS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		InputMap.action_erase_events(action)
		for kc in ACTION_DEFAULTS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = kc
			InputMap.action_add_event(action, ev)
	_add_joypad_bindings()
	_add_mouse_bindings()

func _add_key(action: String, kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = kc
	InputMap.action_add_event(action, ev)

func _add_joy_button(action: String, btn: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	InputMap.action_add_event(action, ev)

func _add_joy_axis(action: String, axis: JoyAxis, val: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = val
	InputMap.action_add_event(action, ev)

func _add_joypad_bindings() -> void:
	_add_joy_axis("throttle", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_joy_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_joy_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_add_joy_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	# Steering wheels usually report steering on axis 0 as well (JOY_AXIS_LEFT_X) -> automatically supported!
	_add_joy_button("steer_left", JOY_BUTTON_DPAD_LEFT)
	_add_joy_button("steer_right", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button("gear_up", JOY_BUTTON_DPAD_UP)
	_add_joy_button("gear_down", JOY_BUTTON_DPAD_DOWN)
	_add_joy_button("handbrake", JOY_BUTTON_A)
	_add_joy_button("doors", JOY_BUTTON_B)
	_add_joy_button("headlights", JOY_BUTTON_X)
	_add_joy_button("horn", JOY_BUTTON_Y)
	_add_joy_button("ind_left", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_button("ind_right", JOY_BUTTON_RIGHT_SHOULDER)
	_add_joy_button("camera_next", JOY_BUTTON_BACK)
	_add_joy_button("pause", JOY_BUTTON_START)
	_add_joy_button("ticket", JOY_BUTTON_RIGHT_STICK)
	_add_joy_button("clutch", JOY_BUTTON_LEFT_STICK)

func _add_mouse_bindings() -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event("horn", mb)

func apply_saved_keybinds() -> void:
	# Reset keys to defaults first (preserve joypad)
	for action in ACTION_DEFAULTS.keys():
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				InputMap.action_erase_event(action, ev)
		for kc in ACTION_DEFAULTS[action]:
			_add_key(action, kc)
	var kb: Dictionary = settings.get("keybinds", {})
	for action in kb.keys():
		if InputMap.has_action(action):
			for ev in InputMap.action_get_events(action):
				if ev is InputEventKey:
					InputMap.action_erase_event(action, ev)
			_add_key(action, int(kb[action]))
			if action == "throttle" or action == "brake" or action == "steer_left" or action == "steer_right":
				# Keep arrows available alongside primary rebinding only if not conflicting
				pass

func rebind_action(action: String, keycode: int) -> void:
	var kb: Dictionary = settings["keybinds"]
	kb[action] = keycode
	apply_saved_keybinds()
	save_settings()
	settings_changed.emit()

func reset_keybinds() -> void:
	settings["keybinds"] = {}
	apply_saved_keybinds()
	save_settings()
	settings_changed.emit()

func key_name_for_action(action: String) -> String:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return OS.get_keycode_string(ev.physical_keycode)
	return "?"

func rumble(weak: float = 0.3, strong: float = 0.6, duration: float = 0.2) -> void:
	for pad_id in Input.get_connected_joypads():
		Input.start_joy_vibration(pad_id, weak, strong, duration)

func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	cf.save(settings_path)

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(settings_path) != OK:
		return
	for k in settings.keys():
		if cf.has_section_key("settings", k):
			settings[k] = cf.get_value("settings", k)
	apply_saved_keybinds()

## Indian comma grouping: 12345678 -> "1,23,45,678"
static func indian_group(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	if s.length() <= 3:
		return ("-" if neg else "") + s
	var last3 := s.substr(s.length() - 3, 3)
	var rest := s.substr(0, s.length() - 3)
	var parts: Array = []
	while rest.length() > 2:
		parts.push_front(rest.substr(rest.length() - 2, 2))
		rest = rest.substr(0, rest.length() - 2)
	if rest.length() > 0:
		parts.push_front(rest)
	return ("-" if neg else "") + ",".join(PackedStringArray(parts)) + "," + last3

static func format_inr(amount: float, with_symbol: bool = true) -> String:
	var sym := "₹" if with_symbol else ""
	var r := int(round(amount))
	return sym + indian_group(r)

static func format_inr_compact(amount: float) -> String:
	var a := absf(amount)
	var sign_s := "-" if amount < 0 else ""
	if a >= 10000000.0:
		return "%s₹%.2f Cr" % [sign_s, a / 10000000.0]
	if a >= 100000.0:
		return "%s₹%.2f L" % [sign_s, a / 100000.0]
	return format_inr(amount)

func toast(msg: String, color: Color = Color(1.0, 0.86, 0.4)) -> void:
	toast_requested.emit(msg, color)

func start_session(cfg: Dictionary) -> void:
	var merged := cfg.duplicate(true)
	var mode_id := String(merged.get("mode_id", "free_drive"))
	if not ModeCatalog.has_mode(mode_id):
		mode_id = "free_drive"
	merged["mode_id"] = mode_id
	var mode: Dictionary = ModeCatalog.get_by_id(mode_id)
	var route_id := String(merged.get("route_id", mode["default_route"]))
	if not RouteCatalog.get_by_id(route_id).has("id"):
		route_id = String(mode["default_route"])
	merged["route_id"] = route_id

	var bus_id := String(merged.get("bus_id", mode["default_bus"]))
	if not BusCatalog.has_id(bus_id):
		bus_id = "tata_starbus"
	# In career mode use career-selected owned bus unless explicitly specified
	if mode_id == "career" and not merged.has("bus_id") and Career.has_method("get_selected_bus_id"):
		bus_id = Career.get_selected_bus_id()
	merged["bus_id"] = bus_id

	if not merged.has("livery"):
		merged["livery"] = Career.get_bus_livery(bus_id) if (mode_id == "career" and Career.has_method("get_bus_livery")) else 0
	if not merged.has("weather"):
		merged["weather"] = "clear"
	if not merged.has("time_of_day"):
		merged["time_of_day"] = 9.5
	if not merged.has("transmission"):
		merged["transmission"] = String(settings.get("transmission", "auto"))
	if not merged.has("career_contract"):
		merged["career_contract"] = {}
	if not merged.has("return_to_tab"):
		merged["return_to_tab"] = "career" if mode_id == "career" else "play"
	session_config = merged
	menu_initial_tab = ""
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/gameplay/gameplay.tscn")

func goto_main_menu(tab: String = "") -> void:
	menu_initial_tab = tab
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu/main_menu.tscn")

func quit_game() -> void:
	save_settings()
	if Career.has_method("save_game"):
		Career.save_game()
	get_tree().quit()
