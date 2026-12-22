shader_type spatial;
render_mode cull_disabled;
// Stand-in for the berthed cruise ship in the water mirror and the sun
// shadow pass (see scripts/traffic/liner.gd). Colour by height only: red boot topping,
// navy hull, white decks with dark balcony bands, dark funnel top.
varying vec3 mp;

void vertex() {
	mp = VERTEX;
}

void fragment() {
	float y = mp.y;
	vec3 c = vec3(.017, .022, .036);
	if (y < 2.3)
		c = vec3(.2, .022, .016);
	if (y > 16.1) {
		float deck = fract((y - 21.82) / 3.04);
		float band = step(.22, deck) * step(deck, .82) * step(21.8, y) * step(y, 46.);
		c = mix(vec3(.6, .62, .63), vec3(.05, .075, .085), .75 * band);
	}
	ALBEDO = c;
	ROUGHNESS = .45;
	SPECULAR = .4;
}
