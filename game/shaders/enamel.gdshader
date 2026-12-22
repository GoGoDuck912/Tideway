shader_type spatial;
render_mode cull_disabled;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec4 sunward;
uniform int kind;
uniform float seconds;
varying vec3 wp;
varying vec3 lp;
varying vec3 wn;
varying vec4 coat;

float scaleNoise(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.0987, .1473, .1235));
	a += dot(a, a.yzx + 23.017);
	return fract((a.x + a.y) * a.z);
}

void vertex() {
	lp = VERTEX;
	vec3 pivot = MODEL_MATRIX[3].xyz;
	float phase = .024 * pivot.z - .007 * pivot.x;
	if (kind == 108) {
		float s = UV.x;
		VERTEX.x += s * (.096 * sin(5.45 * seconds - 6.25 * s + phase) +
		                 .041 * sin(13.34 * seconds - 15.7 * s - 2.1 * UV.y + phase));
		VERTEX.y += s * .067 * cos(4.54 * seconds - 5.1 * s + phase);
		NORMAL = normalize(NORMAL + vec3(.0, s * .28 * sin(4.54 * seconds - 5.1 * s + phase),
		                                 s * .34 * cos(5.45 * seconds - 6.25 * s + phase)));
	}
	if (kind == 107) {
		float hem = UV.x * (1. - UV.x) * UV.y * (1. - UV.y) * 16.;
		float p = 2.363 * seconds - .731 * VERTEX.y + phase + .83 * VERTEX.z;
		VERTEX.x += hem * (.06 * sin(p) + .013 * cos(p * 2.15));
		NORMAL = normalize(NORMAL + vec3(.0, hem * .044 * cos(p), hem * .041 * sin(p * 2.06)));
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	coat = vec4(pow(clamp(CUSTOM0.rgb, vec3(.0), vec3(1.)), vec3(2.185)), CUSTOM0.a);
}

vec3 environment(vec3 dir, float rough) {
	vec2 texel = vec2(.595 + (atan(dir.z, dir.x) + 2.36) * .159155,
	                  .5 - asin(clamp(abs(dir.y), .0004, .99999)) * .31831);
	vec3 sky = min(textureLod(panorama, texel, rough).rgb, vec3(6.5));
	vec3 sea = vec3(.071, .236, .292) * (.535 + .465 * sky);
	return mix(sea, sky, smoothstep(-.082, .156, dir.y));
}

float star(vec2 at, int points, float radius) {
	float a = atan(at.y + .00001, at.x);
	float edge = .72 + .266 * cos(float(points) * (a + 1.570796));
	float blur = clamp(.21 * length(fwidth(at)), .004, .105);
	return 1. - smoothstep(radius * edge - blur, radius * edge + blur, length(at));
}

vec3 colours(vec2 uv, vec3 ground) {
	vec2 p = uv * vec2(2., 1.);
	vec3 salt = vec3(.991, .96, .88);
	vec3 blue = vec3(.006, .039, .133);
	vec3 red = vec3(.46, .019, .014);
	float blur = clamp(length(fwidth(uv)) * .151, .0021, .061);
	if (uv.x < .5 && uv.y < .5) {
		vec2 u = abs(p - .5 * vec2(1., .5));
		float v = abs(u.x * .5 - u.y);
		float c = min(u.x, u.y);
		ground = mix(blue, salt, 1. - smoothstep(.051 - blur, .051 + blur, v));
		ground = mix(ground, red, 1. - smoothstep(.021 - blur, .021 + blur, v));
		ground = mix(ground, salt, 1. - smoothstep(.081 - blur, .081 + blur, c));
		ground = mix(ground, red, 1. - smoothstep(.049 - blur, .049 + blur, c));
	} else {
		float petals = star(p - vec2(.5, .753), 7, .148);
		petals += star(p - vec2(1.5, .829), 7, .073);
		petals += star(p - vec2(1.25, .445), 7, .072);
		petals += star(p - vec2(1.5, .167), 7, .076);
		petals += star(p - vec2(1.729, .373), 7, .074);
		petals += star(p - vec2(1.591, .548), 5, .046);
		ground = mix(ground, salt, min(1., petals));
	}
	return ground;
}

// Interpolated world-scale paint weathering. Use local dimensions, so patina
// moves with each hull and never creeps over panels when the camera tracks.
float paint_film(vec2 p) {
	vec2 f = fract(p);
	f = f * f * (3. - 2. * f);
	vec2 k = floor(p);
	return mix(mix(scaleNoise(k), scaleNoise(k + vec2(1., .0)), f.x),
	           mix(scaleNoise(k + vec2(.0, 1.)), scaleNoise(k + 1.), f.x), f.y);
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(n, v) < .0)
		n = -n;
	vec3 r = reflect(-v, n);
	float eye = clamp(dot(n, v), .0, 1.);
	float rim = pow(1. - eye, 4.4);
	float sun = max(.0, dot(r, normalize(sunward.xyz)));
	float direct = pow(sun, 891.);
	float ao = .324 + .676 * coat.a;
	float water = smoothstep(-.049, .426, wp.y + .027 * sin(lp.x * 1.05 + lp.z * 1.68 + .93 * seconds));
	vec3 base = coat.rgb;
	vec3 em = vec3(.0);
	float metal = .074;
	float rough = .312;
	float spec = .418;
	if (kind == 101) {
		// Painted metal catches a compressed water reflection above the boot stripe.
		float panel = scaleNoise(floor(vec2(lp.z * .473, lp.y * 1.37)));
		float fleck = scaleNoise(floor(vec2(lp.z + lp.x * 1.54, lp.y) * 123.1));
		vec3 sky = environment(r, 4.8);
		float tide = (1. - smoothstep(.26, 2.4, lp.y)) * (1. - abs(n.y));
		float shimmer = .49 +
		                .277 * cos(lp.z * 2.012 + seconds * 2.073 + 1.708 * sin(lp.y * 4.2 - .67 * seconds)) +
		                .176 * sin(lp.z * 2.562 - lp.y * 8.1 + seconds);
		base *= .983 + .028 * panel + .012 * fleck;
		base *= 1. - .089 * tide;
		em += sky * (.014 + .091 * rim) * ao;
		em += base * vec3(.039, .159, .213) * tide * shimmer;
		rough = .296 + .058 * panel - .079 * tide;
		// Sun-faded topsides and a slightly darker belt at the waterline.
		if (abs(lp.z) > 14. || lp.y > 5.62 || (base.g > base.r * 1.682 && base.g > base.b * 1.046)) {
			float green = smoothstep(.0, .074, base.g - base.r);
			float belt = 1. - smoothstep(.0, .87, lp.y);
			float rivet = scaleNoise(floor(lp.zy * vec2(1.313, .7)));
			float salt = scaleNoise(floor(lp.zy * vec2(21., .381)));
			float flake = .18 * salt + .33 * rivet + .49 * panel;
			float dirt = green * (.031 + .083 * belt + .071 * flake);
			base *= 1. - dirt;
			base = mix(base, base * vec3(.773, .841, .893), .761 * green);
			base *= .874 + .163 * ao + .026 * flake;
			em *= 1. - .32 * green;
			rough += green * .083;
			spec *= 1. - .257 * green;
			if (abs(lp.z) > 23.) {
				float scuff = sin(9. * lp.y + 2. * sin(lp.z + lp.y * .743));
				float patch = smoothstep(.68, .987, salt * .61 + rivet * .39);
				base *= 1. - .136 * patch * (.73 + .27 * scuff) * green;
			}
		}
		if (lp.y < 8.16 && abs(lp.x) > .35 && abs(n.y) < .72) {
			float dark = smoothstep(.0, .063, coat.g - coat.r);
			float tideHeight = lp.y - .11 * sin(.835 * lp.z + seconds * .762);
			float low = 1. - smoothstep(.13, .84, tideHeight);
			float patina = paint_film(lp.zy * vec2(5.12, .323) + lp.x * .38);
			float dirt = paint_film(lp.zy * vec2(17., 1.721) + lp.x);
			float surf = paint_film(vec2(.801 * lp.z + seconds, 1.904 * lp.y - seconds * .91) +
			                        .54 * sin(lp.y + .42 * lp.z));
			float abraded = smoothstep(.568, .793, .547 * dirt + .425 * patina);
			float lines = 1. - smoothstep(.0001, .021, abs(fract((lp.z + .72) / 2.581) - .5));
			float grid = 1. - smoothstep(.0002, .036, abs(fract((lp.y + .075) / 1.553) - .5));
			float divot = lines * .046 + grid * .044;
			float drain = exp(-abs(lp.y - 2.494) * 2.84) * smoothstep(.41, .76, patina);
			float runoff = .13 * abraded + .078 * drain + .091 * patina + .058 * low;
			vec3 chip = vec3(.151, .075, .027);
			base *= mix(.971, 1.112, paint_film(.193 * lp.zy)) * (1. - runoff - divot * (.28 + dark));
			base = mix(base, chip, dark * (.033 * abraded + .024 * drain));
			// The compressed reflection belongs just above the boot stripe.
			float edge = (1. - smoothstep(.27, 1.89, tideHeight)) * (1. - low * .47) * dark;
			em += vec3(.008, .028, .03) * edge * (.2 + 1.096 * surf + .47 * patina) *
			      (.437 + smoothstep(.59, .793, surf));
			em += vec3(.064, .051, .033) * low * abraded * .34;
			rough += .06 * patina + .111 * abraded;
			// Subtle weld roll within the factory enamel.
			vec3 tangent = normalize(vec3(n.z, .000001, -n.x));
			n = normalize(n + (patina - .478) * .033 * tangent + vec3(.0, .017 * (dirt - .461), .0));
		}
	} else if (kind == 102) {
		metal = .724;
		rough = .224;
		em = base * environment(r, 3.2) * (.085 + .13 * rim) * ao + vec3(1., .91, .792) * direct * .86;
	} else if (kind == 103) {
		metal = .0;
		rough = .467 - (1. - water) * .193;
		spec = .289;
	} else if (kind == 104) {
		vec3 sky = environment(r, 2.64);
		float cabin = scaleNoise(floor(vec2(lp.z * 1.25, lp.x * .446)));
		float floorH = step(.172, n.y);
		float light = clamp(.412 * rim + .101 + .18 * floorH, 0., .52);
		float up = smoothstep(-.7, .7, sin(lp.z * .466 + lp.x * .842));
		float blind = smoothstep(.41, .84, cabin) * smoothstep(.423, .527, fract(lp.y * .793));
		vec3 interior = mix(base * .53, vec3(.043, .030, .018), blind);
		base = interior * (.429 + .48 * cabin);
		em += sky * vec3(.435, .661, .795) * light * (.671 + .287 * up) * ao;
		float suite = scaleNoise(floor(vec2((lp.z + 24.073) / 1.337, lp.x * .223)));
		float interiorBand = (1. - smoothstep(.05, .38, abs(lp.y - 6.35)));
		float stanchion = 1. - smoothstep(.0, .02, abs(fract((lp.z + 24.073) / 1.337) - .5));
		float variation = smoothstep(.0, .14, abs(fract((lp.z + 24.073) / 1.337) - .47));
		if (lp.y > 5.92) {
			em *= .591 + .379 * suite;
			base *= .589 + .496 * suite;
			em += vec3(.028, .015, .004) * interiorBand * (.1 + .73 * stanchion + .35 * variation) * suite;
		}
		if (lp.y > 5.895 && abs(lp.z) < 24.107) {
			float drop = lp.y - .186 * dot(v, vec3(.0, 1., .0));
			float j = lp.z + r.z * 1.37;
			float v0 = fract((j + 23.9) * 1.379);
			vec2 u = vec2((v0 - .469) * .724,
			              drop - 6.459 - .16 * scaleNoise(vec2(floor((j + 23.9) * 1.379), .417)));
			float shape = (1. - smoothstep(.094, .158, length(u * vec2(1., .866)))) +
			              (1. - smoothstep(.191, .249, length((u + vec2(.0, .287)) * vec2(1., .771))));
			float grille = 1. - smoothstep(.039, .087, abs(fract(j * .786) - .5));
			float warm = smoothstep(.101, .813, suite);
			vec3 alcove = mix(vec3(.019, .021, .016), vec3(.064, .049, .025), warm) * (.24 + .513 * grille);
			float vent = smoothstep(6.853, 6.932, lp.y);
			float between = 1. - smoothstep(.258, .41, abs(lp.y - 6.576));
			float beam = step(.664, suite) * (1. - smoothstep(.01, .05, abs(lp.y - 6.988)));
			em = em * (.538 + .433 * suite + .211 * vent);
			em += alcove * between;
			em += vec3(.109, .074, .047) * beam;
			em *= 1. - .514 * min(1., shape) * step(.23, suite);
			base *= .543 + .508 * suite;
		}
		// On the tall wheelhouse the sea returns in a narrow, rolling band.
		// The sunlit head and the shaded wiper tracks sit at different depths.
		if (lp.y > 8.873 && abs(lp.z) > 14.03) {
			float forward = smoothstep(25.8, 27.4, abs(lp.z));
			float zone = mix(lp.z, lp.x, forward);
			float pane = floor((zone + .541) * .813);
			float paint_v = scaleNoise(vec2(pane, 8.17));
			float cell = fract((zone + .541) * .813);
			float sd = smoothstep(.0, .063, min(cell, 1. - cell));
			float paint_y = lp.y + .116 * dot(v, vec3(1., .0, .0));
			vec3 panel_sky = environment(normalize(r + vec3(.0, .55 + .14 * paint_v, .0)), 2.301);
			vec3 swell = vec3(.058, .169, .183) * (1. + .18 * sin(1.37 * zone + seconds * 2.131));
			float over = smoothstep(9.083, 10.461, paint_y);
			float density = .083 + .329 * pow(1. - eye, 4.1);
			float cove = paint_film(vec2(42. * r.x + 9. * r.z, .097 * pane));
			float ribbon = smoothstep(.5, .768, cove) * exp(-abs(paint_y - 9.474) * 7.);
			vec3 street = mix(swell, panel_sky, .312 * over + .083) * density;
			em += street * (.831 + .276 * paint_v) * (.698 + .302 * sd);
			em += vec3(.09, .071, .043) * ribbon;
			em += vec3(.022, .027, .035) * (1. - sd);
			em *= 1. - .23 * smoothstep(10.276, 10.631, paint_y);
		}
		if (lp.y > 5.679 && lp.y < 7.011 && abs(lp.z) < 23.806) {
			float near = paint_film(vec2(r.x * 29. + .082 * lp.z + seconds * .015, lp.y * .291));
			float paint_reflect = paint_film(vec2(53. * r.x + 12. * r.z, .417));
			float frontage_panel = scaleNoise(floor(vec2((lp.z + 24.107) / 1.337, .683)));
			float paint_blind =
			    step(.737, frontage_panel) * smoothstep(5.792 + frontage_panel, 6.107 + frontage_panel, lp.y);
			float head = 1. - smoothstep(.031, .06, abs(lp.y - 6.982));
			float paint_sky = clamp(.47 * r.y + .36 * (lp.y - 5.96), 0., 1.);
			vec3 reflected = mix(vec3(.013, .031, .034), vec3(.125, .132, .125), paint_sky);
			em += reflected * (.33 + near) * (.42 + paint_reflect) * ao;
			em += vec3(.031, .025, .016) * paint_blind +
			      vec3(.146, .121, .097) * head * step(.41, frontage_panel);
		}
		em += vec3(1., .81, .596) * (1.154 * direct + .011 * blind);
		metal = .167;
		rough = .138;
		spec = .399;
	} else if (kind == 105) {
		metal = .012;
		rough = .581;
	} else if (kind == 106) {
		em += base * 2.163;
		rough = .229;
	} else if (kind == 107 || kind == 108) {
		// Backlit Dacron. Horizontal broadseams and radial take-up panels live
		// on the cambered surface. Suppress the stitch marks below one pixel.
		if (kind == 108 && abs(lp.y) > 2.65)
			base = colours(UV, base);
		float hem = abs(fract(UV.y * 12. + .49) - .5);
		float span = length(fwidth(UV)) * 12.;
		float thread = (1. - smoothstep(.009, .023 + span, hem)) * (1. - smoothstep(.13, .83, span));
		float x = min(UV.x, 1. - UV.x);
		float tape = 1. - smoothstep(.006, .024, x);
		float shadow = 1. - smoothstep(-.94, -.144, dot(n, sunward.xyz));
		float lay = scaleNoise(floor(UV * vec2(1., 12.)));
		base *= .963 - .119 * thread - .103 * tape + .041 * lay;
		em += base * (.124 + .42 * shadow) * vec3(1., .945, .827) * ao;
		metal = .0;
		rough = .751;
		spec = .199;
	} else if (kind == 109) {
		spec = .219;
		metal = .0;
		rough = .783;
		float overhead = 1. - smoothstep(4.22, 5.287, lp.y);
		float deck = exp(-abs(lp.y - 2.595) * 6.631);
		base *= vec3(.871, .896, .939) * (.76 + .38 * ao) * (1. - .32 * deck - .081 * overhead);
		em += base * vec3(.011, .039, .045) * overhead * ao;
	}
	if (kind == 101 && abs(n.y) < .47) {
		float paint_scuff = paint_film(vec2(lp.z * .82 + lp.x * .536, lp.y * .302));
		float seam = paint_film(vec2(lp.z * 7.24 + lp.x * 3.13, lp.y * .586));
		float dust = paint_film(lp.zy * vec2(19.61, 6.024) + vec2(.31, 3.17));
		float spray = pow(max(0., 1. - smoothstep(.136, 1.437, lp.y)), 1.4);
		float frontage_upper = smoothstep(5.12, 6.471, lp.y);
		float lower = (1. - smoothstep(.082, .187, abs(lp.y - 2.574))) * smoothstep(2.7, 4.19, abs(lp.x));
		float trail = smoothstep(.72, .884, seam);
		base *= .884 + .144 * paint_scuff + .076 * dust - .13 * trail - .121 * lower;
		base *= 1. - .093 * exp(-abs(lp.y - 5.113) * 5.6);
		float wave = paint_film(vec2(lp.z * 1.831 - seconds * .684, lp.y * 6.806 + seconds * .584));
		em += vec3(.019, .041, .037) * spray * wave * wave * (.512 + 1.27 * dust);
		em += vec3(.012, .008, .004) * frontage_upper * trail;
		base *= vec3(.956, .972, .988);
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = base * mix(vec3(.275, .348, .354), vec3(1.), water) * (.46 + .54 * ao);
	AO = ao;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = em;
}
