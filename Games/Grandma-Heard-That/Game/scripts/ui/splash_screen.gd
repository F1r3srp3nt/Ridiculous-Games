## Studio splash: the Ridiculous Interactive "googly eyes" mark, then the
## Hakmi Capital Group production credit. Tap/click/any key skips.
class_name SplashScreen
extends Control

signal finished

var _t: float = 0.0
var _done := false
var _logo: Control
var _studio: Label
var _credit: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.02, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	add_child(vb)
	_logo = GooglyEyes.new()
	_logo.custom_minimum_size = Vector2(260, 140)
	_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(_logo)
	_studio = UiKit.label("RIDICULOUS\nINTERACTIVE", 64, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_studio)
	_credit = UiKit.label(App.PRODUCTION_CREDIT, 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_credit.modulate.a = 0.0
	vb.add_child(_credit)
	_logo.modulate.a = 0.0
	_studio.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_callback(func(): Audio.play_ui("splash_jingle"))
	tw.parallel().tween_property(_logo, "modulate:a", 1.0, 0.4)
	tw.parallel().tween_property(_studio, "modulate:a", 1.0, 0.5)
	tw.tween_interval(1.4)
	tw.tween_property(_logo, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(_studio, "modulate:a", 0.0, 0.35)
	tw.tween_property(_credit, "modulate:a", 1.0, 0.4)
	tw.tween_interval(1.3)
	tw.tween_property(_credit, "modulate:a", 0.0, 0.35)
	tw.tween_callback(_finish)


func _process(delta: float) -> void:
	_t += delta
	_studio.rotation = sin(_t * 9.0) * 0.02
	_studio.pivot_offset = _studio.size * 0.5


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventJoypadButton) and event.pressed:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


## The studio mark: two mismatched googly eyes whose pupils wobble.
class GooglyEyes:
	extends Control
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var eyes := [[c + Vector2(-62, 0), 56.0, 1.0], [c + Vector2(66, 8), 44.0, -1.3]]
		for e in eyes:
			var p: Vector2 = e[0]
			var r: float = e[1]
			draw_circle(p, r + 5, Color(0.1, 0.05, 0.1))
			draw_circle(p, r, Color(0.98, 0.97, 0.94))
			var wob := Vector2(sin(t * 7.0 * e[2]) , cos(t * 5.0 * e[2]) + 0.6).normalized() * r * 0.42
			draw_circle(p + wob, r * 0.45, Color(0.08, 0.05, 0.1))
			draw_circle(p + wob + Vector2(-r * 0.12, -r * 0.14), r * 0.11, Color(1, 1, 1))
