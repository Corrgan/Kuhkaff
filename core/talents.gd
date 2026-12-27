extends RefCounted
## Stufen und Talente (Regel 16). XP gibt es für Umsatz, Kuhgewinn, Aufträge, den Vogt und später Minispiele.
## Jede Stufe bringt einen Punkt. Ein Hof trägt seine Punkte in traits als {id, level}; was sie bewirken, steht in talents.json.
## Meisterstücke liegen in Reihe 4: Spalte 0 ist das aktive (einmal im Jahr), Spalte 1 das passive.

const TREES: Array[String] = ["field", "cow", "talk"]
const MASTER_ROW: int = 4
## Wirkungen, die ein Talent haben kann. Die letzten sechs gehören den Meisterstücken.
const ON: Array[String] = ["rest_gain", "seed_less", "harvest_percent", "manure_gain", "crop_loss", "days", "look_percent", "care_heal", "milk_percent",
	"find_percent", "calf_percent", "hay_percent", "goodwill", "contract_reputation", "bailiff", "courting", "lie_found", "heir_points",
	"free_harvest", "whisper", "handshake", "weatherproof", "bull", "reputation_floor"]


static func rules(data: Dictionary) -> Dictionary:
	return data["rules"]["talents"]


## Was alle Talente eines Hofs zusammen bei on ausmachen. 0 = nichts.
static func effect(data: Dictionary, farm: Dictionary, on: String) -> int:
	var out: int = 0
	for own: Dictionary in farm["traits"]:
		for e: Dictionary in data["traits"].get(own["id"], {}).get("effects", []):
			if e["on"] == on:
				out += int(e["value"]) * int(own["level"])
	return out


static func level_of(farm: Dictionary, id: String) -> int:
	for own: Dictionary in farm["traits"]:
		if own["id"] == id:
			return own["level"]
	return 0


## Saatgut je Feld mit „Sparsame Hand“.
static func seed_need(data: Dictionary, farm: Dictionary, crop: Dictionary) -> int:
	return maxi(1, int(crop["seed"]) - effect(data, farm, "seed_less"))


# --- Stufen ---------------------------------------------------------------------------------------

## XP, die man insgesamt für diese Stufe braucht.
static func xp_for(data: Dictionary, level: int) -> int:
	var t: Dictionary = rules(data)
	return level * int(t["first_level_xp"]) + int(t["level_step"]) * (level * (level - 1) / 2)


static func level(data: Dictionary, xp: int) -> int:
	var n: int = 0
	while xp >= xp_for(data, n + 1):
		n += 1
	return n


static func spent(data: Dictionary, farm: Dictionary) -> int:
	var sum: int = 0
	for own: Dictionary in farm["traits"]:
		if int(data["talents"].get(own["id"], {}).get("row", MASTER_ROW)) < MASTER_ROW:
			sum += int(own["level"])
	return sum


static func points_free(data: Dictionary, farm: Dictionary) -> int:
	return level(data, farm["xp"]) + int(farm["bonus_points"]) - spent(data, farm)


static func tree_points(data: Dictionary, farm: Dictionary, tree: String) -> int:
	var sum: int = 0
	for id: String in data["talents"]:
		var t: Dictionary = data["talents"][id]
		if t["tree"] == tree and int(t["row"]) < MASTER_ROW:
			sum += level_of(farm, id)
	return sum


## Punkte, mit denen ein Baum voll ist.
static func tree_full(data: Dictionary, tree: String) -> int:
	var n: int = 0
	for t: Dictionary in data["talents"].values():
		if t["tree"] == tree and int(t["row"]) < MASTER_ROW:
			n += 1
	return n * int(rules(data)["talent_max"])


# --- Woher XP kommen ------------------------------------------------------------------------------

## Verkaufte Ware. Was zugekauft war, zählt erst, wenn sein Preis wieder drin ist, sonst ließe sich XP hin und her kaufen.
static func sold(data: Dictionary, farm: Dictionary, good: String, money: int) -> void:
	var paid_off: int = mini(money, int(farm["owed"][good]))
	farm["owed"][good] -= paid_off
	var rest: int = int(farm["xp_rest"]) + money - paid_off
	var per: int = rules(data)["goods_per_xp"]
	farm["xp"] += rest / per
	farm["xp_rest"] = rest % per


static func bought(farm: Dictionary, good: String, money: int) -> void:
	farm["owed"][good] += money


## Kuhhandel: nur, was über dem höchsten je bezahlten Preis dieser Kuh liegt.
static func cow_sold(data: Dictionary, farm: Dictionary, cow: Dictionary, price: int) -> void:
	farm["xp"] += maxi(0, price - int(cow["cost"])) / int(rules(data)["cattle_per_xp"])


static func contract_done(data: Dictionary, farm: Dictionary) -> void:
	farm["xp"] += int(rules(data)["contract_xp"])


static func bailiff_fooled(data: Dictionary, farm: Dictionary) -> void:
	farm["xp"] += int(rules(data)["bailiff_xp"])


## Für die Minispiele, die noch kommen. percent = Leistung von 0 bis 100.
static func minigame(data: Dictionary, farm: Dictionary, percent: int) -> int:
	var span: Array = rules(data)["minigame_xp"]
	var xp: int = int(span[0]) + (int(span[1]) - int(span[0])) * clampi(percent, 0, 100) / 100
	farm["xp"] += xp
	return xp


# --- Lernen und Benutzen --------------------------------------------------------------------------

static func check_learn(data: Dictionary, farm: Dictionary, id: String) -> String:
	if not data["talents"].has(id):
		return "no_such_talent"
	var t: Dictionary = data["talents"][id]
	var row: int = t["row"]
	if row == MASTER_ROW:
		if level_of(farm, id) > 0:
			return "talent_full"
		if tree_points(data, farm, t["tree"]) < tree_full(data, t["tree"]):
			return "tree_not_full"
		for other: String in data["talents"]:
			var o: Dictionary = data["talents"][other]
			if o["tree"] == t["tree"] and int(o["row"]) == MASTER_ROW and level_of(farm, other) > 0:
				return "master_chosen"
		return ""
	if level_of(farm, id) >= int(rules(data)["talent_max"]):
		return "talent_full"
	if tree_points(data, farm, t["tree"]) < int(rules(data)["row_points"][row - 1]):
		return "row_locked"
	if row > 1:
		for other: String in data["talents"]:
			var o: Dictionary = data["talents"][other]
			if o["tree"] == t["tree"] and int(o["row"]) == row - 1 and o["col"] == t["col"] and level_of(farm, other) == 0:
				return "needs_above"
	return "" if points_free(data, farm) > 0 else "no_points"


static func learn(data: Dictionary, farm: Dictionary, id: String) -> Array:
	var found: bool = false
	for own: Dictionary in farm["traits"]:
		if own["id"] == id:
			own["level"] += 1
			found = true
	if not found:
		farm["traits"].append({"id": id, "level": 1})
	return [{"key": "TALENT_LEARNED", "args": {"name": "TRAIT_" + id.to_upper(), "n": level_of(farm, id)}}]


static func relearn_price(data: Dictionary, farm: Dictionary) -> int:
	return int(rules(data)["relearn_price"]) * (int(farm["relearned"]) + 1)


static func check_relearn(data: Dictionary, farm: Dictionary) -> String:
	if (farm["traits"] as Array).is_empty():
		return "nothing_learned"
	return "" if int(farm["money"]) >= relearn_price(data, farm) else "no_money"


static func relearn(data: Dictionary, farm: Dictionary) -> Array:
	var cost: int = relearn_price(data, farm)
	farm["money"] -= cost
	farm["relearned"] += 1
	farm["traits"] = []
	farm["armed"] = false
	farm["free_harvest"] = false
	return [{"key": "TALENTS_RESET", "args": {"money": cost}}]


static func active_of(data: Dictionary, id: String) -> String:
	var t: Dictionary = data["talents"].get(id, {})
	if int(t.get("row", 0)) != MASTER_ROW or int(t.get("col", 1)) != 0:
		return ""
	return t["effects"][0]["on"]


## Ob das aktive Meisterstück bereit ist, ohne Blick auf die Kuh.
static func check_ready(data: Dictionary, farm: Dictionary, id: String, season: int) -> String:
	var what: String = active_of(data, id)
	if what == "":
		return "no_such_talent"
	if level_of(farm, id) == 0:
		return "not_learned"
	if (farm["used"] as Array).has(id):
		return "used_this_year"
	return "wrong_season" if what == "free_harvest" and season != 1 else ""


# --- Jahreslauf -----------------------------------------------------------------------------------

static func new_round(farm: Dictionary, season: int) -> void:
	farm["armed"] = false
	farm["free_harvest"] = false
	if season == 0:
		farm["used"] = []


static func keep_reputation(data: Dictionary, farm: Dictionary) -> void:
	var floor_: int = effect(data, farm, "reputation_floor")
	if floor_ > 0:
		farm["reputation"] = maxi(int(farm["reputation"]), mini(100, floor_))


# --- Sicht ----------------------------------------------------------------------------------------

static func view(data: Dictionary, farm: Dictionary, season: int) -> Dictionary:
	var lvl: int = level(data, farm["xp"])
	var trees: Array = []
	for tree: String in TREES:
		var talents: Array = []
		var masters: Array = []
		for id: String in data["talents"]:
			var t: Dictionary = data["talents"][id]
			if t["tree"] != tree:
				continue
			var on: String = t["effects"][0]["on"]
			var value: int = t["effects"][0]["value"]
			var entry: Dictionary = {"id": id, "row": t["row"], "col": t["col"], "level": level_of(farm, id), "reason": check_learn(data, farm, id),
				"effect": on, "value": absi(value), "hint": {"key": "TRAIT_%s_HINT" % id.to_upper(), "args": {"n": absi(value)}}}
			if int(t["row"]) == MASTER_ROW:
				entry["active"] = active_of(data, id) != ""
				if entry["active"]:
					entry["ready"] = check_ready(data, farm, id, season)
				masters.append(entry)
			else:
				entry["max"] = rules(data)["talent_max"]
				talents.append(entry)
		trees.append({"id": tree, "points": tree_points(data, farm, tree), "full": tree_full(data, tree), "talents": talents, "masters": masters})
	return {"xp": farm["xp"], "level": lvl, "xp_into": int(farm["xp"]) - xp_for(data, lvl), "xp_next": xp_for(data, lvl + 1) - xp_for(data, lvl),
		"points": points_free(data, farm), "trees": trees, "relearn": {"price": relearn_price(data, farm), "reason": check_relearn(data, farm)},
		"armed": farm["armed"], "free_harvest": farm["free_harvest"]}
