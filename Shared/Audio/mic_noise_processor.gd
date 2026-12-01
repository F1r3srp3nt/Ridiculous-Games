## Pure signal processing for microphone loudness. No audio is stored: each call
## receives a single RMS amplitude value and only a handful of floats are kept.
##
## Pipeline per frame:
##   1. Game-audio bleed compensation   (subtract the part of the game's own output
##                                       that leaks back into the microphone)
##   2. Background noise floor tracking  (minimum statistics: slow up, fast down)
##   3. Normalisation above the floor    (dB above floor -> 0..1, scaled by sensitivity)
##   4. Attack/release smoothing         (fast rise, slower decay)
##   5. Threshold test                   (is the player "too loud"?)
##
## Part of Ridiculous Interactive Shared/Audio. Engine-agnostic apart from GDScript.
class_name MicNoiseProcessor
extends RefCounted

const SILENCE_DB := -100.0

## Multiplier applied to the normalised level. 1.0 = default.
var sensitivity: float = 1.0
## Smoothed level (0..1) at or above which the player counts as "loud".
var threshold: float = 0.35
## Smoothing speeds (per second). Higher = faster.
var attack_speed: float = 22.0
var release_speed: float = 3.0
## Decibels above (floor + margin) that map to a full-scale level of 1.0.
var dynamic_range_db: float = 36.0
## Ignore anything closer than this to the noise floor.
var floor_margin_db: float = 6.0
## Current estimate of background noise, in dBFS.
var noise_floor_db: float = -55.0
## Clamp for the adaptive floor so a very loud room can't hide everything.
var min_floor_db: float = -80.0
var max_floor_db: float = -20.0
## Adaptation speeds of the floor, dB per second.
var floor_rise_db_per_sec: float = 3.0
var floor_fall_db_per_sec: float = 15.0
## Minimum-statistics window: the floor follows the quietest moment seen in the
## last `floor_window_sec` seconds. Steady background noise (fans, traffic) is
## learned; speech and screams, which always have quieter gaps around them, are not.
var floor_window_sec: float = 8.0
var floor_bucket_sec: float = 0.5
## Whether the floor adapts automatically (disabled while calibrating).
var adaptive_floor: bool = true
## Fraction of the game's own output RMS assumed to leak into the mic.
var bleed_coefficient: float = 0.5

## Outputs (read-only by convention).
var level: float = 0.0
var raw_db: float = SILENCE_DB
var compensated_db: float = SILENCE_DB
var peak_level: float = 0.0

var _bucket_mins: Array[float] = []
var _bucket_time: float = 0.0
var _bucket_min: float = INF


func reset() -> void:
	_bucket_mins.clear()
	_bucket_time = 0.0
	_bucket_min = INF
	level = 0.0
	raw_db = SILENCE_DB
	compensated_db = SILENCE_DB
	peak_level = 0.0


## Feed one measurement. `rms` and `game_output_rms` are linear amplitudes (0..1).
## Returns the smoothed level (0..1).
func process(rms: float, delta: float, game_output_rms: float = 0.0) -> float:
	delta = maxf(delta, 0.0)
	raw_db = amplitude_to_db(rms)
	var compensated := maxf(rms - bleed_coefficient * maxf(game_output_rms, 0.0), 0.0)
	compensated_db = amplitude_to_db(compensated)

	if adaptive_floor:
		_adapt_floor(compensated_db, delta)

	var target := target_level_for_db(compensated_db)
	var speed := attack_speed if target > level else release_speed
	level += (target - level) * (1.0 - exp(-speed * delta))
	level = clampf(level, 0.0, 1.0)
	peak_level = maxf(peak_level, level)
	return level


## Instant (unsmoothed) normalised level for a dB value with the current settings.
func target_level_for_db(db: float) -> float:
	var above := db - noise_floor_db - floor_margin_db
	if above <= 0.0:
		return 0.0
	return clampf(above / dynamic_range_db * sensitivity, 0.0, 1.0)


func is_over_threshold() -> bool:
	return level >= threshold


## How far above the threshold the level is, rescaled to 0..1.
func excess() -> float:
	if level < threshold:
		return 0.0
	return clampf((level - threshold) / maxf(1.0 - threshold, 0.001), 0.0, 1.0)


func _adapt_floor(db: float, delta: float) -> void:
	var buckets := maxi(1, int(round(floor_window_sec / floor_bucket_sec)))
	if _bucket_mins.is_empty():
		# Seed the window with the current floor so a burst right after start
		# (or reset) cannot be mistaken for background.
		for i in buckets:
			_bucket_mins.append(noise_floor_db)
	_bucket_min = minf(_bucket_min, db)
	_bucket_time += delta
	if _bucket_time >= floor_bucket_sec:
		_bucket_mins.append(_bucket_min)
		while _bucket_mins.size() > buckets:
			_bucket_mins.pop_front()
		_bucket_time = 0.0
		_bucket_min = INF
	if db < noise_floor_db:
		noise_floor_db -= minf(floor_fall_db_per_sec * delta, noise_floor_db - db)
	else:
		var window_min: float = _bucket_mins.min()
		if window_min > noise_floor_db:
			noise_floor_db += minf(floor_rise_db_per_sec * delta, window_min - noise_floor_db)
	noise_floor_db = clampf(noise_floor_db, min_floor_db, max_floor_db)


func apply_settings(settings: Dictionary) -> void:
	sensitivity = float(settings.get("sensitivity", sensitivity))
	threshold = float(settings.get("threshold", threshold))
	noise_floor_db = float(settings.get("noise_floor_db", noise_floor_db))
	bleed_coefficient = float(settings.get("bleed_coefficient", bleed_coefficient))


static func amplitude_to_db(amplitude: float) -> float:
	if amplitude <= 0.00001:
		return SILENCE_DB
	return maxf(20.0 * log(amplitude) / log(10.0), SILENCE_DB)


static func rms_of_frames(frames: PackedVector2Array) -> float:
	if frames.is_empty():
		return 0.0
	var sum := 0.0
	for f in frames:
		var m := maxf(absf(f.x), absf(f.y))
		sum += m * m
	return sqrt(sum / frames.size())
