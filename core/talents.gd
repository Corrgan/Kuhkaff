extends RefCounted
## Stufen und Talente (Regel 16). XP gibt es für Umsatz, Kuhgewinn, Aufträge, den Vogt und später Minispiele.
## Jede Stufe bringt einen Punkt. Ein Hof trägt seine Punkte in traits als {id, level}; was sie bewirken, steht in talents.json.
## Meisterstücke liegen in Reihe 4: Spalte 0 ist das aktive (einmal im Jahr), Spalte 1 das passive.
## Daneben hat der Hof einen eigenen Baum (hof.json) in hof als {id, level}. Er sammelt dieselben XP in hof_xp und bleibt
## beim Erben; mastered merkt sich, ob auf dem Hof je ein Meisterstück gelernt wurde.
## Die Eigenart (nature, "" = keine) sucht sich ein Mensch vor der Partie aus, sie steht mit kind „skill“ in traits.json. Sie ist nichts Gelerntes:
## Umlernen lässt sie in Ruhe, und beim Erben bleibt sie in der Familie.

const TREES: Array[String] = ["field", "cow", "talk"]
const MASTER_ROW: int = 4
## Wirkungen, die ein Talent haben kann. Die letzten sechs gehören den Meisterstücken.
const ON: Array[String] = ["rest_gain", "seed_less", "harvest_percent", "manure_gain", "crop_loss", "days", "look_percent", "care_heal", "milk_percent",
	"find_percent", "calf_percent", "hay_percent", "goodwill", "contract_reputation", "bailiff", "courting", "lie_found", "heir_points",
	"free_harvest", "whisper", "handshake", "weatherproof", "bull", "reputation_floor"]
## Dasselbe für den Hof-Baum. Die letzte Reihe (Möglichkeiten) hat je einen Punkt, die anderen talent_max.
const HOF_ON: Array[String] = ["wear_rounds", "trade_discount", "hand_wage", "spring_favor", "side_percent", "corvee_price", "land_price", "family_money",
	"side_slots", "bauer_boost", "land_per_year", "held_max"]
const HOF_LAST_ROW: int = 3
## Wirkungen des Bauern-Baums, die „Alte Schule“ (bauer_boost) verstärkt.
const BOOSTED: Array[String] = ["harvest_percent", "milk_percent", "hay_percent", "goodwill", "calf_percent"]
## Was in traits.json nicht wirken darf: Es zählt nur an Meisterstücken, an festen Plätzen oder gar nicht.
const NOT_IN_TRAITS: Array[String] = ["heir_points", "free_harvest", "whisper", "handshake", "weatherproof", "bull", "reputation_floor", "side_slots", "bauer_boost", "land_per_year", "held_max"]


static func rules(data: Dictionary) -> Dictionary:
	return data["rules"]["talents"]


## Was alle Talente eines Hofs zusammen bei on ausmachen, aus beiden Bäumen, und seine Eigenart. 0 = nichts.
static func effect(data: Dictionary, farm: Dictionary, on: String) -> int:
	var out: int = sum_of(data, farm["traits"], on)
	if out != 0 and BOOSTED.has(on):
		out = out * (100 + sum_of(data, farm["hof"], "bauer_boost")) / 100
	return out + sum_of(data, farm["hof"], on) + sum_of(data, nature_of(farm), on)


## Nur was in dieser Liste steht, ohne Verstärkung.
static func sum_of(data: Dictionary, learned: Array, on: String) -> int:
	var out: int = 0
	for own: Dictionary in learned:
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


# --- Eigenart -------------------------------------------------------------------------------------

## Alle, die es zur Wahl gibt, in der Reihenfolge der Daten.
static func natures(data: Dictionary) -> Array:
	return data["traits"].keys().filter(func(id: String) -> bool: return data["traits"][id]["kind"] == "skill")


static func is_nature(data: Dictionary, id: Variant) -> bool:
	return typeof(id) == TYPE_STRING and (id == "" or natures(data).has(id))


## Die Eigenart eines Hofs als Liste wie traits, leer = keine.
static func nature_of(farm: Dictionary) -> Array:
	return [] if farm.get("nature", "") == "" else [{"id": farm["nature"], "level": 1}]


## Zum Anzeigen: Vorteil (up) und Nachteil (down) als Sätze mit den Zahlen aus den Daten. {} = keine.
static func nature_view(data: Dictionary, id: String) -> Dictionary:
	if id == "":
		return {}
	var effects: Array = data["traits"][id]["effects"]
	return {"id": id, "up": {"key": "TRAIT_%s_UP" % id.to_upper(), "args": {"n": absi(int(effects[0]["value"]))}},
		"down": {"key": "TRAIT_%s_DOWN" % id.to_upper(), "args": {"n": absi(int(effects[1]["value"]))}}}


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

## Jede XP zählt für den Bauern und für den Hof.
static func gain(farm: Dictionary, n: int) -> void:
	farm["xp"] += n
	farm["hof_xp"] += n


## Verkaufte Ware. Was zugekauft war, zählt erst, wenn sein Preis wieder drin ist, sonst ließe sich XP hin und her kaufen.
static func sold(data: Dictionary, farm: Dictionary, good: String, money: int) -> void:
	var paid_off: int = mini(money, int(farm["owed"][good]))
	farm["owed"][good] -= paid_off
	var rest: int = int(farm["xp_rest"]) + money - paid_off
	var per: int = rules(data)["goods_per_xp"]
	gain(farm, rest / per)
	farm["xp_rest"] = rest % per


static func bought(farm: Dictionary, good: String, money: int) -> void:
	farm["owed"][good] += money


## Kuhhandel: nur, was über dem höchsten je bezahlten Preis dieser Kuh liegt.
static func cow_sold(data: Dictionary, farm: Dictionary, cow: Dictionary, price: int) -> void:
	gain(farm, maxi(0, price - int(cow["cost"])) / int(rules(data)["cattle_per_xp"]))


static func contract_done(data: Dictionary, farm: Dictionary) -> void:
	gain(farm, rules(data)["contract_xp"])


static func bailiff_fooled(data: Dictionary, farm: Dictionary) -> void:
	gain(farm, rules(data)["bailiff_xp"])


## Für die Minispiele, die noch kommen. percent = Leistung von 0 bis 100.
static func minigame(data: Dictionary, farm: Dictionary, percent: int) -> int:
	var span: Array = rules(data)["minigame_xp"]
	var xp: int = int(span[0]) + (int(span[1]) - int(span[0])) * clampi(percent, 0, 100) / 100
	gain(farm, xp)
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
	if int(data["talents"][id]["row"]) == MASTER_ROW:
		farm["mastered"] = true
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


# --- Der Baum des Hofs ----------------------------------------------------------------------------

## XP, die der Hof insgesamt für n Punkte braucht.
static func hof_xp_for(data: Dictionary, n: int) -> int:
	var h: Dictionary = data["rules"]["hof"]
	return n * int(h["first"]) + int(h["step"]) * (n * (n - 1) / 2)


static func hof_level_of(farm: Dictionary, id: String) -> int:
	for own: Dictionary in farm["hof"]:
		if own["id"] == id:
			return own["level"]
	return 0


static func hof_max(data: Dictionary, id: String) -> int:
	return 1 if int(data["hof"][id]["row"]) == HOF_LAST_ROW else int(rules(data)["talent_max"])


## Verdiente Punkte, höchstens so viele, wie in den Baum passen.
static func hof_points(data: Dictionary, farm: Dictionary) -> int:
	var full: int = 0
	for id: String in data["hof"]:
		full += hof_max(data, id)
	var n: int = 0
	while n < full and int(farm["hof_xp"]) >= hof_xp_for(data, n + 1):
		n += 1
	return n


static func hof_spent(farm: Dictionary) -> int:
	var sum: int = 0
	for own: Dictionary in farm["hof"]:
		sum += int(own["level"])
	return sum


static func check_learn_hof(data: Dictionary, farm: Dictionary, id: String) -> String:
	return _hof_reason(data, farm, id, hof_points(data, farm)) if data["hof"].has(id) else "no_such_talent"


static func _hof_reason(data: Dictionary, farm: Dictionary, id: String, earned: int) -> String:
	if hof_level_of(farm, id) >= hof_max(data, id):
		return "talent_full"
	if hof_spent(farm) < int(data["rules"]["hof"]["rows"][int(data["hof"][id]["row"]) - 1]):
		return "row_locked"
	return "" if earned > hof_spent(farm) else "no_points"


static func learn_hof(data: Dictionary, farm: Dictionary, id: String) -> Array:
	if hof_level_of(farm, id) == 0:
		farm["hof"].append({"id": id, "level": 0})
	for own: Dictionary in farm["hof"]:
		if own["id"] == id:
			own["level"] += 1
	for e: Dictionary in data["hof"][id]["effects"]:
		if e["on"] == "side_slots":
			for i: int in int(e["value"]):
				farm["side_places"].append("")
	return [{"key": "HOF_LEARNED", "args": {"name": "TRAIT_" + id.to_upper(), "n": hof_level_of(farm, id)}}]


## xp_next: bei wie viel XP insgesamt der nächste Punkt kommt, 0 = alle verdient.
static func hof_view(data: Dictionary, farm: Dictionary) -> Dictionary:
	var talents: Array = []
	var full: int = 0
	var earned: int = hof_points(data, farm)
	for id: String in data["hof"]:
		var t: Dictionary = data["hof"][id]
		var value: int = absi(int(t["effects"][0]["value"]))
		full += hof_max(data, id)
		talents.append({"id": id, "row": t["row"], "col": t["col"], "level": hof_level_of(farm, id), "max": hof_max(data, id), "reason": _hof_reason(data, farm, id, earned),
			"hint": {"key": "TRAIT_%s_HINT" % id.to_upper(), "args": {"n": value, "money": value}}})
	return {"xp": farm["hof_xp"], "points": maxi(0, earned - hof_spent(farm)), "xp_next": hof_xp_for(data, earned + 1) if earned < full else 0, "talents": talents}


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
