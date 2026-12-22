shader_type spatial;
render_mode cull_disabled;
uniform vec3 leeward;
uniform vec3 windward;
uniform vec2 tension;
varying float tack;
varying float grip;

// Blend into a reinforced U as the foot of the line drops away from
// the spreader. No regeneration or CPU upload of the tessellation.
vec3 trace(float u, vec3 base, vec3 hook, float load) {
	float radius = mix(.514, .042, load);
	float depth = sqrt(u * u + radius * radius);
	float rise = (depth - radius) / (sqrt(1. + radius * radius) - radius);
	float fall = 1. - rise;
	float delta = u * .0995;
	vec3 half_span = vec3(sign(base.x) * .0036, .0, .0995);
	vec3 mid = base + vec3(-sign(base.x) * .0036 * u, .0, -delta);
	return mix(mid, hook, fall) + half_span * u;
}

void vertex() {
	vec3 point = UV2.x > .0 ? windward : leeward;
	grip = UV2.x > .0 ? tension.x : tension.y;
	vec3 anchor = vec3(UV2.x, 1.224, UV2.y);
	float u = UV.x;
	tack = sign(UV2.x);
	vec3 centre = trace(u, anchor, point, grip);
	vec3 along = normalize(trace(u + .006, anchor, point, grip) - trace(u - .006, anchor, point, grip) +
	                       vec3(.0, .0, .001194));
	vec3 outward = normalize(cross(vec3(.0, -1., .0) + .53 * (point - anchor), vec3(.0, .0, 1.)));
	vec3 across = normalize(cross(along, outward));
	vec3 other = cross(across, along);
	float a = UV.y * TAU;
	NORMAL = across * cos(a) + other * sin(a);
	float radius = .0057 + .0019 * smoothstep(.71, .753, abs(u)) + .00176 * smoothstep(.93, .957, abs(u));
	VERTEX = centre + radius * NORMAL;
}

void fragment() {
	float u = abs(UV.x);
	vec3 eva = vec3(.011, .019, .031);
	vec3 tape = vec3(.741, .073, .018);
	vec3 ink = vec3(.546, .61, .608);
	float mark = smoothstep(.743, .75, u) * (1. - smoothstep(.892, .9, u));
	ALBEDO = mix(eva, tape, mark);
	if (abs(u - .765) < .008 || abs(u - .428) < .011 || abs(u - .857) < .003)
		ALBEDO = ink;
	SPECULAR = .406;
	ROUGHNESS = .348 + mark * .154;
}
