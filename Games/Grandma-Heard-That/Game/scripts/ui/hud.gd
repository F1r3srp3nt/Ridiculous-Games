## In-game HUD. Every element lives inside `frame`, which StreamerHudOptions can
## shrink to a centred 9:16 column so vertical crops keep the HUD.
class_name Hud
extends CanvasLayer

const STATE_COLORS := [Color(0.6, 0.75, 1.0), Color(1.0, 0.9, 0.3), Color(1.0, 0.62, 0.2), Color(1.0, 0.5, 0.2), Color(1.0, 0.25, 0.2), Color(0.75, 0.72, 0.85)]
const STATE_TEXT := ["Zzz... sleeping", "Suspicious", "Investigating", "Searching", "CHASING YOU", "Going back to bed"]

var frame: Control
var round_label: Label
var title_label: Label
var timer_label: Label
var objective_label: Label
var objective_steps: Label
var prompt_label: Label
var inventory_label: Label
var toast_label: Label
var subtitle_label: Label
var awareness_eye: AwarenessEye
var awareness_label: Label
var awareness_bar: ProgressBar
var noise_bar: ProgressBar
var mic_bar: ProgressBar
var mic_threshold: ColorRect
var mic_status: Label
var reaction_panel: Control
var reaction_bar: ProgressBar
var hidden_overlay: Control
var debug_label: Label
var crop_guides: Control
var proximity_vignette: ColorRect

var _toast_time: float = 0.0
var _subtitle_time: float = 0.0
var _debug: bool = false
var _options: StreamerHudOptions


func _init() -> void:
	layer = 4
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	add_child(root)
	proximity_vignette = ColorRect.new()
	proximity_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	proximity_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	proximity_vignette.color = Color(0.6, 0.0, 0.05, 0.0)
	root.add_child(proximity_vignette)
	hidden_overlay = _make_hidden_overlay()
	root.add_child(hidden_overlay)
	crop_guides = Control.new()
	crop_guides.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crop_guides.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crop_guides)
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	_build_top()
	_build_objective()
	_build_awareness()
	_build_meters()
	_build_center()
	_build_reaction_meter()
	debug_label = UiKit.label("", 16, UiKit.MUTED)
	debug_label.position = Vector2(12, 200)
	debug_label.visible = false
	frame.add_child(debug_label)
	root.resized.connect(_layout)


func _build_top() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	frame.add_child(box)
	round_label = UiKit.label("ROUND 1 / 100", 30, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	title_label = UiKit.label("", 18, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	timer_label = UiKit.label("0:00.0", 18, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	for l in [round_label, title_label, timer_label]:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		box.add_child(l)
	box.set_meta("anchor", "top")


func _build_objective() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(330, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.03, 0.08, 0.6)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)
	objective_steps = UiKit.label("OBJECTIVE 1/2", 16, UiKit.ACCENT)
	objective_label = UiKit.label("", 22)
	objective_label.custom_minimum_size = Vector2(300, 0)
	inventory_label = UiKit.label("", 16, UiKit.MUTED)
	inventory_label.custom_minimum_size = Vector2(300, 0)
	objective_steps.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(objective_steps)
	vb.add_child(objective_label)
	vb.add_child(inventory_label)
	panel.position = Vector2(16, 16)
	panel.set_meta("anchor", "top_left")
	frame.add_child(panel)


func _build_awareness() -> void:
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.custom_minimum_size = Vector2(200, 0)
	vb.add_theme_constant_override("separation", 2)
	awareness_eye = AwarenessEye.new()
	awareness_eye.custom_minimum_size = Vector2(200, 70)
	vb.add_child(awareness_eye)
	awareness_label = UiKit.label(STATE_TEXT[0], 18, STATE_COLORS[0], HORIZONTAL_ALIGNMENT_CENTER)
	awareness_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(awareness_label)
	awareness_bar = UiKit.bar(UiKit.PINK, 10)
	vb.add_child(awareness_bar)
	vb.set_meta("anchor", "top_right")
	frame.add_child(vb)


func _build_meters() -> void:
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.custom_minimum_size = Vector2(230, 0)
	vb.add_theme_constant_override("separation", 4)
	var nl := UiKit.label("YOUR NOISE", 14, UiKit.MUTED)
	nl.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(nl)
	noise_bar = UiKit.bar(UiKit.ACCENT, 12)
	vb.add_child(noise_bar)
	mic_status = UiKit.label("MIC: OFF", 14, UiKit.MUTED)
	mic_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(mic_status)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(230, 14)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mic_bar = UiKit.bar(UiKit.PINK, 14)
	mic_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(mic_bar)
	mic_threshold = ColorRect.new()
	mic_threshold.color = Color.WHITE
	mic_threshold.size = Vector2(3, 18)
	mic_threshold.position = Vector2(0, -2)
	mic_threshold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(mic_threshold)
	vb.add_child(holder)
	vb.set_meta("anchor", "bottom_left")
	frame.add_child(vb)


func _build_center() -> void:
	prompt_label = UiKit.label("", 26, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	prompt_label.set_meta("anchor", "prompt")
	frame.add_child(prompt_label)
	toast_label = UiKit.label("", 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	toast_label.set_meta("anchor", "toast")
	frame.add_child(toast_label)
	subtitle_label = UiKit.label("", 24, Color(1, 0.85, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	subtitle_label.set_meta("anchor", "subtitle")
	frame.add_child(subtitle_label)


func _build_reaction_meter() -> void:
	reaction_panel = VBoxContainer.new()
	reaction_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rl := UiKit.label("REACTION\nMETER", 16, UiKit.PINK, HORIZONTAL_ALIGNMENT_CENTER)
	rl.autowrap_mode = TextServer.AUTOWRAP_OFF
	reaction_panel.add_child(rl)
	reaction_bar = UiKit.bar(UiKit.DANGER, 30)
	reaction_bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	reaction_bar.custom_minimum_size = Vector2(46, 260)
	reaction_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reaction_panel.add_child(reaction_bar)
	reaction_panel.set_meta("anchor", "right_middle")
	reaction_panel.visible = false
	frame.add_child(reaction_panel)


func _make_hidden_overlay() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.visible = false
	for side in [Control.PRESET_TOP_WIDE, Control.PRESET_BOTTOM_WIDE]:
		var r := ColorRect.new()
		r.color = Color(0, 0, 0, 0.92)
		r.set_anchors_preset(side)
		r.custom_minimum_size = Vector2(0, 0)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(r)
		r.set_meta("slat", side)
	var l := UiKit.label("HIDING... don't make a sound.", 26, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	l.set_meta("hint", true)
	c.add_child(l)
	return c


# ----------------------------------------------------------------- layout

func apply_streamer_options(o: StreamerHudOptions) -> void:
	_options = o
	reaction_panel.visible = o.reaction_meter
	round_label.add_theme_font_size_override("font_size", 52 if o.big_round_counter else 30)
	if o.hide_debug:
		_debug = false
		debug_label.visible = false
	frame.scale = Vector2.ONE * o.hud_scale
	_layout()


func _layout() -> void:
	var vp := frame.get_viewport_rect().size if frame.is_inside_tree() else Vector2(1280, 720)
	var rect := _options.hud_rect(vp) if _options else Rect2(Vector2.ZERO, vp)
	var s := frame.scale.x
	frame.position = rect.position
	frame.size = rect.size / s
	var w := frame.size.x
	var h := frame.size.y
	var narrow := w < 700
	for c in frame.get_children():
		if not c.has_meta("anchor"):
			continue
		# Controls outside containers never shrink on their own.
		c.reset_size()
		var cs: Vector2 = c.get_combined_minimum_size()
		match c.get_meta("anchor"):
			"top":
				c.size = Vector2(minf(w, 420), cs.y)
				c.position = Vector2((w - c.size.x) / 2, 8 if not narrow else 150)
			"top_left":
				c.position = Vector2(14, 14)
				c.custom_minimum_size.x = minf(330, w * 0.55)
			"top_right":
				c.position = Vector2(w - cs.x - 14, 14)
			"bottom_left":
				c.position = Vector2(14 if not narrow else (w - cs.x) / 2, h - cs.y - (14 if not narrow else 250))
			"prompt":
				c.size = Vector2(w * 0.9, 40)
				c.position = Vector2(w * 0.05, h * 0.62)
			"toast":
				c.size = Vector2(w * 0.9, 80)
				c.position = Vector2(w * 0.05, h * 0.3)
			"subtitle":
				c.size = Vector2(w * 0.86, 60)
				c.position = Vector2(w * 0.07, h * 0.75)
			"right_middle":
				c.position = Vector2(w - cs.x - 18, h * 0.32)
	for r in hidden_overlay.get_children():
		if r.has_meta("slat"):
			r.custom_minimum_size.y = vp.y * 0.38
			r.size = Vector2(vp.x, vp.y * 0.38)
			r.position.y = 0 if r.get_meta("slat") == Control.PRESET_TOP_WIDE else vp.y * 0.62
		elif r.has_meta("hint"):
			r.size = Vector2(vp.x, 40)
			r.position = Vector2(0, vp.y * 0.8)
	crop_guides.queue_redraw()
	if not crop_guides.draw.is_connected(_draw_guides):
		crop_guides.draw.connect(_draw_guides)


func _draw_guides() -> void:
	if _options == null or not _options.show_crop_guides:
		return
	var vp := crop_guides.get_viewport_rect().size
	var w := vp.y * 9.0 / 16.0
	var x0 := (vp.x - w) / 2
	for x in [x0, x0 + w]:
		crop_guides.draw_line(Vector2(x, 0), Vector2(x, vp.y), Color(1, 1, 1, 0.25), 2.0)


# ---------------------------------------------------------------- updates

func reset_round(round_text: String, title: String) -> void:
	round_label.text = round_text
	title_label.text = title
	set_prompt("", false)
	set_inventory([])
	set_hidden(false)
	toast_label.text = ""
	subtitle_label.text = ""
	_layout()


func set_objective(text: String, index: int, total: int) -> void:
	objective_label.text = text
	_layout.call_deferred()
	objective_steps.text = "OBJECTIVE %d/%d" % [mini(index + 1, total), total] if index < total else "ROUND CLEAR!"


func set_inventory(items: Array) -> void:
	inventory_label.text = "Carrying: " + ", ".join(items) if not items.is_empty() else ""
	_layout.call_deferred()


func set_prompt(prompt: String, touch: bool) -> void:
	if prompt == "":
		prompt_label.text = ""
	else:
		prompt_label.text = ("Tap GRAB: %s" if touch else "[E] %s") % prompt


func set_hidden(h: bool) -> void:
	hidden_overlay.visible = h
	_layout()


func set_timer(seconds: float) -> void:
	timer_label.text = UiKit.format_time(seconds)


func toast(text: String) -> void:
	toast_label.text = text
	_toast_time = 3.0
	toast_label.modulate.a = 1.0


func subtitle(text: String, asleep: bool) -> void:
	if not bool(App.setting("subtitles")):
		return
	subtitle_label.text = ("Grandma (asleep): " if asleep else "Grandma: ") + text
	_subtitle_time = 3.2


func toggle_debug() -> void:
	if _options and _options.hide_debug and App.streamer.streamer_mode:
		return
	_debug = not _debug
	debug_label.visible = _debug


func update_meters(noise: float, mic: MicrophoneMonitor, model: AwarenessModel, grandma_distance: float) -> void:
	noise_bar.value = clampf(noise / 25.0, 0.0, 1.0)
	var lvl := mic.get_level()
	mic_bar.value = lvl
	mic_threshold.position.x = mic.processor.threshold * mic_bar.size.x
	var status := mic.status_label()
	var col := UiKit.MUTED
	match status:
		"LISTENING", "SIMULATED":
			col = UiKit.DANGER if mic.is_loud() else UiKit.OK
		"UNAVAILABLE":
			col = Color(1, 0.7, 0.4)
	var suffix := ""
	if status == "UNAVAILABLE":
		suffix = " (playing without mic)"
	elif mic.is_loud():
		suffix = "  TOO LOUD!"
	mic_status.text = "MIC: %s%s" % [status, suffix]
	mic_status.add_theme_color_override("font_color", col)
	reaction_bar.value = lvl
	var s := model.state
	awareness_eye.openness = clampf(model.awareness / model.config.max_awareness, 0.0, 1.0)
	awareness_eye.color = STATE_COLORS[s]
	awareness_eye.angry = s == AwarenessModel.State.CHASING
	awareness_eye.queue_redraw()
	awareness_label.text = STATE_TEXT[s]
	awareness_label.add_theme_color_override("font_color", STATE_COLORS[s])
	awareness_bar.value = awareness_eye.openness
	# Red edge glow when she is chasing and close.
	var danger := 0.0
	if s == AwarenessModel.State.CHASING:
		danger = clampf(1.0 - grandma_distance / 8.0, 0.0, 1.0)
	proximity_vignette.color.a = lerpf(proximity_vignette.color.a, danger * 0.28, 0.1)
	if _debug:
		debug_label.text = "FPS %d | mic %s raw %.1f dB floor %.1f dB lvl %.2f thr %.2f | awareness %.1f | %s" % [
			Engine.get_frames_per_second(), status, mic.processor.raw_db, mic.processor.noise_floor_db, lvl,
			mic.processor.threshold, model.awareness, AwarenessModel.state_name(s)]


func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time < 0.6:
			toast_label.modulate.a = maxf(_toast_time / 0.6, 0.0)
	if _subtitle_time > 0.0:
		_subtitle_time -= delta
		if _subtitle_time <= 0.0:
			subtitle_label.text = ""


## Grandma's eye: closed when asleep, wide open (and red) when chasing.
class AwarenessEye:
	extends Control
	var openness: float = 0.0
	var color: Color = Color.WHITE
	var angry: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var w := minf(size.x * 0.42, 70.0)
		var h := maxf(2.0, w * 0.55 * openness)
		var pts := PackedVector2Array()
		for i in 33:
			var a := TAU * i / 32.0
			pts.append(c + Vector2(cos(a) * w, sin(a) * h))
		draw_colored_polygon(pts, Color(0.95, 0.93, 0.88) if openness > 0.05 else Color(0, 0, 0, 0))
		draw_polyline(pts, color, 3.0, true)
		if openness > 0.12:
			draw_circle(c, h * 0.75, Color(0.85, 0.1, 0.1) if angry else Color(0.2, 0.15, 0.25))
			draw_circle(c + Vector2(-h * 0.2, -h * 0.2), h * 0.18, Color(1, 1, 1, 0.8))
		else:
			for i in 5:
				var x := c.x - w * 0.8 + i * w * 0.4
				draw_line(Vector2(x, c.y), Vector2(x - 4, c.y + 10), color, 2.0)
