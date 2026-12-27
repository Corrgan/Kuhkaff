extends RefCounted
## Talentfenster im Haupthaus: je Seite ein Baum, sechs Talente in drei Reihen, darunter die Truhe mit den zwei Meisterstücken.
## Zustand (Baum, Auswahl) hält diese Datei, den Betrieb („talents“, „master“) hält yard.gd.

const Sound := preload("res://ui/sound.gd")
const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Texts := preload("res://io/texts.gd")

const WINDOW := Rect2(2, 46, 156, 205)
const MASTERS := Rect2(157, 88, 206, 163)
## Mitte der beiden Spalten, spiegelgleich zur Truhe.
const COLUMNS: Array[int] = [46, 114]
const ROWS: Array[int] = [76, 118, 160]
const FIELD: int = 32
const CHEST: int = 6
const TREE_ICONS: Dictionary = {"field": "ui_k_roggen", "cow": "ui_k_kuh", "talk": "ui_schnack"}
const GOLD := Color("#cc9843")
const SHADE := Color(0.475, 0.286, 0.227, 0.3)

var yard: Control
## Zuletzt angesehener Baum (Feld, Kuh, Schnack), Feld darin (6 = Truhe) und gewähltes Meisterstück.
var tree: int = 1
var pick: int = 0
var master: int = 0


func _init(owner_yard: Control) -> void:
	yard = owner_yard


func open() -> void:
	yard.mode = "talents"
	pick = 0
	var all: Array = _now()["talents"]
	for i: int in all.size():
		if _reason(all[i]) == "":
			pick = i
			break


func _view() -> Dictionary:
	return yard._view["me"]["talents"]


func _now() -> Dictionary:
	return _view()["trees"][tree]


func _reason(entry: Dictionary) -> String:
	return yard.game.reason_for({"type": "learn", "talent": entry["id"]})


func _chosen() -> int:
	var all: Array = _now()["masters"]
	for i: int in all.size():
		if int(all[i]["level"]) > 0:
			return i
	return -1


func _full() -> bool:
	return int(_now()["points"]) >= int(_now()["full"])


func turn(by: int) -> void:
	tree = posmod(tree + by, _view()["trees"].size())
	yard.mode = "talents"


func move(way: String) -> void:
	if yard.mode == "master":
		if way in ["left", "right"]:
			master = 1 if way == "right" else 0
		return
	match way:
		"left", "right":
			if pick < CHEST:
				pick = pick - pick % 2 + (1 if way == "right" else 0)
		"down":
			pick = mini(pick + 2, CHEST) if pick < CHEST else CHEST
		"up":
			pick = 4 if pick == CHEST else pick - 2 if pick >= 2 else pick


func confirm() -> void:
	if yard.mode == "master":
		_learn(_now()["masters"][master])
	elif pick < CHEST:
		_learn(_now()["talents"][pick])
	elif _full() or _chosen() >= 0:
		yard.mode = "master"
		master = maxi(0, _chosen())
	else:
		yard.refuse(Texts.reason("tree_not_full"))


func _learn(entry: Dictionary) -> void:
	var why: String = _reason(entry)
	if why != "":
		yard.refuse(why)
		return
	yard.game.act({"type": "learn", "talent": entry["id"]})


func hints() -> Array:
	var entry: Dictionary = _now()["masters"][master] if yard.mode == "master" else _now()["talents"][pick] if pick < CHEST else {}
	var out: Array = [[["ways"], Texts.say("UI_DO_CHOOSE"), 0]]
	if not entry.is_empty() and _reason(entry) == "":
		out.append([["a"], Texts.say("UI_DO_TAKE" if yard.mode == "master" else "UI_DO_LEARN"), 0])
	elif entry.is_empty() and (_full() or _chosen() >= 0):
		out.append([["a"], Texts.say("UI_DO_OPEN"), 0])
	if yard.mode == "talents":
		out.append([["page_prev", "page_next"], Texts.say("UI_DO_TREE"), 0])
	out.append([["b"], Texts.say("UI_BACK"), 0])
	return out


# --- Zeichnen ---------------------------------------------------------------------------------------

func draw() -> void:
	var pen: Pen = yard._pen
	yard._solid.append(WINDOW)
	pen.patch("ui_brett_truhe", WINDOW.position.x, WINDOW.position.y, WINDOW.size.x, WINDOW.size.y)
	pen.patch("ui_brett_hell", WINDOW.position.x + 3, WINDOW.position.y + 23, WINDOW.size.x - 6, 5)
	_tabs(pen)
	var talents: Array = _now()["talents"]
	var open_: Array = []
	for i: int in talents.size():
		var t: Dictionary = talents[i]
		var why: String = _reason(t)
		open_.append(int(t["level"]) > 0 or why in ["", Texts.reason("no_points")])
	for i: int in talents.size():
		var x: int = COLUMNS[i % 2]
		var r: int = i / 2
		if r < 2:
			_rope(pen, [Vector2(x, ROWS[r] + FIELD), Vector2(x, ROWS[r + 1])], open_[i + 2])
		else:
			var end: float = WINDOW.position.x + 78 + (23 if i % 2 == 1 else -23)
			_rope(pen, [Vector2(x, ROWS[r] + FIELD), Vector2(x, 224), Vector2(end, 224)], _full())
	for i: int in talents.size():
		_field(pen, i, talents[i], open_[i])
	_chest(pen)
	var free: int = _view()["points"]
	if free > 0:
		var x: float = WINDOW.position.x + 78
		pen.art("ui_freipunkt", x - 10, 82)
		pen.title(x + 7, 84, str(free), Pen.STRAW, 0, Pen.INK)
		pen.text(x, 96, Texts.say("UI_FREE_POINTS"), Pen.SAND, 0)
	if yard.mode == "master":
		_masters(pen)
	else:
		_sign(pen)
	# Auf dem Schild statt im Fenster läge das Kreuz auf den Reitern.
	var back := Rect2(WINDOW.end.x + 6, WINDOW.end.y - 15, 46, 15)
	yard._rim.button(pen, back, Texts.say("UI_BACK"), "b")
	yard._solid.append(back)


## Der offene Baum in der Mitte, links und rechts klein die beiden anderen mit ihrer Taste. Es geht rundum.
func _tabs(pen: Pen) -> void:
	var trees: Array = _view()["trees"]
	var x: float = WINDOW.position.x
	var y: float = WINDOW.position.y
	var key: float = yard._rim.cap_wide("page_prev")
	var ends: Array[float] = []
	for side: int in 2:
		var id: String = trees[posmod(tree + (1 if side == 1 else -1), trees.size())]["id"]
		var name: String = Texts.say("TREE_" + id.to_upper())
		var wide: float = ceilf(Pen.width(name))
		var cap_x: float = x + 4 if side == 0 else x + WINDOW.size.x - 4 - key
		var text_x: float = cap_x + key + 13 if side == 0 else cap_x - 2 - wide
		var icon_x: float = text_x - 7
		yard._rim.cap(pen, cap_x, y + 5, "page_prev" if side == 0 else "page_next")
		pen.centered(TREE_ICONS[id], icon_x, y + 11)
		pen.text(text_x, y + 9, name, Pen.SAND)
		ends.append(text_x + wide if side == 0 else icon_x - 6)
		if yard.mode == "talents":
			yard.zone("btn:page_prev" if side == 0 else "btn:page_next", Rect2(x + side * WINDOW.size.x / 2 + 2, y + 3, key + wide + 14, 18))
	var own: String = _now()["id"]
	var title: String = Texts.say("TREE_" + own.to_upper())
	var width: float = Pen.title_width(title) + 14
	# Ein langes Wort bekommt kein Symbol, sonst läge das Schild auf den Nachbarn.
	var room: float = ends[1] - ends[0] - 2
	var pictured: bool = width + 6 <= room
	if not pictured:
		width = Pen.title_width(title)
	var box: float = minf(maxf(width + 6, 38), room)
	var mid: float = floorf((ends[0] + ends[1]) / 2)
	pen.patch("ui_leinen", mid - box / 2, y + 2, box, 19)
	if pictured:
		pen.centered(TREE_ICONS[own], mid - width / 2 + 5, y + 11)
	pen.title(mid - width / 2 + (13 if pictured else 0), y + 7, title, Pen.INK)


## Erreicht = geflochtener Strick, sonst eine leere Kerbe.
func _rope(pen: Pen, points: Array, on: bool) -> void:
	for pass_: int in 2:
		for n: int in points.size() - 1:
			var from: Vector2 = points[n]
			var to: Vector2 = points[n + 1]
			var box := Rect2(Vector2(minf(from.x, to.x), minf(from.y, to.y)), (to - from).abs())
			if pass_ == 0:
				var grow: int = 2 if on else 1
				pen.fill(box.position.x - grow, box.position.y - grow, box.size.x + 2 * grow + 1, box.size.y + 2 * grow + 1, Pen.INK)
				continue
			var length: int = int(maxf(box.size.x, box.size.y))
			for i: int in length + 1:
				var p: Vector2 = from + (to - from).normalized() * i
				if on:
					pen.fill(p.x - 1, p.y - 1, 3, 3, Pen.STRAW if i % 4 < 2 else GOLD)
				elif i % 4 < 2:
					pen.fill(p.x, p.y, 1, 1, Pen.BROWN)


func _field(pen: Pen, i: int, t: Dictionary, unlocked: bool) -> void:
	var x: float = COLUMNS[i % 2] - FIELD / 2
	var y: float = ROWS[i / 2]
	var level: int = t["level"]
	var kind: String = "voll" if level >= int(t["max"]) else "offen" if unlocked else "zu"
	var grow: int = 2 if kind == "voll" else 0
	if i == pick and yard.mode == "talents":
		pen.patch("ui_wahl", x - grow - 3, y - grow - 3, FIELD + 2 * grow + 6, FIELD + 2 * grow + 6)
	pen.art("ui_talentfeld_" + kind, x - grow, y - grow)
	pen.art(("ui_talentzu_" if kind == "zu" else "ui_talent_") + str(t["id"]), x + 4, y + 4)
	if kind == "zu":
		pen.art("ui_schloss", x - 3, y - 3)
	elif kind == "voll":
		pen.fill(x - 5, y - 5, 13, 11, Pen.INK)
		pen.fill(x - 4, y - 4, 11, 9, Pen.WHITE)
		pen.centered("ui_haken", x + 1, y + 1)
	var cx: float = x + FIELD - 13
	var cy: float = y + FIELD - 7
	pen.fill(cx, cy, 18, 11, Pen.INK)
	pen.fill(cx + 1, cy + 1, 16, 9, Pen.DARK if kind == "zu" else Pen.STRAW if kind == "voll" else Pen.WHITE)
	pen.text(cx + 9.5, cy + 3, "%d/%d" % [level, t["max"]], Pen.SAND if kind == "zu" else Pen.INK, 0)
	if yard.mode == "talents":
		yard.zone("talent:%d" % i, Rect2(x - 2, y - 2, FIELD + 7, FIELD + 6))
		var why: String = _reason(t)
		yard.tip(Rect2(x - 2, y - 2, FIELD + 7, FIELD + 6), Texts.say("TRAIT_" + str(t["id"]).to_upper()) + "\n" + (why if why != "" else Texts.say("UI_TIP_LEARN")))


func _chest(pen: Pen) -> void:
	var x: float = WINDOW.position.x + 56
	var y: float = 203
	var open_: bool = _full() or _chosen() >= 0
	if pick == CHEST and yard.mode == "talents":
		pen.patch("ui_wahl", x - 5, y - 5, 54, 54)
	if open_:
		pen.art("ui_meistertruhe_offen", x - 2, y - 2)
	else:
		pen.art("ui_meistertruhe_zu", x, y)
	if yard.mode == "talents":
		yard.zone("talent:%d" % CHEST, Rect2(x - 2, y - 2, 48, 48))


## Holzschild neben der gewählten Reihe: Name, ein Satz, Stufe und warum es gerade nicht geht.
func _sign(pen: Pen) -> void:
	var name: String = Texts.say("UI_MASTER")
	var lines: Array[String] = []
	var foot: Array[String] = []
	var y: float = 196
	if pick < CHEST:
		var t: Dictionary = _now()["talents"][pick]
		name = Texts.say("TRAIT_" + str(t["id"]).to_upper())
		lines = Pen.wrap(Texts.say(t["hint"]["key"], t["hint"]["args"]), 108)
		foot.append(Texts.say("UI_TALENT_LEVEL", {"n": t["level"], "max": t["max"]}))
		var why: String = _reason(t)
		if why != "" and int(t["level"]) < int(t["max"]):
			foot.append_array(Pen.wrap(why, 108))
		y = ROWS[pick / 2] - 3
	else:
		lines = Pen.wrap(Texts.say("UI_MASTER_HINT"), 108)
		if not (_full() or _chosen() >= 0):
			foot = Pen.wrap(Texts.reason("tree_not_full"), 108)
	var wide: float = Pen.title_width(name)
	for l: String in lines + foot:
		wide = maxf(wide, ceilf(Pen.width(l)))
	wide += 16
	var high: float = 22 + Pen.LINE * (lines.size() + foot.size()) + (3 if not foot.is_empty() else 0)
	var x: float = WINDOW.end.x + 6
	pen.patch("ui_leinen", x, y, wide, high)
	var tip: float = clampf(ROWS[pick / 2] + 16 if pick < CHEST else 224, y + 8, y + high - 8)
	for j: int in 6:
		pen.fill(x - j, tip - 5 + j, 1, 11 - 2 * j, Pen.LINEN)
		pen.fill(x - j, tip - 6 + j, 1, 1, Pen.INK)
		pen.fill(x - j, tip + 6 - j, 1, 1, Pen.INK)
	yard._solid.append(Rect2(x, y, wide, high))
	pen.title(x + 8, y + 5, name, Pen.INK)
	for i: int in lines.size():
		pen.text(x + 8, y + 18 + Pen.LINE * i, lines[i], Pen.BROWN)
	for i: int in foot.size():
		pen.text(x + 8, y + 21 + Pen.LINE * (lines.size() + i), foot[i], Pen.INK)


func _masters(pen: Pen) -> void:
	var box: Rect2 = MASTERS
	yard._solid.append(box)
	pen.patch("ui_brett_truhe", box.position.x, box.position.y, box.size.x, box.size.y)
	var head: String = Texts.say("UI_MASTER")
	var half: float = floorf(Pen.title_width(head) / 2) + 8
	var mid: float = box.position.x + box.size.x / 2
	pen.patch("ui_brett", mid - half, box.position.y + 4, 2 * half, 15)
	pen.title(mid, box.position.y + 8, head, Pen.LINEN, 0, Pen.INK)
	for i: int in 2:
		var m: Dictionary = _now()["masters"][i]
		var card := Rect2(box.position.x + 8 + i * 98, box.position.y + 27, 92, 128)
		if i == master:
			pen.patch("ui_wahl", card.position.x - 3, card.position.y - 3, card.size.x + 6, card.size.y + 6)
		pen.patch("ui_leinen", card.position.x, card.position.y, card.size.x, card.size.y)
		if i != master:
			# Die andere Karte liegt wie in der Vorlage im Schatten.
			pen.fill(card.position.x + 1, card.position.y + 1, card.size.x - 2, card.size.y - 2, SHADE)
		var picture: String = "ui_meister_" + str(m["id"])
		var high: float = Art.entry(picture)["size"][1]
		pen.fill(card.position.x + 3, card.position.y + 3, 86, high + 2, Pen.INK)
		pen.art(picture, card.position.x + 4, card.position.y + 4)
		var y: float = card.position.y + high + 9
		var names: Array[String] = _two_lines(Texts.say("TRAIT_" + str(m["id"]).to_upper()), 86)
		for j: int in names.size():
			pen.title(card.position.x + 46, y + 11 * j, names[j], Pen.INK, 0)
		y += 11 * names.size() + 3
		var kind: String = Texts.say("UI_MASTER_ACTIVE" if m["active"] else "UI_MASTER_PASSIVE")
		var tag: float = ceilf(Pen.width(kind)) + 12
		pen.fill(card.position.x + 46 - tag / 2, y, tag, 11, Pen.INK)
		pen.fill(card.position.x + 47 - tag / 2, y + 1, tag - 2, 9, Pen.RED if m["active"] else Color("#327345"))
		pen.text(card.position.x + 46, y + 3, kind, Pen.WHITE, 0)
		y += 15
		for line: String in Pen.wrap(Texts.say(m["hint"]["key"], m["hint"]["args"]), 84):
			pen.text(card.position.x + 46, y, line, Pen.BROWN, 0)
			y += 8
		if int(m["level"]) > 0:
			pen.fill(card.position.x - 2, card.position.y - 2, 13, 11, Pen.INK)
			pen.fill(card.position.x - 1, card.position.y - 1, 11, 9, Pen.WHITE)
			pen.centered("ui_haken", card.position.x + 4, card.position.y + 4)
		yard.zone("master:%d" % i, card)


static func _two_lines(name: String, wide: float) -> Array[String]:
	if Pen.title_width(name) <= wide or not name.contains(" "):
		return [name]
	var words: PackedStringArray = name.split(" ")
	var first: String = words[0]
	var n: int = 1
	while n < words.size() - 1 and Pen.title_width(first + " " + words[n]) <= wide:
		first += " " + words[n]
		n += 1
	return [first, " ".join(words.slice(n))]
