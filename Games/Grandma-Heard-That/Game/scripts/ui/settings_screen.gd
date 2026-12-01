## Settings: audio, controls, microphone, streamer HUD, battery, debug.
class_name SettingsScreen
extends Control

signal closed
signal calibration_requested


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var vb := UiKit.modal(self, 820, 0.85)
	vb.add_child(UiKit.label("SETTINGS", 44, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	_section(vb, "Audio")
	_slider(vb, "Music volume", "music_volume")
	_slider(vb, "Sound effects volume", "sfx_volume")
	_slider(vb, "Grandma's voice volume", "voice_volume")
	vb.add_child(UiKit.toggle("Subtitles for Grandma", bool(App.setting("subtitles")), func(v): App.set_setting("subtitles", v)))
	_section(vb, "Microphone")
	vb.add_child(UiKit.label("Grandma reacts to how LOUD you are in real life. Only a loudness number is used on this device — audio is never recorded, stored or sent.", 16, UiKit.MUTED))
	var mic_status := UiKit.label("", 18, UiKit.TEXT)
	vb.add_child(mic_status)
	var refresh := func(): mic_status.text = "Status: %s%s" % [App.mic.status_label(), "" if App.mic.status != MicrophoneMonitor.Status.UNAVAILABLE else " — the game is fully playable without it. To use it, allow microphone access in your device settings, then press Retry."]
	refresh.call()
	App.mic.status_changed.connect(func(_s): if is_instance_valid(mic_status): refresh.call())
	vb.add_child(UiKit.toggle("Use microphone", bool(App.save.mic.enabled), func(v): App.set_mic_enabled(v); refresh.call()))
	vb.add_child(UiKit.row([
		UiKit.button("CALIBRATE", func(): calibration_requested.emit(), 20, 200),
		UiKit.button("RETRY MIC", func(): App.mic.retry(); refresh.call(), 20, 200),
	]))
	vb.add_child(UiKit.label("Sensitivity", 16, UiKit.MUTED))
	vb.add_child(UiKit.slider(float(App.save.mic.sensitivity), func(v): App.save.mic["sensitivity"] = v; App.apply_settings(); App.save_game(), 0.25, 3.0, 0.05))
	vb.add_child(UiKit.label("Loudness threshold (higher = you can be louder)", 16, UiKit.MUTED))
	vb.add_child(UiKit.slider(float(App.save.mic.threshold), func(v): App.save.mic["threshold"] = v; App.apply_settings(); App.save_game(), 0.1, 0.9, 0.05))
	_section(vb, "Controls")
	vb.add_child(UiKit.label("Look sensitivity", 16, UiKit.MUTED))
	vb.add_child(UiKit.slider(float(App.setting("look_sensitivity")), func(v): App.set_setting("look_sensitivity", v), 0.3, 2.5, 0.05))
	vb.add_child(UiKit.toggle("Invert look Y", bool(App.setting("invert_y")), func(v): App.set_setting("invert_y", v)))
	vb.add_child(UiKit.toggle("Always show touch controls", bool(App.setting("force_touch_controls")), func(v): App.set_setting("force_touch_controls", v)))
	vb.add_child(UiKit.toggle("Objective marker", bool(App.setting("show_objective_marker")), func(v): App.set_setting("show_objective_marker", v)))
	_section(vb, "Streamer")
	var s := App.streamer
	vb.add_child(UiKit.toggle("Streamer mode (preset)", s.streamer_mode, func(v): s.apply_streamer_preset(v); _streamer_changed()))
	vb.add_child(UiKit.toggle("Big round counter", s.big_round_counter, func(v): s.big_round_counter = v; _streamer_changed()))
	vb.add_child(UiKit.toggle("Reaction meter (shows your mic)", s.reaction_meter, func(v): s.reaction_meter = v; _streamer_changed()))
	vb.add_child(UiKit.toggle("Shorts-safe HUD (keep HUD in a 9:16 column)", s.shorts_safe_framing, func(v): s.shorts_safe_framing = v; _streamer_changed()))
	vb.add_child(UiKit.toggle("Show 9:16 crop guides", s.show_crop_guides, func(v): s.show_crop_guides = v; _streamer_changed()))
	vb.add_child(UiKit.label("HUD scale", 16, UiKit.MUTED))
	vb.add_child(UiKit.slider(s.hud_scale, func(v): s.hud_scale = v; _streamer_changed(), 0.6, 1.6, 0.05))
	_section(vb, "Performance")
	vb.add_child(UiKit.toggle("Battery saver (30 FPS)", bool(App.setting("battery_saver")), func(v): App.set_setting("battery_saver", v)))
	_section(vb, "Debug")
	vb.add_child(UiKit.toggle("Mic simulation controls (hold M / on-screen SCREAM button)", bool(App.setting("debug_mic_simulation")), func(v): App.set_setting("debug_mic_simulation", v)))
	vb.add_child(UiKit.toggle("Show debug overlay (F1 in game)", not s.hide_debug, func(v): s.hide_debug = not v; _streamer_changed()))
	var back := UiKit.button("BACK", func(): closed.emit(), 26, 240)
	vb.add_child(UiKit.row([back]))
	back.grab_focus.call_deferred()


func _streamer_changed() -> void:
	App.save_game()
	App.apply_settings()


func _section(vb: VBoxContainer, text: String) -> void:
	var l := UiKit.label(text.to_upper(), 22, UiKit.PINK)
	vb.add_child(HSeparator.new())
	vb.add_child(l)


func _slider(vb: VBoxContainer, text: String, key: String) -> void:
	vb.add_child(UiKit.label(text, 16, UiKit.MUTED))
	vb.add_child(UiKit.slider(float(App.setting(key)), func(v): App.set_setting(key, v)))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
