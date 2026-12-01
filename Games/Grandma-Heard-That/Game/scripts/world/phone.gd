## Your confiscated phone on Grandma's nightstand. When you get close it lights
## up — a notification is coming. Grab it before it buzzes, then RINGS.
class_name PhoneProp
extends Pickup

var ring_delay: float = 7.0
var trigger_distance: float = 4.5
var armed: bool = false
var countdown: float = -1.0
var ringing_time: float = 0.0
var screen: MeshInstance3D
var _buzz_timer: float = 0.0
var player_ref: Node3D


static func create_phone(pos: Vector3) -> PhoneProp:
	var p := PhoneProp.new()
	p.id = "phone"
	p.name = "Phone"
	p.item_id = "phone"
	p.props_key = "phone"
	p.display_name = "phone"
	p.position = pos
	p.visual = Node3D.new()
	p.visual.add_child(Shapes.box(Vector3(0.08, 0.012, 0.16), Color(0.1, 0.1, 0.12), Vector3(0, 0.006, 0)))
	p.screen = Shapes.box(Vector3(0.07, 0.002, 0.145), Color(0.05, 0.05, 0.08), Vector3(0, 0.013, 0))
	p.visual.add_child(p.screen)
	p.add_child(p.visual)
	p.setup_area(Vector3(0.45, 0.4, 0.45), Vector3(0, 0.1, 0))
	return p


func reset_for_round(round_def: Dictionary) -> void:
	super.reset_for_round(round_def)
	ring_delay = float(props_of(round_def, "phone").get("ring_delay", 7.0))
	armed = visible
	countdown = -1.0
	ringing_time = 0.0
	visual.position = Vector3.ZERO
	_screen(false)
	if ctx:
		ctx.stop_loop(self)


func _process(delta: float) -> void:
	if not visible or ctx == null or player_ref == null:
		return
	if armed and countdown < 0.0 and player_ref.global_position.distance_to(global_position) < trigger_distance:
		countdown = ring_delay
		_screen(true)
		ctx.toast("Your phone is lighting up... grab it before it rings!")
	if countdown < 0.0:
		return
	countdown -= delta
	_buzz_timer -= delta
	if countdown > 0.0:
		# Pre-notification: increasingly frequent buzzes.
		if _buzz_timer <= 0.0:
			_buzz_timer = clampf(countdown * 0.4, 0.5, 2.0)
			ctx.play_sfx_at("phone_buzz", global_position, -12.0 + (ring_delay - countdown))
			ctx.emit_noise(global_position, ctx.tuning.noise("phone_buzz_per_sec") * 0.5, "your phone buzzing")
			visual.position.x = 0.01
			create_tween().tween_property(visual, "position:x", 0.0, 0.2)
	else:
		if ringing_time == 0.0:
			ctx.start_loop(self, "phone_ring", global_position)
			ctx.toast("RING RING! Your phone is ringing!!")
			ctx.report_event("phone_rang", "phone")
		ringing_time += delta
		ctx.emit_noise(global_position, ctx.tuning.noise("phone_ring_per_sec") * delta, "your RINGING phone")
		if ringing_time > 4.0:
			ctx.stop_loop(self)
			armed = false
			countdown = -1.0
			_screen(false)


func _on_picked(_player) -> void:
	armed = false
	countdown = -1.0
	ctx.stop_loop(self)


func _screen(on: bool) -> void:
	screen.material_override = Shapes.mat(Color(0.6, 0.85, 1.0), 2.5) if on else Shapes.mat(Color(0.05, 0.05, 0.08))
