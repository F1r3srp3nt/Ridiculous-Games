## The cookie jar. The ceramic lid clinks — gently if you sneak.
class_name CookieJar
extends Interactable

var has_cookie: bool = false
var cookie_visual: Node3D
var lid: Node3D


static func create(pos: Vector3) -> CookieJar:
	var j := CookieJar.new()
	j.id = "cookie_jar"
	j.name = "CookieJar"
	j.display_name = "cookie jar"
	j.position = pos
	var body := Shapes.cylinder(0.12, 0.1, 0.24, Color(0.85, 0.55, 0.65), Vector3(0, 0.12, 0), 12)
	j.add_child(body)
	j.lid = Shapes.cylinder(0.09, 0.125, 0.05, Color(0.9, 0.65, 0.72), Vector3(0, 0.265, 0), 12)
	j.lid.add_child(Shapes.sphere(0.03, Color(0.95, 0.85, 0.4), Vector3(0, 0.04, 0)))
	j.add_child(j.lid)
	j.cookie_visual = Shapes.cylinder(0.06, 0.06, 0.02, Color(0.75, 0.5, 0.25), Vector3(0, 0.33, 0))
	j.add_child(j.cookie_visual)
	j.setup_area(Vector3(0.45, 0.5, 0.45), Vector3(0, 0.2, 0))
	return j


func get_prompt(player) -> String:
	if not has_cookie:
		return "Cookie jar (empty)"
	return "Steal a cookie%s" % (" (carefully)" if is_sneaking(player) else "")


func can_interact(_player) -> bool:
	return has_cookie


func interact(player) -> void:
	var sneak := is_sneaking(player)
	has_cookie = false
	cookie_visual.visible = false
	var tw := create_tween()
	tw.tween_property(lid, "position:y", 0.34, 0.12)
	tw.tween_property(lid, "position:y", 0.265, 0.12)
	ctx.play_sfx_at("cookie_jar", global_position, -8.0 if sneak else 2.0)
	ctx.emit_noise(global_position, ctx.tuning.noise("cookie_jar") * (0.4 if sneak else 1.0), "the cookie jar lid")
	player.give_item("cookie", "cookie")
	ctx.report_event("pickup", "cookie")


func reset_for_round(round_def: Dictionary) -> void:
	has_cookie = bool(props_of(round_def).get("has_cookie", false))
	cookie_visual.visible = has_cookie
	lid.position.y = 0.265


func marker_position() -> Vector3:
	return global_position + Vector3.UP * 0.6
