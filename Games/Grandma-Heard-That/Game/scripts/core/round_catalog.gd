## Loads round definitions (data/rounds.json) and answers "what is round N?".
##
## * Rounds with a hand-authored definition are returned as-is.
## * Rounds 6..planned (100) are designed (Documentation/ROUNDS.md) but not built
##   yet; until they are, they are served as clearly labelled REMIXES of the
##   authored rounds at the higher difficulty of their round number.
## * Rounds beyond `planned_rounds` are ENDLESS mode, also remixed.
class_name RoundCatalog
extends RefCounted

var planned_rounds: int = 100
var authored: Array = []


static func from_file(path: String) -> RoundCatalog:
	var c := RoundCatalog.new()
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if data is Dictionary:
		c.load_dict(data)
	else:
		push_error("RoundCatalog: cannot parse %s" % path)
	return c


func load_dict(data: Dictionary) -> void:
	planned_rounds = int(data.get("planned_rounds", planned_rounds))
	authored = data.get("rounds", [])
	authored.sort_custom(func(a, b): return int(a.get("number", 0)) < int(b.get("number", 0)))


func authored_count() -> int:
	return authored.size()


func is_endless(round_number: int) -> bool:
	return round_number > planned_rounds


func get_round(round_number: int) -> Dictionary:
	round_number = maxi(round_number, 1)
	for r in authored:
		if int(r.get("number", 0)) == round_number:
			var def: Dictionary = r.duplicate(true)
			def["is_remix"] = false
			def["is_endless"] = false
			return def
	if authored.is_empty():
		return {}
	var base: Dictionary = authored[(round_number - 1) % authored.size()]
	var remix: Dictionary = base.duplicate(true)
	remix["number"] = round_number
	remix["base_id"] = base.get("id", "")
	remix["id"] = "%s_r%d" % [base.get("id", "round"), round_number]
	remix["is_remix"] = true
	remix["is_endless"] = is_endless(round_number)
	var prefix := "Endless" if remix["is_endless"] else "Remix"
	remix["title"] = "%s: %s" % [prefix, base.get("title", "")]
	return remix


func display_label(round_number: int) -> String:
	if is_endless(round_number):
		return "ENDLESS %d" % (round_number - planned_rounds)
	return "ROUND %d / %d" % [round_number, planned_rounds]
