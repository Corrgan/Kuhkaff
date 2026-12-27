extends RefCounted
## Orte und was dort auswählbar ist. Ein Ort ist ein Kartenbild und eine Reihe von Seiten; jede Seite liefert Plätze (Gebäude,
## Land) und die Kachelfenster dazu. Ein weiterer Ort braucht nur einen Eintrag in LOCATIONS und seine Seiten.
##
## Platz      {id, page, name, line, options, quick, look, wares, pennants}
##            id = Rolle auf der Karte, quick = Nummer des Punkts für X (-1 = keiner), look = Kachelfenster für LB und RB
## Punkt      {id, icon, label, days, money, reason, hint, action}
## Handlung   {moves: [Züge]} | {list: Kachelfenster, tile: Kachel, count: true} | {trade: Seite, cow: Kuh} | {bailiff: true} | {bid: true}
##            Ein Punkt mit „price“ nennt rechts Geld statt Tage.
## Fenster    {title, shed: [Kühe im Titelbild], noun, tiles, all: Punkt oder {}, start} und wahlweise
##            banner (Titelbild), size (Kachelmaß), gap, wide, note (Satz unten), pages + lists + page (Seiten für LB und RB),
##            slots (so viele Kacheln stehen oben, der Rest sind angenommene Aufträge darunter)
## Kachel     {id, name, face, badge, reason, details, act: Punkt oder {}, …was die Ansicht (face) braucht}
##            act kann zusätzlich ask {top, big, bottom}, count {least, most, start, move, preview} oder pick [Punkte] haben

const Texts := preload("res://io/texts.gd")

const LOCATIONS: Dictionary = {
	"yard": {"map": "res://assets/map.json", "start": "cows", "pages": ["fields", "cows", "goods", "people", "sidelines", "near"]},
	"city": {"map": "res://assets/map_city.json", "start": "market", "pages": ["market", "office", "tavern"]},
	"manor": {"map": "res://assets/map_manor.json", "start": "lord", "pages": ["lord"]},
	"carpenter": {"map": "res://assets/map_carpenter.json", "start": "workshop", "pages": ["carpenter"]},
	"smithy": {"map": "res://assets/map_smithy.json", "start": "smith", "pages": ["smith"]},
}
## Reihenfolge für LB und RB.
const ORDER: Array[String] = ["yard", "city", "manor", "carpenter", "smithy"]
## Wimpel oben: {Kennung: [Tuch, Symbol, kleines Symbol]}. Die Reihenfolge gilt auch für RT und LT.
const PENNANTS: Dictionary = {"ripe": ["ui_wimpel_sichel", "ui_sichel", "ui_k_sichel"], "grass": ["ui_wimpel_wiese", "ui_wiese", "ui_k_wiese"], "hungry": ["ui_wimpel_stall", "ui_stall", "ui_k_kuh"],
	"corvee": ["ui_wimpel_fron", "ui_fron", "ui_k_fron"], "bailiff": ["ui_wimpel_fron", "ui_vogt", "ui_vogt"], "milk": ["ui_wimpel_milch", "ui_milch", "ui_k_kanne"]}


static func build(ui: Object, v: Dictionary, location: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for name: String in LOCATIONS[location]["pages"]:
		# Erst hier geladen: Die Seiten brauchen selbst die Bausteine aus dieser Datei.
		var page: Script = load("res://ui/pages/%s.gd" % name)
		for p: Dictionary in page.places(ui, v):
			out.append({"page": page, "location": location, "line": "", "options": [], "quick": -1, "look": "", "wares": [], "pennants": {}}.merged(p, true))
	return out


static func option(id: String, icon: String, label: String, action: Dictionary, more: Dictionary = {}) -> Dictionary:
	return {"id": id, "icon": icon, "label": label, "action": action, "days": 0, "money": 0, "reason": "", "hint": ""}.merged(more, true)


## Ein Punkt für viele gleiche Handgriffe. Macht so viele, wie gehen.
static func bulk(ui: Object, id: String, icon: String, label: String, moves: Array, days: int, hint: String) -> Dictionary:
	var why: String = Texts.reason("already_done") if moves.is_empty() else ""
	if not moves.is_empty() and moves.all(func(m: Dictionary) -> bool: return ui.reason_for(m) != ""):
		why = ui.reason_for(moves[0])
	return option(id, icon, label, {"moves": moves}, {"days": days, "reason": why, "hint": hint})


static func tile(id: String, name: String, face: String, more: Dictionary) -> Dictionary:
	return {"id": id, "name": name, "face": face, "badge": false, "reason": "", "details": [], "act": {}}.merged(more, true)


## Das aktive Meisterstück als Punkt in der Auswahl am passenden Ort. {} = nicht gelernt.
static func master(ui: Object, v: Dictionary, id: String, move: Dictionary, label: String = "") -> Dictionary:
	for tree: Dictionary in v["me"]["talents"]["trees"]:
		for m: Dictionary in tree["masters"]:
			if m["id"] == id and int(m["level"]) > 0:
				var use: Dictionary = {"type": "use_master", "talent": id, "cow": 0}.merged(move, true)
				return option(id, "ui_freipunkt", Texts.say("TRAIT_" + id.to_upper()) if label == "" else label, {"moves": [use]},
					{"reason": ui.reason_for(use), "hint": Texts.say(m["hint"]["key"], m["hint"]["args"])})
	return {}
