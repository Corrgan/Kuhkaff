extends RefCounted
## Liest Epochendaten von der Platte. Nur JSON – nie .tres, .pck oder Skripte aus fremder Hand.

const Canon := preload("res://core/canon.gd")
const Schema := preload("res://core/schema.gd")

const PARTS: Array[String] = ["rules", "names", "goods", "crops", "species", "breeds", "quirks", "traders", "weather", "characters", "answers", "talents", "hof", "suitors", "sidelines", "traits", "tools", "buildings", "conditions", "contracts"]
const MAX_BYTES: int = 4 * 1024 * 1024


## Lädt den Grundordner und legt Mod-Ordner der Reihe nach darüber.
## In Listen ersetzt ein Eintrag den mit gleicher id oder kommt hinzu; in rules und names zählt jedes Feld einzeln.
## Liefert {ok, data, errors, texts}; texts sind zusätzliche Anzeigetexte aus locale_de.json der Mods.
static func load_epoch(folder: String, mods: Array = []) -> Dictionary:
	var errors: Array = []
	var raw: Dictionary = {}
	var texts: Dictionary = {}
	for part: String in PARTS:
		var value: Variant = _read(folder.path_join(part + ".json"), errors)
		if value != null:
			raw[part] = value
	for mod: String in mods:
		for part: String in PARTS:
			var path: String = mod.path_join(part + ".json")
			if FileAccess.file_exists(path):
				var value: Variant = _read(path, errors)
				if value != null and raw.has(part):
					raw[part] = _merged(raw[part], value)
		var text_path: String = mod.path_join("locale_de.json")
		if FileAccess.file_exists(text_path):
			var extra: Variant = _read(text_path, errors)
			if typeof(extra) == TYPE_DICTIONARY:
				for key: String in extra:
					texts[key] = str(extra[key])
	if errors.is_empty():
		errors = Schema.check(raw)
	if not errors.is_empty():
		return {"ok": false, "data": {}, "errors": errors, "texts": {}}
	return {"ok": true, "data": Schema.assemble(raw), "errors": [], "texts": texts}


static func _read(path: String, errors: Array) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		errors.append({"key": "DATA_ERR_FILE", "args": {"path": path.get_file()}})
		return null
	var parsed: Dictionary = Canon.parse(file.get_as_text())
	if not parsed["ok"]:
		var e: Dictionary = parsed["error"]
		e["args"]["file"] = path.get_file()
		errors.append(e)
		return null
	return parsed["value"]


static func _merged(base: Variant, extra: Variant) -> Variant:
	if typeof(base) == TYPE_ARRAY and typeof(extra) == TYPE_ARRAY:
		var out: Array = base.duplicate(true)
		for item: Variant in extra:
			var at: int = -1
			for i: int in out.size():
				if typeof(item) == TYPE_DICTIONARY and typeof(out[i]) == TYPE_DICTIONARY and item.has("id") and typeof(item.get("id")) == typeof(out[i].get("id")) and item.get("id") == out[i].get("id"):
					at = i
			if at < 0:
				out.append(item)
			else:
				out[at] = _merged(out[at], item)
		return out
	if typeof(base) == TYPE_DICTIONARY and typeof(extra) == TYPE_DICTIONARY:
		var dict: Dictionary = base.duplicate(true)
		for key: Variant in extra:
			var nested: bool = typeof(dict.get(key)) == TYPE_DICTIONARY and typeof(extra[key]) == TYPE_DICTIONARY
			dict[key] = _merged(dict[key], extra[key]) if nested else extra[key]
		return dict
	return extra
