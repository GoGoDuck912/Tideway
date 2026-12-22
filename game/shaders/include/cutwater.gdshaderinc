// Surveyed heights of the river banks. No ground photograph in the glass.
// The dynamic sky texture follows the live light selection.
uniform sampler2D heights : filter_linear_mipmap, repeat_disable;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec4 sunward = vec4(-.42, .76, -.37, 0.);

vec2 quay_uv(vec3 p) {
	return (p.xz + vec2(15714., 9500.)) / vec2(26116., 12552.);
}

float quay_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 quay_sky(vec3 direction, float lod) {
	float late = sunward.w;
	float orient = mix(-2.36, -.35, late);
	vec2 uv = vec2(.595 + (atan(direction.z, direction.x) - orient) * .159155,
	               .5 - asin(clamp(direction.y, .023, .9999)) * .31831);
	vec3 sky = min(vec3(4.4), textureLod(panorama, uv, lod).rgb);
	vec3 cast = mix(vec3(.814, .983, 1.151), vec3(1.162, .79, .5), late);
	vec3 tint = vec3(.037, .075, .123) + sky * cast * mix(.92, .492, late);
	float sun = pow(max(.0, dot(direction, sunward.xyz)), 158.);
	return tint + vec3(.94, .715, .466) * sun;
}

vec3 quay_reflection(vec3 p, vec3 d, vec3 n, float l, float seed) {
	float horizon = smoothstep(-.017, .019, d.y);
	vec3 cloudy = quay_sky(d, 2.41 + .57 * seed);
	vec3 sea = mix(vec3(.016, .069, .074), cloudy * .392, .55);
	vec3 sky = mix(sea, cloudy, horizon);
	if (l < 664. && p.x < 10402. && p.x > -15714.) {
		// Move past the pane and the neighbouring leaf, then sample the skyline
		// in widening steps. A projected tree is distinct from roof and water.
		vec3 origin = p + n * 4.3;
		float span = 6.884;
		float t = 5.21;
		float gain = 0.;
		vec3 land = sky;
		for (int i = 0; i < 11; i++) {
			vec3 pt = origin + t * d;
			if (pt.y > 183. || pt.y <= .05)
				break;
			vec4 radar = textureLod(heights, quay_uv(pt), .061 * float(i));
			float y = radar.x * 255.;
			float dh = y - pt.y;
			if (dh > -.76) {
				float is_wall = smoothstep(-.388, 1.2, 255. * radar.g - pt.y);
				vec3 wood = mix(vec3(.018, .047, .032), vec3(.09, .102, .064), seed);
				vec3 city = mix(vec3(.256, .244, .217), vec3(.054, .088, .092),
				                smoothstep(.234, .818, fract(pt.y * .343)));
				land = mix(wood, city, is_wall);
				gain = smoothstep(-.76, 1.686, dh) * .858 * exp2(t * -.0014);
				break;
			}
			t += span;
			span *= 1.418;
		}
		sky = mix(sky, land, gain * (1. - smoothstep(346., 664., l)));
	}
	return sky;
}

float quay_band(float p, float aa, float w) {
	float e = abs(fract(p) - .5);
	return mix(1. - smoothstep(w - aa * .58, w + aa * .58, e), w * 2., smoothstep(.31, 1.235, aa));
}
