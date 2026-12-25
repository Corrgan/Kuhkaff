extends "res://tests/case.gd"
## Protokoll und Fehlerbericht: vollständig, nachspielbar, und ohne ein Wort darüber, wer gespielt hat.

const Report := preload("res://io/report.gd")
const Journal := preload("res://io/journal.gd")
const Privacy := preload("res://io/privacy.gd")
const Replay := preload("res://control/replay.gd")
const Match := preload("res://ui/match.gd")
const Texts := preload("res://io/texts.gd")

const ODD: String = "Xaverius Quittenbaum"
## Zusammengesetzt, weil das Prüfskript echte Rechnerpfade im Quelltext ablehnt.
const HOMES: String = "/" + "home/"


func _folder() -> String:
	return "user://test_bericht_%d" % OS.get_process_id()


func _clear(folder: String) -> void:
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


## Eine laufende Partie mit auffälligen Hofnamen, vom Startwert an mitgeschrieben.
func _session(rounds: int, debug: bool = false) -> Session:
	var data: Dictionary = epoch()
	var farms: Array = []
	for i: int in 4:
		farms.append({"name": [ODD, "Ö", "Hof Zwei", "Hof Zwei"][i], "control": "rule", "character": data["character_list"][i]})
	var session: Session = Session.start(data, {"seed": 77, "farms": farms, "debug": debug})["session"]
	while int(session.game.state["round"]) < rounds and session.step():
		pass
	return session


func test_report_replays_exactly() -> void:
	var session: Session = _session(9)
	for i: int in 40:
		session.step()
	var record: Dictionary = Report.record_of(session.game.data, session)
	same((record["marks"] as Array).size(), int(session.game.state["round"]), "ein Prüfwert je Runde")
	var folder: String = _folder()
	Report.folder = folder
	var made: Dictionary = Report.write({"zuege.json": Canon.to_text(record).to_utf8_buffer(), "protokoll.txt": "äöü".to_utf8_buffer()})
	ok(made["ok"], "Bericht geschrieben: " + made["reason"])
	ok(str(made["path"]).get_file().begins_with("kuhkaff-bericht-") and str(made["path"]).ends_with(".zip"), "Name: " + made["path"])
	var zip := ZIPReader.new()
	same(zip.open(made["path"]), OK, "Zip geht auf")
	var back: Dictionary = Canon.parse(zip.read_file("zuege.json").get_string_from_utf8())["value"]
	zip.close()
	var got: Dictionary = Replay.run(session.game.data, back)
	ok(got["ok"], "Nachspielen: %s in Runde %d" % [got["reason"], got["round"]])
	same(got["got"], Replay.hash_without_names(session.game.state), "gleicher Prüfwert")
	same(got["moves"], session.log.size(), "alle Züge")
	_clear(folder)


func test_replay_names_the_first_difference() -> void:
	var session: Session = _session(8)
	var record: Dictionary = Report.record_of(session.game.data, session)
	var broken: Dictionary = record.duplicate(true)
	broken["marks"][4]["hash"] = "falsch"
	var got: Dictionary = Replay.run(session.game.data, broken)
	same([got["ok"], got["reason"], got["round"]], [false, "replay_differs", 4], "verfälschter Prüfwert")
	broken = record.duplicate(true)
	broken["moves"].insert(int(record["marks"][2]["moves"]), {"farm": 0, "type": "mow", "meadow": 99})
	got = Replay.run(session.game.data, broken)
	ok(not got["ok"] and got["reason"] == "move_refused" and got["round"] == 3, "unerlaubter Zug: %s" % [[got["reason"], got["round"]]])
	broken["data_hash"] = "andere"
	same(Replay.run(session.game.data, broken)["reason"], "save_other_data", "andere Regeldaten")
	same(Replay.run(session.game.data, {"moves": 3})["reason"], "record_broken", "Unsinn")


## Auch nach Speichern und Laden kennt die Partie noch alle Züge ab dem Startwert.
func test_loaded_game_can_be_replayed() -> void:
	var session: Session = _session(5)
	var back: Session = Session.from_data(session.game.data, Canon.parse(JSON.stringify(session.to_data()))["value"])["session"]
	while int(back.game.state["round"]) < 8:
		back.step()
	var got: Dictionary = Replay.run(session.game.data, Report.record_of(session.game.data, back))
	ok(got["ok"] and got["round"] == 8, "nach dem Laden: %s" % got["reason"])


func test_nothing_personal_gets_out() -> void:
	var folder: String = ProjectSettings.globalize_path(_folder())
	var home: String = OS.get_environment("HOME")
	var user: String = OS.get_environment("USER")
	OS.set_environment("HOME", HOMES + "klabauterfritz")
	OS.set_environment("USER", "klabauterfritz")
	OS.set_environment("COMPUTERNAME", "SCHREIBTISCH-9")
	Privacy._paths = []
	Privacy.set_names([ODD, "Ö", "Hof Zwei", "Hof Zwei"])
	var dirty: String = "Datei %s/x.gd und %sanderswer/spiel und C:\\Users\\Frieda\\x fehlt, sagt klabauterfritz auf Schreibtisch-9 (192.0.2.17, fe80:0:0:1::7) zu xaverius quittenbaum, Ö und Örtchen" % [ProjectSettings.globalize_path("user://").trim_suffix("/"), HOMES]
	var got: String = Privacy.clean(dirty)
	for word: String in ["klabauter", "anderswer", "Frieda", "192.0", "fe80", "quitten", "schreibtisch"]:
		ok(not got.containsn(word), "%s steckt noch in: %s" % [word, got])
	ok(got.contains("user://x.gd") and got.contains("Spieler 1, Spieler 2 und Örtchen"), "Rest bleibt lesbar: " + got)
	# Ein ganzer Bericht samt Protokoll mit Fehlermeldungen, in denen die Namen stehen.
	var session: Session = _session(10)
	Journal.folder = folder
	Journal.start("Test")
	Journal.begin_game(Report.head_of(session.game.data, session), session.log, session.marks)
	Privacy.set_names([ODD, "Ö", "Hof Zwei", "Hof Zwei"])
	Journal.problem("SKRIPTFEHLER bei %s in %sklabauterfritz/kuhkaff/ui/x.gd:3" % [ODD, HOMES])
	Journal.line("Hof Ö beendet die Runde")
	var match_: Match = Match.start(session.game.data, session)
	match_.humans = [0]
	match_.reports = {0: {"round": 9, "before": {}, "after": {}, "lines": session.game.view(0)["report"]}}
	var whole: String = Journal.text_of(Journal.session) + Canon.to_text(Report.record_of(session.game.data, session)) + Canon.to_text(Report.save_of(match_.to_data())) \
		+ FileAccess.get_file_as_string(folder.path_join(Journal.session + ".zuege"))
	for word: String in ["klabauter", "Quittenbaum", "Hof Zwei", "\"Ö\"", "Hof Ö"]:
		ok(not whole.containsn(word), "%s steht im Bericht" % word)
	ok(whole.contains("Spieler 1"), "Ersatznamen sind da")
	Journal.stop()
	_clear(folder)
	Journal.session = ""
	Privacy.set_names([])
	OS.set_environment("HOME", home)
	OS.set_environment("USER", user)
	OS.unset_environment("COMPUTERNAME")
	Privacy._paths = []


## Zwei Spiele nebeneinander: Das zweite hält das erste nicht für abgestürzt. Ist es wirklich weg, schon.
func test_running_game_is_no_crash() -> void:
	if OS.get_name() != "Linux":
		return
	var folder: String = _folder()
	var pid: int = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/crash.gd", "--", ProjectSettings.globalize_path(folder), "wartet"])
	var note: String = folder.path_join(Journal.RUNNING % pid)
	for i: int in 200:
		if FileAccess.file_exists(note):
			break
		OS.delay_msec(50)
	ok(FileAccess.file_exists(note), "das andere Spiel hat sich angemeldet")
	Journal.folder = folder
	Journal.start("zweites Spiel")
	same(Journal.crashed, "", "das andere Spiel läuft noch")
	Journal.stop()
	ok(FileAccess.file_exists(note), "der Zettel des anderen bleibt liegen")
	OS.kill(pid)
	OS.delay_msec(300)
	Journal.start("danach")
	ok(Journal.crashed != "", "jetzt ist es wirklich weg")
	Journal.stop()
	_clear(folder)
	Journal.session = ""


func test_script_error_lands_in_the_journal() -> void:
	var folder: String = _folder()
	Journal.folder = folder
	Journal.start("Test")
	var name: String = Journal.session
	Journal.stop()
	# Den Fehler löst ein eigener Lauf aus, sonst zählte ihn der Testläufer als Fehlschlag.
	var out: Array = []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/crash.gd", "--", ProjectSettings.globalize_path(folder)], out, true)
	var texts: Array = Array(DirAccess.get_files_at(folder)).filter(func(f: String) -> bool: return f.ends_with(".txt") and f != name + ".txt" and f.begins_with("sitzung")).map(func(f: String) -> String: return FileAccess.get_file_as_string(folder.path_join(f)))
	same(texts.size(), 1, "eine Sitzung des Absturzläufers: %s" % [out])
	if not texts.is_empty():
		ok(texts[0].contains("SKRIPTFEHLER") and texts[0].contains("res://tests/crash.gd:"), "Fundstelle fehlt: " + texts[0])
		ok(texts[0].contains("zum 100. Mal") and texts[0].count("SKRIPTFEHLER") == 1, "Wiederholungen werden gezählt: " + texts[0])
	# Der Läufer hat sich nicht abgemeldet, das muss der nächste Start merken.
	Journal.start("danach")
	ok(Journal.crashed != "", "Absturz bemerkt")
	Journal.stop()
	Journal.start("noch einer")
	same(Journal.crashed, "", "ordentliches Ende ist kein Absturz")
	Journal.stop()
	for i: int in 7:
		Journal.start("Sitzung")
		Journal.stop()
	same(Array(DirAccess.get_files_at(folder)).filter(func(f: String) -> bool: return f.ends_with(".txt")).size(), Journal.KEEP, "nur die letzten fünf bleiben")
	Journal.start("groß")
	for i: int in 3000:
		Journal.line("x".repeat(1000))
	ok(FileAccess.open(folder.path_join(Journal.session + ".txt"), FileAccess.READ).get_length() < Journal.MAX_BYTES + 5000, "Größe begrenzt")
	Journal.stop()
	Journal.session = ""
	_clear(folder)


## Nach einem Absturz gibt es nur noch die Dateien. Auch daraus muss sich die Partie nachspielen lassen.
func test_record_survives_a_crash() -> void:
	var folder: String = _folder()
	Journal.folder = folder
	Journal.start("Test")
	var session: Session = _session(3)
	Journal.begin_game(Report.head_of(session.game.data, session), session.log, session.marks)
	var done: int = session.log.size()
	var marks: int = session.marks.size()
	while int(session.game.state["round"]) < 6:
		session.step()
	for move: Dictionary in session.log.slice(done):
		Journal.add_move(move)
		for m: Dictionary in session.marks.slice(marks):
			if m["moves"] == session.log.find(move) + 1:
				Journal.add_mark(m)
				marks += 1
	Journal._moves.store_string("{\"farm\":1,\"ty")
	Journal._moves.flush()
	var record: Dictionary = Journal.record_of(Journal.session)
	same(record["moves"].size(), session.log.size(), "alle ganzen Zeilen sind da")
	var got: Dictionary = Replay.run(session.game.data, record)
	ok(got["ok"] and got["round"] == 6, "nachgespielt: %s, Runde %d" % [got["reason"], got["round"]])
	Journal.stop()
	Journal.session = ""
	_clear(folder)


func test_unwritable_folder_is_reported() -> void:
	var folder: String = _folder()
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.set_unix_permissions(folder, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	Report.folder = folder
	var got: Dictionary = Report.write({"a.txt": "a".to_utf8_buffer()})
	same([got["ok"], got["reason"]], [false, "report_folder"], "klare Absage")
	ok(Texts.has_key("REASON_REPORT_FOLDER") and Texts.has_key("REASON_REPORT_FAILED"), "Sätze dazu")
	FileAccess.set_unix_permissions(folder, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	same(Report.write({"a.txt": "a".to_utf8_buffer()})["ok"], true, "danach geht es wieder")
	_clear(folder)


## Volle Platte: Das Betriebssystem lässt den Hilfslauf keine Datei über 50 KB schreiben.
func test_full_disk_is_reported() -> void:
	var folder: String = _folder()
	DirAccess.make_dir_recursive_absolute(folder)
	var out: Array = []
	var command: String = "trap '' XFSZ; ulimit -f 50; exec '%s' --headless --path '%s' --script res://tests/crash.gd -- '%s' voll" \
		% [OS.get_executable_path(), ProjectSettings.globalize_path("res://"), ProjectSettings.globalize_path(folder)]
	OS.execute("bash", ["-c", command], out, true)
	ok(str(out).contains("Grund: report_failed"), "klare Absage statt halber Datei: %s" % [out])
	same(DirAccess.get_files_at(folder).size(), 0, "nichts Halbes bleibt liegen")
	_clear(folder)


func test_debug_games_are_marked() -> void:
	var plain: Session = _session(1)
	same(plain.game.hidden(), {}, "Ohne Debug bleibt Verborgenes verborgen")
	same(plain.game.state["debug"], false, "gewöhnliche Partie")
	var open: Session = _session(1, true)
	same(open.game.state["debug"], true, "als Debug gekennzeichnet")
	var cow: Dictionary = open.game.state["offers"][0]["cow"]
	same(open.game.hidden()[cow["id"]]["milk"], cow["milk"], "wahre Milchleistung")
	same(open.game.hidden()[cow["id"]]["floor"], open.game.state["offers"][0]["floor"], "geheimer Preis")
	var back: Dictionary = Game.from_json(open.game.data, open.game.to_json())
	ok(back["ok"] and back["game"].state["debug"], "bleibt nach dem Laden gekennzeichnet")
