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

## Namensschilder (`ui/yard_tags.gd`)

Jedes anklickbare Gebäude trägt ein kleines Schild, das gewählte statt dessen das große (`yard_place.gd`). Für ein neues Gebäude
braucht es nur ein Zeichen in `ICONS`; Platz und Klickfläche kommen aus seinem Bild (`map.shape_of`). Ein Schild berührt das eigene
Bild und deckt kein fremdes Gebäude, niemanden, kein anderes Schild und keinen Knopf – findet sich so keine Stelle, bleibt es weg.
Kulissen (`map.scenery`) meidet es, solange eine andere Stelle passt. Was die Karte zu einer Stelle sagt, wird ab der Kartenecke
gemerkt, bis sich Ort, Vergrößerung oder Bild ändern (`map.version`).
Schilder sind keine Zonen, damit man die Karte auch an ihnen ziehen kann; wem ein Punkt gehört, sagt `yard.signed(punkt)`.
Feste Figuren erkennt `map.people` am Bildnamen (`…-unten`, Höfe `hof_…`).

## Neuer Ort

Die Orte stehen in `LOCATIONS` in `ui/places.gd`, heute Hof, Stadt, Gutshof, Zimmerei und Schmiede. Gewechselt wird draußen mit LB und RB, mit der Maus
am Kartenwechsler. Ein weiterer Ort braucht:

1. Eine Karte `assets/map_<ort>.json` nach dem Muster der vorhandenen, etwa `assets/map_smithy.json`; `role` der Dinge = Kennung der Plätze. Die vorhandenen
   Karten der Orte schreibt `tools/import_orte.py`.
2. Die Seiten in `ui/pages/<seite>.gd`, wie oben.
3. In `ui/places.gd` ein Eintrag in `LOCATIONS` (`map`, `start`, `pages`) und in `ORDER`, der Reihenfolge für LB und RB.

Den Rest macht die Oberfläche selbst: `game.map_for()` baut die Karte beim ersten Besuch auf, `yard.visit()` wechselt dorthin, Wimpel und RT/LT kennen
die Plätze aller Orte.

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
- `tools/check.sh` lässt als Karten `assets/map.json` und `assets/map_<ort>.json` zu. `tests/test_assets.gd` prüft bei jeder Karte eines Orts, dass sie
  zu einem Eintrag in `LOCATIONS` gehört, der Boden so groß wie die Karte ist und nur bekannte Bilder vorkommen.
- Ein Text in `de.po` ohne Verwendung und ein Zeichen, das eine der beiden Schriften nicht kennt, sind Testfehler. Neue große Zeichen: `MORE_TITLE` in `import_ui.py`.
- Nie zeichnen lassen, ohne `touch()` zu rufen: Gezeichnet wird nur nach einer Änderung.
- Nach einem Zug ist die Sicht erst im nächsten Bild neu (`game._dirty`). Im Test vor dem Prüfen `await hand.settle()`.
- `zones` gilt nur für das zuletzt Gezeichnete, was später dazukommt, liegt oben. Flächen ohne Funktion gehören in `_solid`, sonst klickt man hindurch auf die Karte.
- **Zwei Maßstäbe:** Die Bedienung rechnet mit `scale_now()` (1080p: 4), die Karte steht mit `map_scale()` weiter weg (1080p: 3). Wer etwas an ein Gebäude
  zeichnet, nimmt `_on_screen()` und nie Kartenpunkte direkt; für Abstände auf der Karte `_per_point()`.
- Typisierte Felder: `Array[String]` nimmt kein `[]` aus einem Ausdruck mit `if`, das fällt erst beim Ausführen auf.
- Kachelgröße (`Tiles.SIZE`, `STEP`), Fensterhöhe und Titelbild sind auf den Stall zugeschnitten und müssen für größere Kacheln ins Fenster wandern.
