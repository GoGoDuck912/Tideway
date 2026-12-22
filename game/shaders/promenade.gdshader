shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pose : filter_nearest, repeat_disable;
uniform sampler2D surface_map : filter_nearest, repeat_disable;
uniform float instant;
uniform float path_step;
uniform int mount;
uniform int moments;
varying flat vec3 pigment;
varying flat vec3 tone;
varying flat vec3 jersey;
varying flat vec3 bib;
varying vec4 details;
varying flat float stamp;
varying vec3 outward;
varying float ao;

vec3 fetch_pose(int i, int j, int k, float u) {
	return mix(texelFetch(pose, ivec2(i, j + k), 0).xyz,
	           texelFetch(pose, ivec2(i, (j + 1) % moments + k), 0).xyz, u);
}

vec4 trail(int i) {
	int n = textureSize(surface_map, 0).x;
	return texelFetch(surface_map, ivec2((i + n) % n, 0), 0);
}

void vertex() {
	vec4 who = INSTANCE_CUSTOM;
	float seed = who.z;
	float size = who.w;
	float sense = sign(who.y);
	float period = mount == 2 ? 5.418 : (mount == 3 ? 1.46 : 2.218);
	float frame = fract(abs(who.y) * instant / (period * size) + seed) * float(moments);
	int mark = int(floor(UV.x + .5));
	int j = int(floor(frame));
	vec3 shape = fetch_pose(mark, j, 0, fract(frame));
	vec3 normal = fetch_pose(mark, j, moments, fract(frame));
	if (dot(normal, normal) < .0001)
		normal = vec3(.0, 1., .0);
	float travel = (who.x + instant * who.y) / path_step;
	int count = textureSize(surface_map, 0).x;
	int lane = int(floor(mod(travel, float(count))));
	float u = fract(travel);
	vec4 last = trail(lane - 1);
	vec4 prev = trail(lane);
	vec4 next = trail(lane + 1);
	vec4 after = trail(lane + 2);
	vec4 road = mix(prev, next, u);
	vec3 heading = normalize(mix(next.xyz - last.xyz, after.xyz - prev.xyz, u));
	vec3 verge = normalize(vec3(heading.z, 0., -heading.x));
	vec3 normal_up = cross(heading, verge);
	float shared = 1. - smoothstep(1.19, 2.22, abs(road.w));
	float drift = .051 * sin(.87 * instant + seed * 18.) + .038 * cos(instant * 1.08);
	float side =
	    mount == 2 ? -.68 * shared + .538 * sense : road.w + (.418 * sense - (mount == 3 ? .102 : -.07));
	side += drift;
	vec3 centre = road.xyz + verge * side;
	vec3 pitch = mount == 2 ? heading : normalize(vec3(heading.x, .0, heading.z));
	vec3 up = mount == 2 ? normal_up : vec3(.0, 1., .0);
	centre.y -= mount == 2 ? .032 : .055;
	mat3 axes = mat3(pitch * sense, up, -verge * sense);
	VERTEX = centre + size * (axes * shape);
	outward = normalize(axes * normal);
	NORMAL = outward;
	float f = fract(seed * 39.58);
	vec3 skin = mix(vec3(.154, .076, .044), vec3(.786, .438, .261), f);
	vec3 top = seed < .106   ? vec3(.147, .413, .412)
	           : seed < .22  ? vec3(.84, .723, .562)
	           : seed < .322 ? vec3(.922, .261, .061)
	           : seed < .508 ? vec3(.054, .093, .123)
	           : seed < .629 ? vec3(.291, .469, .632)
	           : seed < .731 ? vec3(.649, .098, .144)
	           : seed < .826 ? vec3(.38, .714, .187)
	                         : vec3(.037, .042, .061);
	vec3 kit = seed < .633 ? vec3(.012, .023, .041) : vec3(.056, .082, .1);
	vec3 panel = mix(top, vec3(.927), .418);
	vec3 hair = f > .66 && seed < .579 ? vec3(.304, .166, .047) : vec3(.058, .031, .021);
	float p = UV.y;
	stamp = p;
	tone = skin * .86;
	jersey = top * .826;
	bib = kit * .624;
	details = COLOR;
	pigment = p < .5    ? top
	          : p < 1.5 ? panel
	          : p < 2.5 ? vec3(.021)
	          : p < 3.5 ? kit
	          : p < 4.5 ? skin
	          : p < 5.5 ? hair
	          : p < 6.5 ? vec3(.84, .83, .77)
	          : p < 7.5 ? vec3(.018, .041, .047)
	          : p < 8.5 ? vec3(.117, .136, .138)
	                    : vec3(.231, .214, .19);
	ao = .69 + .31 * smoothstep(.06, .78, shape.y);
}

void fragment() {
	vec3 s = normalize(mat3(VIEW_MATRIX) * outward);
	NORMAL = s * sign(dot(s, VIEW));
	vec3 col = pigment;
	float rough = .712;
	float spec = .203;
	float y = details.g * 2. - 1.;
	float x = (details.r - .5) / .79;
	float z = details.b - .5;
	float l = length(VERTEX);
	float atten = 1. - smoothstep(9., 43., l);
	if (stamp > 13.5) {
		// Seamless kit on the deforming mesh. Skin, collar, sock and cuff
		// boundaries interpolate in neutral-pose space, before skinning.
		float leg = mount == 1 ? -.713 : mount == 2 ? -.358 : -.227;
		float sleeves = mount == 1 ? .208 : mount == 2 ? .327 : .298;
		float shoulder = abs(x) + max(.0, .462 - y) * .135;
		float waist = mount == 1 ? .143 : .061;
		float collar = .553 + .059 * smoothstep(.047, .111, abs(x)) - .031 * step(.079, z);
		float edge = max(shoulder - sleeves, y - collar);
		float seam = y + .127 * abs(x) - .334;
		float armpit = max(.0, abs(x) - .103);
		col = tone;
		if (y < -.611 && y > -.94 && y < (mount == 2 ? -.67 : -.756))
			col = vec3(.695, .696, .627);
		if (y >= leg && y < waist && (details.w < .4 || abs(x) < .228)) {
			col = bib;
			if (y < leg + .032)
				col = mix(bib, jersey, .291);
			if (y > waist - .036)
				col *= .627;
			if (abs(abs(x) - .181) < .006 && y > .03 + leg)
				col += .109 * jersey;
		}
		if (y >= waist && edge < .0) {
			col = jersey;
			if (seam > .0 && seam < .053 && z > .037)
				col = mix(jersey, vec3(.777, .761, .725), .71);
			if (seam > .061 && seam < .071 && z > .037)
				col = mix(bib, jersey, .457);
			if (armpit > .016 && y < .43 && y > .147 && details.w < .069)
				col = mix(jersey, bib, .813);
			if (edge > -.012 || y < waist + .017)
				col *= .47;
			if (abs(x) < .0036 && mount == 2 && z > .012)
				col = bib;
			if (abs(x - .063) < .018 && abs(y - .427 - .302 * x) < .006 && z > .032)
				col = vec3(.715);
			col *= 1. + atten * (.051 * sin(108. * y + 52. * x) + .038 * cos(162. * z + 231. * y));
			rough = .627;
		} else if (mount == 2 && abs(x) > .479)
			col = bib;
		if (y > .549)
			col *= mix(.632, 1., smoothstep(.591, .719, y));
		spec = .246;
	} else if (stamp > 12.5) {
		float sole = y + (mount == 1 ? .921 : .978) - .177 * max(.0, z - .092);
		col = sole < .011   ? bib
		      : sole < .036 ? vec3(.641)
		      : z > .093    ? mix(jersey, vec3(.671), .28)
		                    : bib * 1.16;
		if (sole > .036 && sole < .093 && abs(z - .041 + .615 * sole) < .021)
			col = vec3(.696);
		if (sole > .074 && z > .041 && z < .13)
			col *= .713 + .227 * cos(279. * z);
		rough = .58;
	} else if (stamp > 11.5) {
		col = vec3(.137, .095, .064);
	} else if (stamp > 6.5 && stamp < 7.5) {
		rough = .183;
		spec = .596;
		col += vec3(.017, .074, .096) * max(.0, outward.y);
	}
	ALBEDO = col * ao;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
