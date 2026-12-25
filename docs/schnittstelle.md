# Schnittstelle zum Spielkern

Für alle, die Bedienung, Netz oder eigene Computerspieler bauen. Der Kern in `core/` kennt keine Szenen, Dateien oder Uhren.
Er nimmt Züge an, rechnet und gibt je Hof eine Sicht heraus.

| Ordner | Aufgabe |
|---|---|
| `core/` | Regeln, Zustand, Sicht. Einstieg: `core/game.gd` |
| `control/` | Wer einen Hof steuert: `human.gd`, `rule_ai.gd`; `session.gd` verbindet sie mit dem Kern |
| `io/` | Daten laden (`data_loader.gd`), Texte (`texts.gd`) |
| `data/lehnszeit/` | alle Zahlen und Inhalte |
| `locale/de.po` | alle Sätze |
| `tools/`, `tests/` | Probepartien und Tests |

Eingebunden wird mit `preload`, es gibt keine globalen Klassennamen. Dadurch läuft alles auch ohne vorherigen Import im Editor.

## Partie anlegen

```gdscript
const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Game := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")

var loaded: Dictionary = Loader.load_epoch("res://data/lehnszeit")      # zweites Argument: Liste von Mod-Ordnern
Texts.setup(loaded["texts"])
if not loaded["ok"]:
	for e in loaded["errors"]: print(Texts.say(e["key"], e["args"]))

var made: Dictionary = Game.create(loaded["data"], {
	"seed": 7,
	"farms": [                                       # 4 bis 8
		{"name": "Hof Achterdiek", "control": "human", "shirt": 0},
		{"name": "Hof Moorkamp", "control": "rule", "character": "geizhals", "shirt": 1},
		{"name": "Hof Windschief", "control": "rule", "character": "zocker", "shirt": 2},
		{"name": "Hof Plietsch", "control": "rule", "character": "kuhnaerrin", "shirt": 3},
	],
	"rounds": 40,                                    # 4 bis 60
	"goal": {"type": "estate"},                      # estate, richest, breeder, race (race braucht "target" in Pfennig)
})
# made = {ok, reason, game}; reason als Satz: Texts.reason(made["reason"])
var session := Session.for_game(made["game"])
```

## Ablauf

`session.step()` fragt den Hof, der dran ist, und führt seine Züge aus. `false` heißt: Es geht gerade nicht weiter, weil ein Mensch
überlegt oder die Partie vorbei ist (`game.is_over()`). Die Bedienung macht je Bild oder je Klick:

```gdscript
session.controllers[0].submit({"farm": 0, "type": "market_day"})   # Zug des Menschen ablegen
while session.step(): pass                                          # bis wieder ein Mensch gefragt ist
show(session.game.view(0))                                          # Anzeige nur aus der Sicht füttern
```

Nach jedem Schritt liegt in `session.last_result` das Ergebnis: `{ok, reason, events}`. `session.log` ist das Zugprotokoll, damit
lässt sich die ganze Partie nachspielen. Sitzen mehrere Menschen an einem Rechner, zeigt `view(n)` immer nur, was Hof n wissen darf.

**Regel:** Die Bedienung liest nie `game.state`. Dort stehen Schmerzgrenzen und echte Kuhwerte.

## Der Kern direkt

| Aufruf | Wirkung |
|---|---|
| `game.view(hof)` | Sicht des Hofs, eigene Kopie |
| `game.legal_moves(hof)` | alle erlaubten Züge; Mengen als `qty_min`/`qty_max`, Gebote als `amount_min`/`amount_max` |
| `game.check(zug)` | `""` oder Grund, ohne etwas zu ändern – für ausgegraute Knöpfe |
| `game.apply(zug)` | führt aus: `{ok, reason, events}`; bei Ablehnung bleibt alles, wie es war |
| `game.current_farm()` | wer dran ist, -1 nach dem Ende |
| `game.to_json()`, `Game.from_json(data, text)` | Speichern und Laden, auch mitten im Feilschen |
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
| `market_day` | – | einmal je Runde; öffnet den Viehmarkt, bringt 3 Blicke und bessere Preise |
| `buy_good`, `sell_good` | `good`, `qty` | immer |
| `hire_laborer` | – | Sommer, Herbst |
| `hire_hand` | – | Herbst, für das ganze Folgejahr |
| `ask_land` | `kind`: „field“ oder „meadow“ | Winter |
| `look` | `cow`, `aspect` („age“, „milk“, „health“, „temper“) | Kuh im Angebot, auch mitten im Feilschen |
| `haggle_buy` | `cow` | eröffnet das Feilschen um eine angebotene Kuh |
| `haggle_sell` | `cow`, `trader`, `disclose` (Liste zugegebener Macken) | eigene Kuh anbieten; was fehlt, gilt als verschwiegen |
| `bid` | `amount` | Bieten; beim Verkauf die eigene Forderung |
| `complain` | `what` (Blick oder Macke) | Meckern; beim Verkauf Loben, dann nur mit einem Blick |
| `silence`, `walk`, `shake` | – | Schweigen, Weggehen, Handschlag |
| `quick_sell_cow` | `cow` | Schnellhandel, kein Markttag nötig |
| `end_turn` | – | nächster Hof; nach dem letzten kommt der Abschluss |

Solange gefeilscht wird, gehen nur `look`, `bid`, `complain`, `silence`, `walk` und `shake`.

## Die Sicht

| Feld | Inhalt |
|---|---|
| `round`, `rounds`, `season` (0 Frühling bis 3 Winter), `year`, `phase`, `current`, `order` | Stand der Partie |
| `weather`, `rumour`, `report` | Neuigkeiten; `report` sind die Meldungen des letzten Abschlusses, nur eigene und öffentliche |
| `harvest_grade` | 0 schlecht, 1 mittel, 2 gut; im Frühling -1 |
| `market` | je Gut `price` in Pfennig, `level` (10000 = üblich), Auf- und Abschlag für diesen Hof |
| `me` | eigener Hof: Geld, Tage, Lager, Felder, Wiesen, Kühe, Gunst, Ansehen, Zins, Lohn |
| `me.cows[]` | bekannte Kühe mit allen Werten; frisch gekaufte (`revealed` = false) nur mit `claims` und `seen` |
| `farms[]` | Öffentliches über alle Höfe, auch `shirt` und `shirt_check` (1 = riesige Karos bis 8 = winzige) |
| `traders[]` | Name, Typ, `place` („market“, „yard:n“, „away“), `buys`, `attitude` (-1 nachtragend, 0, 1 freundlich) |
| `offers[]` | Kühe im Angebot: `claims` = Version des Verkäufers, `seen` = eigene Spannen, `ask` = Forderung |
| `negotiation` | laufendes Feilschen: `price`, `last_bid`, `named`, `silences`, `mood` (3 gut bis 0 am Gehen), `status`; sonst leer |
| `ranking` | nach dem Ende: Liste aus `[Punkte, Hof]` |

## Eine ganze Runde als Beispiel

Echte Ausgabe von `tools/example_round.gd` (Startwert 7, Hof 0 ist ein Mensch). Zeilen mit `{` sind die Züge, eingerückt stehen die
Ereignisse als Satz, mit `#` Auszüge aus der Sicht.

```
# Frühling, Tage 20, 60 Groschen, Der Frühling ist mild. Die Alten trauen dem nicht.
{"cow":1,"farm":0,"type":"care"}
{"cow":2,"farm":0,"type":"care"}
{"crop":"oats","farm":0,"field":2,"type":"sow"}
{"crop":"oats","farm":0,"field":3,"type":"sow"}
{"farm":0,"type":"market_day"}
{"farm":0,"good":"rye","qty":5,"type":"sell_good"}
    Verkauft: 5 Scheffel Roggen für 6 Groschen 11.
# offers[0] = {"ask":982,"blocked":false,"breed":"geest","claims":{"age":23,"health":80,"milk":358,"quirks":[],"temper":85},"color":"COLOR_RED","id":9,"name":"Rosa","seen":{},"trader":5,"weight":190,"yard":false}
{"aspect":"age","cow":9,"farm":0,"type":"look"}
    Zähne von Rosa: zwischen 25 und 37 Jahreszeiten alt.
{"aspect":"health","cow":9,"farm":0,"type":"look"}
    Gang von Rosa: Gesundheit zwischen 48 und 78.
{"aspect":"milk","cow":9,"farm":0,"type":"look"}
    Euter von Rosa: zwischen 237 und 337 Kilo Milch im Jahr.
{"cow":9,"farm":0,"type":"haggle_buy"}
    Base Trine will 81 Groschen 10 für Rosa.
{"farm":0,"type":"complain","what":"health"}
    Base Trine räuspert sich. „Na gut. 71 Groschen 3.“
{"farm":0,"type":"silence"}
    Hm. Base Trine sagt auch: „Hm.“
{"amount":513,"farm":0,"type":"bid"}
    Base Trine nickt. 42 Groschen 9.
# negotiation = {"called_back":false,"cow":9,"last_bid":513,"mode":"buy","mood":2,"named":["health"],"price":513,"silences":1,"status":"agreed","trader":5}
{"farm":0,"type":"shake"}
    Handschlag. Rosa gehört dir, für 42 Groschen 9. Umtausch ausgeschlossen.
{"cow":9,"farm":0,"type":"care"}
{"farm":0,"type":"end_turn"}
# Sommer, 24 Groschen 2, report:
    Magda hat gekalbt. Das Kleine heißt Imke.
    Rosa hat gekalbt. Das Kleine heißt Minna.
    Rosa hat sich eingelebt. Jetzt weiß man, was man gekauft hat. Macken: 0.
    25 Kannen Milch gemolken.
# state_hash = 772b2eba65d7d52a4f17d0bf5648582ed7e6d03792b0e179b48eb769cbd437ef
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

## Befehle

```
godot --headless --path . --script res://tests/run.gd
godot --headless --path . --script res://tools/play.gd -- --seed 7 --farms 4 --story --replay
godot --headless --path . --script res://tools/batch.gd -- --games 300 --farms 4 --lineup characters --out out/probe
```
