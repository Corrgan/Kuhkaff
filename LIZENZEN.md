# Lizenzen

Kuhkaff steht unter zwei Lizenzen:

- **Programm** (alle Skripte, Szenen und Projektdateien): MIT-Lizenz, siehe [LICENSE](LICENSE).
- **Bilder, Töne und Texte** (auch Übersetzungen, Dokumentation sowie die erfundenen Namen und Sprüche in den
  Datendateien): Creative Commons Namensnennung – Weitergabe unter gleichen Bedingungen 4.0 International
  (CC BY-SA 4.0), siehe [LICENSE-CC-BY-SA-4.0.txt](LICENSE-CC-BY-SA-4.0.txt) und die
  [deutsche Kurzfassung](https://creativecommons.org/licenses/by-sa/4.0/deed.de).

Das Spiel läuft mit der [Godot Engine](https://godotengine.org/license/) (MIT-Lizenz). Ihr Lizenzhinweis muss fertigen
Spielpaketen beiliegen.

Im Einzelnen:

| Was | Woher | Lizenz |
|---|---|---|
| `assets/art/`, die Karten `assets/map.json` und `assets/map_*.json`, die Bildtabellen `assets/graphics.json` und `assets/graphics_*.json` | eigene Zeichnungen für Kuhkaff, auch die Oberfläche in `assets/art/oberflaeche/` mit ihren zwei handgesetzten Bitmap-Schriften, samt Karten und Bildtabellen dazu | CC BY-SA 4.0 |
| darin die Hofleute: `bauer-*`, `jungbauer-*`, `baeuerin-*`, `oma-*`, `auflage-*` (Hüte, Haare, Bärte) und `arm-*` in `assets/art/lehnszeit/`, `portraet-grund.png` in `assets/art/oberflaeche/` | eigene Zeichnungen für Kuhkaff, mit eigenen Skripten Punkt für Punkt gesetzt, ohne Bildgenerator und ohne fremde Vorlage | CC BY-SA 4.0 |
| `assets/audio/`: Tieraufnahmen, Amboss, Tür, Forke, Wetzstein, Markt | [BigSoundBank](https://bigsoundbank.com), Joseph Sardin und Pablo Bergel, zugeschnitten und angeglichen | CC0 |
| `assets/audio/schleife_hof_sommer.ogg` | Mischung: Wind, Laub, Grillen und Vögel selbst erzeugt, dazu leise eingemischt `kuh_2.wav`, `huhn_2.wav` und `kuh_3.wav` ([BigSoundBank](https://bigsoundbank.com), Joseph Sardin) | selbst erzeugter Anteil und Mischung CC BY-SA 4.0, die Aufnahmen darin CC0 |
| `assets/audio/`: alle übrigen Töne | selbst berechnet (Liste in [assets/audio/QUELLEN.md](assets/audio/QUELLEN.md)) | CC BY-SA 4.0 |
| `assets/fonts/DejaVu*.ttf` | [DejaVu Fonts](https://dejavu-fonts.github.io/), aus dem Debian-Paket `fonts-dejavu` | [Bitstream-Vera- und Arev-Lizenz](assets/fonts/LICENSE-DejaVu.txt), Änderungen gemeinfrei |
| `data/sprueche.json` | überlieferte Redensarten, eigene Auswahl | Auswahl CC BY-SA 4.0, die Sprüche selbst sind Volksgut |
| Zufallsgenerator `core/rng.gd` | Verfahren sfc32 von Chris Doty-Humphrey, eigener Code | Verfahren gemeinfrei, Code MIT |
