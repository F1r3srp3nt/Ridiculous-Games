## One play session: builds the house once, then runs rounds in place
## (instant restart = reset props/actors, no scene reload).
##
## Also acts as the world context (`ctx`) for props and actors: noise, events,
## sound, toasts.
class_name Game
extends Node3D

signal exit_to_menu
signal noise_emitted(pos: Vector3, loudness: float, label: String, is_voice: bool)

var tuning: Tuning
var info: Dictionary
var player: Player
var grandma: Grandma
var hud: Hud
var touch: TouchControls
var overlay: GameOverlays
var tracker: ObjectiveTracker
var round_def: Dictionary = {}
var session: GameSession
var marker: Node3D
var _zones_inside: Dictionary = {}
var _flicker_t: float = 0.0
var _caught_timer: float = -1.0
var _caught_blame: Dictionary = {}
var _mic_spike_cooldown: float = 0.0
## Headless tests can disable the intro card.
var auto_begin: bool = false


func _ready() -> void:
	tuning = App.tuning
	session = App.session
	_build_environment()
	info = HouseBuilder.new().build(self)
	add_child(info.root)
	player = Player.new()
	player.name = "Player"
	player.setup(self, tuning)
	add_child(player)
	grandma = Grandma.new()
	grandma.name = "Grandma"
	add_child(grandma)
	grandma.setup(self, tuning, info, player, App.lines)
	grandma.caught_player.connect(_on_caught)
	grandma.state_changed.connect(_on_grandma_state)
	grandma.spoke.connect(func(text, category): hud.subtitle(text, category == "sleep_talk" or category == "toot" or category == "snort"))
	for it in info.interactables.values():
		if it is PhoneProp:
			it.player_ref = player
	_build_marker()
	hud = Hud.new()
	add_child(hud)
	touch = TouchControls.new()
	add_child(touch)
	player.touch = touch
	touch.pause_pressed.connect(toggle_pause)
	overlay = GameOverlays.new()
	add_child(overlay)
	overlay.begin_requested.connect(_begin_play)
	overlay.next_requested.connect(func(): start_round(session.round_number + 1))
	overlay.restart_requested.connect(restart_round)
	overlay.menu_requested.connect(_quit_to_menu)
	overlay.resume_requested.connect(func(): set_paused(false))
	player.interaction_changed.connect(func(p): hud.set_prompt(p, App.is_touch_ui()))
	player.inventory_changed.connect(func(_i): hud.set_inventory(player.item_labels()))
	player.hidden_changed.connect(func(h): hud.set_hidden(h))
	App.settings_changed.connect(_apply_settings)
	_apply_settings()
	if info.has("clock_pos"):
		Audio.start_loop(self, "clock_tick_loop", info.clock_pos, -8.0)
	start_round(App.requested_round)


func _exit_tree() -> void:
	Audio.stop_all_loops()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _apply_settings() -> void:
	player.look_sensitivity = float(App.setting("look_sensitivity"))
	player.invert_y = bool(App.setting("invert_y"))
	touch.set_enabled(App.is_touch_ui())
	hud.apply_streamer_options(App.streamer)
	marker.visible = bool(App.setting("show_objective_marker"))


# ------------------------------------------------------------------ rounds

func start_round(n: int) -> void:
	session.start_round(n)
	_setup_round()


func restart_round() -> void:
	if session.phase == GameSession.Phase.IDLE:
		start_round(session.round_number)
		return
	session.restart()
	_setup_round()


func _setup_round() -> void:
	set_paused(false)
	_caught_timer = -1.0
	round_def = App.catalog.get_round(session.round_number)
	var profile := App.difficulty.profile(session.round_number)
	for it in info.interactables.values():
		it.reset_for_round(round_def)
	player.respawn(info.spawn)
	grandma.configure(profile, round_def.get("gags", []))
	grandma.reset()
	grandma.frozen = true
	player.control_enabled = false
	tracker = ObjectiveTracker.new(round_def)
	tracker.step_completed.connect(_on_step_completed)
	tracker.round_completed.connect(_on_round_cleared)
	tracker.rewound.connect(func(_i, msg): toast(msg); _refresh_objective())
	_zones_inside.clear()
	for z in info.zones:
		_zones_inside[z.id] = z.box.has_point(player.global_position + Vector3.UP * 0.5)
	hud.reset_round(App.catalog.display_label(session.round_number), str(round_def.get("title", "")))
	_refresh_objective()
	Audio.play_music("house_theme_loop")
	if auto_begin:
		_begin_play()
	else:
		overlay.show_intro(session.round_number, round_def, App.catalog.display_label(session.round_number), session.attempts)
	App.moment("round_started", {"round": session.round_number})


func _begin_play() -> void:
	overlay.hide_all()
	session.begin_play()
	grandma.frozen = false
	player.control_enabled = true
	if not App.is_touch_ui() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _refresh_objective() -> void:
	hud.set_objective(tracker.current_text(), tracker.current_index, tracker.steps.size())
	var key := str(tracker.current_step().get("marker", ""))
	var pos = info.markers.get(key)
	if pos == null and info.interactables.has(key):
		pos = info.interactables[key].marker_position()
	marker.set_meta("target", pos if pos != null else Vector3(0, -100, 0))


func _on_step_completed(_index: int, step: Dictionary) -> void:
	Audio.play_ui("objective_complete")
	if not tracker.is_complete():
		toast("Done! " + str(step.get("text", "")))
	_refresh_objective()


func _on_round_cleared() -> void:
	var result := session.mark_cleared()
	if result.is_empty():
		return
	App.save_game()
	grandma.frozen = true
	player.control_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.play_ui("crunch")
	Audio.play_ui("round_complete")
	Audio.play_music("menu_theme_loop")
	App.moment("round_cleared", {"round": session.round_number, "time": result.time})
	overlay.show_cleared(session.round_number, result, App.save.best_time(session.round_number), App.personal_best_text())


func _on_caught(blame: Dictionary) -> void:
	if not session.is_playing():
		return
	session.mark_caught(str(blame.get("caught_by", "")))
	App.save_game()
	_caught_blame = blame
	player.play_caught(grandma.head_position())
	Audio.stop_music(0.2)
	Audio.play_ui("caught_sting")
	App.moment("caught", blame)
	_caught_timer = 1.7


func _quit_to_menu() -> void:
	set_paused(false)
	App.save_game()
	exit_to_menu.emit()


# ----------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	session.tick(delta)
	_flicker_lights(delta)
	_update_marker(delta)
	if _caught_timer > 0.0:
		_caught_timer -= delta
		if _caught_timer <= 0.0:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			overlay.show_caught(session.round_number, _caught_blame, session.attempts, App.personal_best_text())
	if not session.is_playing():
		return
	# Zones.
	var p := player.global_position + Vector3.UP * 0.5
	for z in info.zones:
		var inside: bool = z.box.has_point(p) and not player.hidden
		if inside and not _zones_inside.get(z.id, false):
			report_event("enter_zone", z.id)
		_zones_inside[z.id] = inside
	# Microphone -> in-game noise at the player's position.
	var excess := mic_excess()
	if excess > 0.0:
		var loud := excess * tuning.noise("mic_per_sec") * delta
		emit_noise(player.global_position + Vector3.UP * 1.5, loud, "your voice (microphone)", true)
		player.register_noise(excess * 30.0)
	_mic_spike_cooldown -= delta
	if App.mic.get_level() > 0.85 and _mic_spike_cooldown <= 0.0:
		_mic_spike_cooldown = 5.0
		App.moment("mic_spike", {"level": App.mic.get_level()})
	hud.update_meters(player.noise_level, App.mic, grandma.model, player.global_position.distance_to(grandma.global_position))
	hud.set_timer(session.elapsed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		toggle_pause()
	elif event.is_action_pressed("restart") and session.phase in [GameSession.Phase.CAUGHT, GameSession.Phase.PLAYING]:
		restart_round()
	elif event.is_action_pressed("debug_panel"):
		hud.toggle_debug()
	elif event.is_action_pressed("debug_scream"):
		App.set_simulated_mic(1.0)
	elif event.is_action_released("debug_scream"):
		App.set_simulated_mic(0.0)


func toggle_pause() -> void:
	if session.phase != GameSession.Phase.PLAYING:
		return
	set_paused(not get_tree().paused)


func set_paused(p: bool) -> void:
	get_tree().paused = p
	if p:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		overlay.show_pause()
	else:
		overlay.hide_pause()
		if session.is_playing() and not App.is_touch_ui() and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	# Auto-pause when the app is backgrounded (the mic is stopped by the monitor).
	if what == NOTIFICATION_APPLICATION_PAUSED and session != null and session.is_playing():
		set_paused(true)


# ------------------------------------------------------------- ctx interface

func emit_noise(pos: Vector3, loudness: float, label: String, is_voice: bool = false) -> void:
	if loudness <= 0.0 or not session.is_playing():
		return
	noise_emitted.emit(pos, loudness, label, is_voice)
	grandma.hear_noise(pos, loudness, label, is_voice)


func report_event(event: String, target: String = "") -> void:
	if tracker == null or not session.is_playing():
		return
	if event == "enter_zone" and target == "blanket_fort" and not player.inventory.is_empty():
		Audio.play_ui("crunch", -4.0)
	tracker.handle_event(event, target)


func toast(text: String) -> void:
	hud.toast(text)


func play_sfx_at(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	Audio.play_at(sound, pos, volume_db, pitch)


func start_loop(owner: Object, sound: String, pos: Vector3, volume_db: float = 0.0) -> void:
	Audio.start_loop(owner, sound, pos, volume_db)


func stop_loop(owner: Object) -> void:
	Audio.stop_loop(owner)


func is_creaky(pos: Vector3) -> bool:
	for box in info.creaky:
		if box.has_point(pos + Vector3.UP * 0.2):
			return true
	return false


func mic_excess() -> float:
	return App.mic.get_excess()


func moment(kind: String, data: Dictionary) -> void:
	App.moment(kind, data)


func _on_grandma_state(_old: int, new_state: int) -> void:
	match new_state:
		AwarenessModel.State.CHASING:
			Audio.play_music("chase_theme_loop", 0.3)
		AwarenessModel.State.SLEEPING, AwarenessModel.State.RETURNING_TO_SLEEP:
			Audio.play_music("house_theme_loop", 2.0)


# ---------------------------------------------------------------- visuals

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.3, 0.48)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.06, 0.12)
	env.fog_density = 0.02
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	we.environment = env
	add_child(we)


func _build_marker() -> void:
	marker = Node3D.new()
	marker.name = "ObjectiveMarker"
	var cone := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.12
	m.bottom_radius = 0.0
	m.height = 0.25
	m.radial_segments = 4
	cone.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.2, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	cone.material_override = mat
	marker.add_child(cone)
	add_child(marker)


func _update_marker(delta: float) -> void:
	var t = marker.get_meta("target", Vector3(0, -100, 0))
	marker.global_position = t + Vector3.UP * (0.1 + sin(Time.get_ticks_msec() * 0.004) * 0.08)
	marker.rotate_y(delta * 2.0)


func _flicker_lights(delta: float) -> void:
	_flicker_t += delta
	for l in info.lights:
		if l.has_meta("flicker"):
			var amt: float = l.get_meta("flicker")
			var base: float = l.get_meta("base_energy")
			var n := sin(_flicker_t * 13.0 + l.position.x) * sin(_flicker_t * 7.3 + l.position.z)
			l.light_energy = base * (1.0 - amt * 0.5 + amt * 0.5 * n) if randf() > 0.01 * amt else base * 0.1
