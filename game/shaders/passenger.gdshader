shader_type spatial;
render_mode cull_disabled;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec4 sunward;
uniform int kind;
uniform float seconds = .0;
uniform sampler2D cabin_atlas : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 wp;
varying vec3 lp;
varying vec3 wn;
varying vec3 finish;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	lp = VERTEX;
	wn = mat3(MODEL_MATRIX) * NORMAL;
	finish = pow(CUSTOM0.rgb, vec3(2.2));
}

float fleck(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031, .103, .0973));
	a += dot(a, a.yxz + 19.19);
	return fract((a.x + a.y) * a.z);
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(n, v) < .0)
		n = -n;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	vec3 r = reflect(-v, n);
	float ear = clamp(dot(n, v), 0., 1.);
	vec3 a = finish;
	// Curved enamel is lit by thin, irregular ribbons of water reflected
	// on the lower chine. Anchored in moving local space.
	float tide = smoothstep(.092, .584, wp.y + .028 * sin(lp.z * 2.15 + .75 * lp.x));
	float ambient = .787 + .214 * smoothstep(.86, 3.32, lp.y);
	float shade = smoothstep(.26, .46, 3.72 - abs(lp.x)) * (1. - smoothstep(3.75, 4.061, lp.y));
	shade *= smoothstep(-11.67, -8.8, lp.z) * (1. - smoothstep(8.41, 9.718, lp.z));
	ambient *= 1. - .42 * shade;
	float m = .067;
	float rough = .368;
	vec3 e = vec3(0.);
	if (kind == 61) {
		float salt = fleck(floor(lp.zy * 135.74));
		float slat = fleck(floor(vec2(lp.z * 2.011, lp.y * .641)));
		a *= .985 + .02 * slat + .017 * (salt - .5);
		float s = 1. - smoothstep(.058, .39, abs(lp.y - 1.144));
		a *= 1. - .209 * s;
		float edge = 1. - smoothstep(.21, 1.38, lp.y);
		float wet = smoothstep(.036, .441, lp.y) * (1. - smoothstep(.512, 1.25, lp.y));
		float trace =
		    sin(lp.z * 1.89 + lp.y * 3.376 + seconds * 2.244 + 1.003 * sin(3.617 * lp.z - 1.295 * seconds));
		float seam = .42 + .49 * fleck(floor(lp.zy * vec2(14.27, 1.216)));
		e += vec3(.0061, .0195, .0189) * wet * max(.0, .62 + trace) * (.43 + .571 * seam);
		a *= vec3(.943, .954, .971) * (.978 + .035 * seam - .137 * edge);
		rough = .213 + .075 * slat + .095 * salt + .064 * seam;
	} else if (kind == 62) {
		m = .531;
		rough = .278;
	} else if (kind == 63) {
		m = .097;
		rough = .457;
	} else if (kind == 64) {
		float fr = pow(1. - ear, 3.04);
		r.z += .0037 * sin(UV.y * 4. + UV.x * 6.28);
		vec2 uv =
		    vec2(.595 + (atan(r.z, r.x) + 2.36) * .159155, .5 - asin(clamp(abs(r.y), .016, .999)) * .31831);
		vec3 sky = min(textureLod(panorama, uv, 2.).rgb, vec3(6.17));
		float seatZ = lp.z + 1.41 * r.z;
		float seatY = lp.y + .793 * r.y;
		float bench =
		    smoothstep(.13, .235, abs(fract(seatZ * 1.229) - .5)) * (1. - smoothstep(2.186, 2.266, seatY));
		float pane = floor((lp.z + 6.286 - (lp.y - 1.35) * .108) / 1.0304286);
		float offset = fleck(vec2(pane, 1.039));
		float lamp = 1. - smoothstep(.0, .04, abs(seatY - 3.337));
		float local_rail = 1. - smoothstep(.0, .019, abs(fract(seatZ * .591) - .31));
		float window = 1. - smoothstep(.536, 1.314, abs(lp.y - 2.71));
		float line = 1. - smoothstep(.436, .549, abs(lp.y - 3.39));
		a *= .37 + .36 * bench;
		e += vec3(.82, .678, .421) * line * .017;
		e += vec3(.103, .101, .09) * (.33 * local_rail + .074 * offset + .476 * lamp);
		e += sky * vec3(.482, .569, .703) * (.069 + .169 * fr) * (.495 + .394 * smoothstep(-.1, .31, r.y)) *
		     (.803 + .161 * offset);
		e += vec3(.011, .018, .024) * window * bench;
		e += vec3(1., .827, .611) * pow(max(0., dot(r, sunward.xyz)), 1286.) * 1.739;
		// A stitched banquette bay rolls with the cabin. A shared lookup reduces
		// bright repetitions through the floor-to-ceiling glass of the launches.
		vec3 along = normalize(vec3(n.z, .0, -n.x) + vec3(.000001));
		float small = fract((lp.z * .233 + lp.x * .173) + .37 * dot(v, along));
		float row = floor((lp.z * .233 + lp.x * .173) + .37 * dot(v, along));
		vec2 col = vec2(small, clamp(1. - UV.y - v.y * .526, .0, 1.));
		vec2 bayIndex =
		    vec2(floor(3.982 * fleck(vec2(row, 2.75))), floor(2.91 * fleck(vec2(row * .87, 3.7))));
		vec3 room = textureLod(cabin_atlas, (bayIndex + col * .94 + .03) * .25,
		                       clamp(log2(max(1., length(CAMERA_POSITION_WORLD - wp) * .025)), .0, 4.))
		                .rgb;
		float warm = smoothstep(.075, .847, fleck(vec2(row * .8, 3.82)));
		float reflectance = 1. - fr * .852;
		e += room * vec3(1., .875, .622) * (.181 + .946 * sunward.w) * (.43 + warm * .81) * reflectance;
		e += vec3(.068, .042, .016) * sunward.w * (.68 + .342 * warm) * reflectance;
		// Laminated glass, the upper reflection, dark lowered blinds, and
		// silhouettes repeated at seat pitch but not at the pitch of the windows.
		if (abs(lp.x) > 3.266 && lp.y < 3.66) {
			float high = smoothstep(2.381, 3.579, lp.y);
			float deep = fleck(vec2(floor(seatZ * 1.272), .185));
			float stepZ = fract(seatZ * 1.272 + .03);
			vec2 around = vec2((stepZ - .52) * .769, seatY - (2.502 + .22 * deep));
			float head = (1. - smoothstep(.098, .133, length(around * vec2(1., .851)))) * step(.369, deep);
			float shoulders =
			    (1. - smoothstep(.211, .303, length((around + vec2(.0, .389)) * vec2(1., .656)))) *
			    step(.369, deep);
			float seat = max(head, shoulders);
			float blind = step(.846, offset) * smoothstep(2.84, 2.921, lp.y);
			vec3 farSide = vec3(.026, .046, .056) * (1. - smoothstep(.322, .427, abs(lp.y - 2.755))) *
			               (.303 + .881 * offset);
			float farStile = 1. - smoothstep(.021, .063, abs(fract((lp.z + r.z * 3.116) * .717) - .5));
			e *= .494 + .286 * offset + .132 * high;
			e += (farSide + .019 * room) * (1. - farStile) * (.618 + .273 * offset);
			e *= 1. - .664 * seat - .216 * blind;
			e += vec3(.017, .018, .016) * blind;
			e += sky * vec3(.663, .865, .941) * (.022 + .146 * fr) * (.313 + offset * .749) *
			     (.369 + .631 * high);
			e += vec3(.0068, .0047, .0022) * head;
			a *= .686 + .673 * offset;
		}
		m = .17;
		rough = .161;
	} else if (kind == 65) {
		e = finish * 1.759;
	}
	ALBEDO = a * ambient * mix(vec3(.17, .21, .15), vec3(1.), tide);
	ROUGHNESS = rough * (.61 + .39 * tide);
	SPECULAR = .38;
	METALLIC = m;
	EMISSION = e;
}
