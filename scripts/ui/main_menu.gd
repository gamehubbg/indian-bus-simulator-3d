extends Node

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const BusCatalog = preload("res://scripts/data/bus_catalog.gd")
const RouteCatalog = preload("res://scripts/data/route_catalog.gd")
const ModeCatalog = preload("res://scripts/data/mode_catalog.gd")
const GameScript = preload("res://scripts/autoload/game_state.gd")
const ShowcaseScript = preload("res://scripts/ui/bus_showcase_3d.gd")

var _showcase: Node3D = null
var _camera: Camera3D = null
var _canvas: CanvasLayer = null
var _root: Control = null
var _content_vbox: VBoxContainer = null
var _scroll: ScrollContainer = null
var _top_money_label: Label = null
var _top_level_label: Label = null
var _top_company_label: Label = null
var _flash_label: Label = null
var _flash_timer: float = 0.0
var _sidebar_buttons: Dictionary = {}
var _current_tab: String = "play"
var _listening_action: String = ""

# Play / selection state
var _selected_mode: String = "career"
var _selected_route_id: String = "bhopal_indore"
var _selected_bus_id: String = "tata_starbus"
var _selected_livery: int = 0
var _selected_weather: String = "clear"
var _selected_tod: float = 12.0
var _selected_map_id: String = "mp_heartland"
var _spawn_progress: float = 0.0

# Garage state
var _garage_bus_id: String = ""
var _sell_armed: bool = false
var _sell_arm_timer: float = 0.0
var _reset_armed: bool = false
var _reset_arm_timer: float = 0.0

# Mouse drag rotate
var _dragging_bus: bool = false
var _exit_dialog: ConfirmationDialog = null

func inr(v: float) -> String:
	return GameScript.format_inr(v)

func _ready() -> void:
	_build_world()
	_build_ui()
	_connect_signals()
	_init_default_selection()
	var initial_tab = String(Game.menu_initial_tab)
	if initial_tab == "":
		initial_tab = "play"
	_open_tab(initial_tab)
	var snd = get_node_or_null("/root/Sound")
	if snd != null and snd.has_method("start_music"):
		snd.call("start_music")
	_refresh_top_bar()

func _exit_tree() -> void:
	if is_instance_valid(Career):
		Career.save_game()

func _init_default_selection() -> void:
	_selected_mode = "career"
	_selected_bus_id = Career.get_selected_bus_id()
	if _selected_bus_id == "":
		_selected_bus_id = "tata_starbus"
	_selected_livery = Career.get_bus_livery(_selected_bus_id)
	_selected_route_id = "bhopal_indore"
	_selected_weather = "clear"
	_selected_tod = 9.5
	_selected_map_id = "mp_heartland"
	_garage_bus_id = Career.get_selected_bus_id()
	if _showcase != null:
		_showcase.show_bus(_selected_bus_id, _selected_livery)

var _sun_light: DirectionalLight3D = null

func _build_world() -> void:
	var env_node = WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	var e = Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.25, 0.50)
	sky_mat.sky_horizon_color = Color(0.66, 0.54, 0.44)
	sky_mat.ground_bottom_color = Color(0.10, 0.10, 0.12)
	sky_mat.ground_horizon_color = Color(0.35, 0.30, 0.28)
	sky_mat.sun_angle_max = 8.0
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.ambient_light_color = Color(1.0, 0.92, 0.82)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = false
	env_node.environment = e
	add_child(env_node)

	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "SunLight"
	_sun_light.rotation_degrees = Vector3(-46.0, -38.0, 0.0)
	_sun_light.light_color = Color(1.0, 0.90, 0.75)
	_sun_light.light_energy = 1.35
	_sun_light.shadow_enabled = bool(Game.settings.get("shadows", true))
	_sun_light.shadow_bias = 0.03
	_sun_light.directional_shadow_max_distance = 110.0
	add_child(_sun_light)

	_showcase = ShowcaseScript.new()
	_showcase.name = "Showcase"
	add_child(_showcase)

	_camera = Camera3D.new()
	_camera.name = "MenuCamera"
	_camera.position = Vector3(11.8, 3.6, 12.2)
	_camera.current = true
	_camera.fov = 48.0
	_camera.near = 0.1
	_camera.far = 320.0
	add_child(_camera)
	# Look slightly left of bus center so the bus projects onto the right half of screen (x ~ 1060 on 1280px)
	_camera.look_at(Vector3(-3.2, 1.45, 4.6), Vector3.UP)

func _build_ui() -> void:
	_canvas = CanvasLayer.new()
	_canvas.name = "UILayer"
	add_child(_canvas)

	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme.make_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_root)

	var scrim = TextureRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	var grad = Gradient.new()
	grad.set_color(0, Color(0.02, 0.03, 0.06, 0.90))
	grad.add_point(0.45, Color(0.02, 0.03, 0.06, 0.62))
	grad.add_point(0.72, Color(0.02, 0.03, 0.06, 0.10))
	grad.set_color(grad.get_point_count() - 1, Color(0.02, 0.03, 0.06, 0.0))
	var gtex = GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0.0, 0.0)
	gtex.fill_to = Vector2(1.0, 0.0)
	scrim.texture = gtex
	_root.add_child(scrim)

	_build_top_bar()
	_build_sidebar()
	_build_content_host()
	_build_flash()
	_build_tip_label()

func _build_top_bar() -> void:
	var bar = UITheme.panel(Color(0.04, 0.06, 0.10, 0.78), Color(1.0, 0.60, 0.20, 0.28), 0, 10)
	bar.anchor_left = 0.0
	bar.anchor_top = 0.0
	bar.anchor_right = 1.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 0
	bar.offset_top = 0
	bar.offset_right = 0
	bar.offset_bottom = 68
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(bar)

	var h = HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 14)
	bar.add_child(h)

	var tri = VBoxContainer.new()
	tri.custom_minimum_size = Vector2(8, 0)
	tri.add_theme_constant_override("separation", 0)
	h.add_child(tri)
	for col in [Color(1.0, 0.6, 0.2), Color(0.95, 0.95, 0.95), Color(0.1, 0.55, 0.24)]:
		var cr = ColorRect.new()
		cr.color = col
		cr.custom_minimum_size = Vector2(8, 14)
		tri.add_child(cr)

	var title_box = VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	h.add_child(title_box)
	title_box.add_child(UITheme.label("Indian Bus Simulator", 28, UITheme.SAFFRON))
	title_box.add_child(UITheme.label("भारत बस सिम्युलेटर  •  Drive the Incredible India", 13, UITheme.MUTED))

	var pills = HBoxContainer.new()
	pills.add_theme_constant_override("separation", 10)
	pills.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(pills)

	_top_company_label = UITheme.label("Bharat Yatra Travels", 14, Color(0.92, 0.95, 0.98), HORIZONTAL_ALIGNMENT_RIGHT)
	_top_company_label.custom_minimum_size = Vector2(180, 0)
	pills.add_child(_make_pill("COMPANY", _top_company_label))

	_top_money_label = UITheme.label("₹0", 16, UITheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	pills.add_child(_make_pill("BANK BALANCE", _top_money_label))

	_top_level_label = UITheme.label("Lv 1 • Novice Driver", 15, UITheme.GREEN_BRIGHT, HORIZONTAL_ALIGNMENT_RIGHT)
	pills.add_child(_make_pill("DRIVER", _top_level_label))

func _make_pill(title: String, value_label: Label) -> PanelContainer:
	var p = UITheme.panel(Color(0.10, 0.14, 0.22, 0.85), Color(0.35, 0.42, 0.55, 0.5), 8, 8)
	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	p.add_child(vb)
	vb.add_child(UITheme.label(title, 10, UITheme.MUTED))
	value_label.add_theme_font_size_override("font_size", 15)
	vb.add_child(value_label)
	return p

func _build_sidebar() -> void:
	var side = UITheme.panel(Color(0.06, 0.08, 0.13, 0.84), Color(1.0, 0.6, 0.2, 0.22), 10, 10)
	side.anchor_left = 0.0
	side.anchor_top = 0.0
	side.anchor_right = 0.0
	side.anchor_bottom = 1.0
	side.offset_left = 14
	side.offset_top = 80
	side.offset_right = 222
	side.offset_bottom = -14
	side.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(side)

	var vb = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(vb)

	vb.add_child(UITheme.label("MAIN MENU", 12, UITheme.MUTED))
	vb.add_child(UITheme.sep())

	var tabs = [
		["play", "▶  Play"],
		["career", "★  Career"],
		["free_drive", "🛣  Free Drive"],
		["buses", "🚌  Bus Selection"],
		["garage", "🔧  Garage"],
		["settings", "⚙  Settings"],
	]
	for item in tabs:
		var tab_id = String(item[0])
		var tab_label = String(item[1])
		var btn_node = UITheme.btn(tab_label, Callable(self, "_open_tab").bind(tab_id), "ghost", Vector2(0, 42), 16)
		btn_node.alignment = HORIZONTAL_ALIGNMENT_LEFT
		vb.add_child(btn_node)
		_sidebar_buttons[tab_id] = btn_node

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)
	vb.add_child(UITheme.sep())
	var exit_btn = UITheme.btn("⏻  Exit", Callable(self, "_on_exit_pressed"), "danger", Vector2(0, 42), 16)
	exit_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	vb.add_child(exit_btn)
	_sidebar_buttons["exit"] = exit_btn

func _build_content_host() -> void:
	var host = UITheme.panel(Color(0.05, 0.07, 0.12, 0.72), Color(1.0, 0.6, 0.2, 0.18), 12, 12)
	host.anchor_left = 0.0
	host.anchor_top = 0.0
	host.anchor_right = 0.0
	host.anchor_bottom = 1.0
	host.offset_left = 234
	host.offset_top = 80
	host.offset_right = 896
	host.offset_bottom = -14
	host.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(host)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	host.add_child(_scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content_vbox)

func _build_flash() -> void:
	_flash_label = UITheme.label("", 15, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, true)
	_flash_label.anchor_left = 0.5
	_flash_label.anchor_top = 0.0
	_flash_label.anchor_right = 0.5
	_flash_label.anchor_bottom = 0.0
	_flash_label.offset_left = -260
	_flash_label.offset_top = 76
	_flash_label.offset_right = 260
	_flash_label.offset_bottom = 116
	_flash_label.visible = false
	_flash_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash_label)

func _build_tip_label() -> void:
	var tip = UITheme.label("Drag mouse on the bus to rotate  •  Live 3D Preview", 12, Color(0.85, 0.88, 0.92, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
	tip.anchor_left = 1.0
	tip.anchor_top = 1.0
	tip.anchor_right = 1.0
	tip.anchor_bottom = 1.0
	tip.offset_left = -420
	tip.offset_top = -30
	tip.offset_right = -16
	tip.offset_bottom = -8
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(tip)

func _connect_signals() -> void:
	if not Career.career_changed.is_connected(_on_career_changed):
		Career.career_changed.connect(_on_career_changed)
	if not Career.achievement_unlocked.is_connected(_on_achievement_unlocked):
		Career.achievement_unlocked.connect(_on_achievement_unlocked)
	if not Career.level_up.is_connected(_on_level_up):
		Career.level_up.connect(_on_level_up)
	if not Game.toast_requested.is_connected(_on_game_toast):
		Game.toast_requested.connect(_on_game_toast)
	if not Game.settings_changed.is_connected(_on_settings_changed):
		Game.settings_changed.connect(_on_settings_changed)

func _on_settings_changed() -> void:
	if _sun_light != null and is_instance_valid(_sun_light):
		_sun_light.shadow_enabled = bool(Game.settings.get("shadows", true))

func _on_career_changed() -> void:
	_refresh_top_bar()

func _on_achievement_unlocked(title: String, reward_text: String) -> void:
	_flash_msg("Achievement: " + title + " (" + reward_text + ")", true)

func _on_level_up(new_level: int, title: String) -> void:
	_flash_msg("Level Up! Lv " + str(new_level) + " - " + title, true)

func _on_game_toast(msg: String, color: Color) -> void:
	var ok = color.g >= color.r
	_flash_msg(msg, ok)

func _refresh_top_bar() -> void:
	if _top_money_label != null:
		_top_money_label.text = inr(Career.money)
	if _top_company_label != null:
		_top_company_label.text = String(Career.company_name)
	if _top_level_label != null:
		_top_level_label.text = "Lv " + str(Career.level) + " • " + Career.get_driver_title()

func _flash_msg(text: String, ok: bool) -> void:
	if _flash_label == null:
		return
	_flash_label.text = text
	_flash_label.visible = true
	if ok:
		_flash_label.add_theme_color_override("font_color", Color(0.72, 1.0, 0.72))
	else:
		_flash_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.68))
	_flash_timer = 3.5

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_label != null:
			_flash_label.visible = false
	if _sell_arm_timer > 0.0:
		_sell_arm_timer -= delta
		if _sell_arm_timer <= 0.0:
			_sell_armed = false
	if _reset_arm_timer > 0.0:
		_reset_arm_timer -= delta
		if _reset_arm_timer <= 0.0:
			_reset_armed = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var vp = get_viewport()
				if vp != null:
					var mpos = vp.get_mouse_position()
					if mpos.x > 900.0 and mpos.y > 80.0:
						_dragging_bus = true
						if _showcase != null:
							_showcase.set_auto_rotate(false)
			else:
				_dragging_bus = false
	elif event is InputEventMouseMotion:
		var mm = event as InputEventMouseMotion
		if _dragging_bus and _showcase != null:
			_showcase.rotate_by(mm.relative.x * 0.008)

func _input(event: InputEvent) -> void:
	if _listening_action != "":
		if event is InputEventKey:
			var ke = event as InputEventKey
			if ke.pressed and not ke.echo:
				if ke.physical_keycode != KEY_ESCAPE:
					Game.rebind_action(_listening_action, ke.physical_keycode)
					_flash_msg("Key bound for " + _listening_action, true)
				_listening_action = ""
				get_viewport().set_input_as_handled()
				_rebuild_settings_tab()
				return
		if event is InputEventMouseButton:
			return
	if event is InputEventKey:
		var ke2 = event as InputEventKey
		if ke2.pressed and not ke2.echo and ke2.physical_keycode == KEY_ESCAPE:
			var focus_owner = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
			if focus_owner is LineEdit:
				focus_owner.release_focus()
				get_viewport().set_input_as_handled()
				return
			if _exit_dialog != null and is_instance_valid(_exit_dialog) and _exit_dialog.visible:
				return
			if _current_tab != "play":
				_open_tab("play")
				get_viewport().set_input_as_handled()
			else:
				_on_exit_pressed()
				get_viewport().set_input_as_handled()

func _open_tab(tab_id: String) -> void:
	_listening_action = ""
	_sell_armed = false
	_reset_armed = false
	_current_tab = tab_id
	for k in _sidebar_buttons.keys():
		var btn_node = _sidebar_buttons[k]
		if btn_node is Button:
			var b = btn_node as Button
			var is_active = (String(k) == tab_id)
			_apply_tab_button_style(b, is_active, String(k) == "exit")
	_rebuild_content()

func _apply_tab_button_style(b: Button, active: bool, is_exit: bool) -> void:
	if is_exit:
		return
	var normal_bg = Color(0.08, 0.11, 0.17, 0.72)
	var normal_border = Color(0.30, 0.38, 0.50, 0.6)
	var font_col = UITheme.TEXT
	if active:
		normal_bg = Color(0.98, 0.55, 0.12)
		normal_border = UITheme.GOLD
		font_col = Color(0.10, 0.06, 0.02)
	b.add_theme_stylebox_override("normal", UITheme.style_box(normal_bg, normal_border, 1, 9, 14, 8))
	b.add_theme_stylebox_override("hover", UITheme.style_box(normal_bg.lightened(0.10) if active else Color(0.16, 0.21, 0.31, 0.95), UITheme.SAFFRON, 2, 9, 14, 8))
	b.add_theme_color_override("font_color", font_col)
	b.add_theme_color_override("font_hover_color", font_col if active else Color(1.0, 0.93, 0.80))

func _clear_content() -> void:
	if _content_vbox != null:
		UITheme.clear(_content_vbox)

func _rebuild_content() -> void:
	_listening_action = ""
	_clear_content()
	_refresh_top_bar()
	match _current_tab:
		"play":
			_rebuild_play_tab()
		"career":
			_rebuild_career_tab()
		"free_drive":
			_rebuild_free_drive_tab()
		"buses":
			_rebuild_buses_tab()
		"garage":
			_rebuild_garage_tab()
		"settings":
			_build_settings_cards()
		_:
			_rebuild_play_tab()

func _section_title(text: String) -> Label:
	return UITheme.label(text, 20, UITheme.SAFFRON)

func _muted(text: String) -> Label:
	return UITheme.label(text, 13, UITheme.MUTED, HORIZONTAL_ALIGNMENT_LEFT, true)

func _money_text(v: float) -> String:
	return inr(v)

func _make_hsep() -> Control:
	return UITheme.sep()

# ---------------------- Shared UI helpers ----------------------

func _row(parent: Node, sep: int = 8) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(h)
	return h

func _vbox(parent: Node, sep: int = 6) -> VBoxContainer:
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(v)
	return v

func _card(title: String) -> PanelContainer:
	var p = UITheme.panel(UITheme.CARD, Color(0.35, 0.42, 0.55, 0.45), 10, 10)
	var v = VBoxContainer.new()
	v.name = "VBox"
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(v)
	v.add_child(UITheme.label(title, 16, UITheme.GOLD))
	return p

func _card_vbox(p: PanelContainer) -> VBoxContainer:
	return p.get_node("VBox") as VBoxContainer

func _get_bus_name(bus_id: String) -> String:
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	if spec.is_empty():
		return bus_id
	return String(spec.get("name", bus_id))

func _get_route_name(route_id: String) -> String:
	var r: Dictionary = RouteCatalog.get_by_id(route_id)
	if r.is_empty():
		return route_id
	return String(r.get("name", route_id))

func _route_label(r: Dictionary) -> String:
	var nm = String(r.get("name", "Route"))
	var hi = String(r.get("hindi_name", ""))
	var km = str(int(r.get("real_distance_km", 0)))
	var reward = inr(float(r.get("base_reward", 0)))
	var txt = nm
	if hi != "":
		txt += " (" + hi + ")"
	txt += " — ~" + km + " km — " + reward
	return txt

func _weather_display_name(w: String) -> String:
	match w:
		"clear":
			return "Clear Day"
		"rain":
			return "Rain"
		"fog":
			return "Dense Fog"
		"thunderstorm":
			return "Thunderstorm"
		_:
			return w.capitalize()

func _tod_display_name(t: float) -> String:
	if is_equal_approx(t, 6.3):
		return "Sunrise (06:18)"
	if is_equal_approx(t, 12.0):
		return "Day (12:00)"
	if is_equal_approx(t, 18.0):
		return "Sunset (18:00)"
	if is_equal_approx(t, 22.0):
		return "Night (22:00)"
	return "Custom (" + str(int(t)) + ":00)"

func _mode_routes(mode_id: String) -> Array:
	var out: Array = []
	if mode_id == "career":
		for r in RouteCatalog.get_all():
			if bool(r.get("career_enabled", false)):
				out.append(r)
		return out
	if mode_id == "city_bus":
		var preferred = ["bhopal_city_loop", "delhi_city_loop", "village_city", "bhopal_indore"]
		for rid in preferred:
			var rr: Dictionary = RouteCatalog.get_by_id(String(rid))
			if not rr.is_empty():
				out.append(rr)
		# add any other main routes
		for r2 in RouteCatalog.get_all():
			var rid2 = String(r2.get("id", ""))
			if not preferred.has(rid2) and bool(r2.get("career_enabled", false)):
				out.append(r2)
		return out
	if mode_id == "mountain":
		var order = ["manali_mountain", "mumbai_pune", "bhopal_indore", "sagar_bhopal", "delhi_agra", "jaipur_delhi", "village_city"]
		for rid3 in order:
			var rr3: Dictionary = RouteCatalog.get_by_id(String(rid3))
			if not rr3.is_empty():
				out.append(rr3)
		return out
	if mode_id == "highway":
		var hw = ["bhopal_indore", "delhi_agra", "jaipur_delhi", "mumbai_pune", "sagar_bhopal"]
		for rid4 in hw:
			var rr4: Dictionary = RouteCatalog.get_by_id(String(rid4))
			if not rr4.is_empty():
				out.append(rr4)
		for r3 in RouteCatalog.get_all():
			var rid5 = String(r3.get("id", ""))
			if not hw.has(rid5) and bool(r3.get("career_enabled", false)):
				out.append(r3)
		return out
	if mode_id == "parking":
		# one per map, represented by a route on that map
		var picks = ["bhopal_indore", "delhi_agra", "mumbai_pune", "manali_mountain"]
		for rid6 in picks:
			var rr6: Dictionary = RouteCatalog.get_by_id(String(rid6))
			if not rr6.is_empty():
				out.append(rr6)
		return out
	# default: main 7 career routes
	for r4 in RouteCatalog.get_all():
		if bool(r4.get("career_enabled", false)):
			out.append(r4)
	return out

func _ensure_selection_valid() -> void:
	# ensure route valid for mode
	var routes = _mode_routes(_selected_mode)
	var found = false
	for r in routes:
		if String(r.get("id", "")) == _selected_route_id:
			found = true
			break
	if not found and routes.size() > 0:
		_selected_route_id = String(routes[0].get("id", "bhopal_indore"))
	# ensure bus valid
	if _selected_mode == "career":
		if not Career.owns_bus(_selected_bus_id):
			_selected_bus_id = Career.get_selected_bus_id()
			_selected_livery = Career.get_bus_livery(_selected_bus_id)
	else:
		if not BusCatalog.has_id(_selected_bus_id):
			_selected_bus_id = "tata_starbus"

func _set_preview_bus(bus_id: String, livery_idx: int) -> void:
	_selected_bus_id = bus_id
	_selected_livery = livery_idx
	if _showcase != null:
		_showcase.show_bus(bus_id, livery_idx)

# ---------------------- PLAY TAB ----------------------

func _rebuild_play_tab() -> void:
	_ensure_selection_valid()
	_content_vbox.add_child(_section_title("Play — Mode & Route"))
	_content_vbox.add_child(_muted("Choose a game mode, route, bus and conditions. The 3D bus preview updates live on the right."))

	# Mode card
	var mode_card = _card("1. Game Mode")
	var mv = _card_vbox(mode_card)
	_content_vbox.add_child(mode_card)
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv.add_child(grid)
	for m in ModeCatalog.get_all():
		var mid = String(m.get("id", ""))
		var mname = String(m.get("name", mid))
		var diff = String(m.get("difficulty", ""))
		var active = (mid == _selected_mode)
		var btxt = mname + "\n[" + diff + "]"
		var bkind = "tab_active" if active else "ghost"
		var mb = UITheme.btn(btxt, Callable(self, "_on_mode_selected").bind(mid), bkind, Vector2(0, 52), 14)
		mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(mb)

	var mode_info: Dictionary = ModeCatalog.get_by_id(_selected_mode)
	var info_lbl = UITheme.label(String(mode_info.get("name", "")) + " — " + String(mode_info.get("tagline", "")), 14, UITheme.TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	mv.add_child(info_lbl)
	mv.add_child(_muted(String(mode_info.get("description", ""))))
	var badges = _row(mv, 10)
	_add_badge(badges, "Fuel cost: " + ("Yes" if bool(mode_info.get("fuel", false)) else "No"), bool(mode_info.get("fuel", false)))
	_add_badge(badges, "Tolls: " + ("Yes" if bool(mode_info.get("tolls", false)) else "No"), bool(mode_info.get("tolls", false)))
	_add_badge(badges, "Traffic fines: " + ("Yes" if bool(mode_info.get("fines", false)) else "No"), bool(mode_info.get("fines", false)))
	_add_badge(badges, "Timed: " + ("Yes" if bool(mode_info.get("timed", false)) else "No"), bool(mode_info.get("timed", false)))

	# Route card
	var route_card = _card("2. Route")
	var rv = _card_vbox(route_card)
	_content_vbox.add_child(route_card)
	var routes = _mode_routes(_selected_mode)
	if routes.is_empty():
		rv.add_child(_muted("No routes available for this mode."))
	for r in routes:
		var rid = String(r.get("id", ""))
		var selected = (rid == _selected_route_id)
		var locked = bool(r.get("career_enabled", false)) and not Career.is_route_unlocked(rid)
		var txt = _route_label(r)
		if locked:
			txt = "🔒 " + txt + "  [Unlocks at Driver Lv " + str(int(r.get("unlock_level", 1))) + "]"
		var kind = "tab_active" if selected else "ghost"
		var rbtn = UITheme.btn(txt, Callable(self, "_on_route_selected").bind(rid), kind, Vector2(0, 40), 13)
		rbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if locked:
			rbtn.add_theme_color_override("font_color", Color(0.72, 0.72, 0.76))
		rv.add_child(rbtn)

	# Bus & conditions
	var bc = _card("3. Bus & Conditions")
	var bv = _card_vbox(bc)
	_content_vbox.add_child(bc)

	var bus_row = _row(bv, 8)
	bus_row.add_child(UITheme.label("Bus:", 14, UITheme.MUTED))
	var prev_bus = UITheme.btn("<", Callable(self, "_cycle_bus").bind(-1), "ghost", Vector2(44, 36), 16)
	bus_row.add_child(prev_bus)
	var bus_name_lbl = UITheme.label(_get_bus_name(_selected_bus_id), 15, UITheme.TEXT)
	bus_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bus_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bus_row.add_child(bus_name_lbl)
	var next_bus = UITheme.btn(">", Callable(self, "_cycle_bus").bind(1), "ghost", Vector2(44, 36), 16)
	bus_row.add_child(next_bus)

	if _selected_mode == "career":
		var state: Dictionary = Career.get_owned_bus_state(_selected_bus_id)
		var cond = float(state.get("condition", 100.0))
		var fuel = float(state.get("fuel", 0.0))
		var spec: Dictionary = BusCatalog.get_by_id(_selected_bus_id)
		var cap = float(spec.get("fuel_capacity", 1.0))
		bv.add_child(_muted("Owned bus status: Condition " + str(int(cond)) + "%  •  Fuel " + str(int(fuel)) + " / " + str(int(cap)) + " L"))
	else:
		bv.add_child(_muted("Non-career mode: you can test-drive any of the 10 buses (ownership not required)."))

	# Weather row
	var w_row = _row(bv, 8)
	w_row.add_child(UITheme.label("Weather:", 14, UITheme.MUTED))
	w_row.add_child(UITheme.btn("<", Callable(self, "_cycle_weather").bind(-1), "ghost", Vector2(44, 34), 15))
	var w_lbl = UITheme.label(_weather_display_name(_selected_weather), 14, UITheme.TEXT)
	w_lbl.custom_minimum_size = Vector2(160, 0)
	w_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	w_row.add_child(w_lbl)
	w_row.add_child(UITheme.btn(">", Callable(self, "_cycle_weather").bind(1), "ghost", Vector2(44, 34), 15))

	# Time row
	var t_row = _row(bv, 8)
	t_row.add_child(UITheme.label("Time:", 14, UITheme.MUTED))
	for item in [["Sunrise", 6.3], ["Day", 12.0], ["Sunset", 18.0], ["Night", 22.0]]:
		var tname = String(item[0])
		var tval = float(item[1])
		var active_t = is_equal_approx(_selected_tod, tval)
		t_row.add_child(UITheme.btn(tname, Callable(self, "_set_tod").bind(tval), "tab_active" if active_t else "ghost", Vector2(0, 32), 13))
	var tod_lbl = UITheme.label("  " + _tod_display_name(_selected_tod), 13, UITheme.MUTED)
	t_row.add_child(tod_lbl)

	# Start action
	var start_card = _card("Ready")
	var sv = _card_vbox(start_card)
	_content_vbox.add_child(start_card)
	sv.add_child(_muted("Route: " + _get_route_name(_selected_route_id) + "  •  Bus: " + _get_bus_name(_selected_bus_id) + "  •  " + _weather_display_name(_selected_weather) + "  •  " + _tod_display_name(_selected_tod)))
	var start_btn = UITheme.btn("▶  Start Driving", Callable(self, "_on_start_driving"), "primary", Vector2(0, 52), 20)
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_child(start_btn)

func _add_badge(parent: HBoxContainer, text: String, positive: bool) -> void:
	var p = UITheme.panel(Color(0.12, 0.16, 0.22, 0.8), Color(0.25, 0.55, 0.30, 0.7) if positive else Color(0.45, 0.35, 0.25, 0.7), 6, 6)
	var lbl = UITheme.label(text, 11, UITheme.GREEN_BRIGHT if positive else UITheme.MUTED)
	var vb = VBoxContainer.new()
	p.add_child(vb)
	vb.add_child(lbl)
	parent.add_child(p)

func _on_mode_selected(mode_id: String) -> void:
	_selected_mode = mode_id
	# sensible defaults
	if _selected_mode == "mountain":
		_selected_route_id = "manali_mountain"
	elif _selected_mode == "city_bus":
		_selected_route_id = "bhopal_city_loop"
	elif _selected_mode == "highway":
		_selected_route_id = "delhi_agra"
	elif _selected_mode == "career":
		_selected_route_id = "bhopal_indore"
	elif _selected_mode == "parking":
		_selected_route_id = "bhopal_indore"
		_selected_bus_id = "mini_bus"
		_selected_livery = 0
		if _showcase != null:
			_showcase.show_bus(_selected_bus_id, _selected_livery)
	_ensure_selection_valid()
	_rebuild_content()

func _on_route_selected(route_id: String) -> void:
	_selected_route_id = route_id
	var r: Dictionary = RouteCatalog.get_by_id(route_id)
	if not r.is_empty():
		_selected_map_id = String(r.get("map_id", _selected_map_id))
	_rebuild_content()

func _cycle_bus(dir: int) -> void:
	if _selected_mode == "career":
		var owned = Career.owned_buses.keys()
		if owned.size() == 0:
			return
		owned.sort()
		var idx = owned.find(_selected_bus_id)
		if idx < 0:
			idx = 0
		idx = (idx + dir + owned.size()) % owned.size()
		_selected_bus_id = String(owned[idx])
		_selected_livery = Career.get_bus_livery(_selected_bus_id)
	else:
		var all = BusCatalog.get_all()
		var idx2 = 0
		for i in range(all.size()):
			if String(all[i].get("id", "")) == _selected_bus_id:
				idx2 = i
				break
		idx2 = (idx2 + dir + all.size()) % all.size()
		_selected_bus_id = String(all[idx2].get("id", "tata_starbus"))
		# keep livery in range
		var liveries: Array = all[idx2].get("liveries", [])
		if liveries.size() > 0:
			_selected_livery = clampi(_selected_livery, 0, liveries.size() - 1)
		else:
			_selected_livery = 0
	if _showcase != null:
		_showcase.show_bus(_selected_bus_id, _selected_livery)
	_rebuild_content()

func _cycle_weather(dir: int) -> void:
	var opts = ["clear", "rain", "fog", "thunderstorm"]
	var idx = opts.find(_selected_weather)
	if idx < 0:
		idx = 0
	idx = (idx + dir + opts.size()) % opts.size()
	_selected_weather = String(opts[idx])
	_rebuild_content()

func _set_tod(v: float) -> void:
	_selected_tod = v
	_rebuild_content()

func _on_start_driving() -> void:
	_ensure_selection_valid()
	var mode_id = _selected_mode
	var route_id = _selected_route_id
	var route: Dictionary = RouteCatalog.get_by_id(route_id)
	if route.is_empty():
		_flash_msg("Please select a valid route.", false)
		return
	if mode_id == "career":
		if bool(route.get("career_enabled", false)) and not Career.is_route_unlocked(route_id):
			_flash_msg("Route locked! Reach Driver Level " + str(int(route.get("unlock_level", 1))) + " to unlock.", false)
			return
		if not Career.owns_bus(_selected_bus_id):
			_selected_bus_id = Career.get_selected_bus_id()
	var cfg = {
		"mode_id": mode_id,
		"route_id": route_id,
		"bus_id": _selected_bus_id,
		"livery": _selected_livery,
		"weather": _selected_weather,
		"time_of_day": _selected_tod,
		"transmission": String(Game.settings.get("transmission", "auto")),
		"return_to_tab": "career" if mode_id == "career" else "play"
	}
	Game.start_session(cfg)

# ---------------------- CAREER TAB ----------------------

func _rebuild_career_tab() -> void:
	_content_vbox.add_child(_section_title("Career Dashboard"))
	_content_vbox.add_child(_muted("Manage your transport company, contracts, fleet and finances."))

	# Profile card
	var prof = _card("Driver Profile")
	var pv = _card_vbox(prof)
	_content_vbox.add_child(prof)

	var name_row = _row(pv, 8)
	name_row.add_child(UITheme.label("Company Name:", 14, UITheme.MUTED))
	var name_edit = LineEdit.new()
	name_edit.text = String(Career.company_name)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.custom_minimum_size = Vector2(220, 36)
	name_edit.placeholder_text = "Your company name"
	name_edit.text_submitted.connect(func(_t: String): _on_save_company_name(name_edit))
	name_row.add_child(name_edit)
	var save_name_btn = UITheme.btn("Save Name", Callable(self, "_on_save_company_name").bind(name_edit), "ghost", Vector2(120, 36), 13)
	name_row.add_child(save_name_btn)

	var xp_info: Dictionary = Career.get_xp_progress()
	pv.add_child(UITheme.label("Driver: Lv " + str(Career.level) + "  •  " + Career.get_driver_title(), 15, UITheme.TEXT))
	var xp_bar = UITheme.bar(float(xp_info.get("ratio", 0.0)) * 100.0, UITheme.SAFFRON, 14.0, 100.0)
	xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_child(xp_bar)
	var next_xp = int(xp_info.get("next_xp", 0))
	var cur_xp = int(xp_info.get("xp", 0))
	pv.add_child(_muted("XP: " + str(cur_xp) + " / " + str(next_xp) + "    Day: " + str(Career.day) + "    Bank: " + inr(Career.money) + "    Loan: " + inr(Career.bank_loan)))

	# Active career bus
	var bus_card = _card("Active Career Bus")
	var bv = _card_vbox(bus_card)
	_content_vbox.add_child(bus_card)
	var active_bus_id = Career.get_selected_bus_id()
	var b_row = _row(bv, 8)
	b_row.add_child(UITheme.label("Selected:", 14, UITheme.MUTED))
	b_row.add_child(UITheme.btn("<", Callable(self, "_career_cycle_bus").bind(-1), "ghost", Vector2(44, 34), 15))
	var bname = UITheme.label(_get_bus_name(active_bus_id), 15, UITheme.TEXT)
	bname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_row.add_child(bname)
	b_row.add_child(UITheme.btn(">", Callable(self, "_career_cycle_bus").bind(1), "ghost", Vector2(44, 34), 15))
	b_row.add_child(UITheme.btn("Take to Garage", Callable(self, "_open_tab").bind("garage"), "ghost", Vector2(140, 34), 13))
	var st: Dictionary = Career.get_owned_bus_state(active_bus_id)
	var spec: Dictionary = BusCatalog.get_by_id(active_bus_id)
	bv.add_child(_muted("Condition: " + str(int(float(st.get("condition", 100.0)))) + "%  •  Fuel: " + str(int(float(st.get("fuel", 0.0)))) + "/" + str(int(float(spec.get("fuel_capacity", 0.0)))) + " L  •  Odometer: " + str(int(float(st.get("odometer_km", 0.0)))) + " km"))

	# Contracts
	var contracts = _card("Available Contracts")
	var cv = _card_vbox(contracts)
	_content_vbox.add_child(contracts)
	var c_weather_row = _row(cv, 8)
	c_weather_row.add_child(UITheme.label("Contract Weather:", 13, UITheme.MUTED))
	c_weather_row.add_child(UITheme.btn("<", Callable(self, "_cycle_weather").bind(-1), "ghost", Vector2(40, 30), 14))
	c_weather_row.add_child(UITheme.label(_weather_display_name(_selected_weather), 13, UITheme.TEXT))
	c_weather_row.add_child(UITheme.btn(">", Callable(self, "_cycle_weather").bind(1), "ghost", Vector2(40, 30), 14))
	for r in RouteCatalog.get_all():
		if not bool(r.get("career_enabled", false)):
			continue
		var rid = String(r.get("id", ""))
		var unlocked = Career.is_route_unlocked(rid)
		var row = _row(cv, 8)
		var txt = _route_label(r)
		if not unlocked:
			txt += "  🔒 Lv " + str(int(r.get("unlock_level", 1)))
		var lbl = UITheme.label(txt, 13, UITheme.TEXT if unlocked else Color(0.65, 0.66, 0.70), HORIZONTAL_ALIGNMENT_LEFT, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var start_c = UITheme.btn("Start Contract", Callable(self, "_start_contract").bind(rid), "success" if unlocked else "ghost", Vector2(150, 34), 13)
		start_c.disabled = not unlocked
		row.add_child(start_c)

	# Fleet operations
	var fleet = _card("Company Fleet Operations")
	var fv = _card_vbox(fleet)
	_content_vbox.add_child(fleet)
	fv.add_child(_muted("Run a simulated shift for all hired & assigned drivers. They earn income, pay fuel/wages/maintenance, and your bus conditions update."))
	var run_btn = UITheme.btn("Run Next Day's Fleet Shift", Callable(self, "_on_run_fleet_day"), "primary", Vector2(0, 42), 15)
	fv.add_child(run_btn)
	# summary
	var assigned_count = 0
	for d in Career.drivers_hired:
		var did_bus = String(d.get("bus_id", ""))
		var did_route = String(d.get("route_id", ""))
		var line = String(d.get("name", "Driver")) + " — "
		if did_bus != "" and did_route != "":
			line += _get_bus_name(did_bus) + " on " + _get_route_name(did_route)
			assigned_count += 1
		else:
			line += "Standby (unassigned)"
		fv.add_child(_muted(line))
	fv.add_child(UITheme.label("Assigned drivers: " + str(assigned_count) + " / " + str(Career.drivers_hired.size()), 13, UITheme.MUTED))

	# Loans
	var loan = _card("Loans & Bank")
	var lv = _card_vbox(loan)
	_content_vbox.add_child(loan)
	lv.add_child(_muted("Outstanding loan: " + inr(Career.bank_loan) + "  (5% interest added on taking a loan)"))
	var loan_row = _row(lv, 8)
	loan_row.add_child(UITheme.btn("Take ₹2,00,000", Callable(self, "_on_take_loan").bind(200000.0), "gold", Vector2(0, 36), 13))
	loan_row.add_child(UITheme.btn("Take ₹5,00,000", Callable(self, "_on_take_loan").bind(500000.0), "gold", Vector2(0, 36), 13))
	loan_row.add_child(UITheme.btn("Take ₹10,00,000", Callable(self, "_on_take_loan").bind(1000000.0), "gold", Vector2(0, 36), 13))
	_stretch_buttons(loan_row)
	var repay_row = _row(lv, 8)
	repay_row.add_child(UITheme.btn("Repay ₹50,000", Callable(self, "_on_repay_loan").bind(50000.0), "ghost", Vector2(0, 36), 13))
	repay_row.add_child(UITheme.btn("Repay Full Loan", Callable(self, "_on_repay_full"), "ghost", Vector2(0, 36), 13))
	_stretch_buttons(repay_row)

	# Achievements
	var ach = _card("Achievements")
	var av = _card_vbox(ach)
	_content_vbox.add_child(ach)
	var unlocked_count = 0
	for a in Career.ACHIEVEMENTS:
		if Career.achievements.has(String(a.get("id", ""))):
			unlocked_count += 1
	av.add_child(UITheme.label(str(unlocked_count) + " / " + str(Career.ACHIEVEMENTS.size()) + " Unlocked", 14, UITheme.GREEN_BRIGHT))
	for a2 in Career.ACHIEVEMENTS:
		var aid = String(a2.get("id", ""))
		var got = Career.achievements.has(aid)
		var line_txt = ("✓ " if got else "• ") + String(a2.get("title", "")) + " — " + String(a2.get("desc", "")) + " (" + inr(float(a2.get("reward", 0))) + ")"
		var lbl = UITheme.label(line_txt, 12, UITheme.GREEN_BRIGHT if got else Color(0.62, 0.65, 0.70), HORIZONTAL_ALIGNMENT_LEFT, true)
		av.add_child(lbl)

	# Stats
	var stats_card = _card("Statistics")
	var sv = _card_vbox(stats_card)
	_content_vbox.add_child(stats_card)
	var stt: Dictionary = Career.stats
	sv.add_child(_muted("KM Driven: " + str(int(float(stt.get("total_km", 0.0))))))
	sv.add_child(_muted("Passengers carried: " + str(int(stt.get("passengers_carried", 0))) + "  |  Delivered: " + str(int(stt.get("passengers_delivered", 0)))))
	sv.add_child(_muted("Tickets sold: " + str(int(stt.get("tickets_sold", 0))) + "  |  Trips completed: " + str(int(stt.get("trips_completed", 0)))))
	sv.add_child(_muted("Tolls paid: " + str(int(stt.get("tolls_paid", 0))) + "  |  Fuel used: " + str(int(float(stt.get("fuel_used_l", 0.0)))) + " L"))
	sv.add_child(_muted("Collisions: " + str(int(stt.get("collisions", 0))) + "  |  Total earned: " + inr(float(stt.get("earned_total", 0.0)))))

func _on_save_company_name(edit: LineEdit) -> void:
	Career.company_name = edit.text.strip_edges()
	if Career.company_name == "":
		Career.company_name = "Bharat Yatra Travels"
	Career.save_game()
	Career.career_changed.emit()
	_flash_msg("Company name saved.", true)

func _career_cycle_bus(dir: int) -> void:
	var owned = Career.owned_buses.keys()
	if owned.size() == 0:
		return
	owned.sort()
	var cur = Career.get_selected_bus_id()
	var idx = owned.find(cur)
	if idx < 0:
		idx = 0
	idx = (idx + dir + owned.size()) % owned.size()
	var new_id = String(owned[idx])
	Career.select_bus(new_id)
	_set_preview_bus(new_id, Career.get_bus_livery(new_id))
	_rebuild_content()

func _start_contract(route_id: String) -> void:
	var route: Dictionary = RouteCatalog.get_by_id(route_id)
	if route.is_empty():
		return
	if not Career.is_route_unlocked(route_id):
		_flash_msg("Route locked! Reach Driver Level " + str(int(route.get("unlock_level", 1))) + " to unlock.", false)
		return
	var bus_id = Career.get_selected_bus_id()
	var cfg = {
		"mode_id": "career",
		"route_id": route_id,
		"bus_id": bus_id,
		"livery": Career.get_bus_livery(bus_id),
		"weather": _selected_weather,
		"time_of_day": _selected_tod,
		"transmission": String(Game.settings.get("transmission", "auto")),
		"return_to_tab": "career"
	}
	Game.start_session(cfg)

func _on_run_fleet_day() -> void:
	var res: Dictionary = Career.run_fleet_day()
	_flash_msg("Fleet shift complete. Net: " + inr(float(res.get("net", 0.0))) + "  (Income " + inr(float(res.get("total_income", 0.0))) + " - Expense " + inr(float(res.get("total_expense", 0.0))) + ")", float(res.get("net", 0.0)) >= 0.0)
	# Show breakdown in a popup-like panel by rebuilding and adding a results card at top? simpler: open a dialog
	_show_fleet_results_dialog(res)
	_rebuild_content()

func _show_fleet_results_dialog(res: Dictionary) -> void:
	var dlg = AcceptDialog.new()
	dlg.title = "Fleet Shift Report (Day " + str(Career.day) + ")"
	var txt = ""
	var trips: Array = res.get("trips", [])
	if trips.is_empty():
		txt += "No assigned drivers ran trips. Assign drivers to buses and routes in Garage.\n"
	for t in trips:
		var td: Dictionary = t
		txt += String(td.get("driver", "")) + " | " + String(td.get("bus", "")) + " | " + String(td.get("route", "")) + "\n"
		txt += "  Income: " + inr(float(td.get("income", 0.0))) + "  Expense: " + inr(float(td.get("expense", 0.0))) + "  Net: " + inr(float(td.get("net", 0.0))) + "\n"
	txt += "\nTotal Income: " + inr(float(res.get("total_income", 0.0)))
	txt += "\nTotal Expense: " + inr(float(res.get("total_expense", 0.0)))
	txt += "\nLoan EMI: " + inr(float(res.get("emi", 0.0)))
	txt += "\nNET: " + inr(float(res.get("net", 0.0)))
	dlg.dialog_text = txt
	dlg.min_size = Vector2i(620, 360)
	_root.add_child(dlg)
	dlg.popup_centered()
	dlg.confirmed.connect(func(): dlg.queue_free())
	dlg.canceled.connect(func(): dlg.queue_free())

func _on_take_loan(amount: float) -> void:
	var r: Dictionary = Career.take_loan(amount)
	_flash_msg(String(r.get("msg", "")), bool(r.get("ok", false)))
	_rebuild_content()

func _on_repay_loan(amount: float) -> void:
	var r: Dictionary = Career.repay_loan(amount)
	_flash_msg(String(r.get("msg", "")), bool(r.get("ok", false)))
	_rebuild_content()

func _on_repay_full() -> void:
	if Career.bank_loan <= 0.0:
		_flash_msg("No active loan to repay.", false)
		return
	var r: Dictionary = Career.repay_loan(Career.bank_loan)
	_flash_msg(String(r.get("msg", "")), bool(r.get("ok", false)))
	_rebuild_content()

# ---------------------- FREE DRIVE TAB ----------------------

func _rebuild_free_drive_tab() -> void:
	_content_vbox.add_child(_section_title("Free Drive"))
	_content_vbox.add_child(_muted("Relaxed driving: pick any map, any bus, any weather/time. Ownership not required."))

	var map_card = _card("Map & Route")
	var mv = _card_vbox(map_card)
	_content_vbox.add_child(map_card)
	var maps = [
		["mp_heartland", "Madhya Pradesh Heartland (Bhopal/Indore/Sagar)"],
		["yamuna_expressway", "Delhi – Agra – Jaipur Corridor"],
		["western_ghats", "Mumbai – Pune Western Ghats"],
		["himalayan_ghats", "Himalayan Ghat Highway (Manali)"],
	]
	for m in maps:
		var mid = String(m[0])
		var mlabel = String(m[1])
		var active = (_selected_map_id == mid)
		var b = UITheme.btn(mlabel, Callable(self, "_on_free_map_selected").bind(mid), "tab_active" if active else "ghost", Vector2(0, 36), 13)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mv.add_child(b)

	mv.add_child(UITheme.label("Routes on this map:", 13, UITheme.MUTED))
	var routes = RouteCatalog.get_for_map(_selected_map_id)
	if routes.is_empty():
		routes = _mode_routes("free_drive")
	var found_cur = false
	for r0 in routes:
		if String(r0.get("id", "")) == _selected_route_id:
			found_cur = true
			break
	if not found_cur and routes.size() > 0:
		_selected_route_id = String(routes[0].get("id", _selected_route_id))
	for r in routes:
		var rid = String(r.get("id", ""))
		var active_r = (rid == _selected_route_id)
		var rb = UITheme.btn(_route_label(r), Callable(self, "_on_route_selected_free").bind(rid), "tab_active" if active_r else "ghost", Vector2(0, 36), 12)
		rb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mv.add_child(rb)

	# Bus
	var bus_card = _card("Bus (Any bus — test drive)")
	var bv = _card_vbox(bus_card)
	_content_vbox.add_child(bus_card)
	var b_row = _row(bv, 8)
	b_row.add_child(UITheme.btn("<", Callable(self, "_cycle_bus_free").bind(-1), "ghost", Vector2(44, 36), 16))
	var bname = UITheme.label(_get_bus_name(_selected_bus_id), 15, UITheme.TEXT)
	bname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_row.add_child(bname)
	b_row.add_child(UITheme.btn(">", Callable(self, "_cycle_bus_free").bind(1), "ghost", Vector2(44, 36), 16))
	bv.add_child(_muted("Tip: You can also pick livery in Bus Selection tab. Current livery index: " + str(_selected_livery)))

	# Conditions
	var cond = _card("Conditions")
	var cv = _card_vbox(cond)
	_content_vbox.add_child(cond)
	var w_row = _row(cv, 8)
	w_row.add_child(UITheme.label("Weather:", 14, UITheme.MUTED))
	w_row.add_child(UITheme.btn("<", Callable(self, "_cycle_weather").bind(-1), "ghost", Vector2(44, 34), 15))
	w_row.add_child(UITheme.label(_weather_display_name(_selected_weather), 14, UITheme.TEXT))
	w_row.add_child(UITheme.btn(">", Callable(self, "_cycle_weather").bind(1), "ghost", Vector2(44, 34), 15))
	var t_row = _row(cv, 8)
	t_row.add_child(UITheme.label("Time:", 14, UITheme.MUTED))
	for item in [["Sunrise", 6.3], ["Day", 12.0], ["Sunset", 18.0], ["Night", 22.0]]:
		var tname = String(item[0])
		var tval = float(item[1])
		t_row.add_child(UITheme.btn(tname, Callable(self, "_set_tod").bind(tval), "tab_active" if is_equal_approx(_selected_tod, tval) else "ghost", Vector2(0, 32), 13))

	var tr_row = _row(cv, 8)
	tr_row.add_child(UITheme.label("Transmission:", 14, UITheme.MUTED))
	var trans = String(Game.settings.get("transmission", "auto"))
	var auto_active = (trans == "auto")
	tr_row.add_child(UITheme.btn("Auto", Callable(self, "_set_transmission").bind("auto"), "tab_active" if auto_active else "ghost", Vector2(90, 32), 13))
	tr_row.add_child(UITheme.btn("Manual", Callable(self, "_set_transmission").bind("manual"), "tab_active" if not auto_active else "ghost", Vector2(90, 32), 13))

	var spawn_row = _row(cv, 8)
	spawn_row.add_child(UITheme.label("Spawn:", 14, UITheme.MUTED))
	spawn_row.add_child(UITheme.btn("Route Origin Terminal", Callable(self, "_set_spawn").bind(0.0), "tab_active" if _spawn_progress <= 0.01 else "ghost", Vector2(180, 32), 12))
	spawn_row.add_child(UITheme.btn("Mid-Route Scenic Point", Callable(self, "_set_spawn").bind(0.45), "tab_active" if _spawn_progress > 0.1 else "ghost", Vector2(180, 32), 12))

	var start_btn = UITheme.btn("▶  Start Free Drive", Callable(self, "_on_start_free_drive"), "primary", Vector2(0, 52), 20)
	_content_vbox.add_child(start_btn)

func _on_free_map_selected(map_id: String) -> void:
	_selected_map_id = map_id
	var routes = RouteCatalog.get_for_map(map_id)
	if routes.size() > 0:
		_selected_route_id = String(routes[0].get("id", _selected_route_id))
	_rebuild_content()

func _on_route_selected_free(route_id: String) -> void:
	_selected_route_id = route_id
	_rebuild_content()

func _cycle_bus_free(dir: int) -> void:
	var all = BusCatalog.get_all()
	var idx = 0
	for i in range(all.size()):
		if String(all[i].get("id", "")) == _selected_bus_id:
			idx = i
			break
	idx = (idx + dir + all.size()) % all.size()
	_selected_bus_id = String(all[idx].get("id", "tata_starbus"))
	var liveries: Array = all[idx].get("liveries", [])
	if liveries.size() > 0:
		_selected_livery = clampi(_selected_livery, 0, liveries.size() - 1)
	else:
		_selected_livery = 0
	if _showcase != null:
		_showcase.show_bus(_selected_bus_id, _selected_livery)
	_rebuild_content()

func _set_transmission(mode: String) -> void:
	Game.settings["transmission"] = mode
	Game.save_settings()
	Game.settings_changed.emit()
	_rebuild_content()

func _set_spawn(v: float) -> void:
	_spawn_progress = v
	_rebuild_content()

func _on_start_free_drive() -> void:
	var cfg = {
		"mode_id": "free_drive",
		"route_id": _selected_route_id,
		"bus_id": _selected_bus_id,
		"livery": _selected_livery,
		"weather": _selected_weather,
		"time_of_day": _selected_tod,
		"transmission": String(Game.settings.get("transmission", "auto")),
		"spawn_progress": _spawn_progress,
		"return_to_tab": "free_drive"
	}
	Game.start_session(cfg)

# ---------------------- BUS SELECTION TAB ----------------------

func _rebuild_buses_tab() -> void:
	_content_vbox.add_child(_section_title("Bus Selection — 10 Buses"))
	_content_vbox.add_child(_muted("Browse all buses, preview in 3D, pick a livery, buy for career, or test-drive in Free Mode."))

	var all = BusCatalog.get_all()
	# Grid of bus cards
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_child(grid)

	for b in all:
		var bid = String(b.get("id", ""))
		var bname = String(b.get("name", bid))
		var cat = String(b.get("category", ""))
		var price = float(b.get("price", 0.0))
		var owned = Career.owns_bus(bid)
		var selected = (bid == _selected_bus_id)
		var label_txt = bname + "\n" + cat + "  •  " + inr(price)
		label_txt += "\n" + ("OWNED ✓" if owned else "Buy: " + inr(price))
		var kind = "tab_active" if selected else ("success" if owned else "ghost")
		var btn = UITheme.btn(label_txt, Callable(self, "_on_bus_card_selected").bind(bid), kind, Vector2(0, 76), 13)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(btn)

	# Detail panel
	var spec: Dictionary = BusCatalog.get_by_id(_selected_bus_id)
	if spec.is_empty() and all.size() > 0:
		spec = all[0]
		_selected_bus_id = String(spec.get("id", "tata_starbus"))

	var detail = _card("Selected Bus: " + String(spec.get("name", "")))
	var dv = _card_vbox(detail)
	_content_vbox.add_child(detail)
	dv.add_child(UITheme.label(String(spec.get("tagline", "")), 14, UITheme.GOLD, HORIZONTAL_ALIGNMENT_LEFT, true))
	dv.add_child(_muted(String(spec.get("description", ""))))
	dv.add_child(UITheme.label("Disclaimer: " + BusCatalog.DISCLAIMER, 11, Color(0.78, 0.74, 0.68), HORIZONTAL_ALIGNMENT_LEFT, true))

	# Stats
	_add_stat_bar(dv, "Power", float(spec.get("power_hp", 0)), 420.0, str(int(spec.get("power_hp", 0))) + " HP")
	_add_stat_bar(dv, "Top Speed", float(spec.get("top_speed_kmh", 0)), 130.0, str(int(spec.get("top_speed_kmh", 0))) + " km/h")
	var seats = int(spec.get("seats", 0))
	var standing = int(spec.get("standing", 0))
	_add_stat_bar(dv, "Seating", float(seats), 60.0, str(seats) + " seats + " + str(standing) + " standing")
	_add_stat_bar(dv, "Length", float(spec.get("length", 0.0)), 14.5, str(float(spec.get("length", 0.0))) + " m")
	_add_stat_bar(dv, "Fuel Tank", float(spec.get("fuel_capacity", 0.0)), 500.0, str(int(spec.get("fuel_capacity", 0))) + " L")
	dv.add_child(UITheme.label("Price: " + inr(float(spec.get("price", 0.0))), 15, UITheme.GOLD))

	# Livery swatches
	dv.add_child(UITheme.label("Liveries:", 14, UITheme.MUTED))
	var lrow = _row(dv, 8)
	var liveries: Array = spec.get("liveries", [])
	for i in range(liveries.size()):
		var liv: Dictionary = liveries[i]
		var lname = String(liv.get("name", "Livery " + str(i + 1)))
		var active = (i == _selected_livery)
		var lbtn = UITheme.btn(lname, Callable(self, "_on_livery_selected").bind(String(spec.get("id", "")), i), "tab_active" if active else "ghost", Vector2(0, 34), 12)
		lbtn.tooltip_text = lname
		# tint button border with livery primary color
		var pcol: Color = liv.get("primary", Color(0.5, 0.5, 0.5))
		lbtn.add_theme_stylebox_override("normal", UITheme.style_box(pcol.darkened(0.45), pcol.lightened(0.1), 2 if active else 1, 8, 10, 6))
		lbtn.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
		lrow.add_child(lbtn)
	_stretch_buttons(lrow)

	# Actions
	var arow = _row(dv, 8)
	var bid = String(spec.get("id", ""))
	var owned_sel = Career.owns_bus(bid)
	if owned_sel:
		arow.add_child(UITheme.btn("Select as Career Bus", Callable(self, "_on_select_career_bus").bind(bid), "success", Vector2(0, 40), 14))
		arow.add_child(UITheme.btn("Buy Another Unit (" + inr(float(spec.get("price", 0.0))) + ")", Callable(self, "_on_buy_bus").bind(bid), "gold", Vector2(0, 40), 13))
	else:
		arow.add_child(UITheme.btn("Buy Bus (" + inr(float(spec.get("price", 0.0))) + ")", Callable(self, "_on_buy_bus").bind(bid), "gold", Vector2(0, 40), 14))
	arow.add_child(UITheme.btn("Test Drive in Free Mode", Callable(self, "_on_test_drive_bus").bind(bid), "primary", Vector2(0, 40), 14))
	_stretch_buttons(arow)

func _add_stat_bar(parent: VBoxContainer, label_text: String, value: float, max_v: float, value_text: String) -> void:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var lbl = UITheme.label(label_text, 12, UITheme.MUTED)
	lbl.custom_minimum_size = Vector2(90, 0)
	row.add_child(lbl)
	var pb = UITheme.bar(value, UITheme.SAFFRON, 12.0, max_v)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(pb)
	var vl = UITheme.label(value_text, 12, UITheme.TEXT)
	vl.custom_minimum_size = Vector2(120, 0)
	row.add_child(vl)

func _on_bus_card_selected(bus_id: String) -> void:
	_selected_bus_id = bus_id
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	var liveries: Array = spec.get("liveries", [])
	if liveries.size() > 0:
		_selected_livery = clampi(_selected_livery, 0, liveries.size() - 1)
	else:
		_selected_livery = 0
	if _showcase != null:
		_showcase.show_bus(_selected_bus_id, _selected_livery)
	_rebuild_content()

func _on_livery_selected(bus_id: String, idx: int) -> void:
	_selected_bus_id = bus_id
	_selected_livery = idx
	if _showcase != null:
		_showcase.show_bus(bus_id, idx)
	# if owned, also save as preference? no - only garage paint does that; but it's nice. Keep simple.
	_rebuild_content()

func _on_select_career_bus(bus_id: String) -> void:
	if Career.owns_bus(bus_id):
		Career.select_bus(bus_id)
		_flash_msg("Selected as active career bus: " + _get_bus_name(bus_id), true)
		_rebuild_content()
	else:
		_flash_msg("You don't own this bus yet.", false)

func _on_buy_bus(bus_id: String) -> void:
	var res: Dictionary = Career.buy_bus(bus_id)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	if bool(res.get("ok", false)):
		_garage_bus_id = bus_id
	_rebuild_content()

func _on_test_drive_bus(bus_id: String) -> void:
	var cfg = {
		"mode_id": "free_drive",
		"route_id": _selected_route_id if _selected_route_id != "" else "bhopal_indore",
		"bus_id": bus_id,
		"livery": _selected_livery,
		"weather": _selected_weather,
		"time_of_day": _selected_tod,
		"transmission": String(Game.settings.get("transmission", "auto")),
		"spawn_progress": 0.0,
		"return_to_tab": "buses"
	}
	Game.start_session(cfg)

# ---------------------- GARAGE TAB ----------------------

func _rebuild_garage_tab() -> void:
	_content_vbox.add_child(_section_title("Garage — Fleet & Maintenance"))
	_content_vbox.add_child(_muted("Repair, refuel, repaint, upgrade, and manage hired drivers for your owned buses."))

	var owned_ids = Career.owned_buses.keys()
	if owned_ids.size() == 0:
		_content_vbox.add_child(_muted("No buses owned. Buy one in Bus Selection."))
		_content_vbox.add_child(UITheme.btn("Go to Bus Selection", Callable(self, "_open_tab").bind("buses"), "primary", Vector2(220, 40), 14))
		return
	owned_ids.sort()
	if _garage_bus_id == "" or not Career.owns_bus(_garage_bus_id):
		_garage_bus_id = String(owned_ids[0])

	# Bus selector
	var sel_card = _card("Your Fleet")
	var sv = _card_vbox(sel_card)
	_content_vbox.add_child(sel_card)
	var wrap = HFlowContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("h_separation", 6)
	wrap.add_theme_constant_override("v_separation", 6)
	sv.add_child(wrap)
	for bid in owned_ids:
		var bid_s = String(bid)
		var st: Dictionary = Career.get_owned_bus_state(bid_s)
		var cond = int(float(st.get("condition", 100.0)))
		var active = (bid_s == _garage_bus_id)
		var txt = _get_bus_name(bid_s) + " (" + str(cond) + "%)"
		wrap.add_child(UITheme.btn(txt, Callable(self, "_on_garage_bus_selected").bind(bid_s), "tab_active" if active else "ghost", Vector2(0, 34), 12))
	sv.add_child(UITheme.btn("Buy more buses in Bus Selection", Callable(self, "_open_tab").bind("buses"), "ghost", Vector2(260, 34), 12))

	# Selected bus details
	var spec: Dictionary = BusCatalog.get_by_id(_garage_bus_id)
	var st: Dictionary = Career.get_owned_bus_state(_garage_bus_id)
	var cond_f = float(st.get("condition", 100.0))
	var fuel_f = float(st.get("fuel", 0.0))
	var cap = float(spec.get("fuel_capacity", 1.0))
	var odo = float(st.get("odometer_km", 0.0))
	var count_u = int(st.get("count", 1))

	var status = _card("Status: " + String(spec.get("name", _garage_bus_id)))
	var stv = _card_vbox(status)
	_content_vbox.add_child(status)
	stv.add_child(UITheme.label("Units owned: " + str(count_u) + "   •   Odometer: " + str(int(odo)) + " km", 13, UITheme.TEXT))
	var is_active_bus = (Career.get_selected_bus_id() == _garage_bus_id)
	stv.add_child(UITheme.label("Career Active Bus: " + ("YES" if is_active_bus else "No"), 13, UITheme.GREEN_BRIGHT if is_active_bus else UITheme.MUTED))
	if not is_active_bus:
		stv.add_child(UITheme.btn("Set as Career Bus", Callable(self, "_on_set_career_bus").bind(_garage_bus_id), "success", Vector2(180, 34), 13))

	stv.add_child(UITheme.label("Condition: " + str(int(cond_f)) + "%", 13, UITheme.MUTED))
	var cond_col = UITheme.GREEN_BRIGHT if cond_f >= 70.0 else (UITheme.SAFFRON if cond_f >= 40.0 else UITheme.DANGER)
	var cond_bar = UITheme.bar(cond_f, cond_col, 14.0, 100.0)
	cond_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stv.add_child(cond_bar)
	stv.add_child(UITheme.label("Fuel: " + str(int(fuel_f)) + " / " + str(int(cap)) + " L", 13, UITheme.MUTED))
	var fuel_bar = UITheme.bar(fuel_f, UITheme.CYAN, 14.0, maxf(1.0, cap))
	fuel_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stv.add_child(fuel_bar)

	# Maintenance
	var maint = _card("Maintenance")
	var mvb = _card_vbox(maint)
	_content_vbox.add_child(maint)
	mvb.add_child(_muted("Diesel price: ₹96.5 / L"))
	var rep_cost = Career.repair_cost(_garage_bus_id)
	var ref_cost = Career.refuel_cost(_garage_bus_id)
	var mrow = _row(mvb, 8)
	var rep_btn = UITheme.btn("Repair to 100% (" + inr(rep_cost) + ")", Callable(self, "_on_repair_bus").bind(_garage_bus_id), "success", Vector2(0, 40), 13)
	rep_btn.disabled = cond_f >= 99.9
	mrow.add_child(rep_btn)
	var ref_btn = UITheme.btn("Full Tank Diesel (" + inr(ref_cost) + ")", Callable(self, "_on_refuel_bus").bind(_garage_bus_id), "gold", Vector2(0, 40), 13)
	ref_btn.disabled = fuel_f >= cap - 0.5
	mrow.add_child(ref_btn)
	_stretch_buttons(mrow)

	# Livery / paint
	var paint = _card("Paint Shop / Livery")
	var pvb = _card_vbox(paint)
	_content_vbox.add_child(paint)
	var lrow = _row(pvb, 8)
	var liveries: Array = spec.get("liveries", [])
	var cur_livery = int(st.get("livery", 0))
	for i in range(liveries.size()):
		var liv: Dictionary = liveries[i]
		var lname = String(liv.get("name", "Livery"))
		var active_l = (i == cur_livery)
		var lb = UITheme.btn(lname, Callable(self, "_on_set_livery").bind(_garage_bus_id, i), "tab_active" if active_l else "ghost", Vector2(0, 34), 12)
		var pcol: Color = liv.get("primary", Color(0.4, 0.4, 0.4))
		lb.add_theme_stylebox_override("normal", UITheme.style_box(pcol.darkened(0.45), pcol.lightened(0.1), 2 if active_l else 1, 8, 10, 6))
		lb.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
		lrow.add_child(lb)
	_stretch_buttons(lrow)

	# Upgrades
	var upg_card = _card("Upgrades")
	var uv = _card_vbox(upg_card)
	_content_vbox.add_child(upg_card)
	for upg_id in Career.UPGRADE_ORDER:
		var upg_key = String(upg_id)
		var info: Dictionary = Career.UPGRADE_INFO.get(upg_key, {})
		var lvl = Career.bus_upgrade_level(_garage_bus_id, upg_key)
		var max_lvl = int(info.get("max", 5))
		var urow = _row(uv, 8)
		var left = VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		urow.add_child(left)
		left.add_child(UITheme.label(String(info.get("name", upg_key)) + "  Lv " + str(lvl) + " / " + str(max_lvl), 14, UITheme.TEXT))
		left.add_child(_muted(String(info.get("desc", ""))))
		var pips = HBoxContainer.new()
		pips.add_theme_constant_override("separation", 3)
		left.add_child(pips)
		for pi in range(max_lvl):
			var pr = ColorRect.new()
			pr.custom_minimum_size = Vector2(22, 8)
			pr.color = UITheme.SAFFRON if pi < lvl else Color(0.22, 0.24, 0.28)
			pips.add_child(pr)
		var cost = Career.get_upgrade_cost(_garage_bus_id, upg_key)
		var btxt = "MAXED" if lvl >= max_lvl else "Upgrade (" + inr(cost) + ")"
		var ubtn = UITheme.btn(btxt, Callable(self, "_on_buy_upgrade").bind(_garage_bus_id, upg_key), "gold" if lvl < max_lvl else "ghost", Vector2(170, 38), 12)
		ubtn.disabled = lvl >= max_lvl
		urow.add_child(ubtn)

	# Sell
	var sell_card = _card("Sell Bus")
	var selv = _card_vbox(sell_card)
	_content_vbox.add_child(sell_card)
	var sell_value = _estimate_sell_value(_garage_bus_id)
	selv.add_child(_muted("Sell 1 unit for approx " + inr(sell_value) + " (65% value adjusted by condition). You must keep at least one bus."))
	var sell_label = "Confirm Sell? Click again" if _sell_armed else "Sell 1 Unit"
	var sell_btn = UITheme.btn(sell_label, Callable(self, "_on_sell_bus").bind(_garage_bus_id), "danger" if _sell_armed else "ghost", Vector2(240, 40), 14)
	selv.add_child(sell_btn)

	# Drivers
	_rebuild_driver_section()

func _estimate_sell_value(bus_id: String) -> float:
	if not Career.owned_buses.has(bus_id):
		return 0.0
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	var st: Dictionary = Career.owned_buses[bus_id]
	return float(spec.get("price", 0.0)) * 0.65 * (0.55 + 0.45 * float(st.get("condition", 100.0)) / 100.0)

func _on_garage_bus_selected(bus_id: String) -> void:
	_garage_bus_id = bus_id
	_sell_armed = false
	var liv = Career.get_bus_livery(bus_id)
	if _showcase != null:
		_showcase.show_bus(bus_id, liv)
	_rebuild_content()

func _on_set_career_bus(bus_id: String) -> void:
	Career.select_bus(bus_id)
	_flash_msg("Career bus set to " + _get_bus_name(bus_id), true)
	_rebuild_content()

func _on_repair_bus(bus_id: String) -> void:
	var res: Dictionary = Career.repair_bus(bus_id)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_rebuild_content()

func _on_refuel_bus(bus_id: String) -> void:
	var res: Dictionary = Career.refuel_bus(bus_id)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_rebuild_content()

func _on_set_livery(bus_id: String, idx: int) -> void:
	Career.set_bus_livery(bus_id, idx)
	if _showcase != null:
		_showcase.show_bus(bus_id, idx)
	_flash_msg("Livery applied.", true)
	_rebuild_content()

func _on_buy_upgrade(bus_id: String, upg_id: String) -> void:
	var res: Dictionary = Career.buy_upgrade(bus_id, upg_id)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_rebuild_content()

func _on_sell_bus(bus_id: String) -> void:
	if not _sell_armed:
		_sell_armed = true
		_sell_arm_timer = 5.0
		_flash_msg("Click Sell again within 5 seconds to confirm.", false)
		_rebuild_content()
		return
	_sell_armed = false
	_sell_arm_timer = 0.0
	var res: Dictionary = Career.sell_bus(bus_id)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_garage_bus_id = Career.get_selected_bus_id()
	_rebuild_content()

# ---------------------- DRIVERS (inside Garage) ----------------------

func _rebuild_driver_section() -> void:
	var drv_card = _card("Company Drivers — Hire & Assign")
	var dv = _card_vbox(drv_card)
	_content_vbox.add_child(drv_card)
	dv.add_child(_muted("Hired drivers earn money for you when assigned to an owned bus and an unlocked route."))

	var hired: Array = Career.drivers_hired
	if hired.is_empty():
		dv.add_child(UITheme.label("No drivers hired yet.", 13, UITheme.MUTED))
	for d in hired:
		var dd: Dictionary = d
		var d_id = int(dd.get("id", 0))
		var d_box = VBoxContainer.new()
		d_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dv.add_child(d_box)
		var dname = String(dd.get("name", "Driver"))
		var skill = int(float(dd.get("skill", 0.0)) * 100.0)
		var wage = int(float(dd.get("wage", 0.0)))
		d_box.add_child(UITheme.label(dname + "  •  Skill " + str(skill) + "%  •  Wage ₹" + str(wage) + "/shift", 13, UITheme.TEXT))

		var cur_bus = String(dd.get("bus_id", ""))
		var cur_route = String(dd.get("route_id", ""))
		var assign_txt = "Standby"
		if cur_bus != "" and cur_route != "":
			assign_txt = _get_bus_name(cur_bus) + " on " + _get_route_name(cur_route)
		d_box.add_child(UITheme.label("Current: " + assign_txt, 12, UITheme.MUTED))

		var ctrl = _row(d_box, 6)
		var bus_opt = OptionButton.new()
		bus_opt.custom_minimum_size = Vector2(170, 32)
		bus_opt.add_item("Select Bus", 0)
		for bid in Career.owned_buses.keys():
			var bid_s = String(bid)
			bus_opt.add_item(_get_bus_name(bid_s), bus_opt.item_count)
			bus_opt.set_item_metadata(bus_opt.item_count - 1, bid_s)
		# select current bus if matching
		if cur_bus != "":
			for i in range(bus_opt.item_count):
				if str(bus_opt.get_item_metadata(i)) == cur_bus:
					bus_opt.select(i)
					break
		ctrl.add_child(bus_opt)

		var route_opt = OptionButton.new()
		route_opt.custom_minimum_size = Vector2(170, 32)
		route_opt.add_item("Select Route", 0)
		for r in RouteCatalog.get_all():
			var rid = String(r.get("id", ""))
			if Career.is_route_unlocked(rid):
				route_opt.add_item(String(r.get("name", rid)), route_opt.item_count)
				route_opt.set_item_metadata(route_opt.item_count - 1, rid)
		if cur_route != "":
			for i2 in range(route_opt.item_count):
				if str(route_opt.get_item_metadata(i2)) == cur_route:
					route_opt.select(i2)
					break
		ctrl.add_child(route_opt)

		var assign_btn = UITheme.btn("Assign", Callable(self, "_on_assign_driver").bind(d_id, bus_opt, route_opt), "success", Vector2(70, 32), 12)
		ctrl.add_child(assign_btn)
		var un_btn = UITheme.btn("Unassign", Callable(self, "_on_unassign_driver").bind(d_id), "ghost", Vector2(90, 32), 12)
		ctrl.add_child(un_btn)
		var dis_btn = UITheme.btn("Dismiss", Callable(self, "_on_dismiss_driver").bind(d_id), "danger", Vector2(80, 32), 12)
		ctrl.add_child(dis_btn)

	# Hiring candidates
	dv.add_child(UITheme.sep())
	dv.add_child(UITheme.label("Available Drivers to Hire (Signing bonus ₹8,000):", 14, UITheme.GOLD))
	var cands: Array = Career.get_driver_candidates()
	if cands.is_empty():
		dv.add_child(UITheme.label("All local drivers hired!", 13, UITheme.GREEN_BRIGHT))
	for c in cands:
		var cd: Dictionary = c
		var hrow = _row(dv, 8)
		var info_txt = String(cd.get("name", "")) + " — Skill " + str(int(float(cd.get("skill", 0.0)) * 100.0)) + "% — Wage ₹" + str(int(float(cd.get("wage", 0)))) + "/shift"
		var lbl = UITheme.label(info_txt, 13, UITheme.TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hrow.add_child(lbl)
		hrow.add_child(UITheme.btn("Hire (₹8,000)", Callable(self, "_on_hire_candidate").bind(int(cd.get("index", -1))), "primary", Vector2(130, 32), 12))

func _on_assign_driver(driver_id: int, bus_opt: OptionButton, route_opt: OptionButton) -> void:
	var bus_id = ""
	var route_id = ""
	if bus_opt.selected >= 0 and bus_opt.get_item_metadata(bus_opt.selected) != null:
		var bm = bus_opt.get_item_metadata(bus_opt.selected)
		if bm is String:
			bus_id = String(bm)
	if route_opt.selected >= 0 and route_opt.get_item_metadata(route_opt.selected) != null:
		var rm = route_opt.get_item_metadata(route_opt.selected)
		if rm is String:
			route_id = String(rm)
	if bus_id == "" or route_id == "":
		_flash_msg("Choose both a bus and a route to assign.", false)
		return
	var res: Dictionary = Career.assign_driver(driver_id, bus_id, route_id)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_rebuild_content()

func _on_unassign_driver(driver_id: int) -> void:
	var res: Dictionary = Career.assign_driver(driver_id, "", "")
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_rebuild_content()

func _on_dismiss_driver(driver_id: int) -> void:
	var res: Dictionary = Career.dismiss_driver(driver_id)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_rebuild_content()

func _on_hire_candidate(index: int) -> void:
	var res: Dictionary = Career.hire_candidate(index)
	_flash_msg(String(res.get("msg", "")), bool(res.get("ok", false)))
	_rebuild_content()

# ---------------------- SETTINGS TAB ----------------------

func _add_setting_slider(parent: VBoxContainer, title: String, key: String, min_v: float, max_v: float, step: float, fmt: String) -> void:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var lbl = UITheme.label(title, 13, UITheme.TEXT)
	lbl.custom_minimum_size = Vector2(170, 0)
	row.add_child(lbl)
	var sl = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step
	sl.value = float(Game.settings.get(key, min_v))
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(120, 24)
	row.add_child(sl)
	var v_lbl = UITheme.label(fmt % float(Game.settings.get(key, min_v)), 12, UITheme.MUTED)
	v_lbl.custom_minimum_size = Vector2(50, 0)
	v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v_lbl)
	sl.value_changed.connect(func(val: float):
		Game.settings[key] = val
		v_lbl.text = fmt % val
		_apply_audio_or_graphics(key)
		Game.save_settings()
	)

func _apply_audio_or_graphics(key: String) -> void:
	if key in ["traffic_density", "vegetation", "draw_distance", "shadows"]:
		Game.apply_graphics_settings()
		Game.settings_changed.emit()
	elif key in ["master_volume", "engine_volume", "sfx_volume", "music_volume"]:
		Game.settings_changed.emit()
		var snd = get_node_or_null("/root/Sound")
		if snd != null and snd.has_method("apply_volumes"):
			snd.call("apply_volumes")
		else:
			_apply_volume_fallback(key)

func _apply_volume_fallback(key: String) -> void:
	var master_bus = AudioServer.get_bus_index("Master")
	if master_bus >= 0 and key == "master_volume":
		AudioServer.set_bus_volume_db(master_bus, linear_to_db(maxf(0.001, float(Game.settings.get("master_volume", 0.85)))))

func _add_setting_check(parent: VBoxContainer, label_text: String, key: String) -> void:
	var cb = CheckBox.new()
	cb.text = label_text
	cb.button_pressed = bool(Game.settings.get(key, false))
	cb.add_theme_font_override("font", UITheme.font())
	cb.add_theme_font_size_override("font_size", 13)
	parent.add_child(cb)
	cb.toggled.connect(func(on: bool):
		Game.settings[key] = on
		Game.apply_graphics_settings()
		Game.save_settings()
		Game.settings_changed.emit()
	)

func _on_apply_preset(preset: String) -> void:
	Game.apply_preset(preset)
	_flash_msg("Graphics preset applied: " + preset, true)
	_rebuild_settings_tab()

func _on_toggle_transmission() -> void:
	var cur = String(Game.settings.get("transmission", "auto"))
	Game.settings["transmission"] = "manual" if cur == "auto" else "auto"
	Game.save_settings()
	Game.settings_changed.emit()
	_rebuild_settings_tab()

func _on_test_sound() -> void:
	var snd = get_node_or_null("/root/Sound")
	if snd != null and snd.has_method("play_sfx"):
		snd.call("play_sfx", "horn", 0.0)
		var t = get_tree().create_timer(0.55)
		t.timeout.connect(func():
			if is_instance_valid(snd) and snd.has_method("play_sfx"):
				snd.call("play_sfx", "ticket_punch", -2.0)
		)
	_flash_msg("Playing test sounds (horn + ticket)...", true)

func _on_start_rebind(action: String) -> void:
	_listening_action = action
	_rebuild_settings_tab()

func _rebuild_settings_tab() -> void:
	_clear_content()
	_build_settings_cards()

func _build_settings_cards() -> void:
	# Graphics
	var gfx = _card("Graphics")
	var gv = _card_vbox(gfx)
	_content_vbox.add_child(gfx)
	var preset_row = _row(gv, 8)
	for preset in ["Low", "Medium", "High", "Ultra"]:
		var active = (String(Game.settings.get("graphics_preset", "Medium")) == preset)
		preset_row.add_child(UITheme.btn(preset, Callable(self, "_on_apply_preset").bind(preset), "tab_active" if active else "ghost", Vector2(80, 34), 14))
	gv.add_child(UITheme.label("Applied immediately in game.", 11, UITheme.MUTED))
	_add_setting_slider(gv, "Traffic Density", "traffic_density", 0.3, 2.0, 0.05, "%.2f")
	_add_setting_slider(gv, "Vegetation Density", "vegetation", 0.2, 1.5, 0.05, "%.2f")
	_add_setting_slider(gv, "Draw Distance", "draw_distance", 0.5, 1.6, 0.05, "%.2f")
	_add_setting_check(gv, "Shadows Enabled", "shadows")

	# Audio
	var aud = _card("Audio")
	var av = _card_vbox(aud)
	_content_vbox.add_child(aud)
	_add_setting_slider(av, "Master Volume", "master_volume", 0.0, 1.0, 0.01, "%.2f")
	_add_setting_slider(av, "Engine Volume", "engine_volume", 0.0, 1.0, 0.01, "%.2f")
	_add_setting_slider(av, "SFX Volume", "sfx_volume", 0.0, 1.0, 0.01, "%.2f")
	_add_setting_slider(av, "Music Volume", "music_volume", 0.0, 1.0, 0.01, "%.2f")
	av.add_child(UITheme.btn("Test Sound (Horn + Ticket)", Callable(self, "_on_test_sound"), "ghost", Vector2(260, 34), 13))

	# Gameplay & controls
	var game = _card("Gameplay & Controls")
	var gv2 = _card_vbox(game)
	_content_vbox.add_child(game)
	var tr = String(Game.settings.get("transmission", "auto"))
	gv2.add_child(UITheme.btn("Transmission: " + ("Auto" if tr == "auto" else "Manual"), Callable(self, "_on_toggle_transmission"), "ghost", Vector2(240, 34), 13))
	_add_setting_slider(gv2, "Steering Sensitivity", "steer_sensitivity", 0.5, 2.0, 0.05, "%.2f")
	_add_setting_slider(gv2, "Camera Sensitivity", "camera_sensitivity", 0.4, 2.0, 0.05, "%.2f")
	_add_setting_check(gv2, "Use km/h (unchecked = mph)", "units_kmh")
	_add_setting_check(gv2, "Hindi Signs", "hindi_signs")
	_add_setting_check(gv2, "Auto-Conductor Assist (auto tickets at stops)", "auto_conductor")

	gv2.add_child(UITheme.sep())
	gv2.add_child(UITheme.label("Key Bindings", 15, UITheme.GOLD))
	if _listening_action != "":
		gv2.add_child(UITheme.label("Listening for key: " + _listening_action + " (Esc cancels)", 12, UITheme.SAFFRON))
	for item in Game.REBINDABLE:
		var action = String(item[0])
		var label_txt = String(item[1])
		var kr = _row(gv2, 8)
		var lbl = UITheme.label(label_txt, 13, UITheme.TEXT)
		lbl.custom_minimum_size = Vector2(180, 0)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kr.add_child(lbl)
		var btxt = "Press any key..." if (_listening_action == action) else Game.key_name_for_action(action)
		kr.add_child(UITheme.btn(btxt, Callable(self, "_on_start_rebind").bind(action), "primary" if _listening_action == action else "ghost", Vector2(170, 32), 13))
	gv2.add_child(UITheme.btn("Reset Controls to Default", Callable(self, "_on_reset_controls"), "ghost", Vector2(240, 34), 13))

	# Data / Reset
	var data = _card("Save & Reset")
	var dvb = _card_vbox(data)
	_content_vbox.add_child(data)
	dvb.add_child(UITheme.btn("Save Career Now", Callable(self, "_on_save_career_manual"), "success", Vector2(200, 36), 13))
	var rlabel = "Really erase career? Click to confirm" if _reset_armed else "Reset Career (Click to arm)"
	dvb.add_child(UITheme.btn(rlabel, Callable(self, "_on_reset_career"), "danger" if _reset_armed else "ghost", Vector2(320, 40), 13))

func _on_reset_controls() -> void:
	Game.reset_keybinds()
	_listening_action = ""
	_flash_msg("Controls reset to defaults.", true)
	_rebuild_settings_tab()

func _on_save_career_manual() -> void:
	Career.save_game()
	_flash_msg("Career saved.", true)

func _on_reset_career() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_arm_timer = 6.0
		_flash_msg("Click again to permanently erase career progress.", false)
		_rebuild_settings_tab()
		return
	_reset_armed = false
	_reset_arm_timer = 0.0
	Career.reset_career()
	_init_default_selection()
	_flash_msg("Career reset to factory defaults.", true)
	_rebuild_content()

# ---------------------- EXIT & SUN UPDATES ----------------------

func _on_exit_pressed() -> void:
	if _exit_dialog != null and is_instance_valid(_exit_dialog):
		_exit_dialog.popup_centered(Vector2i(440, 160))
		return
	var dlg = ConfirmationDialog.new()
	dlg.theme = UITheme.make_theme()
	dlg.title = "Exit Game"
	dlg.dialog_text = "Save career and exit Indian Bus Simulator?"
	dlg.ok_button_text = "Exit"
	dlg.cancel_button_text = "Stay"
	_exit_dialog = dlg
	_root.add_child(dlg)
	dlg.confirmed.connect(func():
		Career.save_game()
		Game.quit_game()
	)
	dlg.canceled.connect(func():
		dlg.queue_free()
	)
	dlg.tree_exited.connect(func():
		if _exit_dialog == dlg:
			_exit_dialog = null
	)
	dlg.popup_centered(Vector2i(440, 160))

func _stretch_buttons(container: Node) -> void:
	for c in container.get_children():
		if c is Button:
			var b = c as Button
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

