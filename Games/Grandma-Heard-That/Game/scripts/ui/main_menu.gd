## Main menu: key art, Play/Continue, round select, settings, mic setup,
## streamer mode toggle and personal best. No ads, no store, no account.
class_name MainMenu
extends Control

signal play_requested(round_number: int)
signal settings_requested
signal calibration_requested

const KEY_ART := "res://assets/art/grandma_key_art.jpg"

var _streamer_toggle: CheckButton
var _round_select: SpinBox


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.02, 0.07)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var art_tex: Texture2D = load(KEY_ART) if ResourceLoader.exists(KEY_ART) else null
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 0)
	add_child(hb)
	if art_tex:
		var art := TextureRect.new()
		art.texture = art_tex
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		art.size_flags_stretch_ratio = 1.0
		art.modulate = Color(0.85, 0.8, 0.85)
		hb.add_child(art)
	var right := MarginContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.1
	for side in ["left", "right", "top", "bottom"]:
		right.add_theme_constant_override("margin_" + side, 28)
	hb.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	scroll.add_child(vb)
	var title := UiKit.label("GRANDMA\nHEARD THAT!", 62, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(title)
	vb.add_child(UiKit.label("Don't wake Grandma. She hears EVERYTHING — including you.", 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var save := App.save
	var cont := clampi(save.highest_unlocked_round, 1, 9999)
	var play := UiKit.button("PLAY" if cont <= 1 else "CONTINUE — ROUND %d" % cont, func(): play_requested.emit(cont), 32, 380)
	vb.add_child(UiKit.row([play]))
	# Replay any unlocked round.
	_round_select = SpinBox.new()
	_round_select.min_value = 1
	_round_select.max_value = cont
	_round_select.value = cont
	_round_select.prefix = "Round"
	_round_select.custom_minimum_size = Vector2(180, 56)
	var replay := UiKit.button("PLAY ROUND", func(): play_requested.emit(int(_round_select.value)), 22, 180)
	if cont > 1:
		vb.add_child(UiKit.row([_round_select, replay]))
	vb.add_child(UiKit.row([
		UiKit.button("SETTINGS", func(): settings_requested.emit(), 22, 190),
		UiKit.button("MIC SETUP", func(): calibration_requested.emit(), 22, 190),
	]))
	_streamer_toggle = UiKit.toggle("Streamer mode", App.streamer.streamer_mode, func(v):
		App.streamer.apply_streamer_preset(v)
		App.save_game()
		App.apply_settings())
	vb.add_child(UiKit.row([_streamer_toggle]))
	vb.add_child(UiKit.label(App.personal_best_text(), 20, UiKit.PINK, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Times caught: %d   |   Rounds cleared: %d" % [save.total_caught, save.total_rounds_cleared], 16, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Free. No ads. No purchases. No account.\n%s · %s" % [App.STUDIO, App.PRODUCTION_CREDIT], 14, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	play.grab_focus.call_deferred()
	Audio.play_music("menu_theme_loop")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
