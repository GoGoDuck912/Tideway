// The cockpit camera compensates for heave and slides aft by up to a hand's
// breadth. Match the same eye relief in the upper suit and sleeve model only.
// The cuffs are fully in the common physical frame, even during a head turn.
uniform vec3 visor_shift = vec3(.0);

void shoulder_fit(inout vec3 p, vec3 bind, float arm, float seam) {
	float hold = 1. - smoothstep(.21, 1.644, seam) * smoothstep(.268, .803, arm);
	hold *= smoothstep(.187, .427, bind.y + .486 * arm);
	p += visor_shift * hold;
}
