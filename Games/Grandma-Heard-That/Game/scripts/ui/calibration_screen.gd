## Guided microphone calibration with a live meter.
##   1. Stay quiet   -> background noise floor
##   2. Test sound   -> how much game audio leaks into the mic
##   3. Talk/laugh   -> your normal loudness
class_name CalibrationScreen
extends Control

signal closed

var calibrator := MicCalibrator.new()
var _status: Label
var _instructions: Label
var _meter: ProgressBar
var _threshold_marker: ColorRect
var _phase_bar: ProgressBar
var _start_btn: Button
var _save_btn: Button
var _result: Dictionary = {}
var _test_sound_timer: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var vb := UiKit.modal(self, 760, 0.9)
	vb.add_child(UiKit.label("MICROPHONE SETUP", 40, UiKit.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(UiKit.label("Loudness only, measured on this device. Nothing is recorded, saved or sent.", 16, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	_status = UiKit.label("", 18, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_status)
	vb.add_child(UiKit.label("Live loudness (white line = 'too loud')", 16, UiKit.MUTED))
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(600, 28)
	_meter = UiKit.bar(UiKit.PINK, 28)
	_meter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(_meter)
	_threshold_marker = ColorRect.new()
	_threshold_marker.color = Color.WHITE
	_threshold_marker.size = Vector2(4, 36)
	_threshold_marker.position.y = -4
	holder.add_child(_threshold_marker)
	vb.add_child(holder)
	_instructions = UiKit.label("Calibrating takes about 8 seconds. Find your usual playing spot.", 24, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_instructions)
	_phase_bar = UiKit.bar(UiKit.ACCENT, 10)
	vb.add_child(_phase_bar)
	_start_btn = UiKit.button("START", _start, 26, 220)
	_save_btn = UiKit.button("SAVE", _save, 26, 220)
	_save_btn.disabled = true
	vb.add_child(UiKit.row([_start_btn, _save_btn]))
	vb.add_child(UiKit.row([UiKit.button("BACK", func(): closed.emit(), 22, 200)]))
	calibrator.phase_changed.connect(_on_phase)
	if not App.mic.is_enabled():
		App.set_mic_enabled(true)


func _start() -> void:
	if App.mic.status == MicrophoneMonitor.Status.UNAVAILABLE:
		App.mic.retry()
	App.mic.processor.adaptive_floor = false
	calibrator.start()
	_save_btn.disabled = true


func _on_phase(phase: int) -> void:
	match phase:
		MicCalibrator.Phase.SILENCE:
			_instructions.text = "1/3  Stay completely quiet..."
		MicCalibrator.Phase.GAME_AUDIO:
			_instructions.text = "2/3  Still quiet — we're playing a test sound."
			_test_sound_timer = 0.0
		MicCalibrator.Phase.VOICE:
			_instructions.text = "3/3  Now laugh or say \"GRANDMA!\" like you normally would."
		MicCalibrator.Phase.DONE:
			App.mic.processor.adaptive_floor = true
			_result = calibrator.result()
			match str(_result.quality):
				"good":
					_instructions.text = "Done! Background %.0f dB, voice %.0f dB. Press SAVE." % [_result.noise_floor_db, _result.voice_db]
					_save_btn.disabled = false
				"too_quiet":
					_instructions.text = "Your voice was barely louder than the room. Try again a bit louder, or save anyway."
					_save_btn.disabled = false
				_:
					_instructions.text = "No microphone signal. Check the permission in your device settings, then try again. (The game works fine without a mic.)"


func _save() -> void:
	App.apply_calibration(_result)
	_instructions.text = "Saved! Grandma is now tuned to your voice."
	_save_btn.disabled = true


func _process(delta: float) -> void:
	var mic := App.mic
	_status.text = "Microphone: %s" % mic.status_label()
	_meter.value = mic.get_level()
	_threshold_marker.position.x = mic.processor.threshold * _meter.size.x
	if calibrator.is_running():
		calibrator.feed(mic.last_rms, mic.last_game_level, delta)
		_phase_bar.value = calibrator.phase_progress()
		if calibrator.phase == MicCalibrator.Phase.GAME_AUDIO:
			_test_sound_timer -= delta
			if _test_sound_timer <= 0.0:
				_test_sound_timer = 1.0
				Audio.play_ui("phone_ring")


func _exit_tree() -> void:
	App.mic.processor.adaptive_floor = true
