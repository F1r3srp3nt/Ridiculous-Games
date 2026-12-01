## Grandma's body and behaviour. Decisions live in AwarenessModel; this node
## senses (hearing with occlusion, line of sight), moves (waypoint pathfinding),
## opens doors, searches hiding spots, catches the player and talks.
class_name Grandma
extends CharacterBody3D

signal caught_player(blame: Dictionary)
signal state_changed(old_state: int, new_state: int)
signal spoke(text: String, category: String)

const S := AwarenessModel.State

var ctx: Node
var tuning: Tuning
var model: AwarenessModel
var hearing: Hearing
var graph: WaypointGraph
var player: Player
var rig: GrandmaRig
var lines: Dictionary = {}
var profile: Dictionary = {}
var gags: Array = []

var bed_stand: Vector3
var bed_lie: Transform3D
var bed_sit: Transform3D

var in_bed: bool = true
var frozen: bool = false
var wake_source: String = ""
var blame_totals: Dictionary = {}

var _get_up_timer: float = 0.0
var _path := PackedVector3Array()
var _path_i: int = 0
var _path_goal := Vector3(INF, INF, INF)
var _repath_timer: float = 0.0
var _search_wait: float = 0.0
var _stuck_timer: float = 0.0
var _last_pos := Vector3.ZERO
var _gag_timer: float = 8.0
var _speak_cooldown: float = 0.0
var _rage_line_cooldown: float = 0.0
var _gravity: float = 12.0
var _hide_target: HidingSpot


func _init() -> void:
	collision_layer = Layers.GRANDMA
	collision_mask = Layers.WORLD
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(50.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.6
	shape.shape = capsule
	shape.position.y = 0.8
	add_child(shape)
	rig = GrandmaRig.new()
	rig.top_level = true
	add_child(rig)
	add_to_group("grandma")


func setup(p_ctx: Node, p_tuning: Tuning, info: Dictionary, p_player: Player, p_lines: Dictionary) -> void:
	ctx = p_ctx
	tuning = p_tuning
	player = p_player
	lines = p_lines
	graph = info.graph
	hearing = tuning.make_hearing()
	model = AwarenessModel.new(tuning.make_awareness_config())
	model.state_changed.connect(_on_state_changed)
	model.point_of_interest_changed.connect(func(_p): _path_goal = Vector3(INF, INF, INF))
	bed_stand = info.bed_stand
	# Lying on her back, head on the pillow (south), face to the ceiling.
	bed_lie = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(3.2, 0.66, 12.85))
	bed_sit = Transform3D(Basis(), Vector3(3.2, 0.25, 13.9))
	graph.line_of_sight = func(a: Vector3, b: Vector3) -> bool: return not _ray_blocked(a, b, Layers.WORLD)


## Apply the difficulty profile for a round (see DifficultyModel).
func configure(p_profile: Dictionary, p_gags: Array) -> void:
	profile = p_profile
	gags = p_gags
	model.hearing_multiplier = float(profile.get("hearing_multiplier", 1.0))
	model.config.search_duration = float(profile.get("search_duration", 10.0))
	model.config.lose_sight_time = float(profile.get("lose_sight_time", 2.5))
	model.config.sleeping_decay = float(profile.get("sleep_decay", 4.0))


func reset() -> void:
	frozen = false
	model.reset()
	in_bed = true
	wake_source = ""
	blame_totals.clear()
	_path = PackedVector3Array()
	_path_goal = Vector3(INF, INF, INF)
	_hide_target = null
	_gag_timer = randf_range(6.0, 10.0)
	_speak_cooldown = 0.0
	global_position = bed_stand
	velocity = Vector3.ZERO
	collision_layer = 0
	rig.pose = GrandmaRig.Pose.LYING
	rig.motion = GrandmaRig.Motion.IDLE
	rig.global_transform = bed_lie
	rig.bubble.text = ""
	rig.set_indicator("", Color.WHITE)
	_set_eyes(false)
	ctx.start_loop(self, "grandma_snore_loop", bed_lie.origin + Vector3.UP * 0.3, -4.0)


# ----------------------------------------------------------------- senses

func head_position() -> Vector3:
	return rig.head.global_position


func hear_noise(pos: Vector3, loudness: float, label: String, is_voice: bool) -> void:
	if frozen:
		return
	# Sounds made by a hidden player come from the hiding spot's opening —
	# somewhere she can actually walk to.
	if player.hidden and player.hiding_spot != null and pos.distance_to(player.global_position) < 2.5:
		pos = player.hiding_spot.exit_point + Vector3.UP * 0.5
	var ear := head_position()
	var occluded := _ray_blocked(ear, pos + Vector3.UP * 0.3, Layers.OCCLUDERS)
	var perceived := hearing.perceived(loudness, pos, ear, occluded, is_voice)
	var gain := model.hear(perceived, Vector3(pos.x, _floor_y(pos.y), pos.z), label)
	if gain > 0.0:
		blame_totals[label] = float(blame_totals.get(label, 0.0)) + gain
	# A giggle from inside a hiding spot gives you away if she's close.
	if is_voice and player.hidden and model.is_awake() and player.hiding_spot != null:
		var spot := player.hiding_spot
		if spot.global_position.distance_to(global_position) < 5.0 and perceived > tuning.num("grandma", "mic_hidden_compromise", 0.35):
			if not spot.compromised:
				spot.compromise("you made noise in the %s" % spot.display_name)
				say("hidden_giggle", true)
				model.hear(model.config.investigate_threshold, spot.exit_point, "your voice in the %s" % spot.display_name)


## Snap a height to the floor it belongs to (ground 0 or basement -3.2).
func _floor_y(y: float) -> float:
	return 0.0 if y > -1.6 else HouseBuilder.BY


func _eye_position() -> Vector3:
	return head_position() + Vector3.UP * 0.03


func _facing() -> Vector3:
	return -rig.global_transform.basis.z


## Returns [visible: bool, strength: float].
func _look_for_player() -> Array:
	if not model.is_awake() or player.hidden or frozen:
		return [false, 0.0]
	var eye := _eye_position()
	var target := player.camera.global_position
	var offset := target - eye
	var d := offset.length()
	var vision := float(profile.get("vision_range", 9.0))
	if player.is_sneaking():
		vision *= tuning.num("grandma", "sneak_visibility", 0.6)
	if player.flashlight.visible:
		vision *= 1.0 + tuning.num("player", "flashlight_sight_bonus", 0.5)
	if d > vision:
		return [false, 0.0]
	var close := d < tuning.num("grandma", "close_sense_distance", 1.6)
	if not close and model.state != S.CHASING:
		var half_fov := deg_to_rad(tuning.num("grandma", "vision_fov_degrees", 115.0) * 0.5)
		if _facing().angle_to(offset) > half_fov:
			return [false, 0.0]
	if _ray_blocked(eye, target, Layers.OCCLUDERS):
		return [false, 0.0]
	var strength := clampf(1.6 - d / vision, 0.4, 1.6)
	if player.flashlight.visible:
		strength *= 1.5
	return [true, strength]


func _ray_blocked(a: Vector3, b: Vector3, mask: int) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# -------------------------------------------------------------- behaviour

func _physics_process(delta: float) -> void:
	if frozen or model == null or player == null:
		return
	var seen: Array = _look_for_player()
	if seen[0]:
		player.mark_seen()
	model.observe_player(seen[0], player.global_position, delta, seen[1])
	var excess: float = ctx.mic_excess()
	model.register_mic(excess, delta)
	model.tick(delta)
	_speak_cooldown -= delta
	_rage_line_cooldown -= delta
	if model.state == S.CHASING and excess > 0.3 and _rage_line_cooldown <= 0.0:
		_rage_line_cooldown = 6.0
		say("mic_rage", true)
		ctx.moment("mic_rage", {"level": excess})
	_behave(delta)
	_check_catch()
	_update_rig(delta)
	_sleep_gags(delta)


func _behave(delta: float) -> void:
	var walk := float(profile.get("walk_speed", 1.6))
	match model.state:
		S.SLEEPING, S.SUSPICIOUS:
			velocity = Vector3.ZERO
		S.INVESTIGATING:
			if _ensure_up(delta):
				return
			if _go(model.point_of_interest, walk, delta, 0.9):
				_inspect_nearby_hiding_spot()
				model.notify_reached_point_of_interest()
		S.SEARCHING:
			if _ensure_up(delta):
				return
			_search(walk * 0.85, delta)
		S.CHASING:
			if _ensure_up(delta, 0.4):
				return
			_chase(delta)
		S.RETURNING_TO_SLEEP:
			if _ensure_up(delta):
				return
			if _go(bed_stand, walk * 0.9, delta, 0.5):
				_lie_down()


func _ensure_up(delta: float, duration: float = 1.0) -> bool:
	if in_bed:
		in_bed = false
		_get_up_timer = duration
		global_position = bed_stand
		rotation.y = PI * 0.5
		collision_layer = Layers.GRANDMA
		rig.pose = GrandmaRig.Pose.STANDING
		ctx.stop_loop(self)
		_path_goal = Vector3(INF, INF, INF)
	if _get_up_timer > 0.0:
		_get_up_timer -= delta
		return true
	return false


func _lie_down() -> void:
	in_bed = true
	collision_layer = 0
	velocity = Vector3.ZERO
	rig.pose = GrandmaRig.Pose.LYING
	model.notify_reached_bed()
	ctx.start_loop(self, "grandma_snore_loop", bed_lie.origin + Vector3.UP * 0.3, -4.0)


func _search(speed: float, delta: float) -> void:
	# A compromised hiding spot is the first place she checks.
	if player.hidden and player.hiding_spot and player.hiding_spot.compromised:
		_hide_target = player.hiding_spot
	if _hide_target != null:
		if _go(_hide_target.exit_point, speed * 1.2, delta, 0.8):
			_inspect_nearby_hiding_spot()
			_hide_target = null
		return
	if _search_wait > 0.0:
		_search_wait -= delta
		velocity = Vector3.ZERO
		rig.motion = GrandmaRig.Motion.SEARCH
		return
	if _path_i >= _path.size():
		var candidates := graph.names_within(model.point_of_interest, 7.0)
		var goal := model.point_of_interest
		if not candidates.is_empty():
			goal = graph.position_of(candidates[randi() % candidates.size()])
		_set_path(goal)
	if _follow(speed, delta, 0.5):
		_search_wait = randf_range(1.2, 2.4)
		if _speak_cooldown <= 0.0 and randf() < 0.4:
			say("searching")


func _chase(delta: float) -> void:
	var speed := float(profile.get("chase_speed", 2.8)) * model.chase_speed_multiplier()
	if player.hidden and player.hiding_spot and player.hiding_spot.compromised:
		if _go(player.hiding_spot.exit_point, speed, delta, 0.6):
			_inspect_nearby_hiding_spot()
		return
	if model.player_visible and absf(player.global_position.y - global_position.y) < 1.2:
		# Straight at you.
		var to := player.global_position - global_position
		to.y = 0
		_move(to.normalized() * speed, delta)
		_path = PackedVector3Array()
		_path_goal = Vector3(INF, INF, INF)
		return
	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = 0.6
		_set_path(model.last_seen_position)
	_follow(speed, delta, 0.6)


## Path to `goal` (repaths only when the goal moves). Returns true on arrival.
func _go(goal: Vector3, speed: float, delta: float, radius: float) -> bool:
	if goal.distance_to(_path_goal) > 0.8:
		_set_path(goal)
	return _follow(speed, delta, radius)


func _set_path(goal: Vector3) -> void:
	_path_goal = goal
	_path = graph.find_path(global_position, goal)
	_path_i = 0
	_stuck_timer = 0.0


func _follow(speed: float, delta: float, final_radius: float) -> bool:
	while _path_i < _path.size():
		var p := _path[_path_i]
		var r := final_radius if _path_i == _path.size() - 1 else 0.45
		if Vector2(p.x - global_position.x, p.z - global_position.z).length() < r:
			_path_i += 1
		else:
			break
	if _path_i >= _path.size():
		velocity.x = 0
		velocity.z = 0
		return true
	var target := _path[_path_i]
	var dir := Vector3(target.x - global_position.x, 0, target.z - global_position.z).normalized()
	_move(dir * speed, delta)
	# Stuck on furniture? Skip to the next waypoint.
	if global_position.distance_to(_last_pos) < speed * delta * 0.2:
		_stuck_timer += delta
		if _stuck_timer > 0.8:
			_stuck_timer = 0.0
			_path_i += 1
	else:
		_stuck_timer = 0.0
	_last_pos = global_position
	return false


func _move(horizontal: Vector3, delta: float) -> void:
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = minf(velocity.y, 0.0)
	move_and_slide()
	if horizontal.length() > 0.05:
		var target_yaw := atan2(-horizontal.x, -horizontal.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 8.0))
	_open_doors()


func _open_doors() -> void:
	for d in get_tree().get_nodes_in_group("doors"):
		var door: Door = d
		if not door.is_open() and door.global_position.distance_to(global_position) < 1.9:
			# Door centre is ~0.6 m from the hinge.
			var centre := door.global_position + door.global_transform.basis.x * 0.6
			if Vector2(centre.x - global_position.x, centre.z - global_position.z).length() < 1.3:
				door.barge_open()


func _inspect_nearby_hiding_spot() -> void:
	if not player.hidden or player.hiding_spot == null:
		return
	var spot := player.hiding_spot
	if spot.exit_point.distance_to(global_position) > tuning.num("grandma", "hide_check_distance", 1.4) + 0.6:
		return
	if spot.compromised:
		_catch(spot.compromised_by)
	elif _speak_cooldown <= 0.0:
		say("hidden_nothing")


func _check_catch() -> void:
	if model.state != S.CHASING or player.hidden or in_bed:
		return
	var flat := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	if flat < tuning.num("grandma", "catch_distance", 1.1) and absf(player.global_position.y - global_position.y) < 1.5:
		_catch("Grandma saw you")


func _catch(reason: String) -> void:
	frozen = true
	velocity = Vector3.ZERO
	rig.motion = GrandmaRig.Motion.CATCH
	_set_eyes(true)
	var to := player.global_position - global_position
	rotation.y = atan2(-to.x, -to.z)
	rig.global_transform = global_transform
	say("caught", true)
	ctx.play_sfx_at("grandma_laugh", head_position(), 2.0)
	caught_player.emit(make_blame(reason))


func make_blame(reason: String) -> Dictionary:
	var top := ""
	var top_v := 0.0
	for k in blame_totals.keys():
		if blame_totals[k] > top_v:
			top_v = blame_totals[k]
			top = k
	return {"caught_by": reason, "woke_by": wake_source, "loudest": top}


# ------------------------------------------------------------ presentation

func _update_rig(delta: float) -> void:
	var target: Transform3D
	if in_bed:
		target = bed_sit if model.state == S.SUSPICIOUS else bed_lie
		rig.pose = GrandmaRig.Pose.SITTING if model.state == S.SUSPICIOUS else GrandmaRig.Pose.LYING
	else:
		target = global_transform
	rig.global_transform = rig.global_transform.interpolate_with(target, minf(1.0, delta * (10.0 if not in_bed else 4.0)))
	rig.move_speed = Vector2(velocity.x, velocity.z).length()
	if not in_bed and rig.motion != GrandmaRig.Motion.CATCH:
		match model.state:
			S.CHASING:
				rig.motion = GrandmaRig.Motion.CHASE
			S.SEARCHING:
				rig.motion = GrandmaRig.Motion.SEARCH if rig.move_speed < 0.2 else GrandmaRig.Motion.WALK
			_:
				rig.motion = GrandmaRig.Motion.WALK if rig.move_speed > 0.1 else GrandmaRig.Motion.IDLE


func _on_state_changed(old_state: int, new_state: int) -> void:
	if old_state == S.SLEEPING and wake_source == "":
		wake_source = model.last_alert_source
	_set_eyes(new_state == S.CHASING)
	match new_state:
		S.SUSPICIOUS:
			rig.set_indicator("?", Color(1.0, 0.9, 0.3))
			say("suspicious", true)
			ctx.play_sfx_at("grandma_hmm", head_position())
			ctx.stop_loop(self)
		S.INVESTIGATING:
			rig.set_indicator("?", Color(1.0, 0.6, 0.2))
			say("investigating", true)
			ctx.play_sfx_at("grandma_grumble_%d" % (randi() % 2 + 1), head_position())
		S.SEARCHING:
			rig.set_indicator("?!", Color(1.0, 0.5, 0.2))
			_path = PackedVector3Array()
			_path_i = 0
			_search_wait = 1.0
			say("searching", true)
			ctx.play_sfx_at("grandma_sniff", head_position())
		S.CHASING:
			rig.set_indicator("!!", Color(1.0, 0.2, 0.2))
			say("chasing", true)
			ctx.play_sfx_at("grandma_shout_%d" % (randi() % 3 + 1), head_position(), 3.0)
			ctx.moment("chase_started", {})
		S.RETURNING_TO_SLEEP:
			rig.set_indicator("...", Color(0.7, 0.7, 0.8))
			say("returning", true)
			ctx.play_sfx_at("grandma_yawn", head_position())
		S.SLEEPING:
			rig.set_indicator("", Color.WHITE)
	state_changed.emit(old_state, new_state)


func say(category: String, force: bool = false) -> void:
	if not force and _speak_cooldown > 0.0:
		return
	var options: Array = lines.get(category, [])
	if options.is_empty():
		return
	var text: String = options[randi() % options.size()]
	_speak_cooldown = 3.0
	rig.say(text)
	spoke.emit(text, category)
	if category in ["searching", "hidden_giggle", "hidden_nothing", "mic_rage", "caught"]:
		var voice: String = {"searching": "grandma_grumble_1", "hidden_giggle": "grandma_hmm", "hidden_nothing": "grandma_grumble_2",
			"mic_rage": "grandma_shout_%d" % (randi() % 3 + 1), "caught": "grandma_shout_1"}[category]
		ctx.play_sfx_at(voice, head_position(), 1.0)


func _sleep_gags(delta: float) -> void:
	if model.state != S.SLEEPING or gags.is_empty():
		return
	if player.global_position.distance_to(bed_lie.origin) > tuning.num("grandma", "gag_distance", 7.0):
		return
	_gag_timer -= delta
	if _gag_timer > 0.0:
		return
	_gag_timer = randf_range(0.8, 1.2) * tuning.num("grandma", "gag_cooldown", 22.0)
	var gag: String = gags[randi() % gags.size()]
	var pos := bed_lie.origin + Vector3.UP * 0.4
	match gag:
		"toot":
			ctx.play_sfx_at("grandma_toot", pos, 2.0)
			say("toot", true)
		"sleep_talk":
			ctx.play_sfx_at("grandma_mumble_%d" % (randi() % 3 + 1), pos, 2.0)
			say("sleep_talk", true)
		_:
			ctx.play_sfx_at("grandma_sniff", pos, 4.0, 0.6)
			say("snort", true)
	ctx.moment("sleep_gag", {"gag": gag})


func _set_eyes(angry: bool) -> void:
	for e in rig.eyes:
		e.material_override = Shapes.mat(Color(1.0, 0.25, 0.15), 4.0) if angry else Shapes.mat(Color(1.0, 1.0, 0.92), 2.5)
