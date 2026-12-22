shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float opening = .0;
uniform float eyelid_blend = .128;

void vertex() {
	float t = UV.y;
	VERTEX.y += (eyelid_blend - (UV2.y > .0 ? opening : .0)) * UV2.x * .001;
	if (UV2.y > .0) {
		VERTEX.y -= (.00176 * t + .00651 * t * t) * eyelid_blend;
		VERTEX.z -= (.00118 + t * .0011) * eyelid_blend;
	}
}

float comb(float p, float radius) {
	float freq = max(.002, fwidth(p) * .481);
	float a = 1. - smoothstep(radius - freq, radius + freq, abs(fract(p + .5) - .5));
	return mix(a, 2. * radius, smoothstep(.328, .96, freq));
}

void fragment() {
	float u = UV.x;
	float tip = UV.y;
	float upper = step(.0, UV2.y);
	float x = u * (32. + 14. * upper);
	float p = x + .152 * sin(x * 1.878 + tip * .93) + .141 * sin(x * .391 + tip * .786);
	float spike = .668 + .142 * sin(floor(p + .5) * 5.21) + .149 * cos(floor(p + .5) * 2.35);
	float end = 1. - smoothstep(spike - .146, spike + .042, tip);
	float field = comb(p, .188 - .127 * tip) * end;
	float fine = comb(x * 1.38 - .66 * tip + .211 * sin(x * .683), .105 - .071 * tip);
	float hair = max(field, fine * .642 * (1. - smoothstep(.399, .844, tip)));
	float root = 1. - smoothstep(.057, .285, tip);
	float outer = smoothstep(.012, .151, u) * (1. - smoothstep(.903, 1., u));
	ALBEDO = mix(vec3(.074, .033, .018), vec3(.018, .007, .004), upper) * (.92 + .16 * sin(x));
	ALPHA = (root + (1. - root) * hair) * outer * mix(.422, .969, upper);
	ROUGHNESS = .536;
	SPECULAR = .161;
}
