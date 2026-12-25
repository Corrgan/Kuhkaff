extends RefCounted
## Liest „--name wert“ hinter dem „--“ der Befehlszeile.


static func parse(defaults: Dictionary) -> Dictionary:
	var out: Dictionary = defaults.duplicate()
	var list: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = 0
	while i < list.size():
		var name: String = list[i].trim_prefix("--")
		if not out.has(name):
			printerr("? --", name)
			return {}
		if typeof(out[name]) == TYPE_BOOL:
			out[name] = true
			i += 1
			continue
		if i + 1 >= list.size():
			printerr("? --", name)
			return {}
		out[name] = int(list[i + 1]) if typeof(out[name]) == TYPE_INT else list[i + 1]
		i += 2
	return out
