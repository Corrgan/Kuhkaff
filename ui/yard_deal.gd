extends RefCounted
## Fragen und Bangen: links, um wen es geht und woraus die Chance besteht, rechts die Punkte dazu. Antrag im Krug und Lehrstelle.
## Was darin steht, sagt die Seite (tavern.gd, people.gd) mit deal(); den Betrieb („deal“) hält yard.gd.

const Sound := preload("res://ui/sound.gd")
const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Texts := preload("res://io/texts.gd")

const WINDOW := Rect2(2, 58, 262, 160)
const PAGES: Dictionary = {"tavern": preload("res://ui/pages/tavern.gd"), "people": preload("res://ui/pages/people.gd")}

var yard: Control
var page: String = ""
var id: int = 0
var pick: int = 0
## Was dazugenommen ist: {Kennung: true}
var on: Dictionary = {}


func _init(owner_yard: Control) -> void:
	yard = owner_yard


func open(from: String, who: int) -> void:
	page = from
	id = who
	pick = 0
	on = {}
	yard.mode = "deal"


func spec() -> Dictionary:
	return PAGES[page].deal(yard.game, yard._view, id, pick, on)


func move(way: String) -> void:
	if way in ["up", "down"]:
		pick = posmod(pick + (1 if way == "down" else -1), spec()["rows"].size())


func confirm() -> void:
	var row: Dictionary = spec()["rows"][pick]
	if row["reason"] != "":
		yard.refuse(row["reason"])
	elif row.has("toggle"):
		on[row["toggle"]] = not on.get(row["toggle"], false)
	else:
		yard.mode = "tiles"
		yard.game.act(row["move"])


## X: das Zugesteckte an oder ab.
func quick() -> void:
	var extra: Dictionary = spec()["extra"]
	if not extra.is_empty():
		on[extra["id"]] = not on.get(extra["id"], false)


func hints() -> Array:
	var s: Dictionary = spec()
	if s.is_empty():
		return []
	var row: Dictionary = s["rows"][pick]
	var out: Array = [[["ways"], Texts.say("UI_DO_CHOOSE"), 0]]
	if row["reason"] == "":
		var word: String = s["go"] if not row.has("toggle") else Texts.say("UI_DO_WITHOUT" if on.get(row["toggle"], false) else "UI_DO_WITH")
		out.append([["a"], word, 0])
	if not s["extra"].is_empty():
		out.append([["x"], Texts.say("UI_DO_WITHOUT" if s["extra"]["on"] else "UI_DO_SLIP"), 0])
	out.append([["b"], Texts.say("UI_BACK"), 0])
	if out.size() < 4:
		out.append([["info"], Texts.say("UI_DO_INFO"), 0])
	return out


func draw() -> void:
	var s: Dictionary = spec()
	if s.is_empty():
		return
	var pen: Pen = yard._pen
	var x: float = WINDOW.position.x
	var y: float = WINDOW.position.y
	yard._solid.append(WINDOW)
	pen.patch("ui_brett_truhe", x, y, WINDOW.size.x, WINDOW.size.y)
	_sheet(pen, x + 6, y + 6, s)
	var left: float = x + 101
	var wide: float = WINDOW.end.x - 6 - left
	var extra: Dictionary = s["extra"]
	var high: int = 36 if extra.is_empty() else 25
	for i: int in s["rows"].size():
		_row(pen, i, s["rows"][i], Rect2(left, y + 7 + i * (high + 1), wide, high), s["warning"])
	if not extra.is_empty():
		_extra(pen, Rect2(left, y + 112, wide, WINDOW.end.y - 6 - (y + 112)), extra)
	yard._rim.close_button(pen, WINDOW.end.x + 12, y - 2)


func _sheet(pen: Pen, x: float, y: float, s: Dictionary) -> void:
	pen.patch("ui_leinen", x, y, 92, WINDOW.size.y - 12)
	var face: Array = Art.entry(s["face"])["size"]
	var at: float = x + floorf((92 - float(face[0])) / 2)
	pen.fill(at - 1, y + 3, float(face[0]) + 2, float(face[1]) + 2, Pen.INK)
	pen.art(s["face"], at, y + 4)
	var line: float = y + float(face[1]) + 9
	pen.title(x + 46, line, yard._name(s["name"]), Pen.INK, 0)
	pen.text(x + 46, line + 11, Pen.fit(s["sub"], 88), Pen.BROWN, 0)
	pen.fill(x + 5, line + 20, 82, 1, Pen.BROWN)
	line += 24
	# Höchstens so viele Zeilen, wie bis zur Chance passen. Der Rest steht im Info-Blatt.
	var room: int = mini(s["facts"].size(), int((y + 128 - line) / 9))
	for i: int in room:
		var value: String = s["facts"][i][1]
		pen.text(x + 6, line + 9 * i, Pen.fit(s["facts"][i][0], 76 - Pen.width(value)), Pen.INK)
		pen.text(x + 86, line + 9 * i, value, Pen.INK, 1)
	pen.fill(x + 5, y + 131, 82, 1, Pen.INK)
	pen.text(x + 6, y + 137, Texts.say("UI_CHANCE"), Pen.INK)
	pen.title(x + 86, y + 135, "%d %%" % int(s["chance"]), Pen.INK, 1)


func _row(pen: Pen, i: int, row: Dictionary, box: Rect2, warning: Array) -> void:
	var chosen: bool = i == pick
	if chosen:
		pen.patch("ui_wahl", box.position.x - 2, box.position.y - 2, box.size.x + 4, box.size.y + 4)
	pen.patch("ui_leinen" if chosen else "ui_brett_hell", box.position.x, box.position.y, box.size.x, box.size.y)
	var ink: Color = Pen.INK if chosen else Pen.WHITE
	var soft: Color = Pen.BROWN if chosen else Pen.SAND
	var dark: Color = Color.TRANSPARENT if chosen else Pen.INK
	var x: float = box.position.x
	var y: float = box.position.y
	pen.fill(x + 3, y + 2, 24, box.size.y - 4, Pen.INK)
	pen.fill(x + 4, y + 3, 22, box.size.y - 6, Pen.SAND)
	pen.centered(row["icon"], x + 15, y + floorf(box.size.y / 2))
	pen.title(x + 31, y + 4, row["title"], ink, -1, dark)
	pen.text(x + 31, y + 16, row["sub"], soft, -1, dark)
	if row.get("toggle", "") == "brag" and not warning.is_empty():
		pen.art("ui_warnung", x + 31 + Pen.width(row["sub"]) + 5, y + 13)
		pen.text(x + 31, y + 25, "%s %s" % [warning[0], warning[1]], soft, -1, dark)
	if row["right"] != "":
		if row.has("toggle"):
			pen.text(box.end.x - 5, y + 5, row["right"], ink, 1, dark)
		else:
			pen.title(box.end.x - 5, y + 8, row["right"], ink, 1, dark)
	if row.has("toggle") and on.get(row["toggle"], false):
		pen.fill(box.end.x - 15, y + 14, 11, 9, Pen.WHITE)
		pen.centered("ui_haken", box.end.x - 10, y + 19)
	if row["reason"] != "":
		pen.fill(x + 1, y + 1, box.size.x - 2, box.size.y - 2, Color(Pen.INK, 0.4))
	yard.zone("row:%d" % i, box)
	yard.tip(box, row["sub"] + ("\n" + row["reason"] if row["reason"] != "" else ""))


func _extra(pen: Pen, box: Rect2, extra: Dictionary) -> void:
	pen.fill(box.position.x, box.position.y, box.size.x, box.size.y, Pen.INK)
	pen.fill(box.position.x + 1, box.position.y + 1, box.size.x - 2, box.size.y - 2, Pen.DARK)
	var x: float = box.position.x + 4
	var y: float = box.position.y + 3
	var key: float = yard._rim.cap(pen, x, y, "x")
	pen.text(x + key + 4, y + 3, extra["title"], Pen.WHITE)
	pen.text(box.end.x - 5, y + 3, extra["right"], Pen.STRAW, 1)
	if extra["on"]:
		pen.fill(x + key + 8 + Pen.width(extra["title"]), y + 1, 11, 9, Pen.WHITE)
		pen.centered("ui_haken", x + key + 13 + Pen.width(extra["title"]), y + 6)
	pen.art("ui_warnung", x + 2, y + 18)
	for i: int in extra["warning"].size():
		pen.text(x + 17, y + 17 + 8 * i, extra["warning"][i], Pen.SAND)
	yard.zone("btn:x", box)
