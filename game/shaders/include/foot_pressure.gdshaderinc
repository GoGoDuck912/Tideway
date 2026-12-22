// Two independent boot transforms in board metres. Analytic, soft
// support on the deck moves with the actual ankles between the straps.
instance uniform vec4 left_boot : instance_index(5) = vec4(.0);
instance uniform vec4 right_boot : instance_index(6) = vec4(.0);
instance uniform vec4 boot_rotation : instance_index(7) = vec4(.0);

float sole_distance(vec3 p, vec4 shoe, vec2 heel, bool pad) {
	vec2 d = p.xz - shoe.xy;
	vec2 xz = vec2(dot(d, vec2(shoe.w, -shoe.z)), dot(d, shoe.zw));
	float u = clamp((.04 - xz.y) / .196, .0, 1.);
	float l = length(vec2(xz.x + .0043, xz.y - clamp(xz.y, -.141, .019)));
	float height = heel.x + heel.y * xz.y - .083 - p.y;
	float w = max(.0, height);
	float radius = mix(.037, .052, u);
	float alpha = 1. - smoothstep(.0, pad ? .042 : .168, w);
	float padding = pad ? .024 : .054 + w * .382;
	return alpha * (1. - smoothstep(radius - .011 + w * .076, radius + padding, l));
}

float boot_contact(vec3 p, bool pad) {
	return max(sole_distance(p, left_boot, boot_rotation.xy, pad),
	           sole_distance(p, right_boot, boot_rotation.zw, pad));
}

void board_contact(inout vec3 p, int finish) {
	if (boot_rotation.x > .0 && p.z > -.16 && finish == 15) {
		float density = boot_contact(p, true);
		p.y -= density * .0038;
	}
}

float deck_shadow(vec3 p) {
	if (boot_rotation.x == .0 || p.y < .036 || p.y > .122 || p.z < -.811)
		return 1.;
	return 1. - .678 * boot_contact(p, false);
}
