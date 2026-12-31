extends Node3D

## Procedural Indian open-world map builder.
## Builds a RoadNetwork (left-hand lanes), road graph for every route of the map,
## asphalt ribbons, collision, terrain, traffic signals, railway crossing,
## speed bumps, ISBT shelters, toll plazas, fuel/repair stations and a depot yard.

signal toll_crossed(fee: float, plaza_name: String)

const MeshHelper = preload("res://scripts/utils/mesh_helper.gd")
const TextureFactory = preload("res://scripts/utils/texture_factory.gd")
const RoadNetworkScript = preload("res://scripts/gameplay/road_network.gd")
const RouteCatalog = preload("res://scripts/data/route_catalog.gd")
const TrafficSignalScript = preload("res://scripts/gameplay/traffic_signal.gd")
const RailCrossingScript = preload("res://scripts/gameplay/rail_crossing.gd")

@export var map_id: String = "mp_heartland"

var net: RefCounted = null
var built: bool = false
var toll_plazas: Array = []
var fuel_stations: Array = []
var repair_spots: Array = []
var shelters: Array = []
var parking_bays: Array = []
var parking_cones: Array = []
var depot_pos: Vector3 = Vector3.ZERO
var depot_spawn_pos: Vector3 = Vector3.ZERO
var depot_spawn_yaw: float = 0.0

var node_pos_table: Dictionary = {}
var node_ids: Array = []

func _load_positions() -> void:
	node_pos_table = {
		"mp_heartland": {
			"bh_isbt": Vector3(0, 0, 0), "bh_center": Vector3(0, 0, 800),
			"bh_south": Vector3(900, 0, 0), "bh_east": Vector3(900, 0, -800),
			"bhopal_ne": Vector3(0, 0, -800), "sehore": Vector3(1500, 0, 0),
			"dewas": Vector3(1500, 0, 600), "indore_ring": Vector3(1500, 0, 1100),
			"indore_stand": Vector3(1900, 0, 1100), "kachnar": Vector3(600, 0, -600),
			"patwari": Vector3(600, 0, -1200), "sagar_town": Vector3(-1500, 0, -1500),
			"sagar_out": Vector3(-1200, 0, -1200), "vidisha_x": Vector3(-900, 0, -900),
			"raisen_jn": Vector3(-300, 0, -1200),
		},
		"yamuna_expressway": {
			"delhi_isbt": Vector3(0, 0, 0), "delhi_c": Vector3(0, 0, 800),
			"delhi_e": Vector3(0, 0, -800), "delhi_w": Vector3(900, 0, 0),
			"faridabad": Vector3(900, 0, 400), "palwal": Vector3(1200, 0, 0),
			"mathura": Vector3(1500, 0, -400), "agra_out": Vector3(1800, 0, -400),
			"agra_isbt": Vector3(2100, 0, -400), "jaipur": Vector3(-1500, 0, -1500),
			"jaipur_jn": Vector3(-1200, 0, -1200), "behrror": Vector3(-900, 0, -900),
			"shahpura": Vector3(-900, 0, -400),
		},
		"western_ghats": {
			"mumbai_bus": Vector3(0, 0, 0), "mumbai_s": Vector3(0, 0, -800),
			"panvel": Vector3(900, 0, -800), "khopoli": Vector3(900, 0, -1600),
			"lonavala": Vector3(900, 0, -2400), "khandala": Vector3(1500, 0, -2400),
			"talegaon": Vector3(1500, 0, -1600), "pune_s": Vector3(1500, 0, -800),
			"pune_bus": Vector3(0, 0, -800),
		},
		"himalayan_ghats": {
			"mandi_bus": Vector3(0, 0, 0), "mandi_jn": Vector3(0, 0, 800),
			"pandoh": Vector3(900, 0, 800), "aut": Vector3(900, 0, 1600),
			"bhuntar": Vector3(1500, 0, 1600), "kullu": Vector3(1500, 0, 800),
			"patlikuhl": Vector3(900, 0, 0), "manali_jn": Vector3(0, 0, -800),
			"manali_bus": Vector3(0, 0, -1600),
		},
	}


func _collect_node_ids() -> void:
	var ids: Array = []
	var routes: Array = RouteCatalog.get_for_map(map_id)
	for r in routes:
		var np: Array = r["node_path"]
		for n in np:
			if not ids.has(n):
				ids.append(n)
	if not ids.has("depot"):
		ids.append("depot")
	node_ids = ids

func _add_nodes(n: RoadNetworkScript) -> void:
	var table: Dictionary = node_pos_table.get(map_id, {})
	for id in node_ids:
		var pos: Vector3 = Vector3.ZERO
		if table.has(id):
			pos = table[id]
		n.add_node(id, pos)
	if map_id == "mp_heartland":
		depot_pos = Vector3(0, 0, 1500)
	elif map_id == "yamuna_expressway":
		depot_pos = Vector3(0, 0, 1500)
	elif map_id == "western_ghats":
		depot_pos = Vector3(0, 0, -1500)
	else:
		depot_pos = Vector3(0, 0, -1500)
	n.add_node("depot", depot_pos)

func _edge_key(a: String, b: String) -> String:
	if a < b:
		return a + "/" + b
	return b + "/" + a

func _add_road_edges(n: RoadNetworkScript) -> void:
	var seen: Dictionary = {}
	var counter: int = 0
	var routes: Array = RouteCatalog.get_for_map(map_id)
	for r in routes:
		var np: Array = r["node_path"]
		for i in range(np.size() - 1):
			var a: String = String(np[i])
			var b: String = String(np[i + 1])
			var k: String = _edge_key(a, b)
			if seen.has(k):
				continue
			seen[k] = true
			var lanes: int = 2
			var kind: String = "highway"
			if map_id == "yamuna_expressway" or String(r["id"]) in ["delhi_agra", "jaipur_delhi"]:
				lanes = 4
				kind = "expressway"
			var sl: float = 90.0 if kind == "expressway" else 60.0
			n.add_road({"id": "road_%d" % counter, "a": a, "b": b, "lanes": lanes, "kind": kind, "speed_limit": sl, "lane_width": 3.4})
			counter += 1
	var hub: String = "bh_isbt"
	if map_id == "yamuna_expressway":
		hub = "delhi_isbt"
	if map_id == "western_ghats":
		hub = "mumbai_bus"
	if map_id == "himalayan_ghats":
		hub = "mandi_bus"
	if not seen.has(_edge_key("depot", hub)):
		n.add_road({"id": "road_depot", "a": "depot", "b": hub, "lanes": 2, "kind": "highway", "speed_limit": 60.0, "lane_width": 3.4})

func build() -> void:
	if built:
		return
	_load_positions()
	_collect_node_ids()
	var n: RoadNetworkScript = RoadNetworkScript.new()
	_add_nodes(n)
	_add_road_edges(n)
	n.build_connectivity()
	_add_crossings(n)
	_add_speed_bumps(n)
	_add_shelters(n)
	_add_signals(n)
	_add_tolls(n)
	_add_fuel_stations(n)
	self.net = n
	built = true
	_add_depot()
	_add_ground()
	_add_road_collision(n)
	_add_road_meshes(n)

func _ready() -> void:
	build()

func get_net() -> RefCounted:
	if net == null:
		return null
	return net

func _pos_of(id: String) -> Vector3:
	if not node_pos_table.has(map_id):
		return Vector3.ZERO
	var table: Dictionary = node_pos_table[map_id]
	if table.has(id):
		return table[id]
	return Vector3.ZERO


func _add_crossings(n: RoadNetworkScript) -> void:
	if n.road_order.size() == 0:
		return
	var rid: String = n.road_order[0]
	var road: Dictionary = n.get_road(rid)
	var pts: PackedVector3Array = road["points"]
	if pts.size() < 2:
		return
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[pts.size() - 1]
	var pos: Vector3 = (p0 + p1) * 0.5
	var tan: Vector3 = Vector3((p1 - p0).x, 0, (p1 - p0).z).normalized()
	var track_dir: Vector3 = Vector3.RIGHT if absf(tan.z) > absf(tan.x) else Vector3.FORWARD
	var rc: RailCrossingScript = RailCrossingScript.new()
	rc.setup_crossing(n, pos, track_dir)
	add_child(rc)

func _add_speed_bumps(n: RoadNetworkScript) -> void:
	if n.road_order.size() == 0:
		return
	var rid: String = n.road_order[0]
	var road: Dictionary = n.get_road(rid)
	var pts: PackedVector3Array = road["points"]
	var seg_count: int = pts.size() - 1
	if seg_count <= 0:
		return
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[seg_count]
	n.speed_bumps.append({"pos": (a + b) * 0.5})

func _add_shelters(n: RoadNetworkScript) -> void:
	var routes: Array = RouteCatalog.get_for_map(map_id)
	for r in routes:
		var route_data: Dictionary = n.build_route_polyline(r["node_path"])
		if not route_data.has("seg_roads"):
			continue
		var stops: Array = r["stops"]
		for s in stops:
			var info: Dictionary = n.get_stop_info(s, route_data)
			if not info.has("pos"):
				continue
			var tan: Vector3 = info["tangent"]
			var yaw: float = atan2(-tan.x, -tan.z)
			shelters.append({"pos": info["shelter_pos"], "yaw": yaw, "name": s["name"], "route_id": r["id"]})

func _add_signals(n: RoadNetworkScript) -> void:
	var signal_node: String = ""
	if map_id == "mp_heartland":
		signal_node = "bh_isbt"
	elif map_id == "yamuna_expressway":
		signal_node = "delhi_isbt"
	if signal_node == "":
		return
	var sig: TrafficSignalScript = TrafficSignalScript.new()
	sig.node_id = signal_node
	sig.position = _pos_of(signal_node)
	add_child(sig)
	if not n.signals_by_node.has(signal_node):
		n.signals_by_node[signal_node] = sig

func _add_tolls(n: RoadNetworkScript) -> void:
	if map_id != "yamuna_expressway" and map_id != "western_ghats":
		return
	var plaza_node: String = "faridabad"
	if map_id == "western_ghats":
		plaza_node = "khopoli"
	var pos: Vector3 = _pos_of(plaza_node) + Vector3(20, 0, 0)
	toll_plazas.append({"pos": pos, "name": "Toll Plaza", "price": 250.0, "node_id": plaza_node})

func _add_fuel_stations(n: RoadNetworkScript) -> void:
	var stations: Array = []
	if map_id == "mp_heartland":
		stations = ["sehore", "indore_ring"]
	elif map_id == "yamuna_expressway":
		stations = ["palwal", "mathura"]
	elif map_id == "western_ghats":
		stations = ["khopoli", "talegaon"]
	else:
		stations = ["aut", "bhuntar"]
	for i in range(stations.size()):
		var pos: Vector3 = _pos_of(stations[i]) + Vector3(0, 0, -60.0)
		fuel_stations.append({"pos": pos, "name": stations[i] + " Service Area", "node_id": stations[i]})


func _add_depot() -> void:
	var offsets: Array = [Vector3(-24, 0, -40), Vector3(24, 0, -40), Vector3(-24, 0, -120), Vector3(24, 0, -120)]
	for i in offsets:
		parking_bays.append({"pos": depot_pos + i, "yaw": 0.0, "size": Vector3(16, 0.15, 20), "stage_pos": depot_pos + i})
	var cone_pos: Array = [Vector3(-12, 0, -60), Vector3(12, 0, -60), Vector3(-12, 0, -180), Vector3(12, 0, -180)]
	for i in cone_pos:
		parking_cones.append(i)

func _add_ground() -> void:
	var span: float = 4200.0
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(span, 0.4, span)
	mi.mesh = bm
	mi.position = Vector3(0, -0.2, 0)
	add_child(mi)
	var sb: StaticBody3D = StaticBody3D.new()
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(span, 0.4, span)
	cs.shape = box
	sb.add_child(cs)
	sb.position = Vector3(0, -0.2, 0)
	add_child(sb)

func _add_road_collision(n: RoadNetworkScript) -> void:
	for rid in n.road_order:
		var road: Dictionary = n.get_road(rid)
		var pts: PackedVector3Array = road["points"]
		var width: float = float(road["width"])
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var ab: Vector3 = b - a
			var len: float = ab.length()
			if len < 0.01:
				continue
			var tan: Vector3 = ab / len
			var mid: Vector3 = (a + b) * 0.5
			var ang: float = atan2(tan.x, tan.z)
			var sb: StaticBody3D = MeshHelper.static_box(self, Vector3(width, 0.5, len), mid, Vector3(0, ang * (180.0 / PI), 0))
			if sb != null:
				sb.collision_layer = 1

func _add_road_meshes(n: RoadNetworkScript) -> void:
	for rid in n.road_order:
		var road: Dictionary = n.get_road(rid)
		var pts: PackedVector3Array = road["points"]
		var width: float = float(road["width"])
		var kind: String = road["kind"]
		var lanes: int = int(road["lanes"])
		var mat: StandardMaterial3D = TextureFactory.road_material(kind, lanes)
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var ab: Vector3 = b - a
			var len: float = ab.length()
			if len < 0.01:
				continue
			var tan: Vector3 = ab / len
			var ang: float = atan2(tan.x, tan.z)
			var mid: Vector3 = (a + b) * 0.5
			var mi: MeshInstance3D = MeshHelper.box(self, Vector3(width, 0.12, len), mid, mat, Vector3(0, ang * (180.0 / PI), 0))
			if mi != null:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
