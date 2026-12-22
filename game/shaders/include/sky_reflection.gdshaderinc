// sky-direction fallback. The planar mirror only holds rays inside the
// camera frustum and the lookup above soft-limits the deviation, so steep
// facets used to reflect the same near-horizon strip as their neighbours.
// Follow the true reflected ray: one extra tap of the prefiltered pool at
// the unclamped target (still inside the mirror), then an analytic clear-sky
// falloff for the elevation that lies beyond the mirror edge.
{
	vec3 reflected_true = reflect(-view, n);
	// Mean tilt of the facets a grazing eye can see: about 1.4 sigma.
	// Towards the true horizon the visible facets flatten out again, so far
	// water converges on the horizon sky instead of ending in a hard step.
	float up =
	    max(reflected_true.y, .0) + 1.4 * slope_sigma * unres * (1. - .6 * smoothstep(900., 3200., dist));
	float seen = view.y - deviation.y * 2. / density.y;
	float excess = up - seen;
	// Enclosed coves keep the planar mirror: their sky is mostly towers.
	float cove = 1. - smoothstep(.45, .85, open);
	float gate = smoothstep(.035, .17, excess) * (1. - .9 * anchored) * (1. - under) * (1. - .8 * wall) *
	             (1. - .7 * cove);
	if (gate > .004) {
		vec3 sky_ray = vec3(reflected_true.x, max(reflected_true.y, .02), reflected_true.z);
		vec3 view_ray = mat3(VIEW_MATRIX) * (sky_ray * vec3(1., -1., 1.));
		vec2 ray_uv = .5 + .5 * density * view_ray.xy / max(.195, -view_ray.z);
		// Keep a little of the azimuth swing only; wide swings smear towers.
		ray_uv.x = mirror_source.x + clamp(ray_uv.x - mirror_source.x, -.11, .11);
		vec2 sample_point = clamp(ray_uv, vec2(.03, .035), vec2(.97, .965));
		float got = view.y - (sample_point.y - mirror_source.y) * 2. / density.y;
		vec3 reflected_sky = texture(blurred_mirror, vec2(.5 + (sample_point.x - .5) * reflection_aspect,
		                                                  sample_point.y / reflection_crop))
		                         .rgb;
		// Beyond the frame: horizon haze thins towards a deeper blue zenith.
		float beyond = max(0., up - got);
		// Only a high sun gives a deep blue zenith; low-sun and overcast skies
		// stay near the colour the mirror already holds.
		float reflected_clear =
		    cloud_offset.z * (.35 + .65 * water_sun.w) * smoothstep(.12, .50, water_sun.y);
		vec3 zenith = mix(vec3(.80, .84, .90), vec3(.40, .57, .86), reflected_clear);
		reflected_sky *= mix(vec3(1.), zenith, 1. - exp(-2.6 * beyond));
		refl = mix(refl, reflected_sky, gate * sky014gain);
	}
}
