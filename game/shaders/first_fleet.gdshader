shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec4 sunward;
uniform int kind;
uniform int family = 0;
uniform float seconds;
varying vec3 wp;
varying vec3 lp;
varying vec3 wn;
varying vec4 coat;
#include "res://shaders/include/cloud_shadow.gdshaderinc"

float seed(vec2 p) {
	vec3 a = fract(vec3(p.xyx) * vec3(.0867, .143, .127));
	a += dot(a, a.yzx + 29.71);
	return fract((a.x + a.y) * a.z);
}

float grit(vec2 s) {
	vec2 k = floor(s), q = fract(s);
	q = q * q * (3. - 2. * q);
	return mix(mix(seed(k), seed(k + vec2(1., .0)), q.x), mix(seed(k + vec2(.0, 1.)), seed(k + 1.), q.x),
	           q.y);
}

vec3 vessel_ambient(vec3 r, float level) {
	vec2 st =
	    vec2(.595 + (atan(r.z, r.x) + 2.36) * .159155, .5 - asin(clamp(abs(r.y), .0001, .9999)) * .31831);
	vec3 h = min(textureLod(panorama, st, level).rgb, vec3(5.));
	return mix(vec3(.052, .161, .175) * (.47 + .53 * h), h, smoothstep(-.171, .265, r.y));
}

void vertex() {
	lp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
	coat = vec4(pow(clamp(CUSTOM0.rgb, vec3(.0), vec3(1.)), vec3(2.185)), CUSTOM0.a);
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(v, n) < .0)
		n = -n;
	vec3 lv = normalize(v * mat3(MODEL_MATRIX));
	vec3 ln = n * mat3(MODEL_MATRIX);
	vec3 r = reflect(-v, n);
	vec3 lit = vessel_ambient(r, kind == 104 ? 2.57 : 4.8);
	vec3 overcast = cloud_cover(wp);
	vec3 col = coat.rgb;
	float cosine = clamp(dot(n, v), .0, 1.);
	float rim = pow(1. - cosine, 4.);
	float sky = 1. - .59 * sunward.w;
	float ao = .361 + .639 * coat.a;
	vec3 em = vec3(.0);
	float rough = .363;
	float spec = .36;
	float steel = .12;
	float horizontal = abs(ln.x) > .68 ? lp.z : lp.x;
	vec2 chart = vec2(horizontal, lp.y);
	float detail = 1. - smoothstep(.13, .62, length(fwidth(lp)));
	if (kind == 104) {
		// Eye ray in the plane of each light. Sun visors shade the top
		// portion of the glazing. Reflections sit on a separate physical plane.
		float deck = step(4.11, lp.y) + step(7.395, lp.y);
		float top = lp.y > 7.45 ? 1. : 0.;
		float side = abs(ln.x) > .68 ? 1. : 0.;
		float k = mix(lv.x, lv.z, side);
		float id = floor((horizontal + .71 - UV.x * 1.056) * .869);
		float hash = seed(vec2(id * .86 + side, deck * 1.9));
		vec2 ray = vec2(k, lv.y) / max(.26, cosine);
		vec2 seat = vec2(horizontal, lp.y) - ray * (.683 + .32 * top);
		float row = lp.y > 7.45 ? 8.073 : (lp.y > 4.7 ? 5.272 : 2.456);
		if (family == 1)
			row = lp.y > 4.7 ? 5.528 : 2.869;
		if (family == 2)
			row = lp.y > 4.34 ? 4.977 : 3.027;
		float y = seat.y - row;
		float chair = floor(seat.x * 1.32);
		float u = fract(seat.x * 1.32) - .5;
		float fill = seed(vec2(chair, deck + 3.58 * side));
		float headY = y - (.24 + .18 * fill);
		if (family == 1) {
			headY += .128 * (seed(vec2(chair, 1.53)) - .5);
			u -= .311 * (seed(vec2(chair, .279)) - .5);
		}
		// Two rows of commuters, the far bulkhead, blind and ceiling lights.
		float seatY = 1. - smoothstep(.13, .201, abs(y + .069));
		float face = 1. - smoothstep(.098, .144, length(vec2((u + fill * .135 - .061) * .815, headY)));
		float torso = 1. - smoothstep(.161, .23, length(vec2(u * .766, y * .54 - .048)));
		float bars = 1. - smoothstep(.021, .047, abs(fract((seat.x - 1.84 * ray.x) * .862) - .5));
		float cover = 1. - smoothstep(.017, .19, abs(seat.y - row - .61 - .47 * ray.y));
		float beyond = (.163 + .811 * smoothstep(.05, .719, hash)) * (1. - .7 * bars);
		vec3 room = mix(vec3(.007, .011, .013), vec3(.056, .054, .046), beyond);
		room += vec3(.137, .093, .043) * cover * (.38 + .62 * bars);
		room = mix(room, vec3(.013, .014, .018), seatY * step(abs(u), .364) * .81);
		float occ = step(.31, fill) * smoothstep(.041, .44, cosine) * detail;
		room = mix(room, mix(vec3(.017, .014, .018), vec3(.059, .038, .028), fill), torso * occ);
		room = mix(room, mix(vec3(.017, .017, .017), vec3(.143, .079, .038), step(.56, fill)), occ * face);
		float edge = max(abs(UV.x - .5), abs(UV.y - .5));
		float shell = smoothstep(.398, .494, edge);
		float base = .034 + .033 * hash + .336 * rim;
		float shade = (.691 + .309 * smoothstep(.038, .53, UV.y)) * (1. - .41 * shell);
		float day = .6 + .41 * sky;
		vec3 tint = vec3(.83, .896, .934);
		vec3 tmp = normalize(r + vec3(.0, .034 * (hash - .5) + .007 * (UV.y - .7), .0));
		vec3 sh = vessel_ambient(tmp, 2.21);
		float stain = .78 + .22 * grit(vec2(horizontal * 1.79, lp.y * .91));
		em = (sh * tint * base * stain * shade +
		      room * vec3(.79, .888, .928) * (.822 - .523 * rim) * (.86 - .24 * shell)) *
		     day;
		em += .32 * lit * rim * vec3(.692, .802, .888);
		em += vec3(.002, .005, .007) * (.912 + .486 * hash);
		if (family == 1) {
			em *= vec3(.591, .714, .778);
			em += vec3(.002, .009, .014) * smoothstep(.3, .64, hash) * rim;
			em += sh * vec3(.022, .029, .037) * hash * shade;
		}
		if (family == 2) {
			float panel = smoothstep(1.924, 2.31, lp.y);
			float blind = 1. - smoothstep(.032, .153, abs(fract(horizontal * 3.13) - .5));
			em *= vec3(.429, .542, .641) * (.85 + .137 * hash);
			em += sh * vec3(.036, .046, .058) * (.31 + .69 * hash) * shade;
			em += vec3(.016, .013, .011) * blind * detail * (1. - smoothstep(-3.11, -.36, lp.z));
			em *= mix(.45, .876, panel);
		}
		col *= .236;
		steel = .147;
		rough = .174;
		spec = .213;
	} else {
		// Warm paint, faded timber and dark sea-green antifouling. The shadow
		// side picks up broad teal light from the sky reflected off the water.
		float green = smoothstep(.022, .066, col.g - col.r);
		if (family > 0)
			green = 0.;
		float sh = smoothstep(.039, .372, dot(n, sunward.xyz));
		float level = wp.y + .063 * cos(lp.z * 1.108 + seconds * 1.413);
		float wet = 1. - smoothstep(.023, .76, level);
		float low = 1. - smoothstep(.67, 1.57, level);
		float f = grit(chart * vec2(1.57, .86));
		float u = grit(chart * vec2(12.836, 1.947));
		float crust = grit(chart * vec2(18.79, 7.73));
		float wear = grit(chart * vec2(4.331, 3.128));
		float chalk = clamp(.635 * u + crust * .176 + .189 * wear, .0, 1.);
		float steel_plate =
		    1. - smoothstep(.0, .024 + fwidth(horizontal) * .32, abs(fract(horizontal * .476) - .5));
		float under = .183 * exp(-abs(lp.y - 3.684) * 4.56) + .229 * exp(-abs(lp.y - 6.22) * 7.53);
		float oxide = smoothstep(.624, .812, chalk) * smoothstep(.7, 1.5, lp.y) * detail;
		col = mix(col, vec3(.024, .135, .078) * (.954 + .316 * f), green);
		col *= mix(vec3(1.017, 1.021, 1.054), vec3(1.094, .89, .822), green);
		col *= .948 + .096 * f - .076 * detail * steel_plate - .126 * wet - .033 * low - .062 * chalk;
		col = mix(col, vec3(.218, .077, .037), .174 * oxide * green);
		if (family == 1) {
			float blue = smoothstep(.059, .234, col.b - col.g);
			float spray = smoothstep(.535, .88, .22 * f + .41 * crust + .37 * u);
			float salt = blue * (1. - smoothstep(.35, 1.73, level)) * (.15 + .55 * detail);
			col *= vec3(.885, .921, .948) * (.79 + .21 * ao);
			col += vec3(.051, .132, .168) * spray * salt;
			float shift = grit(vec2(lp.z * 1.342 + seconds * 1.011, lp.y * 4.215 - seconds * 1.257));
			em += vec3(.042, .083, .11) * smoothstep(.491, .926, .47 * wear + .53 * shift) * salt * sky;
			col *= 1. - salt * .094 * (1. - crust);
			under += .211 * exp(-abs(lp.y - 4.13) * 4.6);
		}
		if (family == 2) {
			float groove = .053 * exp(-abs(lp.y - 1.49) * 9.6);
			float skirt = 1. - smoothstep(.269, 1.514, lp.y);
			col *= vec3(.867, .909, .933) * (.771 + .229 * ao) * (.994 - .94 * groove);
			em += lit * vec3(.028, .036, .041) * (.21 + .79 * rim) * ao;
			em += vec3(.006, .013, .019) * skirt;
			under = .164 * exp(-abs(lp.y - 3.879) * 4.56) + .179 * exp(-abs(lp.y - 5.934) * 7.53);
		}
		vec3 sun = mix(.937, 1., sh) * overcast;
		em += lit * (.009 + .069 * rim) * ao;
		em += col * (1. - sh) * vec3(.076, .109, .156) * (.36 + .64 * ao) * sky;
		em += green * vec3(.008, .031, .019) * (.49 + .442 * ao) * (1. - wet * .63) * sky;
		float caustic = grit(vec2(lp.z * 1.752 + lp.x * .842 + seconds * .91, lp.y * 4.267 - seconds * 2.04));
		float flash = caustic * caustic * (1. - smoothstep(.64, 2.59, level));
		em += vec3(.012, .048, .049) * flash * sky * (1. - .64 * wet);
		col *= sun * (1. - under) * (.63 + .37 * smoothstep(.0, .251, level));
		vec3 side = normalize(vec3(n.z, .001, -n.x));
		n = normalize(n + detail * (.026 * side * (wear - .5) + vec3(.0, (crust - .5) * .023, .0)));
		rough = .291 + .119 * green + .038 * u - .094 * wet;
		spec = .282 + .065 * sh;
		steel = .074;
	}
	ALBEDO = col * (.55 + .45 * ao);
	AO = ao;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = steel;
	EMISSION = em;
}
