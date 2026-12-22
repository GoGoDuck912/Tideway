shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
uniform vec4 journey;
uniform vec4 shower;
uniform vec4 grade;
varying flat float sheen;
varying flat float lightness;

void vertex() {
	vec4 s = INSTANCE_CUSTOM;
	float density = s.w * s.w;
	float t = journey.w;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float rain_short = step(.816, s.w);
	vec3 width = mix(vec3(32., 14., 32.), vec3(15., 8., 15.), rain_short);
	float variation = fract(dot(s.yzw, vec3(56.794, 5.145, 96.814)));
	float size = fract(s.x * 75.63 + s.z * 218.52);
	float gust = variation * 1.32 + 3.31;
	vec3 current = vec3(shower.x * gust, -(6.41 + 3.19 * size), shower.y * gust);
	vec3 turbulence = vec3(.213, .0, .137) * sin(t * .859 + variation * 6.28);
	vec3 travel = s.xyz * width + t * current + turbulence;
	vec3 d = mod(travel - eye + width * .5, width) - width * .5;
	vec3 v = mat3(VIEW_MATRIX) * d;
	vec3 air = mat3(VIEW_MATRIX) * (current - journey.xyz);
	float range = length(v);
	float along = max(.55, -v.z);
	// Foreshortening along the lens axis applies to the streak as well.
	vec2 motion = air.xy + v.xy * air.z / along;
	float lateral = length(motion);
	vec2 axis = normalize(motion + vec2(.00015, -.00031));
	vec2 tangent = vec2(-axis.y, axis.x);
	float trail = clamp(lateral * .0117 * grade.x, .019, min(.316, .074 * along));
	float foot = 2. * along / (max(240., VIEWPORT_SIZE.y) * abs(PROJECTION_MATRIX[1][1]));
	float physical = mix(.0024, .0077, size * size) * grade.y;
	float px = max(physical, foot * 1.63);
	vec3 region = abs(d) / width;
	float wrap = 1. - smoothstep(.38, .486, max(region.x, max(region.y, region.z)));
	float height = eye.y + d.y;
	float depth = smoothstep(.56, 1.463, range) * (1. - smoothstep(7., 16.3, range));
	float gate = smoothstep(.031, .256, height) * smoothstep(.21, 1.23, along);
	float speed = max(.45, physical / (foot * 1.25));
	float op = .257 * (.23 + .77 * size) * (.77 + .3 * variation);
	op *= mix(.814, 1.27, rain_short) * (1. - smoothstep(.047, .459, trail) * .39);
	float opt = min(1., physical / px * 1.64) * (.771 + .229 * min(1., speed));
	sheen = shower.z * wrap * depth * gate * op * opt * grade.z;
	lightness = (.79 + .636 * density) * shower.w;
	VERTEX = v + vec3(axis * VERTEX.y * trail + tangent * VERTEX.x * px, .0);
	if (sheen < .003)
		VERTEX = vec3(.0, .0, 1.);
}

void fragment() {
	float u = abs(UV.x - .5) * 2.;
	float alpha = (1. - smoothstep(.026, 1., u)) * (1. - smoothstep(.473, 1., abs(UV.y - .5) * 2.));
	ALBEDO = vec3(.617, .784, .943) * lightness;
	ALPHA = sheen * alpha;
}
