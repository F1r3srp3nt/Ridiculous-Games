## Named waypoint graph with A* pathfinding (AStar3D).
## The house layout declares the waypoints and links; Grandma walks along them.
## Deterministic and cheap — a good fit for a small hand-designed house on mobile.
class_name WaypointGraph
extends RefCounted

## How much vertical separation counts when choosing the nearest waypoint
## (prevents picking a node on the floor above/below).
const FLOOR_WEIGHT := 4.0

var astar := AStar3D.new()
var ids: Dictionary = {}  # name -> id
var names: Dictionary = {}  # id -> name
## Optional Callable(from: Vector3, to: Vector3) -> bool for line-of-sight.
var line_of_sight: Callable


func add_point(point_name: String, pos: Vector3) -> void:
	var id := ids.size()
	ids[point_name] = id
	names[id] = point_name
	astar.add_point(id, pos)


func link(a: String, b: String) -> void:
	assert(ids.has(a) and ids.has(b), "unknown waypoint %s/%s" % [a, b])
	astar.connect_points(ids[a], ids[b], true)


func position_of(point_name: String) -> Vector3:
	return astar.get_point_position(ids[point_name])


func point_count() -> int:
	return ids.size()


func nearest_id(pos: Vector3, require_sight: bool = true) -> int:
	var best := -1
	var best_d := INF
	var fallback := -1
	var fallback_d := INF
	for id in names.keys():
		var p := astar.get_point_position(id)
		var d := Vector2(p.x - pos.x, p.z - pos.z).length() + absf(p.y - pos.y) * FLOOR_WEIGHT
		if d < fallback_d:
			fallback_d = d
			fallback = id
		if d < best_d and (not require_sight or not line_of_sight.is_valid() or line_of_sight.call(pos + Vector3.UP * 0.8, p + Vector3.UP * 0.8)):
			best_d = d
			best = id
	return best if best != -1 else fallback


func nearest_name(pos: Vector3) -> String:
	var id := nearest_id(pos)
	return names.get(id, "")


## Path from a world position to a world position, ending exactly at `to`.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if names.is_empty():
		out.append(to)
		return out
	var a := nearest_id(from)
	var b := nearest_id(to)
	var pts := astar.get_point_path(a, b)
	# Skip the first waypoint if we can already see the second one.
	var start := 0
	if pts.size() >= 2 and line_of_sight.is_valid() and line_of_sight.call(from + Vector3.UP * 0.8, pts[1] + Vector3.UP * 0.8):
		start = 1
	for i in range(start, pts.size()):
		out.append(pts[i])
	out.append(to)
	return out


func names_within(center: Vector3, radius: float) -> Array[String]:
	var out: Array[String] = []
	for id in names.keys():
		var p := astar.get_point_position(id)
		if p.distance_to(center) <= radius:
			out.append(names[id])
	return out


## Every waypoint reachable from `start` (for tests / validation).
func reachable_from(start: String) -> Array[String]:
	var out: Array[String] = []
	for n in ids.keys():
		if n == start or astar.get_id_path(ids[start], ids[n]).size() > 0:
			out.append(n)
	return out
