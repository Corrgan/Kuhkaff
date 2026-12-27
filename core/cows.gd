extends RefCounted
## Kühe: Erzeugen, Wert, Blicke und das Jahr im Stall.
## Alter in Jahreszeiten, Milch in Kilo je Jahr, Gewicht in Kilo.

const Rng := preload("res://core/rng.gd")

const ASPECTS: Array[String] = ["age", "milk", "health", "temper"]
## Das steht an jeder angebotenen Kuh. Das Gemüt zeigt sich erst beim genauen Hinsehen.
const SHOWN: Array[String] = ["age", "milk", "health"]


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


## stable: Kühe desselben Hofs, die noch nicht im Zustand stehen, damit der Name dort nicht zweimal vorkommt.
static func generate(data: Dictionary, state: Dictionary, age_lo: int, age_hi: int, quirk_load: int, stable: Array = []) -> Dictionary:
	var r: Array = state["rng"]
	var breed: Dictionary = data["breeds"][Rng.pick_weighted(r, data["breed_list"])["id"]]
	var cow: Dictionary = {
		"id": state["next_id"],
		"name": _free_name(data, state, stable),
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


## Gleiche Namen verwirren. Sind im Dorf alle vergeben, soll der Name wenigstens in diesem Stall neu sein.
static func _free_name(data: Dictionary, state: Dictionary, stable: Array) -> String:
	var used: Dictionary = {}
	var here: Dictionary = {}
	for cow: Dictionary in stable:
		used[cow["name"]] = true
		here[cow["name"]] = true
	for farm: Dictionary in state["farms"]:
		for cow: Dictionary in farm["cows"]:
			used[cow["name"]] = true
	for offer: Dictionary in state["offers"]:
		used[offer["cow"]["name"]] = true
	var names: Array = data["names"]["cows"]
	for taken: Dictionary in [used, here]:
		var free: Array = names.filter(func(n: String) -> bool: return not taken.has(n))
		if not free.is_empty():
			return Rng.pick(state["rng"], free)
	return Rng.pick(state["rng"], names)


static func newborn(data: Dictionary, state: Dictionary, mother: Dictionary, stable: Array, best_bull: bool = false) -> Dictionary:
	var r: Array = state["rng"]
	var calf: Dictionary = generate(data, state, 0, 0, data["rules"]["cow"]["calf_quirk_percent"], stable)
	var breed: Dictionary = data["breeds"][mother["breed"]]
	calf["breed"] = mother["breed"]
	calf["color"] = mother["color"] if Rng.chance(r, 70) else Rng.pick(r, breed["colors"])
	calf["milk"] = clampi((int(mother["milk"]) * 2 + Rng.between(r, breed["milk"][0], breed["milk"][1])) / 3 + Rng.between(r, -20, 25), breed["milk"][0], breed["milk"][1])
	if best_bull:
		calf["milk"] = maxi(int(calf["milk"]), int(mother["milk"]))
	calf["weight"] = data["rules"]["cow"]["calf_weight"]
	calf["health"] = Rng.between(r, 70, 95)
	return own(calf, true)


## Ergänzt die Felder, die erst im eigenen Stall gebraucht werden.
## sale: {price, floor, told, seen}, solange sie anderen Höfen angeboten wird. info: was der Käufer beim Kauf wusste.
static func own(cow: Dictionary, revealed: bool) -> Dictionary:
	cow["cared"] = false
	cow["calved"] = false
	cow["revealed"] = revealed
	cow["sale"] = {}
	cow["info"] = {}
	# Höchster je bezahlter Preis. Nur was darüber liegt, ist beim nächsten Verkauf Gewinn für die XP.
	cow["cost"] = 0
	# Gemischt gefüttert: so viel Prozent mehr Milch bis zum nächsten Winterabschluss. Geht beim Verkauf unter Höfen mit.
	cow["well_fed"] = 0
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
## sharper = Prozent engere Spanne, finder = Prozentpunkte mehr beim Entdecken von Macken.
static func look(data: Dictionary, state: Dictionary, cow: Dictionary, seen: Dictionary, aspect: String, sharper: int = 0, finder: int = 0) -> void:
	var r: Array = state["rng"]
	var width: int = maxi(1, int(data["rules"]["look"][aspect]) * (100 - sharper) / 100)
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
		if data["quirks"][id]["hint"] == aspect and Rng.chance(r, int(data["quirks"][id]["find_percent"]) + finder):
			if not seen.has("quirks"):
				seen["quirks"] = []
			if not (seen["quirks"] as Array).has(id):
				seen["quirks"].append(id)


## Die Version des Verkäufers: je weniger ehrlich, desto schöner die Kuh. Geschönt wird nur, was in said steht.
static func claimed(data: Dictionary, state: Dictionary, cow: Dictionary, honesty: int, said: Array) -> Dictionary:
	var r: Array = state["rng"]
	var best: Dictionary = {"age": 16, "milk": data["breeds"][cow["breed"]]["milk"][1], "health": 95}
	var out: Dictionary = {"temper": cow["temper"], "weight": seen_weight(cow), "quirks": []}
	for aspect: String in SHOWN:
		var truth: int = cow[aspect]
		var lie: int = (int(best[aspect]) - truth) * (100 - honesty) * Rng.between(r, 40, 100) / 10000
		var nicer: bool = lie < 0 if aspect == "age" else lie > 0
		out[aspect] = truth + lie if said.has(aspect) and nicer else truth
	for id: String in cow["quirks"]:
		if Rng.chance(r, honesty / 2):
			out["quirks"].append(id)
	return out


## Gewicht schätzt jeder mit bloßem Auge, auf zehn Kilo.
static func seen_weight(cow: Dictionary) -> int:
	return (int(cow["weight"]) + 5) / 10 * 10
