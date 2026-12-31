extends RefCounted

## Road & lane graph for Indian left-hand traffic.
## - Nodes are shared junction positions; roads connect pairs of nodes.
## - Every road is split into directed lane polylines offset to the LEFT of travel.
## - Lane connectors (cubic Beziers) join lanes smoothly across junctions.
## Pure RefCounted data/math class: usable headless, in tests and in traffic AI.

var nodes: Dictionary = {}
var node_ids: Array = []
var roads: Dictionary = {}
var road_order: Array = []
var lane_paths: Array = []
var node_out_lanes: Dictionary = {}
var lane_next: Dictionary = {}
var lane_weights: Dictionary = {}
var connections: Dictionary = {}

## Signals, crossings & POIs registered by WorldBuilder for AI + HUD + minimap.
var signals_by_node: Dictionary = {}
var rail_crossings: Array = []
var speed_bumps: Array = []
var pois: Array = []

static func left_vec(forward: Vector3) -> Vector3:
	var f := Vector3(forward.x, 0.0, forward.z)
	if f.length_squared() < 0.00001:
		f = Vector3(0, 0, -1)
	f = f.normalized()
	# In Godot (+X right, +Y up, -Z forward), UP.cross(forward) is LEFT (-X when facing -Z).
	return Vector3.UP.cross(f).normalized()

static func right_vec(forward: Vector3) -> Vector3:
	return -left_vec(forward)

func add_node(id: String, pos: Vector3) -> void:
	if not nodes.has(id):
		node_ids.append(id)
	nodes[id] = pos

func add_road(cfg: Dictionary) -> String:
	var rid := String(cfg["id"])
	var a_id := String(cfg["a"])
	var b_id := String(cfg["b"])
	if not nodes.has(a_id) or not nodes.has(b_id):
		push_warning("Road " + rid + " references missing node")
		return rid
	var pa: Vector3 = nodes[a_id]
	var pb: Vector3 = nodes[b_id]
	var lanes_total := int(cfg.get("lanes", 2))
	var lane_w := float(cfg.get("lane_width", 3.4))
	if lanes_total < 2:
		lanes_total = 2
	if lanes_total % 2 != 0:
		lanes_total += 1
	var width := float(cfg.get("width", lanes_total * lane_w))
	lane_w = width / float(lanes_total)

	var flat_chord := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
	var span := flat_chord.length()
	var chord_dir := flat_chord.normalized() if span > 0.01 else Vector3(0, 0, -1)
	var perp := Vector3(-chord_dir.z, 0.0, chord_dir.x)
	var lateral_offset := float(cfg.get("lateral_offset", 0.0))
	var curve_amp := float(cfg.get("curvature_amp", 0.0))
	var curve_freq := float(cfg.get("curvature_freq", 2.0))
	var elev_wave := float(cfg.get("height_wave", 0.0))
	var n := maxi(16, int(span / 7.0))

	var pts := PackedVector3Array()
	var cum := PackedFloat32Array()
	var tans := PackedVector3Array()
	pts.resize(n + 1)
	cum.resize(n + 1)
	tans.resize(n + 1)
	var acc := 0.0
	for i in range(n + 1):
		var u := float(i) / float(n)
		var env := sin(PI * u)
		var lat := lateral_offset * env + curve_amp * sin(TAU * curve_freq * u) * env
		var p := pa.lerp(pb, u) + perp * lat
		p.y += elev_wave * sin(TAU * u) * env
		pts[i] = p
		if i > 0:
			acc += pts[i - 1].distance_to(pts[i])
		cum[i] = acc

	for i in range(n + 1):
		var i0 := maxi(0, i - 1)
		var i1 := mini(n, i + 1)
		var t := (pts[i1] - pts[i0]).normalized()
		tans[i] = t

	roads[rid] = {
		"id": rid,
		"name": String(cfg.get("name", rid)),
		"kind": String(cfg.get("kind", "highway")),
		"a": a_id,
		"b": b_id,
		"lanes": lanes_total,
		"lane_width": lane_w,
		"width": width,
		"speed_limit": float(cfg.get("speed_limit", 80.0)),
		"points": pts,
		"tangents": tans,
		"cum_dist": cum,
		"length": acc,
		"no_traffic": bool(cfg.get("no_traffic", false)),
	}
	road_order.append(rid)

	# Build directed left-hand lanes.
	# dir = +1 travels a -> b; dir = -1 travels b -> a.
	# lane_idx 0 = inner lane next to center line (fast/overtaking lane in India).
	# Higher lane_idx = outer kerb-side lane (slow lane; buses & trucks keep left).
	var per_dir := lanes_total / 2
	for dir in [1, -1]:
		for li in range(per_dir):
			var lpts := PackedVector3Array()
			var lcum := PackedFloat32Array()
			var offset_dist := (float(li) + 0.5) * lane_w
			var order_indices: Array = []
			if dir == 1:
				for i in range(n + 1):
					order_indices.append(i)
			else:
				for i in range(n, -1, -1):
					order_indices.append(i)
			var lac := 0.0
			for k in range(order_indices.size()):
				var idx: int = order_indices[k]
				var p: Vector3 = pts[idx]
				var t: Vector3 = tans[idx] if dir == 1 else -tans[idx]
				var lvec := left_vec(t)
				lpts.append(p + lvec * offset_dist)
				if k > 0:
					lac += lpts[k - 1].distance_to(lpts[k])
				lcum.append(lac)
			var lane_id := lane_paths.size()
			var s_node := a_id if dir == 1 else b_id
			var e_node := b_id if dir == 1 else a_id
			lane_paths.append({
				"id": lane_id,
				"road_id": rid,
				"dir": dir,
				"lane_idx": li,
				"points": lpts,
				"cum_dist": lcum,
				"length": lac,
				"start_node": s_node,
				"end_node": e_node,
				"speed_limit": float(cfg.get("speed_limit", 80.0)),
				"kind": String(cfg.get("kind", "highway")),
			})
			if not node_out_lanes.has(s_node):
				node_out_lanes[s_node] = []
			node_out_lanes[s_node].append(lane_id)
	return rid

func build_connectivity() -> void:
	lane_next.clear()
	lane_weights.clear()
	connections.clear()
	for lane in lane_paths:
		lane_next[int(lane["id"])] = []
		lane_weights[int(lane["id"])] = {}

	for lane in lane_paths:
		var lid := int(lane["id"])
		var e_node := String(lane["end_node"])
		var r_id := String(lane["road_id"])
		var outs: Array = node_out_lanes.get(e_node, [])
		var real_outs: Array = []
		var u_turns: Array = []
		for oid_v in outs:
			var oid := int(oid_v)
			var ol: Dictionary = lane_paths[oid]
			if String(ol["road_id"]) == r_id:
				u_turns.append(oid)
			else:
				real_outs.append(oid)
		var choices: Array = real_outs if not real_outs.is_empty() else u_turns
		var p0: Vector3 = lane["points"][lane["points"].size() - 1]
		var tan_end: Vector3 = (lane["points"][lane["points"].size() - 1] - lane["points"][maxi(0, lane["points"].size() - 6)]).normalized()

		for oid in choices:
			var ol: Dictionary = lane_paths[oid]
			var op: PackedVector3Array = ol["points"]
			var p3: Vector3 = op[0]
			var tan_start: Vector3 = (op[mini(op.size() - 1, 5)] - op[0]).normalized()
			# Skip near-180 hairpin merges between parallel multi-lanes of the SAME road at tiny junctions
			var dot := tan_end.dot(tan_start)
			var w := 1.0
			if dot > 0.85:
				w = 6.0
			elif dot > 0.3:
				w = 3.0
			elif dot > -0.3:
				w = 1.6
			else:
				w = 0.7
			if String(ol["road_id"]) == r_id:
				w = 0.25
			lane_next[lid].append(oid)
			lane_weights[lid][oid] = w
			connections[_conn_key(lid, oid)] = _bezier(p0, p0 + tan_end * 16.0, p3 - tan_start * 16.0, p3, 12)

func _conn_key(a: int, b: int) -> String:
	return "%d_%d" % [a, b]

func _bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var it := 1.0 - t
		var p := p0 * (it * it * it) + p1 * (3.0 * it * it * t) + p2 * (3.0 * it * t * t) + p3 * (t * t * t)
		out.append(p)
	return out

func get_lane(lane_id: int) -> Dictionary:
	if lane_id >= 0 and lane_id < lane_paths.size():
		return lane_paths[lane_id]
	return {}

func get_road(road_id: String) -> Dictionary:
	return roads.get(road_id, {})

func find_lane(road_id: String, dir: int, lane_idx: int) -> int:
	for l in lane_paths:
		if String(l["road_id"]) == road_id and int(l["dir"]) == dir and int(l["lane_idx"]) == lane_idx:
			return int(l["id"])
	return -1

func outer_lane_id(road_id: String, dir: int) -> int:
	var r: Dictionary = roads.get(road_id, {})
	if r.is_empty():
		return -1
	var outer_idx := int(r["lanes"]) / 2 - 1
	return find_lane(road_id, dir, outer_idx)

func get_road_between(a: String, b: String) -> String:
	for rid in road_order:
		var r: Dictionary = roads[rid]
		if (String(r["a"]) == a and String(r["b"]) == b) or (String(r["a"]) == b and String(r["b"]) == a):
			return rid
	return ""

func sample_polyline(points: PackedVector3Array, cum: PackedFloat32Array, frac: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	if points.size() == 1:
		return points[0]
	var total: float = cum[cum.size() - 1]
	var target := clampf(frac, 0.0, 1.0) * total
	for i in range(1, cum.size()):
		if cum[i] >= target:
			var seg_l := cum[i] - cum[i - 1]
			var f := 0.0 if seg_l < 0.001 else (target - cum[i - 1]) / seg_l
			return points[i - 1].lerp(points[i], f)
	return points[points.size() - 1]

func sample_polyline_at_s(points: PackedVector3Array, cum: PackedFloat32Array, s: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	var total: float = cum[cum.size() - 1]
	var target := clampf(s, 0.0, total)
	for i in range(1, cum.size()):
		if cum[i] >= target:
			var seg_l := cum[i] - cum[i - 1]
			var f := 0.0 if seg_l < 0.001 else (target - cum[i - 1]) / seg_l
			return points[i - 1].lerp(points[i], f)
	return points[points.size() - 1]

func point_at_arc_s(lane: Dictionary, s: float) -> Dictionary:
	var pts: PackedVector3Array = lane["points"]
	var cum: PackedFloat32Array = lane["cum_dist"]
	var total: float = cum[cum.size() - 1]
	var target := clampf(s, 0.0, total)
	for i in range(1, cum.size()):
		if cum[i] >= target:
			var seg_l := maxf(0.001, cum[i] - cum[i - 1])
			var f := (target - cum[i - 1]) / seg_l
			var pos: Vector3 = pts[i - 1].lerp(pts[i], f)
			var tan: Vector3 = (pts[i] - pts[i - 1]).normalized()
			return {"pos": pos, "tangent": tan}
	return {"pos": pts[pts.size() - 1], "tangent": (pts[pts.size() - 1] - pts[maxi(0, pts.size() - 4)]).normalized()}

func road_travel_point(road_id: String, dir: int, frac: float, prefer_outer: bool = true) -> Dictionary:
	var r: Dictionary = roads.get(road_id, {})
	if r.is_empty():
		return {"pos": Vector3.ZERO, "tangent": Vector3.FORWARD, "left": Vector3.LEFT, "width": 7.0}
	var lanes_per_dir := int(r["lanes"]) / 2
	var li := lanes_per_dir - 1 if prefer_outer else 0
	var lid := find_lane(road_id, dir, li)
	if lid >= 0:
		var lane: Dictionary = lane_paths[lid]
		var res := point_at_arc_s(lane, clampf(frac, 0.0, 1.0) * float(lane["length"]))
		res["left"] = left_vec(res["tangent"])
		res["width"] = float(r["width"])
		res["lane_id"] = lid
		res["lane"] = lane
		return res
	return {"pos": r["points"][0], "tangent": Vector3.FORWARD, "left": Vector3.LEFT, "width": float(r["width"])}

## Build a continuous centerline polyline for a route node_path.
func build_route_polyline(node_path: Array) -> Dictionary:
	var all_pts := PackedVector3Array()
	var all_cum := PackedFloat32Array()
	var seg_cum_ranges: Array = []
	var seg_roads: Array = []
	var total := 0.0
	var last_pt_set := false

	for s in range(node_path.size() - 1):
		var na := String(node_path[s])
		var nb := String(node_path[s + 1])
		var rid := get_road_between(na, nb)
		if rid == "":
			continue
		var r: Dictionary = roads[rid]
		var dir := 1 if String(r["a"]) == na else -1
		var pts: PackedVector3Array = r["points"]
		var seg_pts := PackedVector3Array()
		if dir == 1:
			for p in pts:
				seg_pts.append(p)
		else:
			for i in range(pts.size() - 1, -1, -1):
				seg_pts.append(pts[i])
		var seg_start_len := total
		for i in range(seg_pts.size()):
			if last_pt_set and i == 0 and seg_pts[0].distance_to(all_pts[all_pts.size() - 1]) < 0.5:
				continue
			if last_pt_set:
				total += all_pts[all_pts.size() - 1].distance_to(seg_pts[i])
			all_pts.append(seg_pts[i])
			all_cum.append(total)
			last_pt_set = true
		seg_cum_ranges.append({"start": seg_start_len, "end": total})
		seg_roads.append({"road_id": rid, "dir": dir, "s_start": seg_start_len, "s_end": total, "length": total - seg_start_len})

	# Pick outer left lane points for player route line so navigation follows left kerb side.
	var outer_pts := PackedVector3Array()
	for s in range(node_path.size() - 1):
		var na2 := String(node_path[s])
		var nb2 := String(node_path[s + 1])
		var rid2 := get_road_between(na2, nb2)
		if rid2 == "":
			continue
		var r2: Dictionary = roads[rid2]
		var dir2 := 1 if String(r2["a"]) == na2 else -1
		var lid2 := outer_lane_id(rid2, dir2)
		if lid2 < 0:
			continue
		var lp: PackedVector3Array = lane_paths[lid2]["points"]
		for i in range(lp.size()):
			if outer_pts.size() > 0 and i == 0 and lp[0].distance_to(outer_pts[outer_pts.size() - 1]) < 0.5:
				continue
			outer_pts.append(lp[i])
	var ocum := PackedFloat32Array()
	var ot := 0.0
	for i in range(outer_pts.size()):
		if i > 0:
			ot += outer_pts[i - 1].distance_to(outer_pts[i])
		ocum.append(ot)

	return {
		"points": all_pts,
		"cum": all_cum,
		"length": total,
		"seg_ranges": seg_cum_ranges,
		"seg_roads": seg_roads,
		"outer_points": outer_pts,
		"outer_cum": ocum,
		"outer_length": ot,
	}

## Returns world position of a stop {seg, t} along the route, placed on outer (kerb) lane.
func get_stop_info(stop_def: Dictionary, route_data: Dictionary) -> Dictionary:
	var s := int(stop_def["seg"])
	var t := float(stop_def["t"])
	var seg_roads: Array = route_data["seg_roads"]
	if s < 0 or s >= seg_roads.size():
		return {"pos": Vector3.ZERO, "bus_pos": Vector3.ZERO, "shelter_pos": Vector3.ZERO, "s": 0.0, "tangent": Vector3.FORWARD}
	var sr: Dictionary = seg_roads[s]
	var lid := outer_lane_id(String(sr["road_id"]), int(sr["dir"]))
	var pos := Vector3.ZERO
	var tan := Vector3.FORWARD
	var lane_len := 0.0
	if lid >= 0:
		var lane: Dictionary = lane_paths[lid]
		lane_len = float(lane["length"])
		var r := point_at_arc_s(lane, t * lane_len)
		pos = r["pos"]
		tan = r["tangent"]
	var left := left_vec(tan)
	var width := float(roads[String(sr["road_id"])]["width"])
	var shelter_pos := pos + left * (width * 0.5 + 3.6)
	var s_on_route := float(sr["s_start"]) + t * float(sr["length"])
	return {
		"pos": pos,
		"bus_pos": pos,
		"shelter_pos": shelter_pos,
		"s": s_on_route,
		"tangent": tan,
		"left": left,
		"lane_id": lid,
	}

func find_road_path(start_node: String, end_node: String) -> Array:
	# Dijkstra over nodes using road lengths; returns [{road_id, dir}]
	if start_node == end_node:
		return []
	var dist: Dictionary = {}
	var prev: Dictionary = {}
	var visited: Dictionary = {}
	for n in node_ids:
		dist[n] = INF
	dist[start_node] = 0.0
	while true:
		var best := ""
		var best_d := INF
		for n in node_ids:
			if not visited.has(n) and float(dist[n]) < best_d:
				best_d = float(dist[n])
				best = n
		if best == "" or best == end_node:
			break
		visited[best] = true
		for rid in road_order:
			var r: Dictionary = roads[rid]
			var other := ""
			if String(r["a"]) == best:
				other = String(r["b"])
			elif String(r["b"]) == best:
				other = String(r["a"])
			if other == "" or visited.has(other):
				continue
			var nd := best_d + float(r["length"])
			if nd < float(dist[other]):
				dist[other] = nd
				prev[other] = {"node": best, "road_id": rid}
	var out: Array = []
	var cur := end_node
	while cur != start_node and prev.has(cur):
		var p: Dictionary = prev[cur]
		var rid2 := String(p["road_id"])
		var r2: Dictionary = roads[rid2]
		var prev_node := String(p["node"])
		var dir := 1 if String(r2["a"]) == prev_node else -1
		out.push_front({"road_id": rid2, "dir": dir, "from": prev_node, "to": cur})
		cur = prev_node
	if cur != start_node:
		return []
	return out

## Nearest point on any road (outer lane for recovery). Returns pos, tangent, road_id, dist.
func closest_road_point(pos: Vector3) -> Dictionary:
	var best_d := INF
	var best_pos := Vector3.ZERO
	var best_tan := Vector3.FORWARD
	var best_rid := ""
	for rid in road_order:
		var r: Dictionary = roads[rid]
		var pts: PackedVector3Array = r["points"]
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var ab := b - a
			var len_sq := maxf(0.001, ab.length_squared())
			var t := clampf((pos - a).dot(ab) / len_sq, 0.0, 1.0)
			var proj := a + ab * t
			var dxz := Vector2(pos.x - proj.x, pos.z - proj.z).length()
			if dxz < best_d:
				best_d = dxz
				best_pos = proj
				best_tan = Vector3(ab.x, 0.0, ab.z).normalized()
				best_rid = rid
	var left := left_vec(best_tan)
	return {
		"pos": best_pos,
		"lane_pos": best_pos + left * 1.7,
		"tangent": best_tan,
		"left": left,
		"road_id": best_rid,
		"dist": best_d,
	}
