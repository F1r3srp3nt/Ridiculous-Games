## The lifecycle of a play session: which round is running, attempts, timing,
## and what happens on caught / cleared / restart. Pure logic; the Game node
## drives it and persists `save` after changes.
class_name GameSession
extends RefCounted

enum Phase { IDLE, INTRO, PLAYING, CAUGHT, CLEARED }

signal phase_changed(phase: int)

var save: SaveData
var round_number: int = 1
var attempts: int = 0
var elapsed: float = 0.0
var phase: int = Phase.IDLE
var last_blame: String = ""
var last_clear: Dictionary = {}


func _init(p_save: SaveData = null) -> void:
	save = p_save if p_save != null else SaveData.new()


func start_round(n: int) -> void:
	round_number = maxi(1, n)
	attempts = 1
	_begin()


## Instant restart of the current round (after being caught or from pause).
func restart() -> void:
	attempts += 1
	_begin()


func next_round() -> void:
	start_round(round_number + 1)


func begin_play() -> void:
	if phase == Phase.INTRO:
		_set_phase(Phase.PLAYING)


func tick(delta: float) -> void:
	if phase == Phase.PLAYING:
		elapsed += delta


func mark_caught(blame: String) -> void:
	if phase != Phase.PLAYING:
		return
	last_blame = blame
	save.total_caught += 1
	_set_phase(Phase.CAUGHT)


func mark_cleared() -> Dictionary:
	if phase != Phase.PLAYING:
		return {}
	last_clear = save.record_clear(round_number, elapsed)
	last_clear["time"] = elapsed
	_set_phase(Phase.CLEARED)
	return last_clear


func is_playing() -> bool:
	return phase == Phase.PLAYING


func _begin() -> void:
	elapsed = 0.0
	last_blame = ""
	last_clear = {}
	_set_phase(Phase.INTRO)


func _set_phase(p: int) -> void:
	phase = p
	phase_changed.emit(p)
