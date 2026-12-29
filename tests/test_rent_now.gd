extends "res://tests/case.gd"
## Mit der Antwort an den Vogt geht das Geld gleich weg, soweit es reicht. Der Rest wird beim Abschluss fällig.
## Am Ende des Abschlusses steht derselbe Geldstand wie früher, als alles erst dort gezahlt wurde.

const Bailiff := preload("res://core/bailiff.gd")
const Words := preload("res://ui/words.gd")
const BailiffWindow := preload("res://ui/bailiff_window.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const NR4: String = "res://tests/faelle/nr4_herbst.json"
## 8 Stück Land zu 7½ Groschen.
const RENT: int = 720


## Herbst, der Hof am Zug hat money Pfennig, keine Vorräte zum Notverkauf und keine Macken im Stall.
func _autumn(money: int, caught: bool = false) -> Game:
	var game: Game = new_game()
	to_season(game, Closing.AUTUMN)
	var farm: Dictionary = _farm(game)
	farm["money"] = money
	farm["favor"] = 50
	farm["corvee"] = "work"
	farm["stock"]["rye"] = 50
	for cow: Dictionary in farm["cows"]:
		cow["quirks"] = []
	game.data["rules"]["bailiff"]["min"] = 0 if caught else 100
	game.data["rules"]["bailiff"]["max"] = 0 if caught else 100
	return game


func _farm(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


func _say(game: Game, answer: String) -> Array:
	return accept(game, {"farm": game.current_farm(), "type": "bailiff", "answer": answer})


func _keys(game: Game, farm: int) -> Array:
	return game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) == farm).map(func(e: Dictionary) -> String: return e["key"])


func test_enough_money() -> void:
	var game: Game = _autumn(1000)
	var i: int = game.current_farm()
	var events: Array = _say(game, "honest")
	var view: Dictionary = game.view(i)
	same(view["me"]["money"], 1000 - RENT, "sofort abgebucht")
	same([view["bailiff"]["bill"]["paid"], view["bailiff"]["bill"]["open"]], [RENT, 0], "nichts offen")
	same(events, [{"key": "BAILIFF_HONEST", "args": {"money": RENT}}], "Meldung zur Antwort")
	same([Words.due(game.data, view), Words.rent_ahead(view), Words.due_tag(game.data, view)], [[], 0, ""], "nirgends mehr fällig")
	same(game.view(i)["me"]["money"], 280, "Geldstand der Sicht")
	Closing.close_round(game.data, game.state)
	same(game.state["farms"][i]["money"], 280, "beim Abschluss kein zweites Mal")
	same(game.state["farms"][i]["favor"], 50 + int(game.data["rules"]["lord"]["favor_paid"]), "bezahlt hebt die Gunst")
	ok("CLOSE_RENT" in _keys(game, i), "Abrechnung nennt den Zins")


## Alles Vorhandene geht sofort weg, der Rest beim Abschluss. Kommt bis dahin genug herein, gilt der Zins als bezahlt.
func test_rest_paid_at_close() -> void:
	var game: Game = _autumn(300)
	var i: int = game.current_farm()
	var events: Array = _say(game, "honest")
	same(_farm(game)["money"], 0, "alles genommen, nie im Minus")
	same(events, [{"key": "BAILIFF_HONEST_PART", "args": {"money": RENT, "paid": 300, "open": 420}}], "Meldung nennt den Rest")
	var view: Dictionary = game.view(i)
	same(Words.due(game.data, view), [["UI_DUE_RENT_REST", 420]], "der Rest steht als fällig da")
	same(Words.rent_ahead(view), 420, "und wird vor Ausgaben mitgerechnet")
	_farm(game)["money"] = 500
	Closing.close_round(game.data, game.state)
	same(game.state["farms"][i]["money"], 80, "nur der Rest geht ab")
	same(game.state["farms"][i]["favor"], 50 + int(game.data["rules"]["lord"]["favor_paid"]), "am Ende nichts offen: bezahlt")
	ok("CLOSE_RENT" in _keys(game, i), "Meldung bezahlt")


func test_rest_not_paid() -> void:
	var game: Game = _autumn(300)
	var i: int = game.current_farm()
	_say(game, "honest")
	for good: String in _farm(game)["stock"]:
		_farm(game)["stock"][good] = 0
	Closing.close_round(game.data, game.state)
	ok("CLOSE_RENT_UNPAID" in _keys(game, i), "Meldung nicht bezahlt")
	same(game.state["farms"][i]["favor"], 50 - int(game.data["rules"]["lord"]["favor_unpaid"]), "Gunst sinkt")
	same(game.state["farms"][i]["bust"], 1, "Pleite wie gewohnt")


## Der Vogt hat alles bekommen, danach fehlt das Geld fürs Essen: Der Zins gilt trotzdem als bezahlt, die Gunst sinkt nicht.
func test_paid_rent_stays_paid_when_food_is_missing() -> void:
	for caught: bool in [false, true]:
		var game: Game = _autumn(5000, caught)
		var i: int = game.current_farm()
		var farm: Dictionary = _farm(game)
		_say(game, "bad_year" if caught else "honest")
		same([farm["caught"], game.view(i)["bailiff"]["bill"]["open"]], [caught, 0], "alles bezahlt")
		for good: String in farm["stock"]:
			farm["stock"][good] = 0
		farm["money"] = 0
		Closing.close_round(game.data, game.state)
		var keys: Array = _keys(game, i)
		ok("CLOSE_FOOD_BOUGHT" in keys, "Essen musste gekauft werden")
		ok(not "CLOSE_RENT_UNPAID" in keys, "keine Meldung über unbezahlten Zins")
		var change: int = -int(game.data["rules"]["bailiff"]["favor_caught"]) if caught else int(game.data["rules"]["lord"]["favor_paid"])
		same(game.state["farms"][i]["favor"], 50 + change, "Gunst wie bei bezahltem Zins")


func test_no_money() -> void:
	var game: Game = _autumn(0)
	var i: int = game.current_farm()
	var events: Array = _say(game, "honest")
	same(events[0]["args"], {"money": RENT, "paid": 0, "open": RENT}, "nichts zu holen")
	same(_farm(game)["money"], 0, "bleibt bei null")
	same(Words.due(game.data, game.view(i)), [["UI_DUE_RENT", RENT]], "alles offen, noch nichts gezahlt")
	same(BailiffWindow.payments(game.view(i)["bailiff"]["bill"]), [{"what": "rent", "money": 0}], "keine fliegende Münze mit Betrag")


func test_caught_with_fine_and_ham() -> void:
	var a: Dictionary = epoch()["answers"]["ham"]
	var fine: int = RENT * int(a["cut_percent"]) / 100 * int(a["fine_percent"]) / 100
	var total: int = RENT + fine + int(a["cost"])
	var rich: Game = _autumn(5000, true)
	_say(rich, "ham")
	same(5000 - int(_farm(rich)["money"]), total, "Zins, Strafe und Schinken sofort")
	var poor: Game = _autumn(int(a["cost"]) + 100, true)
	var i: int = poor.current_farm()
	var events: Array = _say(poor, "ham")
	same(events[0]["key"], "BAILIFF_CAUGHT_PART", "Meldung")
	same([_farm(poor)["money"], poor.view(i)["bailiff"]["bill"]["open"]], [0, total - int(a["cost"]) - 100], "Rest offen")
	same(BailiffWindow.payments(poor.view(i)["bailiff"]["bill"]), [{"what": "cost", "money": -int(a["cost"])}, {"what": "rent", "money": -100}], "im Film nur das Gezahlte")
	var fooled: Game = _autumn(5000)
	_say(fooled, "ham")
	same(5000 - int(_farm(fooled)["money"]), total - fine - RENT * int(a["cut_percent"]) / 100, "geschafft: Nachlass und Schinken")


func test_silent_pays_at_close() -> void:
	var game: Game = _autumn(1000)
	var i: int = game.current_farm()
	same(game.view(i)["me"]["money"], 1000, "ohne Antwort nichts abgebucht")
	Closing.close_round(game.data, game.state)
	same(game.state["farms"][i]["money"], 1000 - RENT, "ehrlich beim Abschluss")


## Was nach der Antwort an Land dazukommt oder wegfällt, ändert die Rechnung nicht.
func test_land_after_the_answer_changes_nothing() -> void:
	for plots: int in [1, -1]:
		var game: Game = _autumn(300)
		var i: int = game.current_farm()
		_say(game, "honest")
		var meadows: Array = _farm(game)["meadows"]
		if plots > 0:
			meadows.append({"mowed": false})
		else:
			meadows.pop_back()
		same(game.view(i)["bailiff"]["bill"]["total"], RENT, "Rechnung steht fest")
		_farm(game)["money"] = 1000
		Closing.close_round(game.data, game.state)
		same(game.state["farms"][i]["money"], 1000 - (RENT - 300), "nur der Rest")


## Gleiche Züge, keine weiteren Ausgaben: Am Ende des Abschlusses ist alles wie früher, auch die Würfe.
func test_same_end_as_before() -> void:
	for money: int in [0, 100, RENT, 900, 5000]:
		for id: String in epoch()["answers"]:
			for caught: bool in [false, true]:
				var game: Game = _autumn(money, caught)
				var i: int = game.current_farm()
				var rng: Array = game.state["rng"].duplicate()
				var rich: Game = copy_of(game)
				_say(game, id)
				_farm(rich)["money"] = 100000
				_say(rich, id)
				same(game.state["rng"], rich.state["rng"], "Zahlen ändert keinen Wurf")
				# So war es früher: gleiche Antwort, gleicher Wurf, aber noch nichts abgebucht.
				var old: Game = copy_of(game)
				var farm: Dictionary = old.state["farms"][i]
				farm["money"] += int(farm["bill_paid"])
				farm["bill_paid"] = 0
				farm["bill_rent"] = -1
				same(farm["money"], money, "früher noch alles da")
				ok(rng.size() == 4, "Würfelstand gelesen")
				Closing.close_round(game.data, game.state)
				Closing.close_round(old.data, old.state)
				same(_comparable(game), _comparable(old), "%d Pf, %s, erwischt %s" % [money, id, caught])


func _comparable(game: Game) -> String:
	var state: Dictionary = game.state.duplicate(true)
	for farm: Dictionary in state["farms"]:
		farm.erase("bill_paid")
		farm.erase("bill_rent")
	for e: Dictionary in state["report"]:
		e["args"].erase("early")
	return Canon.hash_of(state)


## „Vorher“ steht nach der Zahlung beim Vogt. Die Abrechnung nennt trotzdem den ganzen Zins und zählt ihn nicht doppelt.
func test_bill_names_the_rent_once() -> void:
	for money: int in [300, 1000]:
		var game: Game = _autumn(money)
		var i: int = game.current_farm()
		_say(game, "honest")
		var before: int = game.view(i)["me"]["money"]
		game.state["report"] = []
		Closing.close_round(game.data, game.state)
		var mine: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) in [-1, i])
		var rows: Array = Words.money_bill({"before": {"money": before}, "after": {"money": game.view(i)["me"]["money"]}, "lines": mine}, game.view(i)["me"]["name"])
		var named: Dictionary = {}
		for row: Array in rows:
			named[row[0]] = row[1]
		same(named.get("UI_BILL_RENT"), -RENT, "ganzer Zins: %s" % [rows])
		same(named.get("UI_BILL_PAID"), mini(money, RENT), "davon schon gezahlt: %s" % [rows])
		ok(not named.has("UI_BILL_REST"), "kein unerklärter Rest: %s" % [rows])
		same(rows.slice(1, -1).reduce(func(s: int, r: Array) -> int: return s + int(r[1]), int(rows[0][1])), int(rows[-1][1]), "die Rechnung geht auf")


## Die Helfer halten nur zurück, was der Vogt noch nicht hat.
func test_helpers_keep_only_the_open_rent() -> void:
	var game: Game = _autumn(0)
	var i: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	var building: String = game.data["buildings"].keys()[0]
	var price: int = game.data["condition_list"][2]["price"]
	farm["buildings"][building]["condition"] = 2
	farm["money"] = RENT + price
	farm["kids"] = [{"id": 900, "name": "Jan", "female": false, "born": -200, "gift": "carpenter", "learned": "carpenter", "trade": "", "until": 0, "asked": 0}]
	_say(game, "honest")
	end_turns(game, 1)
	same([game.state["farms"][i]["buildings"][building]["condition"], game.state["farms"][i]["money"]], [0, 0], "geflickt wie früher")


func test_computer_farms_reserve_only_the_rest() -> void:
	var game: Game = _autumn(300)
	var i: int = game.current_farm()
	var ai := RuleAi.new(game.data, game.data["characters"].values()[0])
	var view: Dictionary = game.view(i)
	var wages: int = int(view["me"]["hands"]) * int(view["me"]["hand_wage"])
	same(ai._dues(view), wages + RENT, "vor der Antwort der ganze Zins")
	_say(game, "honest")
	same(ai._dues(game.view(i)), wages + 420, "danach der Rest")


## Stand aus Testversion Nr. 4 (64d4196): im Herbst geantwortet und erwischt, noch nichts gezahlt. 66 Gr 6 im Haus,
## 96 Gr Rechnung. Die Erwartung am Ende stammt aus demselben Weiterspielen mit dem Code von Nr. 4.
func test_save_from_test_version_four() -> void:
	var saved: Dictionary = Canon.parse(FileAccess.get_file_as_string(NR4))["value"]
	same(saved["state"]["format"], 10, "Fassung von Nr. 4")
	var data: Dictionary = epoch()
	var got: Dictionary = Session.from_data(data, saved)
	ok(got["ok"], "lädt: %s" % got["reason"])
	if not got["ok"]:
		return
	var session: Session = got["session"]
	var game: Game = session.game
	var view: Dictionary = game.view(0)
	same([view["me"]["money"], view["bailiff"]["bill"]["total"], view["bailiff"]["bill"]["paid"], view["bailiff"]["bill"]["open"]], [798, 1152, 0, 1152], "alles noch offen")
	same(Words.rent_ahead(view), 1152, "und als fällig angezeigt")
	ok(Game.from_json(data, game.to_json())["ok"], "lässt sich wieder speichern und laden")
	var round_: int = game.state["round"]
	while int(game.state["round"]) == round_:
		if game.current_farm() == 0:
			session.controllers[0].submit({"farm": 0, "type": "end_turn"})
		session.step()
	var farm: Dictionary = game.state["farms"][0]
	same([farm["money"], farm["favor"], farm["bust"], farm["cows"].size()], [480, 3, 1, 2], "wie in Nr. 4")
