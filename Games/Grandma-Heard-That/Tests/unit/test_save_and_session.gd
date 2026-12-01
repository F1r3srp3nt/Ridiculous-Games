extends "../framework/test_case.gd"

const TEST_PATH := "user://test_tmp/save_test.json"

var store: JsonSaveStore


func before_each() -> void:
	store = JsonSaveStore.new(TEST_PATH)
	store.delete()


func after_each() -> void:
	store.delete()


func test_save_and_restore_roundtrip() -> void:
	var s := SaveData.new()
	s.record_clear(1, 42.5)
	s.record_clear(2, 61.0)
	s.total_caught = 7
	s.settings.music_volume = 0.25
	s.settings.streamer = {"streamer_mode": true}
	s.mic.enabled = true
	s.mic.noise_floor_db = -48.0
	assert_true(store.save(s.to_dict()))
	var r := SaveData.from_dict(store.load())
	assert_eq(r.highest_unlocked_round, 3)
	assert_eq(r.best_round_cleared, 2)
	assert_almost(r.best_time(1), 42.5)
	assert_eq(r.total_caught, 7)
	assert_almost(float(r.settings.music_volume), 0.25)
	assert_true(r.settings.streamer.streamer_mode)
	assert_true(r.mic.enabled)
	assert_almost(float(r.mic.noise_floor_db), -48.0)


func test_missing_file_gives_defaults() -> void:
	var r := SaveData.from_dict(store.load())
	assert_eq(r.highest_unlocked_round, 1)
	assert_eq(r.best_round_cleared, 0)
	assert_false(r.mic.consent_asked)


func test_corrupt_file_falls_back_to_backup() -> void:
	var s := SaveData.new()
	s.record_clear(1, 10.0)
	store.save(s.to_dict())
	s.record_clear(2, 10.0)
	store.save(s.to_dict())  # first save is now the .bak
	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string("{ this is not json")
	f.close()
	var r := SaveData.from_dict(store.load())
	assert_eq(r.best_round_cleared, 1, "restored from backup")


func test_migrates_version_zero_save() -> void:
	var r := SaveData.from_dict({"highest_unlocked_round": 4, "best_round_cleared": 3})
	assert_eq(r.highest_unlocked_round, 4)
	assert_eq(r.best_round_cleared, 3)


func test_unknown_settings_are_ignored() -> void:
	var r := SaveData.from_dict({"version": 1, "settings": {"evil": true, "sfx_volume": 0.1}})
	assert_false(r.settings.has("evil"))
	assert_almost(float(r.settings.sfx_volume), 0.1)


func test_best_time_only_improves() -> void:
	var s := SaveData.new()
	assert_true(s.record_clear(1, 50.0).new_best_time)
	assert_false(s.record_clear(1, 60.0).new_best_time)
	assert_true(s.record_clear(1, 40.0).new_best_time)
	assert_almost(s.best_time(1), 40.0)


func test_session_progression_and_personal_best() -> void:
	var sess := GameSession.new(SaveData.new())
	sess.start_round(1)
	assert_eq(sess.phase, GameSession.Phase.INTRO)
	sess.begin_play()
	sess.tick(12.0)
	var res := sess.mark_cleared()
	assert_true(res.new_personal_best)
	assert_almost(res.time, 12.0)
	assert_eq(sess.save.highest_unlocked_round, 2)
	sess.next_round()
	assert_eq(sess.round_number, 2)
	assert_eq(sess.attempts, 1)
	assert_almost(sess.elapsed, 0.0)


func test_restart_after_caught_resets_round_state() -> void:
	var sess := GameSession.new(SaveData.new())
	sess.start_round(3)
	sess.begin_play()
	sess.tick(30.0)
	sess.mark_caught("the creaky floor")
	assert_eq(sess.phase, GameSession.Phase.CAUGHT)
	assert_eq(sess.last_blame, "the creaky floor")
	assert_eq(sess.save.total_caught, 1)
	sess.restart()
	assert_eq(sess.round_number, 3, "same round")
	assert_eq(sess.attempts, 2)
	assert_almost(sess.elapsed, 0.0)
	assert_eq(sess.last_blame, "")
	assert_eq(sess.phase, GameSession.Phase.INTRO)
	assert_eq(sess.save.highest_unlocked_round, 1, "being caught never unlocks")


func test_cannot_be_caught_or_clear_twice() -> void:
	var sess := GameSession.new(SaveData.new())
	sess.start_round(1)
	sess.begin_play()
	sess.mark_caught("a")
	sess.mark_caught("b")
	assert_eq(sess.save.total_caught, 1)
	assert_true(sess.mark_cleared().is_empty())


func test_time_only_counts_while_playing() -> void:
	var sess := GameSession.new(SaveData.new())
	sess.start_round(1)
	sess.tick(5.0)  # intro card
	assert_almost(sess.elapsed, 0.0)
	sess.begin_play()
	sess.tick(5.0)
	assert_almost(sess.elapsed, 5.0)


func test_streamer_hud_options_roundtrip_and_framing() -> void:
	var o := StreamerHudOptions.new()
	o.apply_streamer_preset(true)
	o.shorts_safe_framing = true
	var r := StreamerHudOptions.from_dict(o.to_dict())
	assert_true(r.streamer_mode and r.big_round_counter and r.reaction_meter)
	var rect := r.hud_rect(Vector2(1920, 1080))
	assert_almost(rect.size.x, 1080.0 * 9.0 / 16.0)
	assert_almost(rect.position.x, (1920.0 - rect.size.x) / 2.0)
