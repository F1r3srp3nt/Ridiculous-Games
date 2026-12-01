## Round intro card, round-cleared card, game-over ("GRANDMA HEARD THAT!")
## screen and pause menu. Runs while the tree is paused.
class_name GameOverlays
extends CanvasLayer

signal begin_requested
signal next_requested
signal restart_requested
signal menu_requested
signal resume_requested

const CAUGHT_CAPTIONS := [
	"Sent to bed without dessert.",
	"Grounded until you're 40.",
	"Forced to untangle Grandma's yarn. All of it.",
	"Sentenced to one (1) wet-thumb cowlick fix.",
	"Now you have to watch her shows with her.",
	"Tucked in SO tight you can't move.",
]

var root: Control
var _current: Control
var _pause: Control
var _intro_timer: float = -1.0


func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	add_child(root)


func hide_all() -> void:
	_intro_timer = -1.0
	if _current:
		_current.queue_free()
		_current = null


func _container() -> Control:
	hide_all()
	_current = Control.new()
	_current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_current)
	return _current


func show_intro(round_number: int, def: Dictionary, label: String, attempt: int) -> void:
	var vb := UiKit.modal(_container(), 760, 0.55)
	vb.add_child(UiKit.label(label, 26, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label(str(def.get("title", "")), 48, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	if def.get("is_remix", false):
		vb.add_child(UiKit.label("Round %d's own challenge is still in the workshop — enjoy this remix at round-%d difficulty." % [round_number, round_number], 18, UiKit.PINK, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label(str(def.get("intro", "")), 22, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	if def.has("tip"):
		vb.add_child(UiKit.label("TIP: " + str(def.tip), 18, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	if attempt > 1:
		vb.add_child(UiKit.label("Attempt %d" % attempt, 18, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var b := UiKit.button("SNEAK IN", func(): begin_requested.emit(), 32, 320)
	vb.add_child(UiKit.row([b]))
	b.grab_focus.call_deferred()
	_intro_timer = 9.0


func show_cleared(round_number: int, result: Dictionary, best: float, pb_text: String) -> void:
	var vb := UiKit.modal(_container(), 720, 0.6)
	vb.add_child(UiKit.label("ROUND %d CLEARED!" % round_number, 46, UiKit.OK, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Grandma slept right through it. Probably.", 22, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Time: %s   Best: %s" % [UiKit.format_time(result.get("time", 0.0)), UiKit.format_time(best)], 26, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	if result.get("new_best_time", false):
		vb.add_child(UiKit.label("NEW BEST TIME!", 24, UiKit.PINK, HORIZONTAL_ALIGNMENT_CENTER))
	if result.get("new_personal_best", false):
		vb.add_child(UiKit.label("NEW PERSONAL BEST!", 24, UiKit.PINK, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label(pb_text, 18, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var next := UiKit.button("NEXT ROUND", func(): next_requested.emit(), 30, 280)
	vb.add_child(UiKit.row([next, UiKit.button("MENU", func(): menu_requested.emit(), 24, 160)]))
	next.grab_focus.call_deferred()


func show_caught(_round_number: int, blame: Dictionary, attempt: int, pb_text: String) -> void:
	var c := _container()
	var vb := UiKit.modal(c, 780, 0.75)
	var title := UiKit.label("GRANDMA HEARD THAT!", 56, UiKit.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(title)
	vb.add_child(UiKit.label(CAUGHT_CAPTIONS[(attempt * 7 + Time.get_ticks_msec()) % CAUGHT_CAPTIONS.size()], 24, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var woke := str(blame.get("woke_by", ""))
	var loudest := str(blame.get("loudest", ""))
	var caught := str(blame.get("caught_by", ""))
	if woke != "":
		vb.add_child(UiKit.label("What woke her up: %s" % woke, 22, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	if loudest != "" and loudest != woke:
		vb.add_child(UiKit.label("Loudest thing tonight: %s" % loudest, 22, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	if caught != "":
		vb.add_child(UiKit.label("Busted because: %s" % caught, 20, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	if loudest.contains("microphone") or woke.contains("microphone") or caught.contains("noise in"):
		vb.add_child(UiKit.label("(That was YOU. In real life. She heard you.)", 18, UiKit.PINK, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Attempt %d   |   %s" % [attempt, pb_text], 18, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var again := UiKit.button("TRY AGAIN", func(): restart_requested.emit(), 34, 340)
	vb.add_child(UiKit.row([again, UiKit.button("MENU", func(): menu_requested.emit(), 24, 160)]))
	again.grab_focus.call_deferred()
	title.pivot_offset = Vector2(390, 30)
	title.scale = Vector2(1.6, 1.6)
	create_tween().tween_property(title, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func show_pause() -> void:
	hide_pause()
	_pause = Control.new()
	_pause.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_pause)
	var vb := UiKit.modal(_pause, 620, 0.7)
	vb.add_child(UiKit.label("PAUSED", 46, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Grandma is waiting. Patiently. Menacingly.", 20, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var resume := UiKit.button("RESUME", func(): resume_requested.emit(), 30)
	vb.add_child(UiKit.row([resume]))
	vb.add_child(UiKit.row([UiKit.button("RESTART ROUND", func(): restart_requested.emit(), 24)]))
	vb.add_child(UiKit.label("Music", 18, UiKit.MUTED))
	vb.add_child(UiKit.slider(float(App.setting("music_volume")), func(v): App.set_setting("music_volume", v)))
	vb.add_child(UiKit.label("Sound effects", 18, UiKit.MUTED))
	vb.add_child(UiKit.slider(float(App.setting("sfx_volume")), func(v): App.set_setting("sfx_volume", v)))
	vb.add_child(UiKit.row([UiKit.button("MAIN MENU", func(): menu_requested.emit(), 22, 240)]))
	resume.grab_focus.call_deferred()


func hide_pause() -> void:
	if _pause:
		_pause.queue_free()
		_pause = null


func _process(delta: float) -> void:
	if _intro_timer > 0.0:
		_intro_timer -= delta
		if _intro_timer <= 0.0:
			begin_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _pause and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		resume_requested.emit()
