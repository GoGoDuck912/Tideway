uniform vec4 centre[112];
global uniform vec4 sun_radiance;
varying vec2 shelter;
uniform vec4 turn[112];
uniform float air = .0;
uniform float moisture = .0;
uniform float tick = .0;
varying vec3 comb;
varying vec3 axis;
varying float shade;
varying float lane;

vec3 rotate_hair(vec4 q, vec3 v) {
	return v + 2. * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void hair_wind(inout vec3 hair_p, inout vec3 hair_n, vec2 hair_u, vec2 hair_v, vec4 hair_c, mat3 model,
               mat3 eye, out vec3 path, out vec2 lit) {
	float u = clamp(15. * hair_u.y, .0, 15.);
	int lane_index = int(round(hair_v.y)) % 7;
	int j = min(int(u), 14);
	int k = 16 * lane_index + j;
	float h = u - float(j);
	vec4 q = normalize(mix(turn[k], turn[k + 1] * sign(dot(turn[k], turn[k + 1])), h));
	// Interpolate the wind guides smoothly, including the two ends. An
	// abrupt change of tangent otherwise cuts across all adjacent locks.
	vec3 a = centre[k].xyz;
	vec3 b = centre[k + 1].xyz;
	vec3 m0 = j > 0 ? .5 * (b - centre[k - 1].xyz) : (b - a);
	vec3 m1 = j < 14 ? .5 * (centre[k + 2].xyz - a) : (b - a);
	vec3 pos = mix(a, b, h * h * (3. - 2. * h)) + h * (1. - h) * ((1. - h) * m0 - h * m1);
	float current = float(lane_index);
	float tail_tick = tick - .161 * max(0., hair_u.y);
	float lock_id = hair_u.x * 1.387 + current * 1.872;
	float wave = sin(tail_tick * 29.91 + lock_id + hair_u.y * 3.) * .0098 +
	             .0068 * cos(tail_tick * 38.04 + current - .417 * lock_id - hair_u.y * 3.7);
	float factor = smoothstep(.246, .863, hair_u.y) * (.178 + .703 * air) * (1. - .188 * moisture);
#ifdef LOOSE_FIBRES
	factor *= 1.486;
#endif
#ifdef EDGE_LAYER
	factor *= 1.386;
#endif
	// A wet lock retains its broad curves. The fine ripples tighten
	// as the water drains, then separate after catching the wind.
	float action = smoothstep(.024, .374, hair_u.y);
	// Lateral motion of the loose ends is reduced under aerodynamic load.
	// Keep all three optical layers centred on the same guide.
	hair_p *= 1. - (.157 * moisture + .196 * smoothstep(.187, 1.06, air)) * action;
	hair_p += vec3(wave * factor, factor * .0113 * sin(18.83 * tail_tick + lock_id),
	               factor * .0056 * cos(16. * hair_u.y + current + 8.27 * tick));
	hair_p = pos + rotate_hair(q, hair_p);
	hair_n = normalize(rotate_hair(q, hair_n));
	vec3 heading = rotate_hair(q, hair_c.rgb * 2. - 1.);
	path = normalize(eye * heading);

	// Estimate current optical thickness in the sun direction from the
	// transported guides. Release each layer as its neighbours separate.
	vec3 strand_light = sun_radiance.xyz * model;
	vec3 skull = centre[3 * 16].xyz + rotate_hair(turn[0], vec3(.0, -.004, -.108));
	vec3 radial = hair_p - skull;
	float cap = dot(normalize(radial), strand_light);
	float thickness = .0;
	float strand_distance = .0;
	for (int c = 0; c < 7; c++) {
		int o = c * 16 + j;
		vec3 delta = mix(centre[o].xyz, centre[o + 1].xyz, h) - hair_p;
		float projected = dot(delta, strand_light);
		float overlap = max(.0, dot(delta, delta) - projected * projected);
		float density = 1. - smoothstep(.00002, .001682, overlap);
		thickness += density * smoothstep(-.031, .056, projected);
		strand_distance += 1. - smoothstep(.00012, .00235, dot(delta, delta));
	}
	float scalp = (1. - smoothstep(-.138, .104, hair_u.y)) * (1. - smoothstep(.061, .157, length(radial)));
	float veil = mix(1., .28 + .72 * smoothstep(-.9, .46, cap), scalp);
	float fall = (1. - smoothstep(.337, 1.07, hair_u.y));
	float strand_shade = (.61 * thickness + .19 * strand_distance) * fall;
	lit = vec2(exp2(-strand_shade) * veil, mix(.24, 1., smoothstep(.066, .143, length(radial))));
}
