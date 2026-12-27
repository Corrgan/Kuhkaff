extends "res://tests/case.gd"
## Töne: Jede Datei wird im Spiel gerufen und steht in QUELLEN.md, jede genannte Fassung gibt es. Nur die Aufnahmen
## wechseln die Tonhöhe.

const Sound := preload("res://ui/sound.gd")

const FOLDER: String = "res://assets/audio"


func test_every_sound_is_used_and_has_a_source() -> void:
	# Alle Namen in Anführungszeichen, die die Bedienung nennt. Die Liste der Fassungen selbst zählt nicht.
	var said: Dictionary = {}
	var find := RegEx.create_from_string("\"([a-z0-9_]+)\"")
	var table := RegEx.create_from_string("(?ms)^const VARIANTS: Dictionary = \\{.*?^\\}$")
	for folder: String in ["res://ui", "res://ui/pages"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd"):
				for hit: RegExMatch in find.search_all(table.sub(FileAccess.get_file_as_string(folder + "/" + file), "")):
					said[hit.get_string(1)] = true
	var reached: Dictionary = {}
	for name: String in said:
		reached[name] = true
		for version: String in Sound.VARIANTS.get(name, []):
			reached[version] = true
	for name: String in Sound.VARIANTS:
		var versions: Array = Sound.VARIANTS[name]
		ok(said.has(name), "Fassungen, die niemand ruft: " + name)
		ok(versions.size() >= 2, "nur eine Fassung: " + name)
		for version: String in versions:
			ok(versions.count(version) == 1, "%s steht doppelt bei %s" % [version, name])
			ok(FileAccess.file_exists("%s/%s.wav" % [FOLDER, version]), "Tondatei fehlt: " + version)
	var sources: String = FileAccess.get_file_as_string(FOLDER + "/QUELLEN.md")
	var files: int = 0
	for file: String in DirAccess.get_files_at(FOLDER):
		if file.get_extension() in ["wav", "ogg"]:
			files += 1
			var name: String = file.get_basename()
			ok(reached.has(name), "Tondatei, die nie erklingt: " + file)
			ok(RegEx.create_from_string("(?<![a-z0-9_])%s(?![a-z0-9_])" % name).search(sources) != null, "ohne Quelle in QUELLEN.md: " + file)
	ok(files > 50, "Tondateien gefunden: %d" % files)


## Startet den Ton und gibt den Spieler zurück, der ihn bekommen hat. Die Sperre gegen schnelle Wiederholung zählt hier nicht.
func _started(name: String) -> AudioStreamPlayer:
	Sound._last = {}
	Sound._start(name)
	return Sound._players[-1]


func test_only_recordings_change_pitch() -> void:
	var before: Array = [Sound.enabled, Sound.volume]
	var host := Node.new()
	Sound.setup(host)
	Sound.enabled = true
	Sound.volume = 8
	Sound._pitch_turns = {}
	Sound._turns = {}
	# Was in QUELLEN.md unter den Aufnahmen steht, ohne die Schleife, und nichts sonst.
	var recorded: Dictionary = {}
	var part: String = FileAccess.get_file_as_string(FOLDER + "/QUELLEN.md").get_slice("## 2.", 0)
	for hit: RegExMatch in RegEx.create_from_string("(?m)^\\| ([a-z0-9_]+)\\.wav \\|").search_all(part):
		recorded[hit.get_string(1)] = true
	var listed: Array = Sound.PITCHED.keys()
	listed.sort()
	var documented: Array = recorded.keys()
	documented.sort()
	same(listed, documented, "Tonhöhe wechselt genau bei den Aufnahmen")
	for file: String in Sound.PITCHED:
		ok(FileAccess.file_exists("%s/%s.wav" % [FOLDER, file]), "Tondatei fehlt: " + file)
	# Jeder Ton so, wie das Spiel ihn ruft: die Namen mit Fassungen, die Reihen aus Kuhstall und Hühnerstall, die einzelnen.
	var rows: Array = [["kuh_1", "kuh_2", "kuh_3"], ["huhn", "huhn_2"], ["hahn_1"], ["hahn_2"], ["amboss"]]
	for name: String in Sound.VARIANTS:
		if Sound.PITCHED.has(Sound.VARIANTS[name][0]):
			rows.append([name])
	var played: Dictionary = {}
	for row: Array in rows:
		Sound._pitch_turns = {}
		Sound._turns = {}
		var last: float = 0.0
		var heights: Dictionary = {}
		for i: int in 4 * Sound.PITCH_STEPS.size():
			var player: AudioStreamPlayer = _started(row[i % row.size()])
			var file: String = player.stream.resource_path.get_file().get_basename()
			var got: float = player.pitch_scale
			ok(Sound.PITCHED.has(file) and absf(got - 1.0) <= float(Sound.PITCHED.get(file, 0.0)) + 0.0001, "%s außer der Grenze: %f" % [file, got])
			ok(not is_equal_approx(got, last), "%s zweimal hintereinander gleich hoch: %f" % [row[0], got])
			last = got
			played[file] = true
			if not heights.has(file):
				heights[file] = {}
			heights[file][snappedf(got, 0.0001)] = true
		for file: String in heights:
			ok(heights[file].size() >= 4, "%s nur in %d Tonhöhen" % [file, heights[file].size()])
	for file: String in Sound.PITCHED:
		ok(played.has(file), "nie abgespielt: " + file)
	# Alle Spieler waren verstimmt, danach stehen sie für berechnete Töne wieder auf 1.0.
	for i: int in Sound.PLAYERS:
		_started("kuh_1")
		_started("tuer_holz")
	for i: int in Sound.PLAYERS:
		Sound._players[i].pitch_scale = 1.03
	for name: String in ["menue_waehlen", "muenze_auf", "korb", "truhe", "holz", "maeh", "knall", "feierabendglocke", "stufe_auf"]:
		same(_started(name).pitch_scale, 1.0, "Tonhöhe von " + name)
	Sound.enabled = before[0]
	Sound.volume = before[1]
	Sound.heard.clear()
	Sound._last = {}
	Sound._pitch_turns = {}
	Sound._turns = {}
	Sound._players = []
	Sound._host = null
	host.free()
