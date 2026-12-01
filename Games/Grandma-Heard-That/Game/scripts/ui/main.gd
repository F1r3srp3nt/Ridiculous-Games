## Screen router: splash -> main menu -> (mic consent) -> game, with settings
## and calibration as overlays.
extends Node

var _screen: Node
var _overlay: Node
var _ui_layer: CanvasLayer


func _ready() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 20
	_ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui_layer)
	var splash := SplashScreen.new()
	splash.finished.connect(show_menu)
	_set_screen(splash, true)


func show_menu() -> void:
	get_tree().paused = false
	var menu := MainMenu.new()
	menu.play_requested.connect(_on_play)
	menu.settings_requested.connect(_open_settings)
	menu.calibration_requested.connect(_open_calibration)
	_set_screen(menu, true)


func _on_play(round_number: int) -> void:
	if not bool(App.save.mic.consent_asked):
		var consent := MicConsentScreen.new()
		consent.decided.connect(func(enabled):
			App.set_mic_enabled(enabled)
			_close_overlay()
			_start_game(round_number))
		_open_overlay(consent)
		return
	_start_game(round_number)


func _start_game(round_number: int) -> void:
	App.requested_round = round_number
	var game := Game.new()
	game.name = "Game"
	game.exit_to_menu.connect(show_menu)
	_set_screen(game, false)


func _open_settings() -> void:
	var s := SettingsScreen.new()
	s.closed.connect(func(): _close_overlay(); show_menu())
	s.calibration_requested.connect(_open_calibration)
	_open_overlay(s)


func _open_calibration() -> void:
	var c := CalibrationScreen.new()
	c.closed.connect(func(): _close_overlay(); show_menu())
	_open_overlay(c)


func _open_overlay(node: Control) -> void:
	_close_overlay()
	_overlay = node
	_ui_layer.add_child(node)


func _close_overlay() -> void:
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


func _set_screen(node: Node, is_ui: bool) -> void:
	_close_overlay()
	if _screen and is_instance_valid(_screen):
		_screen.queue_free()
	_screen = node
	if is_ui:
		_ui_layer.add_child(node)
	else:
		add_child(node)
