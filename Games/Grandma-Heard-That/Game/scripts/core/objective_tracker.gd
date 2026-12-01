## Tracks progress through one round's ordered objective steps.
##
## Every step is a generic event matcher: {"event": "...", "target": "..."}.
## World objects report events (pickup cookie, enter_zone blanket_fort,
## microwave_stopped_hot microwave …) and the tracker advances when the current
## step matches. Rounds can also declare `rewind_on` rules that send progress
## back to an earlier step (e.g. the burrito exploding).
##
## Because steps are data, new rounds are added in data/rounds.json only.
class_name ObjectiveTracker
extends RefCounted

signal step_completed(index: int, step: Dictionary)
signal round_completed
signal rewound(to_index: int, message: String)

var round_def: Dictionary
var steps: Array = []
var rewind_rules: Array = []
var current_index: int = 0
var event_log: Array[String] = []


func _init(p_round_def: Dictionary = {}) -> void:
	round_def = p_round_def
	steps = round_def.get("steps", [])
	rewind_rules = round_def.get("rewind_on", [])


func is_complete() -> bool:
	return current_index >= steps.size()


func current_step() -> Dictionary:
	return {} if is_complete() else steps[current_index]


func current_text() -> String:
	return "Get back to bed!" if is_complete() else str(current_step().get("text", ""))


func progress() -> float:
	return 1.0 if steps.is_empty() else float(current_index) / float(steps.size())


## Report something that happened in the world. Returns true if a step completed.
func handle_event(event: String, target: String = "") -> bool:
	event_log.append("%s:%s" % [event, target])
	if is_complete():
		return false
	for rule in rewind_rules:
		if _matches(rule, event, target):
			var to := clampi(int(rule.get("to_step", 0)), 0, steps.size() - 1)
			if to < current_index:
				current_index = to
			rewound.emit(current_index, str(rule.get("message", "")))
			return false
	if _matches(current_step(), event, target):
		var done := current_step()
		current_index += 1
		step_completed.emit(current_index - 1, done)
		if is_complete():
			round_completed.emit()
		return true
	return false


static func _matches(rule: Dictionary, event: String, target: String) -> bool:
	if str(rule.get("event", "")) != event:
		return false
	var want := str(rule.get("target", ""))
	return want == "" or want == target
