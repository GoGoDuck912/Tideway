shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform vec3 lug;
uniform vec3 swing;
const vec3 socket = vec3(-.091, .778, -.311);

vec3 lanyard(float u, vec3 slack) {
	float arc = u * (1. - u);
	vec3 path = mix(socket, lug, u) + 4. * slack * arc;
	vec3 tangent = normalize(lug - socket + 4. * (1. - 2. * u) * slack);
	vec3 axis = normalize(cross(tangent, vec3(.0, .0, 1.)));
	float angle = TAU * 12. * u;
	float radius = (.0079 + .0007 * cos(13.41 * u)) * smoothstep(.0, .086, arc);
	return path + radius * (axis * cos(angle) + cross(tangent, axis) * sin(angle));
}

void vertex() {
	float u = UV.x;
	float end = smoothstep(.01, .026, min(u, 1. - u));
	vec3 slack = vec3(.0, -.104, .068) + swing;
	vec3 mid = lanyard(u, slack);
	vec3 dir = normalize(lanyard(u + .0025, slack) - lanyard(u - .0025, slack));
	vec3 right = normalize(cross(dir, vec3(.0, .0, 1.)));
	vec3 up = cross(dir, right);
	NORMAL = right * cos(TAU * UV.y) + up * sin(TAU * UV.y);
	VERTEX = mid + NORMAL * mix(.0073, .00266, end);
}

void fragment() {
	float t = min(UV.x, 1. - UV.x);
	vec3 strand = mix(vec3(.008, .012, .016), vec3(.807, .057, .005), smoothstep(.024, .029, t));
	ALBEDO = mix(strand, vec3(.42, .46, .48), 1. - smoothstep(.001, .0024, abs(t - .0176)));
	ROUGHNESS = .367;
	SPECULAR = .31;
	CLEARCOAT = .243;
}
