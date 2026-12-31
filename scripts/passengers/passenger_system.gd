extends Node3D

## Passenger system: pre-spawned waiting crowds at route stops, boarding at
## stops (bus stopped + doors open), alighting at destination stops, ticket
## punching (B key or auto-conductor) with fare credit.

const PassengerScene = preload("res://scenes/passengers/passenger.tscn")

var bus: Node = null
var route_data: Dictionary = {}
var stops_info: Array = []
var mode_def: Dictionary = {}
var fare_enabled: bool = true
var auto_conductor: bool = false
var satisfaction: float = 92.0
var passengers: Array = []
var waiting_by_stop: Array = []
var onboard: Array = []
var tickets_sold: int = 0
var fares_collected: float = 0.0
var passengers_boarded: int = 0
var passengers_delivered: int = 0
var complaints: Array = []
var _pending_tickets: Array = []
var _seat_used: Dictionary = {}
var _stop_names: Array = []

signal announcement_requested(text: String)
signal ticket_punched(fare: float)
signal stop_completed(stop_idx: int)

func setup(p_bus: Node, p_route_data: Dictionary, p_stops_info: Array, p_mode_def: Dictionary, p_fare_enabled: bool) -> void:
	bus = p_bus
	route_data = p_route_data
	stops_info = p_stops_info
	mode_def = p_mode_def
	fare_enabled = p_fare_enabled
	auto_conductor = _auto_conductor_setting()
	_build_waiting()

func _auto_conductor_setting() -> bool:
	if not Engine.has_singleton("Game"):
		return false
	var s = Game.settings
	if s is Dictionary:
		return bool(s.get("auto_conductor", false))
	return false

func _build_waiting() -> void:
	waiting_by_stop = []
	passengers = []
	onboard = []
	for i in range(stops_info.size()):
		var queue: Array = []
		var count: int = 4 + (i % 3)
		for k in range(count):
			var p: Node = PassengerScene.instantiate()
			add_child(p)
			var nm: String = "Stop " + str(i)
			if i < _stop_names.size():
				nm = String(_stop_names[i])
			var dest_idx: int = (i + 1) % stops_info.size()
			p.setup_passenger(i, i, dest_idx, nm, 20.0, 1000 + i * 10 + k)
			p.spawn_waiting(stops_info[i]["shelter_pos"], 0.0)
			passengers.append(p)
			queue.append(p)
		waiting_by_stop.append(queue)

func get_onboard_count() -> int:
	return onboard.size()

func get_waiting_count() -> int:
	var total: int = 0
	for i in range(waiting_by_stop.size()):
		total += waiting_by_stop[i].size()
	return total

func _seat_anchor_list(key: String) -> Array:
	if bus == null:
		return []
	var v = bus.get(key)
	if v is Array:
		var arr: Array = v
		return arr
	return []

func _free_seat() -> Node3D:
	var seats: Array = _seat_anchor_list("seat_anchors")
	for a in seats:
		if not _seat_used.has(a):
			_seat_used[a] = true
			return a
	var stands: Array = _seat_anchor_list("stand_anchors")
	for a in stands:
		if not _seat_used.has(a):
			_seat_used[a] = true
			return a
	return null

func serve_stop(stop_idx: int) -> void:
	for p in onboard.duplicate():
		if int(p.dest_stop_idx) == stop_idx:
			p.detach_from_bus()
			p.state = "leaving"
			var step: Vector3 = p.global_position + Vector3(0, 0, -2.0)
			p.walk_to_points([step], 1.2, "leaving")
			onboard.erase(p)
			_seat_used.erase(p.assigned_anchor)
			_pending_tickets.erase(p)
			passengers_delivered += 1
			if mode_def.get("fares", true) and not p.ticket_paid:
				tickets_sold += 1
				fares_collected += float(p.fare)
				Career.record_ticket_sale()
	for p in waiting_by_stop[stop_idx].duplicate():
		var anchor: Node3D = _free_seat()
		if anchor == null:
			continue
		p.attach_to_bus(bus)
		var standing: bool = anchor in _seat_anchor_list("stand_anchors")
		p.assign_seat(anchor, standing)
		p.snap_to_assigned_seat()
		p.state = "seated"
		waiting_by_stop[stop_idx].erase(p)
		onboard.append(p)
		passengers_boarded += 1
		if mode_def.get("fares", true) and not p.ticket_paid:
			_pending_tickets.append(p)
	emit_signal("stop_completed", stop_idx)

func punch_pending_ticket() -> void:
	for p in _pending_tickets.duplicate():
		if p.ticket_paid:
			continue
		p.ticket_paid = true
		p.state = "seated"
		p.set_paying_pose(false)
		tickets_sold += 1
		var fare: float = float(p.fare)
		fares_collected += fare
		Career.record_ticket_sale()
		Sound.play_sfx("ticket_punch")
		Sound.play_sfx("cash")
		emit_signal("ticket_punched", fare)
		_pending_tickets.erase(p)

func check_auto_tickets() -> void:
	if not auto_conductor:
		return
	for p in _pending_tickets.duplicate():
		if p.ticket_paid:
			continue
		if p.state == "seated":
			punch_pending_ticket()

func update(dt: float) -> void:
	for p in passengers:
		if p.state == "paying":
			p.patience = maxf(0.0, p.patience - 1.5 * dt)
		elif p.state == "seated" and p.is_standing:
			p.patience = maxf(0.0, p.patience - 0.6 * dt)
	if bus != null:
		for p in onboard:
			if p.state == "seated" and not p.ticket_paid and not auto_conductor and not _pending_tickets.has(p):
				_pending_tickets.append(p)

func get_satisfaction() -> float:
	return satisfaction

func set_stop_names(names: Array) -> void:
	_stop_names = names
	if names.is_empty():
		_stop_names = []
