shader_type spatial;
render_mode cull_disabled;
uniform int kind = 0;
uniform sampler2D grit : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 stone;
varying vec3 world;

void vertex() {
	world = VERTEX;
	stone = pow(CUSTOM0.rgb, vec3(2.185));
}

void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec2 plane = vec2(abs(n.x) > abs(n.z) ? world.z : world.x, world.y);
	if (abs(n.y) > .81)
		plane = world.xz;
	vec3 blocks = texture(grit, plane * vec2(.259, .327)).rgb;
	float fresnel = pow(clamp(1. - abs(dot(VIEW, NORMAL)), .0, 1.), 3.);
	vec3 albedo = stone;
	if (kind == 2) {
		ALBEDO = albedo * vec3(.69, .72, .78);
		EMISSION = vec3(.009, .015, .021) * (.53 + fresnel * .67);
		ROUGHNESS = .26;
		SPECULAR = .28;
		METALLIC = .17;
	} else {
		vec3 rgb = clamp(blocks, vec3(.04), vec3(.789));
		float jitter = dot(rgb, vec3(.574, .785, .299));
		ALBEDO = albedo * (.766 + min(.56, .642 * jitter));
		ROUGHNESS = .817;
		SPECULAR = .166;
	}
	if (world.x > 5611. && world.x < 5664. && world.z < -6287. && world.z > -6344. && world.y > 9.5) {
		float cove = fract((world.y - 9.545) / 2.927);
		float dusk = 1. - .48 * smoothstep(.47, .9, cove);
		vec3 side = mix(vec3(.47, .54, .68), vec3(1., .932, .861), smoothstep(-.76, .48, n.x));
		if (kind == 2) {
			ALBEDO = albedo * vec3(.544, .514, .451) * dusk;
			EMISSION = vec3(.008, .009, .011) * (.31 + fresnel * .67);
			ROUGHNESS = .337;
		} else {
			ALBEDO *= side * (.619 + .35 * dusk);
		}
	}
	if (kind >= 4) {
		// Per-pier UV coordinates are in metres. Horizontal side bays are
		// 20-foot modules. Reserve negative U for the numbered northern ends.
		float across = abs(UV.x);
		float h = UV.y;
		bool apex = abs(n.y) > .57;
		if (apex) {
			float seam = abs(fract(across * 4.926) - .5);
			float aa = smoothstep(.08, .41, fwidth(across) * 4.926);
			float ridge = smoothstep(.29, .44, seam) * (1. - aa);
			float span = smoothstep(.416, .498, abs(fract(h * .3281) - .5));
			albedo *= .854 + .219 * dot(blocks, vec3(.47, .38, .15)) + .115 * ridge - .127 * span;
			ALBEDO = albedo;
			EMISSION = albedo * .047;
			ROUGHNESS = .458;
			METALLIC = .143;
		} else {
			bool end = UV.x < 0.;
			bool balcony = (kind == 4 || kind == 9);
			float a = across / (end ? 3.47 : 6.096);
			float b = h / (balcony ? 3.36 : 5.27);
			float row = fract(b);
			vec2 aa = clamp(fwidth(vec2(a, b)) * .63, .01, .38);
			float pane = 1. - smoothstep((balcony ? .35 : .189) - aa.y, (balcony ? .35 : .189) + aa.y,
			                             abs(row - .642));
			if (end && !balcony) {
				pane *= 1. - smoothstep(7.69, 8.1, h);
				pane = max(pane, smoothstep(9.687, 9.84, h));
			}
			float frame = 1. - smoothstep(.413 - aa.x, .413 + aa.x, abs(fract(a) - .5));
			if (!end && balcony)
				frame = 1. - smoothstep(.419 - aa.x, .419 + aa.x, abs(fract(a) - .5));
			if (!balcony && !end) {
				float stone_step = mod(floor(a), 4.);
				pane = max(pane, (1. - smoothstep(1., 1.01, stone_step)) * smoothstep(.19, 1., h) *
				                     (1. - smoothstep(4., 4.27, h)) * .84);
			}
			float grain = abs(fract(h * 6.28) - .5);
			float rough = (1. - smoothstep(.158, .471, fwidth(h) * 6.28)) * smoothstep(.346, .481, grain);
			float sun = .584 + .246 * abs(n.x) + .16 * dot(blocks, vec3(.47, .38, .15));
			float section = fract(sin(dot(floor(vec2(a, b)), vec2(87.371, -72.691))) * 1268.99);
			vec3 stain = albedo * sun * (1. - .221 * rough) * (.894 + .106 * section);
			float col = smoothstep(.415 - aa.x, .473 + aa.x, abs(fract(a) - .5));
			float rail = smoothstep(.438 - aa.y, .498 + aa.y, abs(row - .5));
			vec3 beam = kind == 7 ? vec3(.066, .039, .024) : vec3(.054, .05, .045);
			float posts = max(.943 * col, .736 * rail);
			float light = (.596 + .362 * section) * (.763 + .53 * fresnel);
			vec3 glass = mix(vec3(.039, .057, .066), vec3(.092, .145, .196), light);
			vec2 fine = vec2(a * 5., b * 6.);
			vec2 line = smoothstep(vec2(.385), vec2(.492), abs(fract(fine) - .5)) *
			            (1. - smoothstep(vec2(.20), vec2(.61), fwidth(fine)));
			glass *= 1. - .413 * max(line.x, line.y);
			if (!balcony && !end && section < .229 && h < 6.)
				glass *= .433;
			if (!balcony && end && h > 8.)
				glass = mix(glass, vec3(.423, .334, .202), step(section, .55));
			vec3 timber = mix(stain, beam, posts);
			ALBEDO = mix(timber, glass, pane * frame);
			ALBEDO *= .717 + .28 * smoothstep(1., 4.57, h);
			EMISSION = vec3(.031, .049, .059) * (.49 + .48 * section + .61 * fresnel) * pane * frame;
			ROUGHNESS = mix(.736, .212, pane * frame);
			METALLIC = pane * frame * .192;
		}
	}
}
