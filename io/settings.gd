extends RefCounted
## Einstellungen, die über Partien hinweg gelten.

static var path: String = "user://einstellungen.json"
static var debug: bool = false
static var vibration: bool = true
## Ist das Blatt zum ersten Start schon gelesen?
static var intro_seen: bool = false
## Warum die Datei nicht zu gebrauchen war, für das Protokoll. "" = alles gut.
static var trouble: String = ""


static func read() -> void:
	trouble = ""
	debug = false
	vibration = true
	intro_seen = false
	if not FileAccess.file_exists(path):
		trouble = "Noch keine Einstellungen, es gilt die Voreinstellung"
	else:
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
			trouble = "Einstellungen unlesbar, es gilt die Voreinstellung"
		else:
			debug = _flag(json.data, "debug", debug)
			vibration = _flag(json.data, "vibration", vibration)
			intro_seen = _flag(json.data, "intro_seen", intro_seen)
	# Der Startparameter gilt nur für diesen Start und wird nicht gespeichert.
	debug = debug or OS.get_cmdline_args().has("--debug") or OS.get_cmdline_user_args().has("--debug")


static func _flag(from: Dictionary, key: String, usual: bool) -> bool:
	if from.has(key) and typeof(from[key]) != TYPE_BOOL:
		trouble = "Einstellung „%s“ unlesbar, es gilt die Voreinstellung" % key
	return from[key] if typeof(from.get(key)) == TYPE_BOOL else usual


static func write() -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify({"debug": debug, "vibration": vibration, "intro_seen": intro_seen}))
