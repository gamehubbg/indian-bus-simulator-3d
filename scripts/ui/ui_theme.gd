extends RefCounted

## Cohesive Indian simulator UI theme — saffron, white & India-green accents on deep indigo glass.

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")

const SAFFRON := Color(1.0, 0.60, 0.20)
const SAFFRON_DEEP := Color(0.93, 0.45, 0.08)
const GREEN := Color(0.09, 0.58, 0.24)
const GREEN_BRIGHT := Color(0.18, 0.80, 0.34)
const GOLD := Color(1.0, 0.78, 0.25)
const BG_DARK := Color(0.045, 0.065, 0.11, 0.90)
const PANEL := Color(0.085, 0.11, 0.18, 0.94)
const PANEL_LIGHT := Color(0.14, 0.18, 0.28, 0.95)
const CARD := Color(0.115, 0.145, 0.22, 0.96)
const TEXT := Color(0.95, 0.96, 0.98)
const MUTED := Color(0.68, 0.74, 0.82)
const DANGER := Color(0.90, 0.22, 0.20)
const BORDER := Color(1.0, 0.60, 0.20, 0.42)
const CYAN := Color(0.32, 0.80, 0.95)

static func font() -> Font:
	return MeshHelper.get_font()

static func style_box(bg: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0, radius: int = 10, pad_h: int = 14, pad_v: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 17

	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.35))

	t.set_stylebox("normal", "Button", style_box(PANEL_LIGHT, Color(0.30, 0.38, 0.52, 0.8), 1, 9, 14, 9))
	t.set_stylebox("hover", "Button", style_box(Color(0.20, 0.26, 0.38, 0.98), SAFFRON, 2, 9, 14, 9))
	t.set_stylebox("pressed", "Button", style_box(SAFFRON, GOLD, 2, 9, 14, 9))
	t.set_stylebox("disabled", "Button", style_box(Color(0.10, 0.12, 0.16, 0.8), Color(0.25, 0.28, 0.32), 1, 9, 14, 9))
	t.set_stylebox("focus", "Button", style_box(Color(0, 0, 0, 0), Color(1.0, 0.78, 0.25, 0.85), 2, 9, 14, 9))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.94, 0.82))
	t.set_color("font_pressed_color", "Button", Color(0.09, 0.07, 0.05))
	t.set_color("font_disabled_color", "Button", Color(0.48, 0.52, 0.58))

	t.set_stylebox("panel", "PanelContainer", style_box(PANEL, BORDER, 1, 12, 16, 14))
	t.set_stylebox("panel", "Panel", style_box(PANEL, BORDER, 1, 12, 12, 12))

	t.set_stylebox("background", "ProgressBar", style_box(Color(0.05, 0.07, 0.11, 0.95), Color(0.24, 0.30, 0.40), 1, 6, 0, 0))
	t.set_stylebox("fill", "ProgressBar", style_box(SAFFRON, Color(0, 0, 0, 0), 0, 6, 0, 0))

	t.set_stylebox("normal", "LineEdit", style_box(Color(0.06, 0.08, 0.13, 0.95), Color(0.32, 0.40, 0.52), 1, 8, 10, 7))
	t.set_stylebox("focus", "LineEdit", style_box(Color(0.07, 0.09, 0.15, 1.0), SAFFRON, 2, 8, 10, 7))
	t.set_color("font_color", "LineEdit", TEXT)

	t.set_stylebox("slider", "HSlider", style_box(Color(0.08, 0.11, 0.18), Color(0.25, 0.32, 0.44), 1, 4, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", style_box(SAFFRON, Color(0, 0, 0, 0), 0, 4, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", style_box(GOLD, Color(0, 0, 0, 0), 0, 4, 0, 3))

	t.set_stylebox("panel", "PopupMenu", style_box(PANEL, BORDER, 1, 8, 8, 8))
	t.set_stylebox("hover", "PopupMenu", style_box(Color(0.22, 0.28, 0.40), SAFFRON, 1, 6, 8, 4))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", GOLD)

	t.set_stylebox("normal", "OptionButton", style_box(PANEL_LIGHT, Color(0.32, 0.40, 0.52), 1, 8, 12, 7))
	t.set_stylebox("hover", "OptionButton", style_box(Color(0.20, 0.26, 0.38), SAFFRON, 2, 8, 12, 7))
	t.set_stylebox("pressed", "OptionButton", style_box(SAFFRON, GOLD, 1, 8, 12, 7))
	t.set_stylebox("focus", "OptionButton", style_box(Color(0, 0, 0, 0), GOLD, 2, 8, 12, 7))
	t.set_color("font_color", "OptionButton", TEXT)

	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", GOLD)

	return t

static func btn(text: String, callback: Callable = Callable(), kind: String = "normal", min_size: Vector2 = Vector2(0, 44), font_size: int = 17) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_override("font", font())
	b.add_theme_font_size_override("font_size", font_size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_ALL

	var normal_bg := PANEL_LIGHT
	var normal_border := Color(0.30, 0.38, 0.52, 0.8)
	var font_col := TEXT
	match kind:
		"primary":
			normal_bg = SAFFRON
			normal_border = GOLD
			font_col = Color(0.11, 0.07, 0.03)
		"success":
			normal_bg = Color(0.10, 0.56, 0.24)
			normal_border = Color(0.30, 0.88, 0.45)
			font_col = Color(0.98, 1.0, 0.98)
		"danger":
			normal_bg = Color(0.70, 0.14, 0.14)
			normal_border = Color(1.0, 0.42, 0.36)
			font_col = Color(1, 0.96, 0.96)
		"gold":
			normal_bg = Color(0.78, 0.55, 0.10)
			normal_border = GOLD
			font_col = Color(0.10, 0.07, 0.02)
		"ghost":
			normal_bg = Color(0.08, 0.11, 0.17, 0.72)
			normal_border = Color(0.30, 0.38, 0.50, 0.6)
		"tab_active":
			normal_bg = Color(0.98, 0.55, 0.12)
			normal_border = GOLD
			font_col = Color(0.10, 0.06, 0.02)

	b.add_theme_stylebox_override("normal", style_box(normal_bg, normal_border, 1, 9, 14, 8))
	b.add_theme_stylebox_override("hover", style_box(normal_bg.lightened(0.10) if kind != "ghost" else Color(0.16, 0.21, 0.31, 0.95), SAFFRON, 2, 9, 14, 8))
	b.add_theme_stylebox_override("pressed", style_box(SAFFRON, GOLD, 2, 9, 14, 8))
	b.add_theme_stylebox_override("disabled", style_box(Color(0.10, 0.12, 0.16, 0.75), Color(0.22, 0.26, 0.30), 1, 9, 14, 8))
	b.add_theme_stylebox_override("focus", style_box(Color(0, 0, 0, 0), GOLD, 2, 9, 14, 8))
	b.add_theme_color_override("font_color", font_col)
	b.add_theme_color_override("font_hover_color", font_col if kind in ["primary", "success", "danger", "gold", "tab_active"] else Color(1.0, 0.93, 0.80))
	b.add_theme_color_override("font_pressed_color", Color(0.1, 0.06, 0.02))
	b.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.60))

	if callback.is_valid():
		b.pressed.connect(func():
			_play_click()
			callback.call()
		)
	else:
		b.pressed.connect(_play_click)
	return b

static func _play_click() -> void:
	# Use Engine's main loop root to find Sound autoload safely
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var s := tree.root.get_node_or_null("Sound")
		if s != null and s.has_method("play_sfx"):
			s.play_sfx("ui_click", -8.0)

static func panel(bg: Color = PANEL, border: Color = BORDER, radius: int = 12, pad: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style_box(bg, border, 1, radius, pad, pad))
	return p

static func label(text: String, size: int = 17, color: Color = TEXT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, autowrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	if autowrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func bar(value: float, fill: Color = SAFFRON, min_size_y: float = 12.0, max_val: float = 100.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.min_value = 0.0
	p.max_value = max_val
	p.value = clampf(value, 0.0, max_val)
	p.show_percentage = false
	p.custom_minimum_size = Vector2(80, min_size_y)
	p.add_theme_stylebox_override("background", style_box(Color(0.04, 0.06, 0.10, 0.9), Color(0.25, 0.30, 0.40, 0.7), 1, 5, 0, 0))
	p.add_theme_stylebox_override("fill", style_box(fill, Color(0, 0, 0, 0), 0, 5, 0, 0))
	return p

static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

static func sep() -> Control:
	var r := ColorRect.new()
	r.color = Color(1.0, 0.60, 0.20, 0.28)
	r.custom_minimum_size = Vector2(0, 2)
	return r

static func spacer(h: int = 8) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
