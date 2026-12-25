shader_type canvas_item;
// Karo, das am Bildschirm stehen bleibt, während sich die Figur darunter bewegt.
// Zwei Merkfarben im Bild (Stoff im Licht, Stoff im Schatten) werden durch das Muster ersetzt.
// Gerechnet wird in Bildpixeln der Szene, nicht in Bildschirmpunkten: Jede ganzzahlige Vergrößerung ergibt gleich große Felder.

uniform int field = 1; // Kantenlänge eines Karofelds in Bildpixeln
// Überkaro: dünne Linien in beiden Richtungen über dem feinen Karo, ebenfalls fest am Bildschirm. Alles in Bildpixeln.
uniform int line_gap = 9; // Abstand von Linie zu Linie, 0 = kein Überkaro
uniform int line_width = 1;
uniform ivec2 line_at = ivec2(6, 0); // Lage der ersten Linien
uniform vec3 line_light;
uniform vec3 line_shade;
// Lage des Bilds am Bildschirm in ganzen Bildpixeln. In einer stehenden Szene 0; auf der Karte ändert sie sich beim Verschieben,
// dann rutscht das Muster über die Figur. Das soll so sein.
uniform ivec2 shift = ivec2(0, 0);
uniform vec3 mark_light;
uniform vec3 mark_shade;
uniform vec3 light[3]; // hell, gemischt, dunkel
uniform vec3 shade[3];

varying vec2 spot;

void vertex() {
	spot = VERTEX;
}

void fragment() {
	vec4 color = texture(TEXTURE, UV);
	ivec2 pixel = ivec2(floor(spot)) + shift;
	// Über floor statt %, denn % ist bei negativen Zahlen nicht festgelegt. Das halbe Pixel fängt Rundungsfehler ab.
	ivec2 at = ivec2(floor((vec2(pixel) + 0.5) / float(field)));
	int kind = (at.x & 1) + (at.y & 1);
	bool line = false;
	if (line_gap > 0) {
		ivec2 from = pixel - line_at;
		ivec2 off = from - line_gap * ivec2(floor((vec2(from) + 0.5) / float(line_gap)));
		line = off.x < line_width || off.y < line_width;
	}
	if (color.a > 0.5 && distance(color.rgb, mark_light) < 0.02) {
		color.rgb = line ? line_light : light[kind];
	} else if (color.a > 0.5 && distance(color.rgb, mark_shade) < 0.02) {
		color.rgb = line ? line_shade : shade[kind];
	}
	COLOR = color;
}
