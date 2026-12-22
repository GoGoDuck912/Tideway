{
	// sun glitter. Cox-Munk style: the mean radiance of the glitter is
	// E*F*P(slope)/(4 cos(v) cos^4(h)), with P a Gaussian slope density
	// centred on the resolved normal and as wide as the slopes the pixel can
	// not resolve. No range or azimuth cut-off: the path runs to the horizon
	// under a low sun and collapses to scattered sparkles under a high one.
	// Near the camera the same energy is delivered as discrete, twinkling
	// facets (hashed world cells) instead of a smooth lobe.
	vec3 sun = normalize(water_sun.xyz + vec3(0., .0001, 0.));
	float lit = (1. - foam) * (1. - under) * (1. - shadow) * (1. - .87 * deckShadow) * water_sun.w *
	            smoothstep(-.01, .05, sun.y);
	if (lit > .003) {
		float noon = smoothstep(.08, .50, water_sun.y);
		vec3 glint_h = normalize(view + sun);
		vec2 need = glint_h.xz / max(glint_h.y, .08);
		vec2 miss = need - n.xz / max(n.y, .2);
		float far = smoothstep(.03, .45, wave_px);
		float sd = slope_sigma * mix(.62, 1., far);
		float var = sd * sd + .0009;
		float pdf = exp(-dot(miss, miss) / (2. * var)) / (6.2832 * var);
		float vh = clamp(dot(view, glint_h), 0., 1.);
		float daylight_f = .02 + .98 * pow(1. - vh, 5.);
		float h4 = glint_h.y * glint_h.y;
		h4 *= h4;
		float mean = 6.85 * daylight_f * pdf / (4. * max(.14, dot(view, n)) * max(mix(.12, .05, noon), h4));
		// Low sun: roll off the core so the road keeps its warm tint instead
		// of clipping to a white slab at the far shore.
		mean = mean / (1. + mix(.75, .11, noon) * mean);
		// Discrete facets in world-fixed cells. The cell size is quantised to
		// octaves of the pixel footprint and two octaves are cross-faded, so a
		// cell keeps its identity under camera and wave motion (no per-frame
		// re-hash). Each cell fires for a fraction of its own cycle.
		const float peak = 7.;
		float daylight_p = clamp(mean / peak * 2., 0., 1.);
		float lvl = max(0., log2(1.25 * wave_px / .028));
		float lo = floor(lvl);
		float cs = .028 * exp2(lo);
		vec2 glint_sq = q + vec2(.7, -.4) * n.xz;
		vec2 cqa = glint_sq / cs;
		vec2 cqb = cqa * .5;
		vec2 ia = mod(floor(cqa), 4096.);
		vec2 ib = mod(floor(cqb), 4096.) + vec2(37., 91.);
		vec3 ha = fract(vec3(ia.xyx) * vec3(.1031, .1030, .0973));
		ha += dot(ha, ha.yzx + 33.33);
		vec2 hha = fract((ha.xx + ha.yz) * ha.zy);
		vec3 hb = fract(vec3(ib.xyx) * vec3(.1031, .1030, .0973));
		hb += dot(hb, hb.yzx + 33.33);
		vec2 hhb = fract((hb.xx + hb.yz) * hb.zy);
		float twa = 1. - abs(2. * fract(hha.x + t * (1.3 + 2.1 * hha.y)) - 1.);
		float twb = 1. - abs(2. * fract(hhb.x + t * (1.3 + 2.1 * hhb.y)) - 1.);
		float da = 1. - smoothstep(.16, .48, length(fract(cqa) - .5));
		float db = 1. - smoothstep(.16, .48, length(fract(cqb) - .5));
		float ona = smoothstep(1. - daylight_p, 1. - daylight_p * .6, twa) * da;
		float onb = smoothstep(1. - daylight_p, 1. - daylight_p * .6, twb) * db;
		float spark = peak * 3.2 * mix(ona, onb, lvl - lo);
		float local_glint = mix(spark, mean, smoothstep(.06, .42, wave_px));
		local_glint = min(local_glint, mix(1.4, 24., noon));
		EMISSION += mix(vec3(1., .596, .284), vec3(1., .97, .87), noon) * (.41 + .74 * cloud) * local_glint *
		            lit * glitter014gain;
	}
}
