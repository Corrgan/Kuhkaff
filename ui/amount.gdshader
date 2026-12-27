shader_type canvas_item;
// Löst ein Bild in drei Schritten im Raster auf, statt es durchscheinend zu machen. Gerechnet in Bildpixeln der Szene.

uniform float unit = 1.0; // Einheiten je Bildpixel
uniform int fade = 0; // 0 = ganz, 1 bis 3 = drei Viertel, die Hälfte, ein Viertel

varying vec2 spot;

void vertex() {
	spot = VERTEX / unit;
}

void fragment() {
	ivec2 odd = ivec2(floor(spot)) & ivec2(1);
	int sum = odd.x + odd.y;
	if ((fade == 1 && sum == 2) || (fade == 2 && sum == 1) || (fade == 3 && sum > 0)) {
		discard;
	}
}
