extends "res://tests/case.gd"
## Protokoll: wiederholte Fehlermeldung wird gezählt.

const Journal := preload("res://io/journal.gd")


func _folder() -> String:
	return "user://test_journal_repeat_%d" % OS.get_process_id()


func _clear(folder: String) -> void:
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func test_journal_repeat_counts() -> void:
	var old_folder: String = Journal.folder
	var folder: String = _folder()
	Journal.folder = folder
	Journal.start("Test")
	for i: int in 100:
		Journal.problem("kaputt")
	Journal.stop()
	var text: String = Journal.text_of(Journal.session)
	ok(text.count("kaputt") == 1, "kaputt genau einmal")
	ok("zum 10. Mal" in text, "zum 10. Mal")
	ok("zum 100. Mal" in text, "zum 100. Mal")
	ok("zum 2. Mal" not in text, "kein zum 2. Mal")
	Journal.folder = old_folder
	_clear(folder)
