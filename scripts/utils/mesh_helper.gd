extends RefCounted

## Shared procedural geometry, material cache and Devanagari-capable font helpers.

static var _mat_cache: Dictionary = {}
static var _font_cache: Font = null

static func get_font() -> Font:
	if _font_cache == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Nirmala UI", "Segoe UI", "Mangal", "Kokila", "Noto Sans Devanagari", "Arial"])
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font_cache = sf
	return _font_cache

static func mat(color: Color, roughness: float = 0.7, metallic: float = 0.0, emission: Color = Color(0, 0, 0, 0), emission_energy: float = 1.5, transparent: bool = false) -> StandardMaterial3D:
	var key := "%s|%.3f|%.3f|%s|%.2f|%s" % [color.to_html(true), roughness, metallic, emission.to_html(true), emission_energy, str(transparent)]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := make_mat(color, roughness, metallic, emission, emission_energy, transparent)
	_mat_cache[key] = m
	return m

## Non-cached material — use for per-vehicle lights, brake lamps, indicators, wipers, etc.
static func make_mat(color: Color, roughness: float = 0.7, metallic: float = 0.0, emission: Color = Color(0, 0, 0, 0), emission_energy: float = 1.5, transparent: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if transparent or color.a < 0.985:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission.r + emission.g + emission.b > 0.001:
		m.emission_enabled = true
		m.emission = Color(emission.r, emission.g, emission.b)
		m.emission_energy_multiplier = emission_energy
	return m

static func unshaded_mat(color: Color, emission_energy: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = false
	if color.a < 0.985:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func cyl(parent: Node3D, r_top: float, r_bot: float, height: float, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func sphere(parent: Node3D, radius: float, pos: Vector3, material: Material, scl: Vector3 = Vector3.ONE, shadows: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = material
	mi.position = pos
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func torus(parent: Node3D, inner_r: float, outer_r: float, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO, shadows: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = 20
	tm.ring_segments = 10
	mi.mesh = tm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func static_box(parent: Node, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	return sb

static func static_cyl(parent: Node, radius: float, height: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb

static func label3d(parent: Node3D, text: String, pos: Vector3, font_size: int = 48, color: Color = Color.WHITE, outline: Color = Color(0, 0, 0, 1), rot_deg: Vector3 = Vector3.ZERO, pixel_size: float = 0.01, billboard: bool = false, outline_size: int = 8) -> Label3D:
	var l := Label3D.new()
	l.font = get_font()
	l.text = text
	l.font_size = font_size
	l.modulate = color
	l.outline_modulate = outline
	l.outline_size = outline_size
	l.pixel_size = pixel_size
	l.position = pos
	l.rotation_degrees = rot_deg
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	l.shaded = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(l)
	return l

## Creates a double-sided sign board with backing panel, border and crisp text facing +Z local.
static func sign_board(parent: Node3D, pos: Vector3, rot_y_deg: float, size_m: Vector2, text: String, bg: Color, fg: Color, font_px: int = 48, border_color: Color = Color(0.95, 0.95, 0.95)) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees = Vector3(0, rot_y_deg, 0)
	parent.add_child(root)
	var backing_mat := mat(bg, 0.45, 0.05)
	box(root, Vector3(size_m.x + 0.08, size_m.y + 0.08, 0.08), Vector3.ZERO, mat(border_color, 0.5), Vector3.ZERO, false)
	box(root, Vector3(size_m.x, size_m.y, 0.10), Vector3(0, 0, 0.01), backing_mat, Vector3.ZERO, false)
	label3d(root, text, Vector3(0, 0, 0.07), font_px, fg, Color(0, 0, 0, 0.0), Vector3.ZERO, size_m.y * 0.72 / maxf(1.0, float(font_px)), false, 0)
	# Scale label text to fit width nicely: adjust pixel_size from measured width
	var l: Label3D = root.get_child(root.get_child_count() - 1)
	var w: float = l.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x * l.pixel_size
	if w > size_m.x * 0.9:
		l.pixel_size = l.pixel_size * (size_m.x * 0.9) / w
	return root

static func make_multimesh(parent: Node3D, mesh: Mesh, material: Material, transforms: Array, cast_shadows: bool = false, visibility_end: float = 0.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if visibility_end > 0.0:
		mmi.visibility_range_end = visibility_end
	parent.add_child(mmi)
	return mmi
