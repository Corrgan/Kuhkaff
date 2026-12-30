extends RefCounted
## Rundenbeginn und Rundenabschluss für alle Höfe (Regel 10, Punkte 1 und 3).

const Rng := preload("res://core/rng.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Trade := preload("res://core/trade.gd")
const Bailiff := preload("res://core/bailiff.gd")
const Smith := preload("res://core/smith.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Office := preload("res://core/office.gd")
const Talents := preload("res://core/talents.gd")
const Family := preload("res://core/family.gd")
const Sidelines := preload("res://core/sidelines.gd")
const Land := preload("res://core/land.gd")
const Fodder := preload("res://core/fodder.gd")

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
	return int(labor["hand_wage"]) * (100 + (50 - int(farm["reputation"])) * int(labor["wage_reputation_percent"]) / 50) / 100 * maxi(0, 100 + Talents.effect(data, farm, "hand_wage")) / 100


static func corvee_fee(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	var lord: Dictionary = data["rules"]["lord"]
	return int(lord["corvee_days"][season(state)]) * int(lord["corvee_day_price"]) * maxi(0, 100 + Talents.effect(data, farm, "corvee_price")) / 100


static func wealth(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	if not farm["alive"]:
		return 0
	var sum: int = farm["money"]
	for i: int in (state["farms"] as Array).size():
		if is_same(state["farms"][i], farm):
			sum += Office.deposit(state, i)
	for good: String in farm["stock"]:
		sum += Market.worth(data, good, farm["stock"][good], Market.FULL, data["rules"]["score"]["stock_percent"])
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


## Was ein Hof zu Rundenbeginn an Arbeitstagen hat.
static func days_of(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	var labor: Dictionary = data["rules"]["work"]
	return maxi(0, int(farm["people"]) * int(labor["days_per_person"]) + int(farm["hands"]) * int(labor["hand_days"]) \
		+ Talents.effect(data, farm, "days") + Family.extra_days(data, state, farm) - Sidelines.sum(data, farm, "days_off"))


# --- Rundenbeginn ---------------------------------------------------------------------------------

static func start_round(data: Dictionary, state: Dictionary) -> void:
	var r: Array = state["rng"]
	var s: int = season(state)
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
		if farm["alive"]:
			Family.new_round(data, state, i, s == SPRING)
			if s == SPRING:
				farm["favor"] = mini(100, int(farm["favor"]) + Talents.effect(data, farm, "spring_favor"))
		Talents.new_round(farm, s)
		farm["days"] = days_of(data, state, farm)
		farm["laborers"] = 0
		farm["work_left"] = Smith.no_work_left()
		farm["bids"] = []
		farm["blocked"] = []
		farm["land_bids"] = []
		farm["land_blocked"] = []
		if s == AUTUMN:
			Bailiff.new_year(data, farm)
		farm["corvee"] = "open" if int(data["rules"]["lord"]["corvee_days"][s]) > 0 else "none"
		for cow: Dictionary in farm["cows"]:
			cow["cared"] = false
			# Spannen von voriger Runde stimmen nicht mehr, das Tier ist eine Jahreszeit älter. Eine entdeckte Macke bleibt.
			if not (cow["sale"] as Dictionary).is_empty():
				cow["sale"]["seen"] = (cow["sale"]["seen"] as Array).map(func(seen: Dictionary) -> Dictionary:
					return {"quirks": seen["quirks"]} if seen.has("quirks") else {})
	Land.new_round(state, s)
	_set_order(state)
	_set_traders(data, state)
	Office.hang_out(data, state, s)


## Der Anfang geht reihum unter den lebenden Höfen. Bei gerader Zahl (ab vier) rückt er zum Jahreswechsel einen weiter,
## sonst träfe es jeden Herbst denselben, und der hätte auf dem Viehmarkt immer die erste Wahl.
## Zu zweit wechseln sie sich streng ab: öfter als jede zweite Runde soll keiner anfangen.
static func _set_order(state: Dictionary) -> void:
	var alive: Array = range((state["farms"] as Array).size()).filter(func(i: int) -> bool: return state["farms"][i]["alive"])
	var m: int = alive.size()
	var at: int = 0
	if not (state["order"] as Array).is_empty():
		var before: int = state["order"][0]
		var step: int = 2 if season(state) == SPRING and m % 2 == 0 and m > 2 else 1
		at = (alive.filter(func(i: int) -> bool: return i <= before).size() + step - 1) % m
	state["order"] = alive.slice(at) + alive.slice(0, at)
	state["turn"] = 0


static func _set_traders(data: Dictionary, state: Dictionary) -> void:
	var r: Array = state["rng"]
	var m: Dictionary = data["rules"]["cattle_market"]
	state["offers"] = []
	var present: Array = range((state["traders"] as Array).size())
	Rng.shuffle(r, present)
	present = present.slice(0, int(m["traders"][season(state)]))
	for i: int in (int(m["offers_percent"][season(state)]) * alive_count(state) + 99) / 100:
		_add_offer(data, state, present[i % present.size()])


static func _add_offer(data: Dictionary, state: Dictionary, trader: int) -> void:
	var r: Array = state["rng"]
	var kind: Dictionary = data["traders"][state["traders"][trader]["type"]]
	var m: Dictionary = data["rules"]["cattle_market"]
	var cow: Dictionary = Cows.generate(data, state, m["age"][0], m["age"][1], kind["quirk_load"])
	var said: Array = Cows.SHOWN.filter(func(_a: String) -> bool: return Rng.chance(r, m["said_percent"]))
	var claimed: Dictionary = Cows.claimed(data, state, cow, kind["honesty"], said)
	var level: int = state["market"]["cattle"]["level"]
	# Die Forderung folgt den Angaben des Verkäufers, sonst verriete sie, wo er flunkert.
	var ask: int = maxi(12, Cows.value(data, claimed, level) * Rng.between(r, kind["ask"][0], kind["ask"][1]) / 100)
	var floor_: int = mini(Cows.value(data, cow, level) * Rng.between(r, kind["floor"][0], kind["floor"][1]) / 100, ask * int(m["floor_max_percent"]) / 100)
	state["offers"].append({"trader": trader, "cow": cow, "spans": Trade.spans(data, claimed, said), "told": claimed["quirks"], "ask": ask, "floor": maxi(floor_, 6), "seen": Trade.empty_seen(state)})


# --- Rundenabschluss ------------------------------------------------------------------------------

static func close_round(data: Dictionary, state: Dictionary) -> void:
	var s: int = season(state)
	state["report"] = state["sales"]
	state["sales"] = []
	state["offers"] = []
	if s == SUMMER:
		tell(state, -1, "NEWS_HARVEST_%d" % int(state["harvest_grade"]))
	state["report"].append_array(Office.close(data, state))
	for i: int in state["order"]:
		var farm: Dictionary = state["farms"][i]
		_spoil(data, state, i, farm)
		_corvee(data, state, i, farm)
		if s == SUMMER:
			_harvest(data, state, i, farm)
		_herd(data, state, i, farm, s)
		_eat(data, state, i, farm)
		# Vor dem Zins: Die Gänse sollen da sein, wenn er fällig ist.
		for e: Dictionary in Sidelines.close(data, state, farm, s):
			tell(state, i, e["key"], e["args"])
		_pay(data, state, i, farm, s)
		_lies(data, state, i, farm)
		_drift(state, i, farm)
		_insolvency(data, state, i, farm)
		if farm["alive"]:
			_upkeep(data, state, i, farm)
			for e: Dictionary in Carpenter.close(data, state, farm, s):
				tell(state, i, e["key"], e["args"])
			if Family.health(data, state, i):
				_death(data, state, i, farm)
	# Erst die Preise mit dem alten Gerücht, dann das neue: Wer es liest, hat noch eine Runde zum Handeln.
	for farm: Dictionary in state["farms"]:
		Talents.keep_reputation(data, farm)
	Market.recover(data, state, (s + 1) % 4)
	_rumour(data, state)
	_check_end(data, state)


static func _spoil(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	# Nicht über farm["stock"] laufen: Nach dem Laden stehen dessen Schlüssel in anderer Reihenfolge.
	for good: String in data["goods_list"]:
		if not farm["stock"].has(good):
			continue
		var lost: int = int(farm["stock"][good]) * Carpenter.spoil_permille(data, farm, good) / 1000
		if lost > 0:
			farm["stock"][good] -= lost
			tell(state, i, "CLOSE_SPOIL", {"good": "GOOD_" + good.to_upper(), "unit": "UNIT_" + good.to_upper(), "n": lost})


static func _corvee(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	if farm["corvee"] != "open":
		return
	var lord: Dictionary = data["rules"]["lord"]
	var fee: int = corvee_fee(data, state, farm) * int(lord["corvee_skip_percent"]) / 100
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
			field["soil"] = mini(int(f["soil_max"]), int(field["soil"]) + int(f["rest_gain"]) + Talents.effect(data, farm, "rest_gain"))
			field["streak"] = 0
		else:
			if field["harvested"]:
				var c: Dictionary = data["crops"][crop]
				var grade: int = state["harvest_grade"]
				if Talents.effect(data, farm, "weatherproof") > 0:
					grade = maxi(1, grade)
				var factor: int = c["yield_tenths"][grade]
				var amount: int = int(c["seed"]) * factor * (int(field["soil"]) + int(f["soil_offset"])) / 1000
				got[c["good"]] = int(got.get(c["good"], 0)) + amount
			else:
				rotten += 1
			field["soil"] = maxi(int(f["soil_min"]), int(field["soil"]) - maxi(0, int(f["crop_loss"]) + Talents.effect(data, farm, "crop_loss")))
			field["streak"] += 1
		field["crop"] = ""
		field["harvested"] = false
		field["manured"] = false
	for good: String in got:
		got[good] = int(got[good]) * Carpenter.percent(data, farm, "harvest") / 100 * (100 + Talents.effect(data, farm, "harvest_percent")) / 100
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
	# Bund Heu und Getreide in Bund gerechnet, die beim Verteilen noch da sind.
	var supply: int = 0
	var feed: Dictionary = {}
	if s == WINTER:
		var total: int = 0
		for cow: Dictionary in farm["cows"]:
			total += Cows.hay_need(data, cow, hay_percent)
		# „Heusparer“ rechnet auf den ganzen Stall (je Kuh gerundet ginge er verloren) und wirkt vor dem Füttern:
		# Was er spart, steht beim Verteilen zusätzlich da. So reicht genau der Bedarf, den die Sicht nennt.
		var saved: int = (total * -Talents.effect(data, farm, "hay_percent") + 50) / 100
		var grain: Dictionary = Fodder.after_meal(data, farm["stock"], _food(data, state, farm))
		feed = Fodder.plan(data, farm["fodder"], total - saved, farm["stock"]["hay"], grain)
		supply = int(feed["hay"]) + (int(feed["grain"]["rye"]) + int(feed["grain"]["oats"])) * int(data["rules"]["fodder"]["hay_per_grain"])
		supply = total if feed["full"] else supply * total / maxi(1, total - saved)
	var heal: int = Talents.effect(data, farm, "care_heal") + Fodder.health(data, feed.get("mix", 0))
	var ill: int = Carpenter.percent(data, farm, "ill")
	var units: int = 0
	for cow: Dictionary in farm["cows"]:
		var own: Dictionary = Cows.species(data, cow)
		var adult: bool = Cows.is_adult(data, cow)
		var hungry: bool = false
		if s == WINTER:
			var need: int = Cows.hay_need(data, cow, hay_percent)
			hungry = supply < need
			supply -= mini(need, supply)
			cow["well_fed"] = Fodder.milk(data, feed["mix"])
		var neglected: bool = adult and not cow["cared"]
		if adult:
			var kg: int = int(cow["milk"]) * Cows.age_milk_percent(data, cow["age"], cow["kind"]) / 100 * int(c["milk_season"][s]) / 100
			kg = kg * (50 + int(cow["health"]) / 2) / 100 * Cows.quirk_percent(data, cow, "milk_percent") / 100
			kg = kg * (100 + int(cow["well_fed"])) / 100
			milk_kg += kg / 3 if neglected or hungry else kg
			if not cow["calved"] and int(cow["age"]) / 4 <= int(c["calving_max_years"]) and int(cow["health"]) >= int(c["calving_min_health"]) and Rng.chance(r, int(own["birth_percent"][s]) + (Talents.effect(data, farm, "calf_percent") if s == SPRING else 0)):
				cow["calved"] = true
				if Rng.chance(r, 50):
					var calf: Dictionary = Cows.newborn(data, state, cow, farm["cows"] + born, Talents.effect(data, farm, "bull") > 0)
					born.append(calf)
					tell(state, i, "CLOSE_CALF", {"cow": cow["name"], "calf": calf["name"]})
				else:
					farm["money"] += int(own["young_price"])
					tell(state, i, "CLOSE_BULL_CALF", {"cow": cow["name"], "money": own["young_price"]})
		else:
			cow["weight"] += (int(own["adult_weight"]) - int(own["young_weight"])) / int(own["adult_age"])
		_health(data, state, cow, hungry, neglected, int(own["ill_percent"]) * ill / 100, heal)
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
			units += int(own["unit"])
		cow["age"] += 1
		if s == WINTER:
			cow["calved"] = false
		keep.append(cow)
	if s == WINTER:
		_fed(data, state, i, farm, feed)
	farm["cows"] = keep + born
	# Vier Einheiten, also eine Kuh, geben eine Fuhre Mist.
	farm["manure"] += units / 4
	milk_kg = milk_kg * Carpenter.milk_percent(data, farm) / 100 * (100 + Talents.effect(data, farm, "milk_percent")) / 100
	farm["stock"]["milk"] += milk_kg / 10
	if milk_kg >= 10:
		tell(state, i, "CLOSE_MILK", {"n": milk_kg / 10})


## Was im Trog war, geht aus dem Lager. Getreide gibt es nur für diesen einen Winter, danach steht die Wahl wieder auf Heu.
static func _fed(data: Dictionary, state: Dictionary, i: int, farm: Dictionary, feed: Dictionary) -> void:
	if int(feed["hay"]) > 0:
		farm["stock"]["hay"] -= int(feed["hay"])
		tell(state, i, "CLOSE_FED", {"n": feed["hay"]})
	for good: String in Fodder.GRAINS:
		if int(feed["grain"][good]) > 0:
			farm["stock"][good] -= int(feed["grain"][good])
			tell(state, i, "CLOSE_FED_GRAIN", {"good": "GOOD_" + good.to_upper(), "unit": "UNIT_" + good.to_upper(), "n": feed["grain"][good]})
	if int(feed["mix"]) > 0:
		tell(state, i, "CLOSE_WELL_FED", {"milk": Fodder.milk(data, feed["mix"]), "health": Fodder.health(data, feed["mix"])})
	var hay: int = Fodder.hay_share(farm["fodder"])
	if not (farm["cows"] as Array).is_empty() and int(feed["mix"]) < mini(hay, 100 - hay):
		tell(state, i, "CLOSE_FED_SHORT")
	farm["fodder"] = Fodder.only_hay()


static func _health(data: Dictionary, state: Dictionary, cow: Dictionary, hungry: bool, neglected: bool, ill_percent: int, heal: int) -> void:
	var h: Dictionary = data["rules"]["cow"]["health"]
	var change: int = int(h["cared"]) + heal
	if neglected:
		change = -int(h["neglected"])
	if hungry:
		change -= int(h["hungry"])
	if Rng.chance(state["rng"], ill_percent):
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


## Korn, das der Haushalt bei diesem Abschluss isst.
static func _food(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	return maxi(0, Family.food_need(data, state, farm) - Sidelines.grain(data, farm, season(state)))


static func _eat(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	var need: int = _food(data, state, farm)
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
	var answer: String = farm["bailiff"] if farm["bailiff"] != "" else Bailiff.HONEST
	var bill: Dictionary = Bailiff.bill(data, farm, answer, farm["caught"])
	# „due“ ist die ganze Rechnung, sie steht in den Meldungen. Vom Geld geht nur noch, was bei der Antwort offen blieb.
	var due: int = bill["total"]
	farm["money"] -= due - int(farm["bill_paid"])
	var said: Dictionary = {"money": due}
	if int(farm["bill_paid"]) > 0:
		said["early"] = farm["bill_paid"]
	# Hat der Vogt schon alles, ist der Zins bezahlt, auch wenn danach das Geld für Essen oder Lohn fehlt.
	var paid: bool = int(farm["bill_paid"]) >= due or int(farm["money"]) >= 0
	var lord: Dictionary = data["rules"]["lord"]
	if farm["caught"]:
		farm["favor"] = maxi(0, int(farm["favor"]) - int(data["rules"]["bailiff"]["favor_caught"]))
		tell(state, i, "CLOSE_RENT_CAUGHT", said.duplicate())
		tell(state, -1, "NEWS_BAILIFF_CAUGHT", {"farm": farm["name"]})
	if paid and int(bill["cut"]) > 0:
		tell(state, i, "CLOSE_RENT_LESS", said.duplicate())
	elif paid and not farm["caught"]:
		farm["favor"] = mini(100, int(farm["favor"]) + int(lord["favor_paid"]))
		tell(state, i, "CLOSE_RENT", said.duplicate())
	elif not paid:
		farm["favor"] = maxi(0, int(farm["favor"]) - int(lord["favor_unpaid"]))
		if not farm["caught"]:
			tell(state, i, "CLOSE_RENT_UNPAID", said.duplicate())
	farm["hands"] = farm["hands_next"]
	farm["hands_next"] = 0


## Nach der Pleite, siehe Sidelines.pay_upkeep. Über das Pferd freut sich reihum, wer zur Familie gehört; ganz Kleine sagen noch nichts.
const HORSE_JOY: Array[String] = ["CLOSE_HORSE_1", "CLOSE_HORSE_2", "CLOSE_HORSE_3", "CLOSE_HORSE_4", "CLOSE_HORSE_5"]
const HORSE_JOY_YEARS: int = 3


static func _upkeep(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	for e: Dictionary in Sidelines.pay_upkeep(data, farm):
		tell(state, i, e["key"], e["args"])
	if not farm["sidelines"].has(Sidelines.HORSE):
		return
	var names: Array = [] if farm["partner"].is_empty() else [farm["partner"]["name"]]
	for kid: Dictionary in farm["kids"]:
		if kid["trade"] == "" and Family.years(state, kid["born"]) >= HORSE_JOY_YEARS:
			names.append(kid["name"])
	if not names.is_empty():
		tell(state, i, HORSE_JOY[int(state["round"]) % HORSE_JOY.size()], {"name": names[int(state["round"]) % names.size()]})


## Verschwiegene Mängel. Der Käufer hat das Tier jetzt im Stall und merkt es immer.
## Ob er es herumerzählt oder sich schämt, ist Glückssache.
static func _lies(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	var rules: Dictionary = data["rules"]["cow_trade"]
	for lie: Dictionary in farm["lies"]:
		var victim: Dictionary = state["farms"][lie["farm"]]
		var args: Dictionary = {"farm": farm["name"], "other": victim["name"], "cow": lie["cow"], "quirk": "QUIRK_" + str(lie["quirk"]).to_upper()}
		Trade.remember(victim, i, -int(rules["lie_memory"]))
		if Rng.chance(state["rng"], maxi(0, int(rules["lie_found_percent"]) + Talents.effect(data, farm, "lie_found"))):
			farm["reputation"] = maxi(0, int(farm["reputation"]) - int(rules["lie_reputation"]))
			tell(state, -1, "CLOSE_LIE_TOLD", args)
		else:
			tell(state, lie["farm"], "CLOSE_LIE_KEPT", args)
	farm["lies"] = []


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
	state["report"].append_array(Office.pull_when_broke(state, i))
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
	_force_sale(data, state, i, farm)
	if int(farm["money"]) >= 0:
		return
	farm["bust"] += 1
	farm["bust_rounds"].append(state["round"])
	farm["reputation"] = maxi(0, int(farm["reputation"]) - int(b["reputation"]))
	if int(farm["bust"]) == 1:
		farm["money"] = int(b["family_money"]) + Talents.effect(data, farm, "family_money")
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
		tell(state, -1, "CLOSE_FARM_LOST", {"farm": farm["name"]})
		_lose(data, state, i, farm)


static func _lose(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	farm["alive"] = false
	farm["money"] = 0
	farm["cows"] = []
	var land: Dictionary = Land.give_back(state, farm)
	tell(state, -1, "NEWS_LAND_BACK", {"farm": farm["name"], "fields": land["fields"], "meadows": land["meadows"]})
	# Für die Rangfolge zählt, wann ein Hof gefallen ist.
	if (farm["bust_rounds"] as Array).is_empty() or int(farm["bust_rounds"][-1]) != int(state["round"]):
		farm["bust_rounds"].append(state["round"])
	state["report"].append_array(Office.leave(data, state, i))


## Der Lehnsherr nimmt die beste Kuh. Ohne Kinder rückt entfernte Verwandtschaft nach, der Hof bleibt bestehen.
static func _death(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	tell(state, -1, "HEAD_DIED", {"name": farm["head"]["name"], "farm": farm["name"]})
	var best: Dictionary = {}
	for cow: Dictionary in farm["cows"]:
		if best.is_empty() or Cows.value(data, cow, Market.FULL) > Cows.value(data, best, Market.FULL):
			best = cow
	if not best.is_empty():
		farm["cows"].erase(best)
		tell(state, i, "HEAD_DUE_COW", {"cow": best["name"]})
	if (farm["kids"] as Array).is_empty():
		Family.relative(data, state, i, Talents.effect(data, farm, "heir_points"))
	else:
		farm["heir_due"] = true


## Wer vor dem Zins alles in Vieh oder Land gesteckt hat, soll damit nicht besser fahren: Was über den Bestand vom
## Spielstart hinausgeht, wird notverkauft, bevor jemand hilft. Erst die Kühe, die billigsten zuerst, dann das Land.
static func _force_sale(data: Dictionary, state: Dictionary, i: int, farm: Dictionary) -> void:
	var level: int = state["market"]["cattle"]["level"]
	var sold: int = 0
	var got: int = 0
	while int(farm["money"]) < 0 and (farm["cows"] as Array).size() > int(data["species"][Cows.COW]["start"]):
		var least: int = 0
		for k: int in (farm["cows"] as Array).size():
			if Cows.value(data, farm["cows"][k], level) < Cows.value(data, farm["cows"][least], level):
				least = k
		var price: int = Cows.value(data, farm["cows"][least], level) * int(data["rules"]["bankruptcy"]["seizure_percent"]) / 100
		farm["cows"].remove_at(least)
		farm["money"] += price
		got += price
		sold += 1
	if sold > 0:
		tell(state, i, "CLOSE_FORCED_SALE", {"n": sold, "money": got})
	var land: Dictionary = Land.force_sale(data, state, farm)
	if int(land["n"]) > 0:
		tell(state, i, "CLOSE_LAND_FORCED", land)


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
	ranking.sort_custom(func(a: Array, b: Array) -> bool: return _ahead(state, a, b))
	state["ranking"] = ranking
	if alive_count(state) == 0:
		tell(state, -1, "GAME_OVER_NOBODY")
	else:
		tell(state, -1, "GAME_OVER", {"farm": state["farms"][ranking[0][1]]["name"]})
	for i: int in (state["farms"] as Array).size():
		if state["farms"][i]["alive"] and state["farms"][i]["sidelines"].has(Sidelines.HORSE):
			tell(state, i, "GAME_OVER_HORSE")


## a und b sind [Punkte, Hof]. Lebende stehen vor Gefallenen, unter diesen gewinnt, wer später fiel.
## Bei Gleichstand entscheidet das Ansehen, dann die Hofnummer.
static func _ahead(state: Dictionary, a: Array, b: Array) -> bool:
	var x: Dictionary = state["farms"][a[1]]
	var y: Dictionary = state["farms"][b[1]]
	if x["alive"] != y["alive"]:
		return x["alive"]
	var first: int = a[0]
	var second: int = b[0]
	if not x["alive"]:
		first = -1 if (x["bust_rounds"] as Array).is_empty() else int(x["bust_rounds"][-1])
		second = -1 if (y["bust_rounds"] as Array).is_empty() else int(y["bust_rounds"][-1])
	if first != second:
		return first > second
	if x["reputation"] != y["reputation"]:
		return x["reputation"] > y["reputation"]
	return a[1] < b[1]
