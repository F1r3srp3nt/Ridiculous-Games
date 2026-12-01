## How loud a sound is by the time it reaches Grandma's ears.
## Pure function so it can be tested and tuned in isolation.
class_name Hearing
extends RefCounted

## Distance at which a sound arrives at half strength. Falloff is
## 1 / (1 + d / reference_distance): gentler than inverse-square so that a
## microwave beep in the kitchen still carries to the bedroom, as it does in
## every real house.
var reference_distance: float = 6.0
## Multiplier when walls/doors block the direct path.
var occlusion_factor: float = 0.5
## The player's real voice carries better through the house than footsteps
## (it's the whole joke), so it is occluded less.
var voice_occlusion_factor: float = 0.75
## Sounds on another floor are muffled further.
var other_floor_factor: float = 0.5
var floor_height: float = 2.5


func apply(d: Dictionary) -> Hearing:
	for key in d.keys():
		if key in self:
			set(key, float(d[key]))
	return self


func perceived(loudness: float, source: Vector3, listener: Vector3, occluded: bool, is_voice: bool = false) -> float:
	if loudness <= 0.0:
		return 0.0
	var d := source.distance_to(listener)
	var falloff := 1.0 / (1.0 + d / reference_distance)
	var result := loudness * falloff
	if occluded:
		result *= voice_occlusion_factor if is_voice else occlusion_factor
	if absf(source.y - listener.y) > floor_height:
		result *= other_floor_factor
	return result
