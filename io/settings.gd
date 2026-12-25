extends RefCounted
## Einstellungen, die über Partien hinweg gelten.

static var path: String = "user://einstellungen.json"
static var debug: bool = false


static func read() -> void:
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	debug = typeof(got) == TYPE_DICTIONARY and got.get("debug") == true
	# Der Startparameter gilt nur für diesen Start und wird nicht gespeichert.
	debug = debug or OS.get_cmdline_args().has("--debug") or OS.get_cmdline_user_args().has("--debug")


static func write() -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify({"debug": debug}))
