extends RefCounted
## Namensschilder: Jedes anklickbare Gebäude und Stück Land trägt ein kleines, mit Zeichen und Namen; das gewählte trägt
## statt dessen das große aus yard_place.gd. Die Lage hängt nur an den Gebäuden, nie an Tieren oder Leuten, die laufen.
## Zustand hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Texts := preload("res://io/texts.gd")
const Settings := preload("res://io/settings.gd")

const Rim := preload("res://ui/yard_rim.gd")
const HIGH: float = 14
## Ab hier beginnt der Name, bei Zeichen und Hemdstoff gleich.
const TEXT_AT: float = 18
## So viele Höfe merkt sich das Spiel für den Hinweis aufs Kontor.
const KNOWN_MOST: int = 40
## So viel muss von einem Gebäude zu sehen sein, und so viel Fläche muss sein Schild davon berühren. Weniger als
## das, und das Schild sähe aus, als gehörte es zu dem, was daneben steht.
const SEEN_LEAST: float = 20
const HOLD: float = 140
## Wer schon hängt, darf beim Ziehen etwas weniger berühren, sonst spränge er um Rundungen hin und her.
const HOLD_KEPT: float = 100
## Wie eine Stelle taugt.
const BAD: int = 0
const FREE: int = 1
const ON_SCENERY: int = 2
## Zeichen je Platz. Höfe zeigen stattdessen ihren Hemdstoff.
const ICONS: Dictionary = {"cows": "ui_k_kuh", "hay": "ui_k_heu", "fields": "ui_k_roggen", "meadows": "ui_k_wiese", "manure": "ui_k_mist", "goods": "ui_k_sack", "people": "ui_k_leute",
	"market": "ui_k_kuh", "office": "ui_k_zettel", "tavern": "ui_k_krug", "lord": "ui_k_fron", "workshop": "ui_k_hammer", "smith": "ui_k_amboss"}

var yard: Control
## Wo gerade welches Schild steht, in Punkten: {Platz: Rect2}
var at: Dictionary = {}
## Wo jedes zuletzt hing, gemessen vom Gebäude: Beim Ziehen der Karte bleibt es auf seiner Seite.
var _kept: Dictionary = {}
var _kept_for: String = ""
## Flächen der Karte ab ihrer Ecke, je _key: je Platz, ihre Umrisse, die Leute und die Kulissen.
var _key: Array = []
var _shapes: Dictionary = {}
var _bounds: Dictionary = {}
var _people: Array = []
var _scenery: Array = []
var _places_of: Dictionary = {}
var _judged: Dictionary = {}


func _init(owner_yard: Control) -> void:
	yard = owner_yard


## Was vom Bild zwischen den Leisten frei ist.
func _area() -> Rect2:
	return Rect2(2, Rim.TOP + 2, yard.room().x - 4, yard.room().y - Rim.TOP - Rim.FOOT - 4)


## Das Gebäude eines Platzes im Bild.
func _house(id: String) -> Rect2:
	return yard._on_screen(yard.map.body_of(id))


## Kartenflächen im Bild, auf halbe Punkte genau.
func _screen(shape: Array[Rect2]) -> Array[Rect2]:
	var u: float = yard.unit()
	var from: Vector2 = yard.map.to_screen(Vector2.ZERO) / u
	var k: float = float(yard.map.zoom) / yard.scale_now()
	var out: Array[Rect2] = []
	for r: Rect2 in shape:
		out.append(Rect2(from + r.position * k, r.size * k))
	return out


## Alles Anklickbare dieses Orts: die Plätze und was für einen anderen gilt, etwa die weiteren freien Plätze.
func _roles() -> Array:
	return yard.map.roles + yard.map.alias.keys()


## Was kein Schild verdecken darf: die anderen Gebäude, das Land und die Leute. but = der Platz des Schilds selbst.
func taken(but: String) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for id: String in _roles():
		if id != but:
			out.append_array(_screen(yard.map.shape_of(id)))
	out.append_array(_screen(yard.map.people()))
	return out


## Ist von diesem Platz genug zu sehen, dass er ein Schild braucht? Von einer Ecke allein weiß niemand, was es ist.
func shown(id: String) -> bool:
	var seen: Rect2 = _house(id).intersection(_area())
	return seen.size.x >= SEEN_LEAST and seen.size.y >= SEEN_LEAST


## Aufträge im Kontor, die man gleich erfüllen kann: angenommene, für die die Ware da ist, und Aushänge, die man
## annehmen und sofort bedienen könnte. 0 = nichts zu verpassen. Wer nur noch zuschaut, sieht keine Zahl.
func count(id: String) -> int:
	var v: Dictionary = yard._view
	if id != "office" or not v["farms"][v["farm"]]["alive"]:
		return 0
	var sum: int = (v["office"]["held"] as Array).filter(func(c: Dictionary) -> bool: return int(c["qty_max"]) > 0 and c["reason"] == "").size()
	return sum + (v["office"]["notices"] as Array).filter(func(c: Dictionary) -> bool: return _ready(v, c)).size()


## Ein Aushang, den man annehmen und gleich bedienen könnte.
func _ready(v: Dictionary, c: Dictionary) -> bool:
	if c["reason"] != "":
		return false
	return not (c["cows"] as Array).is_empty() if c["good"] == "cattle" else int(v["me"]["stock"][c["good"]]) >= int(c["qty"])


func _wide(id: String) -> float:
	return ceilf(Pen.width(_name(id))) + TEXT_AT + 4


func _name(id: String) -> String:
	return yard._short(yard._name(yard.place(id)["name"]))


## Legt die Schilder. Jedes sitzt am Bild seines Gebäudes, unten, oben oder seitlich, und verdeckt weder ein anderes
## Gebäude noch jemanden, ein Schild, die Leisten oder ein Fenster. Was so nirgends Platz findet, bleibt weg.
## Kulissen meidet es, wo es kann. Gerechnet wird ab der Kartenecke: Beim Verschieben bleibt dort alles gleich.
func arrange() -> void:
	at.clear()
	var drawn_for: String = "%s %d %d" % [yard.location, yard.map.zoom, yard.scale_now()]
	if drawn_for != _kept_for:
		_kept_for = drawn_for
		_kept.clear()
	var origin: Vector2 = yard._on_screen(Rect2()).position
	_learn(origin, [yard.map.get_instance_id(), yard.map.version, drawn_for, _roles()])
	var area: Rect2 = _moved(_area(), origin)
	# Was am Fenster hängt und sich beim Verschieben gegen die Karte bewegt.
	var blocked: Array[Rect2] = []
	for r: Rect2 in yard._solid + yard._house.wares:
		blocked.append(_moved(r, origin))
	# Knöpfe und Wimpel sind Zonen.
	for zone: String in yard.zones:
		blocked.append(_moved(yard.zones[zone], origin))
	if not yard.sign_at.size.is_zero_approx():
		blocked.append(_moved(yard.sign_at.grow_side(SIDE_TOP, 5), origin))
	var all: Array = yard.places.map(func(p: Dictionary) -> String: return p["id"]).filter(func(id: String) -> bool: return id != yard.at and shown(id))
	# Was man leicht übersieht, sucht sich zuerst seinen Platz, dann die Häuser, dann Land und Nachbarn.
	var rank: Callable = func(id: String) -> int: return 0 if id == "office" else 2 if id.begins_with("farm:") or id in ["fields", "meadows"] else 1
	var order: Array = []
	for r: int in 3:
		order.append_array(all.filter(func(id: String) -> bool: return rank.call(id) == r))
	var put: Dictionary = {}
	# Erst alle, die bleiben können, wo sie waren. Sonst nähme ein früheres einem späteren den Platz weg.
	for id: String in order:
		if _kept.has(id):
			var r := Rect2(_body(id).position + _kept[id], Vector2(_wide(id), HIGH))
			if _free(r, area, blocked) and _judge(id, r, HOLD_KEPT) != BAD:
				put[id] = r
				blocked.append(r)
	for id: String in order:
		if put.has(id):
			continue
		for r: Rect2 in _places(id):
			if _free(r, area, blocked) and _judge(id, r, HOLD) != BAD:
				put[id] = r
				blocked.append(r)
				break
	# Wer auf einer Kulisse liegt, zieht um, wenn es eine freie Stelle gibt. Erst jetzt, so fällt keines weg.
	for id: String in order:
		if not put.has(id) or _judge(id, put[id], HOLD_KEPT) != ON_SCENERY:
			continue
		blocked.erase(put[id])
		for r: Rect2 in _places(id):
			if _free(r, area, blocked) and _judge(id, r, HOLD) == FREE:
				put[id] = r
				break
		blocked.append(put[id])
	for id: String in put:
		var r: Rect2 = put[id]
		_kept[id] = r.position - _body(id).position
		at[id] = Rect2(r.position + origin, r.size)


static func _moved(r: Rect2, origin: Vector2) -> Rect2:
	return Rect2(r.position - origin, r.size)


## Merkt sich die Flächen der Karte, bis sich Ort, Vergrößerung oder Bild ändern.
func _learn(origin: Vector2, key: Array) -> void:
	if key == _key:
		return
	_key = key.duplicate(true)
	_shapes.clear()
	_bounds.clear()
	_places_of.clear()
	_judged.clear()
	for id: String in _roles():
		var shape: Array = _screen(yard.map.shape_of(id)).map(func(r: Rect2) -> Rect2: return _moved(r, origin))
		_shapes[id] = shape
		_bounds[id] = Rect2() if shape.is_empty() else shape.reduce(func(sum: Rect2, r: Rect2) -> Rect2: return sum.merge(r))
	_people = _screen(yard.map.people()).map(func(r: Rect2) -> Rect2: return _moved(r, origin))
	_scenery = _screen(yard.map.scenery()).map(func(r: Rect2) -> Rect2: return _moved(r, origin))


## Das Gebäude, ab der Kartenecke gemessen.
func _body(id: String) -> Rect2:
	return _moved(_house(id), yard._on_screen(Rect2()).position)


## Alle Stellen, die für dieses Schild in Frage kommen, die beste zuerst.
func _places(id: String) -> Array:
	if not _places_of.has(id):
		var size := Vector2(_wide(id), HIGH)
		var origin: Vector2 = yard._on_screen(Rect2()).position
		_places_of[id] = _spots(id, size).map(func(spot: Vector2) -> Rect2: return Rect2((spot - origin).floor(), size))
	return _places_of[id]


## Im Bild und nicht auf Leisten, Knöpfen oder anderen Schildern.
func _free(r: Rect2, area: Rect2, blocked: Array[Rect2]) -> bool:
	if not area.encloses(r):
		return false
	var wider: Rect2 = r.grow(0.5)
	for b: Rect2 in blocked:
		if b.intersects(wider):
			return false
	return true


## Was die Karte selbst zu einer Stelle sagt: am eigenen Gebäude, auf keinem fremden und auf niemandem, und ob eine
## Kulisse darunter liegt. Das ändert sich beim Verschieben nicht.
func _judge(id: String, r: Rect2, hold: float) -> int:
	var key: Array = [id, r, hold]
	if not _judged.has(key):
		_judged[key] = _look_at(id, r, hold)
	return _judged[key]


func _look_at(id: String, r: Rect2, hold: float) -> int:
	if _held(_shapes[id], r) < hold or _touches(_people, r.grow(0.5)):
		return BAD
	for other: String in _shapes:
		if other != id and (_bounds[other] as Rect2).intersects(r) and _touches(_shapes[other], r):
			return BAD
	return ON_SCENERY if _touches(_scenery, r) else FREE


static func _touches(shape: Array, r: Rect2) -> bool:
	for b: Rect2 in shape:
		if b.intersects(r):
			return true
	return false


## Wo ein Schild an diesem Gebäude hängen könnte, das Beste zuerst: unten, oben, seitlich, zuletzt auf dem Bild selbst.
## Land besteht aus Stücken, jedes kann das Schild tragen.
func _spots(id: String, size: Vector2) -> Array[Vector2]:
	var bodies: Array[Rect2] = _screen(yard.map.bodies_of(id))
	var out: Array[Vector2] = []
	var slides: Array[float] = [0.0, -0.25, 0.25, -0.5, 0.5]
	# Auf dünnen Beinen hält unten kein Schild. Beim Pferd rutscht es höher, sonst verdeckte es oben den Kopf.
	for lift: float in [6.0, 9.0, 12.0] + ([15.0, 18.0, 21.0] if yard.place(id).get("legs", false) else []):
		for b: Rect2 in bodies:
			for slide: float in slides:
				out.append(Vector2(b.get_center().x - size.x / 2 + slide * size.x, b.end.y - lift))
	for lift: float in [7.0, 10.0, 13.0]:
		for b: Rect2 in bodies:
			for slide: float in slides:
				out.append(Vector2(b.get_center().x - size.x / 2 + slide * size.x, b.position.y - HIGH + lift))
	for dig: float in [8.0, 14.0, 22.0]:
		for b: Rect2 in bodies:
			for drop: float in [0.0, 10.0, -10.0, 20.0, -20.0]:
				out.append(Vector2(b.end.x - dig, b.get_center().y - HIGH / 2 + drop))
				out.append(Vector2(b.position.x - size.x + dig, b.get_center().y - HIGH / 2 + drop))
	for b: Rect2 in bodies:
		for up: float in [HIGH, HIGH + 8, HIGH * 2 + 4]:
			for slide: float in slides:
				out.append(Vector2(b.get_center().x - size.x / 2 + slide * size.x, b.end.y - up))
	return out


## Wie viel vom eigenen Bild unter dem Schild liegt.
func _held(shape: Array, r: Rect2) -> float:
	var sum: float = 0.0
	for b: Rect2 in shape:
		sum += b.intersection(r).get_area()
	return sum


func draw() -> void:
	arrange()
	for id: String in at:
		var r: Rect2 = at[id]
		var pen: Pen = yard._pen
		yard.drawn.append("tag")
		pen.patch("ui_leinen_matt", r.position.x, r.position.y, r.size.x, r.size.y)
		if id.begins_with("farm:"):
			var farm: Dictionary = _farm(int(id.get_slice(":", 1)))
			pen.cloth(r.position.x + 6, r.position.y + 3, 8, farm["shirt"], farm["shirt_check"])
		else:
			pen.centered(ICONS.get(id, "ui_k_muenze"), r.position.x + 9, r.position.y + 7)
		pen.text(r.position.x + TEXT_AT, r.position.y + 4.5, _name(id), Pen.INK)
		var n: int = count(id)
		if n > 0:
			_badge(r, n)


## Der einmalige Hinweis: Im Kontor hängt etwas, das man gleich erfüllen kann, und dieser Hof war noch nie dort.
## Eine Zeile unten, je Partie und Hof einmal. Offene Fenster und andere Meldungen gehen vor.
func hint(now: int) -> void:
	var v: Dictionary = yard._view
	if v.is_empty():
		return
	var key: String = "%d:%d" % [int(v["public_code"]), int(v["farm"])]
	if Settings.office_known.has(key):
		return
	# Wer dort eine Auswahl oder ein Fenster offen hat, braucht den Hinweis nicht mehr.
	var been: bool = yard.location == "city" and yard.at == "office" and yard.mode != "yard"
	if not been:
		if yard.mode != "yard":
			return
		if not v["farms"][v["farm"]]["alive"] or now < int(yard._note[1]):
			return
		var ready: bool = (v["office"]["notices"] as Array).any(func(c: Dictionary) -> bool: return _ready(v, c))
		if not ready:
			return
		# Wer schon einen Auftrag angefasst hat, weiß, wo das Kontor ist. Das steht auch im geladenen Spielstand.
		var used: bool = yard.game.play.session.log.any(func(m: Dictionary) -> bool: return int(m["farm"]) == int(v["farm"]) and m["type"] in ["take_contract", "deliver", "post_contract", "withdraw_contract"])
		if not used:
			yard.say(Texts.say("UI_HINT_OFFICE"))
	Settings.office_known.append(key)
	while Settings.office_known.size() > KNOWN_MOST:
		Settings.office_known.pop_front()
	Settings.write()


## Die n-te fremde Farm, wie pages/near.gd zählt.
func _farm(slot: int) -> Dictionary:
	var others: Array = (yard._view["farms"] as Array).duplicate()
	others.remove_at(int(yard._view["farm"]))
	return others[slot]


## Die Zahl an der Ecke: rotes Siegel, die Ziffer sagt es auch ohne Farbe.
func _badge(r: Rect2, n: int) -> void:
	var line: String = str(n)
	var wide: float = maxf(11, ceilf(Pen.title_width(line)) + 5)
	var x: float = r.end.x - floorf(wide / 2) - 1
	var y: float = r.position.y - 7
	yard._pen.fill(x + 1, y, wide - 2, 12, Pen.INK)
	yard._pen.fill(x, y + 1, wide, 10, Pen.INK)
	yard._pen.fill(x + 1, y + 1, wide - 2, 10, Pen.RED)
	yard._pen.title(x + floorf(wide / 2), y + 2, line, Pen.WHITE, 0)
