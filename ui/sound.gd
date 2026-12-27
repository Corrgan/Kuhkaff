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
	free.stream = load(FOLDER + name + ".wav")
	free.volume_db = linear_to_db(volume / float(FULL))
	_sound(free)


## Ohne Tonausgabe wird nichts abgespielt: Zu hören wäre nichts, und beim Beenden meldet Godot jeden laufenden Ton als
## Leck. Alles davor, vom Anlass bis zur geladenen Datei, läuft wie sonst.
static func _sound(player: AudioStreamPlayer) -> void:
	if AudioServer.get_driver_name() != "Dummy":
		player.play()
