# Mitmachen

Moin! Kuhkaff ist eine erste spielbare Rohfassung, vieles ändert sich schnell.

- **Ideen und Fehler:** als [Issue](https://github.com/Corrgan/Kuhkaff/issues), auf Deutsch oder Englisch.
- **Größere Änderungen:** bitte erst als Issue absprechen, dann einen Pull Request gegen `main` stellen.
- **Bilder, Töne und Texte:** nur Eigenes oder Material, das zu CC BY-SA 4.0 passt. Bitte die Quelle angeben.
- **Lizenz:** Mit deinem Beitrag stimmst du zu, dass er unter den Lizenzen aus [LIZENZEN.md](LIZENZEN.md) steht.
- **Sicherheitslücken:** bitte nicht als öffentliches Issue, sondern über „Report a vulnerability“ im Reiter „Security“.

## Prüfen

Vor einem Pull Request bitte die Prüfung laufen lassen (Godot 4.8, unter Linux):

```
GODOT=/pfad/zu/godot tools/check.sh
```

Sie prüft genau den mit `git add` vorgemerkten Stand. Für Zwischenstände: `tools/check.sh --lose`. Die Shader werden nur geprüft,
wenn `xvfb-run` installiert ist. Am Ende muss „ALLES IN ORDNUNG“ stehen.
