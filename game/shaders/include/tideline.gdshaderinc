// Intertidal zoning shared by every surface that meets the sea.
// surface_height is height above the still water plane in metres, already jittered
// by the caller with a metre-scale noise; surface_grain is a 0..1 grain value.
// Bands from the bottom: permanently wet weed, black oyster crust up to
// about mean high water, a pale barnacle/dead-oyster line, then a damp
// grey splash zone that fades out. Returns wetness in surface_wetness.
vec3 shore_wetness(vec3 stone_colour, float surface_height, float surface_grain, out float surface_wetness) {
	float weed = 1. - smoothstep(.02, .13, surface_height);
	float oyster = smoothstep(.06, .2, surface_height) * (1. - smoothstep(.6, .72, surface_height));
	float barn = smoothstep(.6, .7, surface_height) * (1. - smoothstep(.8, 1.0, surface_height));
	float tidal_damp = 1. - smoothstep(.8, 1.55, surface_height);
	float stone_grey = dot(stone_colour, vec3(.3, .59, .11));
	stone_colour = mix(stone_colour, vec3(stone_grey) * vec3(.8, .76, .69), .4 * tidal_damp);
	stone_colour = mix(stone_colour, vec3(.026, .027, .025) * (.55 + 1.1 * surface_grain),
	                   mix(.3, .84, smoothstep(.2, .62, surface_grain)) * oyster);
	stone_colour = mix(stone_colour, vec3(.021, .032, .019) * (.6 + .9 * surface_grain), .8 * weed);
	float barnacles = barn * smoothstep(.4, .74, surface_grain + .12);
	stone_colour = mix(stone_colour, vec3(.31, .305, .28) * (.7 + .5 * surface_grain), .6 * barnacles);
	surface_wetness = clamp(weed + .45 * oyster, 0., 1.);
	return stone_colour;
}

// Procedural jitter for surfaces with no spare noise texture: returns
// (metre-scale height jitter in metres, 0..1 grain) and is band-limited
// with range so piles do not sparkle.
vec2 tidal_grain(vec3 shore_point, float range) {
	float vertical_jitter = .15 * sin(shore_point.x * .37 + shore_point.z * .29 +
	                                  1.3 * sin(shore_point.z * .21 - shore_point.x * .13)) +
	                        .09 * sin(shore_point.x * 2.3 + 1.7 * sin(shore_point.z * 1.9)) +
	                        .07 * sin(shore_point.z * 3.1 - shore_point.x * 1.3 + shore_point.y * 2.);
	float grain_weight =
	    .5 + .5 * sin(shore_point.x * 31. + 2. * sin(shore_point.z * 23. + shore_point.y * 17.)) *
	             sin(shore_point.y * 37. + shore_point.z * 27. + shore_point.x * 5.);
	return vec2(vertical_jitter, mix(.45, grain_weight, 1. - smoothstep(25., 90., range)));
}
