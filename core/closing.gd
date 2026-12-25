extends RefCounted
## Rundenbeginn und Rundenabschluss für alle Höfe (Regel 10, Punkte 1 und 3).

const Rng := preload("res://core/rng.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")

const SPRING: int = 0
const SUMMER: int = 1
const AUTUMN: int = 2
const WINTER: int = 3


static func season(state: Dictionary) -> int:
	return int(state["round"]) % 4


## to = -1: alle dürfen es wissen, sonst nur der genannte Hof.
static func tell(state: Dictionary, to: int, key: String, args: Dictionary = {}) -> void:
	state["report"].append({"to": to, "key": key, "args": args})


static func alive_count(state: Dictionary) -> int:
	var n: int = 0
	for farm: Dictionary in state["farms"]:
		n += 1 if farm["alive"] else 0
	return n


static func day_price(data: Dictionary, state: Dictionary) -> int:
	var labor: Dictionary = data["rules"]["labor"]
	var base: int = labor["day_price"][season(state)]
	var step: int = int(labor["day_step_percent"]) * 4 / (state["farms"] as Array).size()
	return base * (100 + step * int(state["laborers_hired"])) / 100


static func hand_wage(data: Dictionary, farm: Dictionary) -> int:
	var labor: Dictionary = data["rules"]["labor"]
	return int(labor["hand_wage"]) * (100 + (50 - int(farm["reputation"])) * int(labor["wage_reputation_percent"]) / 50) / 100


static func rent(data: Dictionary, farm: Dictionary) -> int:
	return ((farm["fields"] as Array).size() + (farm["meadows"] as Array).size()) * int(data["rules"]["lord"]["rent_per_plot"])


static func corvee_fee(data: Dictionary, state: Dictionary) -> int:
	var lord: Dictionary = data["rules"]["lord"]
	return int(lord["corvee_days"][season(state)]) * int(lord["corvee_day_price"])


static func wealth(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	if not farm["alive"]:
		return 0
	var sum: int = farm["money"]
	for good: String in farm["stock"]:
		sum += int(farm["stock"][good]) * int(data["goods"][good]["base"]) * int(data["rules"]["score"]["stock_percent"]) / 100
	for cow: Dictionary in farm["cows"]:
		sum += Cows.value(data, cow, Market.FULL)
	sum += ((farm["fields"] as Array).size() + (farm["meadows"] as Array).size()) * int(data["rules"]["score"]["plot_value"])
	return sum


static func breeder_points(data: Dictionary, farm: Dictionary) -> int:
	if not farm["alive"]:
		return 0
	var points: Array = []
	for cow: Dictionary in farm["cows"]:
		points.append(Cows.value(data, cow, Market.FULL) / 12)
	points.sort()
	points.reverse()
	var sum: int = 0
	for p: int in points.slice(0, int(data["rules"]["score"]["breeder_cows"])):
		sum += p
	return sum


static func score(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	match state["goal"]["type"]:
		"breeder":
			return breeder_points(data, farm)
		"estate":
			return 0 if not farm["alive"] else wealth(data, state, farm) + int(farm["reputation"]) * int(data["rules"]["score"]["reputation_value"])
	return wealth(data, state, farm)


## Je mehr Besitz, desto kleiner die Karos: 1 = Tischdecke, größte Stufe = Millimeterpapier.
static func shirt_check(data: Dictionary, farm: Dictionary) -> int:
	var w: Dictionary = data["rules"]["shirt"]
	var points: int = ((farm["fields"] as Array).size() + (farm["meadows"] as Array).size()) * int(w["per_plot"]) \
		+ (farm["cows"] as Array).size() * int(w["per_cow"])
	var level: int = 1
	for limit: int in w["steps"]:
		if points >= limit:
			level += 1
	return level


# --- Rundenbeginn ---------------------------------------------------------------------------------

static func start_round(data: Dictionary, state: Dictionary) -> void:
	var r: Array = state["rng"]
	var s: int = season(state)
	var labor: Dictionary = data["rules"]["work"]
	state["laborers_hired"] = 0
	var pool: Array = data["weather"].filter(func(w: Dictionary) -> bool: return int(w["season"]) == s)
	var weather: Dictionary = Rng.pick_weighted(r, pool)
	state["weather"] = weather["id"]
	if s == SPRING:
		state["growth"] = int(weather["growth"])
	elif s == SUMMER:
		state["growth"] += int(weather["growth"])
		state["harvest_grade"] = 0 if int(state["growth"]) < 0 else 1 if int(state["growth"]) == 0 else 2
	for i: int in (state["farms"] as Array).size():
		var farm: Dictionary = state["farms"][i]
		farm["days"] = int(farm["people"]) * int(labor["days_per_person"]) + int(farm["hands"]) * int(labor["hand_days"])
		farm["market_day"] = false
		farm["looks_free"] = 0
		farm["laborers"] = 0
		farm["land_bid"] = ""
		farm["blocked"] = []
		farm["deals"] = 0
		farm["visited"] = 0
		farm["corvee"] = "open" if int(data["rules"]["lord"]["corvee_days"][s]) > 0 else "none"
		for cow: Dictionary in farm["cows"]:
			cow["cared"] = false
	_set_order(state)
	_set_traders(data, state)


static func _set_order(state: Dictionary) -> void:
	var n: int = (state["farms"] as Array).size()
	# Bei gerader Hofzahl rückt der Anfang jedes Jahr zusätzlich eins weiter. Sonst träfe es bei vier Höfen
	# und vier Jahreszeiten jeden Herbst denselben, und der hätte auf dem Viehmarkt immer die erste Wahl.
	var first: int = int(state["round"]) + (int(state["round"]) / 4 if n % 2 == 0 else 0)
	state["order"] = []
	for k: int in n:
		var i: int = (first + k) % n
		if state["farms"][i]["alive"]:
			state["order"].append(i)
	state["turn"] = 0


static func _set_traders(data: Dictionary, state: Dictionary) -> void:
	var r: Array = state["rng"]
	var s: int = season(state)
	var m: Dictionary = data["rules"]["cattle_market"]
	state["offers"] = []
	var free: Array = []
	for t: int in (state["traders"] as Array).size():
		var trader: Dictionary = state["traders"][t]
		trader["place"] = "away"
		trader["wants"] = 0
		free.append(t)
	Rng.shuffle(r, free)
	var per_farm: int = m["offers_per_farm"][s]
	if per_farm > 0:
		var present: Array = free.slice(0, int(m["traders"][s]))
		for t: int in present:
			state["traders"][t]["place"] = "market"
			state["traders"][t]["wants"] = m["wants"]
		for i: int in per_farm * alive_count(state):
			_add_offer(data, state, present[i % present.size()], -1)
	for i: int in state["order"]:
		if free.is_empty() or not Rng.chance(r, m["yard_percent"][s]):
			continue
		var t: int = free.pop_back()
		state["traders"][t]["place"] = "yard:%d" % i
		state["traders"][t]["wants"] = m["wants"]
		_add_offer(data, state, t, i)
		state["farms"][i]["looks_free"] = data["rules"]["look"]["free_yard"]


static func _add_offer(data: Dictionary, state: Dictionary, trader: int, place: int) -> void:
	var r: Array = state["rng"]
	var kind: Dictionary = data["traders"][state["traders"][trader]["type"]]
	var m: Dictionary = data["rules"]["cattle_market"]
	var cow: Dictionary = Cows.generate(data, state, m["age"][0], m["age"][1], kind["quirk_load"])
	var said: Dictionary = Cows.claims(data, state, cow, kind["honesty"])
	var level: int = state["market"]["cattle"]["level"]
	# Die Forderung folgt nur den Angaben des Verkäufers, sonst verriete sie den wahren Wert.
	var ask: int = Cows.value(data, Cows.as_claimed(cow, said), level) * Rng.between(r, kind["ask"][0], kind["ask"][1]) / 100
	var limit: int = mini(Cows.value(data, cow, level) * Rng.between(r, kind["limit"][0], kind["limit"][1]) / 100, ask * 9 / 10)
	var seen: Array = []
	for i: int in (state["farms"] as Array).size():
		seen.append({})
	state["offers"].append({"id": cow["id"], "trader": trader, "place": place, "cow": cow, "claims": said, "ask": maxi(ask, 12), "limit": maxi(limit, 8), "seen": seen})


# --- Rundenabschluss ------------------------------------------------------------------------------

static func close_round(data: Dictionary, state: Dictionary) -> void:
	var s: int = season(state)
	state["report"] = []
	state["offers"] = []
	if s == SUMMER:
		tell(state, -1, "NEWS_HARVEST_%d" % int(state["harvest_grade"]))
	for i: int in state["order"]:
		var farm: Dictionary = state["farms"][i]
		_spoil(data, state, i, farm)
		_corvee(data, state, i, farm)
		if s == SUMMER:
			_harvest(data, state, i, farm)
		_herd(data, state, i, farm, s)
		_eat(data, state, i, farm)
		_pay(data, state, i, farm, s)
		_lies(data, state, i, farm)
		_drift(state, i, farm)
		_insolvency(data, state, i, farm)
	if s == WINTER:
		_give_land(data, state)
	_rumour(data, state)
	Market.recover(data, state, (s + 1) % 4)
	_check_end(data, state)


static func _spoil(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	# Nicht über farm["stock"] laufen: Nach dem Laden stehen dessen Schlüssel in anderer Reihenfolge.
	for good: String in data["goods_list"]:
		if not farm["stock"].has(good):
			continue
		var lost: int = int(farm["stock"][good]) * int(data["goods"][good]["spoil_percent"]) / 100
		if lost > 0:
			farm["stock"][good] -= lost
			tell(state, i, "CLOSE_SPOIL", {"good": "GOOD_" + good.to_upper(), "unit": "UNIT_" + good.to_upper(), "n": lost})


static func _corvee(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	if farm["corvee"] != "open":
		return
	var lord: Dictionary = data["rules"]["lord"]
	var fee: int = corvee_fee(data, state) * int(lord["corvee_skip_percent"]) / 100
	farm["money"] -= fee
	farm["favor"] = maxi(0, int(farm["favor"]) - int(lord["favor_skip"]))
	tell(state, i, "CLOSE_CORVEE_SKIPPED", {"money": fee})


static func _harvest(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	var f: Dictionary = data["rules"]["field"]
	var got: Dictionary = {}
	var rotten: int = 0
	for field: Dictionary in farm["fields"]:
		var crop: String = field["crop"]
		if crop == "":
			field["soil"] = mini(int(f["soil_max"]), int(field["soil"]) + int(f["rest_gain"]))
			field["streak"] = 0
		else:
			if field["harvested"]:
				var c: Dictionary = data["crops"][crop]
				var factor: int = c["yield_tenths"][int(state["harvest_grade"])]
				var amount: int = int(c["seed"]) * factor * (int(field["soil"]) + int(f["soil_offset"])) / 1000
				got[c["good"]] = int(got.get(c["good"], 0)) + amount
			else:
				rotten += 1
			field["soil"] = maxi(int(f["soil_min"]), int(field["soil"]) - int(f["crop_loss"]))
			field["streak"] += 1
		field["crop"] = ""
		field["harvested"] = false
		field["manured"] = false
	for good: String in got:
		var tithe: int = int(got[good]) / int(data["rules"]["lord"]["tithe_divisor"])
		farm["stock"][good] += int(got[good]) - tithe
		tell(state, i, "CLOSE_HARVEST", {"good": "GOOD_" + good.to_upper(), "n": got[good], "tithe": tithe})
	if rotten > 0:
		tell(state, i, "CLOSE_ROTTEN", {"n": rotten})
	var mowed: int = 0
	for meadow: Dictionary in farm["meadows"]:
		mowed += 1 if meadow["mowed"] else 0
		meadow["mowed"] = false
	if mowed > 0:
		var hay: int = mowed * int(f["hay_per_meadow"]) * int(data["weather_by_id"][state["weather"]]["hay_percent"]) / 100
		farm["stock"]["hay"] += hay
		tell(state, i, "CLOSE_HAY", {"n": hay})


static func _herd(data: Dictionary, state: Dictionary, i: int, farm: Dictionary, s: int) -> void:
	var r: Array = state["rng"]
	var c: Dictionary = data["rules"]["cow"]
	var hay_percent: int = int(data["weather_by_id"][state["weather"]]["feed_percent"])
	var milk_kg: int = 0
	var keep: Array = []
	var born: Array = []
	var fed: int = 0
	for cow: Dictionary in farm["cows"]:
		var adult: bool = Cows.is_adult(data, cow)
		var hungry: bool = false
		if s == WINTER:
			var need: int = Cows.hay_need(data, cow, hay_percent)
			hungry = int(farm["stock"]["hay"]) < need
			fed += mini(need, farm["stock"]["hay"])
			farm["stock"]["hay"] -= mini(need, farm["stock"]["hay"])
		var neglected: bool = adult and not cow["cared"]
		if adult:
			var kg: int = int(cow["milk"]) * Cows.age_milk_percent(data, cow["age"]) / 100 * int(c["milk_season"][s]) / 100
			kg = kg * (50 + int(cow["health"]) / 2) / 100 * Cows.quirk_percent(data, cow, "milk_percent") / 100
			milk_kg += kg / 3 if neglected or hungry else kg
			if not cow["calved"] and int(cow["age"]) / 4 <= int(c["calving_max_years"]) and int(cow["health"]) >= int(c["calving_min_health"]) and Rng.chance(r, c["calving_percent"][s]):
				cow["calved"] = true
				if Rng.chance(r, 50):
					var calf: Dictionary = Cows.newborn(data, state, cow)
					born.append(calf)
					tell(state, i, "CLOSE_CALF", {"cow": cow["name"], "calf": calf["name"]})
				else:
					farm["money"] += int(c["bull_calf_price"])
					tell(state, i, "CLOSE_BULL_CALF", {"cow": cow["name"], "money": c["bull_calf_price"]})
		else:
			cow["weight"] += (int(c["adult_weight"]) - int(c["calf_weight"])) / int(c["adult_age"])
		_health(data, state, cow, hungry, neglected)
		if hungry:
			tell(state, i, "CLOSE_HUNGRY", {"cow": cow["name"]})
		if not cow["revealed"]:
			cow["revealed"] = true
			tell(state, i, "CLOSE_REVEAL", {"cow": cow["name"], "quirks": (cow["quirks"] as Array).size()})
		for id: String in cow["quirks"]:
			var q: Dictionary = data["quirks"][id]
			if Rng.chance(r, q["trouble_percent"][s]):
				farm["reputation"] = clampi(int(farm["reputation"]) + int(q["reputation"]), 0, 100)
				farm["favor"] = clampi(int(farm["favor"]) + int(q["favor"]), 0, 100)
				tell(state, i, "QUIRK_%s_EVENT" % id.to_upper(), {"cow": cow["name"]})
		if _dies(data, state, cow):
			tell(state, i, "CLOSE_DEAD", {"cow": cow["name"]})
			continue
		if adult:
			farm["manure"] += 1
		cow["age"] += 1
		if s == WINTER:
			cow["calved"] = false
		keep.append(cow)
	if fed > 0:
		tell(state, i, "CLOSE_FED", {"n": fed})
	farm["cows"] = keep + born
	farm["stock"]["milk"] += milk_kg / 10
	if milk_kg >= 10:
		tell(state, i, "CLOSE_MILK", {"n": milk_kg / 10})


static func _health(data: Dictionary, state: Dictionary, cow: Dictionary, hungry: bool, neglected: bool) -> void:
	var h: Dictionary = data["rules"]["cow"]["health"]
	var change: int = int(h["cared"])
	if neglected:
		change = -int(h["neglected"])
	if hungry:
		change -= int(h["hungry"])
	if Rng.chance(state["rng"], h["ill_percent"]):
		change -= int(h["ill"])
	cow["health"] = clampi(int(cow["health"]) + change, 0, Cows.health_cap(data, cow["age"]))


static func _dies(data: Dictionary, state: Dictionary, cow: Dictionary) -> bool:
	var h: Dictionary = data["rules"]["cow"]["health"]
	if int(cow["health"]) <= 0:
		return true
	var risk: int = 0
	if int(cow["health"]) < int(h["weak_below"]):
		risk += int(h["weak_death_percent"])
	if int(cow["age"]) / 4 >= int(h["ancient_years"]):
		risk += int(h["ancient_death_percent"])
	return risk > 0 and Rng.chance(state["rng"], risk)


static func _eat(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	var need: int = (int(farm["people"]) + int(farm["hands"])) * int(data["rules"]["food"]["per_person"])
	for good: String in data["rules"]["food"]["goods"]:
		var n: int = mini(need, farm["stock"][good])
		farm["stock"][good] -= n
		need -= n
		if n > 0:
			tell(state, i, "CLOSE_EATEN", {"good": "GOOD_" + good.to_upper(), "unit": "UNIT_" + good.to_upper(), "n": n})
	if need <= 0:
		return
	var q: Dictionary = Market.quote(data, state, "rye", need, true, data["rules"]["food"]["emergency_percent"])
	state["market"]["rye"]["level"] = q["level"]
	farm["money"] -= int(q["total"])
	tell(state, i, "CLOSE_FOOD_BOUGHT", {"n": need, "money": q["total"]})


static func _pay(data: Dictionary, state: Dictionary, i: int, farm: Dictionary, s: int) -> void:
	if int(farm["hands"]) > 0:
		var wages: int = int(farm["hands"]) * hand_wage(data, farm)
		farm["money"] -= wages
		tell(state, i, "CLOSE_WAGES", {"money": wages})
	if s != AUTUMN:
		return
	var due: int = rent(data, farm)
	farm["money"] -= due
	var lord: Dictionary = data["rules"]["lord"]
	if int(farm["money"]) >= 0:
		farm["favor"] = mini(100, int(farm["favor"]) + int(lord["favor_paid"]))
		tell(state, i, "CLOSE_RENT", {"money": due})
	else:
		farm["favor"] = maxi(0, int(farm["favor"]) - int(lord["favor_unpaid"]))
		tell(state, i, "CLOSE_RENT_UNPAID", {"money": due})
	farm["hands"] = farm["hands_next"]
	farm["hands_next"] = 0


static func _lies(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	var rules: Dictionary = data["rules"]["haggle"]
	for lie: Dictionary in farm["lies"]:
		if int(lie["farm"]) >= 0:
			_lie_to_neighbour(data, state, i, farm, lie)
			continue
		if Rng.chance(state["rng"], rules["lie_found_percent"]):
			var trader: Dictionary = state["traders"][lie["trader"]]
			trader["memory"][i] = maxi(-100, int(trader["memory"][i]) - int(rules["lie_memory"]))
			farm["reputation"] = maxi(0, int(farm["reputation"]) - int(rules["lie_reputation"]))
			tell(state, -1, "CLOSE_LIE_FOUND", {"farm": farm["name"], "trader": trader["name"], "cow": lie["cow"], "quirk": "QUIRK_" + str(lie["quirk"]).to_upper()})
	farm["lies"] = []


## Der Nachbar hat das Tier jetzt im Stall und merkt es immer. Ob er es herumerzählt oder sich schämt, ist Glückssache.
static func _lie_to_neighbour(data: Dictionary, state: Dictionary, i: int, farm: Dictionary, lie: Dictionary) -> void:
	var rules: Dictionary = data["rules"]["haggle"]
	var victim: Dictionary = state["farms"][lie["farm"]]
	var args: Dictionary = {"farm": farm["name"], "other": victim["name"], "cow": lie["cow"], "quirk": "QUIRK_" + str(lie["quirk"]).to_upper()}
	victim["memory"][i] = maxi(-100, int(victim["memory"][i]) - int(rules["lie_memory"]))
	if Rng.chance(state["rng"], rules["lie_found_percent"]):
		farm["reputation"] = maxi(0, int(farm["reputation"]) - int(rules["lie_reputation"]))
		tell(state, -1, "CLOSE_NEAR_LIE_TOLD", args)
	else:
		tell(state, lie["farm"], "CLOSE_NEAR_LIE_KEPT", args)


static func _drift(state: Dictionary, i: int, farm: Dictionary) -> void:
	for trader: Dictionary in state["traders"]:
		trader["memory"][i] = int(trader["memory"][i]) - signi(trader["memory"][i])
	for j: int in (farm["memory"] as Array).size():
		farm["memory"][j] = int(farm["memory"][j]) - signi(farm["memory"][j])
	if season(state) == WINTER:
		farm["reputation"] += signi(50 - int(farm["reputation"]))


## Regel 9: Verwandtschaft, dann Pfändung, dann fällt der Hof. Vorher geht die Vorratskammer weg.
static func _insolvency(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	if int(farm["money"]) >= 0:
		return
	var b: Dictionary = data["rules"]["bankruptcy"]
	for good: String in ["milk", "hay", "oats", "rye"]:
		var n: int = farm["stock"][good]
		if int(farm["money"]) >= 0 or n == 0:
			continue
		var q: Dictionary = Market.quote(data, state, good, n, false, b["emergency_sale_percent"])
		state["market"][good]["level"] = q["level"]
		farm["stock"][good] = 0
		farm["money"] += int(q["total"])
		tell(state, i, "CLOSE_EMERGENCY_SALE", {"good": "GOOD_" + good.to_upper(), "unit": "UNIT_" + good.to_upper(), "n": n, "money": q["total"]})
	if int(farm["money"]) >= 0:
		return
	farm["bust"] += 1
	farm["bust_rounds"].append(state["round"])
	farm["reputation"] = maxi(0, int(farm["reputation"]) - int(b["reputation"]))
	if int(farm["bust"]) == 1:
		farm["money"] = b["family_money"]
		tell(state, -1, "CLOSE_FAMILY_HELP", {"farm": farm["name"]})
	elif int(farm["bust"]) == 2:
		var taken: int = 0
		while int(farm["money"]) < 0 and not (farm["cows"] as Array).is_empty():
			var cow: Dictionary = farm["cows"].pop_back()
			farm["money"] += Cows.value(data, cow, state["market"]["cattle"]["level"]) * int(b["seizure_percent"]) / 100
			taken += 1
		# Was das Vieh nicht deckt, schreibt der Lehnsherr zähneknirschend ab. Beim nächsten Mal nicht mehr.
		farm["money"] = maxi(0, farm["money"])
		tell(state, -1, "CLOSE_SEIZED", {"farm": farm["name"], "n": taken})
	else:
		farm["alive"] = false
		farm["money"] = 0
		farm["cows"] = []
		tell(state, -1, "CLOSE_FARM_LOST", {"farm": farm["name"]})


## Neues Land geht nach Gunst. Der Zufallsanteil verhindert, dass ein Punkt Gunst alles entscheidet.
static func _give_land(data: Dictionary, state: Dictionary) -> void:
	var r: Array = state["rng"]
	var lord: Dictionary = data["rules"]["lord"]
	var plots: int = maxi(1, (state["farms"] as Array).size() / int(lord["farms_per_plot"]))
	var bids: Array = []
	for i: int in (state["farms"] as Array).size():
		var farm: Dictionary = state["farms"][i]
		if farm["alive"] and farm["land_bid"] != "":
			bids.append([int(farm["favor"]) * 100 + Rng.between(r, 0, int(lord["land_luck"]) * 100), i])
	bids.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	for bid: Array in bids:
		var farm: Dictionary = state["farms"][bid[1]]
		if plots == 0 or int(farm["money"]) < int(lord["land_price"]):
			continue
		plots -= 1
		farm["money"] -= int(lord["land_price"])
		farm["favor"] = maxi(0, int(farm["favor"]) - int(lord["favor_land"]))
		if farm["land_bid"] == "field":
			farm["fields"].append(new_field(data["rules"]["start"]["soil"]))
		else:
			farm["meadows"].append({"mowed": false})
		tell(state, -1, "CLOSE_LAND", {"farm": farm["name"], "kind": "LAND_" + str(farm["land_bid"]).to_upper(), "money": lord["land_price"]})


static func new_field(soil: int) -> Dictionary:
	return {"crop": "", "soil": soil, "streak": 0, "manured": false, "harvested": false}


## Ein Gut bekommt für die nächste Jahreszeit einen Ruck. Das Gerücht dazu stimmt meistens.
static func _rumour(data: Dictionary, state: Dictionary) -> void:
	var r: Array = state["rng"]
	var rules: Dictionary = data["rules"]["rumour"]
	for good: String in state["market"]:
		state["market"][good]["shock"] = 100
	var list: Array = data["goods_list"]
	var target: String = Rng.pick(r, list)
	var up: bool = Rng.chance(r, 50)
	state["market"][target]["shock"] = 100 + (int(rules["shock_percent"]) if up else -int(rules["shock_percent"]))
	var told_up: bool = up if Rng.chance(r, rules["true_percent"]) else not up
	state["rumour"] = {"good": target, "up": told_up}


static func _check_end(data: Dictionary, state: Dictionary) -> void:
	var over: bool = int(state["round"]) + 1 >= int(state["rounds"]) or alive_count(state) <= 1
	if state["goal"]["type"] == "race":
		for farm: Dictionary in state["farms"]:
			over = over or wealth(data, state, farm) >= int(state["goal"]["target"])
	if not over:
		return
	state["phase"] = "over"
	var ranking: Array = []
	for i: int in (state["farms"] as Array).size():
		ranking.append([score(data, state, state["farms"][i]), i])
	ranking.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	state["ranking"] = ranking
	tell(state, -1, "GAME_OVER", {"farm": state["farms"][ranking[0][1]]["name"]})
