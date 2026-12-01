## Local-first JSON persistence with atomic writes and a one-step backup.
##
## save(): writes `<path>.tmp`, moves the previous file to `<path>.bak`, then
##         renames the temp file into place. A crash mid-write never destroys the
##         last good save.
## load(): reads `<path>`; if it is missing or corrupt, falls back to `<path>.bak`;
##         returns an empty Dictionary when nothing usable exists.
##
## Part of Ridiculous Interactive Shared/GameCore.
class_name JsonSaveStore
extends RefCounted

var path: String


func _init(p_path: String) -> void:
	path = p_path


func save(data: Dictionary) -> bool:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("JsonSaveStore: cannot write %s (%s)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if FileAccess.file_exists(path):
		var bak := path + ".bak"
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(path, bak)
	return DirAccess.rename_absolute(tmp, path) == OK


func load() -> Dictionary:
	var data := _read(path)
	if data.is_empty():
		data = _read(path + ".bak")
	return data


func exists() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


func delete() -> void:
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


static func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var text := FileAccess.get_file_as_string(p)
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_warning("JsonSaveStore: %s is corrupt, ignoring." % p)
	return {}
