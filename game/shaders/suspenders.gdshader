shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_schlick_ggx;
// hangers are lit steel. The strip is still expanded in screen space
// with analytic coverage, but the fragment rebuilds the normal of a built-up
// box section around the stored member axis so sun, sky and shadow apply.
uniform float brightness = 1.;
varying vec2 support;
varying vec3 axis;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	vec4 up = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(CUSTOM0.xyz * 2. - 1., .0);
	axis = normalize((MODELVIEW_MATRIX * vec4(CUSTOM0.xyz * 2. - 1., .0)).xyz);
	vec2 projected = (up.xy * clip.w - clip.xy * up.w) * VIEWPORT_SIZE;
	vec2 across = normalize(vec2(projected.y, -projected.x) + vec2(.00001, .0));
	float r = min(120., UV.y * .5 * abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y / max(.12, clip.w));
	float lateral = (r + 1.12) * UV.x;
	support = vec2(lateral, r);
	clip.xy += 2. * across * lateral * clip.w / VIEWPORT_SIZE;
	POSITION = clip;
}

void fragment() {
	// Pixel integral of the projected section, including sub-pixel rods.
	float x = support.x, r = support.y;
	float alpha = clamp(min(x + .5, r) - max(x - .5, -r), 0., 1.);
	vec3 a = normalize(axis);
	vec3 front = normalize(VIEW - a * dot(VIEW, a));
	vec3 side = cross(a, front);
	// Two visible faces of a square section once it spans a few pixels;
	// a single averaged normal below that so thin rods do not flicker.
	float t = clamp(x / max(.1, r), -1., 1.);
	float wide = smoothstep(1.2, 3.5, r);
	float turn = mix(.0, .62 * t, wide);
	NORMAL = normalize(front + side * turn);
	float lap = 1. - .16 * wide * smoothstep(.72, .9, abs(t));
	// Same paint level as the span steel (patina.gdshader). The strip has no
	// real faces, so the view-facing normal would take full sun: .785 is the
	// mean cosine over the visible half of the section. No cascade lookups
	// (shadows_disabled): the degenerate strip sampled them as dashes.
	ALBEDO = vec3(.118, .122, .124) * .785 * lap * mix(.8, 1., brightness);
	METALLIC = .0;
	ROUGHNESS = .72;
	SPECULAR = .1;
	ALPHA = alpha;
}
