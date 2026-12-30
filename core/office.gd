extends RefCounted
## Das Kontor (Regel 14): Aufträge aus dem Dorf und von Mitspielern.
## Ein Auftrag ist {id, owner, taker, good, qty, delivered, price, due, color, max_years, counts}: owner = Hof, der ihn ausgehängt hat, oder -1,
## taker = Hof, der ihn angenommen hat, oder -1, price = Geld für alles zusammen, due = letzte Runde zum Liefern.
## delivered = schon gelieferte Menge. Sie liegt im Kontor, bis alles da ist; platzt der Auftrag, ist sie weg.
## Bei good „cattle“ wird eine Kuh gesucht, dann gelten color und max_years.
## counts = bringt Ansehen und Erfahrung. Bei Zetteln von Höfen nur, wenn die Ware beim Aushängen etwas wert war.
## Das Geld für eigene Zettel liegt im Kontor, solange der Auftrag besteht.

const Rng := preload("res://core/rng.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Talents := preload("res://core/talents.gd")

const COW: String = "cattle"


static func _rules(data: Dictionary) -> Dictionary:
	return data["rules"]["contracts"]


static func find(state: Dictionary, id: int) -> Dictionary:
	for c: Dictionary in state["contracts"]:
		if int(c["id"]) == id:
			return c
	return {}


## Was noch fehlt.
static func open_qty(c: Dictionary) -> int:
	return int(c["qty"]) - int(c["delivered"])


static func held_by(state: Dictionary, farm_id: int) -> Array:
	return (state["contracts"] as Array).filter(func(c: Dictionary) -> bool: return int(c["taker"]) == farm_id)


static func own_notice(state: Dictionary, farm_id: int) -> Dictionary:
	for c: Dictionary in state["contracts"]:
		if int(c["owner"]) == farm_id:
			return c
	return {}


## Was der Hof im Kontor hinterlegt hat. Gehört weiter zu seinem Vermögen.
static func deposit(state: Dictionary, farm_id: int) -> int:
	return own_notice(state, farm_id).get("price", 0)


# --- Aushang --------------------------------------------------------------------------------------

## Neue Jahreszeit: Was aus dem Dorf keiner wollte, kommt ab, neue Zettel kommen dran. Zettel von Höfen bleiben.
static func hang_out(data: Dictionary, state: Dictionary, season: int) -> void:
	state["contracts"] = (state["contracts"] as Array).filter(func(c: Dictionary) -> bool: return int(c["owner"]) >= 0 or int(c["taker"]) >= 0)
	var pool: Array = []
	for kind: Dictionary in data["contract_list"]:
		if int(kind["weight"][season]) > 0:
			pool.append({"kind": kind, "weight": kind["weight"][season]})
	for i: int in mini(int(_rules(data)["notices"]), pool.size()):
		var drawn: Dictionary = Rng.pick_weighted(state["rng"], pool)
		pool.erase(drawn)
		state["contracts"].append(_new_notice(data, state, drawn["kind"]))


static func _new_notice(data: Dictionary, state: Dictionary, kind: Dictionary) -> Dictionary:
	var r: Array = state["rng"]
	var c: Dictionary = {"id": state["next_id"], "owner": -1, "taker": -1, "good": kind["good"], "qty": Rng.between(r, kind["qty"][0], kind["qty"][1]) * int(data["goods"][kind["good"]]["lot"]), "delivered": 0, "price": 0,
		"due": mini(int(state["rounds"]) - 1, int(state["round"]) + Rng.between(r, kind["due"][0], kind["due"][1])), "color": "", "max_years": 0, "counts": true}
	state["next_id"] += 1
	if c["good"] == COW:
		c["color"] = Rng.pick(r, data["breeds"][Rng.pick_weighted(r, data["breed_list"])["id"]]["colors"])
		c["max_years"] = Rng.between(r, kind["max_years"][0], kind["max_years"][1])
	c["price"] = maxi(1, day_value(data, state, c, Rng.between(r, _rules(data)["premium"][0], _rules(data)["premium"][1])))
	return c


## Tagespreis der verlangten Ware, bei Kühen der Wert einer durchschnittlichen, die passt.
static func day_value(data: Dictionary, state: Dictionary, c: Dictionary, percent: int = 100) -> int:
	var level: int = state["market"][c["good"]]["level"]
	if c["good"] != COW:
		return Market.worth(data, c["good"], c["qty"], level, percent)
	var middle: Dictionary = {"quirks": [], "age": (int(data["species"][Cows.COW]["adult_age"]) + int(c["max_years"]) * 4) / 2}
	for part: String in ["weight", "milk", "health", "temper"]:
		var sum: int = 0
		var count: int = 0
		for breed: Dictionary in data["breeds"].values():
			if (breed["colors"] as Array).has(c["color"]):
				sum += int(breed[part][0]) + int(breed[part][1])
				count += 2
		middle[part] = sum / maxi(1, count)
	return Cows.value(data, middle, level) * percent / 100


## Passt die Kuh? Ein Kalb ist noch keine Kuh.
static func fits(data: Dictionary, c: Dictionary, cow: Dictionary) -> bool:
	return cow["color"] == c["color"] and Cows.is_adult(data, cow) and int(cow["age"]) / 4 <= int(c["max_years"])


## Verdirbt die Ware nach einer Runde, geht nur eine Frist in derselben Jahreszeit.
static func due_max(data: Dictionary, state: Dictionary, good: String) -> int:
	if int(data["goods"][good]["spoil_percent"]) >= 100:
		return 0
	return mini(int(_rules(data)["own_due_max"]), int(state["rounds"]) - 1 - int(state["round"]))


# --- Prüfen (leerer Text = erlaubt) ---------------------------------------------------------------

static func check(data: Dictionary, state: Dictionary, move: Dictionary) -> String:
	var farm_id: int = move["farm"]
	match move["type"]:
		"take_contract":
			return _check_take(data, state, farm_id, find(state, move["contract"]))
		"deliver":
			return _check_deliver(data, state, farm_id, find(state, move["contract"]), move["qty"], move["cow"])
		"post_contract":
			return _check_post(data, state, move)
	var own: Dictionary = own_notice(state, farm_id)
	if own.is_empty():
		return "no_such_contract"
	return "" if int(own["taker"]) < 0 else "contract_taken"


## So viele fremde Aufträge darf dieser Hof zugleich halten.
static func held_max(data: Dictionary, farm: Dictionary) -> int:
	return int(_rules(data)["held_max"]) + Talents.effect(data, farm, "held_max")


static func _check_take(data: Dictionary, state: Dictionary, farm_id: int, c: Dictionary) -> String:
	if c.is_empty():
		return "no_such_contract"
	if int(c["taker"]) >= 0:
		return "contract_taken"
	if int(c["owner"]) == farm_id:
		return "own_contract"
	return "" if held_by(state, farm_id).size() < held_max(data, state["farms"][farm_id]) else "contracts_full"


## cow ist bei Waren 0, sonst die Kuh aus dem eigenen Stall. Waren gehen auch in Teilen, eine Kuh nur ganz.
static func _check_deliver(data: Dictionary, state: Dictionary, farm_id: int, c: Dictionary, qty: int, cow_id: int) -> String:
	if c.is_empty() or int(c["taker"]) != farm_id:
		return "no_such_contract"
	var farm: Dictionary = state["farms"][farm_id]
	if qty < 1:
		return "bad_quantity"
	if qty > open_qty(c):
		return "more_than_open"
	if c["good"] != COW:
		if cow_id != 0:
			return "move_shape"
		return "" if int(farm["stock"][c["good"]]) >= qty else "no_stock"
	for cow: Dictionary in farm["cows"]:
		if int(cow["id"]) == cow_id:
			if not cow["revealed"]:
				return "cow_too_new"
			return "" if fits(data, c, cow) else "wrong_cow"
	return "no_such_cow"


static func _check_post(data: Dictionary, state: Dictionary, move: Dictionary) -> String:
	var farm: Dictionary = state["farms"][move["farm"]]
	if not (farm["stock"] as Dictionary).has(move["good"]):
		return "no_such_good"
	if not own_notice(state, move["farm"]).is_empty():
		return "notice_up"
	if int(move["qty"]) < 1 or int(move["qty"]) > int(data["rules"]["trade"]["max_qty"]) or int(move["price"]) < 1:
		return "bad_quantity"
	if int(move["due_in"]) > 0 and due_max(data, state, move["good"]) == 0 and int(data["goods"][move["good"]]["spoil_percent"]) >= 100:
		return "goods_spoil"
	if int(move["due_in"]) < 0 or int(move["due_in"]) > due_max(data, state, move["good"]):
		return "bad_due"
	return "" if int(farm["money"]) >= int(move["price"]) else "no_money"


# --- Ausführen (nur nach Prüfung) -----------------------------------------------------------------

static func execute(data: Dictionary, state: Dictionary, move: Dictionary) -> Array:
	var farm: Dictionary = state["farms"][move["farm"]]
	match move["type"]:
		"take_contract":
			var c: Dictionary = find(state, move["contract"])
			c["taker"] = move["farm"]
			farm["stats"]["contracts_taken"] += 1
			return [{"key": "CONTRACT_TAKEN_COW" if c["good"] == COW else "CONTRACT_TAKEN", "args": _words(c)}]
		"deliver":
			return _deliver(data, state, move["farm"], find(state, move["contract"]), move["qty"], move["cow"])
		"post_contract":
			farm["money"] -= int(move["price"])
			var c: Dictionary = {"id": state["next_id"], "owner": move["farm"], "taker": -1, "good": move["good"], "qty": move["qty"], "delivered": 0, "price": move["price"],
				"due": int(state["round"]) + int(move["due_in"]), "color": "", "max_years": 0, "counts": false}
			c["counts"] = day_value(data, state, c) >= int(_rules(data)["own_value_min"])
			state["next_id"] += 1
			state["contracts"].append(c)
			return [{"key": "NOTICE_UP", "args": _words(c)}]
	var back: int = _pull(state, move["farm"])
	return [{"key": "NOTICE_DOWN", "args": {"money": back}}]


## Nimmt den eigenen Zettel ab, das Geld kommt zurück.
static func _pull(state: Dictionary, farm_id: int) -> int:
	var own: Dictionary = own_notice(state, farm_id)
	state["contracts"].erase(own)
	state["farms"][farm_id]["money"] += int(own["price"])
	return own["price"]


## Geld, Ansehen und Zähler gibt es erst mit dem letzten Stück.
static func _deliver(data: Dictionary, state: Dictionary, farm_id: int, c: Dictionary, qty: int, cow_id: int) -> Array:
	var farm: Dictionary = state["farms"][farm_id]
	var owner: int = c["owner"]
	var args: Dictionary = _words(c)
	if c["good"] == COW:
		var cow: Dictionary = farm["cows"].filter(func(x: Dictionary) -> bool: return int(x["id"]) == cow_id)[0]
		farm["cows"].erase(cow)
		args["cow"] = cow["name"]
	else:
		farm["stock"][c["good"]] -= qty
	c["delivered"] += qty
	if open_qty(c) > 0:
		args.merge({"n": qty, "rest": open_qty(c)}, true)
		return [{"key": "CONTRACT_PART", "args": args}]
	farm["money"] += int(c["price"])
	if c["counts"]:
		farm["reputation"] = mini(100, int(farm["reputation"]) + int(_rules(data)["reputation_done"]) + Talents.effect(data, farm, "contract_reputation"))
		Talents.contract_done(data, farm)
	farm["stats"]["contracts_done"] += 1
	if owner >= 0:
		farm["stats"]["contracts_near"] += 1
		state["farms"][owner]["stock"][c["good"]] += int(c["qty"])
		var served: Dictionary = _words(c)
		served["other"] = farm["name"]
		state["sales"].append({"to": owner, "key": "CLOSE_NOTICE_SERVED", "args": served})
	state["contracts"].erase(c)
	return [{"key": "CONTRACT_DONE_COW" if c["good"] == COW else "CONTRACT_DONE", "args": args}]


# --- Rundenabschluss ------------------------------------------------------------------------------

## Abgelaufenes: Wer angenommen und nicht geliefert hat, steht dumm da. Hinterlegtes Geld geht zurück.
## Liefert Meldungen als {to, key, args}.
static func close(data: Dictionary, state: Dictionary) -> Array:
	var out: Array = []
	for c: Dictionary in (state["contracts"] as Array).duplicate():
		if int(c["due"]) <= int(state["round"]):
			_burst(data, state, c, out)
	return out


static func _burst(data: Dictionary, state: Dictionary, c: Dictionary, out: Array) -> void:
	state["contracts"].erase(c)
	if int(c["taker"]) >= 0:
		var farm: Dictionary = state["farms"][c["taker"]]
		farm["reputation"] = maxi(0, int(farm["reputation"]) - int(_rules(data)["reputation_failed"]))
		farm["stats"]["contracts_failed"] += 1
		out.append({"to": c["taker"], "key": "CLOSE_CONTRACT_FAILED_COW" if c["good"] == COW else "CLOSE_CONTRACT_FAILED", "args": _words(c)})
		if int(c["delivered"]) > 0:
			out.append({"to": c["taker"], "key": "CLOSE_CONTRACT_LOST", "args": _words(c).merged({"n": c["delivered"]}, true)})
	if int(c["owner"]) >= 0:
		state["farms"][c["owner"]]["money"] += int(c["price"])
		out.append({"to": c["owner"], "key": "CLOSE_NOTICE_BACK", "args": _words(c)})


## Kein Geld im Haus: Ein eigener Zettel, den noch keiner hat, wird zuerst zu Geld.
static func pull_when_broke(state: Dictionary, farm_id: int) -> Array:
	var own: Dictionary = own_notice(state, farm_id)
	if own.is_empty() or int(own["taker"]) >= 0:
		return []
	_pull(state, farm_id)
	return [{"to": farm_id, "key": "CLOSE_NOTICE_BACK", "args": _words(own)}]


## Der Hof ist weg. Seine angenommenen Aufträge platzen. Hat jemand seinen Zettel, gilt der weiter, das Geld liegt ja im Kontor.
static func leave(data: Dictionary, state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	for c: Dictionary in held_by(state, farm_id):
		_burst(data, state, c, out)
	var own: Dictionary = own_notice(state, farm_id)
	if int(own.get("taker", -1)) >= 0:
		own["owner"] = -1
	else:
		state["contracts"].erase(own)
	return out


# --- Sicht ----------------------------------------------------------------------------------------

static func _words(c: Dictionary) -> Dictionary:
	var out: Dictionary = {"money": c["price"], "season": "SEASON_%d" % (int(c["due"]) % 4)}
	if c["good"] == COW:
		out.merge({"color": c["color"], "years": c["max_years"]})
	else:
		out.merge({"n": c["qty"], "good": "GOOD_" + str(c["good"]).to_upper(), "unit": "UNIT_" + str(c["good"]).to_upper()})
	return out


static func _show(data: Dictionary, state: Dictionary, c: Dictionary, reason: String) -> Dictionary:
	return {"id": c["id"], "owner": c["owner"], "good": c["good"], "qty": c["qty"], "delivered": c["delivered"], "price": c["price"], "day_value": day_value(data, state, c), "color": c["color"], "max_years": c["max_years"], "counts": c["counts"],
		"due_in": int(c["due"]) - int(state["round"]), "reason": reason, "text": {"key": "CONTRACT_COW" if c["good"] == COW else "CONTRACT_GOOD", "args": _words(c)}}


## Alles für die Anzeige im Kontor. Bei angenommenen Aufträgen nennt cows die eigenen Kühe, die passen.
static func view(data: Dictionary, state: Dictionary, farm_id: int) -> Dictionary:
	var farm: Dictionary = state["farms"][farm_id]
	var notices: Array = []
	var held: Array = []
	var mine: Dictionary = {}
	for c: Dictionary in state["contracts"]:
		if int(c["owner"]) == farm_id:
			mine = _show(data, state, c, "" if int(c["taker"]) < 0 else "contract_taken")
			mine["taken"] = int(c["taker"]) >= 0
		elif int(c["taker"]) < 0 or int(c["taker"]) == farm_id:
			var fitting: Array = [] if c["good"] != COW else (farm["cows"] as Array).filter(func(cow: Dictionary) -> bool: return cow["revealed"] and fits(data, c, cow)).map(func(cow: Dictionary) -> int: return cow["id"])
			var shown: Dictionary
			if int(c["taker"]) < 0:
				shown = _show(data, state, c, _check_take(data, state, farm_id, c))
				notices.append(shown)
			else:
				shown = _show(data, state, c, _check_deliver(data, state, farm_id, c, 1, 0 if fitting.is_empty() else fitting[0]))
				shown["open"] = open_qty(c)
				# So viel könnte jetzt gleich hin.
				shown["qty_max"] = mini(1, fitting.size()) if c["good"] == COW else mini(open_qty(c), farm["stock"][c["good"]])
				held.append(shown)
			shown["cows"] = fitting
	var post: Dictionary = {"reason": "" if mine.is_empty() else "notice_up", "due_max": {}}
	for good: String in data["goods_list"]:
		if (farm["stock"] as Dictionary).has(good):
			post["due_max"][good] = due_max(data, state, good)
	return {"notices": notices, "held": held, "own": mine, "post": post, "held_max": held_max(data, state["farms"][farm_id]), "done": farm["stats"]["contracts_done"], "failed": farm["stats"]["contracts_failed"],
		"reputation_done": _rules(data)["reputation_done"], "reputation_failed": _rules(data)["reputation_failed"], "own_value_min": _rules(data)["own_value_min"]}
