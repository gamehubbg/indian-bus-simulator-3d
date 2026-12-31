
extends Node3D

## Core gameplay: session bootstrap (map, weather, bus, traffic, camera,
## passengers, route progress, HUD hookup).

const BusCatalog = preload("res://scripts/data/bus_catalog.gd")
const RouteCatalog = preload("res://scripts/data/route_catalog.gd")
const ModeCatalog = preload("res://scripts/data/mode_catalog.gd")
const WeatherScript = preload("res://scripts/gameplay/weather_system.gd")
const TrafficManagerScript = preload("res://scripts/traffic/traffic_manager.gd")
const CameraRigScript = preload("res://scripts/vehicle/camera_rig.gd")
const PassengerSystemScript = preload("res://scripts/passengers/passenger_system.gd")

var map_root: Node3D = null
var net: RefCounted = null
var weather: Node = null
var bus: Node3D = null
var camera_rig: Node3D = null
var traffic_mgr: Node = null
var pass_system: Node = null
var hud: Node = null
var route: Dictionary = {}
var route_data: Dictionary = {}
var stops_info: Array = []
var mode_def: Dictionary = {}
var mode_id: String = ""
var cfg: Dictionary = {}
var _progress_s: float = 0.0
var _next_stop_idx: int = 0
var _finished: bool = false
var _spawn_progress: float = 0.02
var _stop_served: Array = []

func _ready() -> void:
	_do_start()

func _do_start() -> void:
	var g: Node = get_node_or_null("/root/Game")
	if g != null:
		var s = g.get("session_config")
		if s is Dictionary:
			cfg = s
	mode_id = String(cfg.get("mode_id", "free_drive"))
	mode_def = ModeCatalog.get_by_id(mode_id)
	var route_id: String = String(cfg.get("route_id", mode_def.get("default_route", "bhopal_indore")))
	route = RouteCatalog.get_by_id(route_id)
	if route == null or not route.has("id"):
		route = RouteCatalog.get_all()[0]
	_spawn_progress = float(cfg.get("spawn_progress", 0.02))
	_load_map()
	_setup_route()
	_spawn_bus()
	_setup_weather()
	_setup_traffic()
	_setup_camera()
	_setup_passengers()
	if bus != null:
		bus.connect("collided", Callable(self, "_on_bus_collided"))
		bus.connect("horn_sounded", Callable(self, "_on_bus_horn"))
		bus.connect("door_toggled", Callable(self, "_on_bus_door"))
		bus.connect("low_fuel_warning", Callable(self, "_on_bus_low_fuel"))

func _load_map() -> void:
	var scene_path: String = String(route.get("map_scene", "res://scenes/environments/mp_heartland.tscn"))
	var ps: PackedScene = load(scene_path)
	if ps == null:
		push_warning("MAP_SCENE_MISSING: " + scene_path)
		return
	var map_inst: Node = ps.instantiate()
	map_inst.set_name("MapRoot")
	add_child(map_inst)
	map_root = map_inst
	if map_inst.has_method("build"):
		map_inst.call("build")
	net = map_inst.call("get_net")
	if net == null:
		push_warning("NET_MISSING_AFTER_BUILD")

func _setup_route() -> void:
	if net == null:
		return
	route_data = net.build_route_polyline(route["node_path"])
	stops_info = []
	_stop_served = []
	for s in route["stops"]:
		var info: Dictionary = net.get_stop_info(s, route_data)
		if info.has("pos"):
			stops_info.append(info)
	_stop_served = []
	for i in range(stops_info.size()):
		_stop_served.append(false)

func _spawn_bus() -> void:
	var bus_id: String = String(cfg.get("bus_id", mode_def.get("default_bus", "tata_starbus")))
	var bus_spec: Dictionary = BusCatalog.get_by_id(bus_id)
	if bus_spec == null or not bus_spec.has("id"):
		push_warning("BUS_NOT_FOUND: " + bus_id)
		return
	var scene_path: String = String(bus_spec.get("scene", "res://scenes/buses/tata_starbus.tscn"))
	var ps: PackedScene = load(scene_path)
	if ps == null:
		push_warning("BUS_SCENE_MISSING: " + scene_path)
		return
	var bus_inst: Node = ps.instantiate()
	var livery: int = int(cfg.get("livery", 0))
	if bus_inst.has_method("configure"):
		bus_inst.call("configure", bus_id, livery)
	add_child(bus_inst)
	bus = bus_inst
	if bus.has_method("set_transmission"):
		bus.call("set_transmission", String(cfg.get("transmission", "auto")))
	if route_data.has("outer_points"):
		var spawn: Vector3 = _route_point_at_s(_spawn_progress * float(route_data.get("outer_length", 0.0)))
		var yaw: float = 0.0
		var tan: Vector3 = Vector3.FORWARD
		if route_data.has("outer_points") and route_data["outer_points"].size() > 1:
			var p0: Vector3 = route_data["outer_points"][0]
			var p1: Vector3 = route_data["outer_points"][1]
			tan = (p1 - p0).normalized()
			yaw = atan2(-tan.x, -tan.z)
		bus.global_position = spawn
		bus.global_rotation = Vector3(0.0, yaw, 0.0)
	# distance scale (bus script var)
	var ds: float = float(route.get("real_distance_km", 100.0)) * 1000.0 / maxf(1.0, float(route_data.get("length", 1000.0)))
	bus.set("distance_scale", ds)


func _setup_weather() -> void:
	var w: Node = WeatherScript.new()
	w.set_weather(String(cfg.get("weather", "clear")))
	w.set_time_of_day(float(cfg.get("time_of_day", 9.5)))
	w.day_length_seconds = 900.0
	add_child(w)
	weather = w
	if bus != null:
		if bus.has_method("set_grip_multiplier"):
			bus.set_grip_multiplier(w.get_grip_multiplier())
		if bus.has_method("set_wipers"):
			bus.set_wipers(w.has_rain())
		bus.set("night_active", w.is_night())

func _setup_traffic() -> void:
	if net == null or bus == null:
		return
	var tm: Node = TrafficManagerScript.new()
	add_child(tm)
	tm.setup(net, weather, bus, 34)
	traffic_mgr = tm

func _setup_camera() -> void:
	if bus == null:
		return
	var rig: Node = CameraRigScript.new()
	rig.set_target(bus)
	rig.set_mode(1)
	add_child(rig)
	camera_rig = rig

func _setup_passengers() -> void:
	if bus == null or stops_info.is_empty():
		return
	var ps: Node = PassengerSystemScript.new()
	var fare_flag: bool = bool(mode_def.get("fares", true))
	ps.setup(bus, route_data, stops_info, mode_def, fare_flag)
	var names: Array = []
	if route.has("stops"):
		for s in route["stops"]:
			names.append(s["name"])
	pass_system.set_stop_names(names)
	add_child(ps)
	pass_system = ps



func _process(delta: float) -> void:
	if weather != null:
		if bus != null:
			if bus.has_method("set_grip_multiplier"):
				bus.set_grip_multiplier(weather.get_grip_multiplier())
			if bus.has_method("set_wipers"):
				bus.set_wipers(weather.has_rain())
			bus.set("night_active", weather.is_night())
		if traffic_mgr != null and traffic_mgr.has_method("set_night"):
			traffic_mgr.set_night(weather.is_night())
	if bus != null and pass_system != null:
		pass_system.update(delta)
	if not _finished:
		_update_route_progress()

func _update_route_progress() -> void:
	if bus == null or route_data.is_empty() or _finished:
		return
	var pos: Vector3 = bus.global_position
	var s: float = _project_on_route(pos)
	var total: float = float(route_data.get("length", 0.0))
	_progress_s = clampf(s, 0.0, total)
	for i in range(stops_info.size()):
		if bool(_stop_served[i]):
			continue
		var stop_s: float = float(stops_info[i]["s"])
		if _progress_s >= stop_s:
			var d: float = Vector2(pos.x - float(stops_info[i]["pos"].x), pos.z - float(stops_info[i]["pos"].z)).length()
			var spd: float = 0.0
			if bus.has_method("get_speed_kmh"):
				spd = float(bus.get_speed_kmh())
			if d < 30.0 and abs(spd) < 2.0:
				if pass_system != null:
					pass_system.serve_stop(i)
				_stop_served[i] = true
	if _progress_s >= total - 5.0:
		_finish_trip()

func _finish_trip() -> void:
	if _finished:
		return
	_finished = true
	var g: Node = get_node_or_null("/root/Game")
	if g != null:
		var s = g.get("toast_requested")
		if s != null:
			s.emit("Trip complete! Return to menu or start a new session.", Color(1.0, 1.0, 1.0))

func _on_bus_collided(impact: float) -> void:
	var g: Node = get_node_or_null("/root/Game")
	if g != null:
		var s = g.get("toast_requested")
		if s != null:
			s.emit("Collision! Impact " + str(impact), Color(1.0, 0.4, 0.4))

func _on_bus_horn() -> void:
	if traffic_mgr != null and traffic_mgr.has_method("notify_player_horn"):
		traffic_mgr.notify_player_horn(bus.global_position if bus != null else Vector3.ZERO)

func _on_bus_door(open: bool) -> void:
	pass


func _route_point_at_s(s: float) -> Vector3:
	var pts: PackedVector3Array = route_data["outer_points"]
	if pts.size() < 2:
		return Vector3.ZERO
	var total: float = float(route_data.get("outer_length", 0.0))
	var t: float = clampf(s / maxf(total, 0.001), 0.0, 1.0)
	var target: float = t * total
	for i in range(pts.size() - 1):
		if float(route_data["outer_cum"][i]) <= target and target <= float(route_data["outer_cum"][i + 1]):
			var seg_len: float = float(route_data["outer_cum"][i + 1]) - float(route_data["outer_cum"][i])
			var f: float = 0.0
			if seg_len > 0.001:
				f = (target - float(route_data["outer_cum"][i])) / seg_len
			return pts[i].lerp(pts[i + 1], clampf(f, 0.0, 1.0))
	return pts[pts.size() - 1]

func _project_on_route(pos: Vector3) -> float:
	var pts: PackedVector3Array = route_data["points"]
	if pts.size() < 2:
		return 0.0
	var best: float = 0.0
	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var ab: Vector3 = b - a
		var len_sq: float = maxf(0.001, ab.length_squared())
		var t: float = clampf((pos - a).dot(ab) / len_sq, 0.0, 1.0)
		var proj: Vector3 = a + ab * t
		var d: float = Vector2(pos.x - proj.x, pos.z - proj.z).length()
		if d < 50.0:
			var cum: PackedFloat32Array = route_data["cum"]
			best = float(cum[i]) + t * (float(cum[i + 1]) - float(cum[i]))
	return best
