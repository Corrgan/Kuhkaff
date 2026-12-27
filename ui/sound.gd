extends RefCounted
## Die einzige Stelle für Töne. Ereignisse, Laute am Gebäude und in Menüs, dazu eine Schleife im Hintergrund.
## Woher die Dateien stammen, steht in assets/audio/QUELLEN.md.

const FOLDER: String = "res://assets/audio/"
## Lautstärke in Stufen von 0 bis FULL.
const FULL: int = 10
## Derselbe Ton nicht zweimal in diesem Abstand: viele gleiche Handgriffe klingen wie einer.
const AGAIN_MSEC: int = 150
const PLAYERS: int = 6
## Kommen im selben Bild mehrere Menütöne, gewinnt der höchste.
const RANK: Dictionary = {"menue_waehlen": 0, "menue_bestaetigen": 1, "menue_zurueck": 2, "menue_geht_nicht": 4}
## Was öfter zu hören ist, hat mehrere Fassungen. Sie kommen reihum, also nie zweimal hintereinander dieselbe, und ohne
## Zufall: Der gehört der Partie. Gerufen wird immer der Name links.
const VARIANTS: Dictionary = {
	"tuer_holz": ["tuer_holz", "tuer_knarren", "tuer_schlag", "tuer_riegel"],
	"tor": ["tor_1", "tor_2"],
	"amboss_klick": ["amboss_klick_1", "amboss_klick_2"],
	"truhe": ["truhe_1", "truhe_2"],
	"holz": ["holz_1", "holz_2"],
	"menue_waehlen": ["menue_waehlen", "menue_waehlen_2", "menue_waehlen_3"],
	"menue_bestaetigen": ["menue_bestaetigen", "menue_bestaetigen_2", "menue_bestaetigen_3"],
	"muenze_auf": ["muenze_auf", "muenze_auf_2", "muenze_auf_3"],
	"mist_forke": ["mist_forke", "mist_forke_2", "mist_forke_3"],
	"sense": ["sense", "sense_2", "sense_3"],
	"korb": ["korb", "korb_2"],
	"maeh": ["maeh_1", "maeh_2", "maeh_3"],
	"maeh_genervt": ["maeh_genervt_1", "maeh_genervt_2"],
	"maeh_wuetend": ["maeh_wuetend_1", "maeh_wuetend_2"],
}

## Die CC0-Aufnahmen (QUELLEN.md, Abschnitt 1) kommen jedes Mal etwas höher oder tiefer. Berechnete Töne und die
## Schleifen bleiben, wie sie sind. Die Weite ist der größte Abstand zur Tonhöhe der Aufnahme.
const PITCH_WIDE: float = 0.04
## Metall klingt schnell verstimmt.
const PITCH_NARROW: float = 0.02
const PITCHED: Dictionary = {
	"kuh_1": PITCH_WIDE, "kuh_2": PITCH_WIDE, "kuh_3": PITCH_WIDE, "hahn_1": PITCH_WIDE, "hahn_2": PITCH_WIDE,
	"huhn": PITCH_WIDE, "huhn_2": PITCH_WIDE,
	"tuer_holz": PITCH_WIDE, "tuer_knarren": PITCH_WIDE, "tuer_schlag": PITCH_WIDE, "tuer_riegel": PITCH_WIDE,
	"tor_1": PITCH_WIDE, "tor_2": PITCH_WIDE,
	"mist_forke": PITCH_WIDE, "mist_forke_2": PITCH_WIDE, "mist_forke_3": PITCH_WIDE,
	"sense": PITCH_WIDE, "sense_2": PITCH_WIDE, "sense_3": PITCH_WIDE,
	"amboss": PITCH_NARROW, "amboss_klick_1": PITCH_NARROW, "amboss_klick_2": PITCH_NARROW,
}
## Anteile der Weite, je Ton reihum: beginnt beim Original, nie zweimal hintereinander derselbe Wert. Sieben Werte, damit
## die Reihe nicht im Gleichtakt mit zwei, drei oder vier Fassungen läuft.
const PITCH_STEPS: Array = [0.0, 1.0, -0.75, 0.5, -1.0, 0.75, -0.5]

static var enabled: bool = true
static var volume: int = 8
## Was zu hören war, die letzten hundert Namen. Für die Tests.
static var heard: Array[String] = []
static var _host: Node
static var _players: Array[AudioStreamPlayer] = []
static var _loop: AudioStreamPlayer
static var _loop_name: String = ""
static var _menu: String = ""
static var _last: Dictionary = {}
static var _turns: Dictionary = {}
static var _pitch_turns: Dictionary = {}


static func setup(host: Node) -> void:
	_host = host
	_players = []
	for i: int in PLAYERS:
		_players.append(AudioStreamPlayer.new())
		host.add_child(_players[i])
	_loop = AudioStreamPlayer.new()
	host.add_child(_loop)
	_loop_name = ""
	_menu = ""
	_last = {}


static func silent() -> bool:
	return not enabled or volume <= 0 or not is_instance_valid(_host)


## after: erst so viele Sekunden später, etwa die Kuh nach dem Handschlag.
static func play(name: String, after: float = 0.0) -> void:
	# Ein Ereignis sagt mehr als der Klick, der es ausgelöst hat.
	_menu = ""
	if silent():
		return
	if after > 0.0:
		_host.get_tree().create_timer(after).timeout.connect(_start.bind(name))
	else:
		_start(name)


## Menüton. Er kommt erst am Ende des Bilds und nur, wenn kein Ereignis zu hören war.
static func menu(name: String) -> void:
	if silent() or (_menu != "" and int(RANK.get(_menu, 3)) > int(RANK.get(name, 3))):
		return
	if _menu == "":
		_flush.call_deferred()
	_menu = name


## Reihum eine der Fassungen.
static func next(names: Array) -> String:
	var key: String = names[0]
	_turns[key] = int(_turns.get(key, -1)) + 1
	return names[int(_turns[key]) % names.size()]


## Tonhöhe für das nächste Abspielen, 1.0 = wie aufgenommen. name ist der gerufene Ton, file die Datei dazu. Gezählt wird
## je Ton ohne die Nummer am Ende: kuh_1 bis kuh_3 sind derselbe.
static func pitch(name: String, file: String) -> float:
	if not PITCHED.has(file):
		return 1.0
	var key: String = name.rstrip("0123456789").rstrip("_")
	_pitch_turns[key] = int(_pitch_turns.get(key, -1)) + 1
	return 1.0 + float(PITCHED[file]) * float(PITCH_STEPS[int(_pitch_turns[key]) % PITCH_STEPS.size()])


## Die Schleife im Hintergrund, "" = Ruhe. Wird in jedem Bild gerufen.
static func ambient(name: String) -> void:
	var want: String = "" if silent() else name
	if want == _loop_name or not is_instance_valid(_loop):
		return
	_loop_name = want
	_loop.stop()
	if want == "":
		return
	# Die Schleifen sind lang und deshalb gepackt, die kurzen Töne nicht.
	var stream: AudioStreamOggVorbis = (load(FOLDER + want + ".ogg") as AudioStreamOggVorbis).duplicate()
	stream.loop = true
	_loop.stream = stream
	_loop.volume_db = linear_to_db(volume / float(FULL))
	_sound(_loop)


static func looping() -> String:
	return _loop_name


## Nach dem Verstellen der Lautstärke.
static func apply() -> void:
	if is_instance_valid(_loop):
		_loop.volume_db = linear_to_db(maxi(volume, 1) / float(FULL))


## Alles verstummt, etwa beim Ausschalten oder Beenden.
static func stop() -> void:
	for p: AudioStreamPlayer in _players:
		if is_instance_valid(p):
			p.stop()
	ambient("")
	_menu = ""


static func _flush() -> void:
	var name: String = _menu
	_menu = ""
	if name != "" and not silent():
		_start(name)


static func _start(name: String) -> void:
	if silent() or Time.get_ticks_msec() - int(_last.get(name, -AGAIN_MSEC)) < AGAIN_MSEC:
		return
	# Nicht jeder Ton liegt im Repo: Was fehlt, bleibt stumm.
	var have: Array = (VARIANTS.get(name, [name]) as Array).filter(func(f: String) -> bool: return ResourceLoader.exists(FOLDER + f + ".wav"))
	if have.is_empty():
		return
	_last[name] = Time.get_ticks_msec()
	heard.append(name)
	if heard.size() > 100:
		heard.pop_front()
	# Ein freier Spieler, sonst der erste: Der Ton dort ist am ältesten.
	var free: AudioStreamPlayer = _players[0]
	for p: AudioStreamPlayer in _players:
		if not p.playing:
			free = p
			break
	_players.erase(free)
	_players.append(free)
	var file: String = next(have) if VARIANTS.has(name) else name
	free.stream = load(FOLDER + file + ".wav")
	# Immer setzen: Die Spieler werden wiederverwendet, sonst erbt ein Menüton die Tonhöhe der Kuh davor.
	free.pitch_scale = pitch(name, file)
	free.volume_db = linear_to_db(volume / float(FULL))
	_sound(free)


## Ohne Tonausgabe wird nichts abgespielt: Zu hören wäre nichts, und beim Beenden meldet Godot jeden laufenden Ton als
## Leck. Alles davor, vom Anlass bis zur geladenen Datei, läuft wie sonst.
static func _sound(player: AudioStreamPlayer) -> void:
	if AudioServer.get_driver_name() != "Dummy":
		player.play()
