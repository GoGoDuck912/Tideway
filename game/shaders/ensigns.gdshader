shader_type spatial;
render_mode cull_disabled;
uniform float seconds;
varying flat float kind;

void vertex() {
	kind = CUSTOM0.r;
	float w = UV.x;
	float front = sin(8.6 * w - 3.7 * seconds + 4. * kind + .41 * UV.y);
	float curl = sin(15.1 * w + 1.9 * UV.y - 6.04 * seconds + 3. * kind);
	float ripple = .72 * front + .24 * curl;
	VERTEX += w * vec3(.43 * ripple, -.48 + .22 * curl, -.78 * ripple);
}

float star(vec2 p, float r) {
	float a = atan(p.y, p.x);
	return 1. - smoothstep(.53 * r, 1.04 * r, length(p) - .18 * r * cos(7. * a));
}

void fragment() {
	vec2 p = UV;
	vec3 cloth;
	if (kind > .5) {
		cloth = p.y < .5 ? vec3(.007) : vec3(.671, .016, .014);
		cloth = mix(cloth, vec3(.95, .69, .017), 1. - smoothstep(.231, .26, length((p - .5) * vec2(2., 1.))));
	} else {
		cloth = vec3(.007, .025, .135);
		if (p.x < .5 && p.y < .5) {
			vec2 q = abs((p - .25) * vec2(2., 1.));
			float diag = abs(q.x * .5 - q.y);
			if (diag < .058 || min(q.x, q.y) < .080)
				cloth = vec3(.891);
			if (diag < .021 || min(q.x, q.y) < .043)
				cloth = vec3(.72, .017, .011);
		} else {
			vec2 q = p * vec2(2., 1.);
			float cover = star(q - vec2(.5, .752), .146) + star(q - vec2(1.5, .151), .082);
			cover += star(q - vec2(1.254, .432), .073) + star(q - vec2(1.724, .38), .074);
			cover += star(q - vec2(1.501, .818), .084) + star(q - vec2(1.596, .541), .045);
			cloth = mix(cloth, vec3(.88), clamp(cover, .0, 1.));
		}
	}
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(NORMAL, VIEW) < 0.)
		NORMAL = -NORMAL;
	ALBEDO = cloth;
	EMISSION = cloth * .14;
	ROUGHNESS = .89;
}
