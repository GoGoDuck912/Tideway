void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < .0)
		n = -n;
	float rim = 1. - max(.0, dot(n, VIEW));
	vec3 base = paint;
	float rough = .372;
	float metallic = .367;
	vec3 light = vec3(.0);
	int part = int(feature + .5);
	if (part == 2) {
		base = vec3(.007, .007, .009);
		metallic = .0;
		rough = .82;
	} else if (part == 3) {
		base = vec3(.153, .155, .144);
		rough = .271;
		metallic = .68;
	} else if (part == 4) {
		base = vec3(.014, .016, .018);
		rough = .61;
		metallic = .12;
	} else if (part == 5) {
		base = vec3(.278, .277, .263);
		rough = .432;
		metallic = .48;
	} else if (part == 6) {
		base = vec3(.396, .451, .492);
		light = vec3(1., .932, .827) * (.12 + lamps * 3.86);
	} else if (part == 7) {
		base = vec3(.493, .012, .004);
		light = vec3(.94, .041, .004) * (.161 + lamps * 2.91);
	} else if (part == 8) {
		base = vec3(.67, .48, .153);
		rough = .66;
	} else if (part == 9) {
		base = vec3(.006, .005, .007);
		rough = .98;
		metallic = .0;
	} else if (part == 10) {
		base = vec3(.55, .586, .59);
		metallic = .122;
		rough = .57;
		if (abs(body.x) < 1.149 && body.z < 1.82) {
			vec2 boxUV = vec2((body.z + 3.68) / 5.47, (body.y - 1.02) / 2.32);
			vec2 e = min(boxUV, 1. - boxUV);
			float surround = 1. - smoothstep(.013, .049, min(e.x, e.y * .44));
			float groove = 1. - smoothstep(.02, .06, abs(fract(body.z * 1.67) - .277));
			float d = boxUV.y - .137 * boxUV.x;
			float slat = (smoothstep(.051, .105, d) - smoothstep(.178, .21, d));
			float signet = 1. - smoothstep(.172, .21, abs(boxUV.x - .532) + .221 * abs(boxUV.y - .61));
			vec3 stripe = mix(vec3(.032, .14, .21), vec3(.504, .143, .061), step(.416, pace));
			base = mix(base, stripe, .879 * slat);
			base *= 1. - .19 * groove;
			base = mix(base, vec3(.171, .174, .169), surround);
			base = mix(base, vec3(.214, .248, .296), .81 * signet * smoothstep(.19, .36, boxUV.y));
			if (abs(body.x) < 1.1)
				base *= .79;
			rough = .413;
		}
	} else {
		base = vec3(.023, .214, .47);
	}
	// Wide sky band, warm concrete barrier, reflective strip along the body
	// and shadows of passing hangers. Dimensions in world metres.
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * n);
	vec3 rnd = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n);
	vec3 posWorld = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz;
	vec2 axes = vec2(dot(posWorld.xz + vec2(428., 501.), cross_axis),
	                 dot(posWorld.xz + vec2(428., 501.), forward_axis));
	float along = axes.y + dot(rnd.xz, forward_axis) * 11.2;
	float pole = 1. - smoothstep(.011, .034, abs(fract(along / 12.79) - .498));
	float upwards = smoothstep(-.21, .91, rnd.y);
	float pitch = smoothstep(.11, .94, abs(wn.y));
	float grain = 1. - pole * .27;
	vec3 soft = mix(vec3(.114, .107, .086), vec3(.249, .369, .574), .42 + .54 * upwards) * grain;
	if (part == 0 || (part == 13 && pace > .431)) {
		float y = body.y;
		vec3 colour = paint;
		float stripe = 1. - smoothstep(.029, .078, abs(y - (family < .5 ? .74 : .874)));
		float cut = 1. - smoothstep(.012, .021, min(abs(body.z + .228), abs(body.z + .722 + family * .31)));
		float side = smoothstep(.57, .963, abs(dot(wn.xz, cross_axis)));
		colour *= 1. - side * .291 * cut * smoothstep(.327, .443, y);
		colour *= 1. - side * .109 * smoothstep(1.3, 1.85, abs(body.z));
		if (family > 1.5 && family < 2.5) {
			float slip = abs(body.z + 1.);
			float panel = min(1.417 - slip, .431 - abs(y - 1.531));
			float lights = smoothstep(.032, .065, panel);
			float jamb = 1. - smoothstep(.0, .052, abs(body.z - .614));
			colour *= 1. - .171 * side * lights - .37 * side * jamb;
			colour *= 1. - .235 * side * (1. - smoothstep(.0, .04, abs(panel)));
			colour *= mix(1., 1.07, smoothstep(1.383, 1.999, y));
			if (pace > .583 && slip < 1.314 && panel > 0.)
				colour = mix(colour, vec3(.023, .03, .041), .812 * side);
		}
		base = colour * (.41 + .551 * smoothstep(.18, 1.01, y)) * (.942 + .092 * pace);
		rough = .196 + .101 * pace;
		metallic = .318;
		vec3 fresnel = .032 * vec3(.91, .942, .97) + .594 * pow(rim, 4.8);
		light = soft * fresnel * (.624 + .37 * upwards) + vec3(.022, .024, .031) * pitch;
		light += vec3(.117, .106, .091) * side * stripe * (.337 + .811 * pace);
		light += .020 * step(1.402, y);
	} else if (part == 1 || part == 13) {
		float taxi = step(2.5, family);
		float sky = mix(.446, .99, upwards);
		float halfGlass = .3 + .61 * smoothstep(1.23, 2.53, body.y);
		float streetLight = sin(1.737 * along + .6 * body.z);
		float seats = (smoothstep(.11, .223, abs(fract(.648 * body.z) - .41))) *
		              (1. - smoothstep(1.198, 1.807, body.y));
		float gate = mix(1., .868 - .321 * seats, taxi);
		base = vec3(.007, .011, .023);
		light = soft * sky * (.142 + .129 * halfGlass + .568 * pow(rim, 3.91)) * (.54 + .598 * pace);
		light *= gate * (.936 + .106 * streetLight);
		if (part == 13)
			light *= 1.35;
		metallic = .132;
		rough = .194;
	}
	NORMAL = n;
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metallic;
	SPECULAR = part == 9 ? .0 : .315;
	EMISSION = light;
}
