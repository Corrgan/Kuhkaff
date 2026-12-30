# Den Regelkern erweitern

Vorlagen zum Abgucken: `core/smith.gd` (klein) und `core/office.gd` (Handel zwischen Höfen, Fristen, Pleite).

## Ein neues System anschließen

1. **Daten:** Werte in `data/lehnszeit/<name>.json` oder in `rules.json`. Bauplan in `core/schema.gd` (`LISTS` oder `RULES`), Verweise in
   `_check_links`, Name in die Liste in `assemble` und in `PARTS` von `io/data_loader.gd`. Darf die Liste leer sein: `OPTIONAL`.
2. **Zustand:** Felder je Hof in `_new_farm`, für alle in `_setup` (beide `core/game.gd`). Nur Ganzzahlen, Texte, Wahrheitswerte, Listen, Wörterbücher.
3. **Zug:** Form in `MOVES`, dann `check` und `_execute`. `check` ändert nichts und liefert "" oder den Ablehnungsgrund.
   In `_farm_candidates` oder `_town_candidates` eintragen, sonst fehlt der Zug in `legal_moves`.
4. **Rundenende:** Aufruf in `close_round`, `_insolvency` oder `start_round` (`core/closing.gd`). Meldungen mit `tell`, sonst fehlt Geld im Bericht.
5. **Sicht:** Schlüssel in `core/view.gd`, fertig zum Anzeigen: Preis, Wirkung vorher und nachher, `reason`. Geheimes bleibt draußen.
6. **Computerspieler:** Schritt in `STAGES` und `_plans_<schritt>` in `control/rule_ai.gd`. Liefert Pläne mit Gewinn und Risiko in Pfennig,
   gewählt wird in `waehle`. Eigenheiten als Feld in `characters.json` und `tools/strategies.json`.
7. **Spielstand:** `core/state_check.gd` vergleicht mit einem frischen Stand. Felder mit wechselndem Inhalt gehören in `FREE` und werden dort
   einzeln geprüft. Neues Feld oder neue Bedeutung: `FORMAT` in `core/game.gd` um eins erhöhen. Ältere Stände werden abgelehnt,
   außer `_upgrade` dort hebt sie an.
8. **Texte:** `locale/de.po`: Ereignisse, `REASON_…`, Namen. Die Suche nach Gründen in `tests/test_data.gd` braucht den neuen Dateinamen.
9. **Tests:** `tests/test_<name>.gd` mit Helfern aus `tests/case.gd` (`accept`, `refuse`, `same`). Ränder prüfen, Speichern mittendrin,
   Pleite mittendrin. Neue Pläne in `test_all_plans_are_valid` nennen.
10. **Doku:** `docs/schnittstelle.md`, Offenes nach `docs/offene-regeln.md`.

## Messen

`tools/batch.gd` spielt Partien nur mit Computerhöfen: `-- --games 300 --out out/nachher`. Vorher und nachher mit denselben Startwerten.
`--set rules.contracts.held_max=1` ändert Werte nur für diesen Lauf. `--probe scythe --probed 4` lässt alle Höfe nur dieses Stück kaufen, `--probe none` gar nichts;
`--probe nature:mule` gibt ihnen eine Eigenart, zu vergleichen mit `--probe self`;
der Unterschied je Hof zeigt, was es bringt. Bei 800 Höfen schwankt das Mittel um etwa 10 Groschen, kleinere Unterschiede sagen nichts.

## Bekannte Fallen

- Jeder zusätzliche Wurf verschiebt alle folgenden. Danach sind einzelne Partien nicht mehr vergleichbar, nur noch Mittelwerte.
- Nach dem Laden stehen Schlüssel in anderer Reihenfolge. Nie über Wörterbücher aus dem Zustand laufen, wenn dabei gewürfelt oder gemeldet
  wird, sondern über die Listen aus den Daten.
- Keine Kommazahlen, keine Uhr, kein Zufall von Godot in `core/`; ein Test sucht danach. Erst malnehmen, dann teilen.
- Neue Datenwerte ändern den Prüfwert der Daten, alte Spielstände passen dann nicht mehr.
- Eine neue Ausgabe nimmt Computerspielern Geld weg, das im Herbst für den Grundzins fehlt. `_budget` hält dafür etwas zurück, sonst steigen die Pleiten.
- Computerspieler sehen nur die Sicht. Was die Sicht rechnet, rechnet jeder Zug neu mit; sie bestimmt das Tempo der Probepartien.
- Die Bedienung kennt neue Züge erst, wenn `tests/ui_driver.gd` sie kann. Bis dahin `closed` in `tests/ui_play.gd` setzen.
- Neue Skripte brauchen ihre `.uid`-Datei: einmal `godot --headless --path . --import`, dann mit eintragen.
