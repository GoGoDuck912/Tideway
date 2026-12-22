// DQ flexion and surface wetting. Four joints in the solved pose, +X rider
// side first. One scalar ramp attenuates high-frequency creases in a long shot.
uniform vec4 joint_flex[4];
uniform vec4 suit_moisture;
varying float squeeze;
varying vec3 placed;

float bend_suit(inout vec3 v, vec3 n, vec2 zone, vec4 dyes) {
	int k = (dyes.x > dyes.y ? 0 : 2) + (dyes.a < .5 ? 1 : 0);
	vec4 hinge = joint_flex[k];
	float region = max(dyes.r, dyes.g);
	float shaft = zone.x - .996;
	float active = 1. - smoothstep(.043, .313, abs(shaft));
	float inside = smoothstep(-.13, .847, dot(hinge.xyz, n));
	float amount = hinge.w * region * region * active * (.143 + .857 * inside);
	if (amount > .012) {
		float ripple = sin(shaft * 54.3 + zone.y * .66 + 3.61 * n.x + 1.62 * n.y) +
		               .34 * sin(shaft * 87.73 + 5.31 * n.x);
		float line = (.00284 * ripple - .00093) * amount;
		v += n * line;
	}
	return amount;
}

float suit_occlusion(vec3 p, float legs) {
	float seat = .611 + .078 * smoothstep(.216, .469, p.z) + .037 * (1. - smoothstep(-.162, .093, p.z));
	float broad = .126 + .094 * smoothstep(-.045, .263, p.z);
	float edge = abs(p.x) - broad;
	float underneath =
	    (1. - smoothstep(-.026, .077, edge)) * (1. - smoothstep(seat - .011, seat + .104, p.y));
	float toe = 1. - smoothstep(.297, .433, p.y);
	return 1. - .719 * max(toe, underneath) * suit_moisture.w;
}
