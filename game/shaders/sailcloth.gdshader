shader_type spatial;
render_mode cull_disabled;
uniform vec4 sunward;
uniform int kind;
varying vec3 wp;
varying vec3 wn;
varying vec4 pigment;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	pigment = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
}

float grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1271, .1517, .0991));
	q += dot(q, q.zyx + 31.28);
	return fract((q.x + q.y) * q.z);
}

float crease(float t, float width) {
	float r = abs(fract(t) - .5);
	float s = clamp(fwidth(t) * .5, .00001, .49);
	return mix(1. - smoothstep(width - s, width + s, r), width * 2., smoothstep(.56, 1.199, 2. * s));
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(n, v) < .0)
		n = -n;
	float facing = dot(n, sunward.xyz);
	float late = sunward.w;
	float occ = clamp(.543 + .554 * pigment.a, .5, 1.);
	float x = UV.x;
	float y = UV.y;
	float seam = crease(x + .5, .012);
	float fold = crease(y + .5, .0048);
	float fr = pow(max(1. - abs(dot(n, v)), .0), 3.5);
	float weft = sin(x * 6.283 + sin(y * 5.3) * .053);
	float weather = grain(floor(UV));
	float bow = sin(3.14159 * fract(y)) * sin(3.14159 * fract(x));
	float battens = 1. - .155 * seam - .051 * fold;
	vec3 paint = pigment.rgb * occ * (.926 + .074 * weather + .027 * weft + .04 * bow) * battens;
	vec3 s =
	    normalize(n + vec3(.2, .1, .261) * (.011 * bow + .018 * weft) + .026 * seam * vec3(.9, -.715, .77));
	NORMAL = normalize(mat3(VIEW_MATRIX) * s);
	ROUGHNESS = .597;
	SPECULAR = .218;
	ALBEDO = paint;
	float thru = max(-facing, .0);
	vec3 light = mix(vec3(.098, .107, .124), vec3(.147, .087, .041), late);
	if (kind == 82) {
		float radial = smoothstep(.23, 1., thru);
		float incoming = thru * thru * battens * occ;
		EMISSION = paint * (light + vec3(.396, .338, .274) * incoming * mix(1., .226, late) + fr * .034);
		BACKLIGHT = paint * vec3(.054, .044, .035);
	} else {
		float tread = crease((x * .443 + y * .785) * 24.4, .046) + crease((x * .443 - y * .785) * 24.4, .046);
		float block = clamp(.871 - .36 * tread + .08 * weather, .32, 1.);
		ALBEDO = paint * block;
		ROUGHNESS = .564;
		EMISSION = vec3(.046, .041, .037) * paint;
	}
}
