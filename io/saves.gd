extends RefCounted
## Spielstände als JSON im Nutzerordner. Geschrieben wird erst in eine zweite Datei, dann umbenannt:
## Fällt mitten im Speichern der Strom aus, bleibt der alte Stand heil.

const Canon := preload("res://core/canon.gd")

const FORMAT: int = 1
const MAX_BYTES: int = 32 * 1024 * 1024
const SLOTS: Array[String] = ["auto", "1", "2", "3", "4", "5"]

static var folder: String = "user://spielstaende"


static func path_of(slot: String) -> String:
	return folder.path_join("stand_%s.json" % slot)


## title: {farm, round, rounds}. Liefert leeren Text oder den Grund.
static func write(slot: String, title: Dictionary, content: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var target: String = path_of(slot)
	var file := FileAccess.open(target + ".neu", FileAccess.WRITE)
	if file == null:
		return "save_failed"
	var text: String = JSON.stringify({"format": FORMAT, "title": title, "date": Time.get_datetime_string_from_system(false, true).left(16), "match": content})
	var stored: bool = file.store_string(text)
	file.close()
	if not stored or DirAccess.rename_absolute(target + ".neu", target) != OK:
		return "save_failed"
	return ""


## Liefert {ok, reason, title, date, match}.
static func read(slot: String) -> Dictionary:
	var file := FileAccess.open(path_of(slot), FileAccess.READ)
	if file == null:
		return _bad("save_missing")
	if file.get_length() > MAX_BYTES:
		return _bad("save_broken")
	var parsed: Dictionary = Canon.parse(file.get_as_text())
	if not parsed["ok"] or typeof(parsed["value"]) != TYPE_DICTIONARY:
		return _bad("save_broken")
	var d: Dictionary = parsed["value"]
	if typeof(d.get("format")) != TYPE_INT or d["format"] != FORMAT:
		return _bad("save_format")
	var title: Variant = d.get("title")
	if typeof(title) != TYPE_DICTIONARY or typeof(title.get("farm")) != TYPE_STRING or typeof(title.get("round")) != TYPE_INT or typeof(title.get("rounds")) != TYPE_INT \
			or typeof(d.get("match")) != TYPE_DICTIONARY:
		return _bad("save_broken")
	return {"ok": true, "reason": "", "title": title, "date": str(d.get("date", "")), "match": d["match"]}


static func _bad(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "title": {}, "date": "", "match": {}}
