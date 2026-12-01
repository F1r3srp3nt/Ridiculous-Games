## Base for everything the player can use. Interactables are Area3D nodes on
## the INTERACT layer; the player finds them by raycast or proximity.
##
## `ctx` is the running Game node, which offers:
##   emit_noise(pos, loudness, label, is_voice := false)
##   report_event(event, target)
##   toast(text), tuning, play_sfx_at(name, pos, volume_db := 0.0)
class_name Interactable
extends Area3D

var id: String = ""
var display_name: String = ""
var ctx: Node
var enabled: bool = true


func setup_area(size: Vector3, offset: Vector3 = Vector3.ZERO) -> void:
	collision_layer = Layers.INTERACT
	collision_mask = 0
	monitoring = false
	monitorable = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = offset
	add_child(shape)
	add_to_group("interactable")


func get_prompt(_player) -> String:
	return display_name


func can_interact(_player) -> bool:
	return enabled and visible


func interact(_player) -> void:
	pass


## Called at the start of every round (and on restart) with the round definition.
func reset_for_round(_round_def: Dictionary) -> void:
	pass


func marker_position() -> Vector3:
	return global_position + Vector3.UP * 0.6


func is_sneaking(player) -> bool:
	return player != null and player.has_method("is_sneaking") and player.is_sneaking()


## Convenience: props config for this object from the round definition.
func props_of(round_def: Dictionary, key: String = "") -> Dictionary:
	var props: Dictionary = round_def.get("props", {})
	return props.get(key if key != "" else id, {})
