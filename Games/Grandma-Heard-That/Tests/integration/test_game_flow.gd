## Integration tests: the real Game scene with physics, run headless at a fixed
## 60 FPS. These exercise navigation, Grandma's AI, objectives, hiding, catching,
## restart, the microphone path and saving — without a human at the controls.
extends "../framework/test_case.gd"

const S := AwarenessModel.State
const SAVE := "user://test_tmp/integration_save.json"

var game: Game


func before_each() -> void:
	# Isolated save so tests never touch a real player's progress.
	App.store = JsonSaveStore.new(SAVE)
	App.store.delete()
	App.save = SaveData.new()
	App.session = GameSession.new(App.save)
	App.set_simulated_mic(0.0)
	App.mic.set_enabled(false)
	App.requested_round = 1
	game = Game.new()
	game.auto_begin = true
	tree.root.add_child(game)
	await physics_frames(2)


func after_each() -> void:
	tree.paused = false
	App.set_simulated_mic(0.0)
	game.queue_free()
	await tree.process_frame
	App.store.delete()


func _teleport_player(pos: Vector3) -> void:
	game.player.global_position = pos
	game.player.velocity = Vector3.ZERO


func _wait_until(cond: Callable, max_seconds: float) -> bool:
	for i in int(max_seconds * 60):
		if cond.call():
			return true
		await tree.physics_frame
	return cond.call()


func test_house_contains_all_required_spaces_and_props() -> void:
	var info := game.info
	for id in ["cookie_jar", "fridge", "microwave", "phone", "robot", "door_bedroom", "door_bathroom", "door_basement",
			"curtains", "pantry", "coat_closet", "wardrobe", "shower", "trunk"]:
		assert_true(info.interactables.has(id), "missing " + id)
	assert_eq(info.hiding_spots.size(), 6)
	var zone_ids: Array = info.zones.map(func(z): return z.id)
	for z in ["blanket_fort", "bedroom", "creaky_far_side"]:
		assert_true(zone_ids.has(z), "zone " + z)
	assert_true(game.is_creaky(Vector3(9.0, 0, 7.2)), "hallway boards creak")
	assert_false(game.is_creaky(Vector3(3.0, 0, 3.0)), "living room is quiet")


func test_every_room_is_reachable_for_grandma() -> void:
	var g: WaypointGraph = game.info.graph
	var reach := g.reachable_from("B_stand")
	assert_eq(reach.size(), g.point_count(), "all waypoints connected")
	for room in ["L_", "K_", "H_", "B_", "R_", "S_", "D_"]:
		assert_true(reach.any(func(n): return n.begins_with(room)), room)
	var path := g.find_path(game.grandma.bed_stand, Vector3(8.5, -3.2, 19.3))
	assert_true(path.size() > 3, "path from bed to basement trunk")


func test_player_can_walk_down_the_stairs_to_the_basement() -> void:
	_teleport_player(Vector3(12.6, 0.1, 8.9))
	game.grandma.frozen = true
	# Walk "forward" = -Z; face +Z (south) to go down the stairs.
	game.player.rotation.y = PI
	Input.action_press("move_forward")
	var ok := await _wait_until(func(): return game.player.global_position.y < -2.9 and game.player.global_position.z > 15.5, 8.0)
	Input.action_release("move_forward")
	assert_true(ok, "reached basement, at %s" % str(game.player.global_position))


func test_grandma_wakes_walks_to_a_noise_and_searches() -> void:
	var target := Vector3(9.0, 0, 1.5)  # by the cookie jar
	game.emit_noise(target, 2000.0, "test bang")
	assert_eq(game.grandma.model.state, S.INVESTIGATING)
	_teleport_player(Vector3(8.5, -3.15, 18.0))  # out of sight in the basement
	game.player.control_enabled = false
	var arrived := await _wait_until(func(): return game.grandma.model.state == S.SEARCHING, 40.0)
	assert_true(arrived, "Grandma reached the kitchen (state %s, pos %s)" % [AwarenessModel.state_name(game.grandma.model.state), str(game.grandma.global_position)])
	assert_lt(Vector2(game.grandma.global_position.x - target.x, game.grandma.global_position.z - target.z).length(), 2.5)
	assert_true(game.info.doors.door_bedroom.is_open(), "she barged through her bedroom door")


func test_grandma_returns_to_bed_and_sleeps_after_searching() -> void:
	game.grandma.model.config.search_duration = 2.0
	game.emit_noise(Vector3(5.1, 0, 7.25), 400.0, "test bang")  # hallway just outside her door
	_teleport_player(Vector3(13.0, 0.05, 4.5))  # out of sight in the kitchen
	game.player.control_enabled = false
	var slept := await _wait_until(func(): return game.grandma.model.state == S.SLEEPING and game.grandma.in_bed, 60.0)
	assert_true(slept, "back to sleep (state %s)" % AwarenessModel.state_name(game.grandma.model.state))


func test_chase_ends_in_comedic_caught_screen_and_instant_restart() -> void:
	_teleport_player(Vector3(5.1, 0.05, 7.25))
	game.player.control_enabled = false
	game.grandma.model.force_chase(game.player.global_position, "test")
	var caught := await _wait_until(func(): return game.session.phase == GameSession.Phase.CAUGHT, 20.0)
	assert_true(caught, "Grandma caught the player")
	assert_eq(App.save.total_caught, 1)
	assert_true(FileAccess.file_exists(SAVE), "save written after being caught")
	await physics_frames(130)
	assert_true(game.overlay._current != null, "game over screen shown")
	game.restart_round()
	assert_eq(game.session.attempts, 2)
	assert_eq(game.session.round_number, 1)
	assert_eq(game.grandma.model.state, S.SLEEPING)
	assert_true(game.grandma.in_bed)
	assert_true(game.player.control_enabled)
	assert_lt(game.player.global_position.distance_to(game.info.spawn.origin), 0.5, "player back in the fort")
	assert_true(game.info.interactables.cookie_jar.has_cookie, "props reset")


func test_round_one_cookie_heist_completes_and_saves_progress() -> void:
	var jar: CookieJar = game.info.interactables.cookie_jar
	_teleport_player(Vector3(9.0, 0.05, 1.5))
	await physics_frames(2)
	jar.interact(game.player)
	assert_true(game.player.has_item("cookie"))
	assert_eq(game.tracker.current_index, 1)
	_teleport_player(Vector3(1.3, 0.05, 1.3))
	await physics_frames(3)
	assert_eq(game.session.phase, GameSession.Phase.CLEARED)
	assert_eq(App.save.best_round_cleared, 1)
	assert_eq(App.save.highest_unlocked_round, 2)
	var restored := SaveData.from_dict(JsonSaveStore.new(SAVE).load())
	assert_eq(restored.highest_unlocked_round, 2, "progress persisted to disk")
	game.start_round(2)
	assert_eq(game.round_def.id, "fridge_raid")


func test_round_two_fridge_items_only_reachable_when_open() -> void:
	game.start_round(2)
	var fridge: Fridge = game.info.interactables.fridge
	var milk: Pickup = fridge.items[0]
	assert_true(milk.visible)
	assert_false(milk.can_interact(game.player), "closed fridge")
	_teleport_player(Vector3(13.3, 0.05, 1.8))
	await physics_frames(2)
	fridge.interact(game.player)
	assert_true(milk.can_interact(game.player))
	milk.interact(game.player)
	fridge.interact(game.player)
	assert_eq(game.tracker.current_index, 3)
	_teleport_player(Vector3(1.3, 0.05, 1.3))
	await physics_frames(3)
	assert_eq(game.session.phase, GameSession.Phase.CLEARED)


func test_round_three_creaky_floor_and_robot() -> void:
	game.start_round(3)
	var robot: Pickup = game.info.interactables.robot
	assert_true(robot.visible, "robot present in round 3")
	_teleport_player(Vector3(13.0, 0.05, 7.25))
	await physics_frames(3)
	assert_eq(game.tracker.current_index, 1, "crossed the creaky floor")
	robot.interact(game.player)
	_teleport_player(Vector3(1.3, 0.05, 1.3))
	await physics_frames(3)
	assert_eq(game.session.phase, GameSession.Phase.CLEARED)


func test_walking_on_creaky_floor_raises_awareness_more_than_sneaking() -> void:
	game.start_round(3)
	game.grandma.model.config.suspicious_threshold = 1000.0  # keep her in bed
	game.grandma.model.config.investigate_threshold = 1000.0
	_teleport_player(Vector3(7.4, 0.05, 7.25))
	game.player.rotation.y = -PI / 2  # face +X along the hallway
	Input.action_press("move_forward")
	await physics_frames(90)
	Input.action_release("move_forward")
	var walked := game.grandma.model.awareness
	game.grandma.model.awareness = 0.0
	_teleport_player(Vector3(7.4, 0.05, 7.25))
	game.player.sneak_toggled = true
	Input.action_press("move_forward")
	await physics_frames(90)
	Input.action_release("move_forward")
	var sneaked := game.grandma.model.awareness
	assert_gt(walked, 0.0, "creaks heard")
	assert_gt(walked, sneaked * 2.0, "sneaking is much quieter (walk %.2f vs sneak %.2f)" % [walked, sneaked])


func test_round_four_phone_rings_if_you_dawdle() -> void:
	game.start_round(4)
	var phone: PhoneProp = game.info.interactables.phone
	assert_true(phone.visible)
	_teleport_player(Vector3(5.0, 0.05, 11.0))
	await physics_frames(3)
	assert_eq(game.tracker.current_index, 1, "entered bedroom")
	assert_gt(phone.countdown, 0.0, "phone armed when you get close")
	var rang := await _wait_until(func(): return phone.ringing_time > 0.0, phone.ring_delay + 1.0)
	assert_true(rang, "phone rings")
	assert_true(game.grandma.model.awareness > 0.0, "ringing is heard")


func test_round_four_phone_pickup_completes() -> void:
	game.start_round(4)
	var phone: PhoneProp = game.info.interactables.phone
	_teleport_player(Vector3(4.7, 0.05, 13.3))
	await physics_frames(3)
	phone.interact(game.player)
	assert_eq(phone.countdown, -1.0, "picking it up silences it")
	_teleport_player(Vector3(1.3, 0.05, 1.3))
	await physics_frames(3)
	assert_eq(game.session.phase, GameSession.Phase.CLEARED)


func test_round_five_microwave_hot_window_and_beep_rewind() -> void:
	game.start_round(5)
	game.grandma.frozen = true
	var mw: Microwave = game.info.interactables.microwave
	var fridge: Fridge = game.info.interactables.fridge
	_teleport_player(Vector3(13.3, 0.05, 1.8))
	fridge.interact(game.player)
	fridge.items[0].interact(game.player)
	assert_true(game.player.has_item("burrito"))
	mw.interact(game.player)
	assert_eq(game.tracker.current_index, 2)
	# Let it beep: the burrito explodes and progress rewinds.
	await _wait_until(func(): return mw.mode == Microwave.Mode.EMPTY, mw.cook_time + 1.0)
	assert_eq(game.tracker.current_index, 0, "rewound after the beep")
	# Second burrito: stop too early (cold), then inside the hot window.
	fridge.items[1].interact(game.player)
	mw.interact(game.player)
	await physics_frames(30)
	mw.interact(game.player)
	assert_eq(mw.mode, Microwave.Mode.LOADED, "still frozen")
	assert_eq(game.tracker.current_index, 2)
	mw.interact(game.player)
	await _wait_until(func(): return mw.remaining <= mw.hot_window - 0.5, mw.cook_time)
	mw.interact(game.player)
	assert_eq(game.tracker.current_index, 3)
	assert_true(game.player.has_item("hot_burrito"))
	_teleport_player(Vector3(1.3, 0.05, 1.3))
	await physics_frames(3)
	assert_eq(game.session.phase, GameSession.Phase.CLEARED)


func test_hidden_player_is_invisible_unless_compromised() -> void:
	var wardrobe: HidingSpot = game.info.interactables.wardrobe
	_teleport_player(wardrobe.exit_point)
	game.player.enter_hiding(wardrobe)
	await physics_frames(20)
	assert_true(game.player.hidden)
	assert_false(wardrobe.compromised, "nobody saw")
	game.grandma.model.hear(400.0, wardrobe.exit_point, "test")
	var result: Array = game.grandma._look_for_player()
	assert_false(result[0], "can't see a hidden player")
	# Now the player giggles into the microphone while she is close.
	game.grandma._ensure_up(0.0)
	game.grandma.global_position = Vector3(2.0, 0.05, 10.5)
	App.set_simulated_mic(1.0)
	await physics_frames(10)
	assert_true(wardrobe.compromised, "the giggle gave you away")
	var caught := false
	for i in 900:
		if game.session.phase == GameSession.Phase.CAUGHT:
			caught = true
			break
		await tree.physics_frame
	App.set_simulated_mic(0.0)
	assert_true(caught, "she opened the wardrobe")


func test_microphone_noise_wakes_grandma_and_speeds_up_chase() -> void:
	_teleport_player(Vector3(5.1, 0.05, 7.25))
	game.player.control_enabled = false
	App.set_simulated_mic(1.0)
	var woke := await _wait_until(func(): return game.grandma.model.state != S.SLEEPING, 5.0)
	assert_true(woke, "screaming wakes Grandma")
	assert_true(str(game.grandma.wake_source).contains("microphone"), "blame: %s" % game.grandma.wake_source)
	game.grandma.model.force_chase(game.player.global_position, "test")
	await physics_frames(2)
	assert_gt(game.grandma.model.chase_speed_multiplier(), 1.2, "mic boosts chase speed")
	App.set_simulated_mic(0.0)


func test_game_is_fully_playable_with_microphone_unavailable() -> void:
	# Default headless driver has no microphone: enabling it must fall back.
	App.mic.set_enabled(true)
	await _wait_until(func(): return App.mic.status == MicrophoneMonitor.Status.UNAVAILABLE, App.mic.start_timeout + 1.0)
	assert_true(App.mic.is_fallback())
	assert_almost(game.mic_excess(), 0.0)
	var jar: CookieJar = game.info.interactables.cookie_jar
	_teleport_player(Vector3(9.0, 0.05, 1.5))
	await physics_frames(2)
	jar.interact(game.player)
	_teleport_player(Vector3(1.3, 0.05, 1.3))
	await physics_frames(3)
	assert_eq(game.session.phase, GameSession.Phase.CLEARED)
	App.mic.set_enabled(false)


func test_pause_freezes_world() -> void:
	game.toggle_pause()
	assert_true(tree.paused)
	var t := game.session.elapsed
	await tree.process_frame
	await tree.process_frame
	assert_almost(game.session.elapsed, t)
	game.set_paused(false)
	assert_false(tree.paused)


func test_remix_round_six_runs_with_higher_difficulty() -> void:
	game.start_round(6)
	assert_true(game.round_def.is_remix)
	assert_gt(game.grandma.model.hearing_multiplier, App.difficulty.value("hearing_multiplier", 1))
	assert_true(game.info.interactables.cookie_jar.has_cookie, "remix of round 1 sets up the cookie")
