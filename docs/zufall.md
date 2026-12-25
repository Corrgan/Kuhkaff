# Zufallsgenerator

Der Kern benutzt **sfc32** (Chris Doty-Humphrey, PractRand, gemeinfrei), umgesetzt in `core/rng.gd`. Godots eigener Generator
kommt nicht vor, weil sein Verfahren sich zwischen Versionen ändern darf. Dann ließen sich alte Partien nicht mehr nachrechnen.

Zustand: vier Zahlen `a, b, c, d` mit je 32 Bit, gespeichert als `state.rng`. Ein Schritt, alles auf 32 Bit gekürzt:

```
t = a + b + d
d = d + 1
a = b ^ (b >> 9)
b = c + (c << 3)
c = ((c << 21) | (c >> 11)) + t
Ergebnis: t
```

Startwert `s` (64 Bit): `a = 0, b = untere 32 Bit, c = obere 32 Bit, d = 1`, danach 12 Schritte verwerfen.

`roll(n)` liefert 0 bis n-1. Werte aus dem unvollständigen Rest oben werden verworfen und neu gezogen, damit keine Zahl bevorzugt wird.

Prüfwerte (erste fünf Zahlen), getrennt in Python nachgerechnet:

| Startwert | Zahlen |
|---|---|
| 1 | 2012149540, 1872316204, 1707632675, 1779833415, 2026416846 |
| 42 | 1264412219, 1947509147, 3919439299, 1251167922, 656401615 |
| -1 | 3339006752, 3678934910, 3081961671, 2370706465, 17438958 |

Computerspieler ziehen nicht aus diesem Zustand. Sie haben einen eigenen, abgeleitet aus `public_code`, Runde und Hof.
So verändert ihre Laune nie den Verlauf für andere, und wer nur die Züge nachspielt, braucht sie gar nicht.
