// Local projected light field. A bank moves across water, promenades and glass
// at the same speed. Air density and colour depend on the current sky.
global uniform vec4 cloud_offset;

float projected_cloud(vec3 p) {
	vec2 k = (p.xz + vec2(.84, -.47) * p.y) + vec2(4.78, -1.662) * cloud_offset.x;
	float lobes = sin(dot(k, vec2(.00652, .00314))) + .68 * sin(dot(k, vec2(-.00527, .00971)));
	lobes += .31 * sin(dot(k, vec2(.01831, .01413)) + .62 * lobes);
	return cloud_offset.y * smoothstep(-.137, 1.175, lobes);
}

vec3 cloud_cover(vec3 p) {
	float shadow = projected_cloud(p);
	return vec3(1.) - vec3(.222, .186, .117) * shadow;
}
