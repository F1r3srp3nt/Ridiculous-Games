## Owns the microphone lifecycle for a game: consent, start/stop, background
## handling, permission-denied detection, smoothing, and debug simulation.
##
## Privacy contract (see Documentation/MICROPHONE_PRIVACY.md):
##   * capture only starts after `set_enabled(true)` (explicit in-game opt-in);
##   * only a loudness number is derived; samples are discarded every frame;
##   * nothing is recorded, stored or transmitted;
##   * capture stops whenever the app is backgrounded or loses focus.
##
## Fallback: if capture can't start, or produces no signal within
## `start_timeout` seconds (typical of a denied permission or missing device),
## the status becomes UNAVAILABLE and `get_level()` returns 0 — the game stays
## fully playable. Debug simulation works in every status.
##
## Part of Ridiculous Interactive Shared/Audio.
class_name MicrophoneMonitor
extends Node

enum Status { OFF, STARTING, ACTIVE, UNAVAILABLE, PAUSED }

signal status_changed(status: int)

## Seconds without any non-zero signal before we assume capture is denied/unavailable.
@export var start_timeout: float = 3.0
## Seconds without frames while ACTIVE before treating the device as lost.
@export var dropout_timeout: float = 2.5

var processor: MicNoiseProcessor = MicNoiseProcessor.new()
var backend: MicCaptureBackend
var status: int = Status.OFF

## Debug/accessibility simulation. When enabled, `simulated_level` replaces the mic.
var simulation_enabled: bool = false
var simulated_level: float = 0.0

## Last raw readings (for calibration UI / meters).
var last_rms: float = 0.0
var last_game_level: float = 0.0

var _wanted := false
var _status_time := 0.0
var _no_signal_time := 0.0
var _backgrounded := false


func _init(p_backend: MicCaptureBackend = null) -> void:
	backend = p_backend if p_backend != null else GodotMicCaptureBackend.new()


func _process(delta: float) -> void:
	tick(delta)


## User consent switch. Starting capture may trigger the OS permission prompt.
func set_enabled(enabled: bool) -> void:
	_wanted = enabled
	if enabled and not _backgrounded:
		_start_capture()
	elif not enabled:
		_stop_capture(Status.OFF)


func is_enabled() -> bool:
	return _wanted


## Retry after the user fixed permissions in system settings.
func retry() -> void:
	if _wanted:
		_stop_capture(Status.OFF)
		_start_capture()


func tick(delta: float) -> void:
	_status_time += delta
	if status != Status.STARTING and status != Status.ACTIVE:
		processor.process(0.0, delta)
		return
	var reading: Dictionary = backend.read()
	var frames: int = reading.get("frames", 0)
	last_rms = reading.get("rms", 0.0)
	last_game_level = backend.game_output_level()
	var has_signal := frames > 0 and last_rms > 0.0
	_no_signal_time = 0.0 if has_signal else _no_signal_time + delta

	if status == Status.STARTING:
		if has_signal:
			_set_status(Status.ACTIVE)
		elif _status_time >= start_timeout:
			_stop_capture(Status.UNAVAILABLE)
			return
	elif status == Status.ACTIVE and _no_signal_time >= dropout_timeout:
		_stop_capture(Status.UNAVAILABLE)
		return
	processor.process(last_rms if has_signal else 0.0, delta, last_game_level)


## Smoothed loudness 0..1 (simulation overrides the mic).
func get_level() -> float:
	if simulation_enabled:
		return clampf(simulated_level, 0.0, 1.0)
	return processor.level if status == Status.ACTIVE else 0.0


## 0..1 amount above the threshold; 0 when quiet.
func get_excess() -> float:
	var lvl := get_level()
	var t := processor.threshold
	if lvl < t:
		return 0.0
	return clampf((lvl - t) / maxf(1.0 - t, 0.001), 0.0, 1.0)


func is_loud() -> bool:
	return get_level() >= processor.threshold


## True when the game is running without a live microphone (and no simulation).
func is_fallback() -> bool:
	return status != Status.ACTIVE and not simulation_enabled


func is_capturing() -> bool:
	return status == Status.STARTING or status == Status.ACTIVE


func status_label() -> String:
	if simulation_enabled:
		return "SIMULATED"
	match status:
		Status.OFF:
			return "OFF"
		Status.STARTING:
			return "STARTING"
		Status.ACTIVE:
			return "LISTENING"
		Status.UNAVAILABLE:
			return "UNAVAILABLE"
		Status.PAUSED:
			return "PAUSED"
	return "?"


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			on_backgrounded()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			on_foregrounded()
		NOTIFICATION_PREDELETE:
			if backend != null:
				backend.stop()


func on_backgrounded() -> void:
	_backgrounded = true
	if is_capturing():
		_stop_capture(Status.PAUSED)


func on_foregrounded() -> void:
	_backgrounded = false
	if _wanted and (status == Status.PAUSED or status == Status.OFF):
		_start_capture()


func _start_capture() -> void:
	if is_capturing():
		return
	processor.reset()
	_no_signal_time = 0.0
	if backend.start(self):
		_set_status(Status.STARTING)
	else:
		_set_status(Status.UNAVAILABLE)


func _stop_capture(new_status: int) -> void:
	backend.stop()
	processor.reset()
	_set_status(new_status)


func _set_status(s: int) -> void:
	_status_time = 0.0
	if s == status:
		return
	status = s
	status_changed.emit(s)
