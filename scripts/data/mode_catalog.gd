extends RefCounted

## The 8 game modes and their rule flags.

const ORDER := [
	"career",
	"free_drive",
	"highway",
	"city_bus",
	"mountain",
	"parking",
	"passenger_mission",
	"time_trial",
]

static var _cache: Dictionary = {}

static func get_all() -> Array:
	var out: Array = []
	for id in ORDER:
		out.append(get_by_id(id))
	return out

static func get_by_id(mode_id: String) -> Dictionary:
	if _cache.is_empty():
		_build()
	if _cache.has(mode_id):
		return _cache[mode_id]
	return _cache["free_drive"]

static func has_mode(mode_id: String) -> bool:
	return ORDER.has(mode_id)

static func is_career(mode_id: String) -> bool:
	return mode_id == "career"

static func _build() -> void:
	_cache = {
		"career": {
			"id": "career",
			"name": "Career Mode",
			"tagline": "Contracts, passengers, expenses and company growth",
			"description": "Drive paid contracts from your owned fleet. Fuel, tolls, repairs and fines are deducted from your company wallet. Earn XP, unlock routes and build a bus empire.",
			"default_route": "bhopal_indore",
			"default_bus": "govt_roadways",
			"career": true,
			"fares": true,
			"tolls": true,
			"fuel": true,
			"repairs_cost": true,
			"fines": true,
			"timed": true,
			"mandatory_stops": false,
			"difficulty": "Progression",
		},
		"free_drive": {
			"id": "free_drive",
			"name": "Free Drive",
			"tagline": "Explore the open roads at your own pace",
			"description": "Pick any bus, any map and roam freely. Try buses you don't own yet. Passengers can still be picked up at stops, with free refueling and repairs at service stations.",
			"default_route": "bhopal_indore",
			"default_bus": "tata_starbus",
			"career": false,
			"fares": true,
			"tolls": false,
			"fuel": false,
			"repairs_cost": false,
			"fines": false,
			"timed": false,
			"mandatory_stops": false,
			"difficulty": "Relaxed",
		},
		"highway": {
			"id": "highway",
			"name": "Highway Mode",
			"tagline": "Fast expressway runs, toll plazas and dense trucks",
			"description": "Point-to-point highway express run against the clock. Heavy highway traffic, toll plazas and strict lane discipline. High-speed cruising without mandatory passenger stops.",
			"default_route": "delhi_agra",
			"default_bus": "volvo_9400",
			"career": false,
			"fares": true,
			"tolls": true,
			"fuel": false,
			"repairs_cost": false,
			"fines": true,
			"timed": true,
			"mandatory_stops": false,
			"difficulty": "Moderate",
		},
		"city_bus": {
			"id": "city_bus",
			"name": "City Bus Mode",
			"tagline": "Urban bus service with stops, signals and rush traffic",
			"description": "Operate a city bus on a busy urban loop. Stop at every city shelter, respect 40 km/h speed limits, obey signals and keep hundreds of daily commuters happy.",
			"default_route": "bhopal_city_loop",
			"default_bus": "tata_starbus",
			"career": false,
			"fares": true,
			"tolls": false,
			"fuel": false,
			"repairs_cost": false,
			"fines": true,
			"timed": true,
			"mandatory_stops": true,
			"difficulty": "Busy",
		},
		"mountain": {
			"id": "mountain",
			"name": "Mountain Driving",
			"tagline": "Hairpins, steep climbs, engine braking and cliff drops",
			"description": "Conquer the Himalayan ghat climb. Steep gradients punish bad gearing, long descents overheat brakes — use engine braking and lower gears. Pass checkpoint gates along the ascent.",
			"default_route": "manali_mountain",
			"default_bus": "govt_roadways",
			"career": false,
			"fares": true,
			"tolls": false,
			"fuel": false,
			"repairs_cost": false,
			"fines": false,
			"timed": true,
			"mandatory_stops": false,
			"difficulty": "Hard",
		},
		"parking": {
			"id": "parking",
			"name": "Parking Challenge",
			"tagline": "4 precision parking trials in the bus depot yard",
			"description": "Four precision tests in the bus depot: forward bay, tight reverse bay, cone slalom into bay and parallel kerb parking. Avoid cones and parked buses, stop inside the highlighted bay and pull the handbrake.",
			"default_route": "bhopal_indore",
			"default_bus": "mini_bus",
			"career": false,
			"fares": false,
			"tolls": false,
			"fuel": false,
			"repairs_cost": false,
			"fines": false,
			"timed": true,
			"mandatory_stops": false,
			"parking": true,
			"difficulty": "Precision",
		},
		"passenger_mission": {
			"id": "passenger_mission",
			"name": "Passenger Transport Missions",
			"tagline": "Charter contracts: deliver target headcount safely",
			"description": "Special charter assignments (weddings, pilgrimages, staff shuttles). Pick up and deliver at least the target number of passengers to the destination with high satisfaction.",
			"default_route": "sagar_bhopal",
			"default_bus": "ashok_leyland_viking",
			"career": false,
			"fares": true,
			"tolls": true,
			"fuel": false,
			"repairs_cost": false,
			"fines": true,
			"timed": true,
			"mandatory_stops": false,
			"charter": true,
			"difficulty": "People-first",
		},
		"time_trial": {
			"id": "time_trial",
			"name": "Time Trial",
			"tagline": "Checkpoint sprint — beat the clock for Gold",
			"description": "Race against the clock through checkpoint gates along the route. Each gate adds bonus seconds. Finish before your countdown reaches zero to win Gold, Silver or Bronze medals.",
			"default_route": "bhopal_indore",
			"default_bus": "bharatbenz_coach",
			"career": false,
			"fares": false,
			"tolls": false,
			"fuel": false,
			"repairs_cost": false,
			"fines": false,
			"timed": true,
			"time_trial": true,
			"mandatory_stops": false,
			"difficulty": "Adrenaline",
		},
	}
