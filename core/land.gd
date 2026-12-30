extends RefCounted
## Land vom Lehnsherrn: je Sorte ein begrenzter Vorrat. Jeder Hof darf im Winter kaufen; was knapp wird, kostet mehr, und
## wer in Gunst steht, zahlt weniger. Land gefallener Höfe kommt in den Vorrat zurück, kein Stück entsteht oder verschwindet.
## Handel unter Höfen wie bei den Kühen, siehe trade.gd: Anbieten geht das ganze Jahr, gekauft wird nur im Winter. floor ist
## der geheime niedrigste Preis: Er steht nur im Zustand und in der Sicht des Verkäufers, nie in einer Meldung.

const Trade := preload("res://core/trade.gd")
const Talents := preload("res://core/talents.gd")

## Sorte im Zug: so heißt die Liste am Hof und in rules.start.
const KINDS: Dictionary = {"field": "fields", "meadow": "meadows"}
## Jahreszeiten wie in closing.gd. Nicht von dort geladen: closing.gd lädt diese Datei.
const SPRING: int = 0
const WINTER: int = 3


static func rules(data: Dictionary, kind: String) -> Dictionary:
	return data["rules"]["land"][kind]


static func owned(farm: Dictionary, kind: String) -> int:
	return (farm[KINDS[kind]] as Array).size()


# --- Der Vorrat -----------------------------------------------------------------------------------

## mark = freier Rest zu Rundenbeginn. Danach richtet sich der Preis, damit alle Höfe einer Runde gleich viel zahlen.
static func start(data: Dictionary, farms: int) -> Dictionary:
	var out: Dictionary = {}
	for kind: String in KINDS:
		var n: int = farms * int(rules(data, kind)["per_farm"])
		out[kind] = {"free": n, "total": n, "mark": n}
	return out


## Vorrat für einen Stand aus der Zeit davor: Was die lebenden Höfe über den Anfang hinaus haben, gilt als verkauft.
static func adopted(data: Dictionary, farms: Array) -> Dictionary:
	var out: Dictionary = start(data, farms.size())
	for kind: String in KINDS:
		var sold: int = 0
		for farm: Dictionary in farms:
			if farm["alive"]:
				sold += maxi(0, owned(farm, kind) - int(data["rules"]["start"][KINDS[kind]]))
		var total: int = maxi(out[kind]["total"], sold)
		out[kind] = {"free": total - sold, "total": total, "mark": total - sold}
	return out


static func new_round(state: Dictionary, season: int) -> void:
	for kind: String in KINDS:
		state["land"][kind]["mark"] = state["land"][kind]["free"]
	if season == SPRING:
		for farm: Dictionary in state["farms"]:
			farm["land_year"] = 0


static func new_field(soil: int) -> Dictionary:
	return {"id": 0, "sale": {}, "crop": "", "soil": soil, "streak": 0, "manured": false, "harvested": false, "plan": ""}


## Ein neues Stück an den Hof, mit eigener Nummer. Die Nummer bleibt, auch wenn es den Hof wechselt.
static func add(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> Dictionary:
	var plot: Dictionary = new_field(data["rules"]["start"]["soil"]) if kind == "field" else {"id": 0, "sale": {}, "mowed": false}
	number(state, plot)
	farm[KINDS[kind]].append(plot)
	return plot


static func number(state: Dictionary, plot: Dictionary) -> void:
	plot["id"] = state["next_plot"]
	state["next_plot"] += 1


## Wie viele Stücke dieser Hof noch bekommen kann: so viele, wie frei sind und auf den Hof passen.
static func room(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> int:
	return maxi(0, mini(state["land"][kind]["free"], int(rules(data, kind)["max"]) - owned(farm, kind)))


## Ein Stück aus dem Vorrat an den Hof.
static func give(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> void:
	state["land"][kind]["free"] -= 1
	add(data, state, farm, kind)


static func _back(state: Dictionary, farm: Dictionary, kind: String) -> void:
	farm[KINDS[kind]].pop_back()
	state["land"][kind]["free"] += 1


## Der Hof ist gefallen, alles Land geht zurück. Liefert {fields, meadows}.
static func give_back(state: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for kind: String in KINDS:
		out[KINDS[kind]] = owned(farm, kind)
		while owned(farm, kind) > 0:
			_back(state, farm, kind)
	return out


## Notverkauf an den Lehnsherrn, bis die Schulden gedeckt sind: nur, was über den Anfang hinausgeht, erst Wiesen, dann
## Äcker. Liefert {n, money}.
static func force_sale(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {"n": 0, "money": 0}
	for kind: String in ["meadow", "field"]:
		var paid: int = int(rules(data, kind)["price"]) * int(data["rules"]["bankruptcy"]["seizure_percent"]) / 100
		while int(farm["money"]) < 0 and owned(farm, kind) > int(data["rules"]["start"][KINDS[kind]]):
			_back(state, farm, kind)
			farm["money"] += paid
			out["n"] += 1
			out["money"] += paid
	return out


# --- Kaufen ---------------------------------------------------------------------------------------

## Preis ohne Gunst: Je weniger zu Rundenbeginn frei war, desto teurer.
static func full_price(data: Dictionary, state: Dictionary, kind: String) -> int:
	var base: int = rules(data, kind)["price"]
	var pool: Dictionary = state["land"][kind]
	var total: int = pool["total"]
	if total == 0:
		return base
	return base + base * int(data["rules"]["land"]["scarce_percent"]) * (total - mini(pool["mark"], total)) / (total * 100)


static func price(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> int:
	var land: Dictionary = data["rules"]["land"]
	var full: int = full_price(data, state, kind)
	var by_favor: int = full - full * maxi(0, int(farm["favor"]) - int(land["favor_from"])) * int(land["favor_discount_percent"]) / ((100 - int(land["favor_from"])) * 100)
	return by_favor * maxi(0, 100 + Talents.effect(data, farm, "land_price")) / 100


## Darf dieser Hof jetzt noch ein Stück dieser Sorte bekommen? Gilt beim Lehnsherrn wie bei den Nachbarn.
static func _may_take(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> String:
	if int(state["round"]) % 4 != WINTER:
		return "land_closed"
	if int(farm["land_year"]) >= int(data["rules"]["land"]["per_year"]) + Talents.effect(data, farm, "land_per_year"):
		return "land_limit"
	return "farm_full" if owned(farm, kind) >= int(rules(data, kind)["max"]) else ""


static func check(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> String:
	if not KINDS.has(kind):
		return "move_shape"
	var reason: String = _may_take(data, state, farm, kind)
	if reason != "":
		return reason
	if int(state["land"][kind]["free"]) == 0:
		return "lord_sold_out"
	return "" if int(farm["money"]) >= price(data, state, farm, kind) else "no_money"


static func buy(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> Array:
	var cost: int = price(data, state, farm, kind)
	_pay(farm, cost)
	give(data, state, farm, kind)
	var name: String = "LAND_" + kind.to_upper()
	# Ohne Betrag: Die Ausgabe war vor dem Abschluss, im Bericht darf sie nicht noch einmal zählen.
	state["sales"].append({"to": -1, "key": "NEWS_LAND_BOUGHT", "args": {"farm": farm["name"], "kind": name}})
	return [{"key": "LAND_BOUGHT", "args": {"kind": name, "money": cost}}]


static func _pay(farm: Dictionary, cost: int) -> void:
	farm["money"] -= cost
	farm["land_year"] += 1
	farm["stats"]["land_bought"] += 1
	farm["stats"]["land_spent"] += cost


# --- Handel unter Höfen ---------------------------------------------------------------------------

## Unter dem gibt kein Hof Land her. Sonst ließe es sich einem Nachbarn einfach zuschieben.
static func sale_min(data: Dictionary, kind: String) -> int:
	return maxi(1, int(rules(data, kind)["price"]) * int(data["rules"]["land"]["sale_min_percent"]) / 100)


## Ab so viel kränkt ein Gebot sicher keinen: Der niedrigste Preis bleibt geheim, höher als die Forderung ist er nie.
static func safe_bid(data: Dictionary, ask: int) -> int:
	return (ask * int(Trade.rules(data)["insult_percent"]) + 99) / 100


## Das eigene Stück mit dieser Nummer: {kind, plot} oder {}.
static func own_plot(farm: Dictionary, id: int) -> Dictionary:
	for kind: String in KINDS:
		for plot: Dictionary in farm[KINDS[kind]]:
			if int(plot["id"]) == id:
				return {"kind": kind, "plot": plot}
	return {}


## Was die anderen Höfe anbieten: [{owner, kind, plot}].
static func offers(state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	for i: int in (state["farms"] as Array).size():
		if i == farm_id:
			continue
		for kind: String in KINDS:
			for plot: Dictionary in state["farms"][i][KINDS[kind]]:
				if not (plot["sale"] as Dictionary).is_empty():
					out.append({"owner": i, "kind": kind, "plot": plot})
	return out


static func _offer(state: Dictionary, farm_id: int, id: int) -> Dictionary:
	for o: Dictionary in offers(state, farm_id):
		if int(o["plot"]["id"]) == id:
			return o
	return {}


static func check_trade(data: Dictionary, state: Dictionary, move: Dictionary) -> String:
	var farm: Dictionary = state["farms"][move["farm"]]
	if move["type"] in ["list_land", "unlist_land"]:
		var own: Dictionary = own_plot(farm, move["plot"])
		if own.is_empty():
			return "no_such_plot"
		if move["type"] == "unlist_land":
			return "not_listed" if (own["plot"]["sale"] as Dictionary).is_empty() else ""
		return _check_list(data, move, farm, own["kind"])
	var offer: Dictionary = _offer(state, move["farm"], move["plot"])
	if offer.is_empty():
		return "no_such_plot"
	var reason: String = _check_offer(data, state, farm, offer)
	if reason != "":
		return reason
	var ask: int = offer["plot"]["sale"]["price"]
	if move["type"] == "take_land":
		return "" if int(farm["money"]) >= ask else "no_money"
	if (farm["land_bids"] as Array).has(move["plot"]):
		return "already_bid"
	if int(move["amount"]) < 1:
		return "bad_quantity"
	if int(move["amount"]) >= ask:
		return "bid_above_price"
	return "" if int(farm["money"]) >= int(move["amount"]) else "no_money"


static func _check_list(data: Dictionary, move: Dictionary, farm: Dictionary, kind: String) -> String:
	if _is_last(farm, kind):
		return "last_field"
	var least: int = sale_min(data, kind)
	if int(move["price"]) > int(Trade.rules(data)["price_max"]):
		return "bad_quantity"
	if int(move["price"]) < least or int(move["floor"]) < least:
		return "price_too_low"
	return "floor_above_price" if int(move["floor"]) > int(move["price"]) else ""


## Ohne Acker kein Brot: Der letzte bleibt am Hof. Wiesen dürfen alle weg.
static func _is_last(farm: Dictionary, kind: String) -> bool:
	return kind == "field" and owned(farm, kind) <= 1


## Alles außer dem Geld. Hat der Verkäufer inzwischen nur noch diesen Acker, gilt sein Angebot nicht mehr.
static func _check_offer(data: Dictionary, state: Dictionary, farm: Dictionary, offer: Dictionary) -> String:
	var reason: String = _may_take(data, state, farm, offer["kind"])
	if reason != "":
		return reason
	if _is_last(state["farms"][offer["owner"]], offer["kind"]):
		return "last_field"
	return "seller_done" if (farm["land_blocked"] as Array).has(offer["plot"]["id"]) else ""


static func trade(data: Dictionary, state: Dictionary, move: Dictionary) -> Array:
	var farm: Dictionary = state["farms"][move["farm"]]
	if move["type"] in ["list_land", "unlist_land"]:
		var own: Dictionary = own_plot(farm, move["plot"])
		var listed: bool = move["type"] == "list_land"
		own["plot"]["sale"] = {"price": move["price"], "floor": move["floor"]} if listed else {}
		var args: Dictionary = {"kind": "LAND_" + str(own["kind"]).to_upper()}
		return [{"key": "LAND_LISTED", "args": args.merged({"money": move["price"]})} if listed else {"key": "LAND_UNLISTED", "args": args}]
	var offer: Dictionary = _offer(state, move["farm"], move["plot"])
	var sale: Dictionary = offer["plot"]["sale"]
	if move["type"] == "take_land":
		return _hand_over(data, state, move["farm"], offer, sale["price"])
	# Ein Gegengebot je Stück und Runde. Die Antwort hängt nur vom niedrigsten Preis ab, nicht vom Zufall.
	farm["land_bids"].append(move["plot"])
	if int(move["amount"]) >= int(sale["floor"]):
		return _hand_over(data, state, move["farm"], offer, move["amount"])
	var seller: Dictionary = state["farms"][offer["owner"]]
	var said: Dictionary = {"kind": "LAND_" + str(offer["kind"]).to_upper(), "seller": seller["name"], "money": sale["price"]}
	if int(move["amount"]) * 100 >= int(sale["floor"]) * int(Trade.rules(data)["insult_percent"]):
		return [{"key": "LAND_BID_NO", "args": said}]
	farm["land_blocked"].append(move["plot"])
	Trade.remember(seller, move["farm"], -int(Trade.rules(data)["insult_memory"]))
	return [{"key": "LAND_BID_INSULT", "args": said}]


## Alles, was auf dem Stück ist, geht mit: Wintersaat, Mist, Güte. Nur was der Verkäufer damit vorhatte, nicht.
static func _hand_over(data: Dictionary, state: Dictionary, buyer_id: int, offer: Dictionary, cost: int) -> Array:
	var buyer: Dictionary = state["farms"][buyer_id]
	var seller: Dictionary = state["farms"][offer["owner"]]
	var plot: Dictionary = offer["plot"]
	var list: String = KINDS[offer["kind"]]
	seller[list].erase(plot)
	plot["sale"] = {}
	if offer["kind"] == "field":
		plot["plan"] = ""
	buyer[list].append(plot)
	_pay(buyer, cost)
	seller["money"] += cost
	seller["stats"]["land_sold"] += 1
	seller["stats"]["land_earned"] += cost
	Trade.remember(seller, buyer_id, Trade.rules(data)["deal_memory"])
	Trade.remember(buyer, offer["owner"], Trade.rules(data)["deal_memory"])
	var name: String = "LAND_" + str(offer["kind"]).to_upper()
	# Der Verkäufer liest seine eigene Zeile darunter, die Nachricht für alle bekommt er nicht.
	state["sales"].append({"to": -1, "not": offer["owner"], "key": "NEWS_LAND_TRADED", "args": {"farm": buyer["name"], "other": seller["name"], "kind": name}})
	state["sales"].append({"to": offer["owner"], "key": "CLOSE_LAND_SOLD", "args": {"kind": name, "other": buyer["name"], "money": cost}})
	return [{"key": "LAND_TRADED", "args": {"kind": name, "seller": seller["name"], "money": cost}}]


# --- Sicht ----------------------------------------------------------------------------------------

## Je Sorte: free und total sehen alle gleich, price ist der eigene Preis, full_price der ohne Gunst, sale_min das Wenigste,
## wofür ein Hof ein Stück hergeben darf. offers sind die Angebote der Nachbarn, jedes Feld einzeln: floor bleibt draußen.
static func view(data: Dictionary, state: Dictionary, farm_id: int) -> Dictionary:
	var farm: Dictionary = state["farms"][farm_id]
	var out: Dictionary = {"offers": []}
	for kind: String in KINDS:
		out[kind] = {"free": state["land"][kind]["free"], "total": state["land"][kind]["total"], "price": price(data, state, farm, kind),
			"full_price": full_price(data, state, kind), "reason": check(data, state, farm, kind), "sale_min": sale_min(data, kind)}
	for o: Dictionary in offers(state, farm_id):
		var plot: Dictionary = o["plot"]
		var ask: int = plot["sale"]["price"]
		var reason: String = _check_offer(data, state, farm, o)
		out["offers"].append({"plot": plot["id"], "owner": o["owner"], "kind": o["kind"], "price": ask, "soil": plot.get("soil", 0), "crop": plot.get("crop", ""),
			"manured": plot.get("manured", false), "reason": reason if reason != "" or int(farm["money"]) >= ask else "no_money", "bid_done": (farm["land_bids"] as Array).has(plot["id"])})
	return out
