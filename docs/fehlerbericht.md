# Fehlerbericht

Etwas ist komisch? **F9** drücken, oder im Menü „Fehlerbericht speichern“. Kurz hinschreiben, was passiert ist (darf leer bleiben),
„Speichern“, fertig. Das Spiel zeigt danach die Datei und öffnet auf Wunsch den Ordner.

Verschickt wird nichts. Die Datei `kuhkaff-bericht-….zip` bleibt auf deinem Rechner, bis du sie selbst weitergibst.

## Was drinsteht

| Datei | Inhalt |
|---|---|
| `info.txt` | deine Beschreibung, Spielfassung, Godot, Betriebssystem, Grafik, Auflösung, Eingabegerät |
| `protokoll.txt` | was in dieser Sitzung geschah: Runden, Züge, Prüfwerte, Warnungen, Fehler mit Fundstelle |
| `zuege.json` | Startwert, Regelstand und alle Züge. Damit lässt sich die Partie genau nachspielen |
| `spielstand.json` | der Stand in dem Moment, in dem du F9 gedrückt hast |
| `bild.png` | das Bild davor. Im Fenster siehst du es vorher und kannst es weglassen |

Ohne laufende Partie fehlen `zuege.json` und `spielstand.json`.

## Was nicht drinsteht

Namen von Höfen heißen überall „Spieler 1“, „Spieler 2“ und so weiter, auch auf dem Bild. Benutzername, Rechnername und Adressen
werden entfernt, Pfade auf `user://` und `res://` gekürzt. Was du selbst ins Textfeld schreibst, wird genauso behandelt. Trotzdem lohnt
ein Blick hinein, es sind lauter Textdateien.

## Wenn das Spiel abgestürzt ist

Beim nächsten Start fragt es von selbst, ob daraus ein Bericht werden soll. Der hat dann kein Bild und keinen Spielstand, aber die Züge.

Das Protokoll läuft immer mit. Es bleiben die letzten fünf Sitzungen, jede höchstens etwa 1 MB, im Ordner `user://protokolle`:
unter Linux `~/.local/share/godot/app_userdata/Kuhkaff`, unter Windows `%APPDATA%\Godot\app_userdata\Kuhkaff`.

## Debug-Modus

Einschalten in den Einstellungen oder für einen Start mit `--debug`:

```
./kuhkaff.x86_64 -- --debug
```

Dann schreibt das Protokoll ausführlicher mit, und **F3** blendet ein: Bilder je Sekunde, Runde, Startwert, Prüfwert, Kachel und Baustein
unter dem Zeiger, Name des Knopfs, letztes Eingabegerät. Partien, die im Debug-Modus beginnen, zeigen dort auch Verborgenes wie echte
Milchleistung und geheime Preise. Sie bleiben im Spielstand als Debug-Partie gekennzeichnet.

## Einen Bericht nachspielen

```
godot --headless --path . --script res://tools/replay.gd -- kuhkaff-bericht-….zip
```

Das Werkzeug nimmt auch eine einzelne `zuege.json`. Es vergleicht nach jeder Runde den Prüfwert und nennt die erste Abweichung.
Rückgabewert 0: alles gleich, 1: Abweichung, 2: nicht lesbar oder andere Regeldaten. Am besten vorher den Commit aus `info.txt` auschecken.
