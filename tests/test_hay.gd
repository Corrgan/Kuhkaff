extends "res://tests/case.gd"
## Was die Oberfläche als Heubedarf nennt, reicht im Winter wirklich.

const CowsPage := preload("res://ui/pages/cows.gd")


func test_shown_hay_is_enough() -> void:
	var data: Dictionary = epoch()
	var winters: Array = data["weather_by_id"].keys().filter(func(id: String) -> bool: return int(data["weather_by_id"][id]["season"]) == Closing.WINTER)
	same(winters.size(), 3, "drei Winterwetter")
	for weather: String in winters:
		for level: int in [0, 1, 2]:
			for start: int in range(1, 11):
				var game: Game = new_game(start)
				for farm: Dictionary in game.state["farms"]:
					farm["money"] = 100000
					farm["stock"]["rye"] = 100
				to_season(game, Closing.WINTER)
				game.state["weather"] = weather
				var mine: Dictionary = game.state["farms"][0]
				# Genug Kühe, dass falsches Runden und vergessener Verderb auffallen, eine davon ein bekannter Vielfraß.
				while (mine["cows"] as Array).size() < 9:
					var more: Dictionary = mine["cows"][0].duplicate(true)
					more["id"] = game.state["next_id"]
					game.state["next_id"] += 1
					mine["cows"].append(more)
				mine["cows"][1]["quirks"] = ["glutton"]
				mine["cows"][1]["revealed"] = true
				if level > 0:
					mine["traits"].append({"id": "hay_saver", "level": level})
				var need: int = CowsPage.winter_hay(data, game.view(0))
				mine["stock"]["hay"] = need
				# Unbekannte Macken dürfen die Anzeige danebenliegen lassen, hier soll nur das Sichtbare zählen.
				for cow: Dictionary in mine["cows"]:
					if not cow["revealed"]:
						cow["quirks"] = cow["info"]["found"].duplicate()
				game.state["report"] = []
				Closing.close_round(game.data, game.state)
				var hungry: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_HUNGRY" and int(e["to"]) == 0)
				same([hungry.size(), mine["stock"]["hay"]], [0, 0], "%s, Heusparer %d, Start %d: %d Fuder" % [weather, level, start, need])
