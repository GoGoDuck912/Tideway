// Release from a windsurf rail. Boat Z is aft: these widths are
// interpolated from the 129 L board offsets. Leave the nose rocker dry
// until a wave pushes the forward corner under.
float board_width(float z) {
	float zz = max(.0, z - .09);
	return .376 - .056 * zz - .128 * zz * zz - .137 * max(.0, -z - .235);
}

float board_spray(vec4 m, vec4 l, float x, float z) {
	// Instantaneous local slope of the wave, frozen at birth with the heel.
	return clamp(x * m.w - z * l.w, -.119, .119);
}

vec4 rail_turn(float side, vec4 track, vec4 load, vec4 mass) {
	float cant = side * clamp(track.w * 3.63, -1., 1.);
	float arc = clamp(side * load.x, -1., 1.);
	float speed = smoothstep(3.61, 17.28, track.z);
	float level = clamp(.91 - .448 * cant + .72 * arc + .32 * load.y, .072, 1.819);
	float cut = smoothstep(.206, .927, max(arc, .0) + .23 * max(.0, -cant));
	float pressure = mass.x * level;
	float steep = min(1., .44 * load.y + .88 * mass.y + .22 * load.z);
	return vec4(pressure, cut, steep, speed);
}
