extends "res://tests/case.gd"
## Ein gefallener Hof unter dem Hammer: wer bieten darf, Mindestgebot, Gleichstand, mehrere Lose, kein Gebot, was am Hof bleibt.
## Noch ohne den Rundenablauf: _village legt die Felder an, die es im Spielstand noch nicht gibt.

const Takeover := preload("res://core/takeover.gd")
const Texts := preload("res://io/texts.gd")
## Mindestgebot für einen Hof mit 6 Äckern und 2 Wiesen: 8 * 240 * 25 %.
const LEAST: int = 480


## Jeder hat seinen Hof, first fängt an, und alle haben Geld genug.
func _village(first: int = 0, count: int = 4, start_seed: int = 1) -> Game:
	var game: Game = new_game(start_seed, count)
	game.state.merge({"first": first, "lots": [], "lot_turn": 0})
	for i: int in count:
		game.state["farms"][i].merge({"owner": i, "out_round": -1})
		game.state["farms"][i]["money"] = 1000
	return game


## Was closing.gd beim dritten Mal macht, nur dass Kühe und Land liegen bleiben.
func _fall(game: Game, i: int) -> void:
	game.state["farms"][i]["alive"] = false
	game.state["farms"][i]["money"] = 0
	Takeover.put_up(game.data, game.state, i)


func _auction(game: Game, fallen: Array) -> void:
	for i: int in fallen:
		_fall(game, i)
	Takeover.begin(game.data, game.state)


func _check(game: Game, farm: int, lot: int, amount: int) -> String:
	return Takeover.check(game.state, {"farm": farm, "type": "bid_farm", "lot": lot, "amount": amount})


func _bid(game: Game, farm: int, lot: int, amount: int) -> Array:
	same(_check(game, farm, lot, amount), "", "Hof %d bietet %d auf %d" % [farm, amount, lot])
	return Takeover.bid(game.data, game.state, {"farm": farm, "type": "bid_farm", "lot": lot, "amount": amount})


func _money(game: Game) -> Array:
	return game.state["farms"].map(func(f: Dictionary) -> int: return f["money"])


func _owners(game: Game) -> Array:
	return game.state["farms"].map(func(f: Dictionary) -> int: return f["owner"])


func _news(game: Game) -> Array:
	return game.state["report"].filter(func(e: Dictionary) -> bool: return str(e["key"]).begins_with("NEWS_FARM_") or e["key"] == "NEWS_LAND_BACK")


func test_least_bid_follows_the_land() -> void:
	var game: Game = _village()
	var farm: Dictionary = game.state["farms"][2]
	same(Takeover.min_bid(game.data, farm), LEAST, "8 Stück")
	Land.add(game.data, game.state, farm, "field")
	same(Takeover.min_bid(game.data, farm), 540, "9 Stück")
	game.data["rules"]["takeover"]["min_percent"] = 0
	same(Takeover.min_bid(game.data, farm), 1, "0 heißt nicht bieten, geschenkt gibt es nichts")


func test_highest_bid_wins_and_pays_its_own() -> void:
	var game: Game = _village(3)
	_auction(game, [1])
	same(game.state["phase"], "auction", "Versteigerung läuft")
	same(Takeover.bidders(game.state, game.state["lots"][0]), [3, 0, 2], "ab first, ohne den alten Besitzer")
	same([Takeover.current_player(game.state), Takeover.current_farm(game.state)], [3, 3], "Hof 3 zuerst")
	_bid(game, 3, 1, 500)
	_bid(game, 0, 1, 700)
	same([_money(game), _owners(game)], [[1000, 0, 1000, 1000], [0, 1, 2, 3]], "vor dem Zuschlag bewegt sich nichts")
	_bid(game, 2, 1, 600)
	same(_money(game), [300, 0, 1000, 1000], "nur der Sieger zahlt, das Geld geht an den Lehnsherrn")
	same(_owners(game), [0, 0, 2, 3], "Hof 1 gehört Spieler 0")
	same([game.state["phase"], game.state["lots"], game.state["lot_turn"], Takeover.current_farm(game.state)], ["play", [], 0, -1], "fertig")
	same(_news(game), [{"to": -1, "key": "NEWS_FARM_AUCTION", "args": {"farm": "Hof 1"}},
		{"to": -1, "key": "NEWS_FARM_WON", "args": {"farm": "Hof 0", "other": "Hof 1", "money": 700}}], "Meldungen")


func test_refused_bids() -> void:
	var game: Game = _village()
	same(_check(game, 0, 1, LEAST), "not_auction", "ohne Los")
	game.state["farms"][0]["money"] = 900
	_auction(game, [1, 3])
	# zahlender Hof, Los, Betrag, Grund
	for row: Array in [[0, 3, 500, "not_auction"], [0, 0, 500, "not_auction"], [1, 1, 500, "own_lot"], [2, 1, 500, "not_your_turn"], [-1, 1, 500, "not_your_farm"], [4, 1, 500, "not_your_farm"],
			[0, 1, -1, "bad_quantity"], [0, 1, 1, "bid_too_low"], [0, 1, LEAST - 1, "bid_too_low"], [0, 1, 901, "no_money"], [0, 1, 0, ""], [0, 1, LEAST, ""], [0, 1, 900, ""]]:
		same(_check(game, row[0], row[1], row[2]), row[3], "Hof %d, Los %d, %d Pf" % [row[0], row[1], row[2]])


func test_tie_goes_to_reputation_then_to_the_earlier() -> void:
	# Ansehen der Höfe 0, 2, 3 und wer den Hof bekommt. Gefragt wird in der Reihenfolge 2, 3, 0.
	for row: Array in [[50, 50, 50, 2], [51, 50, 50, 0], [50, 50, 51, 3], [51, 50, 51, 3]]:
		var game: Game = _village(2)
		for k: int in 3:
			game.state["farms"][[0, 2, 3][k]]["reputation"] = row[k]
		_auction(game, [1])
		for i: int in [2, 3, 0]:
			_bid(game, i, 1, 600)
		same(game.state["farms"][1]["owner"], row[3], "Ansehen %s" % [row.slice(0, 3)])
	var more: Game = _village()
	more.state["farms"][0]["reputation"] = 100
	_auction(more, [1])
	_bid(more, 0, 1, 600)
	_bid(more, 2, 1, 601)
	_bid(more, 3, 1, 0)
	same(more.state["farms"][1]["owner"], 2, "ein Pfennig mehr schlägt jedes Ansehen")


func test_two_lots_one_after_the_other() -> void:
	var game: Game = _village()
	_auction(game, [3, 1])
	same(Takeover.bidders(game.state, game.state["lots"][0]), [0, 2], "ganz Gefallene bieten auf keins der Lose")
	_bid(game, 0, 3, 600)
	_bid(game, 2, 3, 500)
	same([game.state["phase"], game.state["lots"].size(), game.state["lots"][0]["farm"], game.state["lot_turn"]], ["auction", 1, 1, 0], "das zweite Los fängt vorn an")
	same(Takeover.bidders(game.state, game.state["lots"][0]), [2], "Spieler 0 hat noch 400, das reicht nicht mehr")
	same(_check(game, 3, 1, LEAST), "not_your_turn", "der eben gekaufte Hof hat kein eigenes Bietrecht")
	_bid(game, 2, 1, 480)
	same([_owners(game), _money(game), game.state["phase"]], [[0, 2, 2, 0], [400, 0, 520, 0], "play"], "zwei Höfe, zwei Käufer")


func test_nobody_bids_and_the_land_goes_back() -> void:
	var game: Game = _village()
	var free: Array = [game.state["land"]["field"]["free"], game.state["land"]["meadow"]["free"]]
	_auction(game, [1])
	same([game.state["farms"][1]["fields"].size(), game.state["farms"][1]["cows"].size()], [6, 2], "bis zum Ende liegt alles noch da")
	for i: int in [0, 2, 3]:
		same(_bid(game, i, 1, 0), [], "Nichtbieten meldet nichts")
	var farm: Dictionary = game.state["farms"][1]
	same([farm["alive"], farm["owner"], farm["fields"], farm["meadows"], farm["cows"]], [false, 1, [], [], []], "Hof bleibt tot und leer")
	same([game.state["land"]["field"]["free"], game.state["land"]["meadow"]["free"]], [free[0] + 6, free[1] + 2], "Land im Vorrat")
	same(_money(game), [1000, 0, 1000, 1000], "keiner zahlt")
	same(_news(game).slice(1), [{"to": -1, "key": "NEWS_FARM_UNSOLD", "args": {"farm": "Hof 1"}},
		{"to": -1, "key": "NEWS_LAND_BACK", "args": {"farm": "Hof 1", "fields": 6, "meadows": 2}}], "Meldungen")
	same(game.state["phase"], "play", "weiter")


func test_the_poor_are_skipped() -> void:
	var game: Game = _village()
	game.state["farms"][0]["money"] = LEAST - 1
	game.state["farms"][2]["money"] = LEAST
	_auction(game, [1])
	same(Takeover.bidders(game.state, game.state["lots"][0]), [2, 3], "ein Pfennig zu wenig")
	game = _village()
	for i: int in [0, 2, 3]:
		game.state["farms"][i]["money"] = LEAST - 1
	_auction(game, [1])
	same([game.state["phase"], game.state["lots"], game.state["farms"][1]["fields"]], ["play", [], []], "kann keiner bieten, ist das Los gleich erledigt")
	game = _village()
	_auction(game, [0, 1, 2, 3])
	same([game.state["phase"], game.state["lots"]], ["play", []], "alle gefallen")
	game = _village()
	_auction(game, [])
	same([game.state["phase"], _news(game)], ["play", []], "nichts zu versteigern")


func test_owner_of_two_farms() -> void:
	var game: Game = _village(1)
	# Spieler 2 führt auch Hof 0, Spieler 0 ist schon länger raus.
	game.state["farms"][0]["owner"] = 2
	game.state["farms"][0]["out_round"] = 0
	game.state["farms"][0]["money"] = 800
	game.state["farms"][2]["money"] = 500
	game.state["round"] = 7
	same(Takeover.own_farms(game.state, 2), [2, 0], "der erste Hof zuerst")
	_auction(game, [3])
	same(Takeover.bidders(game.state, game.state["lots"][0]), [1, 2], "jeder Spieler einmal, nicht jeder Hof")
	_bid(game, 1, 3, 500)
	same(Takeover.current_farm(game.state), 2, "der Zug steht beim ersten Hof")
	same(Takeover.moves(game.state), [{"farm": 2, "type": "bid_farm", "lot": 3, "amount": 0}, {"farm": 2, "type": "bid_farm", "lot": 3, "amount_min": 480, "amount_max": 500},
		{"farm": 0, "type": "bid_farm", "lot": 3, "amount_min": 480, "amount_max": 800}], "beide Kassen stehen zur Wahl")
	same(_check(game, 2, 3, 501), "no_money", "die Kassen zählen nicht zusammen")
	_bid(game, 0, 3, 700)
	same([_owners(game), _money(game)], [[2, 1, 2, 2], [100, 1000, 500, 0]], "es zahlt der gewählte Hof")
	same(game.state["farms"][3]["out_round"], 7, "Spieler 3 ist raus")
	# Fällt einer von mehreren Höfen, bleibt der Spieler dabei, darf auf seinen eigenen aber nicht bieten.
	_fall(game, 2)
	same(game.state["farms"][2]["out_round"], -1, "Spieler 2 hat noch Höfe")
	Takeover.begin(game.data, game.state)
	same(Takeover.bidders(game.state, game.state["lots"][0]), [1], "nicht auf den eigenen")
	same([_check(game, 0, 2, 480), _check(game, 2, 2, 480)], ["own_lot", "own_lot"], "von keinem seiner Höfe aus")


func test_a_dead_farm_cannot_pay() -> void:
	var game: Game = _village(2)
	game.state["farms"][0]["owner"] = 2
	_auction(game, [0, 1])
	# Los 1 gehörte Spieler 2, dann bieten nur 3 und niemand sonst.
	same(Takeover.bidders(game.state, game.state["lots"][0]), [3], "Los 1")
	_bid(game, 3, 0, 0)
	same([_check(game, 0, 1, 0), _check(game, 0, 1, 500)], ["not_your_farm", "not_your_farm"], "der gefallene Hof zahlt nicht")
	same(_check(game, 2, 1, 500), "", "der lebende schon")


## Alles, was der Entwurf nicht neu setzt, muss bleiben. Neue Felder am Hof fallen hier von selbst mit hinein.
func test_what_stays_at_the_farm() -> void:
	var game: Game = _village()
	var state: Dictionary = game.state
	var farm: Dictionary = state["farms"][1]
	farm.merge({"reputation": 8, "favor": 3, "bust": 3, "bust_rounds": [4, 9, 12], "people": 3, "manure": 9, "xp": 77, "tools": ["scythe"], "lead": "smith", "distrust": 40, "caught": true, "corvee": "work",
		"hands": 2, "hands_next": 1, "bids": [5], "blocked": [6], "lies": [{"farm": 0, "cow": "Elsa", "quirk": "kicker"}], "traits": [{"id": "early_bird", "level": 1}],
		"kids": [{"id": 90, "name": "Jan", "female": false, "born": 0, "gift": "smith", "learned": "", "trade": "smith", "until": 20, "asked": 0}]}, true)
	farm["stock"]["rye"] = 11
	farm["wish"]["rye"] = 30
	farm["cows"][0]["sale"] = {"price": 500, "floor": 400, "told": [], "seen": Trade.empty_seen(state)}
	farm["tricks"]["honest"] = 4
	farm["memory"] = [10, 20, 30, 40]
	for i: int in [0, 2, 3]:
		state["farms"][i]["memory"] = [1, 2, 3, 4]
	for trader: Dictionary in state["traders"]:
		trader["memory"] = [5, 6, 7, 8]
	var before: Dictionary = farm.duplicate(true)
	_auction(game, [1])
	_bid(game, 0, 1, 0)
	_bid(game, 2, 1, 480)
	_bid(game, 3, 1, 0)
	var fresh: Dictionary = {"owner": 2, "alive": true, "money": 0, "bust": 1, "reputation": 40, "favor": 40, "lies": [], "bids": [], "blocked": [], "distrust": 0, "caught": false,
		"corvee": "none", "hands": 0, "hands_next": 0, "memory": [0, 0, 0, 0], "out_round": 0}
	before["cows"][0]["sale"] = {}
	for id: String in before["tricks"]:
		before["tricks"][id] = 0
	same(farm.keys().size(), before.keys().size(), "kein Feld kommt dazu oder geht verloren")
	for key: String in before:
		same(farm[key], fresh.get(key, before[key]), "Feld " + key)
	for i: int in [0, 2, 3]:
		same(state["farms"][i]["memory"], [1, 0, 3, 4], "Hof %d kennt den neuen Besitzer hier noch nicht" % i)
	for trader: Dictionary in state["traders"]:
		same(trader["memory"], [5, 0, 7, 8], "Händler auch nicht")


## Unterlegene Beträge erfährt niemand: Sie stehen in keiner Meldung, und nach dem Zuschlag auch nicht mehr im Zustand.
func test_losing_bids_stay_secret() -> void:
	var game: Game = _village()
	_auction(game, [1])
	var own: Array = _bid(game, 0, 1, 487)
	same(own, [{"key": "FARM_BID", "args": {"farm": "Hof 1", "money": 487}}], "nur der Bieter liest seinen Betrag")
	ok(not str(Takeover.moves(game.state)).contains("487"), "nicht in den Zügen des Nächsten")
	ok(not str(game.state["report"]).contains("487"), "nicht im Bericht")
	_bid(game, 2, 1, 611)
	same(_bid(game, 3, 1, 0), [], "der Letzte erfährt vorab nichts")
	ok(not Canon.to_text(game.state).contains("487"), "nach dem Zuschlag vergessen")
	ok(str(game.state["report"]).contains("611"), "der Preis selbst ist öffentlich")


## Gleicher Startwert und gleiche Gebote, gleiches Ergebnis. Die Versteigerung würfelt nicht, und Speichern mittendrin ändert nichts.
func test_same_seed_same_result() -> void:
	for start: int in [1, 42, 4711]:
		var hashes: Array = []
		for saved: bool in [false, false, true]:
			var game: Game = _village(1, 5, start)
			var dice: Array = game.state["rng"].duplicate()
			_auction(game, [4, 2])
			for i: int in 10:
				if game.state["phase"] != "auction":
					break
				if saved:
					game.state = Canon.parse(Canon.to_text(game.state))["value"]
				var move: Dictionary = Takeover.moves(game.state)[-1]
				_bid(game, move["farm"], move["lot"], int(move["amount_min"]) + i)
			same([game.state["phase"], game.state["rng"]], ["play", dice], "fertig, kein Wurf verbraucht")
			hashes.append(game.state_hash())
		same(hashes, [hashes[0], hashes[0], hashes[0]], "Startwert %d" % start)


func test_every_reason_has_a_text() -> void:
	Texts.setup()
	for reason: String in ["not_auction", "own_lot", "not_your_turn", "not_your_farm", "bad_quantity", "bid_too_low", "no_money"]:
		ok(Texts.has_key("REASON_" + reason.to_upper()), "Text fehlt: " + reason)


func test_broken_rules_are_named() -> void:
	for row: Array in [["min_percent", 201], ["reputation", 101], ["favor", -1], ["haul_days", 31], ["haul_days", "zwei"]]:
		var raw: Dictionary = _raw()
		raw["rules"]["takeover"][row[0]] = row[1]
		_expect(raw, "DATA_ERR_INT", "rules.takeover." + row[0])
	var raw: Dictionary = _raw()
	raw["rules"].erase("takeover")
	_expect(raw, "DATA_ERR_MISSING", "rules.takeover")
	raw = _raw()
	raw["rules"]["takeover"]["rabatt"] = 1
	_expect(raw, "DATA_ERR_UNKNOWN", "rules.takeover.rabatt")


func _raw() -> Dictionary:
	var raw: Dictionary = {}
	for part: String in Loader.PARTS:
		raw[part] = Canon.parse(FileAccess.get_file_as_string("res://data/lehnszeit/%s.json" % part))["value"]
	return raw


func _expect(raw: Dictionary, key: String, path: String) -> void:
	var errors: Array = Schema.check(raw).map(func(e: Dictionary) -> Array: return [e["key"], e["args"]["path"]])
	same(errors, [[key, path]], "Fehler bei " + path)
