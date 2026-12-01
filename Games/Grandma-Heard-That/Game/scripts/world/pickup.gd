## An item the player can take (robot toy, milk, burrito, phone …).
## Picking it up reports `pickup <item_id>` to the objective tracker.
class_name Pickup
extends Interactable

var item_id: String = ""
## Which props entry controls presence ("robot" -> props.robot.present).
var props_key: String = ""
## Managed pickups (e.g. fridge contents) are shown/hidden by their owner.
var managed: bool = false
var visual: Node3D


static func create(p_id: String, p_item: String, label: String, pos: Vector3, p_visual: Node3D) -> Pickup:
	var p := Pickup.new()
	p.id = p_id
	p.name = p_id
	p.item_id = p_item
	p.props_key = p_item
	p.display_name = label
	p.position = pos
	p.visual = p_visual
	p.add_child(p_visual)
	p.setup_area(Vector3(0.5, 0.5, 0.5), Vector3(0, 0.15, 0))
	return p


func get_prompt(_player) -> String:
	return "Take the %s" % display_name


func interact(player) -> void:
	set_present(false)
	player.give_item(item_id, display_name)
	ctx.play_sfx_at("pickup", global_position)
	ctx.emit_noise(global_position, ctx.tuning.noise("pickup"), "the %s" % display_name)
	ctx.report_event("pickup", item_id)
	_on_picked(player)


func _on_picked(_player) -> void:
	pass


func set_present(present: bool) -> void:
	visible = present
	enabled = present


func reset_for_round(round_def: Dictionary) -> void:
	if managed:
		return
	set_present(bool(props_of(round_def, props_key).get("present", false)))


func marker_position() -> Vector3:
	return global_position + Vector3.UP * 0.45
