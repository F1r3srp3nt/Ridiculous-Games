## The microwave. Load a frozen burrito, start it, and stop it inside the green
## "hot window" — before the deafening BEEP BEEP BEEP at zero.
class_name Microwave
extends Interactable

enum Mode { EMPTY, LOADED, RUNNING }

var mode: int = Mode.EMPTY
var cook_time: float = 14.0
var hot_window: float = 4.0
var remaining: float = 0.0
var display: Label3D
var inner_light: OmniLight3D
var window_mesh: MeshInstance3D
var burrito_visual: Node3D
var plate: Node3D


static func create(pos: Vector3) -> Microwave:
	var m := Microwave.new()
	m.id = "microwave"
	m.name = "Microwave"
	m.display_name = "microwave"
	m.position = pos
	m.add_child(Shapes.box(Vector3(0.6, 0.34, 0.4), Color(0.82, 0.8, 0.76), Vector3(0, 0.17, 0)))
	m.window_mesh = Shapes.box(Vector3(0.36, 0.22, 0.01), Color(0.08, 0.08, 0.06), Vector3(-0.07, 0.17, 0.201))
	m.add_child(m.window_mesh)
	m.add_child(Shapes.box(Vector3(0.13, 0.26, 0.01), Color(0.25, 0.25, 0.27), Vector3(0.21, 0.17, 0.201)))
	m.display = Label3D.new()
	m.display.text = "12:00"
	m.display.font_size = 40
	m.display.pixel_size = 0.0018
	m.display.modulate = Color(0.4, 1.0, 0.5)
	m.display.outline_size = 0
	m.display.position = Vector3(0.21, 0.27, 0.21)
	m.add_child(m.display)
	m.plate = Node3D.new()
	m.plate.position = Vector3(-0.07, 0.05, 0)
	m.add_child(m.plate)
	m.burrito_visual = Shapes.cylinder(0.05, 0.05, 0.22, Color(0.92, 0.85, 0.6), Vector3(0, 0.05, 0))
	m.burrito_visual.rotation_degrees.z = 90
	m.plate.add_child(m.burrito_visual)
	m.inner_light = Shapes.omni(Color(1.0, 0.85, 0.5), 0.8, 2.0, Vector3(-0.07, 0.2, 0.35))
	m.add_child(m.inner_light)
	m.setup_area(Vector3(0.7, 0.45, 0.6), Vector3(0, 0.2, 0.1))
	return m


func get_prompt(player) -> String:
	match mode:
		Mode.RUNNING:
			return "STOP the microwave"
		Mode.LOADED:
			return "Start the microwave"
	if player != null and player.has_item("burrito"):
		return "Put the burrito in & start"
	return "Microwave (needs a frozen burrito)"


func can_interact(player) -> bool:
	return mode != Mode.EMPTY or (player != null and player.has_item("burrito"))


func interact(player) -> void:
	match mode:
		Mode.EMPTY:
			player.take_item("burrito")
			burrito_visual.visible = true
			_start()
		Mode.LOADED:
			_start()
		Mode.RUNNING:
			_stop(player)


func _start() -> void:
	mode = Mode.RUNNING
	remaining = cook_time
	inner_light.visible = true
	window_mesh.material_override = Shapes.mat(Color(1.0, 0.8, 0.4), 1.5)
	ctx.play_sfx_at("microwave_start", global_position)
	ctx.emit_noise(global_position, ctx.tuning.noise("microwave_start"), "the microwave")
	ctx.start_loop(self, "microwave_hum_loop", global_position)
	ctx.report_event("microwave_started", id)


func _stop(player) -> void:
	ctx.stop_loop(self)
	ctx.play_sfx_at("microwave_stop", global_position)
	_lights_off()
	if remaining <= hot_window:
		mode = Mode.EMPTY
		burrito_visual.visible = false
		player.give_item("hot_burrito", "steaming burrito")
		ctx.toast("Perfectly hot. Perfectly silent.")
		ctx.report_event("microwave_stopped_hot", id)
	else:
		mode = Mode.LOADED
		ctx.toast("Still frozen in the middle! Start it again.")
		ctx.report_event("microwave_stopped_cold", id)


func _process(delta: float) -> void:
	if mode != Mode.RUNNING:
		return
	remaining -= delta
	var secs := maxf(remaining, 0.0)
	display.text = "0:%02d" % int(ceil(secs))
	display.modulate = Color(0.3, 1.0, 0.4) if secs <= hot_window else Color(1.0, 0.45, 0.3)
	plate.rotation.y += delta * 2.0
	ctx.emit_noise(global_position, ctx.tuning.noise("microwave_hum_per_sec") * delta, "the microwave hum")
	if remaining <= 0.0:
		_beep()


func _beep() -> void:
	mode = Mode.EMPTY
	ctx.stop_loop(self)
	_lights_off()
	burrito_visual.visible = false
	display.text = "BEEP"
	display.modulate = Color(1, 0.2, 0.2)
	ctx.play_sfx_at("microwave_beep", global_position, 4.0)
	ctx.emit_noise(global_position, ctx.tuning.noise("microwave_beep"), "the microwave BEEP")
	ctx.toast("BEEP! BEEP! BEEEEP! The burrito EXPLODED.")
	ctx.report_event("microwave_beeped", id)


func _lights_off() -> void:
	inner_light.visible = false
	window_mesh.material_override = Shapes.mat(Color(0.08, 0.08, 0.06))


func reset_for_round(round_def: Dictionary) -> void:
	var cfg := props_of(round_def)
	cook_time = float(cfg.get("cook_time", 14.0))
	hot_window = float(cfg.get("hot_window", 4.0))
	mode = Mode.EMPTY
	remaining = 0.0
	burrito_visual.visible = false
	display.text = "12:00"
	display.modulate = Color(0.4, 1.0, 0.5)
	_lights_off()
	if ctx:
		ctx.stop_loop(self)


func marker_position() -> Vector3:
	return global_position + Vector3.UP * 0.7
