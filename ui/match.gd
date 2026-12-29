extends RefCounted
## Eine laufende Partie aus Sicht der Bedienung, ohne Knoten und ohne Bild. Spricht nur über Züge und Sichten mit dem Kern.

const Session := preload("res://control/session.gd")
const Human := preload("res://control/human.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const Privacy := preload("res://io/privacy.gd")
const Texts := preload("res://io/texts.gd")

const FEED_MAX: int = 60

## Ein anderer Hof hat diesem Menschen gerade eine Kuh abgekauft.
signal sold(human: int)

var session: Session
var data: Dictionary
var humans: Array[int] = []
## Gefallene Menschen, die erst noch ans Gerät müssen.
var to_seat: Array[int] = []
## Je Mensch: Meldungen aus Zügen, neueste zuletzt.
var feed: Dictionary = {}
## Je Mensch: {round, before, after, lines} des letzten Abschlusses, leer = schon gelesen.
var reports: Dictionary = {}
var _own_before: Dictionary = {}


static func start(epoch: Dictionary, new_session: Session) -> RefCounted:
	var game := new()
	game.data = epoch
	game.session = new_session
	for i: int in new_session.controllers.size():
		if new_session.controllers[i] is Human:
			game.humans.append(i)
			game.feed[i] = []
			game.reports[i] = {}
	return game


## Ein Mensch, dessen Hof gefallen ist und der sein Blatt noch nicht gelesen hat; -1 = keiner.
func fallen() -> int:
	for h: int in humans:
		if not (reports[h] as Dictionary).is_empty() and not bool(session.game.state["farms"][h]["alive"]):
			return h
	return -1


## Von den Menschen spielt keiner mehr mit, die Nachbarn machen den Rest unter sich aus.
func watching() -> bool:
	return not is_over() and humans.all(func(h: int) -> bool: return not bool(session.game.state["farms"][h]["alive"]))


## Der Mensch, der jetzt entscheiden muss; -1 = gerade keiner.
func actor() -> int:
	var who: int = session.game.current_farm()
	return who if humans.has(who) else -1


func view(farm: int) -> Dictionary:
	return session.game.view(farm)


func is_over() -> bool:
	return session.game.is_over()


## Leer = erlaubt, sonst der Grundschlüssel. Nur für Züge des eigenen Hofs.
func check(move: Dictionary) -> String:
	return session.game.check(move)


func submit(move: Dictionary) -> Dictionary:
	session.controllers[move["farm"]].submit(move)
	_step()
	return session.last_result


## Lässt die Computerhöfe spielen, höchstens so lange, dass das Bild nicht stockt.
func advance(budget_usec: int = 8000) -> void:
	var started: int = Time.get_ticks_usec()
	while not is_over() and actor() < 0 and Time.get_ticks_usec() - started < budget_usec:
		if not _step():
			return


func _step() -> bool:
	var public: Dictionary = view(humans[0])
	var round_before: int = public["round"]
	for h: int in humans:
		var before: Dictionary = view(h)
		_own_before[h] = {"things": _belongings(before), "listed": before["me"]["cows"].filter(func(c: Dictionary) -> bool: return c["revealed"] and not c["sale"].is_empty()),
			"land": _for_sale(before)}
	var logged: int = session.log.size()
	var marked: int = session.marks.size()
	var refused: int = session.rejections.size()
	if not session.step():
		return false
	_write_down(logged, marked, refused)
	for move: Dictionary in session.log.slice(logged):
		for h: int in humans:
			if int(move["farm"]) == h:
				_tell(h, session.last_result["events"])
			elif move["type"] in ["buy_cows", "bid_cow", "take_land", "bid_land"]:
				var gone: Array = _sold(h, move, public["farms"][move["farm"]]["name"])
				_tell(h, gone)
				if not gone.is_empty():
					sold.emit(h)
	for h: int in humans:
		var now: Dictionary = view(h)
		# Wer schon gefallen ist, behält das Blatt der Runde, in der es geschah, bis es gelesen ist.
		if public["farms"][h]["alive"] and (int(now["round"]) != round_before or now["phase"] == "over"):
			reports[h] = {"round": round_before, "before": _own_before[h]["things"], "after": _belongings(now), "lines": now["report"]}
			feed[h] = []
			# Wer fällt, bekommt zu mehreren erst das Gerät, auch wenn er es zuletzt selbst hatte.
			if not bool(session.game.state["farms"][h]["alive"]) and humans.size() > 1:
				to_seat.append(h)
	return true


## Ab jetzt wird diese Partie mitgeschrieben.
func journal_start() -> void:
	var names: Array = session.game.state["farms"].map(func(f: Dictionary) -> String: return f["name"])
	Journal.begin_game(Report.head_of(data, session), session.log, session.marks)
	Privacy.set_names(names)
	Journal.line("Partie: Startwert %s, %d Höfe, Runde %d, Debug %s" % [session.origin.get("seed", "?"), names.size(), int(session.game.state["round"]) + 1, "ja" if session.game.state["debug"] else "nein"])


func _write_down(logged: int, marked: int, refused: int) -> void:
	for move: Dictionary in session.log.slice(logged):
		Journal.add_move(move)
	for r: Dictionary in session.rejections.slice(refused):
		Journal.line("Abgelehnt (%s): %s" % [r["reason"], r["move"]])
	if Journal.detailed:
		for e: Dictionary in session.last_result["events"]:
			Journal.line("    " + Texts.say(e["key"], e["args"]))
	for mark: Dictionary in session.marks.slice(marked):
		Journal.add_mark(mark)


## Der Kern meldet dem Verkäufer erst beim Abschluss. Wer am Gerät sitzt, soll es gleich hören.
func _sold(human: int, move: Dictionary, buyer: String) -> Array:
	var left: Array = view(human)["me"]["cows"].map(func(c: Dictionary) -> int: return c["id"])
	var out: Array = []
	for cow: Dictionary in _own_before[human]["listed"]:
		if not left.has(cow["id"]):
			out.append({"key": "CLOSE_COW_SOLD", "args": {"cow": cow["name"], "other": buyer, "money": move.get("amount", cow["sale"]["price"])}})
	var still: Array = _for_sale(view(human)).map(func(p: Dictionary) -> int: return p["id"])
	for plot: Dictionary in _own_before[human]["land"]:
		if not still.has(plot["id"]):
			out.append({"key": "CLOSE_LAND_SOLD", "args": {"kind": "LAND_FIELD" if plot.has("crop") else "LAND_MEADOW", "other": buyer, "money": move.get("amount", plot["sale"]["price"])}})
	return out


static func _for_sale(v: Dictionary) -> Array:
	return (v["me"]["fields"] + v["me"]["meadows"]).filter(func(p: Dictionary) -> bool: return not p["sale"].is_empty())


func _tell(human: int, events: Array) -> void:
	var list: Array = feed[human]
	list.append_array(events)
	while list.size() > FEED_MAX:
		list.pop_front()


static func _belongings(v: Dictionary) -> Dictionary:
	var me: Dictionary = v["me"]
	return {"money": me["money"], "stock": me["stock"].duplicate(), "cows": (me["cows"] as Array).size(), "plots": (me["fields"] as Array).size() + (me["meadows"] as Array).size(),
		"reputation": me["reputation"], "favor": me["favor"], "manure": me["manure"]}


func to_data() -> Dictionary:
	var kept: Dictionary = {}
	for h: int in humans:
		kept[str(h)] = reports[h].duplicate(true)
	return {"session": session.to_data(), "reports": kept}


## Liefert {ok, reason, match}.
static func from_data(epoch: Dictionary, saved: Dictionary) -> Dictionary:
	if typeof(saved.get("session")) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "save_broken", "match": null}
	var got: Dictionary = Session.from_data(epoch, saved["session"])
	if not got["ok"]:
		return {"ok": false, "reason": got["reason"], "match": null}
	var game: RefCounted = start(epoch, got["session"])
	if game.humans.is_empty():
		return {"ok": false, "reason": "save_broken", "match": null}
	# In einem angehobenen alten Stand steht das Heu dort noch in Fudern.
	var kept: Variant = saved.get("reports") if saved["session"]["state"]["format"] == Session.Game.FORMAT else null
	for h: int in game.humans:
		var report: Variant = (kept as Dictionary).get(str(h)) if typeof(kept) == TYPE_DICTIONARY else null
		if typeof(report) == TYPE_DICTIONARY and typeof(report.get("round")) == TYPE_INT:
			var now: Dictionary = game.view(h)
			# Aus der Datei kommt nur, was es nirgends sonst gibt: der Besitz vor und nach dem Abschluss.
			var model: Dictionary = _belongings(now)
			if _same_form(model, report.get("before")) and _same_form(model, report.get("after")):
				game.reports[h] = {"round": report["round"], "before": report["before"], "after": report["after"], "lines": now["report"]}
	return {"ok": true, "reason": "", "match": game}


static func _same_form(model: Dictionary, value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	for key: String in model:
		if typeof(model[key]) != typeof(value.get(key)):
			return false
	for good: String in model["stock"]:
		if typeof(value["stock"].get(good)) != TYPE_INT:
			return false
	return true
