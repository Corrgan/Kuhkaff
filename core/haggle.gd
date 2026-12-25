extends RefCounted
## Feilschen (Regel 6) als eigener Baustein.
## mode „buy“: Der Hof kauft, price ist die Forderung und fällt bis höchstens limit.
## mode „sell“: Der Hof verkauft, price ist das Angebot und steigt bis höchstens limit.
## limit und patience sind geheim. Alle Funktionen ändern nur die übergebene Verhandlung und den Zufallszustand.

const Rng := preload("res://core/rng.gd")

const OPEN: String = "open"
const AGREED: String = "agreed"
const LEFT: String = "left"
const REFUSED: String = "refused"


static func open(mode: String, farm: int, trader: int, cow: int, price: int, limit: int, patience: int) -> Dictionary:
	return {
		"mode": mode, "farm": farm, "trader": trader, "cow": cow,
		"price": price, "limit": limit, "patience": maxi(2, patience),
		"last_bid": 0, "named": [], "silences": 0, "called_back": false,
		"status": OPEN, "concealed": [],
	}


static func gap(n: Dictionary) -> int:
	return absi(int(n["price"]) - int(n["limit"]))


## Vier Stufen statt der genauen Geduld: 3 = bester Laune, 0 = nimmt schon den Hut.
static func mood(n: Dictionary) -> int:
	var p: int = n["patience"]
	return 0 if p <= 1 else 1 if p <= 3 else 2 if p <= 5 else 3


static func _shift(n: Dictionary, amount: int) -> void:
	if n["mode"] == "buy":
		n["price"] = maxi(maxi(int(n["limit"]), int(n["last_bid"])), int(n["price"]) - amount)
	else:
		var top: int = int(n["limit"])
		if int(n["last_bid"]) > 0:
			top = mini(top, n["last_bid"])
		n["price"] = maxi(int(n["price"]), mini(top, int(n["price"]) + amount))


static func _tire(n: Dictionary, cost: int) -> void:
	n["patience"] = int(n["patience"]) - cost
	if int(n["patience"]) <= 0:
		n["status"] = REFUSED


## Leerer Text = erlaubt.
static func check_bid(n: Dictionary, amount: int) -> String:
	if n["mode"] == "buy":
		if amount <= int(n["last_bid"]):
			return "bid_must_rise"
		if amount > int(n["price"]):
			return "bid_above_price"
	else:
		if int(n["last_bid"]) > 0 and amount >= int(n["last_bid"]):
			return "bid_must_fall"
		if amount < int(n["price"]):
			return "bid_below_offer"
	return ""


## Bieten. Liefert den Schlüssel dessen, was der Händler daraufhin tut.
static func bid(rules: Dictionary, kind: Dictionary, r: Array, n: Dictionary, amount: int) -> String:
	var buying: bool = n["mode"] == "buy"
	n["last_bid"] = amount
	if amount == int(n["price"]):
		n["status"] = AGREED
		return "HAGGLE_ACCEPT"
	var limit: int = n["limit"]
	if (buying and amount >= limit) or (not buying and amount <= limit):
		var closeness: int = 100 * absi(amount - limit) / maxi(1, gap(n))
		if Rng.chance(r, int(rules["accept_base"]) + (100 - int(rules["accept_base"])) * closeness / 100):
			n["price"] = amount
			n["status"] = AGREED
			return "HAGGLE_ACCEPT"
	var insult: bool = (buying and amount * 100 < limit * int(rules["insult_percent"])) \
		or (not buying and amount * int(rules["insult_percent"]) > limit * 100)
	if insult:
		_tire(n, 2)
		return "HAGGLE_INSULT"
	_shift(n, maxi(1, gap(n) * int(kind["concession"]) * Rng.between(r, 70, 130) / 10000))
	_tire(n, 1)
	if n["status"] == OPEN and int(n["price"]) == amount:
		n["status"] = AGREED
		return "HAGGLE_ACCEPT"
	return "HAGGLE_COUNTER"


## Meckern (beim Verkauf: Loben). justified sagt, ob es stimmt; das prüft der Kern am wahren Tier.
static func complain(kind: Dictionary, n: Dictionary, what: String, justified: bool) -> String:
	n["named"].append(what)
	if not justified:
		_tire(n, kind["wrong_cost"])
		return "HAGGLE_WRONG"
	var step: int = int(n["price"]) * int(kind["complain_percent"]) / 100
	# Wer den Mangel kennt, drückt auch die Schmerzgrenze – sonst lohnte sich Hinsehen kaum.
	if n["mode"] == "buy":
		n["limit"] = maxi(6, int(n["limit"]) - step / 2)
	else:
		n["limit"] = int(n["limit"]) + step / 2
	_shift(n, step)
	return "HAGGLE_RIGHT"


static func silence(rules: Dictionary, kind: Dictionary, r: Array, n: Dictionary) -> String:
	var p: int = int(kind["silence_percent"]) - int(n["silences"]) * int(rules["silence_fade"])
	n["silences"] += 1
	if Rng.chance(r, maxi(5, p)):
		_shift(n, maxi(1, gap(n) * int(kind["concession"]) / 100))
		return "HAGGLE_HM_YES"
	_tire(n, kind["silence_cost"])
	return "HAGGLE_HM_NO"


static func walk(rules: Dictionary, kind: Dictionary, r: Array, n: Dictionary) -> String:
	if n["status"] == OPEN and not n["called_back"] and Rng.chance(r, kind["callback_percent"]):
		n["called_back"] = true
		_shift(n, maxi(1, gap(n) * int(rules["callback_gap_percent"]) / 100))
		return "HAGGLE_CALLBACK"
	n["status"] = LEFT
	return "HAGGLE_GONE"
