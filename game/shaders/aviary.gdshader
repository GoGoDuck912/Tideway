shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform vec4 sunward;
varying vec3 nworld;
varying vec3 pworld;
varying vec3 colour;

void vertex() {
	colour = pow(CUSTOM0.rgb, vec3(2.2));
	nworld = NORMAL;
	pworld = VERTEX;
}

float grid(float t, float w) {
	float r = abs(fract(t) - .5);
	float s = clamp(fwidth(t) * .5, .00001, .49);
	return mix(1. - smoothstep(w - s, w + s, r), w * 2., smoothstep(.56, 1.199, 2. * s));
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - pworld);
	vec3 n = normalize(nworld);
	if (dot(n, v) < 0.)
		n = -n;
	float a = grid((UV.x * .431 + UV.y * .962) * 41.72, .058);
	float b = grid((UV.x * .431 - UV.y * .962) * 41.72, .058);
	float m = grid(UV.x + .5, .008);
	float k = grid(UV.y + .5, .009);
	float rim = pow(1. - clamp(abs(dot(v, n)), .0, 1.), 2.41);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	float cover = clamp(.281 * (a + b) + m * .524 + k * .312 + rim * .573 + .057, .0, .958);
	ALBEDO = colour * (.426 + .474 * cover);
	METALLIC = .157;
	ROUGHNESS = .399;
	EMISSION = colour * (.111 + .072 * rim);
	ALPHA = cover;
}
