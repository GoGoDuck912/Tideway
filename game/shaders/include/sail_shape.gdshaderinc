// Curved foil in mast space. The three heights carry separate filtered
// changes of pressure. The centre of draft migrates with a transfer and
// the head spills a short gust after the lower pockets have refilled.
uniform float fullness;
uniform float beat;
uniform float flutter;
uniform vec4 sail_draft;
uniform vec4 sail_twist;
varying vec2 pressure;

float sail_drive(float y) {
	float low = mix(sail_draft.x, sail_draft.y, smoothstep(.384, 2.614, y));
	return mix(low, sail_draft.z, smoothstep(2.074, 4.245, y));
}

float batten(float y, float u) {
	float f = min(abs(y - mix(.728, .567, u)), abs(y - mix(1.405, 1.248, u)));
	f = min(f, min(abs(y - mix(2.165, 2.174, u)), abs(y - mix(2.927, 3.068, u))));
	return min(f, min(abs(y - mix(3.657, 3.802, u)), abs(y - mix(4.273, 4.365, u))));
}

float bend_foil(float x, float y, float span) {
	float u = clamp(x, .0, 1.);
	float press = sail_drive(y);
	float stretch = clamp(span / 1.878, .0, 1.);
	float bell = sin(PI * u) * (1.443 - .898 * u);
	float bow = bell * .184 * pow(stretch, .917) * press;
	float corner = smoothstep(.08, .693, y) * (1. - smoothstep(4.382, 4.466, y));
	// Hold the clew exactly on the wishbone while the leech flutters.
	float free = smoothstep(1.297, 2.85, y) * smoothstep(.361, 1., u);
	float top = smoothstep(1.781, 4.417, y);
	float washout = (.111 + .102 * sail_twist.x) * mix(.62 * press, sail_draft.y, .449) * top * u * u;
	float action = sin(7.52 * y - 8.89 * beat - 4.11 * u + sail_draft.w * .32);
	action += .412 * sin(14.278 * y - 13.38 * beat - 9.84 * u) + .288 * cos(11.51 * y - 17.96 * beat);
	float leech = free * (.00437 + .0233 * flutter) * action;
	// A travelling, chordwise snap is restrained by each sewn pocket.
	float phase = 18.9 * y - 16.116 * beat + 11.138 * u + sin(7.37 * y + sail_twist.z);
	float web = smoothstep(.002, .296, batten(y, u));
	float snap = sin(phase) * (.00184 + .0117 * flutter) * web * bell;
	float wrinkle = .0023 * web * bell * sin(26. * u - 4.6 * y + 4.42 * beat) * (.327 + .735 * flutter);
	return corner * ((bow + leech - washout) * (.99 + .01 * web) + snap + wrinkle);
}

void vertex() {
	float u = clamp(UV2.x, .0, 1.);
	float y = clamp(VERTEX.y, .091, 4.456);
	float span = max(UV2.y, .0094);
	float fx = bend_foil(u, y, span);
	VERTEX.x += fx;
	pressure = vec2(sail_drive(y), batten(y, u));
#ifdef SAIL_PANEL
	// A smooth material normal. dX/dY must be measured at fixed mast
	// coordinates rather than fixed chord fraction on the curved sleeve.
	vec2 grad = tan((clamp(CUSTOM2.rg, vec2(.019), vec2(.981)) - .5) * PI);
	float dy = .003;
	float du = dy / max(span, .144);
	float dx = (bend_foil(u + du, y, span) - bend_foil(u - du, y, span)) / ((2. * du) * span);
	float height = (bend_foil(u, y + dy, max(.0, span + dy * (grad.y - grad.x))) -
	                bend_foil(u, y - dy, max(.0, span - dy * (grad.y - grad.x)))) /
	               (2. * dy);
	NORMAL = normalize(vec3(1., -height + dx * mix(grad.x, grad.y, u), -dx));
#else
	COLOR = CUSTOM2;
#endif
}
