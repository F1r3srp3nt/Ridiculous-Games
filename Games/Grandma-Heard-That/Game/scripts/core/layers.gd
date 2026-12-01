## Physics layer bits (match [layer_names] in project.godot).
class_name Layers
extends RefCounted

const WORLD := 1
const DOORS := 2
const PLAYER := 4
const GRANDMA := 8
const INTERACT := 16
const ZONES := 32

## What blocks sight and sound.
const OCCLUDERS := WORLD | DOORS
