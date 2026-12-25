extends SceneTree
## Kleiner Testläufer ohne Fremdpakete.
## Aufruf: godot --headless --path . --script res://tests/run.gd [-- --only haggle]
## Führt jede Funktion test_* in tests/test_*.gd aus. Rückgabewert 0 = alles bestanden.

const Args := preload("res://tools/args.gd")


## Godot bricht eine Funktion bei Laufzeitfehlern still ab. Ohne diese Wache wäre so ein Test „bestanden“.
class ErrorWatch extends Logger:
	var errors: Array = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _init() -> void:
	quit(_run())


func _run() -> int:
	var args: Dictionary = Args.parse({"only": ""})
	if args.is_empty():
		return 2
	var watch := ErrorWatch.new()
	OS.add_logger(watch)
	var passed: int = 0
	var failed: int = 0
	for file: String in DirAccess.get_files_at("res://tests"):
		if not file.begins_with("test_") or not file.ends_with(".gd") or (args["only"] != "" and not file.contains(args["only"])):
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			print("FEHLER  ", file, " lädt nicht")
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			watch.errors.clear()
			var case: RefCounted = script.new()
			case.call(name)
			var problems: Array = case.problems + watch.errors
			if case.checks == 0:
				problems.append("nichts geprüft")
			if problems.is_empty():
				passed += 1
				print("ok      %s %s (%d)" % [file.trim_suffix(".gd"), name, case.checks])
			else:
				failed += 1
				print("FEHLER  %s %s" % [file.trim_suffix(".gd"), name])
				for p: String in problems.slice(0, 6):
					print("        ", p)
	OS.remove_logger(watch)
	print("%d bestanden, %d fehlgeschlagen" % [passed, failed])
	return 0 if failed == 0 and passed > 0 else 1
