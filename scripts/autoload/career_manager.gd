extends Node

## Autoload "Career": persistent career profile, economy, garage upgrades,
## fleet & hired drivers, loans, XP/levels, achievements and save/load.

signal career_changed
signal achievement_unlocked(title: String, reward_text: String)
signal level_up(new_level: int, title: String)

const BusCatalog = preload("res://scripts/data/bus_catalog.gd")
const RouteCatalog = preload("res://scripts/data/route_catalog.gd")
const GameScript = preload("res://scripts/autoload/game_state.gd")

const DIESEL_PRICE_PER_L := 96.5

const UPGRADE_ORDER := ["engine", "brakes", "tyres", "suspension", "comfort", "economy"]
const UPGRADE_INFO := {
	"engine": {"name": "Engine Tune", "desc": "+12% torque & +4% top speed per level", "base_cost": 28000.0, "max": 5},
	"brakes": {"name": "Air Brake Kit", "desc": "+14% braking force, less fade per level", "base_cost": 18000.0, "max": 5},
	"tyres": {"name": "Radial Tyres", "desc": "+6% road grip (great in rain) per level", "base_cost": 16000.0, "max": 5},
	"suspension": {"name": "Air Suspension", "desc": "Less body roll, smoother ride per level", "base_cost": 20000.0, "max": 5},
	"comfort": {"name": "AC & Seats Comfort", "desc": "Higher satisfaction, +3% fares per level", "base_cost": 24000.0, "max": 5},
	"economy": {"name": "Fuel Injection Tune", "desc": "-7% diesel consumption per level", "base_cost": 22000.0, "max": 5},
}

const DRIVER_POOL := [
	{"name": "Ramesh Yadav", "skill": 0.72, "wage": 1450},
	{"name": "Suresh Sharma", "skill": 0.80, "wage": 1750},
	{"name": "Abdul Kareem", "skill": 0.88, "wage": 1950},
	{"name": "Harpreet Singh", "skill": 0.94, "wage": 2200},
	{"name": "Prakash Patil", "skill": 0.76, "wage": 1550},
	{"name": "Mahesh Verma", "skill": 0.84, "wage": 1820},
	{"name": "Jagdish Bhai", "skill": 0.90, "wage": 2050},
	{"name": "Vikram Rathore", "skill": 0.96, "wage": 2400},
	{"name": "Sanjay Gupta", "skill": 0.78, "wage": 1600},
	{"name": "Deepak Rawat", "skill": 0.86, "wage": 1880},
	{"name": "Anil Chouhan", "skill": 0.82, "wage": 1700},
	{"name": "Rajesh Nair", "skill": 0.92, "wage": 2150},
]

const ACHIEVEMENTS := [
	{"id": "first_ticket", "title": "First Ticket", "desc": "Punch your first passenger ticket", "reward": 2500},
	{"id": "first_trip", "title": "Bharat Shuruat", "desc": "Complete your first career trip", "reward": 10000},
	{"id": "p_100", "title": "100 Yatris", "desc": "Carry 100 passengers in your buses", "reward": 15000},
	{"id": "p_1000", "title": "Crowd Puller", "desc": "Carry 1,000 passengers", "reward": 75000},
	{"id": "km_500", "title": "Highway Regular", "desc": "Drive 500 real route kilometres", "reward": 12000},
	{"id": "km_2000", "title": "Lakh Patra Express", "desc": "Drive 2,000 real route kilometres", "reward": 45000},
	{"id": "money_10l", "title": "LakhPati", "desc": "Accumulate ₹10,00,000 in bank", "reward": 20000},
	{"id": "money_1cr", "title": "Crorepati Owner", "desc": "Accumulate ₹1,00,00,000 in bank", "reward": 100000},
	{"id": "own_2", "title": "Two-Bus Fleet", "desc": "Own at least 2 different buses", "reward": 20000},
	{"id": "own_5", "title": "Regional Operator", "desc": "Own at least 5 different buses", "reward": 80000},
	{"id": "all_buses", "title": "Bharat Fleet Collector", "desc": "Own all 10 bus models", "reward": 250000},
	{"id": "driver_1", "title": "Bada Sahab", "desc": "Hire and assign your first driver", "reward": 15000},
	{"id": "driver_5", "title": "Transport Tycoon", "desc": "Have 5 assigned drivers on routes", "reward": 60000},
	{"id": "smooth", "title": "Smooth Operator", "desc": "Finish a trip with 95%+ satisfaction and 0 collisions", "reward": 25000},
	{"id": "night_50", "title": "Night Owl", "desc": "Drive 50 route km at night", "reward": 15000},
	{"id": "monsoon", "title": "Monsoon Warrior", "desc": "Complete a trip in rain or thunderstorm", "reward": 18000},
	{"id": "mountain_king", "title": "Himalayan Sherpa", "desc": "Complete the Manali Mountain Route in career", "reward": 60000},
	{"id": "horn_500", "title": "Horn OK Please", "desc": "Sound your horn 500 times (classic Indian driver!)", "reward": 5000},
	{"id": "upgrade_3", "title": "Mechanic's Pride", "desc": "Fully max any upgrade to level 5", "reward": 20000},
	{"id": "gold_medal", "title": "Speed Racer", "desc": "Win a Gold medal in Time Trial", "reward": 30000},
]

var save_path: String = "user://career_save.json"

var money: float = 150000.0
var xp: int = 0
var level: int = 1
var company_name: String = "Bharat Yatra Travels"
var owned_buses: Dictionary = {}
var selected_bus_id: String = "mini_bus"
var unlocked_routes: Array = []
var drivers_hired: Array = []
var next_driver_id: int = 1
var bank_loan: float = 0.0
var day: int = 1
var stats: Dictionary = {}
var achievements: Dictionary = {}
var time_trial_best: Dictionary = {}

func _ready() -> void:
	load_game()

static func default_stats() -> Dictionary:
	return {
		"total_km": 0.0,
		"passengers_carried": 0,
		"passengers_delivered": 0,
		"tickets_sold": 0,
		"collisions": 0,
		"trips_completed": 0,
		"tolls_paid": 0,
		"night_km": 0.0,
		"rain_km": 0.0,
		"horn_presses": 0,
		"earned_total": 0.0,
		"fuel_used_l": 0.0,
		"gold_medals": 0,
	}

func reset_career() -> void:
	money = 150000.0
	xp = 0
	level = 1
	company_name = "Bharat Yatra Travels"
	owned_buses = {}
	# Starter bus: Mini Bus with used condition so player begins driving immediately.
	owned_buses["mini_bus"] = _fresh_bus_state("mini_bus", 82.0, 0.65)
	selected_bus_id = "mini_bus"
	unlocked_routes = []
	drivers_hired = []
	next_driver_id = 1
	bank_loan = 0.0
	day = 1
	stats = default_stats()
	achievements = {}
	time_trial_best = {}
	_refresh_unlocked_routes()
	save_game()
	career_changed.emit()

func _fresh_bus_state(bus_id: String, condition: float = 100.0, fuel_frac: float = 1.0) -> Dictionary:
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	var upg := {}
	for u in UPGRADE_ORDER:
		upg[u] = 0
	return {
		"condition": condition,
		"fuel": float(spec.get("fuel_capacity", 150.0)) * fuel_frac,
		"livery": 0,
		"odometer_km": 0.0,
		"count": 1,
		"upgrades": upg,
	}

func _init_defaults_if_needed() -> void:
	if owned_buses.is_empty():
		owned_buses["mini_bus"] = _fresh_bus_state("mini_bus", 82.0, 0.65)
		selected_bus_id = "mini_bus"
	if stats.is_empty():
		stats = default_stats()
	_refresh_unlocked_routes()

static func xp_for_level(lvl: int) -> int:
	return int((lvl - 1) * lvl * 250)

static func compute_level_for_xp(x: int) -> int:
	var l := 1
	while l < 20 and x >= xp_for_level(l + 1):
		l += 1
	return l

func get_xp_progress() -> Dictionary:
	var cur_base := xp_for_level(level)
	var next_base := xp_for_level(mini(20, level + 1))
	var ratio := 1.0 if level >= 20 else float(xp - cur_base) / float(maxi(1, next_base - cur_base))
	return {"level": level, "xp": xp, "cur_base": cur_base, "next_xp": next_base, "ratio": clampf(ratio, 0.0, 1.0)}

func get_driver_title() -> String:
	var titles := ["Novice Driver", "License Holder", "Roadways Driver", "Intercity Captain", "Highway Specialist", "Fleet Owner", "Transport Baron", "Bus Tycoon"]
	var idx := clampi(int((level - 1) / 2.5), 0, titles.size() - 1)
	return titles[idx]

func get_selected_bus_id() -> String:
	_init_defaults_if_needed()
	if owned_buses.has(selected_bus_id):
		return selected_bus_id
	for k in owned_buses.keys():
		selected_bus_id = String(k)
		return selected_bus_id
	return "mini_bus"

func select_bus(bus_id: String) -> void:
	if owned_buses.has(bus_id):
		selected_bus_id = bus_id
		save_game()
		career_changed.emit()

func get_bus_livery(bus_id: String) -> int:
	if owned_buses.has(bus_id):
		return int(owned_buses[bus_id].get("livery", 0))
	return 0

func set_bus_livery(bus_id: String, livery_idx: int) -> void:
	if owned_buses.has(bus_id):
		owned_buses[bus_id]["livery"] = livery_idx
		save_game()
		career_changed.emit()

func owns_bus(bus_id: String) -> bool:
	return owned_buses.has(bus_id)

func get_owned_bus_state(bus_id: String) -> Dictionary:
	if not owned_buses.has(bus_id):
		owned_buses[bus_id] = _fresh_bus_state(bus_id)
	return owned_buses[bus_id]

func get_owned_list() -> Array:
	var out: Array = []
	for b in BusCatalog.get_all():
		var id := String(b["id"])
		if owned_buses.has(id):
			out.append({"spec": b, "state": owned_buses[id], "id": id})
	return out

func is_route_unlocked(route_id: String) -> bool:
	_init_defaults_if_needed()
	var r: Dictionary = RouteCatalog.get_by_id(route_id)
	if r.is_empty():
		return false
	if bool(r.get("career_enabled", false)) == false:
		return true
	return int(r.get("unlock_level", 1)) <= level or unlocked_routes.has(route_id)

func _refresh_unlocked_routes() -> void:
	for r in RouteCatalog.get_all():
		if bool(r.get("career_enabled", false)) and int(r.get("unlock_level", 1)) <= level:
			if not unlocked_routes.has(r["id"]):
				unlocked_routes.append(r["id"])

func bus_upgrade_level(bus_id: String, upg_id: String) -> int:
	if not owned_buses.has(bus_id):
		return 0
	var u: Dictionary = owned_buses[bus_id].get("upgrades", {})
	return int(u.get(upg_id, 0))

func get_upgrade_cost(bus_id: String, upg_id: String) -> float:
	if not UPGRADE_INFO.has(upg_id) or not BusCatalog.has_id(bus_id):
		return 99999999.0
	var lvl := bus_upgrade_level(bus_id, upg_id)
	var base := float(UPGRADE_INFO[upg_id]["base_cost"])
	var tier_mult := maxf(0.8, sqrt(float(BusCatalog.get_by_id(bus_id)["price"]) / 3000000.0))
	return round(base * (float(lvl) + 1.0) * tier_mult / 100.0) * 100.0

func buy_upgrade(bus_id: String, upg_id: String) -> Dictionary:
	if not owned_buses.has(bus_id):
		return {"ok": false, "msg": "You do not own this bus yet."}
	if not UPGRADE_INFO.has(upg_id):
		return {"ok": false, "msg": "Unknown upgrade."}
	var info: Dictionary = UPGRADE_INFO[upg_id]
	var lvl := bus_upgrade_level(bus_id, upg_id)
	if lvl >= int(info["max"]):
		return {"ok": false, "msg": "Upgrade already at maximum level."}
	var cost := get_upgrade_cost(bus_id, upg_id)
	if money < cost:
		return {"ok": false, "msg": "Insufficient funds — need " + GameScript.format_inr(cost)}
	money -= cost
	owned_buses[bus_id]["upgrades"][upg_id] = lvl + 1
	save_game()
	evaluate_achievements()
	career_changed.emit()
	return {"ok": true, "msg": String(info["name"]) + " upgraded to Lv " + str(lvl + 1)}

func buy_bus(bus_id: String) -> Dictionary:
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	if spec.is_empty():
		return {"ok": false, "msg": "Unknown bus model."}
	var price := float(spec["price"])
	if money < price:
		return {"ok": false, "msg": "Need " + GameScript.format_inr(price) + " (you have " + GameScript.format_inr(money) + ")."}
	money -= price
	if owned_buses.has(bus_id):
		owned_buses[bus_id]["count"] = int(owned_buses[bus_id].get("count", 1)) + 1
		# Refresh condition of primary unit a little by trading in? Keep primary unchanged.
	else:
		owned_buses[bus_id] = _fresh_bus_state(bus_id, 100.0, 1.0)
	selected_bus_id = bus_id
	save_game()
	evaluate_achievements()
	career_changed.emit()
	return {"ok": true, "msg": spec["name"] + " added to your fleet!"}

func sell_bus(bus_id: String) -> Dictionary:
	if not owned_buses.has(bus_id):
		return {"ok": false, "msg": "You do not own this bus."}
	if owned_buses.size() <= 1 and int(owned_buses[bus_id].get("count", 1)) <= 1:
		return {"ok": false, "msg": "Keep at least one bus so you can still drive!"}
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	var st: Dictionary = owned_buses[bus_id]
	var value := float(spec["price"]) * 0.65 * (0.55 + 0.45 * float(st["condition"]) / 100.0)
	if int(st.get("count", 1)) > 1:
		st["count"] = int(st["count"]) - 1
	else:
		owned_buses.erase(bus_id)
	# Unassign any drivers using excess units of this model
	_rebalance_driver_assignments(bus_id)
	money += value
	selected_bus_id = get_selected_bus_id()
	save_game()
	career_changed.emit()
	return {"ok": true, "msg": "Sold 1 unit for " + GameScript.format_inr(value)}

func repair_cost(bus_id: String) -> float:
	if not owned_buses.has(bus_id):
		return 0.0
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	var cond := float(owned_buses[bus_id].get("condition", 100.0))
	return round((100.0 - cond) * float(spec["price"]) / 45000.0)

func repair_bus(bus_id: String) -> Dictionary:
	if not owned_buses.has(bus_id):
		return {"ok": false, "msg": "Bus not owned."}
	var cost := repair_cost(bus_id)
	if cost < 1.0:
		return {"ok": false, "msg": "Bus condition is already 100%."}
	if money < cost:
		return {"ok": false, "msg": "Insufficient funds for repair (" + GameScript.format_inr(cost) + ")."}
	money -= cost
	owned_buses[bus_id]["condition"] = 100.0
	save_game()
	career_changed.emit()
	return {"ok": true, "msg": "Repaired to 100% for " + GameScript.format_inr(cost), "cost": cost}

func refuel_cost(bus_id: String) -> float:
	if not owned_buses.has(bus_id):
		return 0.0
	var spec: Dictionary = BusCatalog.get_by_id(bus_id)
	var cap := float(spec["fuel_capacity"])
	var cur := float(owned_buses[bus_id].get("fuel", 0.0))
	return ceil(maxf(0.0, cap - cur) * DIESEL_PRICE_PER_L)

func refuel_bus(bus_id: String) -> Dictionary:
	if not owned_buses.has(bus_id):
		return {"ok": false, "msg": "Bus not owned."}
	var cost := refuel_cost(bus_id)
	if cost < 1.0:
		return {"ok": false, "msg": "Fuel tank is already full."}
	if money < cost:
		# Partial affordable fill so you are never stranded!
		var litres := floorf(money / DIESEL_PRICE_PER_L)
		if litres < 1.0:
			return {"ok": false, "msg": "Not enough cash for even 1 litre of diesel."}
		owned_buses[bus_id]["fuel"] = float(owned_buses[bus_id]["fuel"]) + litres
		money -= litres * DIESEL_PRICE_PER_L
		save_game()
		career_changed.emit()
		return {"ok": true, "msg": "Refuelled %d L for %s (partial — low cash)" % [int(litres), GameScript.format_inr(litres * DIESEL_PRICE_PER_L)], "cost": litres * DIESEL_PRICE_PER_L}
	owned_buses[bus_id]["fuel"] = float(BusCatalog.get_by_id(bus_id)["fuel_capacity"])
	money -= cost
	save_game()
	career_changed.emit()
	return {"ok": true, "msg": "Tank full for " + GameScript.format_inr(cost), "cost": cost}

## Called mid-trip at petrol pump when fuel is paid from career wallet immediately.
func pay_career_expense(amount: float) -> bool:
	# Allow negative trip spending down to -50,000 emergency credit so player never soft-locks on road
	if money - amount < -50000.0:
		return false
	money -= amount
	return true

func get_modified_spec(bus_id: String) -> Dictionary:
	var spec: Dictionary = BusCatalog.get_by_id(bus_id).duplicate(true)
	if spec.is_empty():
		spec = BusCatalog.get_all()[0].duplicate(true)
	if not owned_buses.has(bus_id):
		return spec
	var u: Dictionary = owned_buses[bus_id]["upgrades"]
	var eng := int(u.get("engine", 0))
	spec["engine_force_base"] = float(spec["engine_force_base"]) * (1.0 + 0.12 * eng)
	spec["top_speed_kmh"] = float(spec["top_speed_kmh"]) * (1.0 + 0.04 * eng)
	spec["power_hp"] = int(spec["power_hp"]) * (1.0 + 0.08 * eng)
	var brk := int(u.get("brakes", 0))
	spec["brake_base"] = float(spec["brake_base"]) * (1.0 + 0.14 * brk)
	spec["handbrake_force"] = float(spec["handbrake_force"]) * (1.0 + 0.10 * brk)
	spec["brake_fade_resist"] = brk * 0.12
	spec["tyre_grip_bonus"] = 1.0 + 0.06 * int(u.get("tyres", 0))
	spec["susp_stiffness"] = float(spec["susp_stiffness"]) * (1.0 + 0.10 * int(u.get("suspension", 0)))
	spec["susp_damp_r"] = float(spec["susp_damp_r"]) * (1.0 + 0.10 * int(u.get("suspension", 0)))
	spec["comfort_level"] = int(u.get("comfort", 0)) + int(u.get("suspension", 0)) * 0.5
	spec["fare_multiplier"] = 1.0 + 0.03 * int(u.get("comfort", 0))
	spec["fuel_rate"] = float(spec["fuel_rate"]) * (1.0 - 0.07 * int(u.get("economy", 0)))
	return spec

# ---------------- Fleet & Hired Drivers ----------------

func get_driver_candidates() -> Array:
	var out: Array = []
	for i in range(DRIVER_POOL.size()):
		var cand: Dictionary = DRIVER_POOL[i]
		var already := false
		for d in drivers_hired:
			if String(d["name"]) == String(cand["name"]):
				already = true
				break
		if not already:
			out.append({"index": i, "name": cand["name"], "skill": cand["skill"], "wage": cand["wage"], "fee": 8000})
	return out

func hire_candidate(index: int) -> Dictionary:
	if index < 0 or index >= DRIVER_POOL.size():
		return {"ok": false, "msg": "Invalid candidate."}
	var cand: Dictionary = DRIVER_POOL[index]
	for d in drivers_hired:
		if String(d["name"]) == String(cand["name"]):
			return {"ok": false, "msg": cand["name"] + " is already on your staff."}
	if money < 8000.0:
		return {"ok": false, "msg": "Hiring signing bonus is ₹8,000 — insufficient funds."}
	money -= 8000.0
	var entry := {
		"id": next_driver_id,
		"name": cand["name"],
		"skill": cand["skill"],
		"wage": cand["wage"],
		"bus_id": "",
		"route_id": "",
	}
	next_driver_id += 1
	drivers_hired.append(entry)
	save_game()
	career_changed.emit()
	return {"ok": true, "msg": "Hired " + String(cand["name"]) + ". Assign a bus & route!"}

func _count_assigned_drivers_for_bus(bus_id: String, exclude_driver_id: int = -1) -> int:
	var c := 0
	for d in drivers_hired:
		if String(d["bus_id"]) == bus_id and int(d["id"]) != exclude_driver_id:
			c += 1
	return c

func assign_driver(driver_id: int, bus_id: String, route_id: String) -> Dictionary:
	var target: Dictionary = {}
	for d in drivers_hired:
		if int(d["id"]) == driver_id:
			target = d
			break
	if target.is_empty():
		return {"ok": false, "msg": "Driver not found."}
	if bus_id == "" and route_id == "":
		target["bus_id"] = ""
		target["route_id"] = ""
		save_game()
		career_changed.emit()
		return {"ok": true, "msg": "Driver moved to standby (unassigned)."}
	if not owned_buses.has(bus_id):
		return {"ok": false, "msg": "You must own a " + String(BusCatalog.get_by_id(bus_id).get("name", bus_id)) + " to assign this driver."}
	if not is_route_unlocked(route_id):
		return {"ok": false, "msg": "Route is locked for your career level."}
	var owned_count := int(owned_buses[bus_id].get("count", 1))
	var already := _count_assigned_drivers_for_bus(bus_id, driver_id)
	if already >= owned_count:
		return {"ok": false, "msg": "No spare unit of this bus — buy another unit or choose another model."}
	target["bus_id"] = bus_id
	target["route_id"] = route_id
	save_game()
	evaluate_achievements()
	career_changed.emit()
	return {"ok": true, "msg": String(target["name"]) + " assigned to " + String(BusCatalog.get_by_id(bus_id)["name"])}

func dismiss_driver(driver_id: int) -> Dictionary:
	for i in range(drivers_hired.size()):
		if int(drivers_hired[i]["id"]) == driver_id:
			var nm := String(drivers_hired[i]["name"])
			drivers_hired.remove_at(i)
			save_game()
			career_changed.emit()
			return {"ok": true, "msg": "Dismissed " + nm}
	return {"ok": false, "msg": "Driver not found."}

func _rebalance_driver_assignments(bus_id: String) -> void:
	var owned_count := int(owned_buses.get(bus_id, {}).get("count", 0))
	var kept := 0
	for d in drivers_hired:
		if String(d["bus_id"]) == bus_id:
			if kept < owned_count:
				kept += 1
			else:
				d["bus_id"] = ""
				d["route_id"] = ""

## Simulates one shift for each assigned hired driver. Returns full financial breakdown.
func simulate_fleet_shift() -> Dictionary:
	var trips: Array = []
	var total_income := 0.0
	var total_expense := 0.0
	for d in drivers_hired:
		var bus_id := String(d["bus_id"])
		var route_id := String(d["route_id"])
		if bus_id == "" or route_id == "" or not owned_buses.has(bus_id):
			continue
		var spec: Dictionary = BusCatalog.get_by_id(bus_id)
		var route: Dictionary = RouteCatalog.get_by_id(route_id)
		if route.is_empty():
			continue
		var st: Dictionary = owned_buses[bus_id]
		var cond := float(st["condition"])
		var skill := float(d["skill"])
		var km := float(route["real_distance_km"])
		var fare_rev := km * (3.2 + float(spec["per_km_fare"]) * 9.0) * (0.7 + skill * 0.6) * clampf(cond / 100.0, 0.4, 1.0)
		var contract_rev := float(route["base_reward"]) * (0.45 + skill * 0.45) * (km / 195.0)
		var income := roundf(fare_rev + contract_rev)
		var fuel_l := km * (float(spec["fuel_rate"]) / 38.0)
		var fuel_cost := roundf(fuel_l * DIESEL_PRICE_PER_L)
		var wage := float(d["wage"])
		var maint := roundf((100.0 - cond) * 14.0 + 900.0)
		var expense := fuel_cost + wage + maint
		var net := income - expense
		total_income += income
		total_expense += expense
		money += net
		# Wear bus & refill fuel for next shift
		st["condition"] = maxf(22.0, cond - 2.2)
		st["fuel"] = float(spec["fuel_capacity"])
		st["odometer_km"] = float(st["odometer_km"]) + km
		trips.append({
			"driver": d["name"], "bus": spec["name"], "route": route["name"],
			"income": income, "expense": expense, "net": net, "wage": wage, "fuel_cost": fuel_cost, "maint": maint,
		})
	# Auto-EMI on bank loan when running fleet day
	var emi := 0.0
	if bank_loan > 0.0 and money > bank_loan * 0.05:
		emi = minf(bank_loan, minf(money * 0.15, maxf(5000.0, bank_loan * 0.08)))
		bank_loan = maxf(0.0, bank_loan - emi)
		money -= emi
		total_expense += emi
	return {"trips": trips, "total_income": total_income, "total_expense": total_expense, "net": total_income - total_expense, "emi": emi}

func run_fleet_day() -> Dictionary:
	day += 1
	var res := simulate_fleet_shift()
	stats["earned_total"] = float(stats.get("earned_total", 0.0)) + maxf(0.0, float(res["net"]))
	save_game()
	evaluate_achievements()
	career_changed.emit()
	return res

func take_loan(amount: float) -> Dictionary:
	var allowed := [200000.0, 500000.0, 1000000.0]
	if not allowed.has(amount):
		return {"ok": false, "msg": "Invalid loan amount."}
	if bank_loan + amount > 1000000.0:
		return {"ok": false, "msg": "Maximum total loan limit is ₹10,00,000."}
	bank_loan += amount * 1.05
	money += amount
	save_game()
	career_changed.emit()
	return {"ok": true, "msg": "Loan of " + GameScript.format_inr(amount) + " approved (5% interest)." }

func repay_loan(amount: float) -> Dictionary:
	if bank_loan <= 0.0:
		return {"ok": false, "msg": "No active loan to repay."}
	var pay := minf(amount, minf(bank_loan, money))
	if pay <= 0.0:
		return {"ok": false, "msg": "Insufficient balance to repay."}
	money -= pay
	bank_loan = maxf(0.0, bank_loan - pay)
	save_game()
	career_changed.emit()
	return {"ok": true, "msg": "Repaid " + GameScript.format_inr(pay)}

# ---------------- Trip Completion, XP, Achievements ----------------

func add_xp(amount: int) -> bool:
	var old_level := level
	xp += maxi(0, amount)
	level = compute_level_for_xp(xp)
	_refresh_unlocked_routes()
	if level > old_level:
		level_up.emit(level, get_driver_title())
		return true
	return false

func complete_trip(result: Dictionary) -> Dictionary:
	_init_defaults_if_needed()
	var route_id := String(result.get("route_id", "bhopal_indore"))
	var route: Dictionary = RouteCatalog.get_by_id(route_id)
	var stars := int(result.get("stars", 3))
	var sat := float(result.get("satisfaction", 80.0))
	var on_time := bool(result.get("on_time", true))
	var success := bool(result.get("success", true))
	var km_real := float(result.get("real_km", route.get("real_distance_km", 100.0)))

	var contract_base := float(route.get("base_reward", 15000)) * (0.35 if not success else 1.0)
	if bool(result.get("use_custom_reward", false)):
		contract_base = float(result.get("custom_reward", contract_base))
	var on_time_bonus := roundf(contract_base * 0.20) if (on_time and success) else 0.0
	var sat_bonus := roundf(contract_base * 0.25 * clampf((sat - 50.0) / 50.0, 0.0, 1.0)) if success else 0.0
	var bonus_total := on_time_bonus + sat_bonus
	money += bonus_total
	stats["trips_completed"] = int(stats["trips_completed"]) + (1 if success else 0)
	stats["total_km"] = float(stats["total_km"]) + km_real
	stats["passengers_carried"] = int(stats["passengers_carried"]) + int(result.get("passengers_boarded", 0))
	stats["passengers_delivered"] = int(stats["passengers_delivered"]) + int(result.get("passengers_delivered", 0))
	stats["tickets_sold"] = int(stats["tickets_sold"]) + int(result.get("tickets_sold", 0))
	stats["collisions"] = int(stats["collisions"]) + int(result.get("collisions", 0))
	stats["night_km"] = float(stats["night_km"]) + float(result.get("night_km", 0.0))
	stats["rain_km"] = float(stats["rain_km"]) + float(result.get("rain_km", 0.0))
	stats["fuel_used_l"] = float(stats["fuel_used_l"]) + float(result.get("fuel_used_l", 0.0))
	stats["earned_total"] = float(stats["earned_total"]) + maxf(0.0, float(result.get("fares", 0.0))) + bonus_total
	if String(result.get("weather", "clear")) in ["rain", "thunderstorm"] and success:
		# handled by achievement via flag below
		stats["last_rain_trip"] = true
	if String(route_id) == "manali_mountain" and success and sat >= 50.0:
		stats["manali_done"] = true

	var xp_gain := int(round(km_real * 0.85 + int(result.get("passengers_delivered", 0)) * 6.0 + stars * 110.0 + (120.0 if on_time and success else 0.0)))
	if not success:
		xp_gain = int(xp_gain * 0.35)
	var leveled := add_xp(xp_gain)

	# Save bus wear, odometer & fuel
	var bus_id := String(result.get("bus_id", selected_bus_id))
	if owned_buses.has(bus_id):
		var st: Dictionary = owned_buses[bus_id]
		st["condition"] = clampf(float(result.get("final_condition", st["condition"])), 5.0, 100.0)
		st["fuel"] = maxf(0.0, float(result.get("final_fuel", st["fuel"])))
		st["odometer_km"] = float(st["odometer_km"]) + km_real

	# Hired drivers work while you drive
	var fleet_res := simulate_fleet_shift()

	var unlocked_now := evaluate_achievements()
	save_game()
	career_changed.emit()
	return {
		"contract_base": contract_base if success else contract_base * 0.35,
		"on_time_bonus": on_time_bonus,
		"satisfaction_bonus": sat_bonus,
		"xp_gain": xp_gain,
		"leveled_up": leveled,
		"level": level,
		"fleet_net": float(fleet_res["net"]),
		"fleet_trips": fleet_res["trips"].size(),
		"achievements": unlocked_now,
	}

func record_time_trial(route_id: String, time_sec: float, medal: String) -> bool:
	var is_best := false
	if not time_trial_best.has(route_id) or time_sec < float(time_trial_best[route_id]):
		time_trial_best[route_id] = time_sec
		is_best = true
	if medal == "Gold":
		stats["gold_medals"] = int(stats.get("gold_medals", 0)) + 1
	save_game()
	evaluate_achievements()
	return is_best

func record_horn_press() -> void:
	stats["horn_presses"] = int(stats.get("horn_presses", 0)) + 1

func record_collision() -> void:
	stats["collisions"] = int(stats.get("collisions", 0)) + 1

func record_ticket_sale() -> void:
	# Realtime ticket counter (also aggregated in trip result — don't double count career total; use for instant achievement)
	if not achievements.has("first_ticket"):
		achievements["first_ticket"] = true
		money += 2500.0
		achievement_unlocked.emit("First Ticket", "+₹2,500")
		save_game()

func evaluate_achievements() -> Array:
	var newly: Array = []
	for a in ACHIEVEMENTS:
		var id := String(a["id"])
		if achievements.has(id):
			continue
		var ok := false
		match id:
			"first_ticket": ok = int(stats["tickets_sold"]) > 0
			"first_trip": ok = int(stats["trips_completed"]) >= 1
			"p_100": ok = int(stats["passengers_carried"]) >= 100
			"p_1000": ok = int(stats["passengers_carried"]) >= 1000
			"km_500": ok = float(stats["total_km"]) >= 500.0
			"km_2000": ok = float(stats["total_km"]) >= 2000.0
			"money_10l": ok = money >= 1000000.0
			"money_1cr": ok = money >= 10000000.0
			"own_2": ok = owned_buses.size() >= 2
			"own_5": ok = owned_buses.size() >= 5
			"all_buses": ok = owned_buses.size() >= 10
			"driver_1": ok = _assigned_driver_count() >= 1
			"driver_5": ok = _assigned_driver_count() >= 5
			"smooth": ok = bool(stats.get("last_smooth_trip", false))
			"night_50": ok = float(stats["night_km"]) >= 50.0
			"monsoon": ok = bool(stats.get("last_rain_trip", false))
			"mountain_king": ok = bool(stats.get("manali_done", false))
			"horn_500": ok = int(stats["horn_presses"]) >= 500
			"upgrade_3": ok = _has_max_upgrade()
			"gold_medal": ok = int(stats.get("gold_medals", 0)) >= 1
		if ok:
			achievements[id] = true
			var reward := float(a["reward"])
			money += reward
			newly.append(a)
			achievement_unlocked.emit(String(a["title"]), "Reward +" + GameScript.format_inr(reward))
	# Reset per-trip flags so they reflect only latest trip going forward
	stats["last_smooth_trip"] = false
	return newly

func _assigned_driver_count() -> int:
	var c := 0
	for d in drivers_hired:
		if String(d["bus_id"]) != "":
			c += 1
	return c

func _has_max_upgrade() -> bool:
	for bid in owned_buses.keys():
		for u in UPGRADE_ORDER:
			if bus_upgrade_level(String(bid), u) >= 5:
				return true
	return false

func mark_smooth_trip() -> void:
	stats["last_smooth_trip"] = true

# ---------------- Save / Load ----------------

func serialize() -> Dictionary:
	return {
		"version": 1,
		"money": money, "xp": xp, "level": level, "company_name": company_name,
		"owned_buses": owned_buses, "selected_bus_id": selected_bus_id,
		"unlocked_routes": unlocked_routes, "drivers_hired": drivers_hired,
		"next_driver_id": next_driver_id, "bank_loan": bank_loan, "day": day,
		"stats": stats, "achievements": achievements, "time_trial_best": time_trial_best,
	}

func deserialize(d: Dictionary) -> void:
	money = float(d.get("money", 150000.0))
	xp = int(d.get("xp", 0))
	level = maxi(1, compute_level_for_xp(xp))
	company_name = String(d.get("company_name", "Bharat Yatra Travels"))
	owned_buses = d.get("owned_buses", {}).duplicate(true)
	selected_bus_id = String(d.get("selected_bus_id", "mini_bus"))
	unlocked_routes = d.get("unlocked_routes", []).duplicate(true)
	drivers_hired = d.get("drivers_hired", []).duplicate(true)
	next_driver_id = int(d.get("next_driver_id", 1))
	bank_loan = float(d.get("bank_loan", 0.0))
	day = int(d.get("day", 1))
	stats = default_stats()
	for k in d.get("stats", {}).keys():
		stats[k] = d["stats"][k]
	achievements = d.get("achievements", {}).duplicate(true)
	time_trial_best = d.get("time_trial_best", {}).duplicate(true)
	_init_defaults_if_needed()

func save_game() -> void:
	if save_path == "":
		return
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(serialize(), "\t"))
	f.close()

func load_game() -> void:
	if save_path == "" or not FileAccess.file_exists(save_path):
		_init_defaults_if_needed()
		return
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		_init_defaults_if_needed()
		return
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		deserialize(parsed)
	else:
		_init_defaults_if_needed()
