extends "res://tests/case.gd"
## Land vom Lehnsherrn: Preis nach Vorrat und Gunst, Grenzen, Rückgabe, Mitgift, Notverkauf, alte Spielstände. Dazu der
## Handel unter Höfen: anbieten, bieten, übergeben, was geheim bleibt.
## Über allem: Kein Stück Land entsteht oder verschwindet, und jeder Pfennig ist erklärt.

const Words := preload("res://ui/words.gd")
const Match := preload("res://ui/match.gd")
const Tavern := preload("res://ui/pages/tavern.gd")
const Texts := preload("res://io/texts.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const LordPage := preload("res://ui/pages/lord.gd")
## Aus den ausgelieferten Paketen erzeugt: Nr. 4 im Winter mit offenen Bitten um Land, Nr. 5 im Frühling danach.
const NR4: String = "res://tests/faelle/nr4_winter.json"
const NR5: String = "res://tests/faelle/nr5_fruehling.json"


## Mehr braucht eine Seite hier nicht von der Oberfläche.
class Screen:
	var data: Dictionary


func _farm(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


func _buy(game: Game, kind: String) -> Dictionary:
	return {"farm": game.current_farm(), "type": "buy_land", "kind": kind}


## Alle Stücke einer Sorte: bei den Höfen und beim Lehnsherrn.
func _all(game: Game, kind: String) -> int:
	return game.state["farms"].reduce(func(n: int, f: Dictionary) -> int: return n + (f[Land.KINDS[kind]] as Array).size(), int(game.state["land"][kind]["free"]))


func _keys(game: Game, list: String, to: int) -> Array:
	return game.state[list].filter(func(e: Dictionary) -> bool: return int(e["to"]) == to).map(func(e: Dictionary) -> String: return e["key"])


func test_price_follows_pool_and_favor() -> void:
	var game: Game = new_game()
	same(game.state["land"], {"field": {"free": 8, "total": 8, "mark": 8}, "meadow": {"free": 4, "total": 4, "mark": 4}}, "Vorrat für 4 Höfe")
	var farm: Dictionary = _farm(game)
	# mark, Gunst, Preis. mark über total kommt vor, wenn ein Hof mehr zurückgibt, als je verkauft wurde.
	for row: Array in [[8, 50, 360], [8, 0, 360], [8, 75, 315], [8, 100, 270], [4, 50, 540], [4, 100, 405], [1, 50, 675], [0, 50, 720], [0, 100, 540], [12, 50, 360]]:
		game.state["land"]["field"]["mark"] = row[0]
		farm["favor"] = row[1]
		same(Land.price(game.data, game.state, farm, "field"), row[2], "%d frei, Gunst %d" % [row[0], row[1]])
	game.state["land"]["field"]["mark"] = 4
	farm["favor"] = 100
	var seen: Dictionary = game.view(game.current_farm())["land"]["field"]
	same([seen["price"], seen["full_price"], seen["free"], seen["total"], seen["reason"]], [405, 540, 8, 8, "land_closed"], "so steht es in der Sicht")


func _winter() -> Game:
	var game: Game = new_game()
	to_season(game, Closing.WINTER)
	return game


func test_buying_works_at_once() -> void:
	var game: Game = _winter()
	var i: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	farm["money"] = 1000
	farm["favor"] = 60
	var had: int = farm["fields"].size()
	same(accept(game, _buy(game, "field")), [{"key": "LAND_BOUGHT", "args": {"kind": "LAND_FIELD", "money": 342}}], "Meldung")
	same([farm["money"], farm["favor"], farm["fields"].size(), game.state["land"]["field"]["free"]], [658, 60, had + 1, 7], "Geld weg, Gunst bleibt, Feld da")
	same(farm["fields"][-1], Land.new_field(game.data["rules"]["start"]["soil"]).merged({"id": 33}, true), "leeres Feld mit eigener Nummer: 32 Stücke gab es schon")
	same([farm["stats"]["land_bought"], farm["stats"]["land_spent"]], [1, 342], "gezählt")
	same(game.state["sales"].filter(func(e: Dictionary) -> bool: return e["key"] == "NEWS_LAND_BOUGHT"), [{"to": -1, "key": "NEWS_LAND_BOUGHT", "args": {"farm": farm["name"], "kind": "LAND_FIELD"}}], "alle erfahren es, ohne den Preis")
	# Wer später in derselben Runde dran ist, zahlt trotzdem nicht mehr.
	end_turns(game, 1)
	_farm(game)["favor"] = 60
	_farm(game)["money"] = 1000
	same(game.view(game.current_farm())["land"]["field"]["price"], 342, "gleicher Preis bis zum Abschluss")
	accept(game, _buy(game, "meadow"))
	same([_farm(game)["meadows"][-1], game.state["land"]["meadow"]["free"]], [{"id": 34, "sale": {}, "mowed": false}, 3], "eine Wiese")
	end_turns(game, 3)
	same(Land.full_price(game.data, game.state, "field"), 405, "danach teurer: eins von acht ist weg")


## Land wechselt nur im Winter den Hof, Acker und Wiese gleich. Preis und Rest stehen trotzdem immer da.
func test_only_in_winter() -> void:
	for season: int in 4:
		for kind: String in Land.KINDS:
			var game: Game = new_game()
			to_season(game, season)
			_farm(game)["money"] = 5000
			_farm(game)["favor"] = 50
			var offer: Dictionary = game.view(game.current_farm())["land"][kind]
			same([offer["price"], offer["free"]], [360, 8 if kind == "field" else 4], "sichtbar in Jahreszeit %d: %s" % [season, kind])
			same(offer["reason"], "" if season == Closing.WINTER else "land_closed", "Grund in Jahreszeit %d: %s" % [season, kind])
			if season == Closing.WINTER:
				accept(game, _buy(game, kind))
			else:
				refuse(game, _buy(game, kind), "land_closed")


func test_refusals() -> void:
	var game: Game = _winter()
	var farm: Dictionary = _farm(game)
	refuse(game, _buy(game, "swamp"), "move_shape")
	farm["money"] = int(game.view(game.current_farm())["land"]["field"]["price"]) - 1
	refuse(game, _buy(game, "field"), "no_money")
	farm["money"] += 1
	accept(game, _buy(game, "field"))
	farm["money"] = 5000
	refuse(game, _buy(game, "meadow"), "land_limit")
	var full: Game = _winter()
	_farm(full)["money"] = 5000
	while _farm(full)["meadows"].size() < int(full.data["rules"]["land"]["meadow"]["max"]):
		_farm(full)["meadows"].append({"mowed": false})
	refuse(full, _buy(full, "meadow"), "farm_full")
	accept(full, _buy(full, "field"))
	var out: Game = _winter()
	_farm(out)["money"] = 5000
	out.state["land"]["field"]["free"] = 0
	refuse(out, _buy(out, "field"), "lord_sold_out")
	accept(out, _buy(out, "meadow"))


## Ein Stück je Winter, im nächsten wieder eins.
func test_one_plot_each_winter() -> void:
	var game: Game = _winter()
	var i: int = game.current_farm()
	var had: int = _farm(game)["fields"].size()
	for year: int in 2:
		while Closing.season(game.state) != Closing.WINTER or game.current_farm() != i:
			end_turns(game, 1)
		_farm(game)["money"] = 5000
		accept(game, _buy(game, "field"))
		_farm(game)["money"] = 5000
		refuse(game, _buy(game, "field"), "land_limit")
		# Genug zu essen und Geld für ein Jahr, sonst fällt der Hof.
		_farm(game)["stock"]["rye"] = 500
		end_turns(game, 1)
	same(game.state["farms"][i]["fields"].size(), had + 2, "zwei Winter, zwei Stück")


func test_fallen_farm_gives_its_land_back() -> void:
	var game: Game = new_game()
	var i: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	Land.give(game.data, game.state, farm, "field")
	var before: Array = [_all(game, "field"), _all(game, "meadow")]
	farm["bust"] = 2
	farm["cows"] = []
	farm["money"] = 0
	farm["hands"] = 50
	for good: String in farm["stock"]:
		farm["stock"][good] = 0
	Closing.close_round(game.data, game.state)
	ok(not farm["alive"], "der Hof ist gefallen")
	same([farm["fields"], farm["meadows"]], [[], []], "ohne Land")
	# Das gekaufte Stück ging schon beim Notverkauf zurück.
	same([game.state["land"]["field"]["free"], game.state["land"]["meadow"]["free"]], [14, 6], "alles beim Lehnsherrn, mehr als am Anfang")
	same([_all(game, "field"), _all(game, "meadow")], before, "kein Stück verloren")
	same(game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "NEWS_LAND_BACK"),
		[{"to": -1, "key": "NEWS_LAND_BACK", "args": {"farm": farm["name"], "fields": 6, "meadows": 2}}], "alle erfahren es")
	Closing.start_round(game.data, game.state)
	same(Land.full_price(game.data, game.state, "field"), 360, "wieder zum Grundpreis")
	same(i, game.state["farms"].find(farm), "derselbe Hof")


## Der Acker als Mitgift kommt aus dem Vorrat. Ist keiner da oder der Hof voll, gibt es seinen Preis, und das steht vorher dran.
func test_dowry_comes_from_the_pool() -> void:
	for case: String in ["free", "sold_out", "full"]:
		var data: Dictionary = epoch()
		data["rules"]["family"]["chance_min"] = 100
		data["rules"]["family"]["chance_max"] = 100
		var game: Game = new_game(2, 4, "human", data)
		var i: int = game.current_farm()
		var farm: Dictionary = _farm(game)
		farm["suitors"][0]["kind"] = "acre"
		if case == "sold_out":
			game.state["land"]["field"]["free"] = 0
		while case == "full" and farm["fields"].size() < 14:
			farm["fields"].append(Land.new_field(60))
		var gets_land: bool = case == "free"
		var acre: Dictionary = data["suitors"]["acre"]
		var want: Dictionary = {"money": int(acre["money"]) + (0 if gets_land else 360), "cows": acre["cows"], "calves": acre["calves"], "fields": 1 if gets_land else 0, "days": acre["days"]}
		same(game.view(i)["me"]["family"]["suitors"][0]["dowry"], want, "Anzeige: " + case)
		same(Tavern._brings(game.view(i)["me"]["family"]["suitors"][0]), Texts.say("SUITOR_ACRE" if gets_land else "SUITOR_ACRE_PAID"), "Satz dazu: " + case)
		var before: Array = [int(farm["money"]), farm["fields"].size(), _all(game, "field")]
		accept(game, {"farm": i, "type": "propose", "suitor": farm["suitors"][0]["id"], "present": false, "dance": false, "brag": false})
		same([int(farm["money"]) - before[0], farm["fields"].size() - before[1]], [want["money"], want["fields"]], "bekommen: " + case)
		same([_all(game, "field"), farm["land_year"]], [before[2], 0], "aus dem Vorrat, zählt nicht als Kauf: " + case)


## Erst die Kühe über dem Anfang, dann Wiesen, dann Äcker, und nur, bis die Schulden gedeckt sind.
func test_forced_sale_takes_bought_land() -> void:
	# Schulden, Wiesen und Äcker danach, Geld danach. Ein Stück bringt 60 % von 360 = 216.
	for row: Array in [[-1, 2, 8, 215], [-216, 2, 8, 0], [-217, 2, 7, 215], [-700, 2, 6, -52]]:
		var game: Game = new_game()
		var i: int = game.current_farm()
		var farm: Dictionary = _farm(game)
		for kind: String in ["meadow", "field", "field"]:
			Land.give(game.data, game.state, farm, kind)
		farm["fields"][-1]["soil"] = 11
		var before: Array = [_all(game, "field"), _all(game, "meadow")]
		farm["money"] = row[0]
		Closing._force_sale(game.data, game.state, i, farm)
		same([farm["meadows"].size(), farm["fields"].size(), farm["money"]], row.slice(1), "bei %d Pf" % row[0])
		same([_all(game, "field"), _all(game, "meadow")], before, "das Land ist wieder beim Lehnsherrn")
		var n: int = 11 - farm["meadows"].size() - farm["fields"].size()
		same(game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_LAND_FORCED"), [{"to": i, "key": "CLOSE_LAND_FORCED", "args": {"n": n, "money": n * 216}}], "Meldung")
		var bill: Array = Words.money_bill({"before": {"money": row[0]}, "after": {"money": farm["money"]}, "lines": game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_LAND_FORCED")}, farm["name"])
		ok(bill.has(["UI_BILL_EMERGENCY", n * 216, false]) and not bill.any(func(r: Array) -> bool: return r[0] == "UI_BILL_REST"), "auch in der Abrechnung: %s" % [bill])
		# Kam im selben Winter ein Käufer, war sein Geld schon vor dem Abschluss da: „Vorher“ enthält es, die Rechnung geht auf.
		bill = Words.money_bill({"before": {"money": row[0]}, "after": {"money": farm["money"]}, "lines": game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_LAND_FORCED") + [{"key": "CLOSE_LAND_SOLD", "args": {"kind": "LAND_FIELD", "other": "x", "money": 372}}]}, farm["name"])
		ok(not bill.any(func(r: Array) -> bool: return r[0] in ["UI_BILL_INCOME", "UI_BILL_REST"]), "verkauftes Land zählt nicht doppelt: %s" % [bill])
		if row[2] == 7:
			ok(farm["fields"].all(func(f: Dictionary) -> bool: return int(f["soil"]) != 11), "das letzte Feld geht zuerst, die Nummern davor bleiben")
	var rich: Game = new_game()
	Land.give(rich.data, rich.state, _farm(rich), "field")
	_farm(rich)["cows"].append(_farm(rich)["cows"][0].duplicate(true))
	_farm(rich)["money"] = -1
	Closing._force_sale(rich.data, rich.state, rich.current_farm(), _farm(rich))
	same([_farm(rich)["cows"].size(), _farm(rich)["fields"].size()], [int(rich.data["species"]["cow"]["start"]), 7], "die Kuh geht vor dem Land")


## Fällt ein Feld weg, säen Kinder und Anzeige nur, was noch da ist.
func test_nobody_sows_a_lost_field() -> void:
	var game: Game = new_game()
	var i: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	Land.give(game.data, game.state, farm, "field")
	farm["money"] = -1
	Closing._force_sale(game.data, game.state, i, farm)
	farm["money"] = 5000
	var view: Dictionary = game.view(i)
	same(view["me"]["sow_now"], [2, 3], "gesät wird wie am Anfang")
	same(Words.sowing(game.data, view)["empty"], 2, "und so steht es da")


## Speichern mitten in der Runde: Danach geht es genauso weiter.
func test_save_and_go_on() -> void:
	var game: Game = _winter()
	_farm(game)["money"] = 5000
	accept(game, _buy(game, "field"))
	end_turns(game, 1)
	var got: Dictionary = Game.from_json(epoch(), game.to_json())
	ok(got["ok"], "lädt: %s" % got["reason"])
	for g: Game in [game, got["game"]]:
		_farm(g)["money"] = 5000
		accept(g, _buy(g, "meadow"))
		end_turns(g, 7)
	same(got["game"].state_hash(), game.state_hash(), "gleicher Stand")
	var broken: Dictionary = game.state.duplicate(true)
	broken["land"]["field"]["free"] = -1
	same(Game.from_json(epoch(), Canon.to_text(broken))["reason"], "save_broken", "weniger als nichts gibt es nicht")


## Computerhöfe kaufen im Winter ihre Lieblingssorte, ist sie aus, die andere. Fälliges, Rücklage und der Zins fürs neue
## Stück bleiben liegen, und mehr Äcker, als die Leute schaffen, nimmt keiner.
func test_computer_farms_buy_with_care() -> void:
	var game: Game = _winter()
	var i: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	var ai := RuleAi.new(game.data, game.data["characters"]["kuhnaerrin"].duplicate(true))
	ai.character["land"] = "field"
	var wants: Callable = func() -> Array:
		return ai._plans_land(game.view(i)).filter(func(p: Dictionary) -> bool: return p["id"] == "buy_land").map(func(p: Dictionary) -> String: return p["moves"][0]["kind"])
	var need: int = int(game.view(i)["land"]["field"]["price"]) + ai._dues(game.view(i)) + int(ai.character["reserve"]) / 2 + 90
	farm["money"] = need - 1
	same(wants.call(), [], "ein Pfennig zu wenig")
	farm["money"] = need
	same(wants.call(), ["field"], "genug Geld")
	farm["money"] = 5000
	game.state["land"]["field"]["free"] = 0
	same(wants.call(), ["meadow"], "Äcker aus, also eine Wiese")
	game.state["land"]["field"]["free"] = 8
	while farm["fields"].size() < 9:
		farm["fields"].append(Land.new_field(50))
	same(wants.call(), [], "neun Äcker sind ohne Knecht genug")
	farm["hands"] = 1
	same(wants.call(), ["field"], "mit Knecht geht mehr")
	end_turns(game, 4)
	same([Closing.season(game.state), wants.call()], [Closing.SPRING, []], "im Frühling nicht")


# --- Handel unter Höfen ---------------------------------------------------------------------------

## Winter. Der erste Hof bietet ein Stück an, der zweite ist dran und hat genug Geld. what kommt auf das Stück.
func _for_sale(kind: String = "field", price: int = 400, floor_: int = 300, what: Dictionary = {}) -> Game:
	var game: Game = _winter()
	var plot: Dictionary = _farm(game)[Land.KINDS[kind]][1]
	plot.merge(what, true)
	accept(game, {"farm": game.current_farm(), "type": "list_land", "plot": plot["id"], "price": price, "floor": floor_})
	end_turns(game, 1)
	_farm(game)["money"] = 5000
	return game


func _deal(game: Game, type: String, amount: int = -1) -> Dictionary:
	var move: Dictionary = {"farm": game.current_farm(), "type": type, "plot": game.view(game.current_farm())["land"]["offers"][0]["plot"]}
	return move if amount < 0 else move.merged({"amount": amount})


## Alles auf dem Stück geht mit, das Geld geht zum Verkäufer, und beide erfahren es.
func test_plot_changes_hands() -> void:
	for kind: String in Land.KINDS:
		var game: Game = _for_sale(kind, 400, 300, {"crop": "rye", "soil": 71, "manured": true, "streak": 2, "plan": "oats"} if kind == "field" else {})
		var list: String = Land.KINDS[kind]
		var seller: Dictionary = game.state["farms"][game.state["order"][0]]
		var buyer: Dictionary = _farm(game)
		var plot: Dictionary = seller[list][1].duplicate(true)
		var had: Array = [int(seller["money"]), seller[list].size(), buyer[list].size(), _all(game, kind), int(game.state["land"][kind]["free"])]
		var offer: Dictionary = game.view(game.current_farm())["land"]["offers"][0]
		same(offer, {"plot": plot["id"], "owner": game.state["order"][0], "kind": kind, "price": 400, "soil": plot.get("soil", 0), "crop": plot.get("crop", ""), "manured": plot.get("manured", false), "reason": "", "bid_done": false},
			"das sieht der Käufer vorher")
		var name: String = "LAND_" + kind.to_upper()
		same(accept(game, _deal(game, "take_land")), [{"key": "LAND_TRADED", "args": {"kind": name, "seller": seller["name"], "money": 400}}], "Meldung")
		same([int(seller["money"]), buyer["money"]], [had[0] + 400, 4600], "Geld")
		same([seller[list].size(), buyer[list].size(), _all(game, kind), game.state["land"][kind]["free"]], [had[1] - 1, had[2] + 1, had[3], had[4]], "Land")
		plot["sale"] = {}
		if kind == "field":
			plot["plan"] = ""
		same(buyer[list][-1], plot, "Saat, Mist und Güte gehen mit, der Plan des Verkäufers nicht")
		same([buyer["stats"]["land_bought"], buyer["stats"]["land_spent"], seller["stats"]["land_sold"], seller["stats"]["land_earned"], buyer["land_year"], seller["land_year"]], [1, 400, 1, 400, 1, 0], "gezählt")
		same([seller["memory"][game.current_farm()], buyer["memory"][game.state["order"][0]]], [4, 4], "beide denken besser voneinander")
		same(_keys(game, "sales", game.state["order"][0]), ["CLOSE_LAND_SOLD"], "der Verkäufer erfährt es mit Preis")
		var news: Array = game.state["sales"].filter(func(e: Dictionary) -> bool: return e["key"] == "NEWS_LAND_TRADED")
		same(news, [{"to": -1, "not": game.state["order"][0], "key": "NEWS_LAND_TRADED", "args": {"farm": buyer["name"], "other": seller["name"], "kind": name}}], "alle anderen ohne")
		# Lehnsherr und Nachbarn zählen zusammen.
		refuse(game, _buy(game, "meadow"), "land_limit")
		var i: int = game.state["order"][0]
		end_turns(game, 3)
		var lines: Array = game.view(i)["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_LAND_SOLD")
		same(lines, [{"key": "CLOSE_LAND_SOLD", "args": {"kind": name, "other": buyer["name"], "money": 400}}], "im Bericht des Verkäufers")
		# Der Handel steht für jeden genau einmal im Abschluss.
		for farm: int in (game.state["farms"] as Array).size():
			var told: Array = game.view(farm)["report"].filter(func(e: Dictionary) -> bool: return e["key"] in ["CLOSE_LAND_SOLD", "NEWS_LAND_TRADED"]).map(func(e: Dictionary) -> String: return e["key"])
			same(told, ["CLOSE_LAND_SOLD" if farm == i else "NEWS_LAND_TRADED"], "Hof %d" % farm)


## Vorgeschlagen wird nie ein Gebot, das den Nachbarn kränken kann, auch wenn er nicht unter seinen Preis geht.
func test_suggested_bid_never_insults() -> void:
	# 75 % von 400 sind 300, in Schritten von 12 also 300. 75 % von 410 sind 307,5, also 312.
	for row: Array in [[400, 5000, 312, 300], [400, 300, 300, 300], [410, 312, 312, 312], [410, 311, 0, 312], [400, 299, 0, 300], [400, 0, 0, 300]]:
		var game: Game = _for_sale("field", row[0], row[0])
		_farm(game)["money"] = row[1]
		var v: Dictionary = game.view(game.current_farm())
		var screen := Screen.new()
		screen.data = game.data
		var bid: Dictionary = LordPage._offer(v["land"]["offers"][0], screen, v)["second"]
		var label: String = "Preis %d, Kasse %d" % [row[0], row[1]]
		if row[2] == 0:
			same(bid["reason"], Texts.say("UI_LAND_BID_SHORT", {"money_text": Texts.money(row[3], "SHORT")}), label)
			continue
		same([bid["reason"], bid["count"]["start"]], ["", row[2]], label)
		ok(accept(game, _deal(game, "bid_land", bid["count"]["start"]))[0]["key"] != "LAND_BID_INSULT", label + ": nicht beleidigt")


func test_bids_on_land() -> void:
	# Gebot, Antwort. 75 % von 300 sind 225.
	for row: Array in [[399, "LAND_TRADED"], [300, "LAND_TRADED"], [299, "LAND_BID_NO"], [225, "LAND_BID_NO"], [224, "LAND_BID_INSULT"], [1, "LAND_BID_INSULT"]]:
		var game: Game = _for_sale()
		var seller: Dictionary = game.state["farms"][game.state["order"][0]]
		var had: int = seller["money"]
		same(accept(game, _deal(game, "bid_land", row[0]))[0]["key"], row[1], "Gebot %d" % row[0])
		var sold: bool = row[1] == "LAND_TRADED"
		same([_farm(game)["money"], int(seller["money"]) - had], [5000 - row[0], row[0]] if sold else [5000, 0], "Geld bei %d" % row[0])
		if sold:
			continue
		var insulted: bool = row[1] == "LAND_BID_INSULT"
		var memory: int = seller["memory"][game.current_farm()]
		same(memory, -int(game.data["rules"]["cow_trade"]["insult_memory"]) if insulted else 0, "das merkt er sich bei %d" % row[0])
		var offer: Dictionary = game.view(game.current_farm())["land"]["offers"][0]
		same([offer["bid_done"], offer["reason"]], [true, "seller_done" if insulted else ""], "so steht es da")
		refuse(game, _deal(game, "bid_land", 350), "seller_done" if insulted else "already_bid")
		if insulted:
			refuse(game, _deal(game, "take_land"), "seller_done")
		else:
			accept(copy_of(game), _deal(game, "take_land"))
		# In der nächsten Runde darf man wieder, nur ist dann kein Winter mehr.
		end_turns(game, 4)
		ok(game.state["farms"].all(func(f: Dictionary) -> bool: return f["land_bids"].is_empty() and f["land_blocked"].is_empty()), "neue Runde, neues Gebot")


## Anbieten und Zurückziehen gehen das ganze Jahr, gekauft wird nur im Winter.
func test_listing_all_year_buying_in_winter() -> void:
	for season: int in 4:
		for kind: String in Land.KINDS:
			var game: Game = new_game()
			to_season(game, season)
			var i: int = game.current_farm()
			var plot: Dictionary = _farm(game)[Land.KINDS[kind]][0]
			same(accept(game, {"farm": i, "type": "list_land", "plot": plot["id"], "price": 500, "floor": 180})[0]["key"], "LAND_LISTED", "anbieten in Jahreszeit %d: %s" % [season, kind])
			same(game.view(i)["me"][Land.KINDS[kind]][0]["sale"], {"price": 500, "floor": 180}, "der Verkäufer sieht beide Preise")
			same(game.view(i)["land"]["offers"], [], "das eigene Angebot steht nicht unter denen der Nachbarn")
			end_turns(game, 1)
			_farm(game)["money"] = 5000
			var winter: bool = season == Closing.WINTER
			same(game.view(game.current_farm())["land"]["offers"][0]["reason"], "" if winter else "land_closed", "Nachbar in Jahreszeit %d: %s" % [season, kind])
			if not winter:
				refuse(game, _deal(game, "take_land"), "land_closed")
				refuse(game, _deal(game, "bid_land", 400), "land_closed")
			while game.current_farm() != i:
				end_turns(game, 1)
			same(accept(game, {"farm": i, "type": "unlist_land", "plot": plot["id"]})[0]["key"], "LAND_UNLISTED", "zurückziehen")
			end_turns(game, 1)
			same(game.view(game.current_farm())["land"]["offers"], [], "dann ist es weg")


func test_listing_refusals() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _farm(game)
	var id: int = farm["fields"][0]["id"]
	var other: int = game.state["farms"][game.state["order"][1]]["fields"][0]["id"]
	var most: int = game.data["rules"]["cow_trade"]["price_max"]
	# Stück, Preis, Mindestpreis, Grund.
	for row: Array in [[other, 400, 400, "no_such_plot"], [9999, 400, 400, "no_such_plot"], [id, 179, 179, "price_too_low"], [id, 400, 179, "price_too_low"], [id, 400, -5, "price_too_low"],
			[id, most + 1, 400, "bad_quantity"], [id, 400, 401, "floor_above_price"], [id, 180, 180, ""], [id, most, most, ""]]:
		var move: Dictionary = {"farm": game.current_farm(), "type": "list_land", "plot": row[0], "price": row[1], "floor": row[2]}
		if row[3] == "":
			accept(copy_of(game), move)
		else:
			refuse(game, move, row[3])
	refuse(game, {"farm": game.current_farm(), "type": "unlist_land", "plot": id}, "not_listed")
	refuse(game, {"farm": game.current_farm(), "type": "unlist_land", "plot": other}, "no_such_plot")
	farm["fields"] = farm["fields"].slice(0, 1)
	refuse(game, {"farm": game.current_farm(), "type": "list_land", "plot": id, "price": 400, "floor": 400}, "last_field")
	farm["meadows"] = farm["meadows"].slice(0, 1)
	accept(game, {"farm": game.current_farm(), "type": "list_land", "plot": farm["meadows"][0]["id"], "price": 400, "floor": 400})


func test_buying_from_a_neighbour_refusals() -> void:
	var game: Game = _for_sale()
	refuse(game, {"farm": game.current_farm(), "type": "take_land", "plot": 9999}, "no_such_plot")
	refuse(game, {"farm": game.current_farm(), "type": "take_land", "plot": _farm(game)["fields"][0]["id"]}, "no_such_plot")
	refuse(game, _deal(game, "bid_land", 0), "bad_quantity")
	refuse(game, _deal(game, "bid_land", 400), "bid_above_price")
	_farm(game)["money"] = 399
	same(game.view(game.current_farm())["land"]["offers"][0]["reason"], "no_money", "zu teuer")
	refuse(game, _deal(game, "take_land"), "no_money")
	_farm(game)["money"] = 298
	refuse(game, _deal(game, "bid_land", 299), "no_money")
	_farm(game)["money"] = 5000
	var full: Game = copy_of(game)
	while _farm(full)["fields"].size() < 14:
		Land.add(full.data, full.state, _farm(full), "field")
	refuse(full, _deal(full, "take_land"), "farm_full")
	var last: Game = copy_of(game)
	var seller: Dictionary = last.state["farms"][last.state["order"][0]]
	seller["fields"] = [seller["fields"][1]]
	refuse(last, _deal(last, "take_land"), "last_field")
	refuse(last, _deal(last, "bid_land", 350), "last_field")
	accept(game, _buy(game, "meadow"))
	refuse(game, _deal(game, "take_land"), "land_limit")


## Weder als Feld noch als Zahl, weder in der Sicht noch in Meldungen oder erlaubten Zügen.
func test_lowest_price_of_land_stays_secret() -> void:
	var game: Game = _for_sale("field", 60000, 54321)
	var me: int = game.current_farm()
	_farm(game)["money"] = 60000
	for i: int in 4:
		if i != int(game.state["order"][0]):
			ok(not Canon.to_text(game.view(i)).contains("54321") and not Canon.to_text(game.view(i)["land"]).contains("floor"), "Sicht von Hof %d" % i)
	ok(not Canon.to_text(game.legal_moves(me)).contains("54321"), "erlaubte Züge")
	for amount: int in [54320, 3]:
		var twin: Game = copy_of(game)
		ok(not Canon.to_text(accept(twin, _deal(twin, "bid_land", amount))).contains("54321"), "Antwort auf %d" % amount)
	var other: Game = copy_of(game)
	other.state["farms"][game.state["order"][0]]["fields"][1]["sale"]["floor"] = 180
	for i: int in 4:
		if i != int(game.state["order"][0]):
			same(Canon.to_text(other.view(i)), Canon.to_text(game.view(i)), "Sicht von Hof %d hängt nicht am niedrigsten Preis" % i)


## Notverkauf und Untergang nehmen ein angebotenes Stück mit. Aus dem Vorrat kommt es ohne Schild zurück.
func test_lost_plots_are_no_longer_for_sale() -> void:
	var game: Game = new_game()
	var i: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	Land.give(game.data, game.state, farm, "field")
	var id: int = farm["fields"][-1]["id"]
	accept(game, {"farm": i, "type": "list_land", "plot": id, "price": 400, "floor": 400})
	accept(game, {"farm": i, "type": "list_land", "plot": farm["fields"][0]["id"], "price": 400, "floor": 400})
	same(Land.offers(game.state, (i + 1) % 4).size(), 2, "zwei Angebote")
	farm["money"] = -1
	Closing._force_sale(game.data, game.state, i, farm)
	same(Land.offers(game.state, (i + 1) % 4).size(), 1, "eins ist weg")
	Land.give_back(game.state, farm)
	same(Land.offers(game.state, (i + 1) % 4), [], "beide sind weg")
	Land.give(game.data, game.state, game.state["farms"][(i + 1) % 4], "field")
	same(Land.offers(game.state, i), [], "und kommen nicht wieder")


## Rückt ein Feld nach, säen Kinder und Anzeige trotzdem nur leere Felder, die es gibt.
func test_nobody_sows_a_sold_field() -> void:
	var game: Game = _for_sale("field")
	accept(game, _deal(game, "take_land"))
	for i: int in 4:
		end_turns(game, 1)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 5000
	for i: int in 4:
		var view: Dictionary = game.view(i)
		ok(view["me"]["sow_now"].all(func(f: int) -> bool: return f < view["me"]["fields"].size() and view["me"]["fields"][f]["crop"] == ""), "Hof %d sät %s" % [i, view["me"]["sow_now"]])
		same(view["me"]["next_crop"].size(), view["me"]["fields"].size(), "ein Vorschlag je Feld")
		same(Words.sowing(game.data, view)["empty"], view["me"]["sow_now"].size(), "und so steht es da")


func test_save_with_an_offer() -> void:
	var game: Game = _for_sale()
	accept(game, _deal(game, "bid_land", 299))
	var got: Dictionary = Game.from_json(epoch(), game.to_json())
	ok(got["ok"], "lädt: %s" % got["reason"])
	for g: Game in [game, got["game"]]:
		refuse(g, _deal(g, "bid_land", 350), "already_bid")
		accept(g, _deal(g, "take_land"))
		end_turns(g, 3)
	same(got["game"].state_hash(), game.state_hash(), "gleicher Stand")
	game = _for_sale()
	for sale: Variant in [{"price": 400}, {"price": 400, "floor": "300"}, {"price": 400, "floor": 300, "told": []}, 7]:
		var broken: Dictionary = game.state.duplicate(true)
		broken["farms"][game.state["order"][0]]["fields"][1]["sale"] = sale
		same(Game.from_json(epoch(), Canon.to_text(broken))["reason"], "save_broken", "kaputtes Angebot: %s" % [sale])


## Beim Nachbarn bieten Computerhöfe erst weniger, ohne ihn zu beleidigen, und zahlen nie mehr, als ihnen das Stück wert ist.
func test_computer_farms_buy_from_neighbours() -> void:
	var game: Game = _for_sale("field", 360, 360)
	var i: int = game.current_farm()
	var ai := RuleAi.new(game.data, game.data["characters"]["zocker"].duplicate(true))
	ai.character.merge({"bid_percent": 84, "ask_percent": 110, "floor_percent": 88, "margin": 3, "reserve": 170}, true)
	# Der Lehnsherr ist aus dem Spiel: ausverkauft.
	for kind: String in Land.KINDS:
		game.state["land"][kind]["free"] = 0
	var wants: Callable = func() -> Array:
		return ai._plans_land(game.view(i)).slice(1).map(func(p: Dictionary) -> Array: return [p["id"], p["moves"][0].get("amount", 0), p["next"]])
	same(wants.call(), [["bid_land", 302, false]], "erst ein Gebot: 84 % von 360, danach denkt er weiter")
	accept(game, ai._plans_land(game.view(i))[1]["moves"][0])
	same(wants.call(), [["take_land", 0, false]], "abgelehnt, also zum genannten Preis")
	# 110 % vom Grundpreis, 3 % Abstand: Mehr als 384 ist es ihm nicht wert.
	var sale: Dictionary = game.state["farms"][game.state["order"][0]]["fields"][1]["sale"]
	for row: Array in [[384, [["take_land", 0, false]]], [385, []]]:
		sale["price"] = row[0]
		same(wants.call(), row[1], "für %d" % row[0])
	sale["price"] = 360
	var need: int = 360 + ai._dues(game.view(i)) + int(ai.character["reserve"]) / 2 + 90
	_farm(game)["money"] = need - 1
	same(wants.call(), [], "Rücklage und Fälliges bleiben liegen")
	_farm(game)["money"] = need
	same(wants.call().size(), 1, "so reicht es")
	_farm(game)["memory"][game.state["order"][0]] = -20
	same(wants.call(), [], "von dem, der ihn geärgert hat, kauft er nichts")
	_farm(game)["memory"][game.state["order"][0]] = 0
	# Auch das niedrigste Gebot beleidigt nicht, selbst wenn der andere keinen Pfennig nachlässt.
	_farm(game)["land_bids"] = []
	for who: String in game.data["character_list"]:
		var twin: Game = copy_of(game)
		twin.state["farms"][i]["money"] = 5000
		for p: Dictionary in RuleAi.new(game.data, game.data["characters"][who])._plans_land(twin.view(i)):
			if p["id"] == "bid_land":
				ok(accept(copy_of(twin), p["moves"][0])[0]["key"] != "LAND_BID_INSULT", who + " beleidigt keinen")


## Verkauft wird aus Not oder wenn der Lehnsherr nichts mehr hat, immer nur eins, und das schlechteste Stück ohne Saat.
func test_computer_farms_sell_land() -> void:
	var game: Game = _winter()
	var i: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	var ai := RuleAi.new(game.data, game.data["characters"]["zocker"].duplicate(true))
	ai.character.merge({"bid_percent": 84, "ask_percent": 110, "floor_percent": 88, "margin": 3, "reserve": 170}, true)
	var wants: Callable = func() -> Array:
		return ai._plans_land_sale(game.view(i)).map(func(p: Dictionary) -> Dictionary: return p["moves"][0])
	farm["money"] = 5000
	same(wants.call(), [], "ohne Anlass nicht")
	for f: int in farm["fields"].size():
		farm["fields"][f]["soil"] = 40 + f
		farm["fields"][f]["crop"] = "rye" if f < 2 else ""
	var list: Dictionary = {"farm": i, "type": "list_land", "plot": farm["fields"][2]["id"], "price": 396, "floor": 316}
	farm["money"] = 84
	same(wants.call(), [list], "in Geldnot: 110 % vom Grundpreis, mindestens 88 %")
	farm["money"] = 5000
	game.state["land"]["field"]["free"] = 0
	same(wants.call(), [], "ausverkauft, aber nichts übrig")
	Land.add(game.data, game.state, farm, "field")
	same(wants.call(), [list.merged({"price": 594}, true)], "ausverkauft und eins über dem Anfang: anderthalbmal so teuer")
	accept(game, wants.call()[0])
	same(wants.call(), [], "nie zwei zugleich")
	game.state["land"]["field"]["free"] = 1
	same(wants.call(), [{"farm": i, "type": "unlist_land", "plot": list["plot"]}], "Anlass weg, Schild ab")
	game.state["land"]["field"]["free"] = 0
	game.state["round"] = 38
	same(wants.call(), [{"farm": i, "type": "unlist_land", "plot": list["plot"]}], "kurz vor Schluss auch")
	accept(game, wants.call()[0])
	same(wants.call(), [], "und nichts Neues mehr")
	game.state["round"] = 3
	game.state["land"]["field"]["free"] = 8
	farm["money"] = 0
	farm["fields"] = farm["fields"].slice(0, 1)
	farm["meadows"] = []
	same(wants.call(), [], "der letzte Acker bleibt auch in der Not")


# --- Stände aus den Testversionen -----------------------------------------------------------------

func _load_old(path: String, change: Callable = Callable()) -> Dictionary:
	var saved: Dictionary = Canon.parse(FileAccess.get_file_as_string(path))["value"]["match"]["session"]
	if change.is_valid():
		change.call(saved["state"])
	return {"saved": saved, "got": Session.from_data(epoch(), saved)}


func test_save_from_number_four_with_open_bids() -> void:
	var old: Dictionary = _load_old(NR4)
	same([old["saved"]["state"]["format"], old["saved"]["state"]["data_hash"]], [10, Game.HASH_BEFORE_LAND], "Fassung und Daten von Nr. 4")
	same(old["saved"]["state"]["farms"].map(func(f: Dictionary) -> String: return f["land_bid"]), ["field", "field", "field", "meadow"], "alle haben um Land gebeten")
	ok(old["got"]["ok"], "lädt: %s" % old["got"]["reason"])
	if not old["got"]["ok"]:
		return
	var session: Session = old["got"]["session"]
	var game: Game = session.game
	# Ein Hof hat 8 Äcker statt 6: Zwei von acht sind also schon weg.
	same(game.state["land"], {"field": {"free": 6, "total": 8, "mark": 6}, "meadow": {"free": 4, "total": 4, "mark": 4}}, "Vorrat nach dem, was die Höfe haben")
	for i: int in 4:
		var was: Dictionary = old["saved"]["state"]["farms"][i]
		var farm: Dictionary = game.state["farms"][i]
		var bare: Callable = func(plot: Dictionary) -> Dictionary:
			var out: Dictionary = plot.duplicate()
			out.erase("id")
			out.erase("sale")
			return out
		same([farm["money"], farm["favor"], farm["fields"].map(bare), farm["meadows"].map(bare)], [was["money"], was["favor"], was["fields"], was["meadows"]], "Geld, Gunst und Land bleiben")
		ok((farm["fields"] + farm["meadows"]).all(func(p: Dictionary) -> bool: return p["sale"].is_empty()), "nichts steht zum Verkauf")
		ok(not farm.has("land_bid"), "keine Bitte mehr")
		ok("NEWS_LAND_BID_VOID" in _keys(game, "sales", i), "und Hof %d erfährt es" % i)
	var ids: Array = []
	for farm: Dictionary in game.state["farms"]:
		ids += (farm["fields"] + farm["meadows"]).map(func(p: Dictionary) -> int: return p["id"])
	same([ids, game.state["next_plot"]], [range(1, 35), 35], "jedes Stück hat seine Nummer")
	same([session.origin, session.marks], [{}, []], "von Anfang an nachspielen geht nicht mehr")
	same(game.view(0)["land"]["field"]["reason"], "", "und Kaufen geht sofort")
	accept(game, _buy(game, "field"))
	ok(Game.from_json(epoch(), game.to_json())["ok"], "lässt sich wieder speichern und laden")
	_play_on(session)


func test_save_from_number_five() -> void:
	var old: Dictionary = _load_old(NR5)
	same([old["saved"]["state"]["format"], old["saved"]["state"]["data_hash"]], [11, Game.HASH_BEFORE_LAND], "Fassung und Daten von Nr. 5")
	ok(old["got"]["ok"], "lädt: %s" % old["got"]["reason"])
	if not old["got"]["ok"]:
		return
	for path: String in [NR4, NR5]:
		var file: Dictionary = Canon.parse(FileAccess.get_file_as_string(path))["value"]
		same(Match.from_data(epoch(), file["match"])["reason"], "", "auch als ganze Datei, mit Abschlussblatt: " + path)
	var game: Game = old["got"]["session"].game
	same([game.state["land"]["field"]["free"], game.state["land"]["meadow"]["free"], game.state["sales"]], [6, 4, []], "Vorrat, keine offene Bitte")
	_play_on(old["got"]["session"])


## Gefallene Höfe standen früher noch mit Land da. Wer mehr hat, als hineinpasst, behält es.
func test_old_save_with_odd_farms() -> void:
	var old: Dictionary = _load_old(NR5, func(state: Dictionary) -> void:
		state["farms"][3]["alive"] = false
		state["farms"][3]["cows"] = []
		state["farms"][3]["money"] = 0
		while state["farms"][2]["fields"].size() < 16:
			state["farms"][2]["fields"].append(Land.new_field(50)))
	ok(old["got"]["ok"], "lädt: %s" % old["got"]["reason"])
	if not old["got"]["ok"]:
		return
	var game: Game = old["got"]["session"].game
	same([game.state["farms"][3]["fields"], game.state["farms"][3]["meadows"]], [[], []], "der gefallene Hof hat keins mehr")
	same([game.state["farms"][2]["fields"].size(), game.state["land"]["field"]], [16, {"free": 0, "total": 10, "mark": 0}], "zehn verkauft, keins übrig")


## Nur die ausgelieferten Daten werden angehoben, sonst gilt der Stand als fremd.
func test_other_old_saves_are_refused() -> void:
	same(_load_old(NR5, func(state: Dictionary) -> void: state["data_hash"] = "0".repeat(64))["got"]["reason"], "save_format", "andere Daten")
	same(_load_old(NR5, func(state: Dictionary) -> void: state["format"] = 9)["got"]["reason"], "save_format", "noch älter")
	# Mit veränderten Spieldaten stimmt nichts davon mehr, auch wenn der Stand selbst echt ist.
	var changed: Dictionary = epoch()
	changed["rules"]["land"]["field"]["price"] = 361
	for path: String in [NR4, NR5]:
		same(Session.from_data(changed, Canon.parse(FileAccess.get_file_as_string(path))["value"]["match"]["session"])["reason"], "save_format", "veränderte Spieldaten: " + path)
	same(Game.HASH_NOW, Canon.hash_of(epoch()), "die Spieldaten sind andere als die, auf die _upgrade anhebt: neuen Prüfwert eintragen und nachsehen, ob Nr. 4 und Nr. 5 damit noch stimmen")
	for broken: Variant in ["11", 11.5, null, [], {}]:
		same(_load_old(NR5, func(state: Dictionary) -> void: state["format"] = broken)["got"]["ok"], false, "Fassung %s" % [broken])
	for key: String in ["alive", "fields", "meadows", "stats", "land_bid"]:
		same(_load_old(NR5, func(state: Dictionary) -> void: state["farms"][1][key] = 7)["got"]["ok"], false, "kaputt: " + key)


## Spielt einen alten Stand mit Computerhöfen bis zum Ende und prüft dabei jede Runde.
func _play_on(session: Session) -> void:
	for farm: Dictionary in session.game.state["farms"]:
		farm["control"] = "rule"
	whole_game(Session.for_game(session.game))


# --- Ganze Partien --------------------------------------------------------------------------------

func test_land_and_money_add_up() -> void:
	for start: int in [61, 62]:
		whole_game(Session.for_game(new_game(start, 4, "rule")))


## Nach jedem Zug und jedem Abschluss: gleich viele Stücke im Ganzen, nie weniger als nichts im Vorrat, und Geld bewegt sich
## durch Land nur um den genannten Betrag. Liefert, was vorkam. Auch für Läufe über viele Partien von außen.
func whole_game(session: Session) -> Dictionary:
	var game: Game = session.game
	var total: Array = [_all(game, "field"), _all(game, "meadow")]
	var seen: Dictionary = {"bought": 0, "traded": 0, "forced": 0, "back": 0, "rounds": 0}
	while not game.is_over():
		var before: Array = game.state["farms"].map(func(f: Dictionary) -> Array: return [f["money"], f["fields"].size(), f["meadows"].size(), f["bust"], f["alive"]])
		var round_: int = game.state["round"]
		var logged: int = session.log.size()
		var twin: Game = copy_of(game)
		if not session.step():
			break
		var where: String = "Runde %d" % (round_ + 1)
		same([_all(game, "field"), _all(game, "meadow")], total, "Land im Ganzen, " + where)
		ok(int(game.state["land"]["field"]["free"]) >= 0 and int(game.state["land"]["meadow"]["free"]) >= 0, "Vorrat nie unter null, " + where)
		for f: Dictionary in game.state["farms"]:
			ok(f["alive"] or (f["fields"] as Array).is_empty() and (f["meadows"] as Array).is_empty(), "gefallene Höfe haben kein Land, " + where)
		var moves: Array = session.log.slice(logged)
		var bought: int = moves.filter(func(m: Dictionary) -> bool: return m["type"] == "buy_land").size()
		seen["bought"] += bought
		var traded: int = moves.filter(func(m: Dictionary) -> bool: return m["type"] in ["take_land", "bid_land"]).size()
		if bought + traded > 0:
			seen["traded"] += _same_money(twin, moves, where)
		if int(game.state["round"]) == round_:
			continue
		seen["rounds"] += 1
		for e: Dictionary in game.state["report"]:
			if e["key"] == "NEWS_LAND_BACK":
				seen["back"] += 1
			elif e["key"] == "CLOSE_LAND_FORCED":
				seen["forced"] += 1
				var had: int = int(before[e["to"]][1]) + int(before[e["to"]][2])
				var farm: Dictionary = game.state["farms"][e["to"]]
				if farm["alive"]:
					same(had - farm["fields"].size() - farm["meadows"].size(), e["args"]["n"], "so viel Land ging weg, " + where)
				same(e["args"]["money"], int(e["args"]["n"]) * 216, "für so viel Geld, " + where)
	return seen


## Spielt den Zug eines Hofs nach: Beim Kauf zahlt nur er, und genau den Preis aus seiner Sicht. Kauft er vom Nachbarn,
## bekommt der genau diesen Betrag. Liefert, wie oft Land unter Höfen gewechselt hat.
func _same_money(game: Game, moves: Array, where: String) -> int:
	var traded: int = 0
	for m: Dictionary in moves.filter(func(m: Dictionary) -> bool: return m["type"] != "end_turn"):
		var want: Array = game.state["farms"].map(func(f: Dictionary) -> int: return f["money"])
		if m["type"] == "buy_land":
			want[m["farm"]] -= int(game.view(m["farm"])["land"][m["kind"]]["price"])
		var offer: Array = game.view(m["farm"])["land"]["offers"].filter(func(o: Dictionary) -> bool: return m["type"] in ["take_land", "bid_land"] and o["plot"] == m["plot"])
		var events: Array = accept(game, m)
		if not offer.is_empty() and events[0]["key"] == "LAND_TRADED":
			traded += 1
			var paid: int = m.get("amount", offer[0]["price"])
			want[m["farm"]] -= paid
			want[offer[0]["owner"]] += paid
			ok(paid >= Land.sale_min(game.data, offer[0]["kind"]), "nie unter dem Mindestpreis, " + where)
		if m["type"] in ["buy_land", "take_land", "bid_land"]:
			same(game.state["farms"].map(func(f: Dictionary) -> int: return f["money"]), want, "Geld beim Kauf, " + where)
	return traded
