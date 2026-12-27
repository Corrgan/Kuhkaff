extends RefCounted
## Warenmarkt. Der Preisstand je Gut ist „level“ (10000 = üblicher Preis).
## Grundpreis und Druck gelten für „lot“ Stück: Beim Heu sind das 12 Bund, also ein Fuder, sonst ist es eins.

const FULL: int = 10000


static func impact(data: Dictionary, state: Dictionary, good: String) -> int:
	var g: Dictionary = data["goods"][good]
	return maxi(1, int(g["impact"]) * 4 / (state["farms"] as Array).size())


## Wert zum Preisstand level in Pfennig, ohne dass sich der Preis bewegt. Geteilt wird erst am Schluss.
static func worth(data: Dictionary, good: String, qty: int, level: int, percent_: int = 100) -> int:
	var g: Dictionary = data["goods"][good]
	return qty * int(g["base"]) * level * percent_ / (FULL * 100 * int(g["lot"]))


## Rechnet Stück für Stück, damit Aufteilen in viele kleine Käufe nie etwas bringt. Der Preisstand rückt aus demselben
## Grund aufgerundet. level liegt immer in den Grenzen der Ware.
static func quote(data: Dictionary, state: Dictionary, good: String, qty: int, buying: bool, percent: int) -> Dictionary:
	var g: Dictionary = data["goods"][good]
	var level: int = state["market"][good]["level"]
	var lot: int = g["lot"]
	var step: int = impact(data, state, good)
	var bound: int = int(g["level_max"]) if buying else int(g["level_min"])
	var room: int = absi(bound - level) * lot / step
	var moving: int = mini(qty, room)
	var sign_: int = 1 if buying else -1
	var end_level: int = clampi(level + sign_ * ((step * moving + lot - 1) / lot), g["level_min"], g["level_max"])
	var sum: int = lot * moving * level + sign_ * step * (moving * (moving + 1) / 2) + (qty - moving) * lot * end_level
	var raw: int = int(g["base"]) * sum * percent
	var divisor: int = FULL * 100 * lot * lot
	var total: int = (raw + divisor - 1) / divisor if buying else raw / divisor
	return {"total": maxi(total, 1) if buying else total, "level": end_level}


static func percent(data: Dictionary, buying: bool) -> int:
	return data["rules"]["trade"]["buy_percent" if buying else "sell_percent"]


static func push_cattle(data: Dictionary, state: Dictionary, direction: int) -> void:
	var g: Dictionary = data["goods"]["cattle"]
	var m: Dictionary = state["market"]["cattle"]
	m["level"] = clampi(int(m["level"]) + direction * impact(data, state, "cattle"), g["level_min"], g["level_max"])


## Rundenende: Jeder Preis rückt ein Stück auf den Zielwert der kommenden Jahreszeit zu.
static func recover(data: Dictionary, state: Dictionary, next_season: int) -> void:
	for good: String in data["goods"]:
		var g: Dictionary = data["goods"][good]
		var m: Dictionary = state["market"][good]
		var target: int = int(g["season"][next_season]) * 100
		target = target * int(g["harvest"][int(state["harvest_grade"])]) / 100
		target = target * int(m["shock"]) / 100
		var level: int = m["level"]
		level += (target - level) * int(g["recover"]) / 100
		m["level"] = clampi(level, g["level_min"], g["level_max"])
