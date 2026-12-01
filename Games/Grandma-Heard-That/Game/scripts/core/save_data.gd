## Persistent player data: progress, personal bests, settings and mic calibration.
## Serialised to JSON via the shared JsonSaveStore. Versioned for migrations.
class_name SaveData
extends RefCounted

const VERSION := 1

const DEFAULT_SETTINGS := {
	"music_volume": 0.7,
	"sfx_volume": 0.9,
	"voice_volume": 0.9,
	"look_sensitivity": 1.0,
	"invert_y": false,
	"subtitles": true,
	"battery_saver": false,
	"show_objective_marker": true,
	"force_touch_controls": false,
	"debug_mic_simulation": false,
	"streamer": {},
}

const DEFAULT_MIC := {
	"consent_asked": false,
	"enabled": false,
	"calibrated": false,
	"sensitivity": 1.0,
	"threshold": 0.35,
	"noise_floor_db": -55.0,
	"bleed_coefficient": 0.5,
}

var highest_unlocked_round: int = 1
var best_round_cleared: int = 0
var best_times: Dictionary = {}  # "round number" -> seconds
var total_caught: int = 0
var total_rounds_cleared: int = 0
var settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var mic: Dictionary = DEFAULT_MIC.duplicate(true)


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"progress": {
			"highest_unlocked_round": highest_unlocked_round,
			"best_round_cleared": best_round_cleared,
			"best_times": best_times.duplicate(),
			"total_caught": total_caught,
			"total_rounds_cleared": total_rounds_cleared,
		},
		"settings": settings.duplicate(true),
		"mic": mic.duplicate(true),
	}


static func from_dict(d: Dictionary) -> SaveData:
	var s := SaveData.new()
	d = migrate(d)
	var p: Dictionary = d.get("progress", {})
	s.highest_unlocked_round = maxi(1, int(p.get("highest_unlocked_round", 1)))
	s.best_round_cleared = maxi(0, int(p.get("best_round_cleared", 0)))
	var bt: Dictionary = p.get("best_times", {})
	for k in bt.keys():
		s.best_times[str(k)] = float(bt[k])
	s.total_caught = int(p.get("total_caught", 0))
	s.total_rounds_cleared = int(p.get("total_rounds_cleared", 0))
	var st: Dictionary = d.get("settings", {})
	for k in st.keys():
		if DEFAULT_SETTINGS.has(k):
			s.settings[k] = st[k]
	var m: Dictionary = d.get("mic", {})
	for k in m.keys():
		if DEFAULT_MIC.has(k):
			s.mic[k] = m[k]
	return s


## Upgrade older save layouts. Version 0 (no "version" key) stored progress flat.
static func migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("version", 0))
	if v == 0 and d.has("highest_unlocked_round"):
		d = {
			"version": 1,
			"progress": {
				"highest_unlocked_round": d.get("highest_unlocked_round", 1),
				"best_round_cleared": d.get("best_round_cleared", 0),
			},
		}
	return d


func best_time(round_number: int) -> float:
	return float(best_times.get(str(round_number), -1.0))


## Records a cleared round. Returns {"new_best_time": bool, "new_personal_best": bool}.
func record_clear(round_number: int, seconds: float) -> Dictionary:
	total_rounds_cleared += 1
	var prev := best_time(round_number)
	var new_time := prev < 0.0 or seconds < prev
	if new_time:
		best_times[str(round_number)] = seconds
	var new_pb := round_number > best_round_cleared
	best_round_cleared = maxi(best_round_cleared, round_number)
	highest_unlocked_round = maxi(highest_unlocked_round, round_number + 1)
	return {"new_best_time": new_time, "new_personal_best": new_pb}
