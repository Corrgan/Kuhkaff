extends SceneTree
## Spielt die Partie aus einem Fehlerbericht nach, vergleicht den Prüfwert je Runde und nennt die erste Abweichung.
## Aufruf: godot --headless --path . --script res://tools/replay.gd -- bericht.zip      (oder zuege.json)
## Rückgabewert 0 = alles gleich, 1 = Abweichung, 2 = Datei nicht lesbar.

const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Canon := preload("res://core/canon.gd")
const Replay := preload("res://control/replay.gd")


func _init() -> void:
	quit(_run())


func _run() -> int:
	var loaded: Dictionary = Loader.load_epoch("res://data/lehnszeit")
	Texts.setup(loaded["texts"])
	var list: PackedStringArray = OS.get_cmdline_user_args()
	var text: String = _read(list[0]) if list.size() == 1 else ""
	var parsed: Dictionary = Canon.parse(text) if text != "" else {"ok": false}
	if not parsed["ok"] or typeof(parsed["value"]) != TYPE_DICTIONARY:
		printerr(Texts.say("REPLAY_UNREADABLE"))
		return 2
	var record: Dictionary = parsed["value"]
	print(Texts.say("REPLAY_HEAD", {"version": str(record.get("version", "?")), "n": (record.get("moves", []) as Array).size(), "marks": (record.get("marks", []) as Array).size()}))
	var got: Dictionary = Replay.run(loaded["data"], record)
	if got["ok"]:
		print(Texts.say("REPLAY_SAME", {"round": int(got["round"]) + 1, "hash": got["got"]}))
		return 0
	if got["game"] == null:
		printerr(Texts.reason(got["reason"]))
		return 2
	print(Texts.say("REPLAY_REFUSED" if got["reason"] == "move_refused" else "REPLAY_DIFFERS", {"round": int(got["round"]) + 1, "n": got["moves"], "want": str(got["want"]), "got": got["got"]}))
	return 1


func _read(path: String) -> String:
	if path.get_extension().to_lower() != "zip":
		return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var zip := ZIPReader.new()
	if zip.open(path) != OK or not zip.file_exists("zuege.json"):
		return ""
	return zip.read_file("zuege.json").get_string_from_utf8()
