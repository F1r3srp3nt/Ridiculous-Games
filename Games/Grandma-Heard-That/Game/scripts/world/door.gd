## Hinged door. The player opens/closes it (quietly when sneaking); Grandma
## barges through by flinging it open. Closed doors block movement, sight and
## (partly) sound.
class_name Door
extends Interactable

const OPEN_DEG := -100.0
const AJAR_DEG := -28.0

var hinge: Node3D
var panel: AnimatableBody3D
var angle_deg: float = 0.0
var target_deg: float = 0.0
var swing_speed: float = 160.0
var default_state: String = "closed"


static func create(door_id: String, hinge_pos: Vector3, yaw_deg: float, width: float, height: float, color: Color) -> Door:
	var d := Door.new()
	d.id = door_id
	d.name = door_id
	d.display_name = "door"
	d.position = hinge_pos
	d.rotation_degrees.y = yaw_deg
	d.hinge = Node3D.new()
	d.hinge.name = "Hinge"
	d.add_child(d.hinge)
	d.panel = AnimatableBody3D.new()
	d.panel.collision_layer = Layers.DOORS
	d.panel.collision_mask = 0
	d.panel.sync_to_physics = false
	d.hinge.add_child(d.panel)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width - 0.04, height, 0.06)
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	mesh.material_override = mat
	mesh.position = Vector3(width * 0.5, height * 0.5, 0)
	d.panel.add_child(mesh)
	var knob := MeshInstance3D.new()
	var km := SphereMesh.new()
	km.radius = 0.04
	km.height = 0.08
	knob.mesh = km
	var kmat := StandardMaterial3D.new()
	kmat.albedo_color = Color(0.85, 0.7, 0.3)
	kmat.metallic = 0.8
	knob.material_override = kmat
	knob.position = Vector3(width - 0.12, 1.0, 0.06)
	d.panel.add_child(knob)
	var knob2 := knob.duplicate()
	knob2.position.z = -0.06
	d.panel.add_child(knob2)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width - 0.04, height, 0.08)
	col.shape = shape
	col.position = mesh.position
	d.panel.add_child(col)
	d.setup_area(Vector3(width, height, 1.4), Vector3(width * 0.5, height * 0.5, 0))
	d.add_to_group("doors")
	return d


func _physics_process(delta: float) -> void:
	if not is_equal_approx(angle_deg, target_deg):
		angle_deg = move_toward(angle_deg, target_deg, swing_speed * delta)
		hinge.rotation_degrees.y = angle_deg


func is_open() -> bool:
	return target_deg < -45.0


func get_prompt(player) -> String:
	var verb := "Close" if is_open() else "Open"
	return "%s door%s" % [verb, " (quietly)" if is_sneaking(player) else ""]


func interact(player) -> void:
	var sneak := is_sneaking(player)
	var t: Tuning = ctx.tuning
	if is_open():
		set_state("closed", 90.0 if sneak else 220.0)
		ctx.play_sfx_at("door_close", global_position, -10.0 if sneak else 0.0)
		ctx.emit_noise(global_position, t.noise("door_close") * (0.35 if sneak else 1.0), "a door closing")
		ctx.report_event("close", id)
	else:
		set_state("open", 70.0 if sneak else 200.0)
		ctx.play_sfx_at("door_open", global_position, -9.0 if sneak else 0.0)
		ctx.emit_noise(global_position, t.noise("door_open_sneak" if sneak else "door_open"), "a creaky door")
		ctx.report_event("open", id)


## Grandma doesn't do subtle.
func barge_open() -> void:
	if is_open():
		return
	set_state("open", 420.0)
	ctx.play_sfx_at("door_slam", global_position)


func set_state(state: String, speed: float = 9999.0) -> void:
	swing_speed = speed
	match state:
		"open":
			target_deg = OPEN_DEG
		"ajar":
			target_deg = AJAR_DEG
		_:
			target_deg = 0.0
	if speed >= 9999.0:
		angle_deg = target_deg
		if hinge:
			hinge.rotation_degrees.y = angle_deg


func reset_for_round(round_def: Dictionary) -> void:
	var doors: Dictionary = round_def.get("doors", {})
	set_state(str(doors.get(id, default_state)))


func marker_position() -> Vector3:
	return global_position + global_transform.basis.x * 0.6 + Vector3.UP * 1.2
