extends "res://tests/case.gd"
## Eingaben, Vibration und Einstellungen, ohne Bild und ohne echten Controller.

const Hands := preload("res://ui/hands.gd")
const Rumble := preload("res://ui/rumble.gd")
const Settings := preload("res://io/settings.gd")
const Pen := preload("res://ui/pen.gd")


## Zählt, was an die Motoren ginge.
class Motor extends RefCounted:
	var hits: Array = []
	var stops: int = 0

	func start_joy_vibration(device: int, weak: float, strong: float, seconds: float) -> void:
		hits.append([device, weak, strong, seconds])

	func stop_joy_vibration(_device: int) -> void:
		stops += 1


func _axis(which: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = which
	e.axis_value = value
	return e


func _feed(hands: Hands, which: JoyAxis, values: Array) -> Array:
	var out: Array = []
	for v: float in values:
		out.append_array(hands.read(_axis(which, v), 0))
	return out


func test_trembling_trigger_fires_once() -> void:
	var hands := Hands.new()
	same(_feed(hands, JOY_AXIS_TRIGGER_RIGHT, [0.1, 0.5, 0.59, 0.4]), [], "halb gedrückt")
	same(_feed(hands, JOY_AXIS_TRIGGER_RIGHT, [0.61, 0.55, 0.63, 0.5, 0.9, 0.35, 0.7]), ["next"], "zittert um die Schwelle")
	same(_feed(hands, JOY_AXIS_TRIGGER_RIGHT, [0.1, 1.0]), ["next"], "nach dem Loslassen wieder")
	same(_feed(hands, JOY_AXIS_TRIGGER_LEFT, [1.0, 0.0, 1.0]), ["prev", "prev"], "zweimal links")


func test_stick_steps_like_the_cross() -> void:
	var hands := Hands.new()
	same(_feed(hands, JOY_AXIS_LEFT_X, [0.3, 0.7, 0.5, 0.8, 0.31]), ["right"], "einmal nach rechts")
	same(_feed(hands, JOY_AXIS_LEFT_X, [0.0, -0.9]), ["left"], "zurück und nach links")
	same(_feed(hands, JOY_AXIS_LEFT_Y, [-1.0]), ["up"], "rollt ohne Loslassen weiter nach oben")


func test_only_amounts_repeat_the_trigger() -> void:
	var hands := Hands.new()
	hands.read(_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0), 0)
	same(hands.tick(Hands.DELAY + 5000).size(), 0, "auf dem Hof keine Wiederholung")
	hands.triggers_repeat = true
	same(hands.tick(Hands.DELAY - 1).size(), 0, "vor der Wartezeit nichts")
	same(hands.tick(Hands.DELAY).size(), 1, "nach der Wartezeit einmal")
	same(hands.tick(Hands.DELAY + Hands.PACE - 1).size(), 0, "Takt eingehalten")
	same(hands.tick(Hands.DELAY + Hands.PACE).size(), 1, "im Takt weiter")
	hands.release()
	same(hands.tick(99999).size(), 0, "nach einem Blatt nichts mehr")


func test_patterns_only_for_the_pad() -> void:
	var motor := Motor.new()
	Rumble.motor = motor
	Rumble.enabled = true
	Rumble.device = 3
	for name: String in Rumble.PATTERNS:
		Rumble.stop()
		motor.hits.clear()
		Rumble.play(name, 0)
		for now: int in range(0, 3000, 10):
			Rumble.tick(now)
		same(motor.hits.size(), (Rumble.PATTERNS[name] as Array).size(), "Stöße bei " + name)
		ok(motor.hits.all(func(h: Array) -> bool: return h[0] == 3), "am benutzten Controller: " + name)
	Rumble.stop()
	motor.hits.clear()
	Rumble.play("done", 0)
	Rumble.play("knock", 1)
	same(motor.hits.size(), 1, "erst der Ruck")
	for now: int in range(2, 3000, 10):
		Rumble.tick(now)
	same(motor.hits.size(), 4, "dann klopft es")
	Rumble.stop()
	var last: float = 0
	motor.hits.clear()
	for i: int in 100:
		Rumble.hold(i / 100.0)
		ok(motor.hits[-1][1] >= last, "steigt an")
		last = motor.hits[-1][1]
	same(motor.hits.size(), Rumble.HOLD_STEPS, "Halten zieht in Stufen nach")
	var before: int = motor.stops
	Rumble.stop()
	same(motor.stops, before + 1, "Abbruch hält an")
	Rumble.play("knock", 0)
	Rumble.stop()
	motor.hits.clear()
	Rumble.tick(5000)
	same(motor.hits.size(), 0, "nach dem Anhalten klopft nichts nach")
	for quiet: Array in [[false, 0], [true, -1]]:
		Rumble.enabled = quiet[0]
		Rumble.device = quiet[1]
		for name: String in Rumble.PATTERNS:
			Rumble.play(name, 0)
			Rumble.tick(5000)
		Rumble.hold(0.5)
	same(motor.hits.size(), 0, "ausgeschaltet oder ohne Controller kein einziger Aufruf")
	_reset()


func test_last_device_counts() -> void:
	var motor := Motor.new()
	Rumble.motor = motor
	var press := InputEventJoypadButton.new()
	press.device = 1
	press.pressed = true
	Rumble.note(press)
	same(Rumble.device, 1, "Controller 1")
	var letter := InputEventKey.new()
	letter.pressed = true
	Rumble.note(letter)
	same(Rumble.device, -1, "Tastatur")
	Rumble.note(_axis(JOY_AXIS_LEFT_X, 0.2))
	same(Rumble.device, -1, "ein zitternder Stick zählt nicht")
	_reset()


func _reset() -> void:
	Rumble.stop()
	Rumble.motor = Input
	Rumble.enabled = true
	Rumble.device = -1


func test_settings_survive_and_forgive() -> void:
	var was: String = Settings.path
	Settings.path = "user://test_einstellungen_%d.json" % OS.get_process_id()
	Settings.read()
	ok(Settings.vibration and not Settings.debug and Settings.trouble != "", "ohne Datei gilt die Voreinstellung, mit Vermerk")
	Settings.vibration = false
	ok(Settings.write(), "geschrieben")
	Settings.vibration = true
	Settings.read()
	ok(not Settings.vibration and Settings.trouble == "", "übersteht einen Neustart")
	for broken: String in ["", "{", "[1]", "{\"vibration\": \"nein\"}", "{\"vibration\": 0, \"debug\": null}"]:
		FileAccess.open(Settings.path, FileAccess.WRITE).store_string(broken)
		Settings.vibration = false
		Settings.read()
		ok(Settings.vibration and not Settings.debug and Settings.trouble != "", "kaputt: " + broken)
	# Eine Datei von früher kennt die Vibration noch nicht.
	FileAccess.open(Settings.path, FileAccess.WRITE).store_string("{\"debug\": true}")
	Settings.read()
	ok(Settings.vibration and Settings.debug and Settings.trouble == "", "alte Datei")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = was
	Settings.debug = false


func test_start_switch_debug_is_not_saved() -> void:
	var was: String = Settings.path
	Settings.path = "user://test_einstellungen_debug_%d.json" % OS.get_process_id()
	Settings.read(["--debug"])
	ok(Settings.debug, "mit --debug an")
	Settings.write()
	Settings.read([])
	ok(not Settings.debug, "ein Speichern aus anderem Anlass macht den Startparameter nicht dauerhaft")
	# Der Schalter im Menü wirkt und wird gespeichert, auch bei gesetztem Startparameter.
	Settings.read(["--debug"])
	Settings.debug = not Settings.debug
	ok(not Settings.debug, "im Menü ausgeschaltet")
	Settings.debug = true
	Settings.write()
	Settings.read([])
	ok(Settings.debug, "im Menü eingeschaltet bleibt an")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = was
	Settings.debug = false


func test_fonts_know_every_letter() -> void:
	# BATCH_ steht nur im Terminal. {name} wird ersetzt, alles andere muss die Schrift haben, sonst steht dort ein „?“ oder nichts.
	var find := RegEx.create_from_string("(?m)^msgid \"((?!BATCH_).+)\"\nmsgstr \"(.*)\"$")
	var slot := RegEx.create_from_string("\\{[a-z_]+\\}")
	var read: int = 0
	for hit: RegExMatch in find.search_all(FileAccess.get_file_as_string("res://locale/de.po")):
		read += 1
		for c: String in slot.sub(hit.get_string(2), "", true).replace("\\n", ""):
			ok(Pen.knows(Pen.SMALL, c), "kleine Schrift ohne „%s“: %s" % [c, hit.get_string(1)])
	ok(read > 1000, "Texte gelesen: %d" % read)
	for c: String in "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜabcdefghijklmnopqrstuvwxyzäöüß0123456789!?:%.,-+₲":
		ok(Pen.knows(Pen.LARGE, c), "große Schrift ohne " + c)
	same(Pen.fit("Achterdiek", 1000), "Achterdiek", "passt")
	ok(Pen.width(Pen.fit("Ein sehr langer Name für einen Hof", 60)) <= 60, "gekürzt")
	ok(Pen.wrap("Kostet einen Arbeitstag und bringt Gunst.", 60).all(func(l: String) -> bool: return Pen.width(l) <= 60), "umbrochen")
