extends RefCounted
## Der Spielkern. Alles Spielbare läuft über create, view, legal_moves und apply.
## data sind die geprüften Epochendaten (unveränderlich), state ist der ganze Spielstand als reine Daten.

const Rng := preload("res://core/rng.gd")
const Canon := preload("res://core/canon.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Haggle := preload("res://core/haggle.gd")
const Closing := preload("res://core/closing.gd")
const View := preload("res://core/view.gd")
const StateCheck := preload("res://core/state_check.gd")
const Neighbours := preload("res://core/neighbours.gd")

const FORMAT: int = 2
const GOALS: Array[String] = ["estate", "richest", "breeder", "race"]

## Form jedes Zugs. „farm“ und „type“ kommen immer dazu, unbekannte Felder werden abgelehnt.
const MOVES: Dictionary = {
	"sow": {"field": TYPE_INT, "crop": TYPE_STRING},
	"harvest": {"field": TYPE_INT},
	"manure": {"field": TYPE_INT},
	"mow": {"meadow": TYPE_INT},
	"care": {"cow": TYPE_INT},
	"corvee": {"mode": TYPE_STRING},
	"market_day": {},
	"buy_good": {"good": TYPE_STRING, "qty": TYPE_INT},
	"sell_good": {"good": TYPE_STRING, "qty": TYPE_INT},
	"hire_hand": {},
	"hire_laborer": {},
	"ask_land": {"kind": TYPE_STRING},
	"look": {"cow": TYPE_INT, "aspect": TYPE_STRING},
	"haggle_buy": {"cow": TYPE_INT},
	"haggle_sell": {"cow": TYPE_INT, "trader": TYPE_INT, "disclose": TYPE_ARRAY},
	"bid": {"amount": TYPE_INT},
	"complain": {"what": TYPE_STRING},
	"silence": {},
	"walk": {},
	"shake": {},
	"quick_sell_cow": {"cow": TYPE_INT},
	"offer_cow": {"cow": TYPE_INT, "to": TYPE_INT, "price": TYPE_INT, "disclose": TYPE_ARRAY, "quick": TYPE_BOOL},
	"ask_cow": {"cow": TYPE_INT, "to": TYPE_INT, "price": TYPE_INT, "quick": TYPE_BOOL},
	"answer_ask": {"price": TYPE_INT, "disclose": TYPE_ARRAY},
	"end_turn": {},
}
const IN_HAGGLE: Array[String] = ["bid", "complain", "silence", "walk", "shake", "look"]

var data: Dictionary
var state: Dictionary


# --- Anlegen, Speichern, Laden --------------------------------------------------------------------

## config: {seed, farms: [{name, control, character, shirt}], rounds?, goal?: {type, target}}
## Liefert {ok, reason, game}.
static func create(epoch: Dictionary, config: Dictionary) -> Dictionary:
	var reason: String = check_config(epoch, config)
	if reason != "":
		return {"ok": false, "reason": reason, "game": null}
	var game := new()
	game.data = epoch
	game._setup(config)
	return {"ok": true, "reason": "", "game": game}


static func check_config(epoch: Dictionary, config: Dictionary) -> String:
	var limits: Dictionary = epoch["rules"]["game"]
	if typeof(config.get("seed")) != TYPE_INT:
		return "config_seed"
	if typeof(config.get("farms")) != TYPE_ARRAY:
		return "config_farms"
	var count: int = (config["farms"] as Array).size()
	if count < int(limits["farms_min"]) or count > int(limits["farms_max"]):
		return "config_farm_count"
	for farm: Variant in config["farms"]:
		if typeof(farm) != TYPE_DICTIONARY or typeof(farm.get("name")) != TYPE_STRING or typeof(farm.get("control")) != TYPE_STRING:
			return "config_farm"
		if typeof(farm.get("character", "")) != TYPE_STRING or typeof(farm.get("shirt", 0)) != TYPE_INT:
			return "config_farm"
	var rounds: Variant = config.get("rounds", limits["rounds"])
	if typeof(rounds) != TYPE_INT or rounds < int(limits["rounds_min"]) or rounds > int(limits["rounds_max"]):
		return "config_rounds"
	var goal: Variant = config.get("goal", {"type": "estate", "target": 0})
	if typeof(goal) != TYPE_DICTIONARY or not GOALS.has(goal.get("type")) or typeof(goal.get("target", 0)) != TYPE_INT:
		return "config_goal"
	if goal["type"] == "race" and int(goal.get("target", 0)) <= 0:
		return "config_goal"
	return ""


func _setup(config: Dictionary) -> void:
	var rules: Dictionary = data["rules"]
	var goal: Dictionary = config.get("goal", {"type": "estate"})
	state = {
		"format": FORMAT, "epoch": rules["id"], "data_hash": Canon.hash_of(data), "rng": Rng.seeded(config["seed"]), "public_code": 0,
		"phase": "play", "round": 0, "rounds": config.get("rounds", rules["game"]["rounds"]), "goal": {"type": goal["type"], "target": goal.get("target", 0)},
		"order": [], "turn": 0, "farms": [], "market": {}, "offers": [], "traders": [], "negotiation": {}, "deal": {}, "weather": "", "growth": 0, "harvest_grade": 1,
		"laborers_hired": 0, "next_id": 1, "report": [], "rumour": {}, "ranking": [],
	}
	var r: Array = state["rng"]
	state["public_code"] = Rng.roll(r, 1000000)
	for good: String in data["goods_list"]:
		state["market"][good] = {"level": int(data["goods"][good]["season"][0]) * 100, "shock": 100}
	var count: int = (config["farms"] as Array).size()
	for f: Dictionary in config["farms"]:
		state["farms"].append(_new_farm(f, count))
	for kind: String in data["trader_list"]:
		var memory: Array = []
		memory.resize(count)
		memory.fill(0)
		state["traders"].append({"type": kind, "name": Rng.pick(r, data["traders"][kind]["names"]), "place": "away", "wants": 0, "memory": memory})
	Closing.start_round(data, state)


func _new_farm(f: Dictionary, count: int) -> Dictionary:
	var start: Dictionary = data["rules"]["start"]
	var farm: Dictionary = {
		"name": f["name"], "control": f["control"], "character": f.get("character", ""), "shirt": f.get("shirt", 0), "alive": true, "money": start["money"],
		"people": start["people"], "hands": 0, "hands_next": 0, "days": 0, "stock": start["stock"].duplicate(), "manure": start["manure"],
		"fields": [], "meadows": [], "cows": [], "reputation": start["reputation"], "favor": start["favor"], "bust": 0, "bust_rounds": [],
		"corvee": "none", "market_day": false, "looks_free": 0, "land_bid": "", "laborers": 0, "blocked": [], "lies": [],
		"deals": 0, "visited": 0, "memory": [],
		"stats": {"bought": 0, "spent": 0, "sold": 0, "earned": 0, "looks": 0, "near_bought": 0, "near_spent": 0, "near_sold": 0, "near_earned": 0},
	}
	farm["memory"].resize(count)
	farm["memory"].fill(0)
	for i: int in int(start["fields"]):
		var field: Dictionary = Closing.new_field(start["soil"])
		if i < int(start["rye_fields"]):
			field["crop"] = "rye"
		farm["fields"].append(field)
	for i: int in int(start["meadows"]):
		farm["meadows"].append({"mowed": false})
	for i: int in int(start["cows"]):
		# Gleiche Ausgangslage für alle: gleiche Eckwerte, nur Name und Aussehen unterscheiden sich.
		var cow: Dictionary = Cows.own(Cows.generate(data, state, start["cow"]["age"], start["cow"]["age"], 0), true)
		for key: String in ["weight", "milk", "health", "temper"]:
			cow[key] = start["cow"][key]
		farm["cows"].append(cow)
	return farm


func to_json() -> String:
	return Canon.to_text(state)


func state_hash() -> String:
	return Canon.hash_of(state)


## Liefert {ok, reason, game}. Ein Spielstand passt nur zu den Daten, mit denen er entstanden ist.
static func from_json(epoch: Dictionary, text: String) -> Dictionary:
	var parsed: Dictionary = Canon.parse(text)
	if not parsed["ok"] or typeof(parsed["value"]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "save_broken", "game": null}
	var loaded: Dictionary = parsed["value"]
	if not is_same(typeof(loaded.get("format")), TYPE_INT) or loaded["format"] != FORMAT:
		return {"ok": false, "reason": "save_format", "game": null}
	if loaded.get("data_hash") != Canon.hash_of(epoch):
		return {"ok": false, "reason": "save_other_data", "game": null}
	var game := new()
	game.data = epoch
	var count: Variant = loaded.get("farms")
	if typeof(count) != TYPE_ARRAY or (count as Array).size() < 1:
		return {"ok": false, "reason": "save_broken", "game": null}
	var farms: Array = []
	for i: int in (count as Array).size():
		farms.append({"name": "", "control": ""})
	game._setup({"seed": 0, "farms": farms})
	if not StateCheck.fits(game.state, loaded):
		return {"ok": false, "reason": "save_broken", "game": null}
	game.state = loaded
	return {"ok": true, "reason": "", "game": game}


# --- Abfragen -------------------------------------------------------------------------------------

func view(farm_id: int) -> Dictionary:
	return View.build(data, state, farm_id)


## Wer gerade antworten muss. Während eines Handels unter Nachbarn ist das auch mal der andere Hof.
func current_farm() -> int:
	if state["phase"] != "play":
		return -1
	return state["order"][state["turn"]] if (state["deal"] as Dictionary).is_empty() else state["deal"]["turn"]


func is_over() -> bool:
	return state["phase"] == "over"


## Alle erlaubten Züge des Hofs. Mengen und Preise stehen als Grenzen dabei:
## {type: "sell_good", good, qty_min, qty_max} bzw. {type: "bid", amount_min, amount_max}.
func legal_moves(farm_id: int) -> Array:
	var out: Array = []
	if farm_id != current_farm():
		return out
	var farm: Dictionary = state["farms"][farm_id]
	var tries: Array = []
	if not (state["deal"] as Dictionary).is_empty():
		tries = _deal_candidates(farm_id, out)
	elif not (state["negotiation"] as Dictionary).is_empty():
		tries = _haggle_candidates(farm_id, out)
	else:
		tries = _farm_candidates(farm, farm_id, out)
	for t: Dictionary in tries:
		t["farm"] = farm_id
		if check(t) == "":
			out.append(t)
	return out


func _haggle_candidates(farm_id: int, out: Array) -> Array:
	var n: Dictionary = state["negotiation"]
	var tries: Array = [{"type": "silence"}, {"type": "walk"}, {"type": "shake"}]
	for aspect: String in Cows.ASPECTS:
		tries.append({"type": "complain", "what": aspect})
		if n["mode"] == "buy":
			tries.append({"type": "look", "cow": n["cow"], "aspect": aspect})
	if n["mode"] == "buy":
		for id: String in data["quirk_list_ids"]:
			tries.append({"type": "complain", "what": id})
	if n["status"] == Haggle.OPEN:
		var lo: int = int(n["last_bid"]) + 1 if n["mode"] == "buy" else int(n["price"])
		var hi: int = mini(n["price"], state["farms"][farm_id]["money"]) if n["mode"] == "buy" else int(n["last_bid"]) - 1 if int(n["last_bid"]) > 0 else int(data["rules"]["haggle"]["demand_max"])
		if lo <= hi:
			out.append({"farm": farm_id, "type": "bid", "amount_min": lo, "amount_max": hi})
	return tries


func _deal_candidates(farm_id: int, out: Array) -> Array:
	var d: Dictionary = state["deal"]
	var most: int = data["rules"]["haggle"]["demand_max"]
	if d["status"] == Neighbours.ASKED:
		out.append({"farm": farm_id, "type": "answer_ask", "disclose": [], "price_min": maxi(1, d["bid"]), "price_max": most})
		return [{"type": "walk"}]
	var tries: Array = [{"type": "silence"}, {"type": "walk"}, {"type": "shake"}]
	for aspect: String in Cows.ASPECTS:
		tries.append({"type": "look", "cow": d["cow"], "aspect": aspect})
		tries.append({"type": "complain", "what": aspect})
	for id: String in data["quirk_list_ids"]:
		tries.append({"type": "complain", "what": id})
	if not d["quick"]:
		var buying: bool = farm_id == int(d["buyer"])
		var lo: int = int(d["bid"]) + 1 if buying else maxi(1, d["bid"])
		var hi: int = mini(d["price"], state["farms"][farm_id]["money"]) if buying else int(d["price"]) - 1
		if lo <= hi:
			out.append({"farm": farm_id, "type": "bid", "amount_min": lo, "amount_max": hi})
	return tries


func _farm_candidates(farm: Dictionary, farm_id: int, out: Array) -> Array:
	var tries: Array = [{"type": "end_turn"}, {"type": "market_day"}, {"type": "hire_hand"}, {"type": "hire_laborer"},
		{"type": "corvee", "mode": "work"}, {"type": "corvee", "mode": "pay"}, {"type": "ask_land", "kind": "field"}, {"type": "ask_land", "kind": "meadow"}]
	for i: int in (farm["fields"] as Array).size():
		for crop: String in data["crops"]:
			tries.append({"type": "sow", "field": i, "crop": crop})
		tries.append({"type": "harvest", "field": i})
		tries.append({"type": "manure", "field": i})
	for i: int in (farm["meadows"] as Array).size():
		tries.append({"type": "mow", "meadow": i})
	for cow: Dictionary in farm["cows"]:
		tries.append({"type": "care", "cow": cow["id"]})
		tries.append({"type": "quick_sell_cow", "cow": cow["id"]})
		for i: int in (state["farms"] as Array).size():
			_add_priced(out, {"farm": farm_id, "type": "offer_cow", "cow": cow["id"], "to": i, "disclose": [], "quick": false}, data["rules"]["haggle"]["demand_max"])
		for t: int in (state["traders"] as Array).size():
			tries.append({"type": "haggle_sell", "cow": cow["id"], "trader": t, "disclose": []})
	for i: int in (state["farms"] as Array).size():
		for cow: Dictionary in state["farms"][i]["cows"]:
			_add_priced(out, {"farm": farm_id, "type": "ask_cow", "cow": cow["id"], "to": i, "quick": false}, farm["money"])
	for o: Dictionary in state["offers"]:
		tries.append({"type": "haggle_buy", "cow": o["id"]})
		for aspect: String in Cows.ASPECTS:
			tries.append({"type": "look", "cow": o["id"], "aspect": aspect})
	for good: String in data["goods_list"]:
		if not farm["stock"].has(good):
			continue
		if int(farm["stock"][good]) > 0:
			out.append({"farm": farm_id, "type": "sell_good", "good": good, "qty_min": 1, "qty_max": farm["stock"][good]})
		var most: int = _affordable(farm, good)
		if most > 0:
			out.append({"farm": farm_id, "type": "buy_good", "good": good, "qty_min": 1, "qty_max": most})
	return tries


## Handel mit dem Nachbarn: Der Preis steht als Grenze dabei, wie bei Geboten.
func _add_priced(out: Array, move: Dictionary, most: int) -> void:
	if check(move.merged({"price": 1})) == "":
		out.append(move.merged({"price_min": 1, "price_max": most}))


func _affordable(farm: Dictionary, good: String) -> int:
	var lo: int = 0
	var hi: int = data["rules"]["trade"]["max_qty"]
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if int(Market.quote(data, state, good, mid, true, Market.percent(data, true, farm["market_day"]))["total"]) <= int(farm["money"]):
			lo = mid
		else:
			hi = mid - 1
	return lo


# --- Züge -----------------------------------------------------------------------------------------

## Prüft und führt aus. Liefert {ok, reason, events}; bei Ablehnung bleibt der Zustand unberührt.
func apply(move: Variant) -> Dictionary:
	var reason: String = check(move)
	if reason != "":
		return {"ok": false, "reason": reason, "events": []}
	return {"ok": true, "reason": "", "events": _execute(move)}


static func _shape_reason(move: Variant) -> String:
	if typeof(move) != TYPE_DICTIONARY:
		return "move_shape"
	if typeof(move.get("type")) != TYPE_STRING or not MOVES.has(move["type"]):
		return "move_unknown"
	var fields: Dictionary = MOVES[move["type"]]
	if typeof(move.get("farm")) != TYPE_INT or (move as Dictionary).size() != fields.size() + 2:
		return "move_shape"
	for key: String in fields:
		if typeof(move.get(key)) != int(fields[key]):
			return "move_shape"
	return ""


## Leerer Text = erlaubt, sonst der Grundschlüssel.
func check(move: Variant) -> String:
	var shape: String = _shape_reason(move)
	if shape != "":
		return shape
	if state["phase"] != "play":
		return "game_over"
	if int(move["farm"]) != current_farm():
		return "not_your_turn"
	var type: String = move["type"]
	var farm: Dictionary = state["farms"][move["farm"]]
	if not (state["deal"] as Dictionary).is_empty():
		return Neighbours.check_reply(data, state, move)
	if type == "answer_ask":
		return "no_negotiation"
	if IN_HAGGLE.has(type):
		if type != "look" or not (state["negotiation"] as Dictionary).is_empty():
			return _check_haggle(move, farm)
	elif not (state["negotiation"] as Dictionary).is_empty():
		return "negotiation_open"
	match type:
		"sow", "harvest", "manure":
			return _check_field(move, farm)
		"mow":
			return _check_mow(move, farm)
		"care":
			return _check_care(move, farm)
		"corvee":
			return _check_corvee(move, farm)
		"market_day":
			return _check_market_day(farm)
		"buy_good", "sell_good":
			return _check_trade(move, farm)
		"hire_hand", "hire_laborer":
			return _check_hire(type, farm)
		"ask_land":
			return _check_land(move, farm)
		"look":
			return _check_look(move, farm)
		"haggle_buy":
			return _check_open_buy(move, farm)
		"haggle_sell", "quick_sell_cow":
			return _check_sell_cow(move, farm)
		"offer_cow", "ask_cow":
			return Neighbours.check_open(data, state, move)
	return ""


func _season() -> int:
	return Closing.season(state)


func _need_days(farm: Dictionary, days: int) -> String:
	return "" if int(farm["days"]) >= days else "no_days"


func _check_field(move: Dictionary, farm: Dictionary) -> String:
	var work: Dictionary = data["rules"]["work"]
	if int(move["field"]) < 0 or int(move["field"]) >= (farm["fields"] as Array).size():
		return "no_such_field"
	var field: Dictionary = farm["fields"][move["field"]]
	match move["type"]:
		"sow":
			if not data["crops"].has(move["crop"]):
				return "no_such_crop"
			var crop: Dictionary = data["crops"][move["crop"]]
			if int(crop["sow_season"]) != _season():
				return "wrong_season"
			if field["crop"] != "":
				return "field_taken"
			if int(farm["stock"][crop["good"]]) < int(crop["seed"]):
				return "no_seed"
			return _need_days(farm, work["sow"])
		"harvest":
			if _season() != Closing.SUMMER:
				return "wrong_season"
			if field["crop"] == "":
				return "field_empty"
			if field["harvested"]:
				return "already_done"
			return _need_days(farm, work["harvest"])
	if field["manured"]:
		return "already_done"
	if int(farm["manure"]) < int(data["rules"]["field"]["manure_per_field"]):
		return "no_manure"
	return _need_days(farm, work["manure"])


func _check_mow(move: Dictionary, farm: Dictionary) -> String:
	if _season() != Closing.SUMMER:
		return "wrong_season"
	if int(move["meadow"]) < 0 or int(move["meadow"]) >= (farm["meadows"] as Array).size():
		return "no_such_meadow"
	if farm["meadows"][move["meadow"]]["mowed"]:
		return "already_done"
	return _need_days(farm, data["rules"]["work"]["mow"])


func _own_cow(farm: Dictionary, id: int) -> Dictionary:
	for cow: Dictionary in farm["cows"]:
		if int(cow["id"]) == id:
			return cow
	return {}


func _check_care(move: Dictionary, farm: Dictionary) -> String:
	var cow: Dictionary = _own_cow(farm, move["cow"])
	if cow.is_empty():
		return "no_such_cow"
	if cow["cared"] or not Cows.is_adult(data, cow):
		return "already_done"
	return _need_days(farm, Cows.care_days(data, cow))


func _check_corvee(move: Dictionary, farm: Dictionary) -> String:
	if farm["corvee"] == "none":
		return "wrong_season"
	if farm["corvee"] != "open":
		return "already_done"
	if move["mode"] == "work":
		return _need_days(farm, data["rules"]["lord"]["corvee_days"][_season()])
	if move["mode"] == "pay":
		return "" if int(farm["money"]) >= Closing.corvee_fee(data, state) else "no_money"
	return "move_shape"


func _check_market_day(farm: Dictionary) -> String:
	if farm["market_day"]:
		return "already_done"
	return _need_days(farm, data["rules"]["work"]["market_day"])


func _check_trade(move: Dictionary, farm: Dictionary) -> String:
	if not (farm["stock"] as Dictionary).has(move["good"]):
		return "no_such_good"
	var qty: int = move["qty"]
	if qty < 1 or qty > int(data["rules"]["trade"]["max_qty"]):
		return "bad_quantity"
	if move["type"] == "sell_good":
		return "" if int(farm["stock"][move["good"]]) >= qty else "no_stock"
	var cost: int = Market.quote(data, state, move["good"], qty, true, Market.percent(data, true, farm["market_day"]))["total"]
	return "" if int(farm["money"]) >= cost else "no_money"


func _check_hire(type: String, farm: Dictionary) -> String:
	var labor: Dictionary = data["rules"]["labor"]
	if type == "hire_laborer":
		if int(labor["day_price"][_season()]) == 0:
			return "wrong_season"
		if int(farm["laborers"]) >= int(labor["laborers_max"]):
			return "nobody_left"
		return "" if int(farm["money"]) >= Closing.day_price(data, state) else "no_money"
	if _season() != Closing.AUTUMN:
		return "wrong_season"
	if int(farm["reputation"]) < int(labor["hand_reputation_min"]):
		return "bad_reputation"
	return "" if int(farm["hands_next"]) < int(labor["hands_max"]) else "nobody_left"


func _check_land(move: Dictionary, farm: Dictionary) -> String:
	if _season() != Closing.WINTER:
		return "wrong_season"
	if move["kind"] != "field" and move["kind"] != "meadow":
		return "move_shape"
	if farm["land_bid"] != "":
		return "already_done"
	return "" if int(farm["money"]) >= int(data["rules"]["lord"]["land_price"]) else "no_money"


func _offer(id: int, farm_id: int) -> Dictionary:
	for o: Dictionary in state["offers"]:
		if int(o["id"]) == id and (int(o["place"]) == -1 or int(o["place"]) == farm_id):
			return o
	return {}


func _check_offer(move: Dictionary, farm: Dictionary) -> String:
	var o: Dictionary = _offer(move["cow"], move["farm"])
	if o.is_empty():
		return "no_such_cow"
	if int(o["place"]) == -1 and not farm["market_day"]:
		return "no_market_day"
	return ""


func _check_look(move: Dictionary, farm: Dictionary) -> String:
	var reason: String = _check_offer(move, farm)
	if reason != "":
		return reason
	if not Cows.ASPECTS.has(move["aspect"]):
		return "no_such_aspect"
	return "" if int(farm["looks_free"]) > 0 else _need_days(farm, data["rules"]["work"]["look_extra"])


func _check_open_buy(move: Dictionary, farm: Dictionary) -> String:
	var reason: String = _check_offer(move, farm)
	if reason != "":
		return reason
	return "trader_done" if (farm["blocked"] as Array).has("cow:%d" % int(move["cow"])) else ""


func _check_sell_cow(move: Dictionary, farm: Dictionary) -> String:
	var cow: Dictionary = _own_cow(farm, move["cow"])
	if cow.is_empty():
		return "no_such_cow"
	if not cow["revealed"]:
		return "cow_too_new"
	if move["type"] == "quick_sell_cow":
		return ""
	if int(move["trader"]) < 0 or int(move["trader"]) >= (state["traders"] as Array).size():
		return "no_such_trader"
	var trader: Dictionary = state["traders"][move["trader"]]
	if trader["place"] == "market":
		if not farm["market_day"]:
			return "no_market_day"
	elif trader["place"] != "yard:%d" % int(move["farm"]):
		return "trader_away"
	if int(trader["wants"]) <= 0 or (farm["blocked"] as Array).has(_sale_key(move)):
		return "trader_done"
	var told: Array = move["disclose"]
	for i: int in told.size():
		if typeof(told[i]) != TYPE_STRING or not (cow["quirks"] as Array).has(told[i]) or told.find(told[i]) != i:
			return "no_such_quirk"
	return ""


func _sale_key(move: Dictionary) -> String:
	return "sale:%d:%d" % [int(move["cow"]), int(move["trader"])]


func _check_haggle(move: Dictionary, farm: Dictionary) -> String:
	var n: Dictionary = state["negotiation"]
	if n.is_empty():
		return "no_negotiation"
	var buying: bool = n["mode"] == "buy"
	match move["type"]:
		"look":
			if not buying or int(move["cow"]) != int(n["cow"]):
				return "negotiation_open"
			return _check_look(move, farm)
		"walk":
			return ""
		"shake":
			return "" if not buying or int(farm["money"]) >= int(n["price"]) else "no_money"
	if n["status"] != Haggle.OPEN:
		return "already_agreed"
	match move["type"]:
		"bid":
			if int(move["amount"]) < 1 or int(move["amount"]) > int(data["rules"]["haggle"]["demand_max"]):
				return "bad_quantity"
			if buying and int(move["amount"]) > int(farm["money"]):
				return "no_money"
			return Haggle.check_bid(n, move["amount"])
		"complain":
			var known: bool = Cows.ASPECTS.has(move["what"]) or (buying and data["quirks"].has(move["what"]))
			if not known:
				return "no_such_aspect"
			return "already_done" if (n["named"] as Array).has(move["what"]) else ""
	return ""


# --- Ausführen (nur nach check) -------------------------------------------------------------------

func _execute(move: Dictionary) -> Array:
	var farm: Dictionary = state["farms"][move["farm"]]
	var work: Dictionary = data["rules"]["work"]
	if not (state["deal"] as Dictionary).is_empty():
		return Neighbours.reply(data, state, move)
	match move["type"]:
		"offer_cow", "ask_cow":
			return Neighbours.open(data, state, move)
		"sow":
			var crop: Dictionary = data["crops"][move["crop"]]
			farm["days"] -= int(work["sow"])
			farm["stock"][crop["good"]] -= int(crop["seed"])
			farm["fields"][move["field"]]["crop"] = move["crop"]
		"harvest":
			farm["days"] -= int(work["harvest"])
			farm["fields"][move["field"]]["harvested"] = true
		"manure":
			var field: Dictionary = farm["fields"][move["field"]]
			farm["days"] -= int(work["manure"])
			farm["manure"] -= int(data["rules"]["field"]["manure_per_field"])
			field["manured"] = true
			field["soil"] = mini(int(data["rules"]["field"]["soil_max"]), int(field["soil"]) + int(data["rules"]["field"]["manure_gain"]))
		"mow":
			farm["days"] -= int(work["mow"])
			farm["meadows"][move["meadow"]]["mowed"] = true
		"care":
			var cow: Dictionary = _own_cow(farm, move["cow"])
			farm["days"] -= Cows.care_days(data, cow)
			cow["cared"] = true
		"corvee":
			farm["corvee"] = move["mode"]
			if move["mode"] == "pay":
				farm["money"] -= Closing.corvee_fee(data, state)
			else:
				farm["days"] -= int(data["rules"]["lord"]["corvee_days"][_season()])
				farm["favor"] = mini(100, int(farm["favor"]) + int(data["rules"]["lord"]["favor_corvee"]))
		"market_day":
			farm["days"] -= int(work["market_day"])
			farm["market_day"] = true
			farm["looks_free"] += int(data["rules"]["look"]["free_market"])
		"buy_good", "sell_good":
			return _trade(move, farm)
		"hire_hand":
			farm["hands_next"] += 1
		"hire_laborer":
			farm["money"] -= Closing.day_price(data, state)
			farm["days"] += int(work["laborer_days"])
			farm["laborers"] += 1
			state["laborers_hired"] += 1
		"ask_land":
			farm["land_bid"] = move["kind"]
		"look":
			return _look(move, farm)
		"haggle_buy":
			return _open_buy(move, farm)
		"haggle_sell":
			return _open_sell(move, farm)
		"quick_sell_cow":
			var cow: Dictionary = _own_cow(farm, move["cow"])
			var price: int = Cows.quick_price(data, cow, state["market"]["cattle"]["level"])
			_sold(farm, cow, price)
			return [_event("COW_QUICK_SOLD", {"cow": cow["name"], "money": price})]
		"end_turn":
			_end_turn()
		_:
			return _haggle(move, farm)
	return []


static func _event(key: String, args: Dictionary = {}) -> Dictionary:
	return {"key": key, "args": args}


func _trade(move: Dictionary, farm: Dictionary) -> Array:
	var buying: bool = move["type"] == "buy_good"
	var q: Dictionary = Market.quote(data, state, move["good"], move["qty"], buying, Market.percent(data, buying, farm["market_day"]))
	state["market"][move["good"]]["level"] = q["level"]
	farm["stock"][move["good"]] += int(move["qty"]) if buying else -int(move["qty"])
	farm["money"] += -int(q["total"]) if buying else int(q["total"])
	return [_event("GOOD_BOUGHT" if buying else "GOOD_SOLD", {"good": "GOOD_" + str(move["good"]).to_upper(), "unit": "UNIT_" + str(move["good"]).to_upper(), "n": move["qty"], "money": q["total"]})]


func _look(move: Dictionary, farm: Dictionary) -> Array:
	var o: Dictionary = _offer(move["cow"], move["farm"])
	if int(farm["looks_free"]) > 0:
		farm["looks_free"] -= 1
	else:
		farm["days"] -= int(data["rules"]["work"]["look_extra"])
	farm["stats"]["looks"] += 1
	var seen: Dictionary = o["seen"][move["farm"]]
	Cows.look(data, state, o["cow"], seen, move["aspect"])
	return [_event("LOOK_" + str(move["aspect"]).to_upper(), {"cow": o["cow"]["name"], "from": seen[move["aspect"]][0], "to": seen[move["aspect"]][1]})]


func _open_patience(kind: Dictionary, farm_id: int, trader: int) -> int:
	return int(kind["patience"]) + Rng.between(state["rng"], -1, 1) + View.goodwill(data, state, farm_id, trader) / 5


func _open_buy(move: Dictionary, _farm: Dictionary) -> Array:
	var o: Dictionary = _offer(move["cow"], move["farm"])
	var trader: Dictionary = state["traders"][o["trader"]]
	var price: int = View.asking_price(data, state, move["farm"], o)
	var limit: int = mini(int(o["limit"]) * (100 - View.goodwill(data, state, move["farm"], o["trader"])) / 100, price)
	state["negotiation"] = Haggle.open("buy", move["farm"], o["trader"], o["id"], price, maxi(limit, 6), _open_patience(data["traders"][trader["type"]], move["farm"], o["trader"]))
	return [_event("HAGGLE_OPEN_BUY", {"trader": trader["name"], "cow": o["cow"]["name"], "money": price})]


func _open_sell(move: Dictionary, farm: Dictionary) -> Array:
	var r: Array = state["rng"]
	var rules: Dictionary = data["rules"]["haggle"]
	var trader: Dictionary = state["traders"][move["trader"]]
	var kind: Dictionary = data["traders"][trader["type"]]
	var cow: Dictionary = _own_cow(farm, move["cow"])
	var events: Array = []
	var hidden: Array = []
	var cut: int = 100
	for id: String in cow["quirks"]:
		if not data["quirks"][id]["defect"] or (move["disclose"] as Array).has(id):
			continue
		if Rng.chance(r, kind["eye_percent"]):
			cut -= int(rules["spotted_cut"])
			events.append(_event("HAGGLE_SPOTTED", {"trader": trader["name"], "quirk": "QUIRK_" + id.to_upper()}))
		else:
			hidden.append(id)
	# Der Händler zahlt für das, was er zu sehen glaubt.
	var believed: Dictionary = cow.duplicate(true)
	for id: String in hidden:
		believed["quirks"].erase(id)
	var goodwill: int = View.goodwill(data, state, move["farm"], move["trader"])
	var limit: int = Cows.value(data, believed, state["market"]["cattle"]["level"]) * Rng.between(r, kind["buy"][0], kind["buy"][1]) / 100
	limit = maxi(8, limit * maxi(cut, 40) / 100 * (100 + goodwill) / 100)
	var price: int = maxi(6, limit * int(rules["first_offer_percent"]) / 100)
	state["negotiation"] = Haggle.open("sell", move["farm"], move["trader"], cow["id"], price, limit, _open_patience(kind, move["farm"], move["trader"]))
	state["negotiation"]["concealed"] = hidden
	events.append(_event("HAGGLE_OPEN_SELL", {"trader": trader["name"], "cow": cow["name"], "money": price}))
	return events


## Meckern stimmt, wenn das Tier spürbar schlechter ist als behauptet; Loben, wenn es wirklich gut ist.
func _justified(n: Dictionary, what: String) -> bool:
	var h: Dictionary = data["rules"]["haggle"]
	if n["mode"] == "sell":
		var mine: Dictionary = _own_cow(state["farms"][n["farm"]], n["cow"])
		return int(mine["age"]) <= int(h["praise"]["age"]) if what == "age" else int(mine[what]) >= int(h["praise"][what])
	var o: Dictionary = _offer(n["cow"], n["farm"])
	if not Cows.ASPECTS.has(what):
		return (o["cow"]["quirks"] as Array).has(what) and data["quirks"][what]["defect"] and not (o["claims"]["quirks"] as Array).has(what)
	var worse: int = int(o["claims"][what]) - int(o["cow"][what])
	return -worse >= int(h["fault"]["age"]) if what == "age" else worse >= int(h["fault"][what])


func _haggle(move: Dictionary, farm: Dictionary) -> Array:
	var n: Dictionary = state["negotiation"]
	var r: Array = state["rng"]
	var trader: Dictionary = state["traders"][n["trader"]]
	var kind: Dictionary = data["traders"][trader["type"]]
	var rules: Dictionary = data["rules"]["haggle"]
	var key: String = ""
	match move["type"]:
		"shake":
			return _shake(n, farm, trader)
		"bid":
			key = Haggle.bid(rules, kind, r, n, move["amount"])
			if key == "HAGGLE_INSULT":
				_remember(trader, n["farm"], -int(rules["insult_memory"]))
		"complain":
			key = Haggle.complain(kind, n, move["what"], _justified(n, move["what"]))
		"silence":
			key = Haggle.silence(rules, kind, r, n)
		"walk":
			key = Haggle.walk(rules, kind, r, n)
	if n["mode"] == "sell" and (key == "HAGGLE_RIGHT" or key == "HAGGLE_WRONG"):
		key += "_PRAISE"
	var events: Array = [_event(key, {"trader": trader["name"], "money": n["price"]})]
	if n["status"] == Haggle.REFUSED or n["status"] == Haggle.LEFT:
		if n["status"] == Haggle.REFUSED:
			_remember(trader, n["farm"], -int(rules["quit_memory"]))
			events.append(_event("HAGGLE_REFUSED", {"trader": trader["name"]}))
		_block(n, farm)
	return events


func _block(n: Dictionary, farm: Dictionary) -> void:
	farm["blocked"].append("cow:%d" % int(n["cow"]) if n["mode"] == "buy" else _sale_key(n))
	state["negotiation"] = {}


static func _remember(trader: Dictionary, farm_id: int, change: int) -> void:
	trader["memory"][farm_id] = clampi(int(trader["memory"][farm_id]) + change, -100, 100)


func _shake(n: Dictionary, farm: Dictionary, trader: Dictionary) -> Array:
	var price: int = n["price"]
	_remember(trader, n["farm"], data["rules"]["haggle"]["deal_memory"])
	state["negotiation"] = {}
	if n["mode"] == "sell":
		var mine: Dictionary = _own_cow(farm, n["cow"])
		for id: String in n["concealed"]:
			farm["lies"].append({"trader": n["trader"], "farm": -1, "cow": mine["name"], "quirk": id})
		_sold(farm, mine, price)
		trader["wants"] -= 1
		return [_event("COW_SOLD", {"cow": mine["name"], "trader": trader["name"], "money": price})]
	var o: Dictionary = _offer(n["cow"], n["farm"])
	var cow: Dictionary = Cows.own(o["cow"], false)
	cow["seen"] = o["seen"][n["farm"]]
	cow["claims"] = o["claims"]
	farm["cows"].append(cow)
	farm["money"] -= price
	farm["stats"]["bought"] += 1
	farm["stats"]["spent"] += price
	state["offers"].erase(o)
	Market.push_cattle(data, state, 1)
	return [_event("COW_BOUGHT", {"cow": cow["name"], "trader": trader["name"], "money": price})]


func _sold(farm: Dictionary, cow: Dictionary, price: int) -> void:
	farm["cows"].erase(cow)
	farm["money"] += price
	farm["stats"]["sold"] += 1
	farm["stats"]["earned"] += price
	Market.push_cattle(data, state, -1)


func _end_turn() -> void:
	state["turn"] += 1
	if int(state["turn"]) < (state["order"] as Array).size():
		return
	Closing.close_round(data, state)
	if state["phase"] == "play":
		state["round"] += 1
		Closing.start_round(data, state)
