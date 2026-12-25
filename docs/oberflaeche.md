# Oberfläche: wie sie gebaut ist und wie es weitergeht

Alle Felder von Platz, Punkt, Handlung, Fenster und Kachel erklärt der Kopf von `ui/places.gd`. Hier steht, in welcher Reihenfolge man vorgeht.
Grundsatz: `ui/pages/*.gd` beschreiben nur (Sicht hinein, Beschreibung heraus), `ui/yard.gd` wählt und zeichnet, `ui/game.gd` macht die Züge.

## Neues Fenster an einem vorhandenen Gebäude

1. In `ui/pages/<seite>.gd`, `places()`: ein Punkt mit `Places.option(id, Symbol, Text, {"list": "<name>"})`. Höchstens vier Punkte, der erste erledigt alles.
   `quick` = Nummer des Punkts für X. `look` = Fenster, zu dem LB und RB blättern.
2. In derselben Datei, `tiles(ui, v, list)`: das Fenster `{title, shed, noun, tiles, all, start}`, Kacheln mit `Places.tile(…)`. `shed` leer = kein Titelbild.
3. Neues Aussehen einer Kachel: ein Zweig in `ui/tiles.gd`, `draw()`, unter dem Namen aus `face`. Einfache Kacheln brauchen das nicht (`rows`).
4. Texte nach `locale/de.po`, neue Bilder über `tools/import_ui.py` (`save()`), Herkunft in `LIZENZEN.md`.
5. Weg zum Zug in `WHERE` oder `perform()` in `tests/ui_driver.gd` eintragen, dann der Test (unten).

## Neuer Ort

Vorbereitet, aber noch nicht umschaltbar. Es fehlt:
1. Karte `assets/map_<ort>.json` nach dem Muster von `assets/map.json`; `role` der Dinge = Kennung der Plätze. Dazu ein Eintrag in `LOCATIONS`.
2. `ui/map.gd`: `show_view()` liest `fields`, `meadows`, `cows` und `figures` fest aus dem Plan, `yard.gd` `_aim()` liest `home`. An anderen Orten fehlen sie.
3. `ui/game.gd` legt die Karte fest für „yard“ an. Zum Wechseln braucht `map.gd` eine Funktion, die alles abräumt und den neuen Plan aufstellt.
4. `yard.gd`: `location` setzen, Plätze neu bauen, `at` auf `start`. `_turn_page()` tut in der Hofansicht noch nichts, dort gehört der Ortswechsel hin.
5. Wimpel und RT/LT (`open_places()`) kennen nur die Plätze des gezeigten Orts. Für alle Orte muss `places` ortsübergreifend gebaut werden.

## Hinweiszeile, Info, Mengen, Rückfrage

- **Hinweiszeile:** `yard.gd`, `hints()`, je Zustand (`mode`) höchstens vier Einträge `[Tasten, Wort, Tage]`, nur was gerade etwas tut. Die Zeile ist zugleich
  die Bedienung mit der Maus: Aus jedem Eintrag wird eine Fläche `do:<Befehl>` in `zones`. Tastenbilder stehen in `CAPS`.
- **Info (Y halten):** zeigt `hint` des Punkts oder `details` der Kachel, in der Hofansicht `wares` und Zahlen auf den Wimpeln. Kein eigener Zustand, nur `info`.
- **Menge:** `act["count"] = {least, most, start, unit, move, preview}`. `move(n)` liefert den Zug, `preview(n)` zwei Zeilen Text. Schritte: `SMALL_STEP`, `BIG_STEP`.
  Für Geld in Groschen fehlt ein Schritt je Menge (`step`): Geld ist Pfennig, 1 Groschen = 12.
- **Rückfrage:** `act["ask"] = {top, big, bottom}`. Zeichnet eine Kuh, andere Dinge brauchen einen Zweig in `_draw_ask()`.
- **Gründe:** `reason` ist leer oder der fertige Satz, warum es nicht geht. Er kommt aus `ui.reason_for(Zug)`, nie selbst rechnen.

## Test für ein neues Fenster

In `tests/ui_round.gd` eine Funktion, die in der Liste in `_go()` steht. Muster: `await _start(Startwert, Runde, Höfe)`, `await hand.option(Platz, Punkt)`,
`await hand.tile(Kachel)`, dann mit `same()` prüfen, was in `moves()` steht. Immer auch den Abbruch prüfen. Läuft in `check.sh` mit pad und keys. `tests/ui_play.gd`
spielt ganze Partien und vergleicht den Prüfwert mit einer Partie ohne Oberfläche; dafür muss `perform()` jeden Zug kennen, den die Regel-KI macht.

## Bekannte Fallen

- **Arbeitstage:** `ui/pages/fields.gd` liest sie aus `rules["work"]`. Sobald es Werkzeug gibt, muss es `me["work"]` sein, sonst stimmen sie nicht mehr.
- `tools/check.sh` lässt als Karte nur `assets/map.json` zu und `tests/test_assets.gd` prüft nur diese. Beides für neue Karten erweitern.
- Ein Text in `de.po` ohne Verwendung und ein Zeichen, das eine der beiden Schriften nicht kennt, sind Testfehler. Neue große Zeichen: `MORE_TITLE` in `import_ui.py`.
- Nie zeichnen lassen, ohne `touch()` zu rufen: Gezeichnet wird nur nach einer Änderung.
- Nach einem Zug ist die Sicht erst im nächsten Bild neu (`game._dirty`). Im Test vor dem Prüfen `await hand.settle()`.
- `zones` gilt nur für das zuletzt Gezeichnete, was später dazukommt, liegt oben. Flächen ohne Funktion gehören in `_solid`, sonst klickt man hindurch auf die Karte.
- **Zwei Maßstäbe:** Die Bedienung rechnet mit `scale_now()` (1080p: 4), die Karte steht mit `map_scale()` weiter weg (1080p: 3). Wer etwas an ein Gebäude
  zeichnet, nimmt `_on_screen()` und nie Kartenpunkte direkt; für Abstände auf der Karte `_per_point()`.
- Typisierte Felder: `Array[String]` nimmt kein `[]` aus einem Ausdruck mit `if`, das fällt erst beim Ausführen auf.
- Kachelgröße (`Tiles.SIZE`, `STEP`), Fensterhöhe und Titelbild sind auf den Stall zugeschnitten und müssen für größere Kacheln ins Fenster wandern.

## Vorschlag: yard.gd teilen, bevor Fenster dazukommen

Zuerst nur verschieben, Verhalten gleich, Tests grün, eigener Commit. Zeilen nach heutigem Stand:

| Datei | Inhalt | Zeilen |
|---|---|---|
| `ui/yard.gd` | Zustand, Ablauf, Befehle, Eingaben, Kartenausschnitt (`_aim`) | 1–686 |
| `ui/yard_rim.gd` | Rand: Leiste, Porträt, Wimpel, Feierabend, Tastenbilder, Hinweiszeile, Meldung | 766–995 |
| `ui/yard_place.gd` | am Gebäude: Schild, Vorräte, Auswahl, Sprechblase | 998–1056, 1184–1200 |
| `ui/yard_window.gd` | Kachelfenster: Maße, Rollen, Streifen, Pfeile, Rückfrage, Menge, Erklärung | 698–729, 1059–1181 |

Die drei Zeichner bekommen `yard` übergeben, lesen seinen Zustand und tragen nur `zones` und `_solid` ein. `hints()` bleibt in `yard.gd`, weil es zu den Befehlen
gehört. Reihenfolge: erst `yard_window.gd`, dort kommt am meisten dazu.
