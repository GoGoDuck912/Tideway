shader_type spatial;
render_mode cull_disabled;
uniform float crowd_clock = 0.;
varying flat vec3 concourse_shade;

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	float tone = INSTANCE_CUSTOM.g;
	vec3 paint = vec3(UV, UV2.x);
	if (paint.r > .36 && paint.g < .12) {
		paint = seed < .15   ? vec3(.73, .69, .58)
		        : seed < .31 ? vec3(.035, .068, .117)
		        : seed < .43 ? vec3(.58, .061, .037)
		        : seed < .62 ? vec3(.048, .04, .05)
		        : seed < .77 ? vec3(.39, .48, .52)
		        : seed < .9  ? vec3(.082, .17, .163)
		                     : vec3(.62, .36, .14);
	} else if (paint.r > .41) {
		paint *= mix(.32, 1.15, tone);
	} else if (paint.b > paint.r * 1.36) {
		paint *= mix(.4, 2.6, tone);
	}
	concourse_shade = paint;
	float moving = INSTANCE_CUSTOM.b;
	float t = crowd_clock * (.96 + tone * .25);
	float travel = mod(t + 38.88 * INSTANCE_CUSTOM.a, 38.88);
	float concourse_sign = sign(VERTEX.z);
	float stride = sin(t * 5.73 + seed * 6.28) * concourse_sign;
	float lift = max(0., concourse_sign * cos(t * 5.73 + seed * 6.28));
	if (abs(VERTEX.z) > .189 && VERTEX.y > .81) {
		VERTEX.x -= stride * .35 * max(0., 1.35 - VERTEX.y) * moving;
	} else if (VERTEX.y < .84) {
		float f = 1. - VERTEX.y / .84;
		VERTEX.x += moving * (stride * .29 * f + lift * .096 * sin(3.14159 * f));
		VERTEX.y += moving * f * (.071 * lift + .032 * stride * stride);
	}
	VERTEX.y += moving * .018 * stride * stride;
	float scale = length(MODEL_MATRIX[0].xyz);
	float dir = sign(MODEL_MATRIX[0].x);
	float concourse_x = MODEL_MATRIX[3].x + 335.;
	float concourse_z = MODEL_MATRIX[3].z - 497.;
	float prior = concourse_x * .993395 + concourse_z * .114747;
	// Wrap in local metres behind the covered walkways at either end.
	float next = mod(prior + 13.8 + dir * travel, 38.88) - 13.8;
	VERTEX.x += moving * dir * (next - prior) / scale;
}

void fragment() {
	ALBEDO = concourse_shade;
	ROUGHNESS = .89;
	SPECULAR = .13;
}
