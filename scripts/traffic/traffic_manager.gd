extends Node3D

## Spawns, maintains and prunes ambient Indian traffic and roadside pedestrians.

const AIVehicleScript = preload("res://scripts/traffic/ai_vehicle.gd")
const PedestrianScript = preload("res://scripts/passengers/pedestrian.gd")

var net: RefCounted = null
var weather: Node = null
var target: Node3D = null
var active_vehicles: Array = []
var active_pedestrians: Array = []
var base_max_vehicles: int = 32
var max_vehicles: int = 32
var density_mult: float = 1.0
var spawn_min_radius: float = 170.0
var spawn_max_radius: float = 780.0
var despawn_radius: float = 1050.0
var max_pedestrians: int = 26
var enabled: bool = true

var _rng = RandomNumberGenerator.new()
var _pop_timer: float = 0.0
var _ped_timer: float = 0.0
var _night_mode: bool = false
var _weather_factor: float = 1.0


func setup(p_net: RefCounted, p_weather: Node, p_target: Node3D, max_v: int = 32) -> void:
	net = p_net
	weather = p_weather
	target = p_target
	base_max_vehicles = maxi(6, max_v)
	_rng.seed = 424242
	var g = get_node_or_null("/root/Game")
	var settings_val = g.get("settings") if g != null else null
	if settings_val is Dictionary:
		density_mult = float(settings_val.get("traffic_density", 1.0))
	else:
		density_mult = 1.0
	max_vehicles = clampi(int(round(float(base_max_vehicles) * density_mult)), 6, 90)
	max_pedestrians = clampi(int(round(26.0 * density_mult)), 6, 40)
	spawn_initial()


func _target_pos() -> Vector3:
	if target != null and is_instance_valid(target) and target.is_inside_tree():
		return target.global_position
	return Vector3.ZERO


func spawn_initial() -> void:
	if net == null:
		return
	var origin: Vector3 = _target_pos()
	var tries: int = 0
	while active_vehicles.size() < max_vehicles and tries < max_vehicles * 12:
		tries += 1
		if _spawn_one_vehicle(origin, spawn_min_radius, spawn_max_radius, true):
			tries = 0
	var ped_target: int = mini(14, max_pedestrians)
	var ptries: int = 0
	while active_pedestrians.size() < ped_target and ptries < 60:
		ptries += 1
		if _spawn_one_pedestrian(origin, 120.0, 350.0):
			ptries = 0


func _random_lane(prefer_main_roads: bool = true) -> int:
	if net == null or net.lane_paths.is_empty():
		return -1
	for attempt in range(8):
		var idx: int = _rng.randi_range(0, net.lane_paths.size() - 1)
		var lane: Dictionary = net.lane_paths[idx]
		var road: Dictionary = net.get_road(String(lane["road_id"]))
		if road.is_empty() or bool(road.get("no_traffic", false)):
			continue
		if prefer_main_roads and String(lane.get("kind", "")) == "village" and _rng.randf() < 0.75:
			continue
		return int(lane["id"])
	return -1


func _spawn_one_vehicle(origin: Vector3, min_r: float, max_r: float, initial: bool) -> bool:
	if net == null:
		return false
	for attempt in range(14):
		var lid: int = _random_lane(initial)
		if lid < 0:
			return false
		var lane: Dictionary = net.get_lane(lid)
		var lane_len: float = float(lane.get("length", 0.0))
		if lane_len < 50.0:
			continue
		var s: float = _rng.randf_range(20.0, maxf(21.0, lane_len - 20.0))
		var res: Dictionary = net.point_at_arc_s(lane, s)
		var p: Vector3 = res["pos"]
		var d_target: float = Vector2(p.x - origin.x, p.z - origin.z).length()
		if d_target < min_r or d_target > max_r:
			continue
		if not initial and d_target < 45.0:
			continue
		if not initial:
			var near_crossing: bool = false
			for rc in net.rail_crossings:
				var rp: Vector3 = rc["pos"]
				if Vector2(p.x - rp.x, p.z - rp.z).length() < 30.0:
					near_crossing = true
					break
			if near_crossing:
				continue
		var bad: bool = false
		for v in active_vehicles:
			if v == null or not is_instance_valid(v):
				continue
			if Vector2(p.x - v.global_position.x, p.z - v.global_position.z).length() < (18.0 if initial else 26.0):
				bad = true
				break
			if int(v.lane_id) == lid and absf(float(v.cursor_s) - s) < 28.0:
				bad = true
				break
		if bad:
			continue
		var ai = AIVehicleScript.new()
		add_child(ai)
		ai.setup_ai(net, lid, s)
		if _night_mode:
			ai.set_night_mode(true)
		ai.weather_speed_factor = _weather_factor
		active_vehicles.append(ai)
		return true
	return false


func _spawn_one_pedestrian(origin: Vector3, min_r: float, max_r: float) -> bool:
	if net == null:
		return false
	for attempt in range(12):
		var ang: float = _rng.randf_range(0.0, TAU)
		var dist: float = _rng.randf_range(min_r, max_r)
		var candidate: Vector3 = origin + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var cp: Dictionary = net.closest_road_point(candidate)
		var road: Dictionary = net.get_road(String(cp.get("road_id", "")))
		var road_w: float = float(road.get("width", 10.0))
		var offset: float = maxf(5.0, road_w * 0.5 + 1.8)
		var left: Vector3 = cp["left"]
		var sign_v: float = 1.0 if (_rng.randi() % 2) == 0 else -1.0
		var center: Vector3 = cp["pos"]
		var pos: Vector3 = center + left * (offset * sign_v)
		var d_target: float = Vector2(pos.x - origin.x, pos.z - origin.z).length()
		if d_target < min_r * 0.65 or d_target > max_r * 1.25:
			continue
		var ped = PedestrianScript.new()
		add_child(ped)
		ped.setup_pedestrian(net, pos, _rng.randi())
		active_pedestrians.append(ped)
		return true
	return false


func set_density_multiplier(m: float) -> void:
	density_mult = clampf(m, 0.1, 3.0)
	max_vehicles = clampi(int(round(float(base_max_vehicles) * density_mult)), 6, 90)
	max_pedestrians = clampi(int(round(26.0 * density_mult)), 6, 40)
	if active_vehicles.size() > max_vehicles:
		var origin: Vector3 = _target_pos()
		var sorted: Array = active_vehicles.duplicate()
		sorted.sort_custom(func(a, b):
			return a.global_position.distance_squared_to(origin) > b.global_position.distance_squared_to(origin)
		)
		var excess: int = active_vehicles.size() - max_vehicles
		for i in range(excess):
			var v = sorted[i]
			var idx: int = active_vehicles.find(v)
			if idx >= 0:
				active_vehicles.remove_at(idx)
			if is_instance_valid(v):
				v.queue_free()


func set_night(on: bool) -> void:
	_night_mode = on
	for v in active_vehicles:
		if v != null and is_instance_valid(v):
			v.set_night_mode(on)


func notify_player_horn(honk_pos: Vector3) -> void:
	for v in active_vehicles:
		if v != null and is_instance_valid(v) and v.global_position.distance_to(honk_pos) < 70.0:
			v.notify_player_horn(honk_pos)
	for p in active_pedestrians:
		if p != null and is_instance_valid(p) and p.global_position.distance_to(honk_pos) < 25.0:
			p.react_to_horn(honk_pos)


func get_traffic_points() -> Array:
	var out: Array = []
	for v in active_vehicles:
		if v != null and is_instance_valid(v):
			out.append({"pos": v.global_position, "kind": String(v.kind)})
	return out


func _process(delta: float) -> void:
	if not enabled:
		return
	var i: int = active_vehicles.size() - 1
	while i >= 0:
		if active_vehicles[i] == null or not is_instance_valid(active_vehicles[i]):
			active_vehicles.remove_at(i)
		i -= 1
	i = active_pedestrians.size() - 1
	while i >= 0:
		if active_pedestrians[i] == null or not is_instance_valid(active_pedestrians[i]):
			active_pedestrians.remove_at(i)
		i -= 1

	# Neighbor list per vehicle
	for v in active_vehicles:
		v.neighbors.clear()
		var vp: Vector3 = v.global_position
		for other in active_vehicles:
			if other == v or other == null or not is_instance_valid(other):
				continue
			var dx: float = vp.x - other.global_position.x
			var dz: float = vp.z - other.global_position.z
			if dx * dx + dz * dz < 6400.0:
				v.neighbors.append(other)
		v.player_ref = target

	# Weather speed factor
	_weather_factor = 1.0
	if weather != null and is_instance_valid(weather):
		if weather.has_method("get_speed_factor_for_traffic"):
			_weather_factor = clampf(float(weather.call("get_speed_factor_for_traffic")), 0.6, 1.0)
		elif weather.has_method("get_grip_multiplier"):
			_weather_factor = clampf(float(weather.call("get_grip_multiplier")) * 1.05, 0.6, 1.0)
	for v in active_vehicles:
		v.weather_speed_factor = _weather_factor

	var origin: Vector3 = _target_pos()
	_pop_timer += delta
	if _pop_timer >= 0.5:
		_pop_timer = 0.0
		i = active_vehicles.size() - 1
		while i >= 0:
			var v = active_vehicles[i]
			var dx: float = v.global_position.x - origin.x
			var dz: float = v.global_position.z - origin.z
			if dx * dx + dz * dz > despawn_radius * despawn_radius:
				active_vehicles.remove_at(i)
				v.queue_free()
			i -= 1
		var to_spawn: int = mini(3, max_vehicles - active_vehicles.size())
		for k in range(to_spawn):
			_spawn_one_vehicle(origin, spawn_min_radius, spawn_max_radius, false)

	_ped_timer += delta
	if _ped_timer >= 1.0:
		_ped_timer = 0.0
		i = active_pedestrians.size() - 1
		while i >= 0:
			var p = active_pedestrians[i]
			var dx: float = p.global_position.x - origin.x
			var dz: float = p.global_position.z - origin.z
			if dx * dx + dz * dz > 260.0 * 260.0:
				active_pedestrians.remove_at(i)
				p.queue_free()
			i -= 1
		var ped_cap: int = mini(40, max_pedestrians)
		var add_n: int = mini(2, ped_cap - active_pedestrians.size())
		for k in range(add_n):
			_spawn_one_pedestrian(origin, 80.0, 220.0)
