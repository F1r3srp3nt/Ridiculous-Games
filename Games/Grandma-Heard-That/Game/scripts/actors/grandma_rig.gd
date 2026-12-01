## Grandma's original low-poly look, built from primitives, with procedural
## animation: sleeping, sitting up, waddling, searching, chasing (slipper raised)
## and yelling. Faces -Z. Origin at her feet.
class_name GrandmaRig
extends Node3D

enum Pose { LYING, SITTING, STANDING }
enum Motion { IDLE, WALK, SEARCH, CHASE, CATCH }

const SKIN := Color(0.88, 0.72, 0.62)
const GOWN := Color(0.62, 0.6, 0.7)
const SHAWL := Color(0.78, 0.42, 0.55)
const HAIR := Color(0.82, 0.82, 0.84)
const SLIPPER := Color(1.0, 0.55, 0.7)

var pose: int = Pose.LYING
var motion: int = Motion.IDLE
var move_speed: float = 0.0

var body: Node3D
var head: Node3D
var mouth: MeshInstance3D
var arm_l: Node3D
var arm_r: Node3D
var eyes: Array[MeshInstance3D] = []
var indicator: Label3D
var bubble: Label3D
var zzz: Label3D

var _t: float = 0.0
var _yell_time: float = 0.0
var _bubble_time: float = 0.0


func _init() -> void:
	body = Node3D.new()
	add_child(body)
	# Nightgown and torso.
	body.add_child(Shapes.cylinder(0.2, 0.36, 0.95, GOWN, Vector3(0, 0.5, 0), 8))
	body.add_child(Shapes.cylinder(0.17, 0.21, 0.36, GOWN.darkened(0.05), Vector3(0, 1.12, 0), 8))
	body.add_child(Shapes.cylinder(0.24, 0.28, 0.14, SHAWL, Vector3(0, 1.22, 0), 8))
	for i in 4:
		body.add_child(Shapes.sphere(0.025, Color(0.95, 0.95, 0.9), Vector3(0, 0.9 - i * 0.15, -0.23 - i * 0.025)))
	# Fluffy slippers.
	for sx in [-0.1, 0.1]:
		body.add_child(Shapes.box(Vector3(0.12, 0.08, 0.24), SLIPPER, Vector3(sx, 0.04, -0.06)))
		body.add_child(Shapes.sphere(0.05, Color(1, 0.8, 0.9), Vector3(sx, 0.09, -0.15)))
	# Head.
	head = Node3D.new()
	head.position = Vector3(0, 1.42, 0)
	body.add_child(head)
	head.add_child(Shapes.sphere(0.16, SKIN, Vector3.ZERO, 0.0, 12))
	head.add_child(Shapes.sphere(0.168, HAIR, Vector3(0, 0.05, 0.035), 0.0, 10))
	head.add_child(Shapes.sphere(0.095, HAIR, Vector3(0, 0.17, 0.08), 0.0, 8))  # bun
	for c in [Vector3(-0.09, 0.14, -0.05), Vector3(0.0, 0.17, -0.07), Vector3(0.09, 0.14, -0.05)]:
		var curler := Shapes.cylinder(0.03, 0.03, 0.1, Color(0.4, 0.75, 1.0), c, 6)
		curler.rotation_degrees.z = 90
		head.add_child(curler)
	head.add_child(Shapes.sphere(0.035, SKIN.darkened(0.08), Vector3(0, -0.02, -0.16)))  # nose
	for ex in [-0.06, 0.06]:
		var eye := Shapes.sphere(0.032, Color(1.0, 1.0, 0.92), Vector3(ex, 0.03, -0.135), 2.5, 8)
		head.add_child(eye)
		eyes.append(eye)
		var lens := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.035
		torus.outer_radius = 0.048
		torus.rings = 10
		torus.ring_segments = 4
		lens.mesh = torus
		lens.material_override = Shapes.mat(Color(0.75, 0.6, 0.2))
		lens.rotation_degrees.x = 90
		lens.position = Vector3(ex, 0.03, -0.155)
		head.add_child(lens)
	mouth = Shapes.box(Vector3(0.09, 0.02, 0.02), Color(0.3, 0.08, 0.1), Vector3(0, -0.085, -0.14))
	head.add_child(mouth)
	# Arms (pivot at the shoulder).
	arm_l = _make_arm(-0.24)
	arm_r = _make_arm(0.24)
	var slipper := Shapes.box(Vector3(0.1, 0.05, 0.26), SLIPPER, Vector3(0, -0.56, -0.08))
	slipper.add_child(Shapes.sphere(0.05, Color(1, 0.8, 0.9), Vector3(0, 0.04, -0.09)))
	arm_r.add_child(slipper)
	# Labels.
	indicator = Shapes.label("", 96, Color(1, 0.9, 0.3), Vector3(0, 2.0, 0))
	indicator.no_depth_test = true
	add_child(indicator)
	bubble = Shapes.label("", 40, Color.WHITE, Vector3(0, 2.3, 0))
	bubble.width = 600
	bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.no_depth_test = true
	add_child(bubble)
	zzz = Shapes.label("z Z z", 64, Color(0.75, 0.85, 1.0), Vector3(0, 0, 0))
	add_child(zzz)


func _make_arm(x: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x, 1.25, 0)
	body.add_child(pivot)
	pivot.add_child(Shapes.cylinder(0.05, 0.045, 0.5, GOWN, Vector3(0, -0.25, 0), 6))
	pivot.add_child(Shapes.sphere(0.055, SKIN, Vector3(0, -0.52, 0)))
	return pivot


func say(text: String, seconds: float = 2.6) -> void:
	bubble.text = text
	_bubble_time = seconds
	_yell_time = minf(seconds, 1.2)


func set_indicator(text: String, color: Color) -> void:
	indicator.text = text
	indicator.modulate = color


func _process(delta: float) -> void:
	_t += delta
	_bubble_time -= delta
	if _bubble_time <= 0.0:
		bubble.text = ""
	_yell_time -= delta
	var talking := _yell_time > 0.0
	mouth.scale.y = (3.0 + 2.0 * sin(_t * 30.0)) if talking else 1.0
	zzz.visible = pose == Pose.LYING
	if zzz.visible:
		# Lying on her back: local -Z points at the ceiling.
		zzz.position = Vector3(0, 1.45, -0.35 - fmod(_t * 0.25, 0.4))
		zzz.modulate.a = 1.0 - fmod(_t * 0.25, 0.4) / 0.4
	bubble.position = Vector3(0, 1.3, -0.9) if pose == Pose.LYING else Vector3(0, 2.3, 0)
	# Body motion.
	var sway := 0.0
	var bob := 0.0
	var arm_swing := 0.0
	var arms_up := 0.0
	match pose:
		Pose.LYING:
			body.position.y = sin(_t * 1.4) * 0.01  # breathing
		Pose.SITTING:
			head.rotation.y = sin(_t * 0.8) * 0.5
	if pose == Pose.STANDING:
		var cadence := 4.0 + move_speed * 2.5
		match motion:
			Motion.WALK:
				sway = sin(_t * cadence) * 0.09
				bob = absf(sin(_t * cadence)) * 0.04
				arm_swing = sin(_t * cadence) * 0.4
				head.rotation.y = 0.0
			Motion.SEARCH:
				sway = sin(_t * cadence) * 0.05 * minf(move_speed, 1.0)
				head.rotation.y = sin(_t * 1.6) * 0.8
				head.rotation.x = 0.1 + sin(_t * 9.0) * 0.04  # sniff sniff
			Motion.CHASE:
				sway = sin(_t * cadence) * 0.12
				bob = absf(sin(_t * cadence)) * 0.07
				arms_up = 1.0
				head.rotation.y = 0.0
			Motion.CATCH:
				arms_up = 1.0
				bob = absf(sin(_t * 12.0)) * 0.05
			_:
				head.rotation.y = sin(_t * 0.5) * 0.2
	body.rotation.z = lerpf(body.rotation.z, sway, 0.3)
	if pose == Pose.STANDING:
		body.position.y = bob
	arm_l.rotation.x = lerpf(arm_l.rotation.x, arm_swing - arms_up * 2.6, 0.2)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, -arm_swing - arms_up * (2.9 + sin(_t * 14.0) * 0.4), 0.2)
	arm_r.rotation.z = lerpf(arm_r.rotation.z, arms_up * 0.3, 0.2)
