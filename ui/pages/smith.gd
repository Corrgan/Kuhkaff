extends RefCounted
## Dorfschmiede: die vier Werkzeuge.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")

const TILE := Vector2(60, 84)
const WORK_ICONS: Dictionary = {"manure": "ui_k_brache", "mow": "ui_k_wiese", "sow": "ui_k_brache", "harvest": "ui_k_roggen"}


static func places(_ui: Object, v: Dictionary) -> Array:
	var have: int = (v["smith"]["tools"] as Array).filter(func(t: Dictionary) -> bool: return t["owned"]).size()
	return [{"id": "smith", "name": Texts.say("UI_PLACE_SMITH"), "voice": ["amboss_klick"], "line": Texts.say("UI_LINE_SMITH", {"n": have, "all": v["smith"]["tools"].size()}), "quick": 0, "look": "", "options": [
		Places.option("tools", "ui_sichel", Texts.say("UI_TOOLS"), {"list": "tools"}, {"hint": Texts.say("UI_TOOLS_HINT")})]}]


static func tiles(ui: Object, v: Dictionary, _list: String) -> Dictionary:
	var out: Dictionary = {"title": Texts.say("UI_PLACE_SMITH"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": [], "size": TILE, "wide": 268.0, "banner": "ui_titel_schmiede"}
	var picked: bool = false
	for t: Dictionary in v["smith"]["tools"]:
		var tool: Dictionary = ui.data["tools"][t["id"]]
		var move: Dictionary = {"type": "buy_tool", "tool": t["id"]}
		var tile: Dictionary = Places.tile(str(t["id"]), Texts.say("TOOL_" + str(t["id"]).to_upper() + "_SHORT"), "tool", {"picture": "ui_bild_" + str(t["id"]), "owned": t["owned"], "price": t["price"], "money": v["me"]["money"],
			"effect": [WORK_ICONS[tool["work"]], tool["batch"], int(ui.data["rules"]["work"][tool["work"]]), tool["days"]],
			"details": [Texts.say("TOOL_" + str(t["id"]).to_upper())] + (t["effects"] as Array).map(func(e: Dictionary) -> String: return Texts.say(e["key"], e["args"])) + ([Texts.say("UI_OWNED")] if t["owned"] else [])})
		if not t["owned"]:
			tile["reason"] = ui.reason_for(move)
			tile["act"] = Places.option("buy", "", Texts.say("UI_BUY"), {"moves": [move]}, {"cost": t["price"]})
			if not picked and tile["reason"] == "":
				picked = true
				out["start"] = out["tiles"].size()
		out["tiles"].append(tile)
	return out
