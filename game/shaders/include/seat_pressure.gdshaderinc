// Local positions in craft metres. No shader time dependency, including in a paused orbit.
instance uniform vec4 seat_contact : instance_index(2) = vec4(0.);
instance uniform vec4 right_leg : instance_index(3) = vec4(0.);
instance uniform vec4 left_leg : instance_index(4) = vec4(0.);

float seat_pressure(vec2 xz) {
	vec2 p = xz - seat_contact.xz;
	float side = abs(p.x);
	float form = 1. - smoothstep(.106, .212, side);
	form *= .682 + .318 * smoothstep(.0, .078, side);
	form *= smoothstep(-.258, -.061, p.y) * (1. - smoothstep(.062, .202, p.y));
	return form * seat_contact.w;
}

void compress_seat(inout vec3 p, inout vec3 n) {
	if (seat_contact.w <= .0 || p.y < .47 || p.y > .736 || abs(p.x) > .25 || p.z < -.09 || p.z > .469)
		return;
	// The stitch, edging and shoulder of the saddle compress as a single garment.
	float phase = smoothstep(.478, .561, p.y);
	float c = seat_pressure(p.xz);
	vec2 slope = .5 *
	             (vec2(seat_pressure(p.xz + vec2(.003, .0)), seat_pressure(p.xz + vec2(.0, .003))) -
	              vec2(seat_pressure(p.xz - vec2(.003, .0)), seat_pressure(p.xz - vec2(.0, .003)))) /
	             .003;
	p.y -= phase * c;
	n.xz += n.y * phase * slope;
	n = normalize(n);
}

float upholstery(vec3 p, vec3 l, vec3 r, float h, float shade, float radius) {
	vec3 a = r - l;
	float k = clamp(dot(a, p - l) / max(1.e-6, dot(a, a)), .0, 1.);
	vec3 d = p - l - k * a;
	float th = mix(h, shade, k);
	return 1. - smoothstep(th * th, (th + radius) * (th + radius), dot(d, d));
}

float seat_contact_weight(vec3 p) {
	if (seat_contact.y <= 0. || p.y < .235 || p.z < -.538 || p.z > .838)
		return 1.;
	vec3 x = seat_contact.xyz;
	vec3 knee = p.x < x.x ? left_leg.xyz : right_leg.xyz;
	vec3 leg = x + vec3(sign(knee.x) * .107, -.013, .008);
	vec3 boot = vec3(sign(knee.x) * .367, .394, .187);
	float radii = upholstery(p, leg, knee, .142, .078, .116);
	float shin = upholstery(p, knee, boot, .068, .04, .111);
	float pad = upholstery(p, boot - vec3(.0, .034, .156), boot + vec3(.0, -.033, .036), .048, .044, .064);
	// Softer fill under a rider who is supporting their weight on both feet.
	vec3 d = (p - x - vec3(.0, -.027, .023)) * vec3(.783, 1., .773);
	float under = 1. - smoothstep(.018, .064, dot(d, d));
	return clamp((1. - .731 * pad) * (1. - .58 * shin) * (1. - .698 * max(under, radii)), .183, 1.);
}
