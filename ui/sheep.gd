extends Node2D
## Ein Scherz am Rand: Wer oft genug dasselbe Schaf anklickt, sieht es in einem Pilz aufgehen. Reine Darstellung, nichts
## davon steht in der Partie oder im Spielstand. Gemerkt wird je Hof und nur für die laufende Runde.
## Liegt in der Welt der Hofkarte und fährt und vergrößert sich mit ihr.

const Art := preload("res://ui/art.gd")
const Sound := preload("res://ui/sound.gd")
const Map := preload("res://ui/map.gd")

## So viele Klicks auf dasselbe Schaf.
const LIMIT: int = 15
## Ab dem wievielten Klick es genervt und dann wütend ist.
const CROSS: int = 6
const FURIOUS: int = 11
const HOP_MSEC: int = 260
const MARK_MSEC: int = 1100
## Vom Klick bis Schaf weg und Krater da: auf dem Höhepunkt des Blitzes.
const GONE_MSEC: int = 130
const FLASH_UP: int = 130
const FLASH_DOWN: int = 900
const FLASH_MOST: float = 0.72
const SHEETS: int = 4
## So weit über der Einschlagstelle liegt die Bildmitte, damit der ganze Pilz zu sehen ist.
const LOOK_UP: float = 110.0

var _map: Map
## Eigene Uhr in Millisekunden, aus den Bildern gezählt: So läuft der Pilz auch bei stockendem Bild nicht davon.
var _clock: float = 0.0
## {Hof: {round, clicks: {Schaf: Zahl}, gone: {Schaf: Ort}}}
var _farms: Dictionary = {}
var _now: Dictionary = {"round": -1, "clicks": {}, "gone": {}}
var _farm: int = -1
## {Schaf: Beginn des Hüpfers}
var _hops: Dictionary = {}
## {Schaf: Ader über dem Kopf}
var _marks: Dictionary = {}
## Laufende Pilze: {key, at, since, cloud, flash}
var _booms: Array = []
var _craters: Dictionary = {}
var _flash: ColorRect
## Wohin die Karte nach dem Pilz zurückfährt, und wohin sie dafür gefahren ist.
var _back := Vector2.INF
var _seen := Vector2.INF


func _init(place_map: Map) -> void:
	_map = place_map
	_map.lift(self)
	_map.shown.connect(_apply)
	_flash = ColorRect.new()
	_flash.color = Color("#fff7de", 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(_flash)


## Wer gerade am Gerät sitzt und in welcher Runde. Eine neue Runde bringt jedes Schaf zurück.
func show_round(farm: int, round_: int) -> void:
	var state: Dictionary = _farms.get(farm, {})
	if state.is_empty() or state["round"] != round_:
		state = {"round": round_, "clicks": {}, "gone": {}}
		_farms[farm] = state
	if farm == _farm and round_ == _now["round"]:
		return
	_farm = farm
	_now = state
	_stop()
	_apply()


func poke(key: String) -> void:
	# Ohne seine Bilder bleibt das Schaf einfach ein Schaf.
	if not FileAccess.file_exists(Art.FOLDER.path_join("schaf/krater.png")) or _now["gone"].has(key):
		return
	var found: Dictionary = _find(key)
	if found.is_empty():
		return
	var n: int = int(_now["clicks"].get(key, 0)) + 1
	_now["clicks"][key] = n
	if n >= LIMIT:
		_explode(key, found["node"].position)
		return
	_hops[key] = _clock
	Sound.play("maeh_wuetend" if n >= FURIOUS else "maeh_genervt" if n >= CROSS else "maeh")


func _find(key: String) -> Dictionary:
	for s: Dictionary in _map.sheep:
		if s["key"] == key:
			return s
	return {}


func _explode(key: String, at: Vector2) -> void:
	_now["gone"][key] = at
	_hops.erase(key)
	var cloud := Sprite2D.new()
	cloud.centered = false
	cloud.hframes = 4
	cloud.vframes = 4
	cloud.offset = -Art.vec(Art.entry("schaf_pilz_1")["anchor"])
	cloud.position = at
	add_child(cloud)
	_booms.append({"key": key, "since": _clock, "cloud": cloud})
	Sound.play("knall")
	if _back == Vector2.INF:
		_back = _map.center
		_map.glide(at - Vector2(0, LOOK_UP))
		_seen = at - Vector2(0, LOOK_UP)


## Alles Laufende abbrechen, etwa wenn jemand anders ans Gerät kommt.
func _stop() -> void:
	for b: Dictionary in _booms:
		b["cloud"].queue_free()
	_booms.clear()
	_hops.clear()
	_back = Vector2.INF
	_flash.color.a = 0.0
	for key: String in _marks.keys():
		_marks[key].queue_free()
	_marks.clear()


## Wer gegangen ist, fehlt, und an seiner Stelle liegt der Krater. Die übrigen stehen wie immer.
func _apply() -> void:
	for key: String in _craters.keys():
		if not _now["gone"].has(key):
			_craters[key].queue_free()
			_craters.erase(key)
	for s: Dictionary in _map.sheep:
		var waiting: bool = _booms.any(func(b: Dictionary) -> bool: return b["key"] == s["key"] and _clock - float(b["since"]) < GONE_MSEC)
		var here: bool = not _now["gone"].has(s["key"]) or waiting
		var node: Sprite2D = s["node"]
		node.visible = here
		if s["dark"] != null:
			s["dark"].visible = here
		if not here and not _craters.has(s["key"]):
			_craters[s["key"]] = _crater(_now["gone"][s["key"]])


func _crater(at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = Art.frame("schaf_krater")
	s.position = at + Vector2(0, -2)
	s.set_meta("art", "schaf_krater")
	# Über Wiese und Feld, unter allem, was steht.
	_map.lay(s)
	return s


func _process(delta: float) -> void:
	_clock += delta * 1000.0
	var now: int = int(_clock)
	_animate_sheep(now)
	var flash: float = 0.0
	for b: Dictionary in _booms.duplicate():
		var age: int = now - int(b["since"])
		if age >= GONE_MSEC and _find(b["key"]).get("node", null) != null and _find(b["key"])["node"].visible:
			_apply()
		# Ein einziges weiches Aufhellen, kein Flackern.
		flash = maxf(flash, smoothstep(0, FLASH_UP, age) if age < FLASH_UP else 1.0 - smoothstep(FLASH_UP, FLASH_UP + FLASH_DOWN, age))
		var frame: int = int(age * int(Art.entry("schaf_pilz_1")["fps"]) / 1000.0)
		var per: int = Art.entry("schaf_pilz_1")["count"]
		if frame >= SHEETS * per:
			b["cloud"].queue_free()
			_booms.erase(b)
			_return()
			continue
		b["cloud"].texture = Art.frame("schaf_pilz_%d" % (frame / per + 1))
		b["cloud"].frame = frame % per
	_flash.color.a = flash * FLASH_MOST


## Zurück auf den alten Ausschnitt, aber nur, wenn seither niemand die Karte bewegt hat.
func _return() -> void:
	if not _booms.is_empty() or _back == Vector2.INF:
		return
	var there: Vector2 = _map.clamped(_seen)
	if _map.center.distance_to(there) < 1.0:
		_map.glide(_back)
	_back = Vector2.INF


func _animate_sheep(now: int) -> void:
	for s: Dictionary in _map.sheep:
		var key: String = s["key"]
		var node: Sprite2D = s["node"]
		var n: int = int(_now["clicks"].get(key, 0))
		var age: int = now - int(_hops.get(key, -100000))
		var lift: float = 0.0
		var shake: float = 0.0
		if age < HOP_MSEC:
			lift = sin(PI * age / HOP_MSEC) * (12.0 if n >= FURIOUS else 8.0 if n >= CROSS else 5.0)
		var cross: bool = age < MARK_MSEC and n >= CROSS and not _now["gone"].has(key)
		if cross and n >= FURIOUS:
			shake = 1.0 if (now / 45) % 2 == 0 else -1.0
		var home: Vector2 = -Art.vec(Art.entry(str(node.get_meta("art")))["anchor"])
		node.offset = home + Vector2(shake, -roundf(lift))
		node.self_modulate = Color(1, 0.72, 0.68) if cross and n >= FURIOUS else Color.WHITE
		_mark_anger(key, node, cross, n, now)


func _mark_anger(key: String, node: Sprite2D, cross: bool, n: int, now: int) -> void:
	if not cross:
		if _marks.has(key):
			_marks[key].queue_free()
			_marks.erase(key)
		return
	if not _marks.has(key):
		var holder := Node2D.new()
		for i: int in 2:
			var vein := Sprite2D.new()
			vein.texture = Art.frame("schaf_zorn")
			vein.position = Vector2(-11 + 22 * i, 3 * i)
			holder.add_child(vein)
		add_child(holder)
		_marks[key] = holder
	var mark: Node2D = _marks[key]
	mark.position = node.position + Vector2(0, -24)
	mark.get_child(1).visible = n >= FURIOUS
	# Pocht
	mark.scale = Vector2.ONE * (2 if (now / 160) % 4 == 0 and n >= FURIOUS else 1)
