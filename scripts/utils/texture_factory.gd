extends RefCounted

## Procedural PBR-style textures (asphalt lane markings, livery paint, concrete, brick, ground).
## Road materials are shared and registered so WeatherSystem can make them wet (low roughness).

static var _tex_cache: Dictionary = {}
static var road_materials: Array = []
static var puddle_materials: Array = []
static var _current_wetness: float = 0.0

static func asphalt_texture(kind: String, lanes: int) -> ImageTexture:
	var key := "asphalt_%s_%d" % [kind, lanes]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var w := 512
	var h := 512
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + lanes * 31 + kind.hash() % 97

	var base := 68.0
	if kind == "village":
		base = 84.0
	elif kind == "expressway":
		base = 60.0
	elif kind == "mountain":
		base = 72.0

	for y in range(h):
		for x in range(w):
			var n := rng.randf_range(-11.0, 11.0)
			# subtle aggregate speckle
			if rng.randf() < 0.012:
				n += 18.0
			var v := clampf((base + n) / 255.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v * 1.01, v * 1.04, 1.0))

	# Edge lines (solid white / yellowish white)
	var edge_col := Color(0.88, 0.88, 0.84, 1.0)
	for y in range(h):
		for px in range(14, 22):
			img.set_pixel(px, y, edge_col)
			img.set_pixel(w - 1 - px, y, edge_col)

	if kind != "village":
		# Double solid yellow center lines (Indian highway style)
		var yel := Color(0.96, 0.76, 0.16, 1.0)
		for y in range(h):
			for off in [-10, -5, 5, 10]:
				img.set_pixel(int(w / 2) + off, y, yel)
		# Dashed white lane dividers: 4.5m dash per 12m tile -> 37% duty cycle
		var per_dir := lanes / 2
		var white := Color(0.93, 0.93, 0.90, 1.0)
		for li in range(1, per_dir):
			# For dir +1 lanes are on left half (u < 0.5), for -1 on right half (u > 0.5)
			var u_l := 0.5 - (float(li) / float(per_dir)) * 0.5
			var u_r := 0.5 + (float(li) / float(per_dir)) * 0.5
			for y in range(h):
				if (y % h) < int(h * 0.375):
					for px in range(-2, 3):
						img.set_pixel(clampi(int(u_l * w) + px, 0, w - 1), y, white)
						img.set_pixel(clampi(int(u_r * w) + px, 0, w - 1), y, white)
	else:
		# Faded narrow center line on village pucca roads
		var faint := Color(0.74, 0.72, 0.66, 1.0)
		for y in range(h):
			if y % 96 < 34:
				for px in range(-1, 2):
					img.set_pixel(int(w / 2) + px, y, faint)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

static func road_material(kind: String, lanes: int) -> StandardMaterial3D:
	var key := "roadmat_%s_%d" % [kind, lanes]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = asphalt_texture(kind, lanes)
	m.roughness = lerpf(0.88, 0.18, _current_wetness)
	m.metallic = lerpf(0.0, 0.22, _current_wetness)
	m.uv1_triplanar = false
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	road_materials.append(m)
	_tex_cache[key] = m
	return m

static func puddle_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.10, 0.13, 0.17, 0.68)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.06
	m.metallic = 0.62
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color.a = 0.0
	puddle_materials.append(m)
	return m

static func set_road_wetness(wetness: float) -> void:
	_current_wetness = clampf(wetness, 0.0, 1.0)
	for rm in road_materials:
		if is_instance_valid(rm):
			rm.roughness = lerpf(0.88, 0.16, _current_wetness)
			rm.metallic = lerpf(0.0, 0.25, _current_wetness)
			var tint := lerpf(1.0, 0.62, _current_wetness)
			rm.albedo_color = Color(tint, tint, tint * 1.02, 1.0)
	for pm in puddle_materials:
		if is_instance_valid(pm):
			pm.albedo_color.a = clampf(_current_wetness * 0.85, 0.0, 0.8)

static func ground_detail_texture() -> ImageTexture:
	if _tex_cache.has("ground_detail"):
		return _tex_cache["ground_detail"]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for y in range(s):
		for x in range(s):
			var v := rng.randf_range(0.88, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["ground_detail"] = tex
	return tex

static func brick_texture() -> ImageTexture:
	if _tex_cache.has("brick"):
		return _tex_cache["brick"]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.86, 0.84, 0.80, 1.0))
	for row in range(8):
		var y0 := row * 16
		var off := 0 if row % 2 == 0 else 16
		for col in range(-1, 5):
			var x0 := col * 32 + off
			var shade := float((row * 7 + col * 13) % 5) * 0.018
			for yy in range(y0 + 1, y0 + 15):
				for xx in range(maxi(0, x0 + 1), mini(s, x0 + 31)):
					img.set_pixel(xx, yy, Color(0.68 + shade, 0.34 + shade, 0.22 + shade, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["brick"] = tex
	return tex

static func livery_material(primary: Color, secondary: Color, accent: Color, pattern: String) -> StandardMaterial3D:
	var key := "liv_%s_%s_%s_%s" % [primary.to_html(), secondary.to_html(), accent.to_html(), pattern]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var w := 512
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(primary)
	for x in range(w):
		var u := float(x) / float(w)
		match pattern:
			"band":
				# Broad secondary belt below window line with thin accent pinstripe
				img_fill_span(img, x, int(h * 0.62), int(h * 0.86), secondary)
				img_fill_span(img, x, int(h * 0.57), int(h * 0.61), accent)
			"stripe":
				img_fill_span(img, x, int(h * 0.55), int(h * 0.68), secondary)
				img_fill_span(img, x, int(h * 0.70), int(h * 0.75), accent)
				img_fill_span(img, x, int(h * 0.84), int(h * 0.94), secondary)
			"double_band":
				img_fill_span(img, x, int(h * 0.50), int(h * 0.63), secondary)
				img_fill_span(img, x, int(h * 0.68), int(h * 0.82), secondary)
				img_fill_span(img, x, int(h * 0.63), int(h * 0.66), accent)
			"wave":
				var wave := sin(u * TAU * 1.5) * h * 0.07 + cos(u * TAU * 3.0) * h * 0.03
				img_fill_span(img, x, int(h * 0.62 + wave), h, secondary)
				img_fill_span(img, x, int(h * 0.56 + wave), int(h * 0.61 + wave), accent)
			"swoosh":
				var sw := pow(sin(u * PI), 1.4) * h * 0.30
				img_fill_span(img, x, int(h * 0.78 - sw), h, secondary)
				img_fill_span(img, x, int(h * 0.74 - sw), int(h * 0.77 - sw), accent)
				if u > 0.72:
					img_fill_span(img, x, int(h * 0.42 + (u - 0.72) * h), int(h * 0.47 + (u - 0.72) * h), accent)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.34
	m.metallic = 0.22
	_tex_cache[key] = m
	return m

static func img_fill_span(img: Image, x: int, y0: int, y1: int, c: Color) -> void:
	var a := clampi(y0, 0, img.get_height())
	var b := clampi(y1, 0, img.get_height())
	if b <= a:
		return
	img.fill_rect(Rect2i(x, a, 1, b - a), c)
