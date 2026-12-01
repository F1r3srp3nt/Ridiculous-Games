## First-person player: walk / sneak / sprint, look, interact, hide, carry items.
## Input comes from Godot actions (keyboard, gamepad and the on-screen touch
## controls all drive the same actions) plus analogue vectors from TouchControls.
class_name Player
extends CharacterBody3D

signal interaction_changed(prompt: String)
signal inventory_changed(items: Array)
signal hidden_changed(hidden: bool)

const STAND_HEIGHT := 1.6
const SNEAK_HEIGHT := 1.0

var ctx: Node
var tuning: Tuning
var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var touch: Node  # TouchControls (optional)

var control_enabled: bool = true
var sneak_toggled: bool = false
var hidden: bool = false
var hiding_spot: HidingSpot
var inventory: Array[String] = []
var inventory_names: Dictionary = {}
var current_target: Interactable
var look_sensitivity: float = 1.0
var invert_y: bool = false
## Last noise loudness the player made (for the HUD noise meter), decays.
var noise_level: float = 0.0

var _pitch: float = 0.0
var _step_distance: float = 0.0
var _camera_height: float = STAND_HEIGHT
var _last_seen_time: float = 999.0
var _gravity: float = 12.0


func _init() -> void:
	collision_layer = Layers.PLAYER
	collision_mask = Layers.WORLD | Layers.DOORS
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(50.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	head = Node3D.new()
	head.name = "Head"
	head.position.y = STAND_HEIGHT
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 60.0
	camera.current = true
	head.add_child(camera)
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.light_energy = 2.0
	flashlight.spot_range = 9.0
	flashlight.spot_angle = 28.0
	flashlight.shadow_enabled = false
	flashlight.visible = false
	flashlight.position = Vector3(0.15, -0.15, 0)
	camera.add_child(flashlight)
	add_to_group("player")


func setup(p_ctx: Node, p_tuning: Tuning) -> void:
	ctx = p_ctx
	tuning = p_tuning


func respawn(xf: Transform3D) -> void:
	if hidden:
		_leave_hiding_spot(false)
	global_transform = Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin)
	velocity = Vector3.ZERO
	_pitch = 0.0
	head.rotation = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	camera.position = Vector3.ZERO
	camera.fov = 75.0
	sneak_toggled = false
	flashlight.visible = false
	inventory.clear()
	inventory_names.clear()
	inventory_changed.emit(inventory)
	control_enabled = true
	noise_level = 0.0
	_step_distance = 0.0
	head.position.y = STAND_HEIGHT
	_camera_height = STAND_HEIGHT


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if not control_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look(event.relative * 0.0022)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		try_interact()
	elif event.is_action_pressed("interact"):
		try_interact()
	elif event.is_action_pressed("sneak_toggle"):
		sneak_toggled = not sneak_toggled
	elif event.is_action_pressed("flashlight"):
		toggle_flashlight()


func toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible
	ctx.play_sfx_at("ui_click", global_position + Vector3.UP, -6.0)


func _apply_look(delta_rad: Vector2) -> void:
	var s := look_sensitivity
	rotate_y(-delta_rad.x * s)
	_pitch = clampf(_pitch - delta_rad.y * s * (-1.0 if invert_y else 1.0), deg_to_rad(-80), deg_to_rad(80))
	head.rotation.x = _pitch


func is_sneaking() -> bool:
	return sneak_toggled or Input.is_action_pressed("sneak")


func is_sprinting() -> bool:
	return Input.is_action_pressed("sprint") and not is_sneaking()


func move_input() -> Vector2:
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if touch != null and touch.has_method("get_move_vector"):
		var tv: Vector2 = touch.get_move_vector()
		if tv.length() > v.length():
			v = tv
	return v.limit_length(1.0)


# ---------------------------------------------------------------- physics

func _physics_process(delta: float) -> void:
	noise_level = maxf(0.0, noise_level - 12.0 * delta)
	_last_seen_time += delta
	if hidden or not control_enabled:
		velocity = Vector3.ZERO
		return
	# Look (gamepad stick + touch drag).
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick.length() > 0.05:
		_apply_look(stick * 2.6 * delta)
	if touch != null and touch.has_method("consume_look_delta"):
		var d: Vector2 = touch.consume_look_delta()
		if d != Vector2.ZERO:
			_apply_look(d * 0.006)
	# Movement.
	var input := move_input()
	var speed := tuning.num("player", "walk_speed", 3.0)
	if is_sneaking():
		speed = tuning.num("player", "sneak_speed", 1.4)
	elif is_sprinting():
		speed = tuning.num("player", "sprint_speed", 4.4)
	var dir := (transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	var horizontal := dir * speed
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = minf(velocity.y, 0.0)
	move_and_slide()
	# Crouch camera.
	var target_h := SNEAK_HEIGHT if is_sneaking() else STAND_HEIGHT
	_camera_height = move_toward(_camera_height, target_h, 3.0 * delta)
	head.position.y = _camera_height
	# Footsteps.
	var moved := Vector2(velocity.x, velocity.z).length() * delta
	if is_on_floor() and moved > 0.0:
		_step_distance += moved
		var stride := 0.55 if is_sneaking() else (1.0 if is_sprinting() else 0.75)
		if _step_distance >= stride:
			_step_distance = 0.0
			_footstep()
		head.position.y += sin(Time.get_ticks_msec() * 0.012) * 0.02 * input.length()
	_update_target()


func _footstep() -> void:
	var mode := "sneak" if is_sneaking() else ("sprint" if is_sprinting() else "walk")
	var pos := global_position
	if ctx.is_creaky(pos):
		var loud := tuning.noise("creak_" + mode)
		ctx.play_sfx_at("creak_%d" % (randi() % 3 + 1), pos, -10.0 if mode == "sneak" else 0.0, randf_range(0.9, 1.1))
		ctx.emit_noise(pos, loud, "the creaky floor")
		register_noise(loud)
	else:
		var loud := tuning.noise("footstep_" + mode)
		var sfx := "footstep_soft_%d" if mode == "sneak" else "footstep_%d"
		ctx.play_sfx_at(sfx % (randi() % 3 + 1), pos, 3.0 if mode == "sprint" else -2.0, randf_range(0.92, 1.08))
		ctx.emit_noise(pos, loud, "your footsteps")
		register_noise(loud)


func register_noise(loudness: float) -> void:
	noise_level = maxf(noise_level, loudness)


# ------------------------------------------------------------ interaction

func _update_target() -> void:
	var best := find_interactable()
	if best != current_target:
		current_target = best
	interaction_changed.emit(current_target.get_prompt(self) if current_target else "")


## Ray from the camera first (all areas along it, pickups preferred), then a
## generous proximity fallback so touch players don't need pixel-perfect aim.
func find_interactable() -> Interactable:
	var space := get_world_3d().direct_space_state
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * 2.3
	var exclude: Array[RID] = [get_rid()]
	var hits: Array[Interactable] = []
	for i in 4:
		var q := PhysicsRayQueryParameters3D.create(from, to, Layers.INTERACT | Layers.WORLD, exclude)
		q.collide_with_areas = true
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not (hit.collider is Interactable):
			break
		var it: Interactable = hit.collider
		if it.can_interact(self):
			hits.append(it)
		exclude.append(it.get_rid())
	for h in hits:
		if h is Pickup:
			return h
	if not hits.is_empty():
		return hits[0]
	var best: Interactable = null
	var best_score := -INF
	var forward := -camera.global_transform.basis.z
	for n in get_tree().get_nodes_in_group("interactable"):
		var it: Interactable = n
		if not it.can_interact(self):
			continue
		var target := it.marker_position() - Vector3.UP * 0.4
		var offset := target - from
		var d := offset.length()
		if d > 1.9:
			continue
		var facing := forward.dot(offset.normalized())
		if facing < 0.35:
			continue
		var score := facing * 2.0 - d + (0.6 if it is Pickup else 0.0)
		if score > best_score:
			best_score = score
			best = it
	return best


func try_interact() -> void:
	if not control_enabled:
		return
	if hidden and hiding_spot:
		exit_hiding()
		return
	if current_target and current_target.can_interact(self):
		current_target.interact(self)


func give_item(item: String, label: String) -> void:
	inventory.append(item)
	inventory_names[item] = label
	inventory_changed.emit(inventory)


func has_item(item: String) -> bool:
	return inventory.has(item)


func take_item(item: String) -> void:
	inventory.erase(item)
	inventory_changed.emit(inventory)


func item_labels() -> Array[String]:
	var out: Array[String] = []
	for i in inventory:
		out.append(str(inventory_names.get(i, i)))
	return out


# ----------------------------------------------------------------- hiding

## Called by Grandma's controller each frame she can see the player.
func mark_seen() -> void:
	_last_seen_time = 0.0


func enter_hiding(spot: HidingSpot) -> void:
	hidden = true
	hiding_spot = spot
	spot.on_entered(_last_seen_time < 1.0)
	collision_layer = 0
	velocity = Vector3.ZERO
	var tw := create_tween()
	tw.tween_property(self, "global_position", spot.hide_point - Vector3.UP * SNEAK_HEIGHT, 0.25)
	head.position.y = SNEAK_HEIGHT
	_camera_height = SNEAK_HEIGHT
	hidden_changed.emit(true)


func exit_hiding() -> void:
	_leave_hiding_spot(true)


func _leave_hiding_spot(with_sound: bool) -> void:
	if hiding_spot and with_sound:
		hiding_spot.on_exited()
	elif hiding_spot:
		hiding_spot.occupied = false
	if hiding_spot:
		global_position = hiding_spot.exit_point
	hidden = false
	hiding_spot = null
	collision_layer = Layers.PLAYER
	hidden_changed.emit(false)


# ------------------------------------------------------------------ caught

func play_caught(grandma_head: Vector3) -> void:
	control_enabled = false
	if hidden:
		_leave_hiding_spot(false)
	var look_xf := camera.global_transform.looking_at(grandma_head, Vector3.UP)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(camera, "global_transform", look_xf, 0.35).set_trans(Tween.TRANS_BACK)
	tw.tween_property(camera, "fov", 52.0, 0.6)
