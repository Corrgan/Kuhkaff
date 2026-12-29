extends RefCounted
## Grundlage aller Tests: Prüfhelfer und fertige Ausgangslagen.

const Loader := preload("res://io/data_loader.gd")
const Game := preload("res://core/game.gd")
const Rng := preload("res://core/rng.gd")
const Canon := preload("res://core/canon.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Trade := preload("res://core/trade.gd")
const Closing := preload("res://core/closing.gd")
const Session := preload("res://control/session.gd")
const Schema := preload("res://core/schema.gd")
const Land := preload("res://core/land.gd")

var checks: int = 0
var problems: Array = []


func ok(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		problems.append(what)


func same(got: Variant, want: Variant, what: String) -> void:
	ok(typeof(got) == typeof(want) and got == want, "%s: erwartet %s, bekommen %s" % [what, want, got])


func epoch() -> Dictionary:
	return Loader.load_epoch("res://data/lehnszeit")["data"]


func new_game(start_seed: int = 1, count: int = 4, control: String = "human", data: Dictionary = epoch(), rounds: int = 40) -> Game:
	var farms: Array = []
	for i: int in count:
		farms.append({"name": "Hof %d" % i, "control": control, "character": data["character_list"][i % 4]})
	return Game.create(data, {"seed": start_seed, "farms": farms, "rounds": rounds})["game"]


func copy_of(game: Game) -> Game:
	var twin := Game.new()
	twin.data = game.data
	twin.state = game.state.duplicate(true)
	return twin


func end_turns(game: Game, n: int) -> void:
	for i: int in n:
		game.apply({"farm": game.current_farm(), "type": "end_turn"})


func to_season(game: Game, season: int) -> void:
	while Closing.season(game.state) != season:
		end_turns(game, 1)


func refuse(game: Game, move: Variant, reason: String) -> void:
	var before: String = game.state_hash()
	var got: Dictionary = game.apply(move)
	ok(not got["ok"], "sollte abgelehnt werden: %s" % [move])
	same(got["reason"], reason, "Grund für %s" % [move])
	same(game.state_hash(), before, "Zustand nach Ablehnung von %s" % [move])


func accept(game: Game, move: Dictionary) -> Array:
	var got: Dictionary = game.apply(move)
	ok(got["ok"], "sollte gelten: %s, abgelehnt mit %s" % [move, got["reason"]])
	return got["events"]
