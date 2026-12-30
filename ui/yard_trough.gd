extends RefCounted
## Winterfutter: drei Regler für Heu, Hafer und Roggen, zusammen immer hundert Prozent. Bis „So füttern“ ist alles Vorschau.
## Gerechnet wird in core/fodder.gd, den Betrieb („feed“) hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Goods := preload("res://ui/pages/goods.gd")
const Fodder := preload("res://core/fodder.gd")
const Reserve := preload("res://core/reserve.gd")

const ROWS: Array[String] = ["hay", "oats", "rye"]
const WIDE: int = 264
const HIGH: int = 201
const TOP: int = 58
const ROW_HIGH: int = 33

var yard: Control
var pick: int = 0
## Die Vorschau, wie im Zug: {"rye": Prozent, "oats": Prozent}, der Rest ist Heu.
var shares: Dictionary = {}
## Die Rückfrage, wenn danach Saat oder Essen fehlt.
var asking: bool = false
## [Hof, Runde], in der zur Rückfrage „Nein“ kam: So lange bleibt die Vorschau für den Nachkauf stehen.
var held: Array = []


func _init(owner_yard: Control) -> void:
	yard = owner_yard


func open() -> void:
	pick = 0
	asking = false
	if held != [yard._view["farm"], yard._view["round"]]:
		held = []
		shares = _chosen()
	yard.window = {"wide": WIDE, "tiles": [], "shed": []}
	yard.mode = "feed"


## Was für diesen Winter gilt.
func _chosen() -> Dictionary:
	var now: Dictionary = Words.fodder_now(yard._view)["share"]
	return {"rye": now["rye"], "oats": now["oats"]}


## Einen Schritt mehr oder weniger von einer Sorte. Getreide nimmt vom Heu und gibt ans Heu; ist keins mehr da, nimmt es vom
## anderen Getreide. Heu nimmt erst vom Roggen, dann vom Hafer, und gibt an das Getreide, das schon gewählt ist, sonst an
## den Hafer. Geht nichts, bleibt alles, wie es ist.
static func turn(from: Dictionary, good: String, up: bool) -> Dictionary:
	var out: Dictionary = from.duplicate()
	var hay: int = Fodder.hay_share(from)
	if good == "hay" and up:
		var take: String = "rye" if int(from["rye"]) > 0 else "oats"
		out[take] = maxi(0, int(from[take]) - Fodder.STEP)
	elif good == "hay" and hay > 0:
		out["rye" if int(from["rye"]) > 0 and int(from["oats"]) == 0 else "oats"] += Fodder.STEP
	elif good != "hay" and not up:
		out[good] = maxi(0, int(from[good]) - Fodder.STEP)
	elif good != "hay" and int(from[good]) < 100:
		if hay == 0:
			out["oats" if good == "rye" else "rye"] -= Fodder.STEP
		out[good] += Fodder.STEP
	return out


func offer() -> Dictionary:
	var me: Dictionary = yard._view["me"]
	return Fodder.offer(yard.game.data, me, me["fodder"]["bundles"], yard._view["season"], shares)


## Warum sich diese Verteilung gerade nicht wählen lässt, "" = sie lässt sich.
func reason() -> String:
	if yard._view["me"]["fodder"]["reason"] != "":
		return Texts.reason(yard._view["me"]["fodder"]["reason"])
	return Texts.say("UI_FODDER_SET") if shares == _chosen() else ""


func can_turn(i: int, up: bool) -> bool:
	return yard._view["me"]["fodder"]["reason"] == "" and turn(shares, ROWS[i], up) != shares


func move(way: String) -> void:
	if asking:
		return
	if way in ["up", "down"]:
		pick = posmod(pick + (1 if way == "down" else -1), ROWS.size())
	elif can_turn(pick, way == "right"):
		shares = turn(shares, ROWS[pick], way == "right")
	elif yard._view["me"]["fodder"]["reason"] != "":
		yard.refuse(reason())


func confirm() -> void:
	if not asking:
		if reason() != "":
			yard.refuse(reason())
			return
		if warning(yard._view, offer()) != "":
			asking = true
			return
	asking = false
	held = []
	yard.game.act({"type": "feed", "rye": shares["rye"], "oats": shares["oats"]})


## Einen Schritt zurück. false = das Fenster geht zu.
func back() -> bool:
	var was: bool = asking
	if was:
		held = [yard._view["farm"], yard._view["round"]]
	asking = false
	return was


func hints() -> Array:
	if asking:
		return [[["a"], Texts.say("UI_ASK_FODDER_YES"), 0], [["b"], Texts.say("UI_NO"), 0]]
	var out: Array = [[["ways"], Texts.say("UI_DO_SPREAD"), 0]]
	if reason() == "":
		out.append([["a"], Texts.say("UI_FEED"), 0])
	return out + [[["b"], Texts.say("UI_BACK"), 0]]


## Was in einer Zeile steht: fürs Vieh, im Lager und was davon frei ist, was für Saat und Küche liegen bleiben muss.
## Gerechnet mit der Vorschau, denn was das Vieh frisst, verschiebt das Essen zwischen Roggen und Hafer. red = das Vieh braucht
## mehr, als frei ist; vor dem Herbst nie, die Ernte kommt noch.
static func row(v: Dictionary, o: Dictionary, good: String) -> Dictionary:
	var stock: int = v["me"]["stock"][good]
	var free: int = stock
	var kept: String = Texts.say("UI_FODDER_ONLY")
	if good != "hay":
		var beside: Dictionary = Reserve.beside(v["me"]["stock"], v["me"]["reserve"], o)[good]
		free = beside["free"]
		var parts: Array = [["UI_KEEP_SEED", beside["seed"]], ["UI_KEEP_FOOD", beside["food"]]].filter(func(p: Array) -> bool: return int(p[1]) > 0)
		kept = Texts.say("UI_FODDER_KEPT", {"what": ", ".join(parts.map(func(p: Array) -> String: return Texts.say(p[0], {"n": p[1]})))}) if not parts.is_empty() else ""
	return {"need": Texts.say("UI_FODDER_NEED", {"n": o["need"][good], "unit": Words.unit(good)}), "have": Texts.say("UI_FODDER_HAVE", {"n": stock, "free": free}), "kept": kept,
		"red": Fodder.check_season(v["season"]) == "" and int(o["need"][good]) > free}


## Wonach beim Übernehmen gefragt wird, "" = nach nichts. Gefragt wird genau dann, wenn eine Zeile rot ist.
static func warning(v: Dictionary, o: Dictionary) -> String:
	var missing: Array = Words.fodder_missing(v, o)
	return Texts.say(_cost_key("UI_ASK_FODDER_HAY", "UI_ASK_FODDER", missing), {"what": Words.amounts(missing)}) if not missing.is_empty() else ""


## Fehlt nur Heu, geht es nur ums Vieh: Dann verspricht der Text nichts über Saat und Küche.
static func _cost_key(hay_only: String, key: String, missing: Array) -> String:
	return hay_only if missing.all(func(m: Array) -> bool: return m[0] == "hay") else key


## Die Zeile unter den Reglern, die sagt, was noch zu kaufen ist.
static func cost_line(missing: Array, cost: int) -> String:
	return Texts.say(_cost_key("UI_FODDER_COST_HAY", "UI_FODDER_COST", missing), {"what": Words.amounts(missing), "money": cost})


# --- Zeichnen ---------------------------------------------------------------------------------------

func frame() -> Rect2:
	return Rect2(yard.room().x - 2 - WIDE if yard._tiles.right_side() else 2.0, TOP, WIDE, HIGH)


func draw() -> void:
	var pen: Pen = yard._pen
	var box: Rect2 = frame()
	var x: float = box.position.x
	var y: float = box.position.y
	yard._solid.append(box)
	pen.patch("ui_brett_truhe", x, y, WIDE, HIGH)
	pen.patch("ui_brett_hell", x + 3, y + 5, WIDE - 6, 7)
	var name: String = Texts.say("UI_FODDER")
	var half: int = (int(Pen.title_width(name)) + 14) / 2
	pen.patch("ui_brett", x + WIDE / 2 - half, y + 3, 2 * half, 15)
	pen.title(x + WIDE / 2, y + 7, name, Pen.LINEN, 0, Pen.INK)
	var o: Dictionary = offer()
	for i: int in ROWS.size():
		_row(pen, i, o, Rect2(x + 6, y + 22 + i * (ROW_HIGH + 2), WIDE - 12, ROW_HIGH))
	_result(pen, x + WIDE / 2, y + 131, o)
	if asking:
		return
	yard._rim.button(pen, Rect2(x + 6, y + HIGH - 20, 84, 15), Texts.say("UI_FEED"), "a", reason(), "knopf_messing")
	yard._rim.button(pen, Rect2(box.end.x - 6 - 60, y + HIGH - 20, 60, 15), Texts.say("UI_BACK"), "b")
	yard._rim.close_button(pen, box.end.x, y)


func _row(pen: Pen, i: int, o: Dictionary, box: Rect2) -> void:
	var good: String = ROWS[i]
	var chosen: bool = i == pick and not asking
	var x: float = box.position.x
	var y: float = box.position.y
	if chosen:
		pen.patch("ui_wahl", x - 2, y - 2, box.size.x + 4, box.size.y + 4)
	pen.patch("ui_leinen" if chosen else "ui_brett_hell", x, y, box.size.x, box.size.y)
	var ink: Color = Pen.INK if chosen else Pen.WHITE
	var dark: Color = Color.TRANSPARENT if chosen else Pen.INK
	pen.fill(x + 3, y + 2, 24, box.size.y - 4, Pen.INK)
	pen.fill(x + 4, y + 3, 22, box.size.y - 6, Pen.DARK)
	pen.centered(Goods.ICONS[good], x + 15, y + floorf(box.size.y / 2))
	pen.title(x + 31, y + 8, Words.good(good), ink, -1, dark)
	pen.title(x + 116, y + 8, "%d %%" % o["share"][good], ink, 0, dark)
	var said: Dictionary = row(yard._view, o, good)
	pen.text(x + 157, y + 5, said["need"], ink, -1, dark)
	pen.text(x + 157, y + 14, said["have"], ink if not said["red"] else Pen.DEEP_RED if chosen else Pen.WARN, -1, dark)
	pen.text(x + 31, y + 24, said["kept"], Pen.BROWN if chosen else Pen.SAND, -1, dark)
	if asking:
		return
	if not chosen:
		yard.zone("row:%d" % i, box)
	for up: bool in [false, true]:
		var at := Vector2(x + (137 if up else 79), y + 5)
		var free: bool = can_turn(i, up)
		yard._rim.button(pen, Rect2(at, Vector2(16, 15)), "", ("more:%d" if up else "less:%d") % i, "" if free else " ")
		_sign(pen, at, up, Pen.WHITE if free else Pen.SAND)


## − oder + so groß wie die Zahl daneben. Die Schrift hat beides nur klein.
func _sign(pen: Pen, at: Vector2, up: bool, color: Color) -> void:
	for down: int in [1, 0]:
		var tint: Color = Pen.INK if down == 1 else color
		pen.fill(at.x + 4, at.y + 6 + down, 8, 2, tint)
		if up:
			pen.fill(at.x + 7, at.y + 3 + down, 2, 8, tint)


## Was es bringt, mit dem, was heute im Lager liegt. Steht immer da, auch wenn es nichts ist: So sieht man, dass Mischen lohnt.
func _result(pen: Pen, mid: float, y: float, o: Dictionary) -> void:
	pen.title(mid, y, bonus(o["milk_now"], o["health_now"]), Pen.GOOD if int(o["milk_now"]) + int(o["health_now"]) > 0 else Pen.SAND, 0, Pen.INK)
	var lines: Array[String] = []
	if yard._view["me"]["fodder"]["reason"] != "":
		lines.append(Texts.say("UI_FODDER_LATER"))
	elif [o["milk"], o["health"]] != [o["milk_now"], o["health_now"]]:
		lines.append(Texts.say("UI_FODDER_FULL", {"bonus": bonus(o["milk"], o["health"], ", ")}))
	var missing: Array = Words.fodder_missing(yard._view, o)
	if not missing.is_empty():
		var cost: int = missing.reduce(func(sum: int, m: Array) -> int: return sum + int(Words.quote(yard.game.data, yard._view, m[0], m[1], true)["total"]), 0)
		lines.append_array(Pen.wrap(cost_line(missing, cost), WIDE - 16))
	if lines.size() < 4 and yard._view["me"]["fodder"]["reason"] == "" and shares == _chosen():
		lines.append(reason())
	for i: int in lines.size():
		pen.text(mid, y + 12 + i * Pen.LINE, lines[i], Pen.SAND, 0, Pen.INK)


static func bonus(milk: int, health: int, between: String = "   ") -> String:
	return Texts.say("UI_FODDER_MILK", {"n": milk}) + between + Texts.say("UI_FODDER_HEALTH", {"n": health})


## Über allem: die Rückfrage.
func draw_ask(pen: Pen) -> void:
	if not asking:
		return
	var rows: Array[String] = Pen.wrap(warning(yard._view, offer()), 148)
	var high: int = 32 + rows.size() * Pen.LINE
	var x: float = frame().position.x + floorf((WIDE - 160) / 2.0)
	var y: float = TOP + 34
	pen.patch("ui_leinen", x, y, 160, high)
	pen.patch("ui_wahl", x - 3, y - 3, 166, high + 6)
	for i: int in rows.size():
		pen.text(x + 80, y + 7 + i * Pen.LINE, rows[i], Pen.INK, 0)
	yard._rim.button(pen, Rect2(x + 4, y + high - 19, 100, 15), Texts.say("UI_ASK_FODDER_YES"), "a", "", "knopf_messing")
	yard._rim.button(pen, Rect2(x + 108, y + high - 19, 48, 15), Texts.say("UI_NO"), "b")
