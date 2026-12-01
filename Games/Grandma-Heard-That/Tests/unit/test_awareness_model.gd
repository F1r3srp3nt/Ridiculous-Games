extends "../framework/test_case.gd"

const S := AwarenessModel.State

var m: AwarenessModel
var transitions: Array = []


func before_each() -> void:
	m = AwarenessModel.new(AwarenessConfig.new())
	transitions.clear()
	m.state_changed.connect(func(a, b): transitions.append([a, b]))


func test_starts_sleeping() -> void:
	assert_eq(m.state, S.SLEEPING)
	assert_almost(m.awareness, 0.0)


func test_small_noise_makes_her_suspicious_not_awake() -> void:
	m.hear(m.config.suspicious_threshold / m.config.sleeping_hearing_factor + 1.0, Vector3(1, 0, 1), "creak")
	assert_eq(m.state, S.SUSPICIOUS)
	assert_eq(m.last_alert_source, "creak")


func test_sleeping_hearing_is_dampened() -> void:
	var gained := m.hear(10.0, Vector3.ZERO)
	assert_almost(gained, 10.0 * m.config.sleeping_hearing_factor)


func test_loud_noise_goes_straight_to_investigating() -> void:
	m.hear(200.0, Vector3(5, 0, 2), "microwave beep")
	assert_eq(m.state, S.INVESTIGATING)
	assert_true(m.has_point_of_interest)
	assert_eq(m.point_of_interest, Vector3(5, 0, 2))


func test_suspicious_dozes_off_when_quiet() -> void:
	m.hear(40.0, Vector3.ZERO)
	assert_eq(m.state, S.SUSPICIOUS)
	for i in 600:
		m.tick(1.0 / 60.0)
	assert_eq(m.state, S.SLEEPING, "after 10 quiet seconds")


func test_suspicious_escalates_with_more_noise() -> void:
	m.hear(40.0, Vector3.ZERO)
	m.hear(40.0, Vector3(2, 0, 0))
	assert_eq(m.state, S.INVESTIGATING)


func test_arrival_turns_investigation_into_search_then_return_then_sleep() -> void:
	m.hear(200.0, Vector3(3, 0, 3))
	m.notify_reached_point_of_interest()
	assert_eq(m.state, S.SEARCHING)
	for i in int(m.config.search_duration * 60) + 2:
		m.tick(1.0 / 60.0)
	assert_eq(m.state, S.RETURNING_TO_SLEEP)
	m.notify_reached_bed()
	assert_eq(m.state, S.SLEEPING)
	assert_true(m.awareness <= m.config.settle_awareness + 0.001)


func test_seeing_player_leads_to_chase() -> void:
	m.hear(200.0, Vector3.ZERO)
	for i in 120:
		m.observe_player(true, Vector3(1, 0, 1), 1.0 / 60.0)
		m.tick(1.0 / 60.0)
	assert_eq(m.state, S.CHASING)


func test_sleeping_grandma_cannot_see() -> void:
	for i in 300:
		m.observe_player(true, Vector3(1, 0, 1), 1.0 / 60.0)
	assert_eq(m.state, S.SLEEPING)


func test_losing_sight_turns_chase_into_search_at_last_seen_position() -> void:
	m.force_chase(Vector3(4, 0, 4), "test")
	m.observe_player(true, Vector3(6, 0, 6), 0.016)
	for i in int(m.config.lose_sight_time * 60) + 5:
		m.observe_player(false, Vector3.ZERO, 1.0 / 60.0)
		m.tick(1.0 / 60.0)
	assert_eq(m.state, S.SEARCHING)
	assert_eq(m.point_of_interest, Vector3(6, 0, 6))


func test_noise_during_search_restarts_investigation() -> void:
	m.hear(200.0, Vector3.ZERO)
	m.notify_reached_point_of_interest()
	m.hear(60.0, Vector3(9, 0, 9))
	assert_eq(m.state, S.INVESTIGATING)
	assert_eq(m.point_of_interest, Vector3(9, 0, 9))


func test_noise_while_returning_to_sleep_restarts_investigation() -> void:
	m.hear(200.0, Vector3.ZERO)
	m.notify_reached_point_of_interest()
	m.state_time = 0
	for i in int(m.config.search_duration * 60) + 2:
		m.tick(1.0 / 60.0)
	assert_eq(m.state, S.RETURNING_TO_SLEEP)
	m.hear(120.0, Vector3(1, 0, 0))
	assert_eq(m.state, S.INVESTIGATING)


func test_mic_rage_boosts_chase_speed_within_limit_and_decays() -> void:
	m.force_chase(Vector3.ZERO, "test")
	assert_almost(m.chase_speed_multiplier(), 1.0)
	m.register_mic(5.0, 0.016)  # clamps to 1
	assert_almost(m.chase_speed_multiplier(), 1.0 + m.config.mic_chase_boost)
	for i in 600:
		m.observe_player(true, Vector3.ZERO, 1.0 / 60.0)
		m.tick(1.0 / 60.0)
	assert_almost(m.chase_speed_multiplier(), 1.0, 0.001, "rage decays")


func test_mic_boost_only_applies_while_chasing() -> void:
	m.register_mic(1.0, 0.016)
	assert_almost(m.chase_speed_multiplier(), 1.0)


func test_awareness_is_capped() -> void:
	m.hear(10000.0, Vector3.ZERO)
	assert_almost(m.awareness, m.config.max_awareness)


func test_config_applies_from_dictionary() -> void:
	var c := AwarenessConfig.new().apply({"suspicious_threshold": 5.0, "not_a_field": 3})
	assert_almost(c.suspicious_threshold, 5.0)


func test_reset_returns_to_sleep() -> void:
	m.force_chase(Vector3.ZERO, "x")
	m.reset()
	assert_eq(m.state, S.SLEEPING)
	assert_almost(m.awareness, 0.0)
	assert_eq(transitions.back(), [S.CHASING, S.SLEEPING])
