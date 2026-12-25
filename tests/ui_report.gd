extends SceneTree
## Fehlerbericht über die Oberfläche: F9 an jeder Stelle, Menü nur mit dem Controller, entpacken, nachspielen, keine Namen.
## Mit Bild (Xvfb) wird auch das Bildschirmfoto geprüft.
## Aufruf: godot --headless --path . --script res://tests/ui_report.gd

const Driver := preload("res://tests/ui_driver.gd")
const Main := preload("res://ui/main.tscn")
const Saves := preload("res://io/saves.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const Settings := preload("res://io/settings.gd")
const Replay := preload("res://control/replay.gd")
const Canon := preload("res://core/canon.gd")
const Match := preload("res://ui/match.gd")

const NAME: String = "Xaverius Quittenbaum"

var main: Control
var hand: Driver
var folder: String = "user://test_ui_bericht_%d" % OS.get_process_id()
var problems: Array = []


func _initialize() -> void:
	_go()


func ok(good: bool, what: String) -> void:
	if not good:
		problems.append(what)


func _go() -> void:
	Saves.folder = folder.path_join("staende")
	Journal.folder = folder.path_join("protokolle")
	Report.folder = folder.path_join("berichte")
	Settings.path = folder.path_join("einstellungen.json")
	main = Main.instantiate()
	root.add_child(main)
	hand = Driver.new(self, main, "pad")
	await hand.frames(5)

	# Ohne Partie: Bericht ohne Züge, danach wieder das Startbild.
	var files: Dictionary = await _report(true, "start")
	ok(not files.has("zuege.json") and files.has("info.txt") and files.has("protokoll.txt"), "Bericht ohne Partie: %s" % [files.keys()])
	ok(main.sheet_name == "start", "zurück zum Start, nicht %s" % main.sheet_name)

	# Debug-Modus an, Partie mit auffälligem Namen, bis in den Herbst.
	await hand.press("settings")
	await hand.press("debug")
	await hand.press("back")
	ok(Settings.debug, "Debug-Modus ist an")
	main.setup["seats"][0]["name"] = NAME
	main._dirty = true
	await hand.frames(2)
	await hand.press("go")
	await _until_free()
	ok(main.game.play.session.game.state["debug"], "Partie ist als Debug gekennzeichnet")
	await _check_game_report(await _report(true, "Hof"), "Hof")
	ok(main.sheet_name == "" and main.game.awake, "nach dem Bericht geht es weiter")
	await hand.perform({"type": "care", "cow": main.game.play.view(0)["me"]["cows"][0]["id"]})
	await hand.leave()
	await hand.menu()
	await _check_game_report(await _report(false, "Menü"), "Menü")
	ok(main.sheet_name == "menu", "zurück ins Menü, nicht %s" % main.sheet_name)
	await hand.press("continue")
	await hand.option("market", "buy")
	await _check_game_report(await _report(true, "Viehmarkt"), "Viehmarkt")
	ok(main.game.trade.visible, "Handelsfenster steht noch")
	await hand.press("trade_close")
	for i: int in 40:
		if main.game.bailiff.visible:
			break
		if main.sheet_name == "report":
			await hand.press("next")
		else:
			await hand.hold_end()
		if main.sheet_name != "report" and not main.game.bailiff.visible and main.game.play.actor() != main.game.viewer:
			await _until_free(false)
	ok(main.game.bailiff.visible, "beim Vogt angekommen")
	await _check_game_report(await _report(true, "Vogt"), "Vogt")
	ok(main.game.bailiff.visible, "der Vogt wartet noch")

	# Einblendung mit F3
	_key(KEY_F3)
	await hand.frames(20)
	var lines: String = "\n".join(main.overlay.lines())
	ok(main.overlay.visible and lines.contains("Debug-Partie") and lines.contains("Startwert"), "Einblendung: " + lines)

	# Ordner gesperrt: Meldung im Fenster, und es geht trotzdem weiter.
	FileAccess.set_unix_permissions(Report.folder, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	_key(KEY_F9)
	await _until("bug")
	await hand.press("bug_go")
	await hand.frames(3)
	ok(main.sheet_name == "bug" and main._message.contains("nichts schreiben"), "gesperrter Ordner: %s" % main._message)
	FileAccess.set_unix_permissions(Report.folder, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	await hand.press("bug_cancel")
	ok(main.game.bailiff.visible, "nach dem Abbruch zurück beim Vogt")

	# Absturz: Das nächste Mal fragt das Spiel nach.
	var lost: String = Journal.session
	main.queue_free()
	await hand.frames(3)
	FileAccess.open(Journal.folder.path_join(Journal.RUNNING % OS.get_process_id()), FileAccess.WRITE).store_string(lost)
	main = Main.instantiate()
	root.add_child(main)
	hand.main = main
	await hand.frames(5)
	ok(main.sheet_name == "crash", "Nachfrage nach dem Absturz, nicht %s" % main.sheet_name)
	await hand.press("crash_report")
	await _until("bug")
	files = await _write()
	ok(files.has("zuege.json"), "Bericht nach dem Absturz enthält die Züge")
	_replay(files, "Absturz")

	main.queue_free()
	await hand.frames(3)
	_clear(ProjectSettings.globalize_path(folder))
	problems.append_array([hand.trouble] if hand.trouble != "" else [])
	print("BESTANDEN" if problems.is_empty() else "FEHLGESCHLAGEN: " + "\n    ".join(problems))
	quit(0 if problems.is_empty() else 1)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = down
		root.push_input(k)


## Bericht über F9 oder über das Menü. Liefert den Inhalt der Datei.
func _report(by_key: bool, where: String) -> Dictionary:
	if by_key:
		_key(KEY_F9)
	else:
		await hand.press("bug")
	await _until("bug")
	ok(main.sheet_name == "bug", where + ": Fenster geht auf")
	ok(DisplayServer.get_name() == "headless" or main._bug["picture"] != null, where + ": Bild fehlt")
	main._bug_note = "%s klemmt" % NAME
	return await _write()


func _write() -> Dictionary:
	await hand.press("bug_go")
	await _until("bug_done")
	var files: Dictionary = {}
	var zip := ZIPReader.new()
	if zip.open(main._bug_path) == OK:
		for name: String in zip.get_files():
			files[name] = zip.read_file(name)
		zip.close()
	await hand.press("bug_close")
	await hand.frames(3)
	return files


func _check_game_report(files: Dictionary, where: String) -> void:
	ok(["info.txt", "protokoll.txt", "zuege.json", "spielstand.json"].all(func(n: String) -> bool: return files.has(n)), "%s: Dateien %s" % [where, files.keys()])
	ok(DisplayServer.get_name() == "headless" or files.has("bild.png"), where + ": bild.png fehlt")
	for name: String in files:
		if name != "bild.png":
			var text: String = files[name].get_string_from_utf8()
			ok(not text.containsn("Quittenbaum") and not text.contains(OS.get_environment("HOME")), "%s: Persönliches in %s" % [where, name])
	_replay(files, where)
	var saved: Dictionary = Match.from_data(main.data, Canon.parse(files["spielstand.json"].get_string_from_utf8())["value"])
	ok(saved["ok"], "%s: Spielstand lädt: %s" % [where, saved["reason"]])
	var yard: Control = main.game.yard
	ok(yard._name(NAME) == NAME, where + ": Der echte Name steht wieder auf dem Schirm")
	yard.plain = true
	ok(yard._name("Hof %s" % NAME) == "Hof Spieler 1", where + ": Für das Bild steht der Ersatzname da")
	yard.plain = false


func _replay(files: Dictionary, where: String) -> void:
	if not files.has("zuege.json"):
		return ok(false, where + ": zuege.json fehlt")
	var got: Dictionary = Replay.run(main.data, Canon.parse(files["zuege.json"].get_string_from_utf8())["value"])
	ok(got["ok"], "%s: Nachspielen %s" % [where, got["reason"]])
	if main.game != null:
		ok(got["got"] == Replay.hash_without_names(main.game.play.session.game.state), where + ": anderer Prüfwert")


func _until(sheet: String) -> void:
	for i: int in 600:
		if main.sheet_name == sheet:
			break
		await process_frame
	await hand.frames(3)


func _until_free(reports: bool = true) -> void:
	for i: int in 3000:
		if main.sheet_name == "report":
			if not reports:
				break
			await hand.press("next")
		elif main.sheet_name == "" and main.game.play.actor() == main.game.viewer and main.game.awake and not main.game._dirty:
			break
		await process_frame
	await hand.frames(3)


func _clear(path: String) -> void:
	for dir: String in DirAccess.get_directories_at(path):
		_clear(path.path_join(dir))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
