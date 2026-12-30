extends RefCounted
## Familie (Regel 15): Partnersuche, Heirat, Kinder, Lehre, Alter, Tod und Erbe. Regeln in rules.family, Kandidaten in suitors.json.
## Je Hof:
##   head     {name, female, born, health, chosen}   born = Runde der Geburt (negativ), health 0 gesund, 1 Husten, 2 Bett,
##            chosen = vor der Partie ausgesucht: Er sieht aus wie die Gestalt des Hofs. Erben tun das nicht
##   partner  {} oder {name, female, kind, look}; kind = Eintrag aus suitors
##   elder    Name des Elternteils, der nach einem Erbe als Zweiter mitarbeitet, sonst "" (dann ist es Mudder)
##   retired  Mudder ist auf dem Altenteil
##   kids     [{id, name, female, born, gift, learned, trade, until, asked}]  trade = gerade in der Lehre dort
##   suitors  [{id, name, female, kind, look}]  proposed = dieses Vierteljahr schon gefragt
##   closed   je Lehrstelle die Runde, bis zu der sie zu ist
##   lead     was der jetzige Kopf gelernt hat: "" (erste Generation), "home" oder eine Lehrstelle

const Rng := preload("res://core/rng.gd")
const Chance := preload("res://core/chance.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Land := preload("res://core/land.gd")
const Talents := preload("res://core/talents.gd")
const Sidelines := preload("res://core/sidelines.gd")

const TRADES: Array[String] = ["smith", "carpenter", "office", "official"]
const HOME: String = "home"
const WELL: int = 0
const COUGH: int = 1
const BED: int = 2
## Gestalten der Hofleute: Ist es eine Frau? Die Nummer steht im Spielstand, neue kommen nur hinten dazu, auch in looks.gd und tools/import_art.py.
const FIGURE_IS_FEMALE: Array[bool] = [false, true, false, true, true, true, false, false]
## Wer keine Gestalt wählt, bekommt sie nach dem Hemd, so wie es vor der Wahl für alle war.
const FIGURE_OF_SHIRT: Array[int] = [0, 1, 2, 3, 4, 0, 5, 1]


static func rules(data: Dictionary) -> Dictionary:
	return data["rules"]["family"]


static func _tell(state: Dictionary, to: int, key: String, args: Dictionary = {}) -> void:
	state["report"].append({"to": to, "key": key, "args": args})


# --- Anfang und Zahlen ----------------------------------------------------------------------------

## f ist der Hof aus der Konfig. Gewürfelt wird mit und ohne gewählte Gestalt dasselbe, sonst wäre die Partie eine andere.
static func start(data: Dictionary, state: Dictionary, f: Dictionary) -> Dictionary:
	var ages: Array = rules(data)["head_age"]
	var female: bool = Rng.chance(state["rng"], 50)
	var closed: Dictionary = {}
	for trade: String in TRADES:
		closed[trade] = 0
	var head: Dictionary = {"name": _name(data, state, female, []), "female": female, "born": -4 * Rng.between(state["rng"], ages[0], ages[1]), "health": WELL, "chosen": f.has("figure")}
	if head["chosen"]:
		head["female"] = FIGURE_IS_FEMALE[f["figure"]]
		var names: Array = names_for(data, head["female"])
		head["name"] = f["person"] if f.get("person", "") != "" else names[names_for(data, female).find(head["name"]) % names.size()]
	return {"head": head,
		"partner": {}, "elder": "", "retired": false, "kids": [], "suitors": [], "proposed": false, "closed": closed, "lead": "", "heir_due": false}


static func figure_for(shirt: int) -> int:
	return FIGURE_OF_SHIRT[posmod(shirt, FIGURE_OF_SHIRT.size())]


static func names_for(data: Dictionary, female: bool) -> Array:
	return data["names"]["people_f"] if female else data["names"]["people_m"]


static func _name(data: Dictionary, state: Dictionary, female: bool, taken: Array) -> String:
	var names: Array = names_for(data, female)
	var free: Array = names.filter(func(n: String) -> bool: return not taken.has(n))
	return Rng.pick(state["rng"], free if not free.is_empty() else names)


static func _taken_names(farm: Dictionary) -> Array:
	var out: Array = [farm["head"]["name"], farm["partner"].get("name", ""), farm["elder"]]
	for k: Dictionary in farm["kids"]:
		out.append(k["name"])
	return out


static func years(state: Dictionary, born: int) -> int:
	return (int(state["round"]) - born) / 4


static func is_grown(data: Dictionary, state: Dictionary, kid: Dictionary) -> bool:
	return int(state["round"]) - int(kid["born"]) >= int(rules(data)["adult_rounds"])


## Erwachsene Kinder, die zu Hause sind, mit dem, was sie können.
static func helpers(data: Dictionary, state: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	for k: Dictionary in farm["kids"]:
		if k["trade"] == "" and is_grown(data, state, k):
			out.append(HOME if k["learned"] == "" else k["learned"])
	return out


## Arbeitstage, die aus der Familie dazukommen oder fehlen.
static func extra_days(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	var days: int = helpers(data, state, farm).size() * int(data["rules"]["work"]["days_per_person"])
	days += int(data["suitors"].get(farm["partner"].get("kind", ""), {}).get("days", 0))
	if farm["lead"] == HOME:
		days += int(rules(data)["lead_days"])
	if int(farm["head"]["health"]) == BED:
		days -= int(data["rules"]["work"]["days_per_person"])
	return days


## Korn für die Küche in Scheffel je Jahreszeit. Kinder essen halb so viel.
static func food_need(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	var grown: int = int(farm["people"]) + int(farm["hands"]) + helpers(data, state, farm).size()
	var small: int = farm["kids"].filter(func(k: Dictionary) -> bool: return k["trade"] == "" and not is_grown(data, state, k)).size()
	var per: int = data["rules"]["food"]["per_person"]
	return (grown * 100 + small * int(rules(data)["child_food_percent"])) * per / 100


# --- Partnersuche ---------------------------------------------------------------------------------

## Neue Jahreszeit: drei neue Anzeigen für alle, die noch ledig sind. Aus jeder Mitgift-Stufe höchstens eine, Reihenfolge zufällig.
static func new_season(data: Dictionary, state: Dictionary, farm: Dictionary) -> void:
	farm["proposed"] = false
	farm["suitors"] = []
	if not farm["partner"].is_empty():
		return
	var r: Array = state["rng"]
	var tiers: Dictionary = {}
	for id: String in data["suitors"]:
		var s: Dictionary = data["suitors"][id]
		tiers.get_or_add(int(s["tier"]), []).append({"id": id, "weight": s["weight"]})
	var order: Array = tiers.keys()
	order.sort()
	Rng.shuffle(r, order)
	var taken: Array = _taken_names(farm)
	for tier: int in order.slice(0, int(rules(data)["suitors"])):
		var female: bool = Rng.chance(r, 50)
		var name: String = _name(data, state, female, taken)
		taken.append(name)
		farm["suitors"].append({"id": state["next_id"], "name": name, "female": female, "kind": Rng.pick_weighted(r, tiers[tier])["id"], "look": Rng.between(r, 0, 5)})
		state["next_id"] += 1


static func find_suitor(farm: Dictionary, id: int) -> Dictionary:
	for s: Dictionary in farm["suitors"]:
		if int(s["id"]) == id:
			return s
	return {}


static func _part(id: String, value: int) -> Dictionary:
	return {"source": "situation", "id": id, "value": value}


## Was Ansehen, Haus und Talente für Krug und Lehre ausmachen.
static func _standing(data: Dictionary, farm: Dictionary, on_courting: bool) -> Array:
	var f: Dictionary = rules(data)
	var out: Array = []
	# „Je volle 10 Punkte“: nach oben wie nach unten zur Null hin gerundet.
	var tens: int = (int(farm["reputation"]) - 50) / int(f["reputation_step"])
	if tens != 0:
		out.append({"source": "reputation", "id": "", "value": tens * int(f["reputation_value"])})
	if on_courting and farm["buildings"].has("house") and int(farm["buildings"]["house"]["level"]) > 1:
		out.append(_part("house", (int(farm["buildings"]["house"]["level"]) - 1) * int(f["house_value"])))
	return out + Chance.trait_parts(data, farm, "courting", "")


## {percent, parts}
static func courting_chance(data: Dictionary, farm: Dictionary, suitor: Dictionary, present: bool, dance: bool, brag: bool) -> Dictionary:
	var f: Dictionary = rules(data)
	var parts: Array = _standing(data, farm, true)
	if present:
		parts.append(_part("present", f["present_value"]))
	if dance:
		parts.append(_part("dance", f["dance_value"]))
	if brag:
		parts.append(_part("brag", f["brag_value"]))
	return Chance.total(data["suitors"][suitor["kind"]]["chance"], parts, f["chance_min"], f["chance_max"])


static func check_propose(data: Dictionary, farm: Dictionary, id: int, present: bool, dance: bool) -> String:
	if not farm["partner"].is_empty():
		return "already_married"
	if farm["proposed"]:
		return "already_asked"
	if find_suitor(farm, id).is_empty():
		return "no_such_suitor"
	var f: Dictionary = rules(data)
	if present and int(farm["money"]) < int(f["present_price"]):
		return "no_money"
	return "no_days" if dance and int(farm["days"]) < int(f["dance_days"]) else ""


static func propose(data: Dictionary, state: Dictionary, farm_id: int, id: int, present: bool, dance: bool, brag: bool) -> Array:
	var farm: Dictionary = state["farms"][farm_id]
	var f: Dictionary = rules(data)
	var suitor: Dictionary = find_suitor(farm, id)
	var percent: int = courting_chance(data, farm, suitor, present, dance, brag)["percent"]
	farm["proposed"] = true
	if present:
		farm["money"] -= int(f["present_price"])
	if dance:
		farm["days"] -= int(f["dance_days"])
	var yes: bool = Rng.chance(state["rng"], percent)
	var out: Array = []
	if brag and Rng.chance(state["rng"], f["brag_found_percent"]):
		farm["reputation"] = maxi(0, int(farm["reputation"]) - int(f["brag_reputation"]))
		out.append({"key": "BRAG_FOUND", "args": {}})
		state["sales"].append({"to": -1, "key": "NEWS_BRAG", "args": {"farm": farm["name"]}})
	if not yes:
		farm["reputation"] = maxi(0, int(farm["reputation"]) - int(f["rejected_reputation"]))
		out.append({"key": "PROPOSE_NO", "args": {"name": suitor["name"]}})
		state["sales"].append({"to": -1, "key": "NEWS_REJECTED", "args": {"farm": farm["name"], "name": suitor["name"]}})
		return out
	_marry(data, state, farm, suitor)
	out.append({"key": "PROPOSE_YES", "args": {"name": suitor["name"]}})
	state["sales"].append({"to": -1, "key": "NEWS_WEDDING", "args": {"farm": farm["name"], "name": suitor["name"]}})
	return out


## Was dieser Partner jetzt mitbringt. Der Acker kommt aus dem Vorrat des Lehnsherrn; ist keiner frei oder der Hof voll,
## gibt es seinen Grundpreis in Geld.
static func _dowry(data: Dictionary, state: Dictionary, farm: Dictionary, kind: String) -> Dictionary:
	var out: Dictionary = {}
	for key: String in ["money", "cows", "calves", "fields", "days"]:
		out[key] = data["suitors"][kind][key]
	var fields: int = mini(out["fields"], Land.room(data, state, farm, "field"))
	out["money"] += (int(out["fields"]) - fields) * int(Land.rules(data, "field")["price"])
	out["fields"] = fields
	return out


## Hochzeit: Der Partner übernimmt Mudders Arbeit, die Mitgift kommt auf den Hof.
static func _marry(data: Dictionary, state: Dictionary, farm: Dictionary, suitor: Dictionary) -> void:
	var dowry: Dictionary = _dowry(data, state, farm, suitor["kind"])
	farm["partner"] = {"name": suitor["name"], "female": suitor["female"], "kind": suitor["kind"], "look": suitor["look"]}
	farm["elder"] = ""
	farm["retired"] = true
	farm["suitors"] = []
	farm["money"] += int(dowry["money"])
	var adult: int = data["species"][Cows.COW]["adult_age"]
	var ages: Array = data["rules"]["cattle_market"]["age"]
	for i: int in int(dowry["cows"]) + int(dowry["calves"]):
		var calf: bool = i >= int(dowry["cows"])
		var cow: Dictionary = Cows.own(Cows.generate(data, state, 0 if calf else maxi(adult, int(ages[0])), adult - 1 if calf else int(ages[1]) / 2, 0, farm["cows"]), true)
		cow["cost"] = Cows.value(data, cow, Market.FULL)
		farm["cows"].append(cow)
	for i: int in int(dowry["fields"]):
		Land.give(data, state, farm, "field")
	# Fleißige bringen ihre Tage gleich mit.
	farm["days"] += int(dowry["days"])


# --- Lehre ----------------------------------------------------------------------------------------

static func find_kid(farm: Dictionary, id: int) -> Dictionary:
	for k: Dictionary in farm["kids"]:
		if int(k["id"]) == id:
			return k
	return {}


static func apprentice_chance(data: Dictionary, farm: Dictionary, kid: Dictionary, trade: String, bribe: bool) -> Dictionary:
	var f: Dictionary = rules(data)
	var parts: Array = _standing(data, farm, false)
	if kid["gift"] == trade:
		parts.append(_part("gift", f["gift_bonus"]))
	if bribe:
		parts.append(_part("bribe", f["bribe_value"]))
	return Chance.total(f["apprentice_base"], parts, f["chance_min"], f["chance_max"])


static func check_apprentice(data: Dictionary, state: Dictionary, farm: Dictionary, id: int, trade: String, bribe: bool) -> String:
	var kid: Dictionary = find_kid(farm, id)
	if kid.is_empty():
		return "no_such_child"
	if not TRADES.has(trade):
		return "no_such_trade"
	var f: Dictionary = rules(data)
	if kid["trade"] != "":
		return "is_apprentice"
	if kid["learned"] != "":
		return "already_learned"
	if int(state["round"]) - int(kid["born"]) < int(f["apprentice_from"]):
		return "too_young"
	if int(kid["asked"]) == int(state["round"]):
		return "already_asked"
	if farm["kids"].any(func(k: Dictionary) -> bool: return k["trade"] == trade):
		return "master_busy"
	if int(farm["closed"][trade]) > int(state["round"]):
		return "master_closed"
	var price: int = int(f["apprentice_price"]) + (int(f["bribe_price"]) if bribe else 0)
	return "" if int(farm["money"]) >= price else "no_money"


## Ein Versuch je Kind und Jahreszeit. Lehrgeld zahlt nur, wer genommen wird.
static func apprentice(data: Dictionary, state: Dictionary, farm_id: int, id: int, trade: String, bribe: bool) -> Array:
	var farm: Dictionary = state["farms"][farm_id]
	var f: Dictionary = rules(data)
	var kid: Dictionary = find_kid(farm, id)
	var percent: int = apprentice_chance(data, farm, kid, trade, bribe)["percent"]
	var args: Dictionary = {"name": kid["name"], "trade": "TRADE_" + trade.to_upper()}
	kid["asked"] = state["round"]
	if bribe:
		farm["money"] -= int(f["bribe_price"])
		if Rng.chance(state["rng"], f["bribe_found_percent"]):
			farm["reputation"] = maxi(0, int(farm["reputation"]) - int(f["bribe_reputation"]))
			farm["closed"][trade] = int(state["round"]) + int(f["closed_rounds"])
			state["sales"].append({"to": -1, "key": "NEWS_BRIBE", "args": {"farm": farm["name"]}})
			return [{"key": "BRIBE_FOUND", "args": args}]
	if not Rng.chance(state["rng"], percent):
		return [{"key": "APPRENTICE_NO", "args": args}]
	farm["money"] -= int(f["apprentice_price"])
	kid["trade"] = trade
	kid["until"] = int(state["round"]) + int(f["apprentice_rounds"])
	# Wer als Erwachsener geht, fehlt ab sofort bei der Arbeit.
	if is_grown(data, state, kid):
		farm["days"] = maxi(0, int(farm["days"]) - int(data["rules"]["work"]["days_per_person"]))
	return [{"key": "APPRENTICE_YES", "args": args}]


# --- Jahreslauf -----------------------------------------------------------------------------------

## Rundenbeginn: Lehrzeit um, im Frühling vielleicht ein Kind, neue Anzeigen.
static func new_round(data: Dictionary, state: Dictionary, farm_id: int, spring: bool) -> void:
	var farm: Dictionary = state["farms"][farm_id]
	var f: Dictionary = rules(data)
	for k: Dictionary in farm["kids"]:
		if k["trade"] != "" and int(state["round"]) >= int(k["until"]):
			k["learned"] = k["trade"]
			k["trade"] = ""
			_tell(state, farm_id, "CHILD_LEARNED", {"name": k["name"], "trade": "TRADE_" + str(k["learned"]).to_upper()})
		if int(state["round"]) - int(k["born"]) == int(f["adult_rounds"]):
			_tell(state, farm_id, "CHILD_GROWN", {"name": k["name"]})
	if spring and int(state["round"]) > 0 and not farm["partner"].is_empty() and farm["kids"].size() < int(f["children_max"]) and Rng.chance(state["rng"], int(f["birth_percent"]) + Sidelines.sum(data, farm, "birth_percent")):
		var female: bool = Rng.chance(state["rng"], 50)
		var kid: Dictionary = {"id": state["next_id"], "name": _name(data, state, female, _taken_names(farm)), "female": female, "born": state["round"],
			"gift": Rng.pick(state["rng"], TRADES), "learned": "", "trade": "", "until": 0, "asked": -1}
		state["next_id"] += 1
		farm["kids"].append(kid)
		_tell(state, -1, "NEWS_CHILD", {"farm": farm["name"], "name": kid["name"]})
	new_season(data, state, farm)


## Rundenende: Niemand stirbt aus heiterem Himmel, erst Husten, dann Bett. Liefert true, wenn der Kopf gestorben ist.
static func health(data: Dictionary, state: Dictionary, farm_id: int) -> bool:
	var farm: Dictionary = state["farms"][farm_id]
	var f: Dictionary = rules(data)
	var head: Dictionary = farm["head"]
	if farm["heir_due"]:
		return false
	match int(head["health"]):
		BED:
			if Rng.chance(state["rng"], f["death_percent"]):
				return true
			head["health"] = WELL
			_tell(state, farm_id, "HEAD_UP", {"name": head["name"]})
		COUGH:
			if Rng.chance(state["rng"], f["bed_percent"]):
				head["health"] = BED
				_tell(state, -1, "HEAD_BED", {"name": head["name"], "farm": farm["name"]})
			else:
				head["health"] = WELL
		_:
			var percent: int = f["cough_old_percent"] if years(state, head["born"]) >= int(f["old_years"]) else f["cough_percent"]
			if Rng.chance(state["rng"], percent):
				head["health"] = COUGH
				_tell(state, farm_id, "HEAD_COUGH", {"name": head["name"]})
	return false


# --- Erbe -----------------------------------------------------------------------------------------

static func check_heir(farm: Dictionary, id: int) -> String:
	if not farm["heir_due"]:
		return "no_heir_due"
	return "no_such_child" if find_kid(farm, id).is_empty() else ""


## Was ein Kind an XP mitbringt: Es wächst mit und hat mit heir_even_years Jahren gleichgezogen. 0 = aus, jeder beginnt bei null.
static func heir_xp(data: Dictionary, state: Dictionary, farm: Dictionary, kid: Dictionary) -> int:
	var even: int = 4 * int(rules(data)["heir_even_years"])
	return int(farm["xp"]) * mini(int(state["round"]) - int(kid["born"]), even) / even if even > 0 else 0


## Der Erbe beginnt mit leerem Baum, seine Punkte verteilt er neu. Aus der Lehre bringt er seine Vorteile mit.
static func inherit(data: Dictionary, state: Dictionary, farm_id: int, id: int, extra_points: int) -> Array:
	var farm: Dictionary = state["farms"][farm_id]
	var kid: Dictionary = find_kid(farm, id)
	farm["kids"].erase(kid)
	# Wer aus der Lehre geholt wird, hat noch nichts gelernt.
	var lead: String = "" if kid["trade"] != "" else (HOME if kid["learned"] == "" else kid["learned"])
	_take_over(data, state, farm, {"name": kid["name"], "female": kid["female"], "born": kid["born"], "health": WELL, "chosen": false}, lead, extra_points, heir_xp(data, state, farm, kid))
	state["sales"].append({"to": -1, "key": "NEWS_HEIR", "args": {"farm": farm["name"], "name": kid["name"]}})
	return [{"key": "HEIR_CHOSEN", "args": {"name": kid["name"]}}]


## Ohne Kinder übernimmt sofort entfernte Verwandtschaft, ohne Wahl und ohne etwas gelernt zu haben.
static func relative(data: Dictionary, state: Dictionary, farm_id: int, extra_points: int) -> void:
	var farm: Dictionary = state["farms"][farm_id]
	var ages: Array = rules(data)["head_age"]
	var female: bool = Rng.chance(state["rng"], 50)
	var name: String = _name(data, state, female, _taken_names(farm))
	var born: int = int(state["round"]) - 4 * Rng.between(state["rng"], ages[0], ages[1])
	_take_over(data, state, farm, {"name": name, "female": female, "born": born, "health": WELL, "chosen": false}, "", extra_points)
	_tell(state, -1, "NEWS_NIECE" if female else "NEWS_NEPHEW", {"farm": farm["name"], "name": name})


## Ein neuer Kopf: Der verwitwete Partner arbeitet als zweite Kraft weiter, der Talentbaum ist leer. Der des Hofs und die Eigenart bleiben.
static func _take_over(data: Dictionary, state: Dictionary, farm: Dictionary, head: Dictionary, lead: String, extra_points: int, xp: int = 0) -> void:
	farm["elder"] = farm["partner"].get("name", farm["elder"])
	farm["partner"] = {}
	farm["head"] = head
	farm["heir_due"] = false
	farm["lead"] = lead
	farm["xp"] = xp
	farm["xp_rest"] = 0
	farm["traits"] = []
	farm["used"] = []
	farm["relearned"] = 0
	farm["armed"] = false
	farm["free_harvest"] = false
	farm["bonus_points"] = extra_points
	if farm["lead"] == "official":
		farm["favor"] = mini(100, int(farm["favor"]) + int(rules(data)["lead_favor"]))
	new_season(data, state, farm)


# --- Was die Lehre des Kopfs bringt ---------------------------------------------------------------

## Preis bei Schmied und Zimmerei: Der Nachlass aus der Lehre des Kopfs und der des Hofs zählen zusammen.
static func price(data: Dictionary, farm: Dictionary, trade: String, full: int) -> int:
	var off: int = Talents.effect(data, farm, "trade_discount") + (int(rules(data)["lead_discount"]) if farm["lead"] == trade else 0)
	return full * maxi(0, 100 - off) / 100


static func sell_bonus(data: Dictionary, farm: Dictionary) -> int:
	return int(rules(data)["lead_sell"]) if farm["lead"] == "office" else 0


static func bailiff_parts(data: Dictionary, farm: Dictionary) -> Array:
	return [_part("apprenticed", rules(data)["lead_bailiff"])] if farm["lead"] == "official" else []


# --- Sicht ----------------------------------------------------------------------------------------

static func view(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var f: Dictionary = rules(data)
	var head: Dictionary = farm["head"]
	var kids: Array = []
	for k: Dictionary in farm["kids"]:
		var grown: bool = is_grown(data, state, k)
		var apply: Array = []
		for trade: String in TRADES:
			var plain: Dictionary = apprentice_chance(data, farm, k, trade, false)
			var paid: Dictionary = apprentice_chance(data, farm, k, trade, true)
			apply.append({"trade": trade, "percent": plain["percent"], "parts": plain["parts"], "reason": check_apprentice(data, state, farm, k["id"], trade, false),
				"bribe": {"percent": paid["percent"], "parts": paid["parts"], "reason": check_apprentice(data, state, farm, k["id"], trade, true)}})
		kids.append({"id": k["id"], "name": k["name"], "female": k["female"], "years": years(state, k["born"]), "rounds": int(state["round"]) - int(k["born"]), "adult": grown,
			"gift": k["gift"], "learned": k["learned"], "trade": k["trade"], "rounds_left": maxi(0, int(k["until"]) - int(state["round"])) if k["trade"] != "" else 0,
			"helps": (HOME if k["learned"] == "" else k["learned"]) if grown and k["trade"] == "" else "", "apply": apply})
	var suitors: Array = []
	for s: Dictionary in farm["suitors"]:
		var choices: Array = []
		for mask: int in 8:
			var present: bool = mask & 1 != 0
			var dance: bool = mask & 2 != 0
			var brag: bool = mask & 4 != 0
			var c: Dictionary = courting_chance(data, farm, s, present, dance, brag)
			choices.append({"present": present, "dance": dance, "brag": brag, "percent": c["percent"], "parts": c["parts"], "reason": check_propose(data, farm, s["id"], present, dance)})
		var kind: Dictionary = data["suitors"][s["kind"]]
		suitors.append({"id": s["id"], "name": s["name"], "female": s["female"], "kind": s["kind"], "tier": kind["tier"], "look": s["look"], "dowry": _dowry(data, state, farm, s["kind"]), "choices": choices})
	return {
		"head": {"name": head["name"], "female": head["female"], "years": years(state, head["born"]), "health": head["health"], "chosen": head["chosen"]},
		"partner": farm["partner"].duplicate(), "elder": farm["elder"], "retired": farm["retired"], "lead": farm["lead"],
		"children": kids, "children_max": f["children_max"], "suitors": suitors, "asked": farm["proposed"],
		"present_price": f["present_price"], "dance_days": f["dance_days"], "bribe_price": f["bribe_price"], "apprentice_price": f["apprentice_price"],
		"heir_due": farm["heir_due"],
	}
