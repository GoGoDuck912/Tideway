// Displaced chine water has a different launch cone from the pump.
// Source coordinates, hull velocity and turn load are frozen at emission.
if (age >= -.0001 && age < .795 && power + hit > .008) {
	float port = mod(i, 2.) < .5 ? -1. : 1.;
	float bead = floor(i * .5);
	float lane = mod(bead, 8.);
	float group = floor(bead * .125);
	vec4 wheel = spray_loads[j];
	float side = port * wheel.x;
	float edge = max(.0, side);
	float turn = smoothstep(.08, .961, edge);
	float rail = smoothstep(.25, .949, -side);
	float chop = wheel.y;
	float slam = min(1.21, hit * 1.22 + .32 * chop + .32 * wheel.z);
	float reach = smoothstep(4.94, mix(23., 13., board), helm.z);
	float kick = max(hit * 1.14, power * (.032 + reach * .027 + chop * .316 + .52 * wheel.z + .19 * wheel.w +
	                                      1.32 * turn));
	float crown = smoothstep(.088, 1.08, kick);
	float bow = step(5.9, group) * (1. - board);
	float sweep = step(group, 2.1);
	float band = mod(floor(origin.w * 80. + .51), 4093.);
	vec4 family = spray_hash(vec2(group + 4.72 * port, 1.46 * floor(band * .31)));
	vec4 jet_a = spray_hash(vec2(i + 22.1, band));
	vec4 jet_b = spray_hash(vec2(i - 4.47, band + 4.31));
	vec4 jet_c = spray_hash(vec2(i + 2.145, band - 8.94));
	vec3 fwd = vec3(helm.x, .0, helm.y);
	vec3 outboard = vec3(-helm.y, .0, helm.x) * port;
	float sec = max(.0, age + .0125 * (jet_a.y - .47));
	float delay = sec - age;
	float pulse = .5 + .5 * sin(28.23 * origin.w + 2.7 * port + 1.71 * cos(origin.w * 16. + 1.34 * port));
	float sheet = .5 + .5 * sin(11.769 * origin.w + .933 * sin(origin.w * 7.133) + port * 1.833);
	float peak = clamp(.39 * family.z + .44 * pulse + .35 * sheet, .0, 1.);
	float vapour = step(lane, 2.01);
	float haze = step(lane, .1);
	float cone = 1.345 * jet_a.w - .67;
	float chine = mix(.59, .341, board);
	float fore = mix(.34 - .785 * family.x, -.688 - .591 * family.x, sweep);
	fore = mix(fore, .752 + .436 * family.y, bow);
	fore += .18 * cone;
	float abeam = chine + (.016 + .072 * family.z) - .148 * bow;
	vec3 launch = origin.xyz + outboard * abeam + fwd * (fore - helm.z * delay);
	launch.y += .044 + .064 * jet_b.w + .053 * turn - .045 * rail;
	float line = mix(1., .67 + .093 * turn, board);
	float energy = line * sqrt(.034 + power * (.65 + .343 * reach) + .56 * hit);
	float uplift = .429 + .41 * peak + .139 * jet_b.y;
	float front = helm.z * (.323 + .368 * family.y + .111 * jet_b.w + .075 * cone - .117 * sweep);
	float outward =
	    (2.652 + 1.94 * family.x + 1.45 * jet_a.x + 1.44 * turn + slam * 2.73) * (.818 + .287 * peak);
	float up = (1.32 + 2.53 * family.z + 1.97 * jet_a.w + turn * (1.76 + 1.668 * family.y) + slam * 3.74 +
	            wheel.z * 1.22) *
	           uplift;
	// Deflected bow water reaches the periphery of a helmet only on a
	// hard entry. The dissipating plume further aft is slower and denser.
	if (bow > .5) {
		front = helm.z * (.704 + .217 * family.x + .128 * jet_a.w + .031 * cone);
		up = (3.85 + 2.59 * family.w + 2.93 * jet_a.z + 1.13 * turn + 3.376 * slam) * (.67 + .416 * peak);
		outward = (1.54 + 2.96 * family.z + 1.782 * jet_a.y + 1.36 * turn) * (.93 + .211 * peak);
	}
	// Two low shelves rip sideways from the trailing edge and outrun
	// the slower, higher rail plumes. A clump keeps its own pulse and wind.
	float low = sweep * reach;
	if (low > .03) {
		float spray_drive = .438 + .562 * mass.w;
		float spill = energy * (.744 + .151 * family.y + .229 * peak);
		float fluke = .81 + .286 * peak + .17 * turn - .28 * rail;
		float spray_a = 1.24 + family.x * .304 + .142 * cone;
		float spray_side = .359 + .182 * family.z + .053 * jet_a.z;
		vec3 spray_lip = origin.xyz + outboard * spray_side - fwd * (spray_a + helm.z * delay);
		spray_lip.y += .041 + .084 * family.y + .049 * turn + .062 * slam;
		launch = mix(launch, spray_lip, low);
		front = mix(front, helm.z * (.013 + .238 * family.w + .151 * cone), low);
		float wing = 3.731 + family.x * 2.37 + 1.88 * jet_a.y + 1.26 * turn + .917 * slam;
		float spray_rise = .862 + 1.621 * family.y + .93 * jet_a.w + .65 * turn + 1.47 * slam;
		up = mix(up, spray_rise * spill * fluke * spindrift_shape.y, low);
		outward = mix(outward, wing * fluke * spindrift_shape.z, low);
		low *= spray_drive;
	}
	float drag = (.347 + .729 * jet_a.z + .314 * family.w + .529 * vapour) * mix(1., .29, bow);
	vec3 launchv = fwd * front + outboard * (outward * energy);
	launchv.y = up * energy * (1. - .107 * haze);
	float braking = exp(-drag * sec);
	float drift = (1. - braking) / drag;
	float breeze = (.191 + .71 * vapour + .36 * family.w);
	vec3 jet_wind = vec3(spray_wind.x, .0, spray_wind.y) * (2.04 * breeze);
	vec3 jet_p = launch + launchv * drift + jet_wind * sec * sec;
	jet_p.y = launch.y + launchv.y * sec - 4.905 * sec * sec;
	vec3 jet_v = launchv * braking + jet_wind * 2. * sec;
	jet_v.y = launchv.y - 9.81 * sec;
	vec3 camera = (VIEW_MATRIX * vec4(jet_p, 1.)).xyz;
	float end = mix(.697, .229, bow);
	float saturation =
	    clamp((power + hit) * (.107 + 1.21 * crown + hit * .57) * (.423 + .706 * peak), .0, 1.);
	saturation *= 1. - .928 * rail * (1. - hit);
	saturation *= mix(1., .62 + .255 * crown, vapour);
	saturation *= mix(1., .57 + .43 * turn, haze);
	saturation *= mix(1., .625 + .26 * turn, board);
	saturation *= mix(1., smoothstep(.063, .875, slam + .61 * turn + .23 * chop), bow);
	// Bow droplets are mostly clear glass with only a little entrained air.
	// Keep their pin highlights, taking down the diffuse spray.
	saturation *= 1. - .648 * bow * vapour;
	float spray_kick = (.782 + .361 * peak) * (.67 + .513 * energy) * (.504 + .842 * family.z);
	float spray_weight = mix(.817, .987, vapour) * (.177 + .823 * smoothstep(.0, .782, peak)) * spray_kick;
	saturation = max(saturation, low * spray_weight * spindrift_shape.x * (1. - .589 * rail));
	end = mix(end, .403, low);
	float fade = (1. - smoothstep(end * .62, end, sec)) * smoothstep(.0, .0136, sec) *
	             smoothstep(-.047, .162, jet_p.y - origin.y);
	float depression = smoothstep(.263, .818, abs(VIEW_MATRIX[1].z));
	fade *= 1. - (.636 + .303 * low) * depression * vapour;
	fade *= 1. - smoothstep(.159, .493, sec) * vapour * .56;
	fade *= smoothstep(.42, 1.736, -camera.z);
	fade *= saturation;
	if (vapour > .5)
		fade *= lens_aperture(jet_p, CAMERA_POSITION_WORLD);
	if (fade > .002) {
		float jet_phase = clamp(.754 * crown + .307 * family.z + .311 * slam, .0, 1.);
		float growth = smoothstep(.0, .29, sec);
		float lightgrain = mix(.72 + .674 * family.x, 1.17, peak);
		float radius = mix(.00194 + .00687 * jet_b.x * jet_b.x, .031 + .036 * jet_c.y, vapour);
		radius = mix(radius, .052 + .051 * jet_a.z, haze);
		radius *= mix(.875 + jet_phase * .443, .73 + growth * 1.78, vapour) * mix(1., .68, board);
		radius *= mix(1., .573 + .113 * jet_phase, bow);
		radius *= 1. + low * mix(.072, .892, vapour) * spindrift_shape.w;
		vec2 blur = (mat3(VIEW_MATRIX) * (jet_v - fwd * (.294 * low * helm.z))).xy;
		float width = radius * (1. + .21 * vapour);
		float span = mix(radius * (1.29 + .83 * jet_b.x) + length(blur) * (blended_spray ? .00018 : .000836),
		                 radius * (1.174 + .844 * jet_b.y), vapour);
		vec2 aim = normalize(blur + vec2(.0001, .0003));
		vec2 right = vec2(-aim.y, aim.x);
		vec2 arc = UV * 2. - 1.;
		vec2 pos = right * width * arc.x + aim * span * arc.y;
		pos += aim * span * arc.y * (.412 * vapour * low);
		POSITION = PROJECTION_MATRIX * vec4(camera + vec3(pos, .0), 1.);
		tint_spray = spray_rim(jet_p, vapour, CAMERA_POSITION_WORLD);
		softness = mix(.012, radius * .355 + .062, vapour);
		float alpha = mix(.86 + .246 * jet_c.x, .096 + .061 * jet_a.z, vapour);
		alpha = mix(alpha, .094 + .067 * lightgrain, haze) * mix(1., .71, bow);
		alpha *= 1. + .427 * low * vapour;
		lightpack = vec4(min(.96, fade * alpha), vapour, haze, clamp(jet_c.x + .114 * peak, .0, 1.));
		phase = jet_c.zw;
		jet_fan = vec3(1., vapour, lightgrain);
	}
}
