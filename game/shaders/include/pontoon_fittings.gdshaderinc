// Powder-coated aluminium, dark non-slip deck and rolled stainless sleeves.
// Project the sky into the curved wall of a sleeve. The lower half of the
// reflection is light scattered out of the water, clipped by the pontoon.
void pontoon_finish(float id, vec3 p, vec3 eye, vec3 n, vec3 delta, float open, inout vec3 a,
                    inout vec3 light, inout float metalness, inout float rough, inout float gloss) {
	vec3 v = normalize(eye - p);
	vec3 reflected = reflect(-v, n);
	vec3 pos = p - ((p.z < 866.) ? vec3(-1367.97, 0., 836.36) : vec3(-1362.02, 0., 901.3));
	mat2 rotate = mat2(vec2(.88218, -.47093), vec2(.47093, .88218));
	vec2 q = rotate * pos.xz;
	float daily = 1. - .863 * sunward.w;
	float nights = sunward.w;
	float facing = abs(dot(v, n));
	float fre = pow(1. - facing, 4.);
	vec2 pontoon_uv = vec2(.595 + (atan(reflected.z, reflected.x) + mix(2.36, .35, nights)) * .159155,
	                       .5 - asin(clamp(abs(reflected.y), .014, .999)) * .31831);
	float bounce = clamp(open, .381, 1.);
	float width = max(.001, length(delta));
	if (id < 3.5) {
		// Panel grid follows the rolled canopy, split at the long chine.
		float incline = id < 1.5 ? 1. : .82;
		float s = bar(q.x * .5885 + .5, .0041);
		float t = bar((q.y + .56) * .471 + .5, .00237);
		float joint = max(s * .921, t);
		float tone = hash(floor(q * vec2(.5885, .471)));
		float seam = 1. - .568 * joint;
		float mask = .61 + .39 * smoothstep(.8, 11., abs(q.y));
		vec3 returnLight = mix(vec3(.054, .077, .075), vec3(.146, .162, .155), mask);
		vec3 coat = vec3(.54, .61, .635) + vec3(.035) * tone;
		if (id < 1.5) {
			vec3 sky = min(vec3(3.1), textureLod(panorama, pontoon_uv, 4.33).rgb);
			a = coat * (.81 + .133 * tone) * seam;
			light =
			    (sky * vec3(.126, .157, .165) * (.42 + .58 * fre) + vec3(.045, .064, .073)) * daily * seam;
			rough = .337;
			metalness = .412;
		} else {
			float port = exp(-abs(q.y - 7.01) * .21);
			a = coat * seam * .632;
			light = (returnLight * (.43 + .37 * port) + vec3(.005, .008, .012) * tone) * daily * bounce;
			light += vec3(.132, .102, .062) * nights * (.31 + .42 * port) * (.51 + .49 * sin(q.x * 1.33));
			light *= seam;
			rough = .524;
			gloss = .237;
			metalness = .031;
		}
		if (id > 2.5) {
			light = vec3(.076, .102, .102) * daily;
			a = vec3(.369, .441, .434);
		}
	} else if (id < 4.5) {
		// Bright angular bands slide across the polished sleeve, aligned
		// to the bank and the windows across the river.
		vec2 ground = rotate * reflected.xz;
		vec2 bearing = normalize(ground + vec2(.00002, .0001));
		float fade = 1. - smoothstep(.023, .178, width);
		// Shallow cylindrical reflection. The broad patch is the open bay,
		// with a dark return towards the platform and a bright strip of sky.
		float bay = smoothstep(-.82, .57, bearing.y);
		float edgemask = .076 + .924 * smoothstep(-.653, .282, bearing.y);
		float steel = pow(max(.0, dot(bearing, vec2(.421, .907))), 5.83);
		float stripe = pow(max(.0, dot(bearing, vec2(-.783, .622))), 43.4);
		float slit = pow(max(.0, dot(bearing, vec2(-.168, -.986))), 91.);
		float thin = pow(max(.0, dot(bearing, vec2(.899, .438))), 136.);
		vec3 sky = min(vec3(1.8), textureLod(panorama, pontoon_uv, 3.84).rgb);
		float roll = mix(.033, .328, bay) + .359 * steel + .116 * stripe + .087 * slit + .22 * thin;
		float collar = smoothstep(.093, .842, p.y);
		float line = 1. - smoothstep(.0, .023 + .39 * width, abs(p.y - 1.63));
		float wet = 1. - smoothstep(.68, 1.78, p.y);
		float bead = textureLod(metal, vec2((p.x + .7 * p.z) * .61, p.y * .51), 1.733).r;
		float glint = smoothstep(.081, .283, bead);
		float streak = sin(bearing.x * 59.1 + bearing.y * 44.6) * .043 + .938;
		vec3 shade = mix(vec3(.766, .926, 1.218), vec3(1.28, 1.076, .928), steel + .29 * thin);
		vec3 pattern = shade * roll + sky * .052 * edgemask;
		pattern *= mix(1., streak, fade);
		pattern = mix(pattern, pattern * (.463 + .837 * glint) + vec3(.053, .047, .041), wet * fade);
		float polish = (.777 + .218 * collar) * (1. - .39 * line) * daily;
		light = pattern * polish;
		a = vec3(.096, .108, .122) * (.732 + .268 * collar);
		rough = .207 + .129 * (1. - collar);
		metalness = .566;
		gloss = .271;
	} else if (id < 5.5) {
		a = vec3(.846, .852, .891);
		light = vec3(.378, .461, .621) * daily;
		rough = .426;
	} else if (id < 6.5) {
		a = vec3(.003, .248, .096);
		light = vec3(.001, .239, .092) * (.76 + .24 * bounce);
		metalness = .038;
		rough = .53;
	} else {
		vec2 stripe = q * vec2(.837, .631);
		float checks = max(bar(stripe.x + .5, .0045), bar(stripe.y + .5, .0046));
		float cover = textureLod(metal, q * .315, 4.1).g;
		a *= .533 + cover * .347 - .291 * checks;
		rough = .735;
		metalness = .071;
	}
}
