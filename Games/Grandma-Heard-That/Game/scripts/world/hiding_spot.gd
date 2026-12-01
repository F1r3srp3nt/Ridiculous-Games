## A place to hide (wardrobe, pantry, shower curtain, coat closet …).
## While hidden the player is invisible to Grandma — unless she saw them climb
## in, or heard them (e.g. a giggle into the microphone) from close by.
class_name HidingSpot
extends Interactable

## Camera position while hidden (global).
var hide_point: Vector3
## Where the player steps out (global).
var exit_point: Vector3
var occupied: bool = false
## Set when Grandma has reason to look inside.
var compromised: bool = false
var compromised_by: String = ""


static func create(spot_id: String, label: String, area_center: Vector3, area_size: Vector3, p_hide: Vector3, p_exit: Vector3) -> HidingSpot:
	var h := HidingSpot.new()
	h.id = spot_id
	h.name = spot_id
	h.display_name = label
	h.position = area_center
	h.hide_point = p_hide
	h.exit_point = p_exit
	h.setup_area(area_size)
	h.add_to_group("hiding_spots")
	return h


func get_prompt(player) -> String:
	if occupied:
		return "Leave the %s" % display_name
	return "Hide in the %s" % display_name


func interact(player) -> void:
	if occupied:
		player.exit_hiding()
	else:
		player.enter_hiding(self)


func on_entered(seen: bool) -> void:
	occupied = true
	compromised = seen
	compromised_by = "Grandma saw you hide" if seen else ""
	ctx.play_sfx_at("hide_enter", global_position)
	ctx.emit_noise(global_position, ctx.tuning.noise("hide"), "a rustling %s" % display_name)


func on_exited() -> void:
	occupied = false
	compromised = false
	compromised_by = ""
	ctx.play_sfx_at("hide_exit", global_position)


func compromise(reason: String) -> void:
	if occupied and not compromised:
		compromised = true
		compromised_by = reason


func reset_for_round(_round_def: Dictionary) -> void:
	occupied = false
	compromised = false
	compromised_by = ""
