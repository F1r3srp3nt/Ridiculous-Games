## Builds Grandma's house procedurally: geometry, collisions, lights, props,
## hiding spots, zones and Grandma's waypoint graph.
##
## Layout (metres, top view, +X right, +Z down; ground floor y = 0):
##
##   z=0  ┌──────────── LIVING ───────────┬──────── KITCHEN ────────┐
##        │ [fort]      TV                 │ jar  microwave   fridge │
##        │      coffee table   armchair   ╎ (arch)     table       │
##        │ curtains      couch            │                pantry   │
##   z=6  ├──coat───clock──────(arch)──────┴──── creaky boards ──────┤ HALLWAY
##   z=8.5├──────[bedroom door]──┬─[bath door]──┬──[basement door]──┤
##        │ wardrobe             │ sink         │ stairs down ▼      │
##        │      GRANDMA'S BED   │      BATH    │ (to basement)      │
##   z=15 └──────────────────────┴──────────────┴────────────────────┘
##        x=0                    x=7            x=11                 x=14
##   Basement (y = -3.2): x 4..14, z 8.5..21, reached by the stairs.
class_name HouseBuilder
extends RefCounted

const H := 2.8          # ground floor wall height
const T := 0.2          # wall thickness
const BY := -3.2        # basement floor
const BH := 2.9         # basement height

# Palette — faded, cosy, slightly sinister.
const C_FLOOR := Color(0.36, 0.24, 0.16)
const C_CREAKY := Color(0.52, 0.36, 0.22)
const C_SKIRT := Color(0.2, 0.13, 0.09)
const C_LIVING := Color(0.24, 0.36, 0.34)
const C_KITCHEN := Color(0.62, 0.56, 0.36)
const C_HALL := Color(0.5, 0.32, 0.37)
const C_BED := Color(0.37, 0.31, 0.48)
const C_BATH := Color(0.44, 0.6, 0.56)
const C_CONCRETE := Color(0.3, 0.3, 0.29)
const C_CEILING := Color(0.5, 0.48, 0.45)
const C_WOOD := Color(0.42, 0.27, 0.16)
const C_DARKWOOD := Color(0.26, 0.16, 0.1)
const C_MOON := Color(0.45, 0.6, 1.0)

var root: Node3D
var ctx: Node
var batches: Dictionary = {}
var bodies: Dictionary = {}
var info: Dictionary = {}
var material: StandardMaterial3D
var emissive_material: StandardMaterial3D


func build(p_ctx: Node) -> Dictionary:
	ctx = p_ctx
	root = Node3D.new()
	root.name = "House"
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.88
	emissive_material = StandardMaterial3D.new()
	emissive_material.vertex_color_use_as_albedo = true
	emissive_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	info = {
		"root": root, "interactables": {}, "doors": {}, "hiding_spots": [], "zones": [],
		"creaky": [], "markers": {}, "graph": WaypointGraph.new(), "lights": [],
	}
	_living_room()
	_kitchen()
	_hallway()
	_bedroom()
	_bathroom()
	_stairwell()
	_basement()
	_shell()
	_waypoints()
	_commit()
	return info


# ---------------------------------------------------------------- primitives

func _batch(room: String) -> MeshBatcher:
	if not batches.has(room):
		batches[room] = MeshBatcher.new(room.hash())
	return batches[room]


func _body(room: String) -> StaticBody3D:
	if not bodies.has(room):
		var b := StaticBody3D.new()
		b.name = "Collision_" + room
		b.collision_layer = Layers.WORLD
		b.collision_mask = 0
		bodies[room] = b
		root.add_child(b)
	return bodies[room]


## Axis-aligned box from min corner to max corner.
func box(room: String, a: Vector3, b: Vector3, color: Color, collide: bool = true, emissive: bool = false) -> void:
	var center := (a + b) * 0.5
	var size := (b - a).abs()
	box_xf(room, Transform3D(Basis(), center), size, color, collide, emissive)


func box_xf(room: String, xf: Transform3D, size: Vector3, color: Color, collide: bool = true, emissive: bool = false) -> void:
	_batch(room).add_box(xf, size, color, emissive)
	if collide:
		var cs := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = size
		cs.shape = s
		cs.transform = xf
		_body(room).add_child(cs)


## Wall along X (z fixed) or along Z (x fixed) with openings.
## openings: Array of [start, end, height] measured along the wall axis.
func wall(room: String, from: Vector2, to: Vector2, y0: float, h: float, color: Color, openings: Array = []) -> void:
	var along_x := is_equal_approx(from.y, to.y)
	var a0 := minf(from.x, to.x) if along_x else minf(from.y, to.y)
	var a1 := maxf(from.x, to.x) if along_x else maxf(from.y, to.y)
	var fixed := from.y if along_x else from.x
	var cursor := a0
	var ops := openings.duplicate()
	ops.sort_custom(func(p, q): return p[0] < q[0])
	for op in ops:
		_wall_piece(room, along_x, fixed, cursor, op[0], y0, y0 + h, color)
		_wall_piece(room, along_x, fixed, op[0], op[1], y0 + op[2], y0 + h, color)  # lintel
		cursor = op[1]
	_wall_piece(room, along_x, fixed, cursor, a1, y0, y0 + h, color)
	# Skirting board for a bit of detail.
	if y0 >= -0.01 or true:
		cursor = a0
		for op in ops:
			_skirt(room, along_x, fixed, cursor, op[0], y0)
			cursor = op[1]
		_skirt(room, along_x, fixed, cursor, a1, y0)


func _wall_piece(room: String, along_x: bool, fixed: float, s: float, e: float, y0: float, y1: float, color: Color) -> void:
	if e - s < 0.01 or y1 - y0 < 0.01:
		return
	if along_x:
		box(room, Vector3(s, y0, fixed - T / 2), Vector3(e, y1, fixed + T / 2), color)
	else:
		box(room, Vector3(fixed - T / 2, y0, s), Vector3(fixed + T / 2, y1, e), color)


func _skirt(room: String, along_x: bool, fixed: float, s: float, e: float, y0: float) -> void:
	if e - s < 0.05:
		return
	if along_x:
		box(room, Vector3(s, y0, fixed - T / 2 - 0.03), Vector3(e, y0 + 0.12, fixed + T / 2 + 0.03), C_SKIRT, false)
	else:
		box(room, Vector3(fixed - T / 2 - 0.03, y0, s), Vector3(fixed + T / 2 + 0.03, y0 + 0.12, e), C_SKIRT, false)


func floor_rect(room: String, x0: float, z0: float, x1: float, z1: float, y: float, color: Color) -> void:
	box(room, Vector3(x0, y - 0.3, z0), Vector3(x1, y, z1), color)


func window(room: String, a: Vector3, b: Vector3) -> void:
	box(room, a, b, C_MOON, false, true)
	# Cross frame.
	var c := (a + b) * 0.5
	var thin := Vector3(0.05, 0.05, 0.05)
	var sz := (b - a).abs()
	var fx := Vector3(sz.x + 0.06 if sz.x > 0.1 else 0.08, 0.06, sz.z + 0.06 if sz.z > 0.1 else 0.08)
	box(room, c - fx / 2, c + fx / 2, C_DARKWOOD, false)
	var fy := Vector3(thin.x if sz.x > 0.1 else 0.08, sz.y, thin.z if sz.z > 0.1 else 0.08)
	box(room, c - fy / 2, c + fy / 2, C_DARKWOOD, false)


func light(color: Color, energy: float, range_m: float, pos: Vector3, flicker: float = 0.0) -> OmniLight3D:
	var l := Shapes.omni(color, energy, range_m, pos)
	if flicker > 0.0:
		l.set_meta("flicker", flicker)
		l.set_meta("base_energy", energy)
	root.add_child(l)
	info.lights.append(l)
	return l


func zone(zone_id: String, a: Vector3, b: Vector3) -> void:
	info.zones.append({"id": zone_id, "box": AABB(a, b - a)})


func marker(marker_id: String, pos: Vector3) -> void:
	info.markers[marker_id] = pos


func add_interactable(node: Interactable) -> void:
	node.ctx = ctx
	root.add_child(node)
	info.interactables[node.id] = node


func hiding_spot(spot_id: String, label: String, area_center: Vector3, area_size: Vector3, hide_p: Vector3, exit_p: Vector3) -> void:
	var h := HidingSpot.create(spot_id, label, area_center, area_size, hide_p, exit_p)
	add_interactable(h)
	info.hiding_spots.append(h)


func door(door_id: String, hinge: Vector3, yaw: float, default_state: String = "closed") -> void:
	var d := Door.create(door_id, hinge, yaw, 1.2, 2.1, Color(0.48, 0.32, 0.2))
	d.default_state = default_state
	add_interactable(d)
	info.doors[door_id] = d
	marker(door_id, hinge + Vector3(0.6, 1.4, 0))


# ------------------------------------------------------------------ rooms

func _living_room() -> void:
	var r := "living"
	floor_rect(r, 0, 0, 8, 6, 0, C_FLOOR)
	wall(r, Vector2(0, 0), Vector2(8, 0), 0, H, C_LIVING)
	wall(r, Vector2(0, 0), Vector2(0, 6), 0, H, C_LIVING)
	window(r, Vector3(0.09, 1.0, 3.3), Vector3(0.12, 2.2, 4.7))
	window(r, Vector3(2.0, 1.2, 0.09), Vector3(3.2, 2.2, 0.12))
	# Blanket fort (safe zone): four chair-posts and a sagging plaid blanket.
	for p in [Vector2(0.35, 2.4), Vector2(2.4, 2.4), Vector2(2.4, 0.35)]:
		box(r, Vector3(p.x - 0.05, 0, p.y - 0.05), Vector3(p.x + 0.05, 1.15, p.y + 0.05), C_WOOD, false)
	box(r, Vector3(0.1, 1.15, 0.1), Vector3(2.5, 1.2, 2.5), Color(0.62, 0.18, 0.2), false)
	box(r, Vector3(0.1, 1.2, 1.1), Vector3(2.5, 1.22, 1.4), Color(0.85, 0.75, 0.4), false)
	box(r, Vector3(2.45, 0.5, 0.1), Vector3(2.5, 1.15, 1.2), Color(0.62, 0.18, 0.2), false)
	box(r, Vector3(0.3, 0, 0.3), Vector3(2.2, 0.12, 2.2), Color(0.3, 0.42, 0.65), false)  # sleeping bag
	box(r, Vector3(0.4, 0.12, 0.4), Vector3(1.0, 0.3, 0.9), Color(0.92, 0.9, 0.85), false)  # pillow
	for i in 7:
		var fx := 0.25 + i * 0.33
		box(r, Vector3(fx, 1.1, 2.47), Vector3(fx + 0.05, 1.15, 2.52), [Color(1, 0.8, 0.3), Color(0.4, 0.9, 1), Color(1, 0.4, 0.6)][i % 3], false, true)
	zone("blanket_fort", Vector3(0, -0.5, 0), Vector3(2.7, 2.0, 2.7))
	marker("blanket_fort", Vector3(1.3, 1.6, 1.3))
	info["spawn"] = Transform3D(Basis(Vector3.UP, deg_to_rad(-135.0)), Vector3(1.3, 0.05, 1.3))
	# TV on a stand.
	box(r, Vector3(4.2, 0, 0.12), Vector3(5.8, 0.5, 0.6), C_DARKWOOD)
	box(r, Vector3(4.4, 0.5, 0.25), Vector3(5.6, 1.25, 0.42), Color(0.12, 0.12, 0.13))
	box(r, Vector3(4.47, 0.57, 0.42), Vector3(5.53, 1.18, 0.44), Color(0.55, 0.65, 0.9), false, true)
	light(Color(0.5, 0.6, 1.0), 0.8, 5.0, Vector3(5.0, 1.0, 1.0), 0.35)
	# Coffee table, rug, couch, armchair, lamp, bookshelf.
	box(r, Vector3(3.0, 0, 1.5), Vector3(7.0, 0.02, 4.6), Color(0.45, 0.2, 0.22), false)
	box(r, Vector3(4.4, 0, 2.1), Vector3(5.6, 0.45, 2.7), C_WOOD)
	box(r, Vector3(4.6, 0.45, 2.25), Vector3(4.9, 0.47, 2.45), Color(0.9, 0.9, 0.85), false)  # magazine
	_couch(r, Vector3(4.8, 0, 3.9))
	box(r, Vector3(6.75, 0, 0.95), Vector3(7.65, 0.45, 1.85), Color(0.55, 0.42, 0.25))
	box(r, Vector3(7.45, 0.45, 0.95), Vector3(7.65, 1.0, 1.85), Color(0.55, 0.42, 0.25))
	box(r, Vector3(2.5, 0, 5.4), Vector3(2.7, 1.4, 5.6), C_DARKWOOD, false)
	box(r, Vector3(2.35, 1.35, 5.25), Vector3(2.85, 1.7, 5.75), Color(1.0, 0.8, 0.5), false, true)
	light(Color(1.0, 0.72, 0.42), 1.1, 6.0, Vector3(2.6, 1.55, 5.3))
	box(r, Vector3(0.9, 0, 5.55), Vector3(2.2, 1.9, 5.9), C_DARKWOOD)
	for sy in [0.45, 0.9, 1.35]:
		for bi in 6:
			box(r, Vector3(1.0 + bi * 0.19, sy, 5.6), Vector3(1.15 + bi * 0.19, sy + 0.3, 5.85),
				[Color(0.6, 0.2, 0.2), Color(0.2, 0.4, 0.5), Color(0.7, 0.6, 0.3)][(bi + int(sy * 10)) % 3], false)
	# Floor-length curtains (hiding spot) at the west window.
	box(r, Vector3(0.12, 0.05, 3.1), Vector3(0.3, 2.5, 3.45), Color(0.55, 0.12, 0.18), false)
	box(r, Vector3(0.12, 0.05, 4.55), Vector3(0.3, 2.5, 4.9), Color(0.55, 0.12, 0.18), false)
	box(r, Vector3(0.12, 0.05, 3.45), Vector3(0.22, 2.5, 4.55), Color(0.5, 0.1, 0.16), false)
	hiding_spot("curtains", "curtains", Vector3(0.6, 1.0, 4.0), Vector3(1.0, 2.0, 1.6), Vector3(0.15, 1.45, 4.0), Vector3(1.0, 0.05, 4.0))


func _couch(r: String, c: Vector3) -> void:
	var col := Color(0.55, 0.36, 0.3)
	box(r, c + Vector3(-1.2, 0, -0.45), c + Vector3(1.2, 0.45, 0.45), col)
	box(r, c + Vector3(-1.2, 0.45, 0.2), c + Vector3(1.2, 1.0, 0.45), col)
	box(r, c + Vector3(-1.2, 0.45, -0.45), c + Vector3(-1.0, 0.7, 0.45), col)
	box(r, c + Vector3(1.0, 0.45, -0.45), c + Vector3(1.2, 0.7, 0.45), col)
	box(r, c + Vector3(-0.9, 0.45, -0.3), c + Vector3(-0.4, 0.7, 0.15), Color(0.85, 0.75, 0.45), false)  # cushion
	box(r, c + Vector3(-0.3, 0.75, 0.2), c + Vector3(0.6, 0.95, 0.45), Color(0.8, 0.55, 0.65), false)  # doily


func _kitchen() -> void:
	var r := "kitchen"
	floor_rect(r, 8, 0, 14, 6, 0, Color(0.55, 0.52, 0.45))
	for i in 12:
		for j in 12:
			if (i + j) % 2 == 0:
				box(r, Vector3(8 + i * 0.5, 0, j * 0.5), Vector3(8.5 + i * 0.5, 0.005, 0.5 + j * 0.5), Color(0.25, 0.25, 0.25), false)
	wall(r, Vector2(8, 0), Vector2(14, 0), 0, H, C_KITCHEN)
	wall(r, Vector2(14, 0), Vector2(14, 6), 0, H, C_KITCHEN)
	wall(r, Vector2(8, 0), Vector2(8, 6), 0, H, C_KITCHEN, [[2.0, 4.5, 2.3]])  # arch to living room
	window(r, Vector3(11.2, 1.3, 0.09), Vector3(12.3, 2.1, 0.12))
	light(Color(0.45, 0.55, 0.9), 0.75, 7.0, Vector3(11.7, 2.0, 0.7))
	# Counters with cabinets.
	box(r, Vector3(8.3, 0, 0.1), Vector3(12.6, 0.88, 0.65), Color(0.45, 0.55, 0.45))
	box(r, Vector3(8.28, 0.88, 0.08), Vector3(12.62, 0.92, 0.68), Color(0.85, 0.82, 0.75))
	for cx in [8.4, 9.5, 10.6, 11.7]:
		box(r, Vector3(cx, 0.1, 0.66), Vector3(cx + 0.95, 0.8, 0.68), Color(0.4, 0.5, 0.4), false)
	box(r, Vector3(11.4, 0.85, 0.2), Vector3(12.1, 0.93, 0.55), Color(0.6, 0.62, 0.65), false)  # sink
	box(r, Vector3(8.3, 1.55, 0.1), Vector3(10.9, 2.3, 0.45), Color(0.45, 0.55, 0.45))  # upper cabinets
	# Kitchen table with chairs.
	box(r, Vector3(10.1, 0.72, 3.15), Vector3(11.5, 0.78, 4.05), C_WOOD)
	for lx in [10.15, 11.4]:
		for lz in [3.2, 3.95]:
			box(r, Vector3(lx, 0, lz), Vector3(lx + 0.06, 0.72, lz + 0.06), C_WOOD)
	for cx in [9.6, 11.6]:
		box(r, Vector3(cx, 0, 3.4), Vector3(cx + 0.4, 0.45, 3.8), C_DARKWOOD)
		var bx: float = cx if cx < 10 else cx + 0.35
		box(r, Vector3(bx, 0.45, 3.4), Vector3(bx + 0.05, 1.0, 3.8), C_DARKWOOD, false)
	box(r, Vector3(10.6, 0.78, 3.4), Vector3(10.95, 0.85, 3.75), Color(0.9, 0.9, 0.9), false)  # fruit bowl
	box(r, Vector3(8.4, 0, 5.3), Vector3(8.8, 0.6, 5.7), Color(0.3, 0.32, 0.35))  # bin
	# Pantry (hiding spot) against the east wall.
	box(r, Vector3(13.25, 0, 3.9), Vector3(13.9, 2.2, 4.0), C_DARKWOOD)
	box(r, Vector3(13.25, 0, 5.6), Vector3(13.9, 2.2, 5.7), C_DARKWOOD)
	box(r, Vector3(13.25, 2.1, 3.9), Vector3(13.9, 2.2, 5.7), C_DARKWOOD)
	box(r, Vector3(13.22, 0.1, 4.0), Vector3(13.26, 2.1, 4.75), Color(0.55, 0.4, 0.25), false)
	box(r, Vector3(13.22, 0.1, 4.85), Vector3(13.26, 2.1, 5.6), Color(0.55, 0.4, 0.25), false)
	for sy in [0.6, 1.2, 1.7]:
		box(r, Vector3(13.6, sy, 4.0), Vector3(13.9, sy + 0.03, 5.6), C_WOOD, false)
		box(r, Vector3(13.65, sy + 0.03, 4.1), Vector3(13.85, sy + 0.3, 4.4), Color(0.8, 0.3, 0.2), false)
	hiding_spot("pantry", "pantry", Vector3(12.8, 1.0, 4.8), Vector3(1.0, 2.0, 1.4), Vector3(13.55, 1.45, 4.8), Vector3(12.7, 0.05, 4.8))
	# Props.
	var jar := CookieJar.create(Vector3(9.0, 0.92, 0.38))
	add_interactable(jar)
	marker("cookie_jar", jar.position + Vector3.UP * 0.6)
	var mw := Microwave.create(Vector3(10.4, 0.92, 0.36))
	add_interactable(mw)
	marker("microwave", mw.position + Vector3.UP * 0.7)
	var fridge := Fridge.create(Vector3(13.35, 0, 0.5))
	fridge.ctx = ctx
	add_interactable(fridge)
	for p in fridge.make_slots():
		info.interactables[p.id] = p
	marker("fridge", Vector3(13.35, 2.3, 0.9))


func _hallway() -> void:
	var r := "hall"
	floor_rect(r, 0, 6, 14, 8.5, 0, C_FLOOR)
	wall(r, Vector2(0, 6), Vector2(14, 6), 0, H, C_HALL, [[5.5, 7.0, 2.3]])
	wall(r, Vector2(0, 8.5), Vector2(14, 8.5), 0, H, C_HALL, [[4.5, 5.7, 2.15], [8.0, 9.2, 2.15], [12.0, 13.2, 2.15]])
	wall(r, Vector2(0, 6), Vector2(0, 8.5), 0, H, C_HALL)
	wall(r, Vector2(14, 6), Vector2(14, 8.5), 0, H, C_HALL)
	# Creaky boards: lighter planks with dark gaps.
	var cx0 := 7.2
	var cx1 := 11.8
	for i in 10:
		var z0 := 6.1 + i * 0.24
		box(r, Vector3(cx0, 0, z0), Vector3(cx1, 0.012, z0 + 0.2), C_CREAKY.darkened(0.08 * (i % 2)), false)
	info.creaky.append(AABB(Vector3(cx0, -0.5, 6.0), Vector3(cx1 - cx0, 1.5, 2.5)))
	box(r, Vector3(1.5, 0, 6.6), Vector3(5.2, 0.01, 7.9), Color(0.35, 0.2, 0.3), false)  # runner rug
	zone("creaky_far_side", Vector3(12.0, -0.5, 6.0), Vector3(14.0, 2.0, 8.5))
	# Grandfather clock.
	box(r, Vector3(2.55, 0, 6.12), Vector3(3.05, 2.05, 6.47), C_DARKWOOD)
	box(r, Vector3(2.62, 1.45, 6.47), Vector3(2.98, 1.85, 6.49), Color(0.9, 0.85, 0.7), false)
	info["clock_pos"] = Vector3(2.8, 1.6, 6.3)
	# Night light.
	box(r, Vector3(9.7, 0.3, 6.1), Vector3(9.9, 0.45, 6.14), Color(1.0, 0.7, 0.35), false, true)
	light(Color(1.0, 0.62, 0.3), 0.9, 4.5, Vector3(9.8, 0.5, 6.4))
	# Family photos (the eyes follow you).
	for px in [1.6, 4.0, 8.6, 10.6]:
		box(r, Vector3(px, 1.4, 6.1), Vector3(px + 0.45, 1.95, 6.13), Color(0.8, 0.7, 0.4), false)
		box(r, Vector3(px + 0.05, 1.45, 6.13), Vector3(px + 0.4, 1.9, 6.14), Color(0.3, 0.25, 0.3), false)
	# Coat closet (hiding spot) at the west end.
	box(r, Vector3(0.1, 0, 6.2), Vector3(0.85, 2.2, 6.3), C_DARKWOOD)
	box(r, Vector3(0.1, 0, 8.2), Vector3(0.85, 2.2, 8.3), C_DARKWOOD)
	box(r, Vector3(0.1, 2.1, 6.2), Vector3(0.85, 2.2, 8.3), C_DARKWOOD)
	for cz in [6.5, 6.9, 7.6, 8.0]:
		box(r, Vector3(0.2, 0.7, cz - 0.12), Vector3(0.6, 1.9, cz + 0.12), [Color(0.6, 0.3, 0.3), Color(0.3, 0.4, 0.3)][int(cz * 10) % 2], false)
	hiding_spot("coat_closet", "coat closet", Vector3(1.2, 1.0, 7.25), Vector3(1.0, 2.0, 1.8), Vector3(0.45, 1.45, 7.25), Vector3(1.4, 0.05, 7.25))
	# Toy robot (round 3) at the far end.
	var robot_v := Node3D.new()
	robot_v.add_child(Shapes.box(Vector3(0.18, 0.2, 0.12), Color(0.7, 0.72, 0.78), Vector3(0, 0.15, 0)))
	robot_v.add_child(Shapes.box(Vector3(0.12, 0.1, 0.1), Color(0.75, 0.78, 0.82), Vector3(0, 0.31, 0)))
	robot_v.add_child(Shapes.sphere(0.02, Color(1, 0.2, 0.2), Vector3(-0.03, 0.32, 0.052), 3.0))
	robot_v.add_child(Shapes.sphere(0.02, Color(1, 0.2, 0.2), Vector3(0.03, 0.32, 0.052), 3.0))
	robot_v.add_child(Shapes.box(Vector3(0.05, 0.05, 0.05), Color(0.2, 0.2, 0.25), Vector3(-0.05, 0.02, 0)))
	robot_v.add_child(Shapes.box(Vector3(0.05, 0.05, 0.05), Color(0.2, 0.2, 0.25), Vector3(0.05, 0.02, 0)))
	var robot := Pickup.create("robot", "robot", "toy robot", Vector3(13.4, 0, 7.25), robot_v)
	robot.rotation_degrees.y = -90
	add_interactable(robot)
	marker("robot", Vector3(13.4, 0.8, 7.25))
	# Doors (hinges on the west jamb, swinging into the south rooms).
	door("door_bedroom", Vector3(4.5, 0, 8.5), 0.0, "ajar")
	door("door_bathroom", Vector3(8.0, 0, 8.5), 0.0, "open")
	door("door_basement", Vector3(12.0, 0, 8.5), 0.0, "closed")


func _bedroom() -> void:
	var r := "bedroom"
	floor_rect(r, 0, 8.5, 7, 15, 0, C_FLOOR.darkened(0.1))
	wall(r, Vector2(0, 8.5), Vector2(0, 15), 0, H, C_BED)
	wall(r, Vector2(0, 15), Vector2(7, 15), 0, H, C_BED)
	wall(r, Vector2(7, 8.5), Vector2(7, 15), 0, H, C_BED)
	window(r, Vector3(0.09, 1.1, 12.2), Vector3(0.12, 2.1, 13.4))
	zone("bedroom", Vector3(0.1, -0.5, 8.7), Vector3(6.9, 2.5, 14.9))
	box(r, Vector3(1.4, 0, 10.0), Vector3(5.6, 0.01, 12.4), Color(0.5, 0.25, 0.3), false)  # rug
	# Grandma's bed (head against the south wall).
	box(r, Vector3(2.35, 0, 12.5), Vector3(4.05, 0.45, 14.9), C_DARKWOOD)
	box(r, Vector3(2.4, 0.45, 12.55), Vector3(4.0, 0.6, 14.85), Color(0.92, 0.9, 0.85), false)
	box(r, Vector3(2.38, 0.6, 12.55), Vector3(4.02, 0.66, 13.9), Color(0.72, 0.5, 0.62), false)  # quilt
	box(r, Vector3(2.6, 0.6, 14.2), Vector3(3.8, 0.75, 14.7), Color(0.95, 0.95, 0.92), false)  # pillow
	box(r, Vector3(2.3, 0, 14.85), Vector3(4.1, 1.25, 14.95), C_DARKWOOD)  # headboard
	box(r, Vector3(2.3, 0, 12.45), Vector3(4.1, 0.75, 12.55), C_DARKWOOD)  # footboard
	info["bed_stand"] = Vector3(4.75, 0.05, 12.9)
	info["bed_lie"] = Transform3D(Basis(Vector3.UP, PI), Vector3(3.2, 0.62, 13.6))
	info["bed_sit"] = Vector3(3.2, 0.6, 13.9)
	# Nightstand, lamp, phone.
	box(r, Vector3(4.35, 0, 14.1), Vector3(4.95, 0.6, 14.75), C_WOOD)
	box(r, Vector3(4.5, 0.6, 14.45), Vector3(4.6, 0.95, 14.55), Color(0.8, 0.75, 0.6), false)
	box(r, Vector3(4.4, 0.95, 14.35), Vector3(4.7, 1.15, 14.65), Color(1.0, 0.5, 0.45), false, true)
	light(Color(1.0, 0.45, 0.4), 0.85, 5.0, Vector3(4.55, 1.05, 14.3))
	box(r, Vector3(4.8, 0.6, 14.15), Vector3(4.9, 0.68, 14.25), Color(0.85, 0.85, 0.9), false)  # dentures glass
	var phone := PhoneProp.create_phone(Vector3(4.72, 0.6, 14.4))
	add_interactable(phone)
	marker("phone", Vector3(4.72, 1.2, 14.4))
	# Wardrobe (hiding spot).
	box(r, Vector3(0.1, 0, 9.6), Vector3(0.8, 2.3, 9.7), C_DARKWOOD)
	box(r, Vector3(0.1, 0, 11.3), Vector3(0.8, 2.3, 11.4), C_DARKWOOD)
	box(r, Vector3(0.1, 2.2, 9.6), Vector3(0.8, 2.3, 11.4), C_DARKWOOD)
	box(r, Vector3(0.78, 0.05, 9.7), Vector3(0.82, 2.2, 10.48), C_WOOD, false)
	box(r, Vector3(0.78, 0.05, 10.52), Vector3(0.82, 2.2, 11.3), C_WOOD, false)
	hiding_spot("wardrobe", "wardrobe", Vector3(1.3, 1.0, 10.5), Vector3(1.0, 2.0, 1.6), Vector3(0.42, 1.45, 10.5), Vector3(1.35, 0.05, 10.5))
	# Rocking chair with knitting, dresser with mirror.
	box(r, Vector3(5.6, 0.4, 9.9), Vector3(6.2, 0.46, 10.5), C_WOOD)
	box(r, Vector3(5.6, 0.46, 10.42), Vector3(6.2, 1.2, 10.5), C_WOOD, false)
	box(r, Vector3(5.55, 0, 9.85), Vector3(6.25, 0.08, 10.55), C_DARKWOOD, false)
	box(r, Vector3(5.75, 0.46, 10.0), Vector3(5.95, 0.6, 10.2), Color(0.7, 0.2, 0.5), false)  # yarn
	box(r, Vector3(6.4, 0, 12.0), Vector3(6.9, 0.95, 13.4), C_WOOD)
	box(r, Vector3(6.85, 1.0, 12.3), Vector3(6.88, 1.8, 13.1), Color(0.6, 0.7, 0.8), false, true)
	box(r, Vector3(6.5, 0.95, 12.2), Vector3(6.7, 1.0, 12.45), Color(0.9, 0.85, 0.8), false)  # hairbrush


func _bathroom() -> void:
	var r := "bath"
	floor_rect(r, 7, 8.5, 11, 15, 0, Color(0.75, 0.78, 0.76))
	wall(r, Vector2(11, 8.5), Vector2(11, 15), 0, H, C_BATH)
	wall(r, Vector2(7, 15), Vector2(11, 15), 0, H, C_BATH)
	box(r, Vector3(7.1, 0, 8.6), Vector3(10.9, 1.2, 8.62), C_BATH.lightened(0.2), false)
	window(r, Vector3(8.4, 1.6, 14.88), Vector3(9.6, 2.3, 14.91))
	light(C_MOON, 0.5, 5.0, Vector3(9.0, 2.2, 14.4))
	# Bathtub with a shower curtain (hiding spot).
	box(r, Vector3(7.4, 0, 13.85), Vector3(10.6, 0.55, 13.95), Color(0.92, 0.92, 0.9))
	box(r, Vector3(7.4, 0, 14.75), Vector3(10.6, 0.55, 14.85), Color(0.92, 0.92, 0.9))
	box(r, Vector3(7.3, 0, 13.85), Vector3(7.4, 0.55, 14.85), Color(0.92, 0.92, 0.9))
	box(r, Vector3(10.6, 0, 13.85), Vector3(10.7, 0.55, 14.85), Color(0.92, 0.92, 0.9))
	box(r, Vector3(7.4, 0.0, 13.95), Vector3(10.6, 0.08, 14.75), Color(0.85, 0.85, 0.85), false)
	box(r, Vector3(7.4, 2.05, 13.78), Vector3(10.6, 2.08, 13.81), Color(0.7, 0.7, 0.72), false)
	box(r, Vector3(7.4, 0.5, 13.76), Vector3(9.6, 2.05, 13.79), Color(0.95, 0.85, 0.3), false)  # curtain (ducks!)
	for dx in [7.7, 8.3, 8.9]:
		box(r, Vector3(dx, 1.2, 13.74), Vector3(dx + 0.15, 1.32, 13.76), Color(1.0, 0.6, 0.1), false)
	hiding_spot("shower", "shower curtain", Vector3(9.0, 1.0, 13.3), Vector3(2.4, 2.0, 1.2), Vector3(9.0, 1.45, 14.35), Vector3(9.0, 0.05, 12.9))
	# Toilet and sink.
	box(r, Vector3(10.2, 0, 9.7), Vector3(10.85, 0.42, 10.3), Color(0.95, 0.95, 0.93))
	box(r, Vector3(10.65, 0.42, 9.65), Vector3(10.9, 0.85, 10.35), Color(0.95, 0.95, 0.93))
	box(r, Vector3(7.1, 0, 10.9), Vector3(7.6, 0.85, 11.6), Color(0.95, 0.95, 0.93))
	box(r, Vector3(7.11, 1.1, 10.95), Vector3(7.14, 1.8, 11.55), Color(0.6, 0.7, 0.8), false, true)


func _stairwell() -> void:
	var r := "stairs"
	# Landing at the top.
	floor_rect(r, 11, 8.5, 14, 9.3, 0, C_FLOOR)
	wall(r, Vector2(14, 8.5), Vector2(14, 15), 0, H, C_HALL)
	wall(r, Vector2(11, 15), Vector2(14, 15), 0, H, C_HALL)
	# Ramp collision under visual steps: from (z 9.3, y 0) to (z 15, y -3.2).
	var run := 15.0 - 9.3
	var rise := 0.0 - BY
	var length := sqrt(run * run + rise * rise)
	var theta := atan2(rise, run)
	var basis := Basis(Vector3.RIGHT, theta)
	var normal := basis * Vector3.UP
	var mid := Vector3(12.5, -rise / 2.0, 9.3 + run / 2.0) - normal * 0.15
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.6, 0.3, length + 0.2)
	cs.shape = shape
	cs.transform = Transform3D(basis, mid)
	_body(r).add_child(cs)
	var steps := 16
	for i in steps:
		var z0 := 9.3 + run * i / steps
		var y_top := -rise * (i + 0.5) / steps
		box(r, Vector3(11.2, y_top - 0.25, z0), Vector3(13.8, y_top, z0 + run / steps + 0.01), C_WOOD.darkened(0.1 * (i % 2)), false)
	# Handrail.
	for i in 6:
		var z := 9.4 + i * 1.1
		var y := -rise * (z - 9.3) / run
		box(r, Vector3(13.75, y, z - 0.03), Vector3(13.8, y + 0.9, z + 0.03), C_DARKWOOD, false)
	box_xf(r, Transform3D(basis, Vector3(13.77, -rise / 2.0 + 0.9, 9.3 + run / 2.0)), Vector3(0.06, 0.06, length), C_DARKWOOD, false)
	# Basement-level side walls of the stair shaft.
	wall(r, Vector2(11, 8.5), Vector2(11, 15), BY, -BY, C_CONCRETE)
	light(Color(0.9, 0.8, 0.55), 0.6, 5.0, Vector3(12.5, 1.8, 10.0), 0.0)
	marker("stairs", Vector3(12.6, 1.4, 9.0))


func _basement() -> void:
	var r := "basement"
	floor_rect(r, 4, 8.5, 14, 21, BY, C_CONCRETE)
	box(r, Vector3(4, -0.3, 15), Vector3(14, 0, 21), C_CONCRETE)  # ceiling slab under the yard
	box(r, Vector3(4, -0.32, 8.5), Vector3(11, -0.3, 15), C_CONCRETE.lightened(0.05), false)
	wall(r, Vector2(4, 8.5), Vector2(4, 21), BY, BH + 0.3, C_CONCRETE)
	wall(r, Vector2(14, 8.5), Vector2(14, 21), BY, BH + 0.3, C_CONCRETE)
	wall(r, Vector2(4, 8.5), Vector2(14, 8.5), BY, BH + 0.3, C_CONCRETE)
	wall(r, Vector2(4, 21), Vector2(14, 21), BY, BH + 0.3, C_CONCRETE)
	# Furnace with a glowing grill.
	box(r, Vector3(4.3, BY, 9.0), Vector3(5.6, BY + 1.8, 10.0), Color(0.25, 0.25, 0.27))
	box(r, Vector3(4.6, BY + 0.3, 10.0), Vector3(5.3, BY + 0.7, 10.02), Color(1.0, 0.45, 0.1), false, true)
	box(r, Vector3(4.8, BY + 1.8, 9.3), Vector3(5.1, -0.3, 9.6), Color(0.35, 0.35, 0.37), false)
	light(Color(1.0, 0.45, 0.15), 1.0, 4.5, Vector3(5.0, BY + 0.6, 10.5), 0.15)
	# Washer, shelves, boxes.
	box(r, Vector3(6.4, BY, 8.7), Vector3(7.2, BY + 0.9, 9.4), Color(0.88, 0.88, 0.86))
	box(r, Vector3(6.6, BY + 0.4, 9.4), Vector3(7.0, BY + 0.8, 9.42), Color(0.3, 0.35, 0.45), false)
	box(r, Vector3(4.15, BY, 13.0), Vector3(4.65, BY + 2.0, 17.0), C_WOOD)
	for sy in [0.5, 1.1, 1.6]:
		for k in 5:
			box(r, Vector3(4.2, BY + sy, 13.2 + k * 0.75), Vector3(4.6, BY + sy + 0.3, 13.6 + k * 0.75), [Color(0.6, 0.5, 0.3), Color(0.4, 0.55, 0.35), Color(0.7, 0.3, 0.25)][k % 3], false)
	for bpos in [Vector3(9.5, 0, 9.2), Vector3(10.1, 0, 9.3), Vector3(9.7, 0.5, 9.25), Vector3(12.8, 0, 20.3), Vector3(13.3, 0, 19.6)]:
		box(r, Vector3(bpos.x - 0.28, BY + bpos.y, bpos.z - 0.28), Vector3(bpos.x + 0.28, BY + bpos.y + 0.5, bpos.z + 0.28), Color(0.55, 0.42, 0.28))
	# Old trunk (hiding spot).
	box(r, Vector3(7.7, BY, 20.0), Vector3(9.3, BY + 0.7, 20.85), Color(0.35, 0.22, 0.12))
	box(r, Vector3(7.68, BY + 0.55, 20.0), Vector3(9.32, BY + 0.62, 20.87), Color(0.75, 0.6, 0.3), false)
	hiding_spot("trunk", "old trunk", Vector3(8.5, BY + 0.8, 19.5), Vector3(1.8, 1.6, 1.2), Vector3(8.5, BY + 0.55, 20.4), Vector3(8.5, BY + 0.05, 19.3))
	# A single bare bulb that flickers. Of course it does.
	box(r, Vector3(8.45, -0.9, 15.95), Vector3(8.55, -0.3, 16.05), Color(0.2, 0.2, 0.2), false)
	box(r, Vector3(8.42, -1.05, 15.92), Vector3(8.58, -0.9, 16.08), Color(1.0, 0.95, 0.6), false, true)
	light(Color(0.95, 0.95, 0.65), 1.2, 8.0, Vector3(8.5, -1.2, 16.0), 0.6)
	marker("basement", Vector3(8.5, -1.5, 17.0))


func _shell() -> void:
	# Ceilings (visual only; walls already enclose everything).
	box("shell", Vector3(0, H, 0), Vector3(14, H + 0.2, 15), C_CEILING, false)
	# Ground-floor slab underside skirt so the stair shaft looks solid from below.
	box("shell", Vector3(0, -0.3, 0), Vector3(14, -0.29, 8.5), C_CEILING, false)


func _waypoints() -> void:
	var g: WaypointGraph = info.graph
	var pts := {
		# Living room
		"L_fort": Vector3(2.0, 0, 3.2), "L_tv": Vector3(3.2, 0, 1.5), "L_chair": Vector3(6.4, 0, 1.6),
		"L_arch_k": Vector3(7.35, 0, 3.25), "L_arch_h": Vector3(6.25, 0, 5.15), "L_west": Vector3(2.4, 0, 4.9),
		"L_curtain": Vector3(1.0, 0, 4.0),
		# Kitchen
		"K_arch": Vector3(8.7, 0, 3.25), "K_jar": Vector3(9.0, 0, 1.5), "K_micro": Vector3(10.5, 0, 1.5),
		"K_fridge": Vector3(12.3, 0, 1.8), "K_south": Vector3(9.3, 0, 5.0), "K_pantry": Vector3(12.6, 0, 4.8),
		# Hallway
		"H_closet": Vector3(1.5, 0, 7.25), "H_clock": Vector3(3.4, 0, 7.25), "H_bed": Vector3(5.1, 0, 7.25),
		"H_arch": Vector3(6.25, 0, 7.25), "H_bath": Vector3(8.6, 0, 7.25), "H_mid": Vector3(10.4, 0, 7.25),
		"H_base": Vector3(12.6, 0, 7.25),
		# Bedroom
		"B_door": Vector3(5.1, 0, 9.3), "B_mid": Vector3(5.0, 0, 11.2), "B_stand": Vector3(4.75, 0, 12.9),
		"B_foot": Vector3(3.2, 0, 11.6), "B_ward": Vector3(1.35, 0, 10.5),
		# Bathroom
		"R_door": Vector3(8.6, 0, 9.3), "R_mid": Vector3(8.9, 0, 11.5), "R_tub": Vector3(9.0, 0, 12.9),
		# Stairs + basement
		"S_top": Vector3(12.6, 0, 8.9), "S_bot": Vector3(12.6, BY, 15.8),
		"D_east": Vector3(12.5, BY, 17.5), "D_mid": Vector3(9.0, BY, 17.5), "D_trunk": Vector3(8.5, BY, 19.3),
		"D_shelf": Vector3(7.5, BY, 13.0), "D_furnace": Vector3(6.0, BY, 10.9),
	}
	for k in pts.keys():
		g.add_point(k, pts[k])
	var links := [
		["L_fort", "L_tv"], ["L_fort", "L_west"], ["L_tv", "L_chair"], ["L_chair", "L_arch_k"],
		["L_arch_k", "L_arch_h"], ["L_west", "L_arch_h"], ["L_west", "L_curtain"], ["L_fort", "L_curtain"],
		["L_arch_k", "K_arch"], ["K_arch", "K_jar"], ["K_arch", "K_south"], ["K_jar", "K_micro"],
		["K_micro", "K_fridge"], ["K_fridge", "K_pantry"], ["K_south", "K_pantry"],
		["L_arch_h", "H_arch"], ["H_closet", "H_clock"], ["H_clock", "H_bed"], ["H_bed", "H_arch"],
		["H_arch", "H_bath"], ["H_bath", "H_mid"], ["H_mid", "H_base"],
		["H_bed", "B_door"], ["B_door", "B_mid"], ["B_mid", "B_stand"], ["B_mid", "B_foot"],
		["B_foot", "B_ward"], ["B_door", "B_ward"],
		["H_bath", "R_door"], ["R_door", "R_mid"], ["R_mid", "R_tub"],
		["H_base", "S_top"], ["S_top", "S_bot"], ["S_bot", "D_east"], ["D_east", "D_mid"],
		["D_mid", "D_trunk"], ["D_mid", "D_shelf"], ["D_shelf", "D_furnace"],
	]
	for l in links:
		g.link(l[0], l[1])


func _commit() -> void:
	for room in batches.keys():
		var mb: MeshBatcher = batches[room]
		if mb.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_" + room
		mi.mesh = mb.build(material, emissive_material)
		root.add_child(mi)
