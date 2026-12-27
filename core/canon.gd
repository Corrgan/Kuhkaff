extends RefCounted
## Einheitliche JSON-Form: sortierte Schlüssel, nur Ganzzahlen. Grundlage für Speichern und Prüfwert.


static func to_text(value: Variant) -> String:
	return JSON.stringify(value, "", true)


static func hash_of(value: Variant) -> String:
	return to_text(value).sha256_text()


## Godot liest jede JSON-Zahl als Kommazahl. Hier werden daraus wieder Ganzzahlen.
## Echte Kommazahlen landen mit ihrem Pfad in bad.
static func normalize(value: Variant, bad: Array, path: String = "") -> Variant:
	match typeof(value):
		TYPE_FLOAT:
			var f: float = value
			if f != floorf(f) or absf(f) > 9007199254740991.0:
				bad.append(path)
				return 0
			return int(f)
		TYPE_ARRAY:
			var list: Array = []
			for i: int in (value as Array).size():
				list.append(normalize(value[i], bad, "%s[%d]" % [path, i]))
			return list
		TYPE_DICTIONARY:
			var dict: Dictionary = {}
			for key: Variant in value:
				dict[key] = normalize(value[key], bad, "%s.%s" % [path, key])
			return dict
	return value


## Liefert {ok, value, error}.
static func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "value": null, "error": {"key": "DATA_ERR_JSON", "args": {"line": json.get_error_line() + 1, "detail": json.get_error_message()}}}
	var bad: Array = []
	var value: Variant = normalize(json.data, bad)
	if not bad.is_empty():
		return {"ok": false, "value": null, "error": {"key": "DATA_ERR_FRACTION", "args": {"path": bad[0]}}}
	return {"ok": true, "value": value, "error": {}}
