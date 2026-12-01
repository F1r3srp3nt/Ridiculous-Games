extends "../framework/test_case.gd"

var d: DifficultyModel


func before_each() -> void:
	d = Tuning.load_default().make_difficulty()


func test_round_one_uses_start_values() -> void:
	for k in d.curves.keys():
		assert_almost(d.value(k, 1), float(d.curves[k].start), 0.0001, k)


func test_round_hundred_uses_end_values() -> void:
	for k in d.curves.keys():
		assert_almost(d.value(k, 100), float(d.curves[k].end), 0.0001, k)


func test_difficulty_is_monotonic_through_planned_rounds() -> void:
	for k in d.curves.keys():
		var rising := float(d.curves[k].end) >= float(d.curves[k].start)
		var prev := d.value(k, 1)
		for r in range(2, 101):
			var v := d.value(k, r)
			if rising:
				assert_ge(v, prev, "%s round %d" % [k, r])
			else:
				assert_ge(prev, v, "%s round %d" % [k, r])
			prev = v


func test_endless_keeps_scaling_but_respects_caps() -> void:
	assert_gt(d.value("hearing_multiplier", 130), d.value("hearing_multiplier", 100))
	for k in d.curves.keys():
		var v := d.value(k, 5000)
		var cap := float(d.curves[k].cap)
		if float(d.curves[k].end) >= float(d.curves[k].start):
			assert_true(v <= cap + 0.0001, "%s capped" % k)
		else:
			assert_true(v >= cap - 0.0001, "%s floored" % k)


func test_profile_flags_endless() -> void:
	assert_false(d.profile(100).endless)
	assert_true(d.profile(101).endless)


func test_chase_speed_with_max_mic_boost_exceeds_sprint_late_game() -> void:
	# Design intent: screaming late in the game makes Grandma faster than you.
	var t := Tuning.load_default()
	var sprint := t.num("player", "sprint_speed", 4.4)
	var boost := t.make_awareness_config().mic_chase_boost
	assert_lt(d.value("chase_speed", 1), sprint, "early game: escapable")
	assert_gt(d.value("chase_speed", 100) * (1.0 + boost), sprint, "late game + screaming: not escapable")


func test_hearing_falloff_and_occlusion() -> void:
	var h := Hearing.new()
	var near := h.perceived(10.0, Vector3.ZERO, Vector3(1, 0, 0), false)
	var far := h.perceived(10.0, Vector3.ZERO, Vector3(10, 0, 0), false)
	var blocked := h.perceived(10.0, Vector3.ZERO, Vector3(10, 0, 0), true)
	var voice_blocked := h.perceived(10.0, Vector3.ZERO, Vector3(10, 0, 0), true, true)
	assert_gt(near, far)
	assert_gt(far, blocked)
	assert_gt(voice_blocked, blocked, "voice carries through walls better")
	assert_almost(h.perceived(10.0, Vector3.ZERO, Vector3(h.reference_distance, 0, 0), false), 5.0)


func test_hearing_other_floor_is_muffled() -> void:
	var h := Hearing.new()
	var same := h.perceived(10.0, Vector3(0, 0, 0), Vector3(3, 0, 0), true)
	var below := h.perceived(10.0, Vector3(0, -3.2, 0), Vector3(3, 0, 0), true)
	assert_gt(same, below)
