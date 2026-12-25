extends RefCounted
## Eine laufende Partie aus Sicht der Bedienung, ohne Knoten und ohne Bild. Spricht nur über Züge und Sichten mit dem Kern.

const Session := preload("res://control/session.gd")
const Human := preload("res://control/human.gd")

const FEED_MAX: int = 60

var session: Session
var data: Dictionary
var humans: Array[int] = []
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
		_own_before[h] = {"things": _belongings(before), "deal": not (before["deal"] as Dictionary).is_empty()}
	var logged: int = session.log.size()
	if not session.step():
		return false
	for move: Dictionary in session.log.slice(logged):
		for h: int in humans:
			if int(move["farm"]) == h or _own_before[h]["deal"] or int(move.get("to", -1)) == h:
				_tell(h, move, public["farms"][move["farm"]]["name"], session.last_result["events"])
	for h: int in humans:
		var now: Dictionary = view(h)
		if int(now["round"]) != round_before or now["phase"] == "over":
			reports[h] = {"round": round_before, "before": _own_before[h]["things"], "after": _belongings(now), "lines": now["report"]}
			feed[h] = []
	return true


func _tell(human: int, move: Dictionary, who: String, events: Array) -> void:
	var list: Array = feed[human]
	# Was ein Nachbar beim Hinsehen herausfindet, behält er für sich.
	if move["type"] == "look" and int(move["farm"]) != human:
		events = [{"key": "UI_NEAR_LOOKS", "args": {"farm": who, "what": "ASPECT_" + str(move["aspect"]).to_upper()}}]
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
	var kept: Variant = saved.get("reports")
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
