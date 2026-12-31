extends RefCounted

## Playable routes inspired by Indian geography.
## World distances are condensed (map scale) — route_scale converts in-world meters
## to realistic route kilometres (computed from the built route polyline length).

static var _cache: Array = []

static func get_all() -> Array:
	if _cache.is_empty():
		_build()
	return _cache

static func get_by_id(route_id: String) -> Dictionary:
	for r in get_all():
		if String(r["id"]) == route_id:
			return r
	return {}

static func get_for_map(map_id: String) -> Array:
	var out: Array = []
	for r in get_all():
		if String(r["map_id"]) == map_id:
			out.append(r)
	return out

static func ids() -> Array:
	var out: Array = []
	for r in get_all():
		out.append(r["id"])
	return out

static func _stop(n: String, h: String, seg: int, t: float) -> Dictionary:
	return {"name": n, "hindi": h, "seg": seg, "t": t}

static func _build() -> void:
	_cache = [
		{
			"id": "bhopal_indore",
			"name": "Bhopal to Indore",
			"hindi_name": "भोपाल से इंदौर",
			"map_id": "mp_heartland",
			"map_scene": "res://scenes/environments/mp_heartland.tscn",
			"origin_city": "Bhopal",
			"dest_city": "Indore",
			"real_distance_km": 195.0,
			"unlock_level": 1,
			"base_reward": 24000,
			"time_limit_sec": 1500.0,
			"par_time_sec": 980.0,
			"career_enabled": true,
			"node_path": ["bh_isbt", "bh_center", "bh_south", "sehore", "dewas", "indore_ring", "indore_stand"],
			"stops": [
				_stop("Bhopal ISBT", "भोपाल आईएसबीटी", 0, 0.25),
				_stop("Kolar Road Stop", "कोलार रोड बस स्टॉप", 1, 0.55),
				_stop("Sehore Bus Stand", "सीहोर बस स्टैंड", 2, 0.50),
				_stop("Ashta Bypass Stop", "आष्टा बाईपास स्टॉप", 3, 0.48),
				_stop("Dewas Naka Stop", "देवास नाका बस स्टॉप", 4, 0.55),
				_stop("Indore Sarwate Stand", "इंदौर सर्वते बस स्टैंड", 5, 0.85),
			],
			"description": "Iconic Madhya Pradesh run from Bhopal ISBT via Kolar city roads, NH highway, toll plazas and river bridge through Sehore & Dewas to Indore. Fictionalized condensed alignment.",
		},
		{
			"id": "sagar_bhopal",
			"name": "Sagar to Bhopal",
			"hindi_name": "सागर से भोपाल",
			"map_id": "mp_heartland",
			"map_scene": "res://scenes/environments/mp_heartland.tscn",
			"origin_city": "Sagar",
			"dest_city": "Bhopal",
			"real_distance_km": 175.0,
			"unlock_level": 2,
			"base_reward": 22500,
			"time_limit_sec": 1440.0,
			"par_time_sec": 920.0,
			"career_enabled": true,
			"node_path": ["sagar_town", "sagar_out", "vidisha_x", "raisen_jn", "bh_east", "bh_center", "bh_isbt"],
			"stops": [
				_stop("Sagar Bus Stand", "सागर बस स्टैंड", 0, 0.30),
				_stop("Sanchi Road Stop", "सांची रोड स्टॉप", 1, 0.50),
				_stop("Vidisha Bypass", "विदिशा बाईपास", 2, 0.55),
				_stop("Raisen Naka", "रायसेन नाका", 3, 0.45),
				_stop("Bhopal East Chowk", "भोपाल पूर्व चौक", 4, 0.50),
				_stop("Bhopal ISBT", "भोपाल आईएसबीटी", 5, 0.85),
			],
			"description": "Two-lane state highway and four-lane bypass from Sagar through Vidisha/Sanchi-inspired countryside to Bhopal. Condensed fictional alignment with busy highway dhabas.",
		},
		{
			"id": "delhi_agra",
			"name": "Delhi to Agra",
			"hindi_name": "दिल्ली से आगरा",
			"map_id": "yamuna_expressway",
			"map_scene": "res://scenes/environments/yamuna_expressway.tscn",
			"origin_city": "Delhi",
			"dest_city": "Agra",
			"real_distance_km": 233.0,
			"unlock_level": 1,
			"base_reward": 29000,
			"time_limit_sec": 1440.0,
			"par_time_sec": 900.0,
			"career_enabled": true,
			"node_path": ["delhi_isbt", "delhi_c", "faridabad", "palwal", "mathura", "agra_out", "agra_isbt"],
			"stops": [
				_stop("Delhi Gate ISBT", "दिल्ली गेट आईएसबीटी", 0, 0.25),
				_stop("Faridabad Toll Plaza", "फरीदाबाद टोल प्लाज़ा", 2, 0.35),
				_stop("Palwal Service Area", "पलवल सर्विस एरिया", 3, 0.45),
				_stop("Mathura Bypass", "मथुरा बाईपास", 4, 0.50),
				_stop("Agra ISBT", "आगरा आईएसबीटी", 5, 0.82),
			],
			"description": "High-speed six-lane Yamuna Expressway-inspired corridor with wide river bridges, plazas, Mathura temple town skyline and Agra destination. Fictionalized condensed alignment.",
		},
		{
			"id": "mumbai_pune",
			"name": "Mumbai to Pune",
			"hindi_name": "मुंबई से पुणे",
			"map_id": "western_ghats",
			"map_scene": "res://scenes/environments/western_ghats.tscn",
			"origin_city": "Mumbai",
			"dest_city": "Pune",
			"real_distance_km": 170.0,
			"unlock_level": 2,
			"base_reward": 31000,
			"time_limit_sec": 1620.0,
			"par_time_sec": 1040.0,
			"career_enabled": true,
			"node_path": ["mumbai_bus", "mumbai_s", "panvel", "khopoli", "lonavala", "khandala", "talegaon", "pune_s", "pune_bus"],
			"stops": [
				_stop("Mumbai Bus Depot", "मुंबई बस डिपो", 0, 0.30),
				_stop("Panvel Toll Naka", "पनवेल टोल नाका", 2, 0.40),
				_stop("Khopoli Food Plaza", "खोपोली फूड प्लाज़ा", 3, 0.42),
				_stop("Lonavala Hill Stop", "लोणावला हिल स्टॉप", 4, 0.50),
				_stop("Khandala View Point", "खंडाळा व्यू पॉइंट", 5, 0.45),
				_stop("Talegaon Stop", "तलेजावणे स्टॉप", 6, 0.50),
				_stop("Pune Bus Stand", "पुणे बस स्टैंड", 7, 0.80),
			],
			"description": "Coastal Mumbai streets climbing onto the Western Ghats expressway with tunnels, viaducts, ghat hairpins and monsoon mist down to Pune. Condensed fictional alignment.",
		},
		{
			"id": "jaipur_delhi",
			"name": "Jaipur to Delhi",
			"hindi_name": "जयपुर से दिल्ली",
			"map_id": "yamuna_expressway",
			"map_scene": "res://scenes/environments/yamuna_expressway.tscn",
			"origin_city": "Jaipur",
			"dest_city": "Delhi",
			"real_distance_km": 280.0,
			"unlock_level": 2,
			"base_reward": 33500,
			"time_limit_sec": 1680.0,
			"par_time_sec": 1080.0,
			"career_enabled": true,
			"node_path": ["jaipur", "jaipur_jn", "behror", "shahpura", "delhi_c", "delhi_isbt"],
			"stops": [
				_stop("Jaipur Pink City Stand", "जयपुर पिंक सिटी स्टैंड", 0, 0.30),
				_stop("Kotputli Bypass Stop", "कोटपूतली बाईपास स्टॉप", 1, 0.55),
				_stop("Behror Highway Stop", "बेहरोड हाईवे स्टॉप", 2, 0.55),
				_stop("Shahpura Chowk", "शाहपुरा चौक", 3, 0.45),
				_stop("Delhi Gate ISBT", "दिल्ली गेट आईएसबीटी", 4, 0.85),
			],
			"description": "Pink sandstone Jaipur city exit across Aravalli foothills and semi-desert farmland along NH-48-inspired highway into Delhi. Fictionalized condensed alignment.",
		},
		{
			"id": "manali_mountain",
			"name": "Manali Mountain Route",
			"hindi_name": "मनाली पर्वतीय मार्ग",
			"map_id": "himalayan_ghats",
			"map_scene": "res://scenes/environments/himalayan_ghats.tscn",
			"origin_city": "Mandi",
			"dest_city": "Manali",
			"real_distance_km": 190.0,
			"unlock_level": 3,
			"base_reward": 42000,
			"time_limit_sec": 2100.0,
			"par_time_sec": 1360.0,
			"career_enabled": true,
			"node_path": ["mandi_bus", "mandi_jn", "pandoh", "aut", "bhuntar", "kullu", "patlikuhl", "manali_jn", "manali_bus"],
			"stops": [
				_stop("Mandi Bus Stand", "मंडी बस स्टैंड", 0, 0.40),
				_stop("Pandoh Dam View", "पांडोह डैम स्टॉप", 1, 0.50),
				_stop("Aut Tunnel Chowk", "ऑट चौक बस स्टॉप", 2, 0.50),
				_stop("Bhuntar Airport Stop", "भुंतर बस स्टॉप", 3, 0.50),
				_stop("Kullu Dhalpur", "कुल्लू ढलपुर स्टॉप", 4, 0.50),
				_stop("Patlikuhl", "पटलिकुहल बस स्टॉप", 5, 0.50),
				_stop("Manali Bus Stand", "मनाली बस स्टैंड", 7, 0.80),
			],
			"description": "Breathtaking steep climb from Mandi along the Beas-inspired gorge via Pandoh, Aut, Bhuntar, Kullu and Patlikuhl into pine-covered Manali with hairpin bends. Fictionalized condensed alignment.",
		},
		{
			"id": "village_city",
			"name": "Village to City Route",
			"hindi_name": "गाँव से शहर मार्ग",
			"map_id": "mp_heartland",
			"map_scene": "res://scenes/environments/mp_heartland.tscn",
			"origin_city": "Kachnar Kalan",
			"dest_city": "Bhopal",
			"real_distance_km": 46.0,
			"unlock_level": 1,
			"base_reward": 11000,
			"time_limit_sec": 1260.0,
			"par_time_sec": 820.0,
			"career_enabled": true,
			"node_path": ["kachnar", "patwari", "sehore", "bh_south", "bh_center", "bh_isbt"],
			"stops": [
				_stop("Kachnar Kalan Village", "काचनार कलां गाँव", 0, 0.25),
				_stop("Patwari Hatta", "पटवारी हाटा", 1, 0.50),
				_stop("Sehore Town Stop", "सीहोर शहर स्टॉप", 2, 0.50),
				_stop("Bhopal Bypass", "भोपाल बाईपास", 3, 0.45),
				_stop("Bhopal City Stop", "भोपाल शहर स्टॉप", 4, 0.38),
				_stop("Bhopal ISBT", "भोपाल आईएसबीटी", 4, 0.88),
			],
			"description": "Starts on narrow rural village roads with speed humps, tractors and temples, then joins Sehore highway and busy Bhopal city roads to ISBT.",
		},
		{
			"id": "bhopal_city_loop",
			"name": "Bhopal City Bus Loop",
			"hindi_name": "भोपाल सिटी बस लूप",
			"map_id": "mp_heartland",
			"map_scene": "res://scenes/environments/mp_heartland.tscn",
			"origin_city": "Bhopal",
			"dest_city": "Bhopal (Loop)",
			"real_distance_km": 22.0,
			"unlock_level": 1,
			"base_reward": 12000,
			"time_limit_sec": 1500.0,
			"par_time_sec": 980.0,
			"career_enabled": true,
			"node_path": ["bh_isbt", "bh_center", "bh_south", "bh_east", "bhopal_ne", "bh_isbt"],
			"stops": [
				_stop("Bhopal ISBT Gate 1", "भोपाल आईएसबीटी गेट 1", 0, 0.25),
				_stop("MP Nagar Square", "एमपी नगर स्क्वायर", 1, 0.45),
				_stop("Kolar Bypass Stop", "कोलार बाईपास स्टॉप", 2, 0.50),
				_stop("Bairagarh Chowk", "बैरागढ़ चौक", 3, 0.50),
				_stop("New Market Stand", "न्यू मार्केट स्टैंड", 4, 0.32),
				_stop("ISBT Return Bay", "आईएसबीटी रिटर्न बे", 4, 0.90),
			],
			"description": "Inner-city circular service around Bhopal with traffic signals, zebra crossings, frequent stops and heavy auto-rickshaw traffic.",
		},
		{
			"id": "delhi_city_loop",
			"name": "Delhi City Bus Loop",
			"hindi_name": "दिल्ली सिटी बस लूप",
			"map_id": "yamuna_expressway",
			"map_scene": "res://scenes/environments/yamuna_expressway.tscn",
			"origin_city": "Delhi",
			"dest_city": "Delhi (Loop)",
			"real_distance_km": 26.0,
			"unlock_level": 1,
			"base_reward": 13500,
			"time_limit_sec": 1500.0,
			"par_time_sec": 980.0,
			"career_enabled": true,
			"node_path": ["delhi_isbt", "delhi_e", "delhi_c", "delhi_w", "delhi_isbt"],
			"stops": [
				_stop("ISBT Kashmiri Gate Bay", "कश्मीरी गेट बे", 0, 0.25),
				_stop("Civil Lines Stop", "सिविल लाइन्स स्टॉप", 1, 0.50),
				_stop("Old Delhi Chowk", "पुरानी दिल्ली चौक", 2, 0.50),
				_stop("Karol Bagh Link", "करोल बाग लिंक", 3, 0.42),
				_stop("ISBT Return Terminal", "आईएसबीटी टर्मिनल", 3, 0.90),
			],
			"description": "Busy Delhi-inspired city loop with signals, pedestrians and dense mixed traffic.",
		},
	]
