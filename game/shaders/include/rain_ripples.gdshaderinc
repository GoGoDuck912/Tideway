// An expanding trough, return and two short radial waves per impact,
// generated on world cells. Keep the last crest strictly inside its cell.
// The smaller of two independent fields disappears below pixel resolution.
global uniform vec4 reflected_weather;
uniform vec4 rain_intensity = vec4(.813, .673, .858, 1.);

vec3 drop_seed(vec3 p) {
	vec3 h = fract(p * vec3(.1651, .1737, .1819));
	h += dot(h, h.yxz + 33.33);
	return fract((h.xxy + h.yzz) * h.zyx);
}

vec4 ripple_pits(vec2 uv, float seconds, float px, vec2 eye) {
	vec2 cell = floor(uv);
	// Keep large harbour metre coordinates out of the small phase hash.
	vec3 rain_static = drop_seed(vec3(mod(cell, 1009.), .678));
	float periodic = seconds * (1.129 + .926 * rain_static.x) + rain_static.z;
	float age = fract(periodic);
	vec3 dice = drop_seed(vec3(mod(cell, 2357.), mod(floor(periodic), 8389.)));
	float hard = .339 + .641 * dice.y;
	vec2 sep = fract(uv) - vec2(.5) - (dice.xz - .5) * .319;
	float rr = length(sep);
	float arc = rr - (.157 + .107 * dice.y) * sqrt(age);
	float x = arc * (1.1 - .308 * dice.y);
	float f = 97.74 * x;
	float tail = exp(-abs(x) * 28.6);
	float valid = smoothstep(.0, .071, age) * (1. - smoothstep(.151, .953, age));
	valid *= (1. - smoothstep(.267, .336, rr)) * (1. - smoothstep(.007, .131, px));
	float rise = valid * hard;
	float crest = sin(f) * tail * rise * (1. - smoothstep(.012, .068, arc));
	float align = dot(eye, sep) / max(.001, rr);
	float sector = .076 + .932 * smoothstep(-.041, .964, align) + .265 * smoothstep(.438, .981, -align);
	float ridge = exp(-107. * abs(x - .009)) * rise * sector;
	float impact = (1. - smoothstep(.031, .109, age)) * (1. - smoothstep(.011, .048 + px * .276, rr)) * hard;
	return vec4(sep * (crest / max(.001, rr)), ridge, impact);
}

vec4 rain_ripples(vec2 q, float seconds, float pixel, vec2 eye) {
	mat2 wind = mat2(vec2(.88139, -.47239), vec2(.47239, .88139));
	vec4 middle = ripple_pits(wind * q * 2.265 + .822, seconds, pixel * 2.265, wind * eye);
	middle.xy = middle.xy * wind;
	mat2 weather = mat2(vec2(.539196, .84218), vec2(-.84218, .539196));
	vec4 low = ripple_pits(weather * q * 4.136 + 4.183, seconds * 1.398 + .528, pixel * 4.136, weather * eye);
	low.xy = low.xy * weather;
	return middle + .883 * low;
}
