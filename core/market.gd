extends RefCounted
## Warenmarkt. Der Preisstand je Gut ist „level“ (10000 = üblicher Preis).

const FULL: int = 10000


static func impact(data: Dictionary, state: Dictionary, good: String) -> int:
	var g: Dictionary = data["goods"][good]
	return maxi(1, int(g["impact"]) * 4 / (state["farms"] as Array).size())


## Rechnet Stück für Stück, damit Aufteilen in viele kleine Käufe nie etwas bringt.
static func quote(data: Dictionary, state: Dictionary, good: String, qty: int, buying: bool, percent: int) -> Dictionary:
	var g: Dictionary = data["goods"][good]
	var level: int = state["market"][good]["level"]
	var step: int = impact(data, state, good)
	var bound: int = int(g["level_max"]) if buying else int(g["level_min"])
	var room: int = maxi(0, absi(bound - level) / step)
	var moving: int = mini(qty, room)
	var sign_: int = 1 if buying else -1
	var end_level: int = level + sign_ * step * moving
	var sum: int = moving * level + sign_ * step * (moving * (moving + 1) / 2) + (qty - moving) * end_level
	var raw: int = int(g["base"]) * sum * percent
	var divisor: int = FULL * 100
	var total: int = (raw + divisor - 1) / divisor if buying else raw / divisor
	return {"total": maxi(total, 1) if buying else total, "level": end_level}


static func percent(data: Dictionary, buying: bool, at_market: bool) -> int:
	var t: Dictionary = data["rules"]["trade"]
	if buying:
		return t["buy_market"] if at_market else t["buy_quick"]
	return t["sell_market"] if at_market else t["sell_quick"]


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
