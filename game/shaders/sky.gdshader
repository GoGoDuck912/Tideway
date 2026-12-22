shader_type sky;
global uniform vec4 cloud_offset;
uniform sampler2D harbour_sky : filter_linear_mipmap, repeat_enable;
uniform vec4 solstice = vec4(.0);
uniform float quay_blend = 0.;
uniform float ferry_passage = 0.;
uniform float manly_approach = 0.;
uniform sampler2D skytex : filter_linear_mipmap, repeat_enable;
uniform bool air = false;
uniform float clearing = 0.;
uniform float northern_light = 0.;
uniform float tour_haze = 0.;
uniform bool ferry_view = false;
uniform float late;
uniform float cloud;
uniform sampler2D wet_dome : filter_linear_mipmap, repeat_enable;
uniform sampler2D grey_dome : filter_linear_mipmap, repeat_enable;
uniform vec4 shower_grade = vec4(.32723, .4697, 1.11, 0.);
uniform float departure_amount = 0.;
uniform float wharf_light = 0.;
uniform float inlet_light = 0.;

float cove_hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(.1031, .103, .0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float cove_wisps(vec2 uv) {
	vec2 p = floor(uv), f = fract(uv);
	f = f * f * (3. - 2. * f);
	return mix(mix(cove_hash(p), cove_hash(p + vec2(1., 0.)), f.x),
	           mix(cove_hash(p + vec2(0., 1.)), cove_hash(p + vec2(1.)), f.x), f.y);
}

// Rotate the luminous side of the overcast with the sun. Translate the
// cloud sheet above the eye, not across the horizon. No buildings or foliage
// from the capture are visible in this sky-only radiance map.
vec3 stratus_clouds(vec3 ray, vec3 light, vec3 base, float weather, bool probe) {
	float stratus_layer = smoothstep(.014, .627, weather);
	float dark = smoothstep(.476, 1., weather);
	vec3 drift = vec3(-.856, .0, .517);
	float height = max(.0, ray.y + .017);
	float t = cloud_offset.x;
	float shift = sin(t * .00687) * .984 + sin(t * .0142) * .299;
	vec3 moving = normalize(ray - shift * height * drift);
	float elevation = atan(moving.y, length(moving.xz) + .000001);
	float angle = atan(moving.z, moving.x);
	float airAngle = atan(light.z, light.x);
	float st = shower_grade.y + (angle - airAngle) * .15915494;
	float top = 1.5707963;
	float channel = max(elevation, .0025);
	float v = .5 - min(top, channel + (.269 + dark * .103) * sin(channel * 2.)) * .3183099;
	vec3 a = textureLod(wet_dome, vec2(st, v), .0).rgb * shower_grade.x;
	vec3 b = textureLod(wet_dome,
	                    vec2(st + .191 + .0151 * shift,
	                         .5 - clamp(channel * 1.019 + .087 - .04 * shift, .0, top) * .3183099),
	                    .414)
	             .rgb *
	         shower_grade.x;
	vec3 scud =
	    textureLod(grey_dome,
	               vec2(st - shower_grade.y + .5986, .5 - (channel + .108 * sin(channel * 2.)) * .3183099),
	               .0)
	        .rgb *
	    1.6367;
	vec3 rain = mix(a, b, vec3(.135 + .083 * dark));
	vec3 mass = mix(scud, rain, .224 + .776 * dark);
	float h = dot(vec3(.224, .671, .105), mass);
	float lightness = .505 * pow(max(.00001, h * 2.), 1.43 + .151 * dark);
	vec3 daylight = vec3(.84, .969, 1.089);
	vec3 cold = vec3(.617, .842, 1.06);
	vec3 warmth = vec3(1.047, 1.012, .973);
	vec3 pigment = mix(mix(daylight, cold, dark), warmth, smoothstep(.226, 1.15, h) * .85);
	vec3 humid = mix(lightness * pigment, mass, .257 - .081 * dark);
	// Compress the high end for the thickest rain, keep light through thinner breaks.
	humid *= shower_grade.z * (1.137 - .318 * dark);
	humid = humid / (1. + (.147 + .144 * dark) * humid);
	float front = cove_wisps(ray.xz * 6.1 + vec2(ray.y * 2.1, .1) - drift.xz * .213 * shift);
	float distant = .56 + .221 * (1. - dark) + .081 * front;
	float tint = smoothstep(.18, .78, front) * .098 * dark;
	vec3 horizon = (vec3(.882, 1., 1.093) - tint) * distant;
	float lift = 1. - exp(-max(.0, ray.y + .003) * (12. + 4. * front));
	humid = mix(horizon, humid, .407 + .593 * lift);
	humid = mix(vec3(.111, .15, .182), humid, smoothstep(-.083, -.004, ray.y));
	vec3 subdued = min(base, vec3(1.64)) * vec3(1.04, 1.01, 1.);
	vec3 sky = mix(subdued, humid, .882 + .118 * dark);
	if (probe)
		sky = min(sky, vec3(1.8)) * .957;
	return mix(base, sky, stratus_layer);
}

void sky() {
	vec3 ray = EYEDIR;
	float lon = atan(ray.z, ray.x);
	float orient = mix(-2.36, -.35, late);
	vec2 uv = vec2(.595 + (lon - orient) * .159155, .5 - asin(max(.014, ray.y)) * .31831);
	vec3 c = texture(skytex, uv).rgb;
	vec3 col = mix(vec3(.87, 1., 1.19), vec3(1.49, .77, .45), late);
	c = min(c, vec3(11.)) * col * mix(1.20, .56, late);
	c = mix(mix(vec3(.16, .21, .25), vec3(.17, .135, .123), late), c, smoothstep(-.15, .03, ray.y));
	if (air) {
		float dusk_angle = atan(ray.z, ray.x);
		vec2 dusk_st = vec2(.598 + (dusk_angle - 3.03) * .159155, .5 - asin(max(.002, ray.y)) * .31831);
		vec3 dusk_sky = texture(skytex, dusk_st).rgb;
		float local_dusk = exp(-abs(ray.y - .056) * 7.4);
		vec3 dusk_tint = mix(vec3(.81, .97, 1.36), vec3(1.27, .92, .84), local_dusk);
		col = mix(dusk_tint, vec3(1.6, .79, .48), late * .65);
		c = min(pow(dusk_sky, vec3(1.29)), vec3(12.)) * col * .73;
	}
	if (ferry_view) {
		c *= mix(vec3(.86, .96, 1.03), vec3(.31, .55, .91), smoothstep(.012, .43, ray.y));
	}
	if (ferry_view) {
		c = mix(c, mix(vec3(.65, .82, .99), vec3(.045, .20, .54), smoothstep(-.13, .48, ray.y)),
		        .92 * clearing);
		float scatter = tour_haze * (.78 + .22 * smoothstep(-.1, .3, ray.y));
		c *= vec3(1., 1., 1.07) + scatter * vec3(.82, .93, .65);
		c += scatter * vec3(.11, .139, .166);
	}
	if (ferry_view && northern_light > 0.) {
		float altitude = smoothstep(-.08, .54, ray.y);
		vec3 field = mix(vec3(.54, .77, 1.08), vec3(.018, .074, .37), altitude);
		vec2 shelter_st = vec2(.595 + (lon + 1.28) * .159155, .5 - asin(max(.014, ray.y)) * .31831);
		vec3 shelter_mass = texture(skytex, shelter_st).rgb;
		float clouds = smoothstep(.64, 1.83, shelter_mass.r) * smoothstep(.012, .15, ray.y);
		field *= mix(vec3(1.), vec3(.33, .55, 1.01), smoothstep(.008, .44, ray.y));
		c = mix(c, mix(field, vec3(.83, .89, 1.02), .78 * clouds), northern_light);
	}
	if (ferry_view && inlet_light > .001) {
		vec2 sky_uv = ray.xz / max(.045, ray.y);
		sky_uv = sky_uv * vec2(2.45, 2.82) + vec2(4.74, -1.19);
		float sky_f = 0.;
		float sky_k = .52;
		for (int i = 0; i < 6; i++) {
			sky_f += sky_k * cove_wisps(sky_uv);
			sky_uv = mat2(vec2(1.81, 1.02), vec2(-1.02, 1.81)) * sky_uv + vec2(7.51, 6.19);
			sky_k *= .52;
		}
		float sky_w =
		    smoothstep(.39, .68, sky_f) * smoothstep(.09, .246, ray.y) * smoothstep(.17, .53, ray.x);
		vec3 sky_high = mix(vec3(.44, .69, 1.08), vec3(.031, .142, .605), smoothstep(-.042, .33, ray.y));
		c = mix(c, mix(sky_high, vec3(.98, 1.04, 1.15), sky_w), inlet_light * .83);
	}
	if (wharf_light > 0.) {
		vec2 wharf_u = ray.xz / max(.045, ray.y);
		float wharf_cloud = cove_wisps(wharf_u * 1.7) * .66 + cove_wisps(wharf_u * 4.8) * .22 +
		                    cove_wisps(wharf_u * 12.) * .12;
		vec3 wharf_sky = mix(vec3(.42, .73, 1.11), vec3(.034, .173, .72), smoothstep(-.072, .33, ray.y));
		c = mix(c,
		        wharf_sky +
		            vec3(.31, .29, .22) * smoothstep(.66, .87, wharf_cloud) * smoothstep(.044, .21, ray.y),
		        wharf_light);
	}
	if (ferry_view && departure_amount > .0) {
		float marina_horizon = 1. - smoothstep(.0, .48, ray.y);
		float marina_sunward = smoothstep(-.42, .85, ray.x);
		vec3 marina_marine = mix(vec3(.045, .154, .49), vec3(.47, .68, 1.), marina_horizon);
		marina_marine += marina_sunward * vec3(.81, .68, .48) * marina_horizon;
		float canopy_band = 1. - smoothstep(.022, .082, abs(ray.y - .133 - .052 * ray.x));
		float fibre = cove_wisps(vec2(ray.x * 5., ray.y * 78. - ray.x * 4.));
		marina_marine += vec3(.29, .32, .38) * marina_horizon;
		marina_marine +=
		    vec3(1.9, 1.8, 1.7) * canopy_band * smoothstep(-.41, .22, ray.x) * smoothstep(.2, .75, fibre);
		vec2 dock_drift = vec2(ray.x, ray.y - .09 * ray.x);
		float strand = cove_wisps(dock_drift * vec2(13., 87.) + fibre * .39);
		marina_marine = marina_marine * vec3(.87, 1.05, 1.39) +
		                smoothstep(.22, .8, strand) * canopy_band * marina_sunward * vec3(1.1, 1., .86);
		c = mix(c, marina_marine, departure_amount * .96);
	}
	if (ferry_view && manly_approach > 0.) {
		vec2 sky_l = ray.xz / max(.044, ray.y);
		float sky_p = cove_wisps(sky_l * .93) * .52 + cove_wisps(sky_l * 3.1) * .27 +
		              cove_wisps(sky_l * 6.7) * .14 + cove_wisps(sky_l * 16.1) * .07;
		float stream = smoothstep(-.14, .26, ray.x + .21 * ray.y + .22 * (sky_p - .52));
		float w_sky = smoothstep(.24, .567, sky_p) * stream * smoothstep(.015, .129, ray.y);
		vec3 dome = mix(vec3(.52, .86, 1.34), vec3(.043, .162, .57), smoothstep(-.064, .46, ray.y));
		c = mix(c, mix(dome, vec3(.98, 1.04, 1.19), w_sky), .88 * manly_approach);
	}
	if (ferry_passage > .001 && ray.y > .012) {
		vec2 sheet = ray.xz / max(.04, ray.y);
		vec2 crossing_p = sheet * vec2(.92, 1.69);
		float wisps = cove_wisps(crossing_p) * .49 + cove_wisps(crossing_p * 2.76) * .26 +
		              cove_wisps(crossing_p * 6.18) * .17 + cove_wisps(crossing_p * 14.77) * .08;
		vec2 lane = vec2((ray.x - .23 * ray.z) * 5.6, ray.y * 24.0 + ray.x * 1.33);
		float sky_haze = cove_wisps(lane * 1.76);
		float bank = .41 * cove_wisps(lane + sky_haze * .6) + .27 * sky_haze + .21 * cove_wisps(lane * 4.6) +
		             .11 * cove_wisps(lane * 12.);
		float sky_ceil = smoothstep(.09, .20, ray.y) * (1. - smoothstep(.29, .46, ray.y));
		float density = (smoothstep(.5, .77, wisps) * .25 + .71 * smoothstep(.52, .76, bank)) * sky_ceil *
		                smoothstep(-.56, .09, ray.x + .17 * ray.z) * .70;
		vec3 vault = mix(vec3(.45, .67, .96), vec3(.036, .147, .48), smoothstep(-.04, .45, ray.y));
		c = mix(c, mix(vault, vec3(1.11, 1.15, 1.28), min(1., density * 1.36)),
		        ferry_passage * .39 * smoothstep(.012, .09, ray.y));
		// A broken low marine cloud bank seen across the southern reach.
		if (ray.z > .36) {
			vec2 sky_field = vec2(ray.x, ray.y);
			float swell = cove_wisps(sky_field * vec2(18., 47.));
			float detail = cove_wisps(sky_field * vec2(67., 170.) + swell * .9);
			float scatter_sky = .44 * bank + .36 * swell + .20 * detail;
			float wispy = length((sky_field - vec2(.333, .209)) * vec2(3.1, 14.));
			float pillows = length((sky_field - vec2(.417, .289)) * vec2(5.4, 17.));
			float sky_veil = length((sky_field - vec2(.112, .184)) * vec2(4.21, 31.));
			float column = min(wispy, min(pillows, sky_veil));
			float sky_depth = 1. - smoothstep(.27, 1.07, column + 2.25 * (.53 - scatter_sky));
			float sky_layer = smoothstep(.15, .93, sky_depth) * ferry_passage * smoothstep(.36, .76, ray.z);
			c = mix(c, vec3(1.42, 1.31, 1.18) * (.52 + .77 * scatter_sky), .91 * sky_layer);
		}
		// A broken low marine cloud bank seen across the southern reach.
		if (ray.z > .36) {
			vec2 sky_field = vec2(ray.x, ray.y);
			float swell = cove_wisps(sky_field * vec2(18., 47.));
			float detail = cove_wisps(sky_field * vec2(67., 170.) + swell * .9);
			float scatter_sky = .44 * bank + .36 * swell + .20 * detail;
			float wispy = length((sky_field - vec2(.333, .209)) * vec2(3.1, 14.));
			float pillows = length((sky_field - vec2(.417, .289)) * vec2(5.4, 17.));
			float sky_veil = length((sky_field - vec2(.112, .184)) * vec2(4.21, 31.));
			float column = min(wispy, min(pillows, sky_veil));
			float sky_depth = 1. - smoothstep(.27, 1.07, column + 2.25 * (.53 - scatter_sky));
			float sky_layer = smoothstep(.15, .93, sky_depth) * ferry_passage * smoothstep(.36, .76, ray.z);
			c = mix(c, vec3(1.42, 1.31, 1.18) * (.52 + .77 * scatter_sky), .91 * sky_layer);
		}
		float high_sky = smoothstep(.08, .36, ray.y);
		c *= mix(vec3(1.), mix(vec3(.82, 1.1, 1.29), vec3(.44, .51, .97), high_sky),
		         ferry_passage * smoothstep(.012, .08, ray.y));
	}
	float veil = dot(c, vec3(.22, .67, .11));
	if (ferry_view) {
		float west = ferry_passage * smoothstep(.43, .88, -ray.x) * smoothstep(.055, .32, ray.y);
		c *= mix(vec3(1.), vec3(.854, .862, .844), west);
	}
	COLOR = mix(c, vec3(.39, .48, .57) * (.38 + .53 * min(veil, 1.4)), cloud);

	float high = smoothstep(.0, .51, ray.y);
	vec3 blue = mix(vec3(1.75, 2.12, 2.96), vec3(.42, .73, 1.48), high);
	blue *= mix(vec3(1.96, 1.94, 1.67), vec3(.43, .55, .84), smoothstep(-.021, .31, ray.y));
	blue *= 1. + .45 * ray.x;
	COLOR = mix(COLOR, blue, .88 * quay_blend);
	// A high dynamic range daylight dome. Clamp above the photographic horizon
	// so that hills, structures and boats from the source never enter Sydney.
	if (!air) {
		float sky_base = clamp(ray.y, .167, .99999);
		vec2 eq = vec2(.60010 + (lon + .785398) * .15915494, .5 - asin(sky_base) * .318309886);
		vec3 hdr = min(vec3(19.), textureLod(harbour_sky, eq, 0.).rgb * 4.32);
		float local_sky = smoothstep(.026, .29, ray.y);
		vec3 marine = mix(vec3(.98, 1.19, 1.54), hdr * vec3(.96, 1.025, 1.08), local_sky);
		float dusk = (1. - late) * (1. - cloud);
		float power = ferry_view ? .0 : .45;
		COLOR = mix(COLOR, marine, dusk * power);
		float east = smoothstep(.008, .26, ray.y);
		// Away from the sun the open harbour deepens towards blue.
		float sunward = smoothstep(-.41, .30, ray.x);
		COLOR = mix(COLOR, marine * vec3(.95, 1., 1.07), quay_blend * east * sunward * .076);
		float cirrus = cove_wisps(vec2(ray.x * 6.7, ray.y * 58. - .29 * ray.x));
		float band = smoothstep(.053, .094, ray.y) * (1. - smoothstep(.094, .14, ray.y));
		float glow = pow(max(.0, dot(ray, normalize(vec3(.66, .21, -.74)))), 8.);
		vec3 halo = vec3(.97, 1.13, 1.57) + .53 * glow * vec3(1., .75, .4);
		COLOR = mix(COLOR, halo, .119 * quay_blend * east * sunward);
		COLOR *= mix(vec3(1.), mix(vec3(.78, .81, .91), vec3(1.01, .99, 1.035), sunward),
		             quay_blend * smoothstep(.01, .194, ray.y));
		COLOR += quay_blend * band * vec3(.58, .49, .41) * smoothstep(.35, .77, cirrus);
	}
	if (solstice.w > .001) {
		// Advect the photographed upper cloud layer. A fixed disc and a gently
		// converging horizon keep the landmarks and speculars on the same axis.
		float phase = cloud_offset.x * .00738;
		float under = max(.0, ray.y + .032);
		float away = 1. - smoothstep(.92, .997, dot(ray, solstice.xyz));
		float sky_moving = sin(phase) * .322 * under * away * cloud_offset.y;
		vec3 advected = normalize(ray + vec3(.831, .0, -.46) * sky_moving);
		vec2 discUV = vec2(.595 + (atan(advected.z, advected.x) + 2.36) * .15915494,
		                   .5 - asin(clamp(advected.y, .0016, .999995)) * .3183099);
		vec3 sunDirection = solstice.xyz;
		vec3 disk = vec3(1., .842, .598);
		vec3 sky_local = textureLod(skytex, discUV, .0).rgb;
		float through = clamp(dot(ray, sunDirection), .0, 1.);
		float haze = 1. - smoothstep(-.033, .043, ray.y);
		sky_local = mix(sky_local, vec3(.792, .846, .93) * (1. + through * through * .37), haze * .589);
		// lower hemisphere = sunlit water and ground return, not a blue-black void.
		vec3 ground_bounce = vec3(.15, .205, .24) + vec3(.36, .35, .3) * clamp(solstice.y, .0, 1.);
		sky_local = mix(ground_bounce, sky_local, smoothstep(-.08, -.007, ray.y));
		if (AT_CUBEMAP_PASS) {
			sky_local = min(sky_local, vec3(3.2));
			sky_local *= .86;
		} else {
			float disc = 1. - smoothstep(.00415, .00578, length(ray - sunDirection));
			// Recover the shoulder of the photographed sun (a region clipped
			// to 27,27,27) before adding the true solar disc. Keep the sky hue.
			float low = 1. - smoothstep(.126, .435, sunDirection.y);
			float along = through * through;
			float sky_halo = along * along * along;
			float luma = dot(sky_local, vec3(.2126, .7152, .0722));
			float toe = mix(3.18, 1.64, low);
			float sky_x = max(.0, luma - toe);
			float capacity = mix(3.83, 2.23, low);
			float recover = (toe + capacity * sky_x / (sky_x + capacity)) / max(.01, luma);
			sky_local *= min(1., recover);
			vec3 sky_warmth = mix(vec3(1., .965, .891), vec3(1.264, .892, .566), low);
			float sky_scatter = smoothstep(.681, .982, through) * (1. - smoothstep(.29, .64, ray.y));
			float sky_band = smoothstep(.016, .109, ray.y) * (1. - smoothstep(.189, .387, ray.y));
			sky_local *= mix(vec3(1.), sky_warmth, low * (.52 * sky_scatter + .203 * sky_band));
			disk = mix(vec3(1., .936, .804), vec3(1., .736, .362), low);
			float inner = 1. / (1. + (1. - through) * 13177.);
			float amber = inner * 4.88 + 3.16 * pow(through, 1051.);
			sky_local += disk * (.263 * sky_halo + .617 * pow(through, 97.) + amber + disc * 35.);
			sky_local += vec3(.127, .046, .007) * sky_scatter * low;
		}
		float gray = dot(sky_local, vec3(.21, .72, .07));
		float sky_marine = smoothstep(.004, .18, ray.y) * (1. - smoothstep(.29, 1.93, gray)) * cloud_offset.y;
		sky_local *= mix(vec3(1.), vec3(.885, .986, 1.069), sky_marine);
		vec3 salt = mix(vec3(.951, 1., 1.128), vec3(1.051, .99, .93), through);
		sky_local = mix(sky_local, salt, cloud_offset.z * .208 * exp(-abs(ray.y) * 22.));
		COLOR = sky_local;
		if (cloud > .00001)
			COLOR = stratus_clouds(ray, sunDirection, sky_local, cloud, AT_CUBEMAP_PASS);
	} else if (cloud > .02 && late > .01 && !air && !ferry_view) {
		vec3 sunset = normalize(vec3(-.925, .16, .337));
		vec3 rain = stratus_clouds(ray, sunset, COLOR, cloud, AT_CUBEMAP_PASS);
		COLOR = mix(COLOR, rain * mix(vec3(.778, .649, .643), vec3(.474, .54, .619), cloud),
		            smoothstep(.014, .748, cloud));
	}
}
