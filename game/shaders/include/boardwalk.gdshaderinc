// A path is stored in world metres, while stance and stride are local to
// an actor. Return the translation in actor x/z plus a heading unit vector.
// At either end of a walkway keep both the person and the contact lobes on
// the deck. The old sawtooth wrapped via a two-metre vertical displacement.
vec4 pedestrian_pose(float time, vec4 info, float unit_scale, vec2 address) {
	float len = info.b;
	if (len < .1)
		return vec4(0., 0., 1., 0.);
	float step_rate = 1.319 + .081 * sin(len * .377);
	// Preserve the deliberately spaced crowd samples across the entire
	// circuit. Bounded individual variations cannot accumulate into bunching.
	float progress = 2. * info.a + (time * step_rate + .081 * sin(time + 6.283 * info.r)) / len;
	float end_index = floor(progress + .5);
	float local = (progress - end_index) * len;
	float reverse = mod(end_index, 2.);
	float sign_dir = 1. - 2. * reverse;
	// More passing room on the reserve paths. Wharves and stair
	// runs retain their narrower envelope.
	bool reserve = address.x < -1210. && address.x > -1404. && address.y < 239. && address.y > -158.;
	float brake = min(reserve ? .947 : .854, len * .221);
	float arc = smoothstep(-brake, brake, local);
	float q = max(.0, brake - abs(local));
	float x = sign_dir * (abs(local) + .5 * q * q / brake - .5 * len);
	float a = 3.14159265 * (reverse - 1. + arc);
	// Passing lanes. Mirror the offset at each end as the tangent reverses.
	float lane = reserve ? min(.366, .418 * brake) : min(.312, .342 * brake);
	float z = sign_dir * lane * (1. - 2. * arc);
	return vec4(vec2(x, z) / unit_scale, cos(a), sin(a));
}

vec2 walk_turn(vec2 v, vec4 motion) {
	return mat2(motion.zw, vec2(-motion.w, motion.z)) * v;
}

// Heel location and weight on either foot, used by both rendering passes.
// During the planted half-cycle, adapt step length to world speed and
// scale. The truncated arcsine keeps heel velocity bounded at toe-off.
float walk_pace(vec4 info, float unit_scale, vec4 motion) {
	float v = (1.319 + .081 * sin(info.b * .377)) / unit_scale;
	float omega = (.91 + info.r * .264) * 5.61;
	return (v / omega) * (.632 + .368 * abs(motion.z));
}

vec3 walk_stride(float moving, float side, float theta, float spread, float posture, float pace) {
	float step_height = side * sin(theta);
	float lift = max(0., side * cos(theta));
	float a = step_height * step_height;
	float reach = pace * step_height * (1. + a * (.166667 + a * (.075 + .04464 * a)));
	float x = moving * (reach - .157 * lift) + side * posture * 1.28 * (1. - moving);
	float y = moving * (.074 * lift + .003 * a);
	float z = side * (.035 + spread) * (1. - moving);
	return vec3(x, y, z);
}
