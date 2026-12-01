## On-screen touch controls with true multi-touch: a floating joystick on the
## left half, drag-to-look on the right half, and action buttons. Buttons drive
## the same InputMap actions as keyboard and gamepad.
class_name TouchControls
extends CanvasLayer

signal pause_pressed

const STICK_RADIUS := 90.0

var root: Control
var _move_touch := -1
var _move_origin := Vector2.ZERO
var _move_vec := Vector2.ZERO
var _look_touch := -1
var _look_last := Vector2.ZERO
var _look_delta := Vector2.ZERO
var _buttons: Array[Dictionary] = []  # {rect_node, action, toggle, touch}
var _stick_base: Control
var _stick_knob: Control


func _init() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_stick_base = _circle(STICK_RADIUS, Color(1, 1, 1, 0.12))
	_stick_knob = _circle(42.0, Color(1, 0.85, 0.3, 0.55))
	root.add_child(_stick_base)
	root.add_child(_stick_knob)
	_show_stick(false)
	_add_button("GRAB", "interact", Vector2(-170, -170), 78.0, false, UiKit.ACCENT)
	_add_button("SNEAK", "sneak_toggle", Vector2(-330, -110), 56.0, false, Color(0.6, 0.8, 1.0))
	_add_button("RUN", "sprint", Vector2(-160, -340), 52.0, false, UiKit.PINK)
	_add_button("LIGHT", "flashlight", Vector2(-320, -270), 44.0, false, Color(1, 1, 0.8))
	_add_button("II", "pause", Vector2(-70, 70), 40.0, false, Color(1, 1, 1))
	_add_button("SCREAM\n(sim)", "debug_scream", Vector2(110, 150), 56.0, false, UiKit.DANGER, true)


func set_enabled(on: bool) -> void:
	visible = on
	_refresh_debug()


func _refresh_debug() -> void:
	for b in _buttons:
		if b.debug:
			b.node.visible = bool(App.setting("debug_mic_simulation"))


func get_move_vector() -> Vector2:
	return _move_vec


func consume_look_delta() -> Vector2:
	var d := _look_delta
	_look_delta = Vector2.ZERO
	return d


func _process(_delta: float) -> void:
	if not visible:
		return
	_refresh_debug()
	var vp := root.get_viewport_rect().size
	for b in _buttons:
		var r: float = b.radius
		var anchor: Vector2 = b.offset
		var pos := Vector2(anchor.x if anchor.x >= 0 else vp.x + anchor.x, anchor.y if anchor.y >= 0 else vp.y + anchor.y)
		b.node.position = pos - Vector2(r, r)
		b.center = pos
		var active: bool = b.touch != -1 or (b.action == "sneak_toggle" and _sneak_on())
		b.node.modulate.a = 1.0 if active else 0.75


func _sneak_on() -> bool:
	var p := get_tree().get_first_node_in_group("player")
	return p != null and p.sneak_toggled


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _press_button(event.index, event.position):
				get_viewport().set_input_as_handled()
				return
			var half := root.get_viewport_rect().size.x * 0.5
			if event.position.x < half and _move_touch == -1:
				_move_touch = event.index
				_move_origin = event.position
				_show_stick(true)
				_place_stick(event.position)
			elif event.position.x >= half and _look_touch == -1:
				_look_touch = event.index
				_look_last = event.position
		else:
			_release_button(event.index)
			if event.index == _move_touch:
				_move_touch = -1
				_move_vec = Vector2.ZERO
				_show_stick(false)
			elif event.index == _look_touch:
				_look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == _move_touch:
			var off: Vector2 = event.position - _move_origin
			if off.length() > STICK_RADIUS:
				_move_origin += off - off.normalized() * STICK_RADIUS  # floating stick follows
				off = off.normalized() * STICK_RADIUS
			_move_vec = off / STICK_RADIUS
			_place_stick(_move_origin, _move_origin + off)
		elif event.index == _look_touch:
			_look_delta += event.position - _look_last
			_look_last = event.position


func _press_button(index: int, pos: Vector2) -> bool:
	for b in _buttons:
		if not b.node.visible:
			continue
		if pos.distance_to(b.center) <= b.radius * 1.15:
			b.touch = index
			if b.action == "pause":
				pause_pressed.emit()
			else:
				var ev := InputEventAction.new()
				ev.action = b.action
				ev.pressed = true
				Input.parse_input_event(ev)
			return true
	return false


func _release_button(index: int) -> void:
	for b in _buttons:
		if b.touch == index:
			b.touch = -1
			if b.action != "pause":
				var ev := InputEventAction.new()
				ev.action = b.action
				ev.pressed = false
				Input.parse_input_event(ev)


func _add_button(text: String, action: String, offset: Vector2, radius: float, _toggle: bool, color: Color, debug: bool = false) -> void:
	var c := _circle(radius, Color(color.r, color.g, color.b, 0.28))
	var l := UiKit.label(text, int(radius * 0.36), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(l)
	root.add_child(c)
	_buttons.append({"node": c, "action": action, "offset": offset, "radius": radius, "touch": -1, "center": Vector2.ZERO, "debug": debug})


func _circle(radius: float, color: Color) -> Control:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.set_border_width_all(3)
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(radius * 2, radius * 2)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _show_stick(on: bool) -> void:
	_stick_base.visible = on
	_stick_knob.visible = on


func _place_stick(base: Vector2, knob: Vector2 = Vector2.INF) -> void:
	if knob == Vector2.INF:
		knob = base
	_stick_base.position = base - _stick_base.size * 0.5
	_stick_knob.position = knob - _stick_knob.size * 0.5
