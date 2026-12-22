shader_type spatial;
render_mode cull_disabled;
uniform int kind;
uniform vec4 sunward;
varying vec3 wp;
varying vec3 wn;
varying vec4 paint;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	paint = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
}

float seams(float a, float w) {
	return (1. - smoothstep(.0006, .008 + max(w, .002), min(fract(a), 1. - fract(a)))) *
	       (1. - smoothstep(.012, .41, w));
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(n, v) < 0.)
		n = -n;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	float late = sunward.w;
	float cavity = .64 + .36 * paint.a;
	float u = dot(wp.xz - vec2(-1497., 1847.), vec2(-.470626, -.88233));
	float z = dot(wp.xz - vec2(-1497., 1847.), vec2(.88233, -.470626));
	vec2 seam = vec2(u * .649, (wp.y + .217 * z) * 1.17);
	float lines = max(seams(seam.x, fwidth(seam.x)), seams(seam.y, fwidth(seam.y)));
	vec3 tint = paint.rgb * mix(1., .73, lines);
	if (kind == 76) {
		vec3 spectrum = .5 + .5 * cos(u * .095 + vec3(2., 4.2, .21));
		vec3 colour = spectrum * spectrum * vec3(1.16, .97, 1.43);
		float beam = pow(.5 + .5 * cos(u * 1.445 + .1 * z), 2.) * .38 + .36;
		float cove = smoothstep(45., 52., z) * (1. - smoothstep(55., 65.7, z));
		float edge = pow(clamp(1. - abs(dot(n, v)), 0., 1.), 3.);
		ALBEDO = tint * cavity;
		METALLIC = .358;
		ROUGHNESS = .427;
		EMISSION =
		    tint * vec3(.131, .135, .137) * (.36 + edge) * (1. - .882 * late) + colour * beam * late * cove;
	} else {
		ALBEDO = tint * cavity * .739;
		ROUGHNESS = .58;
		EMISSION =
		    tint * mix(vec3(.196, .149, .129), vec3(1.18, 1.014, .816), late) * (.88 + .132 * cos(u * 1.17));
	}
}
