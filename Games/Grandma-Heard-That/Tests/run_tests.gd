## Headless test runner.
##   godot --headless --path Game --fixed-fps 60 --script <abs>/Tests/run_tests.gd [-- filter]
## Discovers Tests/unit/test_*.gd and Tests/integration/test_*.gd, runs every
## `test_*` method, prints a summary, writes a JUnit XML report and exits non-zero
## on failure.
extends SceneTree

var _results: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var base: String = get_script().resource_path.get_base_dir()
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var files: Array[String] = []
	for sub in ["unit", "integration"]:
		files.append_array(_collect(base.path_join(sub)))
	var total_fail := 0
	var started := Time.get_ticks_msec()
	for path in files:
		if filter != "" and not path.contains(filter):
			continue
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			_record(path.get_file(), "(load)", ["script failed to load/compile"], 0)
			total_fail += 1
			continue
		var methods: Array[String] = []
		for m in script.get_script_method_list():
			if str(m.name).begins_with("test_") and not methods.has(str(m.name)):
				methods.append(str(m.name))
		for method in methods:
			var inst = script.new()
			inst.tree = self
			inst.current_test = method
			var t0 := Time.get_ticks_msec()
			await inst.before_each()
			await inst.call(method)
			await inst.after_each()
			_record(path.get_file(), method, inst.failures, Time.get_ticks_msec() - t0)
			if not inst.failures.is_empty():
				total_fail += 1
	var passed := _results.size() - total_fail
	print("")
	print("==================================================")
	print("Tests: %d   Passed: %d   Failed: %d   (%.1fs)" % [_results.size(), passed, total_fail, (Time.get_ticks_msec() - started) / 1000.0])
	print("==================================================")
	_write_junit(base.path_join("results/junit.xml"))
	quit(1 if total_fail > 0 or _results.is_empty() else 0)


func _record(file: String, method: String, failures: Array, ms: int) -> void:
	var ok := failures.is_empty()
	print("%s %s::%s (%d ms)" % ["PASS" if ok else "FAIL", file, method, ms])
	for f in failures:
		print("     - ", f)
	_results.append({"file": file, "method": method, "failures": failures.duplicate(), "ms": ms})


func _collect(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	out.sort()
	return out


func _write_junit(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var fails := 0
	var cases := ""
	for r in _results:
		var body := ""
		if not r.failures.is_empty():
			fails += 1
			body = "<failure message=\"%s\"/>" % "; ".join(r.failures).xml_escape(true)
		cases += "  <testcase classname=\"%s\" name=\"%s\" time=\"%.3f\">%s</testcase>\n" % [r.file, r.method, r.ms / 1000.0, body]
	var xml := "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<testsuite name=\"GrandmaHeardThat\" tests=\"%d\" failures=\"%d\">\n%s</testsuite>\n" % [_results.size(), fails, cases]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(xml)
