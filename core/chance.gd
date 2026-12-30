extends RefCounted
## Chancen in Prozent, nur Ganzzahlen: Grundwert + Summe der Einflüsse, begrenzt durch Unter- und Obergrenze.
## Für alles gedacht, was von Können und Lage abhängt; bisher nutzt es nur der Vogt.
##
## Einfluss in den Daten: {source, when, per, value, answers}
##   source   Herkunft: reputation, distrust, repeat, situation – was sie misst, liefert der Aufrufer
##   when     nähere Bestimmung der Herkunft, sonst ""
##   value    Prozentpunkte je per Einheiten des Messwerts, darf negativ sein
##   answers  Antworten, für die er gilt; leer = alle
## Fähigkeiten (data/…/traits.json): {id, kind: skill|talent|perk, effects: [{on, answers, value}]}.
## Ein Hof trägt davon eine Liste {id, level}; value zählt je Stufe. skill ist die Eigenart, sie steht für sich in nature.

const Talents := preload("res://core/talents.gd")

const KINDS: Array[String] = ["skill", "talent", "perk"]


static func _applies(answers: Array, answer: String) -> bool:
	return answers.is_empty() or answers.has(answer)


## measured: {"source" oder "source:when": Messwert}. Liefert die Teile, die etwas ausmachen, als {source, id, value}.
static func parts(influences: Array, measured: Dictionary, answer: String) -> Array:
	var out: Array = []
	for f: Dictionary in influences:
		if not _applies(f["answers"], answer):
			continue
		var key: String = f["source"] if f["when"] == "" else "%s:%s" % [f["source"], f["when"]]
		var value: int = int(measured.get(key, 0)) * int(f["value"]) / int(f["per"])
		if value != 0:
			out.append({"source": f["source"], "id": f["when"], "value": value})
	return out


## Was Eigenart, Talente und Perks eines Hofs bei on (etwa „bailiff“) beitragen.
static func trait_parts(data: Dictionary, farm: Dictionary, on: String, answer: String) -> Array:
	var out: Array = []
	for own: Dictionary in farm["traits"] + Talents.nature_of(farm):
		var kind: Dictionary = data["traits"].get(own["id"], {})
		var value: int = 0
		for e: Dictionary in kind.get("effects", []):
			if e["on"] == on and _applies(e["answers"], answer):
				value += int(e["value"]) * int(own["level"])
		if value != 0:
			out.append({"source": kind["kind"], "id": own["id"], "value": value})
	return out


## {percent, parts}; parts beginnt mit dem Grundwert. Greift eine Grenze, steht als letzter Teil, was sie ausmacht.
static func total(base: int, all: Array, lo: int, hi: int) -> Dictionary:
	var out: Array = [{"source": "base", "id": "", "value": base}] + all
	var sum: int = out.reduce(func(s: int, p: Dictionary) -> int: return s + int(p["value"]), 0)
	var percent: int = clampi(sum, lo, hi)
	if percent != sum:
		out.append({"source": "limit", "id": "", "value": percent - sum})
	return {"percent": percent, "parts": out}
