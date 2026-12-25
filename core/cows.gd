extends RefCounted
## Kühe: Erzeugen, Wert, Blicke und das Jahr im Stall.
## Alter in Jahreszeiten, Milch in Kilo je Jahr, Gewicht in Kilo.

const Rng := preload("res://core/rng.gd")

const ASPECTS: Array[String] = ["age", "milk", "health", "temper"]


static func quirk_percent(data: Dictionary, cow: Dictionary, field: String) -> int:
	var p: int = 100
	for id: String in cow["quirks"]:
		p = p * int(data["quirks"][id][field]) / 100
	return p


static func age_milk_percent(data: Dictionary, age: int) -> int:
	var c: Dictionary = data["rules"]["cow"]
	if age < int(c["adult_age"]):
		return 0
	var years: int = age / 4
	return clampi(100 - maxi(0, years - int(c["milk_peak_years"])) * int(c["milk_drop_per_year"]), 10, 100)


static func is_adult(data: Dictionary, cow: Dictionary) -> bool:
	return int(cow["age"]) >= int(data["rules"]["cow"]["adult_age"])


## Wert in Pfennig bei üblichem Preisstand mal level. Dieselbe Formel gilt für Händler, Computerspieler und Wertung.
static func value(data: Dictionary, cow: Dictionary, level: int) -> int:
	var c: Dictionary = data["rules"]["cow"]
	var age: int = cow["age"]
	var adult: int = c["adult_age"]
	var years: int = age / 4
	var meat: int = int(cow["weight"]) * int(c["meat_per_10kg"]) / 10
	var horizon: int = clampi(int(c["useful_years"]) - years, 0, int(c["horizon_max"]))
	var milk: int = int(cow["milk"]) * horizon * int(c["milk_value_permille"]) / 1000
	if age < adult:
		milk = milk * (int(c["calf_value_percent"]) + (100 - int(c["calf_value_percent"])) * age / adult) / 100
	milk = milk * (90 + int(cow["temper"]) / 5) / 100
	milk = milk * quirk_percent(data, cow, "value_percent") / 100
	var total: int = (meat + milk) * (30 + int(cow["health"]) * 7 / 10) / 100
	return maxi(12, total * level / 10000)


## Was der Schlachter zahlt: nur Gewicht, aber eine kranke Kuh will auch der nicht zum vollen Preis.
static func quick_price(data: Dictionary, cow: Dictionary, level: int) -> int:
	return maxi(6, value(data, cow, level) * int(data["rules"]["trade"]["quick_cow_percent"]) / 100)


static func generate(data: Dictionary, state: Dictionary, age_lo: int, age_hi: int, quirk_load: int) -> Dictionary:
	var r: Array = state["rng"]
	var breed: Dictionary = data["breeds"][Rng.pick_weighted(r, data["breed_list"])["id"]]
	var cow: Dictionary = {
		"id": state["next_id"],
		"name": _free_name(data, state),
		"color": Rng.pick(r, breed["colors"]),
		"breed": breed["id"],
		"age": Rng.between(r, age_lo, age_hi),
		"weight": Rng.between(r, breed["weight"][0], breed["weight"][1]),
		"milk": Rng.between(r, breed["milk"][0], breed["milk"][1]),
		"health": Rng.between(r, breed["health"][0], breed["health"][1]),
		"temper": Rng.between(r, breed["temper"][0], breed["temper"][1]),
		"quirks": [],
	}
	state["next_id"] += 1
	cow["health"] = mini(cow["health"], health_cap(data, cow["age"]))
	for i: int in 2:
		if Rng.chance(r, quirk_load):
			var id: String = Rng.pick_weighted(r, data["quirk_list"])["id"]
			if not (cow["quirks"] as Array).has(id):
				cow["quirks"].append(id)
	return cow


## Gleiche Namen verwirren. Ist alles vergeben, bleibt es beim zuletzt gezogenen.
static func _free_name(data: Dictionary, state: Dictionary) -> String:
	var used: Dictionary = {}
	for farm: Dictionary in state["farms"]:
		for cow: Dictionary in farm["cows"]:
			used[cow["name"]] = true
	for offer: Dictionary in state["offers"]:
		used[offer["cow"]["name"]] = true
	var name: String = ""
	for i: int in 8:
		name = Rng.pick(state["rng"], data["names"]["cows"])
		if not used.has(name):
			break
	return name


static func newborn(data: Dictionary, state: Dictionary, mother: Dictionary) -> Dictionary:
	var r: Array = state["rng"]
	var calf: Dictionary = generate(data, state, 0, 0, data["rules"]["cow"]["calf_quirk_percent"])
	var breed: Dictionary = data["breeds"][mother["breed"]]
	calf["breed"] = mother["breed"]
	calf["color"] = mother["color"] if Rng.chance(r, 70) else Rng.pick(r, breed["colors"])
	calf["milk"] = clampi((int(mother["milk"]) * 2 + Rng.between(r, breed["milk"][0], breed["milk"][1])) / 3 + Rng.between(r, -20, 25), breed["milk"][0], breed["milk"][1])
	calf["weight"] = data["rules"]["cow"]["calf_weight"]
	calf["health"] = Rng.between(r, 70, 95)
	return own(calf, true)


## Ergänzt die Felder, die erst im eigenen Stall gebraucht werden.
static func own(cow: Dictionary, revealed: bool) -> Dictionary:
	cow["cared"] = false
	cow["calved"] = false
	cow["revealed"] = revealed
	cow["seen"] = {}
	cow["claims"] = {}
	return cow


static func health_cap(data: Dictionary, age: int) -> int:
	var c: Dictionary = data["rules"]["cow"]
	return clampi(100 - maxi(0, age / 4 - int(c["old_years"])) * int(c["old_health_drop"]), 10, 100)


static func care_days(data: Dictionary, cow: Dictionary) -> int:
	if not is_adult(data, cow):
		return 0
	var days: int = data["rules"]["work"]["care"]
	if cow["revealed"]:
		for id: String in cow["quirks"]:
			days += int(data["quirks"][id]["care_extra"])
	return days


static func hay_need(data: Dictionary, cow: Dictionary, hay_percent: int) -> int:
	var c: Dictionary = data["rules"]["cow"]
	var need: int = int(c["hay_adult"]) if is_adult(data, cow) else int(c["hay_calf"])
	return (need * hay_percent * quirk_percent(data, cow, "hay_percent") + 9999) / 10000


## Ein Blick: Die Spanne enthält immer den wahren Wert, mehrere Blicke engen sie ein.
static func look(data: Dictionary, state: Dictionary, cow: Dictionary, seen: Dictionary, aspect: String) -> void:
	var r: Array = state["rng"]
	var width: int = data["rules"]["look"][aspect]
	var truth: int = cow[aspect]
	var lo: int = maxi(0, truth - Rng.between(r, 0, width))
	var hi: int = lo + width
	if aspect == "health" or aspect == "temper":
		hi = mini(hi, 100)
	if seen.has(aspect):
		lo = maxi(lo, seen[aspect][0])
		hi = mini(hi, seen[aspect][1])
	seen[aspect] = [lo, hi]
	for id: String in cow["quirks"]:
		if data["quirks"][id]["hint"] == aspect and Rng.chance(r, data["quirks"][id]["find_percent"]):
			if not seen.has("quirks"):
				seen["quirks"] = []
			if not (seen["quirks"] as Array).has(id):
				seen["quirks"].append(id)


## Die Version des Verkäufers: je weniger ehrlich, desto schöner die Kuh.
static func claims(data: Dictionary, state: Dictionary, cow: Dictionary, honesty: int) -> Dictionary:
	var r: Array = state["rng"]
	var breed: Dictionary = data["breeds"][cow["breed"]]
	var best: Dictionary = {"age": 16, "milk": breed["milk"][1], "health": 95, "temper": 90}
	var out: Dictionary = {}
	for aspect: String in ASPECTS:
		var truth: int = cow[aspect]
		var lie: int = (int(best[aspect]) - truth) * (100 - honesty) * Rng.between(r, 40, 100) / 10000
		if (aspect == "age" and lie > 0) or (aspect != "age" and lie < 0):
			lie = 0
		out[aspect] = truth + lie
	out["quirks"] = []
	for id: String in cow["quirks"]:
		if Rng.chance(r, honesty / 2):
			out["quirks"].append(id)
	return out


## Die Kuh, wie sie laut Angaben wäre – nur dafür taugt der geforderte Preis als Hinweis.
static func as_claimed(cow: Dictionary, said: Dictionary) -> Dictionary:
	return {"age": said["age"], "milk": said["milk"], "health": said["health"], "temper": said["temper"], "weight": seen_weight(cow), "quirks": said["quirks"]}


## Gewicht schätzt jeder mit bloßem Auge, auf zehn Kilo.
static func seen_weight(cow: Dictionary) -> int:
	return (int(cow["weight"]) + 5) / 10 * 10
