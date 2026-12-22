// The first three rows of each section form the thin sheet separating
// from the board. Other sheds thicken into thin white braids and then
// break. Velocity and heel are immutable after launch.
if (age >= -.00001 && age < .623 && power + hit > .008) {
	float port = mod(i, 2.) < .5 ? -1. : 1.;
	float lane = floor(i * .5);
	float family = floor(lane * .166666667);
	float tip = mod(lane, 6.);
	float fin = step(91.5, lane);
	float seq = mod(floor(origin.w * 80. + .5), 4093.);
	vec4 load = spray_loads[j];
	vec4 read = rail_turn(port, helm, load, mass);
	float press = read.x;
	float carve = read.y;
	float punch = read.z;
	float plane = read.w;
	vec4 axis = spray_hash(vec2(family + port * 13.77, floor(seq * .386) * 1.168));
	vec4 b = spray_hash(vec2(i + .198, seq + 21.36));
	vec4 r = spray_hash(vec2(i + 43.82, seq + 1.457));
	vec4 v = spray_hash(vec2(i + 8.257, seq + 96.1));
	float sec = max(.0, age + .0125 * (b.z - .5));
	vec3 fwd = vec3(helm.x, .0, helm.y);
	vec3 star = vec3(-helm.y, .0, helm.x);
	float drift = sec - age;
	float curl = .51 + .238 * sin(origin.w * 38.1 + port * 2.318 + .728 * sin(origin.w * 17.81)) +
	             .237 * cos(origin.w * 19.42 + port * 2.84);
	float tuft = .35 * axis.z + .46 * curl + .19 * b.w;
	float depth = smoothstep(.15, 1.3, press);
	float burst = .13 + .28 * plane + .951 * carve + .331 * punch;
	// Fine drops and entrained air have different flight paths. Never
	// draw a regularly spaced line of large particles off the rail.
	float spark = step(.116 + .151 * spray_shell.w, r.y);
	float cloud = 1. - spark;
	float z = mix(.018 + .93 * axis.y - .132 * punch + .182 * (b.x - .51), .91 + .147 * axis.w, fin);
	float x = port * mix(board_width(z) * .972 + .019 * axis.w, .103 * axis.y, fin);
	vec3 lip = origin.xyz + star * x - fwd * (z + drift * helm.z);
	lip.y += .016 + .021 * r.z + board_spray(mass, load, x, z);
	float e = sqrt(.026 + power * (.632 + .368 * plane) + .513 * hit);
	float outward =
	    (2.34 + 1.75 * axis.x + 1.63 * b.y + 2.26 * carve + .96 * depth + .67 * punch) * (.803 + .32 * curl);
	outward = mix(outward, .38 + 1.09 * axis.x + .54 * b.w, fin);
	float leap = smoothstep(.712, .988, v.y) * smoothstep(.318, .89, tuft + .119 * carve);
	float rise = (.617 + 1.522 * tuft + 1.746 * b.y * carve + 1.44 * punch) * (.717 + .43 * tuft);
	// Occasional bright beads over the falling crest. A fin under the
	// board cannot support a pump jet. Shed a few low pearls instead.
	rise += spark * leap * (.75 + 1.93 * carve + .59 * punch);
	rise += cloud * (.033 + .24 * carve) * axis.w;
	rise *= mix(.85, 1.145, spark) * (1. - .41 * fin);
	float deliver = .122 + .427 * axis.y + .211 * b.x - .084 * fin - .147 * leap;
	vec3 start = e * (star * (port * outward) + vec3(.0, rise, .0)) + fwd * (helm.z * deliver);
	float drag = .762 + .56 * v.w + 1.261 * cloud;
	float slow = exp(-drag * sec);
	vec3 wind = vec3(spray_wind.x, .0, spray_wind.y) * (1.41 + 1.467 * cloud + .434 * v.w);
	vec3 p = lip + start * ((1. - slow) / drag) + wind * sec * sec;
	p.y = lip.y + start.y * sec - 4.905 * sec * sec;
	vec3 rail_speed = start * slow + wind * 2. * sec;
	rail_speed.y = start.y - 9.81 * sec;
	vec3 camera = (VIEW_MATRIX * vec4(p, 1.)).xyz;
	vec2 slope = (mat3(VIEW_MATRIX) * rail_speed).xy;
	float density =
	    clamp((.294 + .693 * depth) * (.368 + .73 * burst + .34 * tuft) * press + .58 * hit, .0, 1.);
	float fade = density * (1. - .73 * fin) * (1. - .518 * cloud + .063 * leap) * smoothstep(.0, .013, sec) *
	             smoothstep(-.017, .065, p.y - lip.y + .016) * (1. - smoothstep(.293, .566, sec)) *
	             smoothstep(.332, 1.427, -camera.z);
	if (fade > .001) {
		float growth = smoothstep(.0, .326, sec);
		float radius = mix((.019 + .042 * b.y) * (.723 + 1.81 * growth),
		                   (.00125 + .00662 * v.x * v.x * v.x) * spray_shell.x, spark) *
		               (.868 + .36 * tuft);
		float rail_length = mix(radius * (1.237 + 1.703 * tuft),
		                        radius * (1.26 + .762 * v.y) +
		                            length(slope) * (blended_spray ? .000219 : .000827 * spray_shell.x),
		                        spark);
		vec2 dir = normalize(slope + vec2(.0001, .00012));
		vec2 arc = UV * 2. - 1.;
		vec2 pos = dir * rail_length * arc.y + vec2(dir.y, -dir.x) * radius * arc.x;
		POSITION = PROJECTION_MATRIX * vec4(camera + vec3(pos, .0), 1.);
		tint_spray = spray_rim(p, cloud, CAMERA_POSITION_WORLD);
		softness = mix(.02, .069, cloud);
		float alpha = mix((.076 + .164 * tuft) * spray_shell.z, (.563 + .463 * r.w) * spray_shell.y, spark);
		lightpack = vec4(fade * alpha, cloud, .0, .364 + .611 * v.z);
		phase = v.zw;
		jet_fan = vec3(2., cloud, .279 + .797 * tuft);
	}
}
