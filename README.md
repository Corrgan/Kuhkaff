# Kuhkaff

> „Liebe vergeht, Hektar besteht!“

Ein rundenbasierter Wirtschaftssimulator im Geist der deutschen WiSims der 90er und 2000er. Du fängst mit einem kleinen
Hof an, beackerst Felder, versorgst das Vieh und handelst auf dem Viehmarkt mit Kühen, die Macken haben, mit einem Gegengebot
je Kuh. Die Wirtschaft ist ernst gemeint, der Humor ist trocken und norddeutsch.

**Stand: erste spielbare Rohfassung.** Eine Partie Lehnszeit über 40 Runden lässt sich mit 4 bis 8 Höfen von Anfang bis Ende
spielen, allein gegen Computerhöfe oder reihum an einem Gerät. Regeln, Zahlen und Bilder ändern sich noch.

**Bilder und Töne:** Neue und geänderte Bilder und Töne seit der ersten Rohfassung liegen nicht in diesem Repo. Das Spiel startet auch
ohne sie, zeigt aber an manchen Stellen nichts oder ein älteres Bild. Tests, die diese Dateien brauchen, schlagen hier fehl.

## Was es werden soll

- **Epochen:** ein erfundenes Land vom Mittelalter bis heute. Eine Partie spielt in einer Epoche, zuerst kommt die
  Lehnszeit.
- **Kuhhandel:** ein Handelsfenster für Kauf und Verkauf. Kühe genauer ansehen, je Kuh ein Gegengebot machen. Jede Kuh ist
  ein Einzelstück.
- **Familie und Hof:** Der Hof wird vererbt, und aus ihm wächst nach und nach ein Dorf.
- **4 bis 8 Höfe:** gemeinsam an einem Bildschirm, freie Plätze übernehmen Computerspieler. Übers Netz später.
- **Fürs Wohnzimmer:** spielbar mit Maus und Tastatur oder mit Controller.
- **Zum Umbauen:** Preise, Kühe, Sprüche und Bilder liegen in einfachen Dateien und lassen sich austauschen.

## Technik

[Godot 4.8](https://godotengine.org/) mit GDScript, geplant für Linux und Windows.

## Starten

Gebraucht wird [Godot 4.8](https://godotengine.org/). Im Projektordner:

```
godot --headless --path . --import   # einmalig
godot --path .
```

## Mitmachen

Ideen und Fehler gern als [Issue](https://github.com/Corrgan/Kuhkaff/issues). Vor größeren Änderungen bitte erst kurz
absprechen. Mehr steht in [CONTRIBUTING.md](CONTRIBUTING.md).

## Lizenz

Programm: [MIT](LICENSE). Bilder, Töne und Texte: [CC BY-SA 4.0](LICENSE-CC-BY-SA-4.0.txt).
Einzelheiten in [LIZENZEN.md](LIZENZEN.md).

Wie man spielt, steht in der [Anleitung](docs/anleitung.md).

## Danke

Die Tieraufnahmen und viele Handgriffe stammen von Joseph Sardin und Pablo Bergel, bereitgestellt unter CC0 auf
[BigSoundBank](https://bigsoundbank.com). Einzelheiten in [assets/audio/QUELLEN.md](assets/audio/QUELLEN.md).
