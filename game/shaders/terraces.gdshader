shader_type spatial;
render_mode cull_disabled;
varying flat float material;
varying flat vec4 tint;
varying flat vec2 extent;
varying vec3 local;

void vertex() {
	material = floor(CUSTOM0.r * 255. + .5);
	tint = INSTANCE_CUSTOM;
	extent = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
	local = VERTEX;
}

void fragment() {
	float tone = tint.z;
	vec3 stone = mix(vec3(.764, .735, .652), vec3(.452, .461, .459), tint.y);
	stone = mix(stone, vec3(.213, .157, .112), smoothstep(.862, .914, tone));
	vec3 emit = vec3(0.);
	float rough = .754;
	float spec = .142;
	if (material == 1.) {
		stone *= .71;
	} else if (material == 6.) {
		stone = vec3(.041, .036, .033);
	} else if (material == 2. || material == 3. || material == 4.) {
		bool rail = material != 4.;
		bool side = material == 3.;
		float m = rail ? 1.176 : 1.473;
		float u = side ? local.z * extent.y : (local.x + .5) * extent.x;
		float frac = abs(fract(u / m) - .5);
		float edge = clamp(fwidth(u) * .55 / m, .011, .47);
		float spacing = rail ? .464 : .455;
		float frame = smoothstep(spacing - edge, spacing + edge, frac) * (1. - smoothstep(.128, .671, edge));
		float h = local.y;
		float terrace_reflect = pow(1. - min(1., abs(dot(NORMAL, VIEW))), 3.);
		if (rail) {
			float panel = step(.61, tint.x + .322 * tint.w);
			vec3 guard = mix(vec3(.105, .147, .155) * (.75 + .36 * tone), stone, panel);
			stone = mix(guard, stone, frame);
			emit = vec3(.012, .024, .035) * (1. - frame) * (.463 + 1.39 * terrace_reflect) * (1. - panel);
			spec = .246;
			rough = .412;
		} else {
			float blind = fract(sin(floor(u / m) * 3.59 + tone * 16.655) * 811.274);
			vec3 door = mix(vec3(.017, .032, .046), vec3(.262, .231, .182), smoothstep(.712, .889, blind));
			door *= .371 + .63 * (1. - smoothstep(1.85, 2.683, h));
			stone = mix(door, stone * .646, frame);
			emit = vec3(.02, .029, .036) * (1. - frame) * (.46 + .495 * terrace_reflect);
			spec = .24;
			rough = .34;
		}
	} else if (material > 6.) {
		stone = material == 8. ? vec3(.287, .241, .194)
		                       : mix(vec3(.212, .157, .116), vec3(.293, .268, .224), tone);
		stone *= .64 + .35 * clamp(1. + local.y, 0., 1.);
	}
	ALBEDO = stone;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
}
