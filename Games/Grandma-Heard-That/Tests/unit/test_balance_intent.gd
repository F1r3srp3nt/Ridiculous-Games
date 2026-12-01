## Design intent, expressed as tests against the real tuning data, so that a
## tuning change can't silently remove a round's stakes. Distances are measured
## from Grandma's head in bed (≈ 3.2, 0.7, 14.3) in the built house.
extends "../framework/test_case.gd"

const KITCHEN := 13.5     # cookie jar / microwave / fridge
const HALL_CREAK := 8.5   # middle of the creaky boards
const BEDROOM := 1.5      # nightstand phone

var t: Tuning
var hearing: Hearing


func before_each() -> void:
	t = Tuning.load_default()
	hearing = t.make_hearing()


func _sleeping_grandma(round_number: int = 1) -> AwarenessModel:
	var m := AwarenessModel.new(t.make_awareness_config())
	var p := t.make_difficulty().profile(round_number)
	m.hearing_multiplier = p.hearing_multiplier
	m.config.sleeping_decay = p.sleep_decay
	return m


func _hear(m: AwarenessModel, loudness: float, distance: float, occluded: bool, voice := false) -> void:
	m.hear(hearing.perceived(loudness, Vector3.ZERO, Vector3(distance, 0, 0), occluded, voice), Vector3.ZERO, "x")


func test_microwave_beep_from_kitchen_gets_her_out_of_bed() -> void:
	var m := _sleeping_grandma()
	_hear(m, t.noise("microwave_beep"), KITCHEN, true)
	assert_eq(m.state, AwarenessModel.State.INVESTIGATING)


func test_sneaky_cookie_theft_does_not_wake_her() -> void:
	var m := _sleeping_grandma()
	_hear(m, t.noise("cookie_jar") * 0.4, KITCHEN, true)
	assert_eq(m.state, AwarenessModel.State.SLEEPING)


func test_careless_cookie_theft_is_heard_but_not_fatal() -> void:
	var m := _sleeping_grandma()
	_hear(m, t.noise("cookie_jar"), KITCHEN, true)
	assert_gt(m.awareness, 5.0)
	assert_eq(m.state, AwarenessModel.State.SLEEPING)


func _cross_creaky_floor(mode: String) -> AwarenessModel:
	var m := _sleeping_grandma(3)
	var speed := t.num("player", mode + "_speed", 3.0)
	var stride := 0.55 if mode == "sneak" else 0.75
	var steps := int(4.6 / stride)
	var dt := stride / speed
	for i in steps:
		_hear(m, t.noise("creak_" + mode), HALL_CREAK, true)
		for f in int(dt * 60):
			m.tick(1.0 / 60.0)
	return m


func test_walking_across_creaky_floor_wakes_her() -> void:
	assert_ne(_cross_creaky_floor("walk").state, AwarenessModel.State.SLEEPING)


func test_sneaking_across_creaky_floor_is_possible() -> void:
	assert_eq(_cross_creaky_floor("sneak").state, AwarenessModel.State.SLEEPING)


func test_ringing_phone_next_to_her_wakes_her_fast() -> void:
	var m := _sleeping_grandma(4)
	for i in 120:  # 2 seconds
		_hear(m, t.noise("phone_ring_per_sec") / 60.0, BEDROOM, false)
		m.tick(1.0 / 60.0)
	assert_eq(m.state, AwarenessModel.State.INVESTIGATING)


func test_screaming_from_the_kitchen_wakes_her_within_seconds() -> void:
	var m := _sleeping_grandma()
	var seconds := 0.0
	while m.state == AwarenessModel.State.SLEEPING and seconds < 10.0:
		_hear(m, t.noise("mic_per_sec") / 60.0, KITCHEN, true, true)
		m.tick(1.0 / 60.0)
		seconds += 1.0 / 60.0
	assert_lt(seconds, 3.0, "a full scream is noticed quickly (took %.1fs)" % seconds)


func test_quiet_breathing_level_mic_noise_is_below_threshold() -> void:
	# The mic only produces noise above its threshold, so ambient room sound is free.
	var p := MicNoiseProcessor.new()
	p.adaptive_floor = false
	for i in 120:
		p.process(0.0015, 1.0 / 60.0)  # ~ -56 dB room tone
	assert_almost(p.excess(), 0.0)


func test_fridge_alarm_wakes_her_if_ignored() -> void:
	var m := _sleeping_grandma(2)
	for i in 600:
		_hear(m, t.noise("fridge_alarm_per_sec") / 60.0, KITCHEN, true)
		m.tick(1.0 / 60.0)
	assert_ne(m.state, AwarenessModel.State.SLEEPING)
