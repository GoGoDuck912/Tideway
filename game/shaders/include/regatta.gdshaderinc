// Per-vertex deltas from the same joint palette, helmet fit and fingers
// as the playable rig. Two active corrective targets in a single draw.
uniform sampler2D poses : filter_nearest, repeat_disable;
uniform int stride = 1;
uniform sampler2D knit : filter_linear_mipmap, repeat_enable;
uniform sampler2D raintex : filter_linear_mipmap, repeat_enable;
instance uniform vec4 effort : instance_index(0) = vec4(0.);
instance uniform vec4 team : instance_index(1) = vec4(.015, .417, .8, 1.);
varying vec3 space;
varying vec4 aid;
varying flat ivec2 kind;

void vertex() {
	int ix = VERTEX_ID;
	ivec2 at = ivec2((ix & 511) * 2, ix >> 9);
	vec4 v = vec4(VERTEX, 1.);
	vec4 n = vec4(NORMAL, 1.);
	if (abs(effort.x) > .003) {
		ivec2 bank = at + ivec2(0, effort.x < 0. ? 0 : stride);
		v.xyz += texelFetch(poses, bank, 0).xyz * abs(effort.x);
		n.xyz += texelFetch(poses, bank + ivec2(1, 0), 0).xyz * abs(effort.x);
	}
	if (effort.y > .003) {
		ivec2 second = at + ivec2(0, stride * int(effort.z + .5));
		v.xyz += texelFetch(poses, second, 0).xyz * effort.y;
		n.xyz += texelFetch(poses, second + ivec2(1, 0), 0).xyz * effort.y;
	}
	space = v.xyz;
	VERTEX = v.xyz;
	NORMAL = normalize(n.xyz);
	kind = ivec2(CUSTOM0.rg * 255. + .5);
	aid = CUSTOM1;
}

float line_team(float distance, float radius) {
	float w = max(.001, fwidth(distance) * .61);
	return 1. - smoothstep(radius - w, radius + w, abs(distance));
}

void fragment() {
#ifdef PERSONAL_BEST
	float rim = 1. - abs(dot(VIEW, NORMAL));
	float shade = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	float light = clamp(.62 + .38 * shade + .21 * rim, 0., 1.);
	vec3 cool = mix(vec3(.012, .211, .32), vec3(.133, .992, .845), light);
	ALBEDO = mix(cool, vec3(.82, 1., 1.), rim * rim);
	ALPHA = (.18 + rim * rim * .635) * team.a;
#else
	int m = kind.x;
	int group = kind.y;
	vec3 paint = pow(aid.rgb, vec3(2.2));
	float ao = mix(.123, 1., smoothstep(-.064, 1., aid.w));
	float gloss = .453;
	float metal = .021;
	float coat = .14;
	float shine = .32;
	vec3 pearl = vec3(.724, .764, .752);
	vec3 blue = vec3(.0089, .022, .043);
	vec3 ink = vec3(.0043, .009, .014);
	vec3 hue = team.rgb;
	vec3 hi = mix(hue, vec3(1.), .29);
	vec2 swatch = vec2(space.x + .63 * space.z, space.y - .311 * space.z) * 7.5;
	vec4 yarn = texture(knit, swatch);
	vec4 rain = texture(raintex, swatch * .73 + vec2(.032, .411));
	float bump = .0;
	if (group == 0 && m == 18) {
		// Separate the driver's colour from the carbon chine. Keep the rail
		// and narrow ivory divider visible when the main panel is foreshortened.
		float s = UV.x;
		float q = UV.y;
		float seam = s + .551 * (q - .41) + .119 * smoothstep(.19, .921, q);
		float heel = s - .412 * (q - .21);
		float w = max(.003, fwidth(seam) * .71);
		float base = max(1. - smoothstep(-.411 - w, -.411 + w, seam), smoothstep(.895 - w, .895 + w, heel));
		paint = mix(mix(ink, blue, q * .77), mix(hue, hi, .32 * q), base);
		paint = mix(paint, pearl, .9 * line_team(seam + .276, .041));
		paint = mix(paint, hue, line_team(seam + .183, .012));
		paint = mix(paint, hue, line_team(heel - .501, .083));
		paint = mix(paint, pearl, line_team(heel - .69, .016));
		float c = .687 + .19 * smoothstep(-.562, -.308, s) - .294 * smoothstep(.281, .927, s);
		paint = mix(paint, hue, smoothstep(c - w, c + w, q) * (1. - smoothstep(.897, 1., q)));
		paint = mix(paint, ink, .89 * (1. - smoothstep(.06, .11, q)));
		coat = .88;
		metal = .185;
		gloss = .175;
		shine = .414;
	} else if (group == 6 || group == 7) {
		float arm = float(group == 7);
		float band = arm > .5 ? space.y + .173 * space.x : space.z + .173 * space.y;
		float y = space.y;
		float sweep = abs(space.x) + .35 * space.z + .14 * space.y;
		paint = mix(ink, blue, .76 + .17 * yarn.g);
		paint = mix(paint, blue * 1.76, smoothstep(.184, .255, sweep));
		paint = mix(paint, hue, arm * smoothstep(1.088, 1.213, band) * .83);
		float edge = space.z - space.y * .207 + space.x * .079;
		paint = mix(paint, pearl, line_team(band - 1.087, .011) * arm * .74);
		paint = mix(paint, hue, line_team(sweep - .391, .008) * smoothstep(.34, .79, y) * arm);
		paint = mix(paint, hue, line_team(edge + .295, .041) * (1. - arm) * .638);
		paint = mix(paint, pearl, line_team(edge + .373, .006) * (1. - arm) * .649);
		paint *= .92 + .15 * yarn.b;
		ao = mix(.63, .98, smoothstep(.09, .39, y));
		bump = .7;
		gloss = .405;
		coat = .19;
		metal = .0;
	} else if (group == 11) {
		float side = abs(space.x) + .53 * (space.y - 1.06);
		float zip = line_team(space.x, .025);
		if (m == 6) {
			paint = mix(blue * .89, hue, smoothstep(.113, .164, side));
			paint = mix(paint, hue, .79 * line_team(space.y + .51 * abs(space.x) - 1.129, .071));
			paint = mix(paint, pearl, .86 * line_team(space.y + .51 * abs(space.x) - 1.187, .012));
			paint = mix(paint, ink, zip * .63);
		} else if (m == 4)
			paint = pearl;
		gloss = .486;
		coat = .11;
		metal = .0;
		bump = .9;
	} else if (group == 13) {
		if (m == 13) {
			float blade = space.z - .61 * space.y + .854 + space.x * .32;
			float cue = abs(space.x) - .91 * space.z - .22;
			paint = mix(hue, hi, .27 + .19 * space.x);
			paint = mix(paint, pearl, line_team(blade - .161, .032));
			paint = mix(paint, blue, line_team(blade - .049, .047));
			paint = mix(paint, pearl, line_team(blade + .058, .013));
			paint = mix(paint, blue, .7 * line_team(cue - .011, .034));
		} else if (m == 2)
			paint = hue;
		gloss = .207;
		coat = .716;
		metal = .173;
	} else if (group == 12) {
		ao = .82;
		paint = vec3(.43, .21, .109) * (.816 + .138 * step(.31, team.r));
		gloss = .421;
		metal = .0;
		coat = .03;
		shine = .22;
	} else if (m == 5 || m == 16) {
		float env = (mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL)).y;
		paint = mix(ink, mix(vec3(.036, .18, .282), hue, .34), smoothstep(-.13, .086, env));
		coat = .795;
		metal = .681;
		gloss = .091;
	} else if (m == 13 || m == 2 || m == 6) {
		if (paint.r > paint.g * 1.62 && paint.r > .205)
			paint = mix(hue, hi, .1);
		metal = .34;
		coat = .72;
		gloss = .246;
	} else if (m == 3 || m == 4 || m == 19) {
		metal = .672;
		coat = .341;
		gloss = .257;
	} else {
		gloss = .393;
		coat = .173;
		bump = .41;
	}
	paint *= .971 + .087 * yarn.a;
	vec3 g = normalize(NORMAL);
	g.xy += (rain.rg - .5) * (.056 + .154 * bump);
	NORMAL = normalize(g);
	ALBEDO = paint * (.36 + .64 * ao);
	AO = ao;
	AO_LIGHT_AFFECT = .245;
	METALLIC = metal;
	SPECULAR = shine * mix(.33, 1., ao);
	ROUGHNESS = clamp(gloss - .09 * rain.a, .061, .81);
	CLEARCOAT = coat * mix(.37, 1., ao);
	CLEARCOAT_ROUGHNESS = .243;
#endif
}
