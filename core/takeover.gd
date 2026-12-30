extends RefCounted
## Ein gefallener Hof kommt unter den Hammer: verdeckte Gebote, ein Los nach dem anderen. Wer am meisten bietet, zahlt sein
## Gebot an den Lehnsherrn und führt den Hof mit Familie, Land und Gebäuden weiter. Bietet keiner, geht das Land in den Vorrat.
## Hof und Spieler sind zweierlei: Ein Spieler heißt nach der Nummer des Hofs, mit dem er angefangen hat, owner am Hof
## nennt ihn. lots[].bids sind geheim: Sie stehen nur im Zustand, nie in einer Sicht oder Meldung.
## Noch nicht in den Rundenablauf eingehängt. Gebraucht werden im Zustand first, lots und lot_turn, am Hof owner und out_round.

const Land := preload("res://core/land.gd")

const BID: String = "bid_farm"


static func rules(data: Dictionary) -> Dictionary:
	return data["rules"]["takeover"]


# --- Das Los --------------------------------------------------------------------------------------

static func min_bid(data: Dictionary, farm: Dictionary) -> int:
	var plots: int = Land.owned(farm, "field") + Land.owned(farm, "meadow")
	return maxi(1, plots * int(data["rules"]["score"]["plot_value"]) * int(rules(data)["min_percent"]) / 100)


## Der Hof ist gerade gefallen (alive und money sind schon weg). Kühe und Land bleiben bis zum Zuschlag liegen.
static func put_up(data: Dictionary, state: Dictionary, farm_id: int) -> void:
	var farm: Dictionary = state["farms"][farm_id]
	for cow: Dictionary in farm["cows"]:
		cow["sale"] = {}
	state["lots"].append({"farm": farm_id, "min": min_bid(data, farm), "bids": []})
	if own_farms(state, farm["owner"]).is_empty():
		state["farms"][farm["owner"]]["out_round"] = state["round"]
	_tell(state, "NEWS_FARM_AUCTION", {"farm": farm["name"]})


## Nach dem Rundenabschluss, wenn die Partie weitergeht. Danach ist phase „auction“, wenn jemand bieten kann, sonst „play“.
static func begin(data: Dictionary, state: Dictionary) -> void:
	state["lot_turn"] = 0
	_go_on(data, state)


static func _go_on(data: Dictionary, state: Dictionary) -> void:
	while not (state["lots"] as Array).is_empty():
		var lot: Dictionary = state["lots"][0]
		if int(state["lot_turn"]) < bidders(state, lot).size():
			state["phase"] = "auction"
			return
		_close_lot(data, state, lot)
		state["lots"].pop_front()
		state["lot_turn"] = 0
	state["phase"] = "play"


# --- Wer bietet -----------------------------------------------------------------------------------

## Die lebenden Höfe eines Spielers: der, mit dem er angefangen hat, zuerst, dann nach Nummer.
static func own_farms(state: Dictionary, player: int) -> Array:
	var out: Array = range((state["farms"] as Array).size()).filter(func(i: int) -> bool: return state["farms"][i]["alive"] and int(state["farms"][i]["owner"]) == player)
	if out.has(player):
		out.erase(player)
		out.push_front(player)
	return out


## Die eigenen Höfe, die das Mindestgebot dieses Loses zahlen können.
static func payers(state: Dictionary, lot: Dictionary, player: int) -> Array:
	return own_farms(state, player).filter(func(i: int) -> bool: return int(state["farms"][i]["money"]) >= int(lot["min"]))


## Spieler in der Reihenfolge, in der sie bieten. Solange ein Los läuft, bewegt sich kein Geld, die Liste bleibt also gleich.
static func bidders(state: Dictionary, lot: Dictionary) -> Array:
	var count: int = (state["farms"] as Array).size()
	var seller: int = state["farms"][lot["farm"]]["owner"]
	return range(count).map(func(i: int) -> int: return (int(state["first"]) + i) % count) \
		.filter(func(player: int) -> bool: return player != seller and not payers(state, lot, player).is_empty())


## Wer jetzt bietet, -1 = keine Versteigerung.
static func current_player(state: Dictionary) -> int:
	return bidders(state, state["lots"][0])[state["lot_turn"]] if state["phase"] == "auction" else -1


static func current_farm(state: Dictionary) -> int:
	var player: int = current_player(state)
	return own_farms(state, player)[0] if player >= 0 else -1


# --- Bieten ---------------------------------------------------------------------------------------

## Der Zug: {type: "bid_farm", farm: wer zahlt, lot: Nummer des gefallenen Hofs, amount}. amount 0 = nicht bieten.
static func check(state: Dictionary, move: Dictionary) -> String:
	if state["phase"] != "auction" or int(move["lot"]) != int(state["lots"][0]["farm"]):
		return "not_auction"
	if int(move["farm"]) < 0 or int(move["farm"]) >= (state["farms"] as Array).size():
		return "not_your_farm"
	var farm: Dictionary = state["farms"][move["farm"]]
	if int(farm["owner"]) == int(state["farms"][move["lot"]]["owner"]):
		return "own_lot"
	if int(farm["owner"]) != current_player(state):
		return "not_your_turn"
	if not farm["alive"]:
		return "not_your_farm"
	if int(move["amount"]) < 0:
		return "bad_quantity"
	if int(move["amount"]) == 0:
		return ""
	if int(move["amount"]) < int(state["lots"][0]["min"]):
		return "bid_too_low"
	return "" if int(farm["money"]) >= int(move["amount"]) else "no_money"


## Alle erlaubten Züge des Bieters, der Betrag als Grenzen.
static func moves(state: Dictionary) -> Array:
	var player: int = current_player(state)
	if player < 0:
		return []
	var lot: Dictionary = state["lots"][0]
	var out: Array = [{"farm": current_farm(state), "type": BID, "lot": lot["farm"], "amount": 0}]
	for i: int in payers(state, lot, player):
		out.append({"farm": i, "type": BID, "lot": lot["farm"], "amount_min": lot["min"], "amount_max": state["farms"][i]["money"]})
	return out


## Nur nach check. Die Meldungen sind allein für den Bieter.
static func bid(data: Dictionary, state: Dictionary, move: Dictionary) -> Array:
	var events: Array = []
	if int(move["amount"]) > 0:
		state["lots"][0]["bids"].append({"farm": move["farm"], "amount": move["amount"]})
		events.append({"key": "FARM_BID", "args": {"farm": state["farms"][move["lot"]]["name"], "money": move["amount"]}})
	state["lot_turn"] += 1
	_go_on(data, state)
	return events


# --- Der Zuschlag ---------------------------------------------------------------------------------

static func _close_lot(data: Dictionary, state: Dictionary, lot: Dictionary) -> void:
	var farm: Dictionary = state["farms"][lot["farm"]]
	if (lot["bids"] as Array).is_empty():
		farm["cows"] = []
		_tell(state, "NEWS_FARM_UNSOLD", {"farm": farm["name"]})
		_tell(state, "NEWS_LAND_BACK", {"farm": farm["name"]}.merged(Land.give_back(state, farm)))
		return
	var best: Dictionary = lot["bids"][0]
	for b: Dictionary in lot["bids"]:
		if _beats(state, b, best):
			best = b
	var payer: Dictionary = state["farms"][best["farm"]]
	payer["money"] -= int(best["amount"])
	_hand_over(data, state, lot["farm"], payer["owner"])
	_tell(state, "NEWS_FARM_WON", {"farm": payer["name"], "other": farm["name"], "money": best["amount"]})


## Bei gleichem Betrag zählt das Ansehen des zahlenden Hofs. Ist auch das gleich, bleibt es beim früheren Gebot.
static func _beats(state: Dictionary, a: Dictionary, b: Dictionary) -> bool:
	if int(a["amount"]) != int(b["amount"]):
		return int(a["amount"]) > int(b["amount"])
	return int(state["farms"][a["farm"]]["reputation"]) > int(state["farms"][b["farm"]]["reputation"])


## Was hier nicht steht, bleibt am Hof: Familie, Talente, Land, Kühe, Gebäude, Vorräte. Ruf und Bekanntschaften gehörten dem
## alten Besitzer. bust 1: Verwandtschaft, die hilft, hat der neue hier keine.
static func _hand_over(data: Dictionary, state: Dictionary, farm_id: int, player: int) -> void:
	var farm: Dictionary = state["farms"][farm_id]
	farm.merge({"owner": player, "alive": true, "money": 0, "bust": 1, "reputation": rules(data)["reputation"], "favor": rules(data)["favor"],
		"lies": [], "bids": [], "blocked": [], "distrust": 0, "caught": false, "corvee": "none", "hands": 0, "hands_next": 0}, true)
	for id: String in farm["tricks"]:
		farm["tricks"][id] = 0
	farm["memory"].fill(0)
	for who: Dictionary in state["farms"] + state["traders"]:
		who["memory"][farm_id] = 0


## Der Bericht der Runde ist schon geschrieben, wird aber erst nach der Versteigerung gelesen.
static func _tell(state: Dictionary, key: String, args: Dictionary) -> void:
	state["report"].append({"to": -1, "key": key, "args": args})
