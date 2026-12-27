extends "res://tests/case.gd"

const View := preload("res://core/view.gd")


func test_report_for() -> void:
	var report: Array = [
		{"to": -1, "key": "öffentlich", "args": ["a", "b"]},
		{"to": 0, "key": "mein", "args": ["c"]},
		{"to": 1, "key": "anderes", "args": ["d"]},
	]
	var got: Array = View.report_for(report, 0)
	same(got.size(), 2, "nur öffentliche und eigene Meldungen: %s" % [got])
	same(got[0]["key"], "öffentlich", "öffentliche Meldung zuerst")
	same(got[1]["key"], "mein", "eigene Meldung")
	for e: Dictionary in got:
		same(e.keys().size(), 2, "nur key und args: %s" % [e])
		ok("to" not in e and "key" in e and "args" in e, "Schlüssel sind key und args")
	got[0]["args"].append("geändert")
	same(report[0]["args"], ["a", "b"], "args ist eine Kopie, die Eingabe bleibt")
	got[1]["args"][0] = "geändert"
	same(report[1]["args"], ["c"], "args ist eine Kopie, die Eingabe bleibt")
