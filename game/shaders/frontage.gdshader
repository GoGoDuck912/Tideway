shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/ground_bounce.gdshaderinc"
uniform int kind;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform sampler2D red : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D boards : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D age : filter_linear_mipmap, repeat_enable;
uniform sampler2D granite : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 sunward;
varying vec3 wp;
varying vec4 finish;
varying vec3 norm;
#include "res://shaders/include/sun_screens.gdshaderinc"

void vertex() {
	support = UV;
	wp = VERTEX;
	finish = vec4(pow(CUSTOM0.rgb, vec3(2.18)), CUSTOM0.a);
	norm = NORMAL;
}

float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031, .103, .0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float bar(float u, float width) {
	float d = fwidth(u);
	float w = clamp(.55 * d, .001, .475);
	return mix(1. - smoothstep(width - w, width + w, abs(fract(u) - .5)), 2. * width,
	           smoothstep(.37, 1.23, d));
}

#include "res://shaders/include/pontoon_fittings.gdshaderinc"

vec4 shed_panel(vec2 x) {
	vec2 d = x + vec2(817.990, 326.025);
	vec2 p = vec2(dot(d, vec2(.944953, -.327201)), dot(d, vec2(.327201, .944953)));
	if (abs(p.x) < 22.1 && p.y > -8.32 && p.y < 190.1)
		return vec4(p, 28.01, 1.);
	d = x + vec2(913.600, 276.935);
	p = vec2(dot(d, vec2(.945718, -.324990)), dot(d, vec2(.324990, .945718)));
	if (abs(p.x) < 21.2 && p.y > -12.28 && p.y < 215.5)
		return vec4(p, 29.46, 2.);
	return vec4(0.);
}

void fragment() {
	vec3 n = normalize(norm);
	if (dot(n, CAMERA_POSITION_WORLD - wp) < 0.)
		n = -n;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	vec3 weight = abs(n);
	vec2 uv = weight.y > .705 ? wp.xz : (weight.x > weight.z ? wp.zy : wp.xy);
	vec3 a = finish.rgb;
	float rough = .62;
	float m = .0;
	vec3 light = vec3(0.);
	if (kind == 40) {
		float q = texture(stone, uv * .057).g;
		a *= .893 + .36 * q;
		rough = .58;
	} else if (kind == 41) {
		vec3 oxide = texture(metal, uv * .218).rgb;
		a *= .736 + .91 * oxide.g;
		rough = .24 + .21 * oxide.b;
		m = .265;
	} else if (kind == 42 || kind == 43 || kind == 48) {
		vec3 tex;
		if (kind == 43)
			tex = texture(red, uv * vec2(.387, .686)).rgb * vec3(2.61, 4., 4.8);
		else if (kind == 48)
			tex = texture(granite, uv * vec2(.17, .195)).rgb * vec3(2.8, 2.68, 2.53);
		else
			tex = texture(stone, uv * vec2(.166, .266)).rgb * vec3(2.35, 2.45, 2.74);
		a *= clamp(mix(vec3(1.), tex, .882), vec3(.17), vec3(2.18));
		if (kind == 42) {
			float y = uv.y * .914;
			float x = uv.x * .436 + floor(y) * .66;
			float cut = max(bar(x + .5, .006), bar(y + .5, .014));
			float patina = .79 + .36 * hash(floor(vec2(x, y)));
			a *= (1. - .59 * cut) * patina;
		}
		rough = .77;
	} else if (kind == 44) {
		float line = bar(wp.y * 3.89, .152);
		float rib = bar(uv.x * .416, .019);
		a *= .444 + 1.279 * line + .43 * rib;
		m = .193;
		rough = .396;
	} else if (kind == 45) {
		vec3 u = vec3(0., 1., 0.);
		vec3 t = normalize(cross(n, u + vec3(.001, .0, .0)));
		if (weight.y > .705)
			t = vec3(1., 0., .0);
		if (wp.x > -1415. && wp.x < -1321. && wp.z > 799. && wp.z < 951. && weight.y > .705) {
			t = vec3(.88218, 0., .47089);
		}
		vec3 bitan = normalize(cross(n, t));
		vec2 trace = vec2(dot(wp, bitan) * .653, dot(wp, t) * .303);
		vec2 raw = trace + vec2(0., .597 * floor(trace.x));
		vec3 col = texture(boards, raw).rgb;
		vec3 nm = texture(relief, raw).rgb * 2. - 1.;
		float old = texture(age, raw).r;
		float seam = bar(trace.y + .5, .006);
		a *= clamp(.39 + col * vec3(9.3, 9.93, 11.2), vec3(.346), vec3(1.739));
		a *= 1. - .269 * seam;
		vec3 tilted = normalize(n + .61 * (bitan * nm.x - t * nm.y));
		NORMAL = normalize(mat3(VIEW_MATRIX) * tilted);
		rough = .31 + .505 * old;
	} else if (kind == 46) {
		a *= .75 + .81 * texture(stone, uv * .114).r;
		a *= 1. - .52 * max(bar(uv.y + .5, .018), bar(uv.x + .5, .018));
		rough = .399;
	} else if (kind == 47) {
		light = a * (.433 + sunward.w * 1.751);
	} else if (kind == 49) {
		float face = max(dot(normalize(CAMERA_POSITION_WORLD - wp), n), 0.);
		a *= .27 + .49 * pow(1. - face, 3.);
		m = .59;
		rough = .186;
		// The control room's painted timber mullions enclose real glass. A
		// secondary image of the far glazing moves with the viewing direction.
		if (wp.x > -1416. && wp.x < -1400. && wp.z > 1514. && wp.z < 1535. && wp.y > 13.84) {
			vec3 front_eye = normalize(CAMERA_POSITION_WORLD - wp);
			vec3 take = reflect(-front_eye, n);
			vec2 image = vec2(.595 + (atan(take.z, take.x) + 2.36) * .159155,
			                  .5 - asin(clamp(abs(take.y) * .711 + .077, .0, .992)) * .31831);
			vec3 panel_sky = textureLod(panorama, image, 2.7).rgb;
			vec2 front_q = vec2(dot(wp.xz - vec2(-1408.427, 1518.527), vec2(.979746, .200237)),
			                    dot(wp.xz - vec2(-1408.427, 1518.527), vec2(-.200237, .979746))) -
			               vec2(0., 6.67);
			float lane = abs(front_q.x) > 2.02 ? front_q.y : front_q.x;
			float pane = hash(vec2(floor(lane * 1.18 + .5), .175));
			float front_d = lane + dot(take.xz, vec2(.973, .2)) * 2.37;
			float panel_vertical = abs(fract(front_d * 1.18) - .48);
			float front_h = wp.y - front_eye.y * 2.37;
			float back = smoothstep(14.01, 14.28, front_h) * (1. - smoothstep(15.19, 15.36, front_h)) *
			             smoothstep(.024, .113, panel_vertical);
			float disc = exp(-.73 * pow(abs(wp.y - 14.25 - .14 * pane) * 9.86, 2.));
			float side = .77 + .48 * pane;
			light = vec3(.032, .052, .061) * (.87 + .074 * panel_sky) * (.79 + .61 * abs(take.y)) * side;
			light += vec3(.11, .124, .129) * back;
			light += vec3(.042, .026, .011) * disc * pane;
			m = .154;
			rough = .166;
		}
	}

	vec4 pier = shed_panel(wp.xz);
	if (pier.w > 0.) {
		vec2 plane = pier.xy;
		float front_cross = abs(abs(plane.x) - pier.z * .25);
		float winds = hash(vec2(floor(plane.y / 3.462), floor((plane.x + 26.) / 13.42)));
		float front_s = textureLod(metal, plane.yx * vec2(.371, .079), 4.4).b;
		float exposure = textureLod(granite, plane * vec2(.023, .0111), 4.3).r;
		float seal = exp(-abs(wp.y - 2.593) * 1.41);
		float flake = textureLod(stone, plane * .042, 4.453).r;
		if (weight.y > .753 && wp.y > 15.25 && kind == 41 && finish.g > .31) {
			// Roof runs slope from ridge to gutter. Folded zinc sheets have a
			// broad overlap at 762 mm and tight, softly filtered corrugations.
			float sheet = (plane.y + .126) / .762;
			float ripple = sheet * 10.;
			float broad = bar(sheet + .5, .025);
			float front_joint = bar(sheet + .539, .017);
			float shoulder = bar(ripple + .429, .196);
			float run = hash(vec2(floor(sheet), floor(plane.x / 7.16)));
			float tray = textureLod(metal, plane * .044, 3.2).r;
			float front_cast = smoothstep(.68, 1., front_cross * 4. / pier.z);
			float exhaust = smoothstep(.226, .457, flake + .29 * front_s);
			float frontage_edge = exp(-abs(front_cross - pier.z * .25) * 3.41);
			float grime = .22 * front_cast * (.45 + .4 * run + .761 * front_s) + .24 * frontage_edge;
			float front_streak = textureLod(stone, plane.yx * vec2(.242, .014), 3.52).r;
			float front_rib = 1. - .264 * broad + .135 * front_joint - .149 * shoulder;
			float front_col =
			    .733 + .089 * winds + .162 * run + .186 * front_streak + .094 * exhaust + .133 * tray;
			a *= clamp(front_col - grime, .45, 1.14) * front_rib;
			a *= vec3(.916, .953, 1.) * (.913 + .256 * exposure);
			vec3 crossfall = vec3(.32720, 0., .94496);
			vec3 tipped = normalize(
			    n + crossfall * (.094 * (shoulder - .414) + .1 * (front_joint - broad) + .011 * (run - .5)));
			NORMAL = normalize(mat3(VIEW_MATRIX) * tipped);
			rough = .353 + .234 * front_streak + .085 * front_cast;
			m = .208;
		} else if (kind == 40 && weight.y > .767 && wp.y > 15.41 && finish.b > finish.r) {
			// Individual dark photovoltaic modules, partitioned into cells.
			float frontage_panel = bar(plane.y * 6.08, .032);
			float wire = bar(front_cross * 7.611 + .41, .043);
			float glass = hash(floor(vec2(front_cross * .648, plane.y * 1.012)));
			a *= .578 + .219 * glass + .063 * frontage_panel + .094 * wire;
			a *= vec3(.916, 1., 1.227);
			rough = .204;
			m = .332;
			light += vec3(.013, .021, .033) * (.49 + glass);
		} else if (kind == 44) {
			float front_rib = bar(wp.y * 5.141, .148);
			float lapped = bar(wp.y * 5.141 + .157, .101);
			float fines = textureLod(metal, vec2(plane.y * .344 + plane.x * .271, wp.y * .403), 3.).b;
			a = finish.rgb * (.766 + .437 * front_rib + .133 * lapped + .14 * fines);
			a *= .865 + .146 * smoothstep(2.56, 3.32, wp.y);
			a *= .862 + .141 * winds + .122 * exposure;
			m = .073;
			rough = .494;
		} else if (kind == 40 && wp.y > 2.331 && wp.y < 2.661 && weight.y > .905) {
			// Landing, saw cuts, repairs and the dark light under the eaves.
			float front_joint = max(bar(plane.x * .646, .0076), bar(plane.y * .324, .0054));
			float grit = texture(stone, plane * .177).r;
			float front_tide = smoothstep(16.49, 20.47, abs(plane.x));
			float band = smoothstep(13.567, 15.097, abs(plane.x));
			float can = smoothstep(-2.764, -1.165, plane.y) * (1. - band);
			float front_x = hash(floor(plane * vec2(.646, .324) - .5));
			a *= clamp(.652 + .767 * grit + .27 * exposure + .164 * front_x, .54, 1.42);
			a *= 1. - .399 * front_joint - .154 * front_tide - .278 * can;
			rough = .592 + .31 * grit;
		} else if (kind == 41 || kind == 40) {
			float rain = textureLod(metal, vec2(dot(plane, vec2(.455, .634)), wp.y * .074), 4.8).r;
			a *= .921 + .114 * rain + .123 * winds - .143 * seal;
		}
		float sun = .5 + .29 * sin(.062 * wp.x + .023 * wp.z + 2.366) + .21 * cos(.083 * wp.z + .022 * wp.x);
		a *= .81 + .187 * sun + .092 * exposure;
	}
	if (wp.y < 3. && kind != 47) {
		float tide = texture(stone, wp.xz * .094).r;
		float patina = texture(stone, uv * vec2(.932, .703)).g;
		float runoff = texture(metal, uv * vec2(.616, .087)).r;
		float wet = 1. - smoothstep(.486, 1.196, wp.y + .306 * tide + .677 * patina);
		float drain = clamp(.379 + .676 * patina + 1.724 * runoff, .291, 1.119);
		a *= mix(vec3(1.), vec3(.192, .243, .169), wet);
		a *= mix(1., drain, .827 * (1. - smoothstep(1.81, 2.914, wp.y)) * (1. - weight.y * .7));
		float stain = 1. - smoothstep(.076, .246, abs(wp.y - .975 + .168 * patina));
		a += vec3(.011, .012, .008) * stain * drain;
		a += vec3(.013, .017, .011) * wet * patina;
		rough = mix(rough, .263, wet);
	}
	float ao = (.79 + .21 * smoothstep(.45, 13., wp.y)) * mix(.641, 1., smoothstep(-.9, .29, n.y));
	float sky = clamp(.282 + .907 * finish.a, .282, 1.);
	float screen_shine = .5;
	if ((kind == 41 || kind == 40) && support.y < -.5 && support.y > -7.5 && support.x == 1. && wp.z > 789. &&
	    wp.z < 944. && wp.x > -1430. && wp.x < -1300.) {
		pontoon_finish(-support.y, wp, CAMERA_POSITION_WORLD, n, fwidth(wp), sky, a, light, m, rough,
		               screen_shine);
	} else if (support.y < -16.5 && support.y > -19.5 && wp.z < -678.) {
		// Narrow residential returns sit over dark interior cavities. The bright
		// side of a band below pixel width contributes only its resolved area.
		float room_density = abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * .5 / max(.01, -VERTEX.z);
		float room_facing = abs(dot(n, normalize(CAMERA_POSITION_WORLD - wp)));
		float projected = support.x * room_density * max(.28, room_facing);
		float loss = 1. - smoothstep(.21, 1.931, projected);
		float apartment = step(-18., support.y);
		float gain = loss * mix(.571, 1., apartment);
		float room_luminance = max(.012, dot(a, vec3(.213, .715, .072)));
		float limit = clamp(.104 / room_luminance, .088, 1.);
		a *= mix(1., limit, gain * .94);
		screen_shine *= 1. - .96 * loss;
		m *= 1. - .955 * loss;
		rough = mix(rough, .733, loss);
		vec3 room_cover = vec3(.045, .052, .061);
		float room_high = smoothstep(9., 30., wp.y);
		light = mix(light, room_cover * mix(.72, 1.18, room_high) * (1. - .64 * sunward.w), gain * .596);
		a *= 1. - .31 * gain;
	} else if (kind == 41 && support.x > .0001) {
		float density = abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * .5 / max(.01, -VERTEX.z);
		brushed_metal(support, n, wp, CAMERA_POSITION_WORLD, density, sky, a, light, m, rough, screen_shine);
	}
	SPECULAR = screen_shine;
	AO = sky;
	AO_LIGHT_AFFECT = .121;
	vec3 lit = (a * ao * mix(.614, 1., sky)) * cloud_cover(wp);
	light += ground_bounce(lit, n, (1. - sunward.w) * (1. - m) * sky);
	ALBEDO = lit;
	ROUGHNESS = rough;
	METALLIC = m;
	EMISSION = light;
}
