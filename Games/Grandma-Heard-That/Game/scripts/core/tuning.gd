## Read-only access to data/tuning.json with safe defaults.
class_name Tuning
extends RefCounted

const PATH := "res://data/tuning.json"

var data: Dictionary = {}


static func load_default() -> Tuning:
	var t := Tuning.new()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		t.data = parsed
	else:
		push_error("Tuning: cannot parse %s" % PATH)
	return t


func section(name: String) -> Dictionary:
	return data.get(name, {})


func num(section_name: String, key: String, fallback: float) -> float:
	return float(section(section_name).get(key, fallback))


func noise(key: String) -> float:
	return num("noise", key, 0.0)


func make_awareness_config() -> AwarenessConfig:
	return AwarenessConfig.new().apply(section("awareness"))


func make_hearing() -> Hearing:
	return Hearing.new().apply(section("hearing"))


func make_difficulty() -> DifficultyModel:
	return DifficultyModel.new().apply(section("difficulty"))
