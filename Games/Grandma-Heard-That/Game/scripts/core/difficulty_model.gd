## Difficulty as a function of round number.
##
## Rounds 1..planned_rounds (100) interpolate each parameter from `start` to `end`
## along an ease curve. Endless rounds (> planned_rounds) keep climbing slowly
## by `endless_step` per round, but never beyond `cap`.
## Curves live in data/tuning.json ("difficulty"), so balancing never needs code.
class_name DifficultyModel
extends RefCounted

const DEFAULT_CURVES := {
	"hearing_multiplier": {"start": 0.8, "end": 2.0, "endless_step": 0.01, "cap": 2.6},
	"walk_speed": {"start": 1.45, "end": 2.2, "endless_step": 0.004, "cap": 2.5},
	"chase_speed": {"start": 2.55, "end": 3.7, "endless_step": 0.005, "cap": 4.0},
	"vision_range": {"start": 7.0, "end": 13.0, "endless_step": 0.02, "cap": 15.0},
	"search_duration": {"start": 8.0, "end": 18.0, "endless_step": 0.05, "cap": 24.0},
	"lose_sight_time": {"start": 2.0, "end": 4.0, "endless_step": 0.01, "cap": 5.0},
	"sleep_decay": {"start": 5.0, "end": 2.0, "endless_step": -0.01, "cap": 1.2},
}

var planned_rounds: int = 100
var curve_exponent: float = 1.4
var curves: Dictionary = DEFAULT_CURVES.duplicate(true)


func apply(d: Dictionary) -> DifficultyModel:
	planned_rounds = int(d.get("planned_rounds", planned_rounds))
	curve_exponent = float(d.get("curve_exponent", curve_exponent))
	var c: Dictionary = d.get("curves", {})
	for k in c.keys():
		curves[k] = c[k]
	return self


## 0..1 progress through the planned rounds.
func progress(round_number: int) -> float:
	if planned_rounds <= 1:
		return 1.0
	return clampf(float(round_number - 1) / float(planned_rounds - 1), 0.0, 1.0)


func value(param: String, round_number: int) -> float:
	var c: Dictionary = curves[param]
	var start := float(c["start"])
	var end := float(c["end"])
	var t := pow(progress(round_number), curve_exponent)
	var v := lerpf(start, end, t)
	var extra := maxi(round_number - planned_rounds, 0)
	if extra > 0:
		v += float(c.get("endless_step", 0.0)) * extra
		var cap := float(c.get("cap", v))
		v = minf(v, cap) if end >= start else maxf(v, cap)
	return v


## Snapshot of every parameter for a round.
func profile(round_number: int) -> Dictionary:
	var p := {"round": round_number, "endless": round_number > planned_rounds}
	for k in curves.keys():
		p[k] = value(k, round_number)
	return p
