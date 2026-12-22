// Ray from the opening into a shallow room. Intersect the side walls,
// floor and ceiling before looking up the recess. All cut-ins, curtains
// and mullions remain at the window plane. UV.y is up at the opening.
vec3 sample_interior(sampler2D palette, vec2 grid, float key, vec2 q, vec2 ray, float swapx, float level) {
	q = clamp(q, .001, .999);
	vec2 route = mix(vec2(0.), vec2(1.), step(vec2(.0), ray));
	vec2 times = abs(route - q) / max(abs(ray), vec2(.0001));
	float path = clamp(min(times.x, times.y), .0, 1.);
	vec2 suite_face = q + ray * path;
	vec2 tex = vec2(suite_face.x, 1. - suite_face.y);
	vec2 axis = vec2(.5, .461);
	// The outer 17% of the rectilinear background is on four returns.
	// At a grazing angle, the reveal hides the far wall instead of
	// extruding its very last texel indefinitely across the pane.
	float inset = .369;
	vec2 r = axis + (tex - axis) * ((1. - inset) / max(.01, 1. - inset * (1. - path)));
	r.x = mix(r.x, 1. - r.x, step(.5, swapx));
	float mip = clamp(level, .11, 4.71);
	vec2 halo = (vec2(3.15) + exp2(mip)) * grid / vec2(textureSize(palette, 0));
	r = clamp(r, halo, 1. - halo);
	vec2 tile = vec2(mod(key, grid.x), floor(key / grid.x));
	vec3 centre = textureLod(palette, (tile + r) / grid, mip).rgb;
	float corner =
	    smoothstep(.0, .073, min(min(suite_face.x, 1. - suite_face.x), min(suite_face.y, 1. - suite_face.y)));
	float open = smoothstep(.0, .097, min(min(q.x, 1. - q.x), min(q.y, 1. - q.y)));
	float suite_top = (1. - step(times.x, times.y)) * step(.0, ray.y);
	vec3 fill = mix(vec3(.010, .008, .006), vec3(.032, .025, .019), suite_top);
	float inward = smoothstep(.011, .61, path);
	centre = mix(fill, centre, .19 + .81 * inward);
	return centre * (.463 + .537 * open) * (.835 + .165 * corner);
}
