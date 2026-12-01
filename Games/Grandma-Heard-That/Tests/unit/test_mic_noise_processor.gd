extends "../framework/test_case.gd"

var p: MicNoiseProcessor


func before_each() -> void:
	p = MicNoiseProcessor.new()
	p.noise_floor_db = -60.0
	p.adaptive_floor = false


func _run(rms: float, seconds: float, game := 0.0) -> void:
	for i in int(seconds * 60):
		p.process(rms, 1.0 / 60.0, game)


func test_silence_stays_below_threshold() -> void:
	_run(0.0005, 2.0)  # ~ -66 dB
	assert_almost(p.level, 0.0)
	assert_false(p.is_over_threshold())


func test_scream_crosses_threshold_quickly() -> void:
	_run(0.5, 0.25)  # ~ -6 dB
	assert_true(p.is_over_threshold(), "loud input should cross within 250 ms")
	assert_gt(p.excess(), 0.5)


func test_level_decays_after_noise_stops() -> void:
	_run(0.5, 0.5)
	var loud := p.level
	_run(0.0, 0.3)
	assert_lt(p.level, loud)
	assert_gt(p.level, 0.0, "decay is gradual, not instant")
	_run(0.0, 3.0)
	assert_lt(p.level, p.threshold)


func test_threshold_is_configurable() -> void:
	_run(0.02, 1.0)  # ~ -34 dB -> mid level
	var mid := p.level
	p.threshold = mid + 0.1
	assert_false(p.is_over_threshold())
	p.threshold = mid - 0.1
	assert_true(p.is_over_threshold())


func test_sensitivity_scales_level() -> void:
	var low := MicNoiseProcessor.new()
	low.adaptive_floor = false
	low.noise_floor_db = -60.0
	low.sensitivity = 0.5
	for i in 120:
		p.process(0.01, 1.0 / 60.0)
		low.process(0.01, 1.0 / 60.0)
	assert_gt(p.level, low.level)


func test_target_level_mapping() -> void:
	assert_almost(p.target_level_for_db(-60.0), 0.0)
	assert_almost(p.target_level_for_db(-60.0 + p.floor_margin_db + p.dynamic_range_db), 1.0)
	assert_almost(p.target_level_for_db(-60.0 + p.floor_margin_db + p.dynamic_range_db * 0.5), 0.5)


func test_background_noise_compensation_raises_floor_slowly() -> void:
	p.adaptive_floor = true
	_run(0.01, 30.0)  # constant -40 dB background (fan, traffic)
	assert_gt(p.noise_floor_db, -45.0, "floor learns the steady background")
	assert_false(p.is_over_threshold(), "steady background must not count as loud")


func test_floor_does_not_learn_screams() -> void:
	p.adaptive_floor = true
	_run(0.5, 3.0)
	assert_lt(p.noise_floor_db, -55.0)


func test_floor_falls_fast_when_room_gets_quiet() -> void:
	p.adaptive_floor = true
	p.noise_floor_db = -30.0
	_run(0.0001, 3.0)  # -80 dB
	assert_lt(p.noise_floor_db, -70.0)


func test_game_audio_bleed_is_compensated() -> void:
	p.bleed_coefficient = 0.5
	_run(0.1, 1.0, 0.2)  # all of the mic signal is explained by game output
	assert_almost(p.level, 0.0, 0.01)
	p.reset()
	_run(0.3, 1.0, 0.2)  # player screams over game audio
	assert_true(p.is_over_threshold())


func test_amplitude_to_db() -> void:
	assert_almost(MicNoiseProcessor.amplitude_to_db(1.0), 0.0)
	assert_almost(MicNoiseProcessor.amplitude_to_db(0.1), -20.0)
	assert_almost(MicNoiseProcessor.amplitude_to_db(0.0), MicNoiseProcessor.SILENCE_DB)


func test_rms_of_frames() -> void:
	var frames := PackedVector2Array([Vector2(0.5, -0.5), Vector2(-0.5, 0.5)])
	assert_almost(MicNoiseProcessor.rms_of_frames(frames), 0.5)
	assert_almost(MicNoiseProcessor.rms_of_frames(PackedVector2Array()), 0.0)


func test_calibrator_produces_sensible_settings() -> void:
	var c := MicCalibrator.new()
	c.start()
	var dt := 1.0 / 30.0
	while c.phase == MicCalibrator.Phase.SILENCE:
		c.feed(0.001, 0.0, dt)  # -60 dB room
	assert_eq(c.phase, MicCalibrator.Phase.GAME_AUDIO)
	while c.phase == MicCalibrator.Phase.GAME_AUDIO:
		c.feed(0.001 + 0.05 * 0.3, 0.3, dt)  # 0.05 of game output leaks
	while c.phase == MicCalibrator.Phase.VOICE:
		c.feed(0.05, 0.0, dt)  # ~ -26 dB voice
	assert_eq(c.phase, MicCalibrator.Phase.DONE)
	var r := c.result()
	assert_eq(r.quality, "good")
	assert_almost(r.noise_floor_db, -58.0, 1.0)
	assert_almost(r.bleed_coefficient, 0.05, 0.01)
	# Applying the result should put a normal voice near the target level.
	var proc := MicNoiseProcessor.new()
	proc.apply_settings(r)
	assert_almost(proc.target_level_for_db(r.voice_db), c.target_voice_level, 0.05)
	assert_lt(r.threshold, c.target_voice_level, "normal voice is above threshold")


func test_calibrator_flags_dead_microphone() -> void:
	var c := MicCalibrator.new()
	c.measure_game_audio = false
	c.start()
	while c.is_running():
		c.feed(0.0, 0.0, 0.1)
	assert_eq(c.result().quality, "no_signal")
