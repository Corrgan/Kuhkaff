extends RefCounted
## Fehlerbericht: eine Zip-Datei mit Protokoll, Zügen, Spielstand, Bild und Angaben zum Rechner. Verschickt wird nichts,
## die Datei bleibt liegen, bis jemand sie selbst weitergibt. Namen, Pfade und Adressen sind vorher heraus.

const Canon := preload("res://core/canon.gd")
const Privacy := preload("res://io/privacy.gd")
const Replay := preload("res://control/replay.gd")
const Session := preload("res://control/session.gd")

const RECORD_FORMAT: int = 1

static var folder: String = "user://berichte"


## Mitschnitt einer laufenden Partie ohne Spielernamen.
static func record_of(data: Dictionary, session: Session) -> Dictionary:
	var out: Dictionary = head_of(data, session)
	out["moves"] = session.log.duplicate(true)
	out["marks"] = session.marks.duplicate(true)
	out["end"] = {"moves": session.log.size(), "hash": Replay.hash_without_names(session.game.state)}
	return out


static func head_of(data: Dictionary, session: Session) -> Dictionary:
	var config: Dictionary = session.origin.duplicate(true)
	for i: int in (config.get("farms", []) as Array).size():
		config["farms"][i]["name"] = Privacy.PLAYER % (i + 1)
	return {"format": RECORD_FORMAT, "version": version(), "rules": session.game.FORMAT, "epoch": data["rules"]["id"], "data_hash": Canon.hash_of(data), "config": config}


## Spielstand wie beim Speichern, nur ohne Namen. saved: Match.to_data().
static func save_of(saved: Dictionary) -> Dictionary:
	var out: Dictionary = saved.duplicate(true)
	var state: Dictionary = out["session"]["state"]
	var old: Array = state["farms"].map(func(f: Dictionary) -> String: return f["name"])
	var new: Array = Privacy.players(old.size())
	out["session"]["state"] = Replay.rename(state, new)
	for i: int in (out["session"]["origin"].get("farms", []) as Array).size():
		out["session"]["origin"]["farms"][i]["name"] = new[i]
	for h: String in out["reports"]:
		Replay.rename_events(out["reports"][h].get("lines", []), old, new)
	return out


## Fassung samt Commit. Das Paket bringt build.json mit, aus den Quellen gestartet hilft Git.
static func version() -> String:
	var name: String = ProjectSettings.get_setting("application/config/version", "?")
	if FileAccess.file_exists("res://build.json"):
		return "%s (%s)" % [name, JSON.parse_string(FileAccess.get_file_as_string("res://build.json"))["commit"]]
	var head: String = _git("HEAD")
	var commit: String = _git(head.trim_prefix("ref: ")) if head.begins_with("ref: ") else head
	return "%s (%s, aus den Quellen)" % [name, commit.left(12) if commit != "" else "?"]


static func _git(file: String) -> String:
	var path: String = ProjectSettings.globalize_path("res://").path_join(".git").path_join(file)
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


static func info(window: Window, device: String, debug: bool) -> Array:
	var screen: int = window.current_screen
	var pads: Array = Input.get_connected_joypads().map(func(i: int) -> String: return Input.get_joy_name(i))
	return [["Spiel", version()], ["Debug-Modus", "an" if debug else "aus"], ["Godot", Engine.get_version_info()["string"]],
		["Betriebssystem", " ".join([OS.get_name(), OS.get_distribution_name(), OS.get_version()])], ["Prozessor", "%s, %d Kerne" % [OS.get_processor_name(), OS.get_processor_count()]],
		["Grafik", " ".join([RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])],
		["Grafiktreiber", " ".join(OS.get_video_adapter_driver_info())], ["Fenster", "%s, Vergrößerung %s" % [window.size, window.content_scale_factor]],
		["Bildschirm", "%s" % [DisplayServer.screen_get_size(screen)]], ["Eingabegerät", device], ["Controller", ", ".join(pads) if not pads.is_empty() else "keiner"],
		["Sprache", OS.get_locale()]]


## files: {Name: PackedByteArray}. Liefert {ok, reason, path}. Danach wird die Datei zurückgelesen: Bei voller Platte meldet das Packen allein keinen Fehler.
static func write(files: Dictionary) -> Dictionary:
	if not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_recursive_absolute(folder)
	var base: String = "kuhkaff-bericht-" + Time.get_datetime_string_from_system(false, true).replace(" ", "-").replace(":", "")
	var path: String = folder.path_join(base + ".zip")
	var n: int = 2
	while FileAccess.file_exists(path):
		path = folder.path_join("%s-%d.zip" % [base, n])
		n += 1
	# Erst probieren, ob sich dort überhaupt schreiben lässt. ZIPPacker sagt sonst nur „Fehler“.
	var probe := FileAccess.open(path, FileAccess.WRITE)
	if probe == null:
		return {"ok": false, "reason": "report_folder", "path": path}
	probe.close()
	var zip := ZIPPacker.new()
	var good: bool = zip.open(path) == OK
	for name: String in files:
		good = good and zip.start_file(name) == OK and zip.write_file(files[name]) == OK and zip.close_file() == OK
	good = zip.close() == OK and good
	if not good or not _reads_back(path, files):
		DirAccess.remove_absolute(path)
		return {"ok": false, "reason": "report_failed", "path": path}
	return {"ok": true, "reason": "", "path": path}


static func _reads_back(path: String, files: Dictionary) -> bool:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return false
	var good: bool = zip.get_files().size() == files.size()
	for name: String in files:
		good = good and zip.file_exists(name) and zip.read_file(name) == files[name]
	zip.close()
	return good
