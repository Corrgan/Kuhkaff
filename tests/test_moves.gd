extends "res://tests/case.gd"


func test_refuses_wrong_shape() -> void:
	var game: Game = new_game()
	refuse(game, null, "move_shape")
	refuse(game, "end_turn", "move_shape")
	refuse(game, {}, "move_unknown")
	refuse(game, {"farm": 0, "type": "gold_drucken"}, "move_unknown")
	refuse(game, {"type": "end_turn"}, "move_shape")
	refuse(game, {"farm": 0, "type": "sow", "field": 2}, "move_shape")
	refuse(game, {"farm": 0, "type": "sow", "field": 2.0, "crop": "oats"}, "move_shape")
	refuse(game, {"farm": 0, "type": "end_turn", "money": 5000}, "move_shape")
	refuse(game, {"farm": 1, "type": "end_turn"}, "not_your_turn")
	refuse(game, {"farm": -1, "type": "end_turn"}, "not_your_turn")
	refuse(game, {"farm": 99, "type": "end_turn"}, "not_your_turn")


func test_refuses_forbidden_work() -> void:
	var game: Game = new_game()
	refuse(game, {"farm": 0, "type": "sow", "field": 0, "crop": "oats"}, "field_taken")
	refuse(game, {"farm": 0, "type": "sow", "field": 3, "crop": "rye"}, "wrong_season")
	refuse(game, {"farm": 0, "type": "sow", "field": 3, "crop": "hanf"}, "no_such_crop")
	refuse(game, {"farm": 0, "type": "sow", "field": -1, "crop": "oats"}, "no_such_field")
	refuse(game, {"farm": 0, "type": "sow", "field": 6, "crop": "oats"}, "no_such_field")
	refuse(game, {"farm": 0, "type": "harvest", "field": 0}, "wrong_season")
	refuse(game, {"farm": 0, "type": "mow", "meadow": 0}, "wrong_season")
	refuse(game, {"farm": 0, "type": "corvee", "mode": "work"}, "wrong_season")
	refuse(game, {"farm": 0, "type": "hire_hand"}, "wrong_season")
	refuse(game, {"farm": 0, "type": "hire_laborer"}, "wrong_season")
	refuse(game, {"farm": 0, "type": "care", "cow": 999}, "no_such_cow")
	refuse(game, {"farm": 0, "type": "care", "cow": game.state["farms"][1]["cows"][0]["id"]}, "no_such_cow")
	accept(game, {"farm": 0, "type": "sow", "field": 2, "crop": "oats"})
	accept(game, {"farm": 0, "type": "sow", "field": 3, "crop": "oats"})
	refuse(game, {"farm": 0, "type": "sow", "field": 4, "crop": "oats"}, "no_seed")
	game.state["farms"][0]["days"] = 0
	game.state["farms"][0]["stock"]["oats"] = 50
	refuse(game, {"farm": 0, "type": "sow", "field": 4, "crop": "oats"}, "no_days")


func test_refuses_forbidden_trade() -> void:
	var game: Game = new_game()
	refuse(game, {"farm": 0, "type": "sell_good", "good": "rye", "qty": 15}, "no_stock")
	refuse(game, {"farm": 0, "type": "sell_good", "good": "rye", "qty": -5}, "bad_quantity")
	refuse(game, {"farm": 0, "type": "sell_good", "good": "rye", "qty": 0}, "bad_quantity")
	refuse(game, {"farm": 0, "type": "sell_good", "good": "cattle", "qty": 1}, "no_such_good")
	refuse(game, {"farm": 0, "type": "buy_good", "good": "rye", "qty": 400}, "no_money")
	refuse(game, {"farm": 0, "type": "buy_good", "good": "rye", "qty": 9223372036854775807}, "bad_quantity")
	refuse(game, {"farm": 0, "type": "bid_cow", "cow": 999999, "amount": 5}, "no_such_cow")
	refuse(game, {"farm": 0, "type": "look", "cow": game.state["farms"][0]["cows"][0]["id"]}, "no_such_cow")
	game.state["farms"][0]["money"] = 11
	refuse(game, {"farm": 0, "type": "bid_cow", "cow": game.state["offers"][0]["cow"]["id"], "amount": 12}, "no_money")


func test_buy_then_sell_never_pays() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	# Genug für dreißig Käufe auch im teuren Frühling.
	farm["money"] = 2000
	for i: int in 30:
		accept(game, {"farm": 0, "type": "buy_good", "good": "rye", "qty": 1})
	accept(game, {"farm": 0, "type": "sell_good", "good": "rye", "qty": 30})
	ok(int(farm["money"]) < 2000, "Kreisgeschäft bringt Geld: %d" % farm["money"])


## Kein Müll darf den Zustand ändern oder einen Laufzeitfehler auslösen (den fängt der Testläufer).
func test_garbage_changes_nothing() -> void:
	var game: Game = new_game(3)
	to_season(game, Closing.AUTUMN)
	var r: Array = Rng.seeded(99)
	var junk: Array = [null, true, 1.5, -1, 0, 1, 7, 1 << 62, "", "rye", "age", "work", "field", [], [1], ["kicker", "kicker"], {}, {"a": 1}]
	var types: Array = Game.MOVES.keys()
	for i: int in 4000:
		var type: String = Rng.pick(r, types)
		var move: Dictionary = {"farm": game.current_farm() if Rng.chance(r, 80) else Rng.pick(r, junk), "type": type}
		for key: String in Game.MOVES[type]:
			move[key] = Rng.pick(r, junk)
		if game.check(move) == "":
			continue
		var before: String = game.state_hash() if i % 20 == 0 else ""
		ok(not game.apply(move)["ok"], "Müll angenommen: %s" % [move])
		if before != "":
			same(game.state_hash(), before, "Müll hat etwas geändert: %s" % [move])


func test_every_legal_move_works() -> void:
	var game: Game = new_game(21, 4, "rule")
	var session: Session = Session.for_game(game)
	var seen: Dictionary = {}
	for i: int in 1500:
		if i % 15 == 0:
			for m: Dictionary in game.legal_moves(game.current_farm()):
				seen[m["type"]] = true
				for move: Dictionary in _spelled_out(m):
					var got: Dictionary = copy_of(game).apply(move)
					ok(got["ok"], "angeboten, aber abgelehnt (%s): %s" % [got["reason"], move])
		if not session.step():
			break
	# Die Computerspieler liefern fast immer sofort und nehmen einen eigenen Zettel nie wieder ab.
	var other: Game = new_game()
	other.state["farms"][0]["stock"].merge({"rye": 50, "oats": 50, "hay": 50, "milk": 50}, true)
	for c: Dictionary in other.view(0)["office"]["notices"].slice(0, 2):
		accept(other, {"farm": 0, "type": "take_contract", "contract": c["id"]})
	accept(other, {"farm": 0, "type": "post_contract", "good": "rye", "qty": 3, "price": 40, "due_in": 1})
	# Ob die Computerspieler je einen Lehrplatz bezahlen können, ist Zufall: Hier steht ein Kind im passenden Alter bereit.
	other.state["farms"][0]["kids"].append({"id": 999998, "name": "Fokke", "female": false, "born": -40, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1})
	for m: Dictionary in other.legal_moves(0):
		seen[m["type"]] = true
		for move: Dictionary in _spelled_out(m):
			ok(copy_of(other).apply(move)["ok"], "angeboten, aber abgelehnt: %s" % [move])
	# Land unter Höfen: Jeder bietet eins an, gekauft wird im Winter.
	var fair: Game = new_game()
	to_season(fair, Closing.WINTER)
	for f: Dictionary in fair.state["farms"]:
		f["money"] = 5000
		f["fields"][0]["sale"] = {"price": 400, "floor": 300}
	for m: Dictionary in fair.legal_moves(fair.current_farm()):
		seen[m["type"]] = true
		for move: Dictionary in _spelled_out(m):
			ok(copy_of(fair).apply(move)["ok"], "angeboten, aber abgelehnt: %s" % [move])
	# Einen Erben wählt man nur nach einem Todesfall.
	var mourning: Game = new_game()
	mourning.state["farms"][0]["kids"].append({"id": 999999, "name": "Wiard", "female": false, "born": 0, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1})
	mourning.state["farms"][0]["heir_due"] = true
	for m: Dictionary in mourning.legal_moves(0):
		seen[m["type"]] = true
		ok(copy_of(mourning).apply(m)["ok"], "angeboten, aber abgelehnt: %s" % [m])
	for type: String in Game.MOVES:
		ok(seen.has(type), "nie als erlaubt angeboten: " + type)


## Grenzen einmal ganz unten, einmal ganz oben ausprobieren.
func _spelled_out(m: Dictionary) -> Array:
	var low: Dictionary = {}
	var high: Dictionary = {}
	for key: String in m:
		if key.ends_with("_min"):
			low[key.trim_suffix("_min")] = m[key]
		elif key.ends_with("_max"):
			high[key.trim_suffix("_max")] = m[key]
		else:
			low[key] = m[key]
			high[key] = m[key]
	return [low, high]


func test_config_is_checked() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = {"name": "A", "control": "human"}
	same(Game.create(data, {"farms": [farm, farm, farm, farm]})["reason"], "config_seed", "ohne Startwert")
	same(Game.create(data, {"seed": 1, "farms": [farm, farm, farm]})["reason"], "config_farm_count", "3 Höfe")
	same(Game.create(data, {"seed": 1, "farms": [farm, farm, farm, farm, farm, farm, farm, farm, farm]})["reason"], "config_farm_count", "9 Höfe")
	same(Game.create(data, {"seed": 1, "farms": [farm, farm, farm, farm], "rounds": 1000})["reason"], "config_rounds", "Runden")
	same(Game.create(data, {"seed": 1, "farms": [farm, farm, farm, farm], "goal": {"type": "race"}})["reason"], "config_goal", "Wettlauf ohne Ziel")
