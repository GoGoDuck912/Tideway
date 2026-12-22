shader_type spatial;
render_mode cull_disabled;
uniform vec2 people[16];
varying vec3 p;
varying vec3 a;

float grain(vec2 x) {
	vec3 z = fract(x.xyx * vec3(.1071, .11369, .13787));
	z += dot(z, z.yzx + 19.19);
	return fract((z.x + z.y) * z.z);
}

void vertex() {
	p = VERTEX;
	a = NORMAL;
}

void fragment() {
	float kind = UV.x;
	vec2 st = abs(a.y) > .7 ? p.xz : (abs(a.x) > .7 ? p.zy : p.xy);
	vec3 base = COLOR.rgb;
	vec3 world = (MODEL_MATRIX * vec4(p, 1.)).xyz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
	float side = min(abs(p.x + 11.37), abs(p.x + 15.67));
	float n = grain(floor(st * 180.));
	float stain = grain(floor(st * vec2(9., 61.)));
	float ao = (.63 + .37 * smoothstep(0., .28, side)) * (.76 + .24 * smoothstep(.0, .18, abs(p.y - 1.884)));
	float ambient = .11 + .08 * (1. - smoothstep(-15., -12., p.x));
	float shadow = 0.;
	if (kind > .5 && kind < 1.5) {
		vec2 cell = fract(st * vec2(2., .9));
		float edge = min(min(cell.x, 1. - cell.x), min(cell.y, 1. - cell.y));
		base *= .77 + .18 * n + .135 * grain(floor(st * vec2(2., .9))) + .074 * stain;
		base *= .72 + .28 * smoothstep(0., .009, edge);
		if (p.z < 6.1 && p.z > 3.39 && abs(p.x + 13.46) < 1.74 && fract((p.x + p.z) * .98) < .46) {
			base = vec3(.77, .46, .049) * (.72 + .24 * n);
		}
		for (int j = 0; j < 16; j++) {
			vec2 d = people[j] - p.xz;
			float r = dot(d, d);
			if (r < 1.8) {
				shadow = max(shadow, .61 * exp(-r * 12.) + .23 * exp(-r * 2.6));
			}
		}
		ao *= 1. - shadow;
		ambient += .15 * pow(max(.0, 1. - abs(eye.y)), 3.);
	}
	if (kind > 3.5 && kind < 4.5) {
		vec2 f = abs(fract(st * vec2(1.05, .6579)) - .5);
		float seam = smoothstep(.493, .5, max(f.x, f.y));
		float stud = (1. - smoothstep(.021, .034, length(vec2((f.x - .478) * 4., fract(p.z * 6.) - .5))));
		base *= 1. - .33 * seam - .43 * stud;
		ambient += .095 + .18 * pow(max(0., 1. - abs(eye.y)), 4.);
	}
	vec3 spill = vec3(0.);
	float glow =
	    exp(-.49 * pow(abs(p.x + 13.28), 2.) - 1.5 * pow(abs(mod(p.z - 4.04 + 1.52, 3.04) - 1.52), 2.));
	if (kind > 1.5 && kind < 2.5) {
		METALLIC = .44;
		ROUGHNESS = .29 + .15 * stain;
		ambient += .12 + .35 * pow(max(0., 1. - abs(dot(NORMAL, VIEW))), 3.);
	} else {
		METALLIC = .025;
		ROUGHNESS = .43 + .14 * n;
	}
	if (kind > 5.5 && kind < 6.5 && fract((p.x + p.y * .78) * 7.) < .46)
		base = vec3(.038);
	if (kind > 6.5 && kind < 7.5)
		base *= .88 + .13 * stain;
	// Soffit response to the open edge and the alternating skylights.
	if (kind > 3.5 && kind < 4.5 && p.z > 3.25) {
		float door = 1. - smoothstep(4., 12., p.z);
		float strip = exp(-.68 * abs(p.x + 15.54));
		float patch = .51 + .49 * cos(2.06 * p.z);
		float seam = abs(fract((p.x + 13.48) * .5) - .5);
		float edge = 1. - smoothstep(0., .94, side);
		base *= vec3(1., .94, .864) * (.217 + .078 * door + .136 * strip * patch + .04 * glow) *
		        (1. - .32 * edge);
		// Approximate the broad reflection of the wharf openings in brushed panels.
		// Project a local reflected sightline onto the column plane, in metres.
		vec3 local_eye = eye * mat3(MODEL_MATRIX);
		float reach = max(0., p.x + 15.50) / max(.06, local_eye.x);
		float rz = p.z - reach * local_eye.z;
		float ry = p.y + reach * local_eye.y;
		float bay = abs(mod(rz - 4.32 + 1.555, 3.11) - 1.555);
		float aperture =
		    smoothstep(.04, .47, bay) * smoothstep(2.31, 3.15, ry) * (1. - smoothstep(4.29, 4.55, ry));
		aperture *=
		    smoothstep(.0, .17, local_eye.x) * smoothstep(3., 5., rz) * (1. - smoothstep(28., 33., rz));
		float entry = smoothstep(3.25, 5., p.z) * (1. - smoothstep(10., 20., p.z));
		spill = vec3(1., .93, .83) * entry * (.012 * strip + .113 * aperture) * (.85 + .15 * stain);
		base *= mix(vec3(.89, .73, .57), vec3(1., .90, .77), smoothstep(13., 24., p.z));
		ambient = .074;
		ROUGHNESS = .31;
	}
	if (kind > 1.5 && kind < 2.5 && p.y > 3.95 && p.z > 3.3)
		base *= .42;
	if (kind > 6.5 && kind < 7.5 && p.z > 3.3)
		base *= mix(vec3(.58, .55, .5), vec3(.38, .36, .34), smoothstep(7., 14., p.z));
	if (kind > 1.5 && kind < 2.5 && p.z < 3.3 && p.y < 4.6 && base.r > base.b * 1.6) {
		METALLIC = .12;
		ambient = .16;
		base *= vec3(1.08, 1.15, .36) * (.68 + .32 * smoothstep(0., .044, mod(p.y - 1.948, .097)));
	}
	if (p.z < 3.3 && kind > 1.5 && kind < 2.5 && base.b > .58 * base.r) {
		float hall_grain = grain(floor(st * vec2(14., 470.)));
		float hall_cast = .64 + .36 * smoothstep(.0, .37, abs(p.x + 12.43));
		float hall_edge = smoothstep(.0, .31, abs(p.y - 4.54));
		base *= vec3(.64, .539, .385) * (.83 + .17 * hall_grain) * hall_cast * (.53 + .47 * hall_edge);
		ambient = .125;
	}
	if (p.z < 1.81 && kind > 3.5 && kind < 4.5) {
		float rim = 1. - smoothstep(.15, 1.27, abs(p.x + 12.43));
		float pool = exp(-2. * pow(abs(p.x + 11.62), 2.) - .62 * pow(abs(p.z + 1.3), 2.));
		base *= vec3(.69, .78, .72) * (.42 + .58 * smoothstep(.0, 1.27, 1.75 - p.z)) * (.53 + .47 * rim);
		spill += vec3(.133, .171, .16) * pool;
		if (p.z < -2.6)
			base *= mix(.34, 1., smoothstep(-4.3, -2.6, p.z));
	}
	// Warm diffuse return from the stone and painted enclosure. Leave signals untouched.
	float enclosure = smoothstep(3.3, 5.6, p.z);
	if (kind < 2.5 || (kind > 4.5 && kind < 7.5)) {
		base *= mix(vec3(1.), vec3(1.17, .95, .73), enclosure);
		spill += ao * base * vec3(.067, .029, .012) * enclosure;
	}
	// Roof blocks most skylight at the west end of the platform.
	float ramp_bay = (1. - smoothstep(-1.8, 3.24, p.z)) * (1. - smoothstep(-12.95, -9.25, p.x));
	if (kind < 2.5 || (kind > 3.5 && kind < 7.5)) {
		float west = 1. - smoothstep(-14.6, -11.4, p.x);
		float open = smoothstep(-7.2, -5.28, p.z);
		float shade = ramp_bay * (.47 + .41 * west) * (.52 + .48 * open);
		base *= 1. - shade;
		spill *= 1. - shade;
		if (kind > 3.5 && kind < 4.5) {
			base *= mix(vec3(1.), vec3(.29, .40, .49), ramp_bay);
			spill += ramp_bay * vec3(.011, .014, .018) * (.2 + .8 * pow(1. - abs(eye.y), 4.));
		}
	}
	ALBEDO = base * ao * (.937 + .067 * n);
	SPECULAR = (kind > 3.5 && kind < 4.5 && p.z > 3.25) ? .074 : .28;
	EMISSION = spill + ALBEDO * (ambient + .116 * glow);
	if (kind > 2.5 && kind < 3.5)
		EMISSION = base * 3.7;
	if (kind > 7.5)
		EMISSION = base * .61;
}
