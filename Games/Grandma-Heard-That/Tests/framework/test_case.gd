## Minimal dependency-free test base for headless Godot runs.
## Test files extend this script and define `test_*` methods (may use `await`).
extends RefCounted

var tree: SceneTree
var failures: Array[String] = []
var current_test := ""


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func fail(msg: String) -> void:
	failures.append("%s: %s" % [current_test, msg])


func assert_true(cond: bool, msg: String = "expected true") -> void:
	if not cond:
		fail(msg)


func assert_false(cond: bool, msg: String = "expected false") -> void:
	if cond:
		fail(msg)


func assert_eq(actual, expected, msg: String = "") -> void:
	if typeof(actual) != typeof(expected) and not (_is_num(actual) and _is_num(expected)):
		fail("%s expected %s (%s) got %s (%s)" % [msg, str(expected), type_string(typeof(expected)), str(actual), type_string(typeof(actual))])
	elif actual != expected:
		fail("%s expected %s got %s" % [msg, str(expected), str(actual)])


func assert_ne(actual, unexpected, msg: String = "") -> void:
	if actual == unexpected:
		fail("%s expected anything but %s" % [msg, str(unexpected)])


func assert_almost(actual: float, expected: float, tolerance: float = 0.001, msg: String = "") -> void:
	if absf(actual - expected) > tolerance:
		fail("%s expected %.4f ± %.4f got %.4f" % [msg, expected, tolerance, actual])


func assert_gt(a: float, b: float, msg: String = "") -> void:
	if not a > b:
		fail("%s expected %.4f > %.4f" % [msg, a, b])


func assert_lt(a: float, b: float, msg: String = "") -> void:
	if not a < b:
		fail("%s expected %.4f < %.4f" % [msg, a, b])


func assert_ge(a: float, b: float, msg: String = "") -> void:
	if not a >= b:
		fail("%s expected %.4f >= %.4f" % [msg, a, b])


## Wait for `n` physics frames (requires the runner's SceneTree).
func physics_frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


static func _is_num(v) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
