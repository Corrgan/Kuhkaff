#!/usr/bin/env python3
"""Zeichnet die Platzhalter für Felder und Wiesen im Raster 32 x 16. Aufruf im Projektordner."""
from pathlib import Path
from PIL import Image

OUT = Path("assets/art")
DARK, BROWN, EARTH = "#4c2f38", "#79493a", "#915d3f"


def parcel(name, ni, nj, base, line, outline, marks=()):
    """Raute aus ni mal nj Kacheln. Furchen laufen entlang der i-Achse."""
    w, h = (ni + nj) * 16, (ni + nj) * 8
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    rgb = lambda c: tuple(int(c[k:k + 2], 16) for k in (1, 3, 5)) + (255,)
    for y in range(h):
        for x in range(w):
            u = (x + 0.5 - nj * 16) / 32 + (y + 0.5) / 16
            v = (y + 0.5) / 16 - (x + 0.5 - nj * 16) / 32
            if not (0.08 < u < ni - 0.08 and 0.08 < v < nj - 0.08):
                continue
            edge = u < 0.2 or v < 0.2 or u > ni - 0.2 or v > nj - 0.2
            row = int(v * 4)
            color = outline if edge else line if row % 2 else base
            for spec, step, rows, gap in marks:
                if not edge and row % rows == 0 and int(u * step) % gap == 0:
                    color = spec
            px[x, y] = rgb(color)
    img.save(OUT / f"{name}.png")


parcel("feld_brache", 4, 2, "#a2714f", "#915d3f", BROWN, [("#61a241", 5, 4, 3)])
parcel("feld_saat", 4, 2, EARTH, BROWN, DARK, [("#d29f5e", 8, 2, 3)])
parcel("feld_roggen", 4, 2, "#4f963f", "#317842", DARK, [("#72ad42", 8, 2, 2)])
parcel("feld_hafer", 4, 2, "#72ad42", "#4f963f", DARK, [("#c9de68", 8, 2, 2)])
parcel("feld_reif", 4, 2, "#eac25a", "#cc9843", BROWN, [("#fce596", 8, 2, 2)])
parcel("feld_stoppel", 4, 2, "#d29f5e", "#a87144", BROWN, [("#f3d478", 6, 2, 3)])
parcel("wiese", 4, 3, "#61a241", "#4f963f", "#286744", [("#c9de68", 6, 2, 4), ("#fff7de", 5, 5, 7)])
parcel("wiese_gemaeht", 4, 3, "#98c74c", "#85ba47", "#4f963f", [("#eac25a", 4, 4, 5)])
