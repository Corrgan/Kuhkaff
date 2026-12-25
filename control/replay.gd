extends RefCounted
## Spielt eine Partie aus Startwert und Zügen nach und vergleicht den Prüfwert je Runde.
## Ein Mitschnitt: {config, moves, marks: [{round, moves, hash}], end: {moves, hash}}. Namen der Höfe zählen beim Vergleich nicht mit,
## damit sich ein Fehlerbericht ohne Spielernamen nachspielen lässt.

const Game := preload("res://core/game.gd")
const Canon := preload("res://core/canon.gd")

## Felder in Meldungen, in denen Hofnamen stehen können.
const NAME_ARGS: Array[String] = ["farm", "other", "seller"]


## Tauscht Hofnamen in einem Spielstand, auch in den Meldungen. to fehlt = Namen leeren.
static func rename(state: Dictionary, to: Array = []) -> Dictionary:
	var out: Dictionary = state.duplicate(true)
	var old: Array = out["farms"].map(func(f: Dictionary) -> String: return f["name"])
	for i: int in old.size():
		out["farms"][i]["name"] = "" if to.is_empty() else to[i]
	for list: String in ["report", "sales"]:
		rename_events(out[list], old, to)
	return out


static func rename_events(events: Array, old: Array, to: Array) -> void:
	for e: Dictionary in events:
		for key: String in NAME_ARGS:
			if (e["args"] as Dictionary).has(key):
				var at: int = old.find(e["args"][key])
				if to.is_empty():
					e["args"][key] = ""
				elif at >= 0:
					e["args"][key] = to[at]


static func hash_without_names(state: Dictionary) -> String:
	return Canon.hash_of(rename(state))


## Liefert {ok, reason, round, moves, want, got, game}. Bei einer Abweichung nennen round und moves die erste Stelle.
static func run(data: Dictionary, record: Dictionary) -> Dictionary:
	if typeof(record.get("config")) != TYPE_DICTIONARY or typeof(record.get("moves")) != TYPE_ARRAY or typeof(record.get("marks")) != TYPE_ARRAY:
		return _result("record_broken", 0, 0)
	if record.has("data_hash") and record["data_hash"] != Canon.hash_of(data):
		return _result("save_other_data", 0, 0)
	var made: Dictionary = Game.create(data, record["config"])
	if not made["ok"]:
		return _result(made["reason"], 0, 0)
	var game: Game = made["game"]
	var marks: Dictionary = {}
	for m: Variant in record["marks"] + ([record["end"]] if record.has("end") else []):
		if typeof(m) != TYPE_DICTIONARY or typeof(m.get("moves")) != TYPE_INT or typeof(m.get("hash")) != TYPE_STRING:
			return _result("record_broken", 0, 0)
		marks[m["moves"]] = m["hash"]
	for i: int in range(-1, (record["moves"] as Array).size()):
		var before: int = game.state["round"]
		if i >= 0:
			var got: Dictionary = game.apply(record["moves"][i])
			if not got["ok"]:
				return _result("move_refused", before, i + 1, record["moves"][i], got["reason"], game)
		if marks.has(i + 1):
			var hash_: String = hash_without_names(game.state)
			if hash_ != marks[i + 1]:
				return _result("replay_differs", before, i + 1, marks[i + 1], hash_, game)
	return _result("", game.state["round"], (record["moves"] as Array).size(), "", hash_without_names(game.state), game)


static func _result(reason: String, round_: int, moves: int, want: Variant = "", got: String = "", game: Game = null) -> Dictionary:
	return {"ok": reason == "", "reason": reason, "round": round_, "moves": moves, "want": want, "got": got, "game": game}
