extends SceneTree
## Die Seite „Hof“ im Talentfenster, der vierte Platz fürs Nebenbei und der Satz im Erbfall, nur mit einem Gerät: mouse, keys oder pad.
## Die Sicht me.hof ist nachgebildet, damit hier nur die Oberfläche geprüft wird. Nur _real spielt mit dem echten Kern.
## Aufruf: godot --headless --path . --script res://tests/ui_hof.gd -- --device pad      mit Bildern (braucht Bildschirm oder Xvfb): --shots out/hof

const Args := preload("res://tools/args.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Match := preload("res://ui/match.gd")
const Pen := preload("res://ui/pen.gd")
const Texts := preload("res://io/texts.gd")
const Saves := preload("res://io/saves.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const Settings := preload("res://io/settings.gd")
const Main := preload("res://ui/main.tscn")
const Run := preload("res://tests/run.gd")

const IDS: Array[String] = ["hb_walls", "hb_regular", "hb_servants", "hb_standing", "hb_house", "hb_oldlaw", "hb_neighbor", "hb_kin", "hb_fourth", "hb_school", "hb_land", "hb_orders"]


## Eine Partie, deren Sicht den Hof-Baum schon kennt.
class HofMatch extends Match:
	var hof: Dictionary = {}
	var slots: int = 3
	var sent: Array = []

	func view(farm: int) -> Dictionary:
		var v: Dictionary = super.view(farm)
		v["me"].erase("hof")
		if not hof.is_empty():
			v["me"]["hof"] = hof.duplicate(true)
			for t: Dictionary in v["me"]["hof"]["talents"]:
				t["reason"] = _why(t)
		v["me"]["sidelines"]["free"] += slots - int(v["me"]["sidelines"]["slots"])
		v["me"]["sidelines"]["slots"] = slots
		return v

	func _why(t: Dictionary) -> String:
		var spent: int = hof["talents"].reduce(func(sum: int, o: Dictionary) -> int: return sum + int(o["level"]), 0)
		if int(t["level"]) >= int(t["max"]):
			return "talent_full"
		return "row_locked" if spent < [0, 3, 6][int(t["row"]) - 1] else "no_points" if int(hof["points"]) == 0 else ""

	func check(move: Dictionary) -> String:
		return _why(_entry(move["talent"])) if move["type"] == "learn_hof" else super.check(move)

	func submit(move: Dictionary) -> Dictionary:
		if move["type"] != "learn_hof":
			return super.submit(move)
		sent.append(move["talent"])
		_entry(move["talent"])["level"] += 1
		hof["points"] -= 1
		return {"ok": true, "events": [{"key": "HOF_LEARNED", "args": {"name": "TRAIT_" + str(move["talent"]).to_upper(), "n": _entry(move["talent"])["level"]}}]}

	func _entry(id: String) -> Dictionary:
		return hof["talents"].filter(func(t: Dictionary) -> bool: return t["id"] == id)[0]


var main: Control
var hand: Driver
var play: HofMatch
var folder: String = ""
var checks: int = 0
var problems: Array = []


func _initialize() -> void:
	_go()


func ok(good: bool, what: String) -> void:
	checks += 1
	if not good:
		problems.append(what)


func same(got: Variant, want: Variant, what: String) -> void:
	ok(got == want, "%s: erwartet %s, bekommen %s" % [what, want, got])


func _go() -> void:
	var args: Dictionary = Args.parse({"device": "pad", "shots": "", "saves": "user://test_hof_%d" % OS.get_process_id()})
	if args.is_empty():
		quit(2)
		return
	var watch := Run.ErrorWatch.new()
	OS.add_logger(watch)
	folder = args["shots"]
	Saves.folder = args["saves"]
	Journal.folder = Saves.folder.path_join("protokolle")
	Report.folder = Saves.folder.path_join("berichte")
	Settings.path = Saves.folder.path_join("einstellungen.json")
	main = Main.instantiate()
	root.add_child(main)
	hand = Driver.new(self, main, args["device"])
	await hand.arrive()
	for part: Callable in [_page, _bands, _missing, _side, _heir, _real]:
		await part.call()
		if hand.trouble != "":
			problems.append("%s: %s" % [part.get_method(), hand.trouble])
			hand.trouble = ""
	problems.append_array(watch.errors.slice(0, 5))
	print("BESTANDEN, %d Prüfungen" % checks if problems.is_empty() else "FEHLGESCHLAGEN\n    " + "\n    ".join(problems.slice(0, 20)))
	OS.remove_logger(watch)
	quit(0 if problems.is_empty() else 1)


func shot(name: String) -> void:
	if folder == "":
		return
	DirAccess.make_dir_recursive_absolute(folder)
	await hand.frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func yard() -> Control:
	return main.game.yard


## points = freie Hofpunkte, levels = was schon gelernt ist, je Kennung.
func _start(points: int, levels: Dictionary = {}, slots: int = 3) -> void:
	await hand.begin(7, 1, 4)
	play = HofMatch.new()
	play.data = main.data
	play.session = main.game.play.session
	play.humans = main.game.play.humans
	play.feed = main.game.play.feed
	play.reports = main.game.play.reports
	play.slots = slots
	play.hof = {"xp": 312, "points": points, "xp_next": 432, "talents": []}
	for i: int in IDS.size():
		var n: int = {"hb_walls": 2, "hb_regular": 5, "hb_servants": 8, "hb_standing": 2, "hb_house": 10, "hb_oldlaw": 15, "hb_neighbor": 5, "hb_kin": 120, "hb_school": 25}.get(IDS[i], 1)
		# Verkehrt herum, denn auf die Reihenfolge der Sicht ist kein Verlass.
		play.hof["talents"].push_front({"id": IDS[i], "row": i / 4 + 1, "col": i % 4, "level": levels.get(IDS[i], 0), "max": 1 if i >= 8 else 2, "reason": "",
			"hint": {"key": "TRAIT_%s_HINT" % IDS[i].to_upper(), "args": {"n": n, "money": n}}})
	main._begin(play)
	await hand.until_free()


func _to(id: String) -> void:
	for i: int in 4:
		if yard().talents._now()["id"] == id:
			return
		await hand.command("page_next")
	hand.fail("Seite %s nicht erreicht" % id)


## Ein Feld der Hof-Seite anwählen und drücken.
func _learn(id: String) -> void:
	var want: int = IDS.find(id)
	if hand.device == "mouse":
		await hand._click_at(hand._spot(yard().zones["talent:%d" % want]))
	else:
		for way: String in ["up", "up", "left", "left", "left"]:
			await hand.command(way)
		for i: int in want / 4:
			await hand.command("down")
		for i: int in want % 4:
			await hand.command("right")
		same(yard().talents.pick, want, "Feld " + id + " angewählt")
		await hand.command("a")
	await hand.settle()


func _level(id: String) -> int:
	return play._entry(id)["level"]


## Öffnen, blättern, lernen, gesperrt, voll. Am Rand geht es nicht weiter.
func _page() -> void:
	await _start(7)
	await hand.option("people", "talents")
	var seen: Array = []
	for i: int in 4:
		seen.append(yard().talents._now()["id"])
		await hand.command("page_next")
	seen.sort()
	same(seen, ["cow", "field", "hof", "talk"], "vier Seiten, rundum")
	await _to("hof")
	await _learn("hb_house")
	same([_level("hb_house"), play.sent], [0, []], "Reihe 2 ist noch zu")
	for id: String in ["hb_standing", "hb_walls", "hb_walls", "hb_walls", "hb_house"]:
		await _learn(id)
	same([_level("hb_standing"), _level("hb_walls"), _level("hb_house")], [1, 2, 1], "gelernt, höchstens zweimal")
	same(yard().mode, "talents", "das Fenster bleibt offen")
	await shot("hof-reiter")
	await _learn("hb_oldlaw")
	await _learn("hb_servants")
	await _learn("hb_fourth")
	same([_level("hb_fourth"), int(play.hof["points"])], [1, 0], "Reihe 3 ab sechs Punkten")
	await _learn("hb_school")
	same(_level("hb_school"), 0, "ohne Hofpunkt geht nichts")
	await shot("hof-kein-punkt")
	if hand.device != "mouse":
		for way: String in ["right", "right", "right", "right", "down"]:
			await hand.command(way)
		same(yard().talents.pick, 11, "am Rand ist Schluss")
		# Von ganz unten rechts zurück zu den Bäumen: nie auf ein Feld, das es dort nicht gibt.
		await hand.command("page_next")
		same(yard().talents.pick, 5, "die Reihe bleibt beim Blättern")
		await hand.command("down")
		await hand.command("page_prev")
		same(yard().talents.pick, 8, "von der Truhe in die letzte Reihe")
	await hand.leave()
	same(yard().mode, "yard", "zurück auf den Hof")


func _drawn() -> Array:
	Pen.seen = []
	Pen.watch = true
	yard().touch()
	await hand.frames(3)
	Pen.watch = false
	return Pen.seen.duplicate()


## Rot beim Bauern, grün am Hof, und jeder Zähler nur auf seiner Seite. Nichts liegt aufeinander.
func _bands() -> void:
	await _start(3, {"hb_walls": 2, "hb_regular": 1})
	play.session.game.state["farms"][0]["xp"] = 100000
	main.game.refresh()
	await hand.frames(3)
	await hand.option("people", "talents")
	for id: String in ["field", "cow", "talk", "hof"]:
		await _to(id)
		var seen: Array = await _drawn()
		var words: Array = seen.map(func(s: Array) -> String: return str(s[1]))
		var own: bool = id == "hof"
		same([words.has(Texts.say("UI_TREE_GOES")), words.has(Texts.say("UI_TREE_STAYS"))], [not own, own], "Band auf " + id)
		# Nur im Fenster selbst: Das Schild am Porträt nennt beide Zähler.
		var inside: Array = seen.filter(func(s: Array) -> bool: return yard().talents.WINDOW.encloses(s[2])).map(func(s: Array) -> String: return str(s[1]))
		same([inside.has(Texts.say("UI_FREE_POINTS")), inside.has(Texts.say("UI_HOF_POINTS", {"n": 3}))], [not own, own], "Zähler auf " + id)
		same(words.any(func(w: String) -> bool: return w.begins_with("ui_meistertruhe_")), not own, "Truhe auf " + id)
		var fields: Array = seen.filter(func(s: Array) -> bool: return str(s[1]).begins_with("ui_talentfeld_")).map(func(s: Array) -> Rect2: return s[2])
		same(fields.size(), 12 if own else 6, "Felder auf " + id)
		var lines: Array = seen.filter(func(s: Array) -> bool: return str(s[1]) in [Texts.say("UI_TREE_GOES"), Texts.say("UI_TREE_STAYS"), Texts.say("UI_HOF_POINTS", {"n": 3})]).map(func(s: Array) -> Rect2: return s[2])
		for i: int in fields.size():
			ok(yard().talents.WINDOW.encloses(fields[i]), "Feld %d auf %s liegt im Fenster" % [i, id])
			for other: Rect2 in fields.slice(i + 1) + lines:
				ok(not (fields[i] as Rect2).intersects(other), "%s: Feld %s frei von %s" % [id, fields[i], other])
		await shot("seite-" + id)
	await hand.leave()


## Kennt die Sicht den Hof-Baum nicht, gibt es drei Seiten, auch wenn zuletzt der Hof offen war.
func _missing() -> void:
	await _start(3)
	await hand.option("people", "talents")
	await _to("hof")
	await hand.leave()
	play.hof = {}
	main.game.refresh()
	await hand.frames(3)
	await hand.option("people", "talents")
	var seen: Array = []
	for i: int in 4:
		seen.append(yard().talents._now()["id"])
		await hand.command("page_next")
	same([seen[0], seen.has("hof"), seen[3]], ["cow", false, "cow"], "nur die drei Bäume")
	await hand.leave()


## Den vierten Platz gibt es erst, wenn der Hof ihn hat. Er steht frei und liegt auf keinem anderen.
func _side() -> void:
	await _start(0)
	same(_plots(), 3, "drei Plätze")
	await _start(0, {}, 4)
	same(_plots(), 4, "vier Plätze")
	var spots: Array = range(4).map(func(i: int) -> Rect2: return main.game.map.body_of("side%d" % i))
	for i: int in 3:
		ok(not (spots[3] as Rect2).intersects(spots[i]), "Platz 4 liegt nicht auf Platz %d" % (i + 1))
	await shot("vierter-platz-frei")
	await hand.option("people", "sidelines")
	var seen: Array = await _drawn()
	var text: Array = seen.filter(func(s: Array) -> bool: return str(s[1]) == Texts.say("UI_SIDE_TAKEN", {"n": 0, "max": 4}))
	same(text.size(), 1, "wie viele Plätze belegt sind")
	# Links davon stehen die Kästchen, bei vieren je 7 Punkte, der dunkle Rahmen ist 88 breit.
	if text.size() == 1:
		var r: Rect2 = text[0][2]
		var left: float = yard()._tiles.frame().end.x - 92
		ok(r.position.x >= left + 4 + 7 * 3 + 8 and r.end.x <= left + 87, "%s zwischen Kästchen und Rand (%s)" % [r, left])
	await shot("nebenbei-vier")
	await hand.leave()


func _plots() -> int:
	return main.game.map._spots.filter(func(s: Dictionary) -> bool: return str(s["role"]).begins_with("side")).size()


## Der Satz über das, was bleibt, mit allen Hofpunkten. Ohne Hof-Baum fehlt er.
func _heir() -> void:
	for known: bool in [true, false]:
		await _start(2, {"hb_walls": 2, "hb_regular": 1})
		if not known:
			play.hof = {}
		var state: Dictionary = play.session.game.state
		var farm: Dictionary = state["farms"][0]
		for kid: Array in [["Fiete", false, "", 4], ["Wiebke", true, "smith", 30], ["Hinnerk", false, "carpenter", 28], ["Gesche", true, "", 26]]:
			farm["kids"].append({"id": state["next_id"], "name": kid[0], "female": kid[1], "born": int(state["round"]) - int(kid[3]), "gift": "smith", "learned": kid[2], "trade": "", "until": 0, "asked": -1})
			state["next_id"] += 1
		farm["heir_due"] = true
		main.game.refresh()
		await hand.frames(5)
		same(main.sheet_name, "heir", "die Wahl kommt")
		var shown: Array = main.sheet.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		same(shown.has(Texts.say("UI_HEIR_HOF", {"name": farm["head"]["name"], "n": 5})), known, "Satz über den Hof")
		await shot("erbe" if known else "erbe-ohne-hof")


## Mit dem echten Kern: Freie Hofpunkte stehen grün am Porträt, das Fenster geht auf ihrer Seite auf, und der Zug kommt an.
func _real() -> void:
	await hand.begin(7, 1, 4)
	await hand.until_free()
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	var badge: Callable = func(seen: Array) -> Array: return seen.filter(func(s: Array) -> bool: return Rect2(0, 0, 24, 14).encloses(s[2]) and str(s[1]).is_valid_int()).map(func(s: Array) -> String: return s[1]).slice(-1)
	same(badge.call(await _drawn()), [], "ohne Hofpunkte kein Schildchen")
	farm["hof_xp"] = 500
	# Den Punkt, mit dem der Bauer anfängt, hat er schon ausgegeben.
	farm["traits"] = [{"id": main.game.play.view(0)["me"]["talents"]["trees"][0]["talents"][0]["id"], "level": 1}]
	main.game.refresh()
	await hand.frames(3)
	same(badge.call(await _drawn()), ["8"], "acht Punkte bei 500 Erfahrung")
	same(int(main.game.play.view(0)["me"]["talents"]["points"]), 0, "der Bauer hat keinen Punkt mehr")
	await shot("echt-portraet")
	await hand.option("people", "talents")
	same(yard().talents._now()["id"], "hof", "nur der Hof hat Punkte, also seine Seite")
	await _learn("hb_walls")
	same(farm["hof"], [{"id": "hb_walls", "level": 1}], "gelernt im Spielstand")
	await shot("echt-gelernt")
	await hand.leave()
	same(badge.call(await _drawn()), ["7"], "einer weniger")
	farm["xp"] = 100000
	main.game.refresh()
	await hand.frames(3)
	await hand.option("people", "talents")
	ok(yard().talents._now()["id"] != "hof", "hat der Bauer Punkte, geht seine Seite auf")
	await hand.leave()
