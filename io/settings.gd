extends RefCounted
## Einstellungen, die über Partien hinweg gelten.

static var path: String = "user://einstellungen.json"
## Gilt gerade: gespeichert oder nur für diesen Start eingeschaltet. Umschalten setzt, was gespeichert wird.
static var debug: bool:
	get:
		return _saved_debug or _start_debug
	set(on):
		_saved_debug = on
		_start_debug = false
static var _saved_debug: bool = false
static var _start_debug: bool = false
static var vibration: bool = true
static var sound: bool = true
## Lautstärke 1 bis 10.
static var volume: int = 8
## „Das steht an“ zu Beginn jeder Jahreszeit von selbst zeigen.
static var list_auto: bool = true
## Mudder zeigt das erste Jahr, und was davon schon getan ist.
static var mudder: bool = true
static var mudder_done: Array = []
## Welche Höfe schon vom Kontor wissen: „Kennzahl der Partie:Hof“.
static var office_known: Array = []
## Warum die Datei nicht zu gebrauchen war, für das Protokoll. "" = alles gut.
static var trouble: String = ""


static func read(args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()) -> void:
	trouble = ""
	debug = false
	vibration = true
	sound = true
	volume = 8
	list_auto = true
	mudder = true
	mudder_done = []
	office_known = []
	if not FileAccess.file_exists(path):
		trouble = "Noch keine Einstellungen, es gilt die Voreinstellung"
	else:
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
			trouble = "Einstellungen unlesbar, es gilt die Voreinstellung"
		else:
			debug = _flag(json.data, "debug", debug)
			vibration = _flag(json.data, "vibration", vibration)
			sound = _flag(json.data, "sound", sound)
			if typeof(json.data.get("volume")) in [TYPE_INT, TYPE_FLOAT]:
				volume = clampi(int(json.data["volume"]), 1, 10)
			elif json.data.has("volume"):
				trouble = "Einstellung „volume“ unlesbar, es gilt die Voreinstellung"
			list_auto = _flag(json.data, "list_auto", list_auto)
			mudder = _flag(json.data, "mudder", mudder)
			if typeof(json.data.get("mudder_done")) == TYPE_ARRAY:
				mudder_done = json.data["mudder_done"]
			if typeof(json.data.get("office_known")) == TYPE_ARRAY:
				office_known = json.data["office_known"]
	# Der Startparameter gilt nur für diesen Start und wird nicht gespeichert.
	_start_debug = args.has("--debug")


static func _flag(from: Dictionary, key: String, usual: bool) -> bool:
	if from.has(key) and typeof(from[key]) != TYPE_BOOL:
		trouble = "Einstellung „%s“ unlesbar, es gilt die Voreinstellung" % key
	return from[key] if typeof(from.get(key)) == TYPE_BOOL else usual


static func write() -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify({"debug": _saved_debug, "vibration": vibration, "sound": sound, "volume": volume, "list_auto": list_auto, "mudder": mudder, "mudder_done": mudder_done, "office_known": office_known}))
