extends RefCounted
## Mudder führt durchs erste Jahr: immer ein kurzer Satz, die Stelle ist umrahmt, weiter geht es durchs Tun. Nichts
## wird gesperrt; was es gerade nicht gibt, sagt sie und geht weiter. Nur Oberfläche, der Spielstand bleibt unberührt.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Settings := preload("res://io/settings.gd")
const FieldsPage := preload("res://ui/pages/fields.gd")
const CowsPage := preload("res://ui/pages/cows.gd")
const FOOT: int = preload("res://ui/yard_rim.gd").FOOT
const YEAR: int = 4
const WIDE: float = 188
## Platz neben dem Bild an der Wand (37 Punkte breit).
const TEXT_AT: float = 44
## [Kennung, Jahreszeit, Platz („end“ = Feierabend, „talents“ = der Knopf oben), womit erledigt]
const STEPS: Array = [
	["house", 0, "cows", "open"], ["care", 0, "cows", "care"], ["sow", 0, "fields", "sow"], ["milk", 0, "cows", "milk"], ["end", 0, "end", "end"],
	["mow", 1, "meadows", "mow"], ["harvest", 1, "fields", "harvest"], ["corvee", 1, "lord", "corvee"], ["end1", 1, "end", "end"],
	["market", 2, "market", "visit"], ["sow2", 2, "fields", "sow"], ["lord", 2, "lord", "visit"], ["office", 2, "office", "visit"], ["end2", 2, "end", "end"],
	["fodder", 3, "hay", "visit"], ["smith", 3, "smith", "visit"], ["carpenter", 3, "workshop", "visit"], ["talents", 3, "talents", "talents"], ["tavern", 3, "tavern", "visit"], ["land", 3, "lord", "visit"],
	["side", 3, "side", "side"], ["win", 3, "end", "end"]]

var yard: Control
## Was gerade dran ist: {id, place, note} oder {}.
var now: Dictionary = {}
## Was zuletzt umrahmt wurde, die Stelle oder der Weg dorthin. Für den Test.
var marked := Rect2()


func _init(owner_yard: Control) -> void:
	yard = owner_yard


## Sieht nach, was getan ist, und stellt den nächsten Schritt ein. true = es hat sich etwas geändert.
func look() -> bool:
	var was: Dictionary = now
	now = _step()
	return was != now


func _step() -> Dictionary:
	if not Settings.mudder:
		return {}
	var v: Dictionary = yard.game.view_now()
	if int(v["round"]) >= YEAR:
		return {}
	var note: String = ""
	for s: Array in STEPS:
		var id: String = s[0]
		if int(s[1]) != int(v["season"]) or Settings.mudder_done.has(id):
			continue
		if _done(s, v):
			Settings.mudder_done.append(id)
			Settings.write()
			continue
		if not _there(s[3], v):
			# Fehlt nur das Korn, ist der Kauf der nächste Schritt.
			if s[3] == "sow" and yard.game.can_buy_seed() and int(v["me"]["days"]) >= int(v["me"]["work"]["sow"]["next"]):
				var sow: Dictionary = Words.sowing(yard.game.data, v)
				if int(sow["fits"]) == 0:
					return {"id": id, "place": s[2], "note": note, "text": "MUDDER_SEED_" + str(sow["good"]).to_upper()}
			if note == "":
				note = "MUDDER_%s_NONE" % id.to_upper()
			continue
		return {"id": id, "place": _free_slot(v) if s[2] == "side" else s[2], "note": note}
	return {}


## Der erste freie Platz auf dem Hof. Das Haupthaus läge halb hinter Mudders Kasten.
func _free_slot(v: Dictionary) -> String:
	var taken: Array = v["me"]["sidelines"]["offers"].filter(func(o: Dictionary) -> bool: return o["owned"]).map(func(o: Dictionary) -> int: return int(o["place"]))
	for i: int in int(v["me"]["sidelines"]["slots"]):
		if not taken.has(i + 1):
			return "side%d" % i
	return ""


func _done(s: Array, v: Dictionary) -> bool:
	match s[3]:
		"open":
			# Wer schon einen Zug gemacht hat, hat ein Haus gefunden. Das steht auch in einem geladenen Spielstand.
			return yard.mode in ["menu", "tiles", "ask", "count", "pick"] \
				or yard.game.play.session.log.any(func(m: Dictionary) -> bool: return int(m["farm"]) == yard.game.viewer and m["type"] != "end_turn")
		"visit":
			return yard.at == s[2] and yard.mode in ["menu", "tiles", "ask", "count", "pick", "deal"]
		"talents":
			return yard.mode == "talents"
		"side":
			if yard.mode != "yard" and yard.list == "sidelines":
				return true
		"end":
			return false
	# Ein Zug in dieser Jahreszeit, auch wenn er vor Mudders Satz kam.
	var log: Array = yard.game.play.session.log
	for i: int in range(log.size() - 1, -1, -1):
		var m: Dictionary = log[i]
		if int(m["farm"]) != yard.game.viewer:
			continue
		if m["type"] == "end_turn":
			break
		if m["type"] == s[3] or s[3] == "side" and m["type"] == "buy_sideline" or s[3] == "milk" and m["type"] == "sell_good" and m["good"] == "milk":
			return true
	return false


func _there(kind: String, v: Dictionary) -> bool:
	var me: Dictionary = v["me"]
	match kind:
		"care":
			return CowsPage.hungry(me["cows"]).size() > 0
		"sow":
			var sow: Dictionary = Words.sowing(yard.game.data, v)
			return not sow.is_empty() and sow["fits"] > 0 and int(me["days"]) >= int(me["work"]["sow"]["next"])
		"milk":
			return int(me["stock"]["milk"]) > 0
		"mow":
			return not FieldsPage.tall_meadows(v).is_empty() and int(me["days"]) >= int(me["work"]["mow"]["next"])
		"harvest":
			return not FieldsPage.ripe_fields(v).is_empty() and int(me["days"]) >= int(me["work"]["harvest"]["next"])
		"corvee":
			return me["corvee"] == "open"
		"talents":
			return int(me["talents"]["points"]) > 0
		"side":
			return int(me["sidelines"]["free"]) > 0
	return true


## Unten links über den Tasten: Gesicht, ein Satz, wie es geht, und der Knopf zum Abstellen.
func draw(pen: Pen) -> void:
	var key: String = "PAD" if yard.pad else "KEYS"
	var id: String = str(now["id"]).to_upper()
	var rows: Array[String] = Pen.wrap(Texts.say(now.get("text", "MUDDER_" + id)), WIDE - TEXT_AT - 4)
	var how: Array[String] = Pen.wrap(Texts.say(("MUDDER_HOW_END_" if now["place"] == "end" else "MUDDER_HOW_") + key), WIDE - TEXT_AT - 4)
	var aside: Array[String] = []
	if now["note"] != "":
		aside = Pen.wrap(Texts.say(now["note"]), WIDE - TEXT_AT - 4)
	var high: float = maxf((rows.size() + how.size() + aside.size()) * Pen.LINE + 30, 60)
	var x: float = 2
	var y: float = yard.room().y - FOOT - 16 - high
	pen.patch("ui_brett_dunkel", x, y, WIDE, high)
	yard._solid.append(Rect2(x, y, WIDE, high))
	# Ein Klick auf den Kasten führt hin. Feierabend und Talente sind umrahmt, das reicht.
	if not now["place"] in ["end", "talents"]:
		yard.zone("mudder", Rect2(x, y, WIDE, high))
	pen.art("ui_wand_mudder", x + 3, y + 5)
	var at: float = y + 5
	for part: Array in [[aside, Pen.STRAW], [rows, Pen.WHITE], [how, Pen.SAND]]:
		for line: String in part[0]:
			pen.text(x + TEXT_AT, at, line, part[1], -1, Pen.INK)
			at += Pen.LINE
	var off: String = Texts.say("MUDDER_OFF")
	var wide: float = ceilf(Pen.width(off)) + 14
	yard._rim.button(pen, Rect2(x + WIDE - wide - 4, y + high - 19, wide, 15), off, "mudder_off")


## Die Stelle, um die es geht; liegt sie auf einer anderen Karte, der Kartenwechsler. Erst nach den Leisten zeichnen,
## deren Flächen werden gebraucht.
func mark(pen: Pen, under: bool) -> void:
	var r := Rect2()
	var off: int = 0
	if now["place"] == "end":
		r = yard.zones.get("end", Rect2())
	elif now["place"] == "talents":
		r = yard.zones.get("btn:talents", Rect2())
	elif yard.mode == "yard" and not yard.place(now["place"]).is_empty():
		# Nicht unter die Leisten oben und unten.
		var area := Rect2(4, 50, yard.room().x - 8, yard.room().y - 50 - FOOT - 4)
		var spot: Rect2 = yard._on_screen(yard.map.place_of(now["place"]))
		r = spot.intersection(area)
		# Ganz außer Sicht: ein kleiner Rahmen mit Pfeil am Rand, in ihrer Richtung.
		if not r.has_area():
			r = Rect2(spot.get_center().clamp(area.position + Vector2(12, 12), area.end - Vector2(12, 12)) - Vector2(10, 10), Vector2(20, 20))
			off = 1 if spot.get_center().x > area.get_center().x else -1
	# Um ein Gebäude dieser Karte liegt der Rahmen unter dem Schild. Alles andere braucht die Leisten, die erst
	# danach stehen, und darf nicht unter ihnen verschwinden.
	var below: bool = off == 0 and not now["place"] in ["end", "talents"] and not yard.place(now["place"]).is_empty() \
		and not (now["id"] == "mow" and r.size.y < 24)
	if not now["place"] in ["end", "talents"] and yard.place(now["place"]).is_empty():
		r = yard.zones.get("btn:page_prev", Rect2()).merge(yard.zones.get("btn:page_next", Rect2()))
	# Liegt die Stelle am Bildrand, zeigt der Rahmen auf den Wimpel dazu.
	elif r.size.y < 24 and now["id"] == "mow":
		r = yard.zones.get("pennant:grass", r)
	marked = r if yard.mode == "yard" else Rect2()
	if r.has_area() and yard.mode == "yard" and below == under:
		yard.drawn.append("mark")
		pen.patch("ui_wahl", r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 6)
		if off != 0:
			yard.draw_texture_rect(Art.frame("ui_pfeil"), Rect2(r.get_center().floor() - Vector2(3, 4), Vector2(6 * off, 9)), false)
