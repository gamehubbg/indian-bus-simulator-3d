extends Node3D

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")
const TextureFactory = preload("res://scripts/utils/texture_factory.gd")
const BusCatalog = preload("res://scripts/data/bus_catalog.gd")

var bus_holder: Node3D = null
var current_bus: Node3D = null
var auto_rotate: bool = true
var _turntable_ring: MeshInstance3D = null
var _time_accum: float = 0.0

func _ready() -> void:
	_ensure_world_env()
	_build_scene()
	show_bus("tata_starbus", 0)

func _ensure_world_env() -> void:
	if get_tree() != null and get_tree().current_scene != null:
		if get_tree().current_scene.get_node_or_null("WorldEnvironment") != null:
			return
	var parent = get_parent()
	if parent != null and parent.get_node_or_null("WorldEnvironment") != null:
		return
	var we = WorldEnvironment.new()
	we.name = "ShowcaseWorldEnvironment"
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var skym = ProceduralSkyMaterial.new()
	skym.sky_top_color = Color(0.14, 0.25, 0.50)
	skym.sky_horizon_color = Color(0.66, 0.54, 0.44)
	skym.ground_bottom_color = Color(0.10, 0.10, 0.12)
	skym.ground_horizon_color = Color(0.35, 0.30, 0.28)
	sky.sky_material = skym
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.93, 0.84)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)

func _build_scene() -> void:
	# Holder on turntable (placed so bus sits at x=3.2)
	bus_holder = Node3D.new()
	bus_holder.name = "BusHolder"
	bus_holder.position = Vector3(3.2, 0.0, 0.0)
	add_child(bus_holder)

	# Large dark slate ground plane
	var ground_mat = MeshHelper.mat(Color(0.08, 0.10, 0.12, 1.0), 0.92, 0.02)
	var ground = MeshInstance3D.new()
	var gm = PlaneMesh.new()
	gm.size = Vector2(260.0, 260.0)
	ground.mesh = gm
	ground.material_override = ground_mat
	ground.position = Vector3(0, -0.24, 0)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	# Asphalt depot yard around platform (top just below platform top y=0)
	var yard_mat = TextureFactory.road_material("asphalt", 2)
	var yard = MeshInstance3D.new()
	var ym = BoxMesh.new()
	ym.size = Vector3(46.0, 0.1, 32.0)
	yard.mesh = ym
	yard.material_override = yard_mat
	yard.position = Vector3(3.2, -0.08, -1.0)
	yard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(yard)

	# Turntable disc / platform with top surface at y = 0.0
	var platform_mat = MeshHelper.mat(Color(0.15, 0.16, 0.19, 1.0), 0.35, 0.08)
	MeshHelper.cyl(self, 6.2, 6.5, 0.22, Vector3(3.2, -0.11, 0.0), platform_mat, Vector3.ZERO, 32, false)
	var cap_mat = MeshHelper.mat(Color(0.20, 0.22, 0.26, 1.0), 0.24, 0.14)
	MeshHelper.cyl(self, 5.85, 5.85, 0.02, Vector3(3.2, -0.01, 0.0), cap_mat, Vector3.ZERO, 32, false)

	# Saffron, white & green concentric rings flush on platform top
	_turntable_ring = MeshHelper.torus(self, 5.76, 5.92, Vector3(3.2, 0.0, 0.0), MeshHelper.make_mat(Color(1.0, 0.60, 0.20), 0.4, 0.2, Color(1.0, 0.45, 0.1), 0.5), Vector3.ZERO, false)
	MeshHelper.torus(self, 5.26, 5.38, Vector3(3.2, 0.0, 0.0), MeshHelper.mat(Color(0.95, 0.95, 0.95), 0.4, 0.1), Vector3.ZERO, false)
	MeshHelper.torus(self, 4.88, 5.00, Vector3(3.2, 0.0, 0.0), MeshHelper.mat(Color(0.12, 0.55, 0.24), 0.4, 0.1), Vector3.ZERO, false)

	# Center emblem disc
	MeshHelper.cyl(self, 1.3, 1.3, 0.01, Vector3(3.2, -0.003, 0.0), MeshHelper.mat(Color(0.10, 0.12, 0.18), 0.5, 0.2), Vector3.ZERO, 24, false)

	# Road strip curving behind platform
	var road_mat = TextureFactory.road_material("highway", 4)
	var road = MeshInstance3D.new()
	var rm = BoxMesh.new()
	rm.size = Vector3(90.0, 0.06, 14.0)
	road.mesh = rm
	road.material_override = road_mat
	road.position = Vector3(3.2, -0.16, -17.5)
	road.rotation_degrees = Vector3(0, 8.0, 0)
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road)
	# Second angled segment for curved road feel
	var road2 = MeshInstance3D.new()
	var rm2 = BoxMesh.new()
	rm2.size = Vector3(55.0, 0.06, 14.0)
	road2.mesh = rm2
	road2.material_override = road_mat
	road2.position = Vector3(24.0, -0.16, -23.0)
	road2.rotation_degrees = Vector3(0, 26.0, 0)
	road2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road2)

	_build_terminal()
	_build_decor()
	_build_lights()

func _build_terminal() -> void:
	var base_pos = Vector3(3.2, 0.0, -27.0)
	var bmat = MeshHelper.mat(Color(0.12, 0.13, 0.17, 1.0), 0.85, 0.02)
	MeshHelper.box(self, Vector3(46.0, 8.0, 4.0), base_pos + Vector3(0, 4.0, 0), bmat, Vector3.ZERO, true)
	MeshHelper.box(self, Vector3(48.0, 0.5, 6.0), base_pos + Vector3(0, 8.2, 1.2), MeshHelper.mat(Color(0.18, 0.19, 0.24), 0.7, 0.05), Vector3.ZERO, true)
	MeshHelper.box(self, Vector3(48.0, 0.25, 0.3), base_pos + Vector3(0, 7.9, 4.2), MeshHelper.mat(Color(1.0, 0.55, 0.15), 0.5, 0.1, Color(1.0, 0.4, 0.1), 0.3), Vector3.ZERO, false)

	var pmat = MeshHelper.mat(Color(0.28, 0.30, 0.35), 0.6, 0.1)
	for i in range(7):
		var px = -18.0 + float(i) * 6.0
		MeshHelper.cyl(self, 0.28, 0.32, 7.8, base_pos + Vector3(px, 3.9, 3.8), pmat, Vector3.ZERO, 10, true)

	var win_mat = MeshHelper.mat(Color(1.0, 0.86, 0.55), 0.2, 0.0, Color(1.0, 0.78, 0.45), 1.8)
	for row in range(2):
		for col in range(12):
			var wx = -16.5 + float(col) * 3.0
			var wy = 4.0 + float(row) * 2.0
			MeshHelper.box(self, Vector3(1.8, 1.0, 0.08), base_pos + Vector3(wx, wy, 2.05), win_mat, Vector3.ZERO, false)

	MeshHelper.box(self, Vector3(10.0, 5.5, 6.0), base_pos + Vector3(-28.0, 2.75, 2.0), bmat, Vector3.ZERO, true)
	MeshHelper.box(self, Vector3(10.0, 5.5, 6.0), base_pos + Vector3(28.0, 2.75, 2.0), bmat, Vector3.ZERO, true)

	MeshHelper.sign_board(self, base_pos + Vector3(0, 6.4, 4.35), 0.0, Vector2(11.0, 1.3), "BHARAT BUS TERMINAL", Color(0.06, 0.10, 0.18), Color(1.0, 0.92, 0.72), 52, Color(1.0, 0.6, 0.2))
	MeshHelper.sign_board(self, base_pos + Vector3(0, 4.95, 4.35), 0.0, Vector2(8.0, 0.9), "भारत बस टर्मिनल", Color(0.08, 0.18, 0.10), Color(0.95, 1.0, 0.95), 44, Color(0.2, 0.7, 0.3))

	# Booking office hut to the left
	MeshHelper.box(self, Vector3(6.0, 3.6, 4.5), Vector3(-12.0, 1.7, -9.0), MeshHelper.mat(Color(0.22, 0.20, 0.18), 0.8), Vector3.ZERO, true)
	MeshHelper.box(self, Vector3(6.4, 0.2, 5.0), Vector3(-12.0, 3.6, -9.0), MeshHelper.mat(Color(0.35, 0.22, 0.12), 0.7), Vector3.ZERO, true)
	MeshHelper.sign_board(self, Vector3(-12.0, 2.8, -6.7), 0.0, Vector2(3.4, 0.6), "BOOKING OFFICE", Color(0.12, 0.22, 0.38), Color(1.0, 0.95, 0.85), 34, Color(0.9, 0.9, 0.9))

func _build_decor() -> void:
	_build_flag_pole(Vector3(-3.5, 0.0, -3.5))
	_build_flag_pole(Vector3(10.5, 0.0, -3.5))
	_build_bunting(Vector3(-10.0, 5.2, -9.5), Vector3(16.5, 5.2, -9.5), 18)

	_build_tree(Vector3(-18.0, -0.22, -6.0), 1.0)
	_build_tree(Vector3(-23.0, -0.22, 3.0), 0.85)
	_build_tree(Vector3(22.0, -0.22, -4.0), 1.1)
	_build_tree(Vector3(26.0, -0.22, 5.0), 0.9)
	_build_tree(Vector3(-13.0, -0.22, 11.0), 0.75)

	# Traffic drums along depot edge
	var drum_mat = MeshHelper.mat(Color(0.9, 0.35, 0.1), 0.6, 0.05)
	for i in range(4):
		MeshHelper.cyl(self, 0.28, 0.32, 0.7, Vector3(-3.5 + float(i) * 0.9, 0.22, 7.6), drum_mat, Vector3.ZERO, 10, false)
		MeshHelper.box(self, Vector3(0.58, 0.12, 0.6), Vector3(-3.5 + float(i) * 0.9, 0.38, 7.6), MeshHelper.mat(Color(0.95, 0.95, 0.9)), Vector3.ZERO, false)

	# Distant parked bus silhouette on back road for depth
	_build_distant_bus_prop(Vector3(-9.0, -0.12, -15.5))

func _build_flag_pole(pos: Vector3) -> void:
	var pole_mat = MeshHelper.mat(Color(0.7, 0.72, 0.76), 0.35, 0.6)
	MeshHelper.cyl(self, 0.07, 0.09, 5.5, pos + Vector3(0, 2.75, 0), pole_mat, Vector3.ZERO, 8, true)
	MeshHelper.box(self, Vector3(1.2, 0.28, 0.02), pos + Vector3(0.65, 5.0, 0), MeshHelper.mat(Color(1.0, 0.6, 0.2), 0.7), Vector3.ZERO, false)
	MeshHelper.box(self, Vector3(1.2, 0.28, 0.02), pos + Vector3(0.65, 4.72, 0), MeshHelper.mat(Color(0.96, 0.96, 0.96), 0.7), Vector3.ZERO, false)
	MeshHelper.box(self, Vector3(1.2, 0.28, 0.02), pos + Vector3(0.65, 4.44, 0), MeshHelper.mat(Color(0.1, 0.5, 0.2), 0.7), Vector3.ZERO, false)

func _build_bunting(a: Vector3, b: Vector3, count: int) -> void:
	var rope_mat = MeshHelper.mat(Color(0.35, 0.35, 0.35), 0.8)
	var mid = (a + b) * 0.5
	var length_v = a.distance_to(b)
	MeshHelper.box(self, Vector3(length_v, 0.03, 0.03), mid + Vector3(0, -0.2, 0), rope_mat, Vector3.ZERO, false)
	var colors = [Color(1.0, 0.6, 0.2), Color(0.96, 0.96, 0.96), Color(0.12, 0.55, 0.24)]
	for i in range(count):
		var t = (float(i) + 0.5) / float(count)
		var p = a.lerp(b, t)
		p.y -= 0.45 + sin(t * PI) * 0.2
		var c: Color = colors[i % 3]
		MeshHelper.box(self, Vector3(0.38, 0.45, 0.02), p, MeshHelper.mat(c, 0.7), Vector3.ZERO, false)

func _build_tree(pos: Vector3, s: float) -> void:
	var trunk_mat = MeshHelper.mat(Color(0.32, 0.22, 0.14), 0.9)
	MeshHelper.cyl(self, 0.18 * s, 0.28 * s, 2.6 * s, pos + Vector3(0, 1.3 * s, 0), trunk_mat, Vector3.ZERO, 8, true)
	var leaf_mat = MeshHelper.mat(Color(0.12, 0.42, 0.18), 0.95)
	MeshHelper.sphere(self, 1.2 * s, pos + Vector3(0, 3.2 * s, 0), leaf_mat, Vector3(1.0, 0.8, 1.0), true)
	MeshHelper.sphere(self, 0.9 * s, pos + Vector3(0.5 * s, 3.8 * s, 0.2 * s), leaf_mat, Vector3(1.0, 0.8, 1.0), true)
	MeshHelper.sphere(self, 0.85 * s, pos + Vector3(-0.45 * s, 3.7 * s, -0.2 * s), leaf_mat, Vector3(1.0, 0.8, 1.0), true)

func _build_distant_bus_prop(pos: Vector3) -> void:
	var body_mat = MeshHelper.mat(Color(0.72, 0.18, 0.16), 0.65, 0.05)
	var dark = MeshHelper.mat(Color(0.08, 0.09, 0.1), 0.8)
	MeshHelper.box(self, Vector3(2.4, 2.6, 10.0), pos + Vector3(0, 1.8, 0), body_mat, Vector3.ZERO, true)
	MeshHelper.box(self, Vector3(2.42, 0.7, 2.2), pos + Vector3(0, 2.9, 3.9), dark, Vector3.ZERO, true)
	for sx in [-1.1, 1.1]:
		for sz in [-3.2, 3.2]:
			MeshHelper.cyl(self, 0.45, 0.45, 0.28, pos + Vector3(sx, 0.45, sz), dark, Vector3(0, 0, 90), 10, false)

func _build_lights() -> void:
	# Only add DirectionalLight3D if scene does not already provide one
	var have_sun = false
	var p = get_parent()
	if p != null:
		for c in p.get_children():
			if c is DirectionalLight3D:
				have_sun = true
				break
	if not have_sun:
		var sun = DirectionalLight3D.new()
		sun.name = "SunLight"
		sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
		sun.light_color = Color(1.0, 0.90, 0.74)
		sun.light_energy = 1.35
		sun.shadow_enabled = true
		sun.shadow_bias = 0.03
		add_child(sun)

	# Two cheap unshadowed OmniLights for warm studio highlight + cool fill
	var fill = OmniLight3D.new()
	fill.name = "FillLight"
	fill.position = Vector3(-1.0, 6.0, 9.0)
	fill.light_color = Color(0.75, 0.84, 1.0)
	fill.light_energy = 0.65
	fill.omni_range = 36.0
	fill.shadow_enabled = false
	add_child(fill)

	var spot = OmniLight3D.new()
	spot.name = "ShowLight"
	spot.position = Vector3(3.2, 8.0, 2.5)
	spot.light_color = Color(1.0, 0.90, 0.74)
	spot.light_energy = 1.25
	spot.omni_range = 28.0
	spot.shadow_enabled = false
	add_child(spot)

func show_bus(bus_id: String, livery_index: int = 0) -> void:
	if bus_holder == null:
		return
	if current_bus != null and is_instance_valid(current_bus):
		bus_holder.remove_child(current_bus)
		current_bus.queue_free()
		current_bus = null
	for c in bus_holder.get_children():
		c.queue_free()

	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	var scene_path = "res://scenes/buses/indian_bus.tscn"
	if not spec.is_empty() and spec.has("scene") and String(spec["scene"]) != "":
		scene_path = String(spec["scene"])

	var inst: Node = null
	if ResourceLoader.exists(scene_path):
		var packed = load(scene_path)
		if packed != null:
			inst = packed.instantiate()
	if inst == null and ResourceLoader.exists("res://scenes/buses/indian_bus.tscn"):
		var packed_fb = load("res://scenes/buses/indian_bus.tscn")
		if packed_fb != null:
			inst = packed_fb.instantiate()

	var b: Node3D = null
	if inst != null and inst is Node3D:
		b = inst as Node3D
		# Configure before add_child so _ready builds visuals from configured fields
		if b.has_method("configure"):
			b.call("configure", bus_id, livery_index)
		bus_holder.add_child(b)
	else:
		# Fallback procedural bus if scene not available yet
		if inst != null:
			inst.queue_free()
		b = _build_fallback_bus(bus_id, livery_index, spec)
		bus_holder.add_child(b)

	current_bus = b
	# Ensure it never rolls off the turntable or steals input
	b.position = Vector3(0.0, 0.02, 0.0)
	b.rotation = Vector3(0.0, 0.55, 0.0)
	b.process_mode = Node.PROCESS_MODE_DISABLED
	b.set_physics_process(false)
	b.set_process_input(false)
	b.set_process_unhandled_input(false)
	if b is RigidBody3D:
		var rb = b as RigidBody3D
		rb.freeze = true
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
	if "control_enabled" in b:
		b.set("control_enabled", false)
	if b.has_method("set_headlight_mode"):
		b.call("set_headlight_mode", 1)

func _build_fallback_bus(bus_id: String, livery_index: int, spec: Dictionary) -> Node3D:
	var root = Node3D.new()
	root.name = "FallbackBus"
	var liv: Dictionary = BusCatalog.get_livery(spec, livery_index)
	var body_col: Color = liv.get("primary", Color(0.9, 0.9, 0.9))
	var sec_col: Color = liv.get("secondary", Color(0.8, 0.3, 0.1))
	var length_m = float(spec.get("length", 10.5))
	var width_m = float(spec.get("width", 2.5))
	var height_m = float(spec.get("height", 3.2))
	var w_r = float(spec.get("wheel_radius", 0.5))
	MeshHelper.box(root, Vector3(width_m, height_m - w_r, length_m), Vector3(0, w_r + (height_m - w_r) * 0.5, 0), MeshHelper.mat(body_col, 0.35, 0.2), Vector3.ZERO, true)
	MeshHelper.box(root, Vector3(width_m + 0.02, 0.5, length_m), Vector3(0, w_r + 0.55, 0), MeshHelper.mat(sec_col, 0.4, 0.15), Vector3.ZERO, true)
	# windows band
	MeshHelper.box(root, Vector3(width_m + 0.03, 0.85, length_m * 0.88), Vector3(0, w_r + (height_m - w_r) * 0.62, 0), MeshHelper.mat(Color(0.10, 0.15, 0.20), 0.2, 0.3), Vector3.ZERO, false)
	# windshield
	MeshHelper.box(root, Vector3(width_m * 0.9, 1.0, 0.05), Vector3(0, w_r + 1.4, -length_m * 0.5 - 0.02), MeshHelper.mat(Color(0.10, 0.15, 0.20), 0.2, 0.3), Vector3.ZERO, false)
	var tyre = MeshHelper.mat(Color(0.08, 0.08, 0.09), 0.85)
	for sx in [-width_m * 0.45, width_m * 0.45]:
		for sz in [-length_m * 0.32, length_m * 0.32]:
			MeshHelper.cyl(root, w_r, w_r, 0.3, Vector3(sx, w_r, sz), tyre, Vector3(0, 0, 90), 12, false)
	return root

func rotate_to_front() -> void:
	if bus_holder != null:
		bus_holder.rotation.y = 0.0
		auto_rotate = false

func set_auto_rotate(enabled: bool) -> void:
	auto_rotate = enabled

func rotate_by(delta_rad: float) -> void:
	if bus_holder != null:
		bus_holder.rotation.y += delta_rad

func _process(delta: float) -> void:
	_time_accum += delta
	if auto_rotate and bus_holder != null:
		bus_holder.rotation.y += delta * 0.22
	if _turntable_ring != null and is_instance_valid(_turntable_ring):
		var m = _turntable_ring.material_override
		if m is StandardMaterial3D:
			(m as StandardMaterial3D).emission_energy_multiplier = 0.35 + 0.15 * (0.5 + 0.5 * sin(_time_accum * 1.8))