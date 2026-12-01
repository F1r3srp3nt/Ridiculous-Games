## Guided microphone calibration (pure logic).
##
## Phases:
##   SILENCE     – player stays quiet; we learn the background noise floor.
##   GAME_AUDIO  – the game plays a test sound while the player stays quiet; we learn
##                 how much of the game's own output leaks into the microphone.
##   VOICE       – player speaks/laughs normally; we learn their typical loudness.
##   DONE        – recommended settings are available via `result()`.
##
## Part of Ridiculous Interactive Shared/Audio.
class_name MicCalibrator
extends RefCounted

enum Phase { IDLE, SILENCE, GAME_AUDIO, VOICE, DONE }

signal phase_changed(phase: int)

var silence_duration: float = 3.0
var game_audio_duration: float = 2.0
var voice_duration: float = 3.0
## Set false to skip the GAME_AUDIO phase (e.g. when no test sound is available).
var measure_game_audio: bool = true
## Where on the 0..1 scale a normal voice should land after calibration.
var target_voice_level: float = 0.7
## Template used for the maths (dynamic range / margin).
var processor_template: MicNoiseProcessor = MicNoiseProcessor.new()

var phase: int = Phase.IDLE
var phase_time: float = 0.0

var _silence_db: Array[float] = []
var _silence_rms: Array[float] = []
var _bleed_ratios: Array[float] = []
var _voice_db: Array[float] = []


func start() -> void:
	_silence_db.clear()
	_silence_rms.clear()
	_bleed_ratios.clear()
	_voice_db.clear()
	_set_phase(Phase.SILENCE)


func is_running() -> bool:
	return phase != Phase.IDLE and phase != Phase.DONE


func phase_duration() -> float:
	match phase:
		Phase.SILENCE:
			return silence_duration
		Phase.GAME_AUDIO:
			return game_audio_duration
		Phase.VOICE:
			return voice_duration
	return 0.0


func phase_progress() -> float:
	var d := phase_duration()
	return 0.0 if d <= 0.0 else clampf(phase_time / d, 0.0, 1.0)


## Feed one measurement (linear RMS of mic, linear RMS of game output).
func feed(mic_rms: float, game_rms: float, delta: float) -> void:
	if not is_running():
		return
	var db := MicNoiseProcessor.amplitude_to_db(mic_rms)
	match phase:
		Phase.SILENCE:
			_silence_db.append(db)
			_silence_rms.append(mic_rms)
		Phase.GAME_AUDIO:
			if game_rms > 0.001:
				var floor_rms := _mean(_silence_rms)
				_bleed_ratios.append(maxf(mic_rms - floor_rms, 0.0) / game_rms)
		Phase.VOICE:
			_voice_db.append(db)
	phase_time += delta
	if phase_time >= phase_duration():
		_advance()


func _advance() -> void:
	match phase:
		Phase.SILENCE:
			_set_phase(Phase.GAME_AUDIO if measure_game_audio else Phase.VOICE)
		Phase.GAME_AUDIO:
			_set_phase(Phase.VOICE)
		Phase.VOICE:
			_set_phase(Phase.DONE)


func _set_phase(p: int) -> void:
	phase = p
	phase_time = 0.0
	phase_changed.emit(p)


## Recommended settings. Keys: noise_floor_db, voice_db, sensitivity, threshold,
## bleed_coefficient, quality ("good" | "too_quiet" | "no_signal").
func result() -> Dictionary:
	var floor_db := _percentile(_silence_db, 0.5) + 2.0 if not _silence_db.is_empty() else -55.0
	floor_db = clampf(floor_db, processor_template.min_floor_db, processor_template.max_floor_db)
	var voice_db := _percentile(_voice_db, 0.9) if not _voice_db.is_empty() else floor_db
	var usable := voice_db - floor_db - processor_template.floor_margin_db
	var quality := "good"
	if _silence_db.is_empty() or _percentile(_silence_db, 0.5) <= MicNoiseProcessor.SILENCE_DB + 1.0:
		quality = "no_signal"
	elif usable < 6.0:
		quality = "too_quiet"
	var sensitivity := target_voice_level * processor_template.dynamic_range_db / maxf(usable, 6.0)
	var bleed := clampf(_percentile(_bleed_ratios, 0.75), 0.0, 2.0) if not _bleed_ratios.is_empty() else processor_template.bleed_coefficient
	return {
		"noise_floor_db": floor_db,
		"voice_db": voice_db,
		"sensitivity": clampf(sensitivity, 0.25, 3.0),
		"threshold": 0.35,
		"bleed_coefficient": bleed,
		"quality": quality,
	}


static func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var s := 0.0
	for v in values:
		s += v
	return s / values.size()


static func _percentile(values: Array[float], p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var idx := clampi(int(round(p * (sorted.size() - 1))), 0, sorted.size() - 1)
	return sorted[idx]
