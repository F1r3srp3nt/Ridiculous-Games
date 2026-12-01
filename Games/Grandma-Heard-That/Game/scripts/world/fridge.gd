## The ancient, noisy fridge. Opening it pops the seal (loud), the compressor
## rattles while it is open, and the door alarm beeps if left open too long.
class_name Fridge
extends Interactable

const OPEN_DEG := 105.0

var door_hinge: Node3D
var inner_light: OmniLight3D
var shelf_slots: Array[Vector3] = []
var items: Array[Pickup] = []
var is_open: bool = false
var open_time: float = 0.0
var alarm_after: float = 9.0
var _alarm_sound_timer: float = 0.0


static func create(pos: Vector3) -> Fridge:
	# Fridge body faces +Z. Origin = floor centre of the body.
	var f := Fridge.new()
	f.id = "fridge"
	f.name = "Fridge"
	f.display_name = "fridge"
	f.position = pos
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.85, 1.9, 0.72)
	col.shape = shape
	col.position = Vector3(0, 0.95, -0.02)
	body.add_child(col)
	f.add_child(body)
	var cream := Color(0.86, 0.84, 0.72)
	# Shell with an open front (so the inside is visible).
	f.add_child(Shapes.box(Vector3(0.85, 1.9, 0.04), cream, Vector3(0, 0.95, -0.36)))
	f.add_child(Shapes.box(Vector3(0.04, 1.9, 0.72), cream, Vector3(-0.405, 0.95, 0)))
	f.add_child(Shapes.box(Vector3(0.04, 1.9, 0.72), cream, Vector3(0.405, 0.95, 0)))
	f.add_child(Shapes.box(Vector3(0.85, 0.06, 0.72), cream, Vector3(0, 1.87, 0)))
	f.add_child(Shapes.box(Vector3(0.85, 0.08, 0.72), cream, Vector3(0, 0.04, 0)))
	for y in [0.55, 1.0, 1.4]:
		f.add_child(Shapes.box(Vector3(0.76, 0.02, 0.62), Color(0.8, 0.9, 0.95), Vector3(0, y, 0)))
	f.add_child(Shapes.box(Vector3(0.77, 1.8, 0.02), Color(0.95, 0.97, 1.0), Vector3(0, 0.95, -0.33), ))
	f.shelf_slots = [Vector3(-0.2, 1.01, 0.05), Vector3(0.0, 0.56, 0.05), Vector3(0.2, 1.41, 0.05), Vector3(0.2, 0.56, 0.05)]
	# Door hinged on the +X side, swinging outward.
	f.door_hinge = Node3D.new()
	f.door_hinge.position = Vector3(0.425, 0, 0.37)
	f.add_child(f.door_hinge)
	var door_body := AnimatableBody3D.new()
	door_body.collision_layer = Layers.DOORS
	door_body.collision_mask = 0
	var dcol := CollisionShape3D.new()
	var dshape := BoxShape3D.new()
	dshape.size = Vector3(0.85, 1.86, 0.06)
	dcol.shape = dshape
	dcol.position = Vector3(-0.425, 0.95, 0.03)
	door_body.add_child(dcol)
	door_body.add_child(Shapes.box(Vector3(0.85, 1.86, 0.06), Color(0.9, 0.88, 0.76), Vector3(-0.425, 0.95, 0.03)))
	door_body.add_child(Shapes.box(Vector3(0.04, 0.5, 0.05), Color(0.7, 0.7, 0.72), Vector3(-0.78, 1.15, 0.09)))
	# Fridge magnets: a little bit of Grandma's life.
	door_body.add_child(Shapes.box(Vector3(0.12, 0.09, 0.01), Color(0.95, 0.3, 0.3), Vector3(-0.3, 1.5, 0.065)))
	door_body.add_child(Shapes.box(Vector3(0.1, 0.12, 0.01), Color(0.3, 0.6, 0.95), Vector3(-0.55, 1.35, 0.065)))
	door_body.add_child(Shapes.box(Vector3(0.18, 0.13, 0.01), Color(1.0, 1.0, 0.9), Vector3(-0.35, 1.2, 0.065)))
	f.door_hinge.add_child(door_body)
	f.inner_light = Shapes.omni(Color(0.85, 0.95, 1.0), 1.4, 3.2, Vector3(0, 1.2, 0.5))
	f.inner_light.visible = false
	f.add_child(f.inner_light)
	f.setup_area(Vector3(1.0, 1.9, 1.3), Vector3(0, 0.95, 0.4))
	return f


func get_prompt(player) -> String:
	return "%s the fridge%s" % ["Close" if is_open else "Open", " (gently)" if is_sneaking(player) else ""]


func interact(player) -> void:
	var sneak := is_sneaking(player)
	if is_open:
		_set_open(false)
		ctx.play_sfx_at("fridge_close", global_position, -6.0 if sneak else 0.0)
		ctx.emit_noise(global_position, ctx.tuning.noise("fridge_close") * (0.5 if sneak else 1.0), "the fridge door")
		ctx.report_event("close", id)
	else:
		_set_open(true)
		ctx.play_sfx_at("fridge_open", global_position, -4.0 if sneak else 2.0)
		ctx.emit_noise(global_position, ctx.tuning.noise("fridge_open") * (0.6 if sneak else 1.0), "the fridge seal")
		ctx.report_event("open", id)


func _set_open(open: bool) -> void:
	is_open = open
	open_time = 0.0
	inner_light.visible = open
	var tw := create_tween()
	tw.tween_property(door_hinge, "rotation_degrees:y", OPEN_DEG if open else 0.0, 0.35)
	for p in items:
		if p.visible:
			p.enabled = open
	if open:
		ctx.start_loop(self, "fridge_hum_loop", global_position + Vector3.UP)
	else:
		ctx.stop_loop(self)


func _process(delta: float) -> void:
	if not is_open or ctx == null:
		return
	open_time += delta
	ctx.emit_noise(global_position, ctx.tuning.noise("fridge_hum_per_sec") * delta, "the rattling fridge")
	if open_time >= alarm_after:
		ctx.emit_noise(global_position, ctx.tuning.noise("fridge_alarm_per_sec") * delta, "the fridge door alarm")
		_alarm_sound_timer -= delta
		if _alarm_sound_timer <= 0.0:
			_alarm_sound_timer = 1.8
			ctx.play_sfx_at("microwave_beep", global_position + Vector3.UP, -3.0, 1.3)
			if open_time - alarm_after < 1.8:
				ctx.toast("BEEP! The fridge alarm! Close the door!")


func reset_for_round(round_def: Dictionary) -> void:
	var cfg := props_of(round_def)
	alarm_after = float(cfg.get("alarm_after", 9.0))
	is_open = false
	open_time = 0.0
	door_hinge.rotation_degrees.y = 0.0
	inner_light.visible = false
	if ctx:
		ctx.stop_loop(self)
	var contents: Array = cfg.get("contents", [])
	for i in items.size():
		var p := items[i]
		var present := i < contents.size()
		p.set_present(present)
		p.enabled = false
		if present:
			_configure_item(p, str(contents[i]))


func _configure_item(p: Pickup, item: String) -> void:
	p.item_id = item
	p.display_name = {"milk": "chocolate milk", "burrito": "frozen burrito"}.get(item, item)
	for c in p.visual.get_children():
		c.visible = c.name == item


## Called by the builder: creates hidden pickups on the shelves.
func make_slots() -> Array[Pickup]:
	for i in shelf_slots.size():
		var v := Node3D.new()
		var milk := Shapes.box(Vector3(0.12, 0.22, 0.12), Color(0.45, 0.28, 0.18), Vector3(0, 0.11, 0))
		milk.name = "milk"
		milk.add_child(Shapes.box(Vector3(0.124, 0.08, 0.124), Color(0.95, 0.95, 0.9), Vector3(0, 0.02, 0)))
		var burrito := Shapes.cylinder(0.05, 0.05, 0.24, Color(0.92, 0.85, 0.6), Vector3(0, 0.05, 0))
		burrito.name = "burrito"
		burrito.rotation_degrees.z = 90
		v.add_child(milk)
		v.add_child(burrito)
		var p := Pickup.create("fridge_item_%d" % i, "milk", "chocolate milk", shelf_slots[i], v)
		p.managed = true
		p.ctx = ctx
		add_child(p)
		items.append(p)
	return items


func marker_position() -> Vector3:
	return global_position + Vector3(0, 2.2, 0.3)
