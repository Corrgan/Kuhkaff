extends SceneTree
## Schreibt die Lizenztexte von Godot und seinen Bestandteilen nach out/paket/GODOT-LIZENZEN.txt. Sie müssen jedem Paket beiliegen.


func _init() -> void:
	var out: PackedStringArray = ["Kuhkaff läuft mit Godot Engine %s." % Engine.get_version_info()["string"], "", Engine.get_license_text(), "", "=== Bestandteile ==="]
	for part: Dictionary in Engine.get_copyright_info():
		out.append("\n" + str(part["name"]))
		for p: Dictionary in part["parts"]:
			for owner: String in p["copyright"]:
				out.append("  © " + owner)
			out.append("  Lizenz: " + str(p["license"]))
	var texts: Dictionary = Engine.get_license_info()
	for name: String in texts:
		out.append("\n=== %s ===\n\n%s" % [name, texts[name]])
	var file := FileAccess.open("res://out/paket/GODOT-LIZENZEN.txt", FileAccess.WRITE)
	quit(0 if file != null and file.store_string("\n".join(out) + "\n") else 1)
