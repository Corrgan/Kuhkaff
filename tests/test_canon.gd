extends "res://tests/case.gd"


func test_broken_text() -> void:
	var got: Dictionary = Canon.parse("nicht json")
	ok(not got["ok"], "kaputter Text")
	same(got["error"]["key"], "DATA_ERR_JSON", "kaputter Text")


func test_fraction_is_refused() -> void:
	var got: Dictionary = Canon.parse('{"a":[1,2.5]}')
	ok(not got["ok"], "Kommazahl")
	same(got["error"]["key"], "DATA_ERR_FRACTION", "Kommazahl")
	same(got["error"]["args"]["path"], ".a[1]", "Kommazahl")


func test_whole_fraction_becomes_int() -> void:
	var got: Dictionary = Canon.parse('{"a":3.0}')
	ok(got["ok"], "3.0 ist Ganzzahl")
	same(got["value"]["a"], 3, "3.0 wird zur Ganzzahl 3")


func test_to_text_sorts_keys() -> void:
	same(Canon.to_text({"b": 2, "a": 1}), "{\"a\":1,\"b\":2}", "Schlüssel werden sortiert")
