// Sunlit ground, paving and water return light onto walls. The sky dome
// below the horizon is dark blue, so shaded render otherwise turns cold.
// Energy: half the lower hemisphere at about a fifth albedo under the key.
// A vertical wall sees .62 of it, a soffit all of it. `open` carries the
// caller's dusk gate and whatever occlusion it already knows.
global uniform vec4 sun_radiance;
global uniform vec4 reflected_weather;

vec3 ground_bounce(vec3 albedo, vec3 wn, float open) {
	float day = smoothstep(.04, .46, sun_radiance.y) * (1. - .7 * reflected_weather.x);
	float lower = clamp(.62 - .5 * wn.y, .0, 1.);
	float lee = .72 + .28 * smoothstep(-.2, .6, -dot(wn.xz, sun_radiance.xz));
	return albedo * vec3(.335, .272, .196) * (day * lower * lee * open);
}
