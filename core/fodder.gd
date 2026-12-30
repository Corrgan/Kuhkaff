extends RefCounted
## Winterfutter. Ein Hof verteilt für den ganzen Stall, wie viel Prozent des Bedarfs aus Roggen und aus Hafer kommen, der
## Rest ist Heu. Gefüttert wird beim Winterabschluss, danach gibt es wieder nur Heu. Eine Rechnung für Abschluss, Sicht,
## Kontorist, Computerhöfe und Anzeige. Gezählt wird in Bund Heu, ein Scheffel sättigt wie rules.fodder.hay_per_grain Bund.

const Cows := preload("res://core/cows.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Talents := preload("res://core/talents.gd")
## Jahreszeiten wie in closing.gd. Nicht von dort geladen: closing.gd braucht diese Datei.
const AUTUMN: int = 2
const WINTER: int = 3


## Verteilt wird in Schritten von so viel Prozent.
const STEP: int = 10
## Zuerst gegessen wird Roggen, wie in core/reserve.gd.
const GRAINS: Array[String] = ["rye", "oats"]


static func only_hay() -> Dictionary:
	return {"rye": 0, "oats": 0}


## Der Rest ist Heu, darum sind es immer hundert Prozent.
static func hay_share(shares: Dictionary) -> int:
	return 100 - int(shares["rye"]) - int(shares["oats"])


# --- Bedarf ---------------------------------------------------------------------------------------

## Bedarf des Stalls in Bund Heu, nach dem Heusparer. cows aus dem Zustand oder aus der Sicht: Gerechnet wird nur mit
## bekannten Macken, sonst verriete der Bedarf den Vielfraß. Bekannt ist, was der Verkäufer zugab (er verschweigt, erfindet
## aber keine) oder was man vor dem Kauf selbst sah. percent = Futterbedarf im Winterwetter, hay_percent = Heusparer.
static func need(data: Dictionary, cows: Array, percent: int, hay_percent: int) -> int:
	var full: int = 0
	for cow: Dictionary in cows:
		var adult: bool = cow["adult"] if cow.has("adult") else Cows.is_adult(data, cow)
		full += Cows.hay_need(data, {"kind": cow.get("kind", Cows.COW), "age": Cows.species(data, cow)["adult_age"] if adult else 0, "quirks": _known(cow)}, percent)
	return full - (full * (100 - hay_percent) + 50) / 100


## Zugegeben und selbst gesehen zählt nur einmal.
static func _known(cow: Dictionary) -> Array:
	if cow["revealed"]:
		return cow["quirks"]
	var told: Array = cow["info"]["told"]
	return told + (cow["info"]["found"] as Array).filter(func(id: String) -> bool: return not told.has(id))


## Der Bedarf eines Hofs, soweit er ihn kennen kann. Vor dem Winter weiß keiner dessen Wetter.
static func farm_need(data: Dictionary, state: Dictionary, farm: Dictionary) -> int:
	var percent: int = data["weather_by_id"][state["weather"]]["feed_percent"] if int(state["round"]) % 4 == WINTER else 100
	return need(data, farm["cows"], percent, 100 + Talents.effect(data, farm, "hay_percent"))


## Was dafür jetzt im Lager liegen muss. Vor dem Füttern verdirbt an jedem Abschluss ein Teil, bis der Winter vorbei ist:
## im Winter einmal, im Herbst zweimal. Heu, das der Sommer erst bringt, verdirbt einmal weniger; die kleine Reserve bleibt.
static func store(amount: int, permille: int, season: int) -> int:
	for i: int in 4 - season:
		amount = Carpenter.before_spoil(amount, permille)
	return amount


# --- Aufteilen ------------------------------------------------------------------------------------

## Womit gefüttert wird: need_ Bund nach dem Heusparer, hay_have Bund und grain_have {Sorte: Scheffel} sind da. Heu springt
## ein, wenn Getreide fehlt. Getreide springt nie ein: Mehr als gewählt geht nicht in den Trog. want ist die gewählte Menge.
## mix ist der kleinere Anteil von Heu und Getreide, der wirklich im Trog war, 0 bis 50; hungert ein Tier, zählt er nicht.
static func plan(data: Dictionary, shares: Dictionary, need_: int, hay_have: int, grain_have: Dictionary) -> Dictionary:
	var worth: int = data["rules"]["fodder"]["hay_per_grain"]
	var out: Dictionary = {"want": {}, "grain": {}}
	var share: int = 0
	var asked: int = 0
	var fed: int = 0
	var served: int = 0
	for good: String in GRAINS:
		# Aufgerundet wird die Summe, nicht jede Sorte für sich.
		share += int(shares[good])
		var upto: int = (need_ * share + 100 * worth - 1) / (100 * worth)
		out["want"][good] = upto - asked
		out["grain"][good] = mini(upto - asked, grain_have[good])
		served += int(shares[good]) if out["grain"][good] == out["want"][good] else 0
		asked = upto
		fed += int(out["grain"][good])
	out["hay"] = mini(hay_have, maxi(0, need_ - fed * worth))
	out["full"] = int(out["hay"]) + fed * worth >= need_
	# Eine Sorte, die ganz da ist, zählt mit der gewählten Zahl. Fehlt eine, zählt das Gefressene, auf ganze Schritte
	# abgerundet, wenn das mehr ist.
	var part: int = share if fed == asked else maxi(served, fed * worth * 100 / need_ / STEP * STEP)
	out["mix"] = mini(part, 100 - part) if out["full"] and need_ > 0 else 0
	return out


## Dieselbe Aufteilung, wenn genug von allem da ist.
static func wanted(data: Dictionary, shares: Dictionary, need_: int) -> Dictionary:
	return plan(data, shares, need_, need_, {"rye": need_, "oats": need_})


## Der Bonus wächst mit der Mischung, bei Hälfte und Hälfte ist er voll. Mehr Milch in Prozent.
static func milk(data: Dictionary, mix: int) -> int:
	return int(data["rules"]["fodder"]["milk_percent"]) * mix / 50


## Gesundheit in Punkten von hundert.
static func health(data: Dictionary, mix: int) -> int:
	return int(data["rules"]["fodder"]["health"]) * mix / 50


## Was an Getreide da ist, wenn food Scheffel für die Küche weg sind. Erst die Leute, dann das Vieh.
static func after_meal(data: Dictionary, stock: Dictionary, food: int) -> Dictionary:
	var out: Dictionary = {}
	for good: String in data["rules"]["food"]["goods"]:
		var eaten: int = mini(food, stock[good])
		out[good] = int(stock[good]) - eaten
		food -= eaten
	return out


## Was davon im Trog landen könnte, wenn nichts dazukommt: Bis zum Winterabschluss verdirbt an jedem Abschluss ein Teil,
## und die Leute essen. permille und food_by_season wie in der Sicht.
static func grain_left(data: Dictionary, stock: Dictionary, permille: Dictionary, food_by_season: Array, season: int) -> Dictionary:
	var left: Dictionary = stock
	for s: int in range(season, WINTER + 1):
		var kept: Dictionary = {}
		for good: String in data["rules"]["food"]["goods"]:
			kept[good] = int(left[good]) - int(left[good]) * int(permille[good]) / 1000
		left = after_meal(data, kept, food_by_season[s])
	return left


## Wie viele Scheffel dieser Sorte jetzt noch her müssen, damit beim Füttern want da sind.
static func grain_lack(data: Dictionary, stock: Dictionary, permille: Dictionary, food_by_season: Array, season: int, good: String, want: int) -> int:
	# Verdirbt alles, hilft auch keine Menge.
	if want <= 0 or int(permille[good]) >= 1000:
		return maxi(0, want)
	var enough: Callable = func(more: int) -> bool:
		return int(grain_left(data, stock.merged({good: int(stock[good]) + more}, true), permille, food_by_season, season)[good]) >= want
	if enough.call(0):
		return 0
	var hi: int = 1
	while not enough.call(hi):
		hi *= 2
	# hi reicht, lo nicht: dazwischen liegt die kleinste Menge.
	var lo: int = hi / 2
	while hi - lo > 1:
		var mid: int = (lo + hi) / 2
		if enough.call(mid):
			hi = mid
		else:
			lo = mid
	return hi


# --- Wählen ---------------------------------------------------------------------------------------

static func check_season(season: int) -> String:
	return "" if season == AUTUMN or season == WINTER else "wrong_season"


static func check(farm: Dictionary, shares: Dictionary, season: int) -> String:
	if not fits(shares):
		return "bad_quantity"
	var reason: String = check_season(season)
	if reason != "":
		return reason
	return "already_done" if farm["fodder"] == shares else ""


static func fits(shares: Dictionary) -> bool:
	return GRAINS.all(func(good: String) -> bool: return int(shares[good]) >= 0 and int(shares[good]) <= 100 and int(shares[good]) % STEP == 0) and hay_share(shares) >= 0


## Je Roggenanteil eine Zeile mit den Grenzen für Hafer. Was schon gilt, steht nie an einer Grenze.
static func moves(farm: Dictionary) -> Array:
	var out: Array = []
	for rye: int in range(0, 101, STEP):
		var least: int = 0
		var most: int = 100 - rye
		if rye == int(farm["fodder"]["rye"]):
			least += STEP if int(farm["fodder"]["oats"]) == least else 0
			most -= STEP if int(farm["fodder"]["oats"]) == most else 0
		if least <= most:
			out.append({"type": "feed", "rye": rye, "oats_min": least, "oats_max": most})
	return out


static func choose(farm: Dictionary, shares: Dictionary) -> Array:
	farm["fodder"] = shares
	return [{"key": "FEED_SET_HAY", "args": {}} if hay_share(shares) == 100 else {"key": "FEED_SET", "args": {"hay": hay_share(shares), "rye": shares["rye"], "oats": shares["oats"]}}]


## Was eine Verteilung braucht und bringt, für die Sicht, die Regler und die Computerhöfe. me ist die Sicht des Hofs auf sich:
## stock, spoil_permille und food_by_season. need = was jetzt im Lager liegen müsste, lack = was davon fehlt; vor dem Herbst
## fehlt nichts, die Ernte kommt noch. eaten = Roggen, den die Leute vor dem Vieh noch essen, wenn es Roggen
## bekommt. want = so viel Korn soll beim Füttern in den Trog. milk und health gelten, wenn alles da ist, *_now mit dem, was heute im Lager liegt.
static func offer(data: Dictionary, me: Dictionary, need_: int, season: int, shares: Dictionary) -> Dictionary:
	var open: bool = check_season(season) == ""
	var spoil: Dictionary = me["spoil_permille"]
	var parts: Dictionary = wanted(data, shares, need_)
	var out: Dictionary = {"share": shares.merged({"hay": hay_share(shares)}), "need": {"hay": store(parts["hay"], spoil["hay"], season)}, "lack": {}}
	out["lack"]["hay"] = maxi(0, int(out["need"]["hay"]) - int(me["stock"]["hay"])) if open else 0
	# Erst der Roggen: Reicht er mit dem Zugekauften für die Leute, lassen sie den Hafer liegen.
	var stock: Dictionary = me["stock"]
	for good: String in GRAINS:
		var want: int = parts["want"][good]
		out["need"][good] = store(want, spoil[good], season)
		out["lack"][good] = grain_lack(data, stock, spoil, me["food_by_season"], season, good, want) if open else 0
		stock = stock.merged({good: int(stock[good]) + int(out["lack"][good])}, true)
	# Aus leerem Lager muss her, was Leute und Vieh zusammen brauchen.
	var rye: int = parts["want"]["rye"]
	out["eaten"] = maxi(0, grain_lack(data, {"rye": 0, "oats": 0}, spoil, me["food_by_season"], season, "rye", rye) - int(out["need"]["rye"])) if open else 0
	out["want"] = parts["want"]
	var now: int = parts["mix"]
	if open:
		var hay: int = me["stock"]["hay"]
		for s: int in range(season, WINTER + 1):
			hay -= hay * int(spoil["hay"]) / 1000
		now = plan(data, shares, need_, hay, grain_left(data, me["stock"], spoil, me["food_by_season"], season))["mix"]
	return out.merged({"milk": milk(data, parts["mix"]), "health": health(data, parts["mix"]), "milk_now": milk(data, now), "health_now": health(data, now)})


## Die geltende Verteilung. bundles ist der Bedarf des ganzen Stalls in Bund, soweit der Hof ihn kennt: damit rechnet offer weiter.
static func view(data: Dictionary, state: Dictionary, farm: Dictionary, me: Dictionary) -> Dictionary:
	var season: int = int(state["round"]) % 4
	var need_: int = farm_need(data, state, farm)
	return offer(data, me, need_, season, farm["fodder"]).merged({"reason": check_season(season), "bundles": need_})
