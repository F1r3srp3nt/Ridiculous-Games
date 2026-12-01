## Global application state (autoload "App"): data, save, settings, input map,
## microphone ownership and streamer options. Local-first: nothing here talks
## to the network.
extends Node

const SAVE_PATH := "user://grandma_heard_that_save.json"
const STUDIO := "Ridiculous Interactive"
const PRODUCTION_CREDIT := "A Hakmi Capital Group production"

signal settings_changed

var tuning: Tuning
var catalog: RoundCatalog
var difficulty: DifficultyModel
var lines: Dictionary = {}
var store: JsonSaveStore
var save: SaveData
var session: GameSession
var mic: MicrophoneMonitor
var streamer: StreamerHudOptions
var moments := StreamerMoments.new()
## Round the next Game should start with.
var requested_round: int = 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input_map()
	tuning = Tuning.load_default()
	catalog = RoundCatalog.from_file("res://data/rounds.json")
	difficulty = tuning.make_difficulty()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/voice_lines.json"))
	lines = parsed if parsed is Dictionary else {}
	store = JsonSaveStore.new(SAVE_PATH)
	save = SaveData.from_dict(store.load())
	session = GameSession.new(save)
	streamer = StreamerHudOptions.from_dict(save.settings.get("streamer", {}))
	mic = MicrophoneMonitor.new()
	mic.name = "Microphone"
	mic.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(mic)
	apply_settings()
	if bool(save.mic.enabled):
		mic.set_enabled(true)


func save_game() -> void:
	save.settings["streamer"] = streamer.to_dict()
	store.save(save.to_dict())


func setting(key: String):
	return save.settings.get(key, SaveData.DEFAULT_SETTINGS.get(key))


func set_setting(key: String, value) -> void:
	save.settings[key] = value
	apply_settings()
	save_game()


func apply_settings() -> void:
	if Audio:
		Audio.set_bus_volume("Music", float(setting("music_volume")))
		Audio.set_bus_volume("SFX", float(setting("sfx_volume")))
		Audio.set_bus_volume("Voice", float(setting("voice_volume")))
	Engine.max_fps = 30 if bool(setting("battery_saver")) else 60
	mic.processor.apply_settings(save.mic)
	mic.simulation_enabled = bool(setting("debug_mic_simulation")) and mic.simulated_level > 0.0
	settings_changed.emit()


## Explicit in-game consent. Starting capture may show the OS permission prompt.
func set_mic_enabled(enabled: bool) -> void:
	save.mic["consent_asked"] = true
	save.mic["enabled"] = enabled
	mic.set_enabled(enabled)
	save_game()


func apply_calibration(result: Dictionary) -> void:
	for k in ["noise_floor_db", "sensitivity", "threshold", "bleed_coefficient"]:
		if result.has(k):
			save.mic[k] = result[k]
	save.mic["calibrated"] = true
	mic.processor.apply_settings(save.mic)
	save_game()


## Debug / accessibility: drive the mic level from the UI or keyboard.
func set_simulated_mic(level: float) -> void:
	mic.simulated_level = level
	mic.simulation_enabled = level > 0.0


func is_touch_ui() -> bool:
	return DisplayServer.is_touchscreen_available() or bool(setting("force_touch_controls"))


func personal_best_text() -> String:
	if save.best_round_cleared <= 0:
		return "Personal best: no rounds cleared yet"
	return "Personal best: Round %d cleared" % save.best_round_cleared


func moment(kind: String, data: Dictionary = {}) -> void:
	moments.emit_moment(kind, data)


func _setup_input_map() -> void:
	# Ints are physical keys; "joy:N" are gamepad buttons; [axis, dir] are sticks.
	var map := {
		"move_forward": [KEY_W, KEY_UP, [JOY_AXIS_LEFT_Y, -1.0]],
		"move_back": [KEY_S, KEY_DOWN, [JOY_AXIS_LEFT_Y, 1.0]],
		"move_left": [KEY_A, KEY_LEFT, [JOY_AXIS_LEFT_X, -1.0]],
		"move_right": [KEY_D, KEY_RIGHT, [JOY_AXIS_LEFT_X, 1.0]],
		"look_up": [[JOY_AXIS_RIGHT_Y, -1.0]],
		"look_down": [[JOY_AXIS_RIGHT_Y, 1.0]],
		"look_left": [[JOY_AXIS_RIGHT_X, -1.0]],
		"look_right": [[JOY_AXIS_RIGHT_X, 1.0]],
		"interact": [KEY_E, KEY_SPACE, "joy:%d" % JOY_BUTTON_A],
		"sneak": [KEY_CTRL, KEY_C, "joy:%d" % JOY_BUTTON_LEFT_SHOULDER],
		"sneak_toggle": [KEY_Q, "joy:%d" % JOY_BUTTON_B],
		"sprint": [KEY_SHIFT, "joy:%d" % JOY_BUTTON_RIGHT_SHOULDER],
		"flashlight": [KEY_F, "joy:%d" % JOY_BUTTON_Y],
		"pause": [KEY_ESCAPE, KEY_P, "joy:%d" % JOY_BUTTON_START],
		"restart": [KEY_R, "joy:%d" % JOY_BUTTON_BACK],
		"debug_scream": [KEY_M],
		"debug_panel": [KEY_F1],
	}
	for action in map.keys():
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.25)
		for binding in map[action]:
			var ev: InputEvent
			if binding is String and binding == "mouse_left":
				var mb := InputEventMouseButton.new()
				mb.button_index = MOUSE_BUTTON_LEFT
				ev = mb
			elif binding is String and binding.begins_with("joy:"):
				var jb := InputEventJoypadButton.new()
				jb.button_index = int(binding.substr(4))
				ev = jb
			elif binding is Array:
				var ja := InputEventJoypadMotion.new()
				ja.axis = binding[0]
				ja.axis_value = binding[1]
				ev = ja
			else:
				var k := InputEventKey.new()
				k.physical_keycode = binding
				ev = k
			InputMap.action_add_event(action, ev)
