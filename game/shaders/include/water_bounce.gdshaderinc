// Approximated hemisphere of reflected water light. The sun makes a broad
// pale lobe on the down-sun side of the rider. Broken foam briefly raises
// the return nearer the rail. Desaturate the bounce as the sky darkens.
global uniform vec4 sun_radiance;
global uniform vec4 reflected_weather;

vec3 water_bounce(vec3 base, vec3 normal, vec3 view, float exposure, float ratio) {
	float back = smoothstep(-.56, .17, -dot(normal, sun_radiance.xyz));
	float sea = smoothstep(-.85, .83, -normal.y);
	float rim = 1. - clamp(dot(normal, view), .0, 1.);
	float sky = clamp(sun_radiance.y * 1.4, .0, 1.);
	vec3 fill = mix(vec3(.798, .746, .719), vec3(.717, .859, 1.), sky);
	fill = mix(fill, vec3(.629, .911, 1.), sea * .552);
	float strength = sun_radiance.a * (.14 + .86 * back);
	float soften = exposure * (.443 + .557 * exposure);
	float energy = .233 + .09 * sea + reflected_weather.y * (.118 + .106 * sea);
	vec3 reflected = min(base, vec3(.134)) * energy;
	vec3 scat = vec3(.00156, .00188, .00191) + vec3(.0073, .0089, .0096) * rim * rim;
	return ratio * soften * strength * (fill * reflected + scat);
}
