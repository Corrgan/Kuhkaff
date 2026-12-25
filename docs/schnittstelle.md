# Schnittstelle zum Spielkern

Für alle, die Bedienung, Netz oder eigene Computerspieler bauen. Der Kern in `core/` kennt keine Szenen, Dateien oder Uhren.
Er nimmt Züge an, rechnet und gibt je Hof eine Sicht heraus.

| Ordner | Aufgabe |
|---|---|
| `core/` | Regeln, Zustand, Sicht. Einstieg: `core/game.gd` |
| `control/` | Wer einen Hof steuert: `human.gd`, `rule_ai.gd`; `session.gd` verbindet sie mit dem Kern |
| `io/` | Daten laden (`data_loader.gd`), Texte (`texts.gd`), Spielstände (`saves.gd`), Protokoll und Fehlerbericht (`journal.gd`, `report.gd`, `privacy.gd`; siehe [fehlerbericht.md](fehlerbericht.md)) |
| `ui/` | die Bedienung; Einstieg `ui/main.gd`, die laufende Partie steckt in `ui/match.gd` |
| `assets/` | Bilder und Schriften, siehe „Bilder austauschen“ |
| `data/lehnszeit/` | alle Zahlen und Inhalte |
| `locale/de.po` | alle Sätze |
| `tools/`, `tests/` | Probepartien und Tests |

Eingebunden wird mit `preload`, es gibt keine globalen Klassennamen. Dadurch läuft alles auch ohne vorherigen Import im Editor.

## Partie anlegen

```gdscript
const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Session := preload("res://control/session.gd")

var loaded: Dictionary = Loader.load_epoch("res://data/lehnszeit")      # zweites Argument: Liste von Mod-Ordnern
Texts.setup(loaded["texts"])
if not loaded["ok"]:
	for e in loaded["errors"]: print(Texts.say(e["key"], e["args"]))

var made: Dictionary = Session.start(loaded["data"], {
	"seed": 7,
	"farms": [                                       # 4 bis 8
		{"name": "Hof Achterdiek", "control": "human", "shirt": 0},
		{"name": "Hof Moorkamp", "control": "rule", "character": "geizhals", "shirt": 1},
		{"name": "Hof Windschief", "control": "rule", "character": "zocker", "shirt": 2},
		{"name": "Hof Plietsch", "control": "rule", "character": "kuhnaerrin", "shirt": 3},
	],
	"rounds": 40,                                    # 4 bis 60
	"goal": {"type": "estate"},                      # estate, richest, breeder, race (race braucht "target" in Pfennig)
	"debug": false,                                  # true: Verborgenes ist über game.hidden() lesbar, die Partie bleibt gekennzeichnet
})
# made = {ok, reason, session}; reason als Satz: Texts.reason(made["reason"])
var session: Session = made["session"]
```

## Ablauf

`session.step()` fragt den Hof, der dran ist, und führt seine Züge aus. `false` heißt: Es geht gerade nicht weiter, weil ein Mensch
überlegt oder die Partie vorbei ist (`game.is_over()`). Die Bedienung macht je Bild oder je Klick:

```gdscript
session.controllers[0].submit({"farm": 0, "type": "care", "cow": 1})  # Zug des Menschen ablegen
while session.step(): pass                                          # bis wieder ein Mensch gefragt ist
show(session.game.view(0))                                          # Anzeige nur aus der Sicht füttern
```

Nach jedem Schritt liegt in `session.last_result` das Ergebnis: `{ok, reason, events}`. `session.log` ist das Zugprotokoll, damit
lässt sich die ganze Partie nachspielen: `control/replay.gd`, Werkzeug `tools/replay.gd`. Was eine Sitzung mit `Session.start` begonnen hat,
steht in `session.origin`, und `session.marks` sammelt je Runde einen Prüfwert (ohne Hofnamen gerechnet). Sitzen mehrere Menschen an einem Rechner, zeigt `view(n)` immer nur, was Hof n wissen darf.

**Regel:** Die Bedienung liest nie `game.state`. Dort stehen geheime niedrigste Preise und echte Kuhwerte.

## Der Kern direkt

| Aufruf | Wirkung |
|---|---|
| `game.view(hof)` | Sicht des Hofs, eigene Kopie |
| `game.legal_moves(hof)` | alle erlaubten Züge; Zahlen als Bereich (`qty_min`/`qty_max`, ebenso `amount`, `price`, `floor`), Kühe einzeln |
| `game.check(zug)` | `""` oder Grund, ohne etwas zu ändern – für ausgegraute Knöpfe |
| `game.apply(zug)` | führt aus: `{ok, reason, events}`; bei Ablehnung bleibt alles, wie es war |
| `game.current_farm()` | wer dran ist, -1 nach dem Ende |
| `game.to_json()`, `Game.from_json(data, text)` | Speichern und Laden, auch mitten in einer Runde |
| `session.to_data()`, `Session.from_data(data, stand)` | dasselbe samt Zugprotokoll und Gedächtnis der Computerhöfe |
| `game.hidden()` | wahre Werte und geheime Preise, nur in Debug-Partien, sonst leer |
| `game.state_hash()` | Prüfwert: gleicher Startwert und gleiche Züge ergeben denselben |

Geld ist immer in Pfennig (12 = 1 Groschen), Alter in Jahreszeiten. `Texts.money(231)` ergibt „19 Groschen 3“.
Ereignisse und Meldungen haben die Form `{key, args}` und werden mit `Texts.say(key, args)` zum Satz.
Züge aus JSON vorher durch `Canon.parse` (`core/canon.gd`) schicken, denn Godot macht aus JSON-Zahlen Kommazahlen, und die lehnt der Kern ab.

## Züge

Jeder Zug trägt `farm` und `type`. Fehlende oder zusätzliche Felder führen zur Ablehnung.

| type | Felder | Wann |
|---|---|---|
| `sow` | `field`, `crop` („oats“, „rye“) | Hafer im Frühling, Roggen im Herbst |
| `harvest`, `mow` | `field` bzw. `meadow` | Sommer |
| `manure` | `field` | immer, wenn genug Mist da ist |
| `care` | `cow` | jede erwachsene Kuh, jede Runde |
| `corvee` | `mode`: „work“ oder „pay“ | Sommer, Herbst |
| `buy_good`, `sell_good` | `good`, `qty` | immer |
| `hire_laborer` | – | Sommer, Herbst |
| `hire_hand` | – | Herbst, für das ganze Folgejahr |
| `ask_land` | `kind`: „field“ oder „meadow“ | Winter |
| `buy_cows` | `cows` (Liste) | kauft eine oder mehrere angebotene Kühe zum genannten Preis, alle oder keine |
| `bid_cow` | `cow`, `amount` | das eine Gegengebot je Kuh und Runde; die Antwort kommt sofort als Ereignis |
| `look` | `cow` | genauer ansehen, 1 Arbeitstag |
| `sell_cows` | `cows` (Liste) | sofort an den Viehmarkt; jede drückt den Preis für die nächste |
| `list_cow` | `cow`, `price`, `floor`, `told` | anderen Höfen anbieten; `told` sind die genannten Macken, der Rest gilt als verschwiegen. Noch einmal ändert das Angebot |
| `unlist_cow` | `cow` | Angebot zurückziehen |
| `bailiff` | `answer`: „honest“, „bad_year“, „hide_cow“, „ham“ | Herbst, einmal; gewürfelt wird sofort, gezahlt beim Abschluss. Wer nichts sagt, zahlt ehrlich |
| `end_turn` | – | nächster Hof; nach dem letzten kommt der Abschluss |

Auf ein Gegengebot folgt `BID_YES` (gekauft), `BID_NO` (genannter Preis gilt weiter) oder `BID_INSULT` (diese Kuh ist für diesen Hof
in dieser Runde weg). Verkauft ein Hof an einen anderen, erfährt er es im Bericht des nächsten Abschlusses (`CLOSE_COW_SOLD`).

## Die Sicht

| Feld | Inhalt |
|---|---|
| `round`, `rounds`, `season` (0 Frühling bis 3 Winter), `year`, `phase`, `current`, `order` | Stand der Partie |
| `weather`, `rumour`, `report` | Neuigkeiten; `report` sind die Meldungen des letzten Abschlusses, nur eigene und öffentliche |
| `harvest_grade` | 0 schlecht, 1 mittel, 2 gut; im Frühling -1 |
| `market` | je Gut `price` in Pfennig, `level` (10000 = üblich), Auf- und Abschlag für diesen Hof |
| `me` | eigener Hof: Geld, Tage, Lager, Felder, Wiesen, Kühe, Gunst, Ansehen, Zins, Lohn |
| `me.cows[]` | bekannte Kühe mit allen Werten, `day_price` (zahlt der Markt heute) und `sale` ({} oder `price`, `floor`, `told`); frisch gekaufte (`revealed` = false) nur mit `info`, dem Wissen vom Kauf |
| `bailiff` | nur im Herbst, sonst {}. Vor der Antwort `choices[]`: `id`, `safe`, `percent` (genau damit wird gewürfelt), `parts` (woraus sich die Chance ergibt), `good`/`bad` = was zu zahlen ist, wenn es klappt oder nicht. Danach `answer`, `caught` und `bill` |
| `farms[]` | Öffentliches über alle Höfe, auch `shirt` und `shirt_check` (1 = riesige Karos bis 8 = winzige) |
| `traders[]` | Name, Typ, `attitude` (-1 nachtragend, 0, 1 freundlich) |
| `offers[]` | alles, was zu haben ist. Vom Markt: `trader` ≥ 0, von einem Hof: `owner` ≥ 0. `adult` = kein Kalb, `ask` = genannter Preis, `spans` = Alter, Milch, Gesundheit und nach dem Hinsehen Gemüt als `from`/`to`, mit `said` = nur laut Verkäufer, `told` = zugegebene, `found` = selbst entdeckte Macken, dazu `looked`, `bid_done`, `blocked` |
| `ranking` | nach dem Ende: Liste aus `[Punkte, Hof]` |

`bill` ist die Rechnung des Vogts in Pfennig: `rent` (gezahlter Zins), `fine` (Strafe), `cost` (Schinken), `total` als Summe und `cut` als
Nachlass. Chancen, Misstrauen und die Antwort eines Hofs sehen andere nicht, nur wer erwischt wurde, steht im Dorftratsch.

Der niedrigste Preis (`floor`) steht nur in der Sicht des Hofs, der ihn festgelegt hat. `tests/test_trade.gd` und `tests/test_view.gd` wachen darüber.

## Chancen und Fähigkeiten

`core/chance.gd` rechnet eine Chance aus einem Grundwert und einer Liste von Einflüssen, alles in ganzen Prozentpunkten und zwischen
Unter- und Obergrenze. Jeder Einfluss hat eine Herkunft: `skill`, `talent`, `perk`, `reputation`, `distrust`, `repeat` oder `situation`.
Bisher nutzt das nur der Vogt: Grundwerte in `answers.json`, Einflüsse und Grenzen in `rules.json` unter `bailiff`.

Jeder Hof trägt im Spielstand die Liste `traits` aus `{id, level}`, zurzeit immer leer. Was eine Fähigkeit bewirkt, stünde in `traits.json`:

```json
{"id": "silver_tongue", "kind": "talent", "effects": [{"on": "bailiff", "answers": [], "value": 12}]}
```

`on` nennt, wofür es gilt, `answers` schränkt auf einzelne Antworten ein (leer = alle), `value` gilt je Stufe und darf negativ sein.
Der Name einer Fähigkeit ist ihr Textschlüssel `TRAIT_…`.

## Eine ganze Runde als Beispiel

Echte Ausgabe von `tools/example_round.gd` (Startwert 7, Hof 0 ist ein Mensch). Zeilen mit `{` sind die Züge, eingerückt stehen die
Ereignisse als Satz, mit `#` Auszüge aus der Sicht.

```
# Frühling, Tage 20, 60 Groschen, Der Frühling ist mild. Die Alten trauen dem nicht.
{"cow":1,"farm":0,"type":"care"}
{"cow":2,"farm":0,"type":"care"}
{"crop":"oats","farm":0,"field":2,"type":"sow"}
{"crop":"oats","farm":0,"field":3,"type":"sow"}
{"farm":0,"good":"rye","qty":5,"type":"sell_good"}
    Verkauft: 5 Scheffel Roggen für 6 Groschen 11.
# offers[0] = {"adult":true,"ask":876,"bid_done":false,"blocked":false,"breed":"geest","color":"COLOR_RED","found":[],"id":9,"looked":false,"name":"Rosa","owner":-1,"spans":{"age":{"from":12,"said":true,"to":24},"health":{"from":75,"said":true,"to":100},"milk":{"from":240,"said":false,"to":320}},"told":[],"trader":5,"weight":190}
{"cow":9,"farm":0,"type":"look"}
    Rosa genau angesehen. Rosa hat zurückgeguckt.
# offers[0] = {"adult":true,"ask":876,"bid_done":false,"blocked":false,"breed":"geest","color":"COLOR_RED","found":[],"id":9,"looked":true,"name":"Rosa","owner":-1,"spans":{"age":{"from":33,"said":false,"to":38},"health":{"from":62,"said":false,"to":74},"milk":{"from":293,"said":false,"to":320},"temper":{"from":70,"said":false,"to":95}},"told":[],"trader":5,"weight":190}
{"amount":700,"cow":9,"farm":0,"type":"bid_cow"}
    „Joa.“ Base Trine schlägt ein: Rosa für 58 Groschen 4.
{"cow":1,"farm":0,"floor":889,"price":1066,"told":[],"type":"list_cow"}
    Magda steht zum Verkauf, für 88 Groschen 10. Jetzt müssen die Nachbarn nur noch gucken.
{"cow":9,"farm":0,"type":"care"}
{"farm":0,"type":"end_turn"}
# Sommer, 8 Groschen 7, report:
    Rosa hat sich eingelebt. Jetzt weiß man, was man gekauft hat. Macken: 0.
    25 Kannen Milch gemolken.
    Gegessen: 6 Scheffel Roggen.
# state_hash = 3582e75807a884c3042e15acd37c8cf18e677306cf77719d16e9b5a73cf4e3b3
```

## Eigene Steuerung einhängen

`control/controller.gd` hat zwei Funktionen: `next_moves(view)` liefert Züge oder ein leeres Array für „noch nicht so weit“,
`rejected(move, reason)` meldet eine Ablehnung. Ein Netz- oder Modellspieler rechnet im Hintergrund und liefert so lange `[]`.
Einhängen: `session.controllers[2] = MeineSteuerung.new()`.

Die Regel-KI trennt `plaene(view)` (gültige Möglichkeiten mit geschätztem Gewinn und Risiko) und `waehle(view, plaene)` (Nummer des
gewählten Plans). Ein Sprachmodell ersetzt später nur `waehle` und fällt bei Zeitablauf auf die Regelwahl zurück. Eingebaut ist keins.

## Daten und Mods

Ein Mod ist ein Ordner mit JSON-Dateien, die so heißen wie die in `data/lehnszeit/`. Listeneinträge mit bekannter `id` ändern einzelne
Felder, neue kommen dazu. In `rules.json` und `names.json` genügt das geänderte Feld. Eigene Sätze gehören in `locale_de.json`.
Beim Laden wird alles gegen `core/schema.gd` geprüft. Skripte, `.tres` und `.pck` lädt das Spiel aus Mods nicht.

## Bilder austauschen

`assets/graphics.json` ordnet jedem Namen seine Dateien in `assets/art/` zu. Größe, Fußpunkt, Vergrößerung und Bewegungen stehen dort
und nicht im Programm. Wer ein PNG ersetzt, ändert nur diesen Eintrag. Die Felder erklärt der Kopf von `ui/art.gd`.
`assets/map.json` legt fest, was wo auf der Karte steht; `things` darf beliebig lang werden, `in` begrenzt etwas auf Jahreszeiten (0 bis 3).

Häuser, Pflanzen, Leute, Tiere, Boden und Wetter kommen aus den Bausteinen der Zeichner. `python3 tools/import_art.py <Ordner>` holt alles, was
die Karte nennt, nach `assets/art/lehnszeit/` und schreibt `assets/graphics_lehnszeit.json` neu. Beides nicht von Hand ändern. Wege und Wasser
stehen in `land` als Rasterpunkte (x = 16 · (i − j), y = 8 · (i + j)). Das Werkzeug bricht ab, wenn ein Weg am Wasser liegt, ein Feld
den Weg berührt oder ein Bild nicht zu seinen Maßen passt.

Wer für welchen Hof auf der Karte steht, regelt `FARMERS` in dem Werkzeug. Das Hemd bekommt die Hoffarbe, gefärbt wird nur unter der Maske
(`masks`). Die Karos zeigen den Besitz aus der Sicht (`shirt_check`): Stufe 1 und 2 groß, 3 und 4 mittel, ab 5 klein. Kühe haben die Gestalt
ihrer Rasse, die Fellfarbe wird getauscht. Welche Haltung ein Platz auf der Weide bekommt, steht in `cow_poses` der Karte.

Filme wie der Besuch des Vogts sind Bilderbögen (`vogt_*`): Bilder nebeneinander, `columns` je Zeile, `count` insgesamt. Dort steht auch,
wann wer spricht (`says`) und wann welcher Betrag aufsteigt (`pays`).
Das Karo des Vogts bleibt am Bildschirm stehen. Im Bild steht dafür nur Merkfarbe, das Muster zeichnet `ui/plaid.gdshader` nach dem
Eintrag `plaid`: Feldgröße, Farben und das Überkaro mit Abstand, Dicke und Lage, alles in Bildpixeln und je Figur einstellbar.
Einen Betrag mit Münze lässt `ui/amount.gd` aufsteigen: Pfennig, Farbe, Startpunkt. Ausgaben bekommen ein Minus, Einnahmen ein Plus.
Fehlt der Eintrag `bild_handel`, bleibt der Streifen im Handelsfenster leer, sonst ändert sich nichts.
Zu jedem PNG gehört eine `.import`-Datei mit `importer="keep"`, damit Godot die Rohdatei ins fertige Spiel legt.

## Orte und Bedienung des Hofs

`ui/places.gd` beschreibt, was auf einem Ort auszuwählen ist: Ort → Plätze (Gebäude, Land) → Punkte der Auswahl → Kachelfenster. Der Kopf
der Datei erklärt alle Felder. Die Seiten in `ui/pages/` bauen diese Beschreibung aus der Sicht des Hofs, `ui/yard.gd` zeichnet und bedient sie.
Ein neuer Ort ist ein Eintrag in `LOCATIONS` mit Karte, Startplatz und Seiten. Die Kennung eines Platzes ist die Rolle (`role`) auf der Karte.

`ui/hands.gd` macht aus Tasten, Sticks und Triggern einzelne Befehle, `ui/rumble.gd` ist die einzige Stelle für Vibration. Gezeichnet
wird in Punkten: Ein Punkt ist so groß wie ein Kartenpunkt bei passendem Zoom. Rahmen, Symbole, Tasten und Schriften stehen in
`assets/graphics_oberflaeche.json`; `python3 tools/import_ui.py <Ordner der Entwürfe>` schreibt sie neu. Wie ein neues Fenster oder ein neuer Ort
dazukommt, steht in `docs/oberflaeche.md`.

## Befehle

```
GODOT=/pfad/zu/godot tools/check.sh                      # alles prüfen, Pflicht vor jedem Commit
godot --path .                                           # spielen
godot --headless --path . --script res://tests/run.gd
godot --headless --path . --script res://tests/ui_play.gd -- --device keys   # ganze Partie nur über Eingaben: mouse, keys, pad
godot --headless --path . --script res://tests/ui_round.gd -- --device pad   # jede Tätigkeit auf dem Hof, Trigger, Vibration: pad, keys
godot --headless --path . --script res://tools/replay.gd -- bericht.zip      # Fehlerbericht nachspielen
GODOT=/pfad/zu/godot tools/package.sh                    # Pakete für Linux und Windows nach out/paket/
godot --headless --path . --script res://tools/play.gd -- --seed 7 --farms 4 --story --replay
godot --headless --path . --script res://tools/bailiff.gd                    # lohnt sich Schummeln beim Vogt?
godot --headless --path . --script res://tools/batch.gd -- --games 300 --farms 4 --lineup characters --out out/probe
```
