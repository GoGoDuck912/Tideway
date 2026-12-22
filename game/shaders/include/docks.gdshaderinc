render_mode cull_disabled;
#ifdef BATCHED_PAINT
varying flat vec3 paint;
#else
uniform vec3 paint : source_color;
#endif
uniform sampler2D block_base : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D block_normal : filter_linear_mipmap, repeat_enable;
uniform sampler2D block_rough : filter_linear_mipmap, repeat_enable;
uniform sampler2D harbour_lighting : filter_linear, repeat_enable;
uniform sampler2D pores : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool watsons = false;
uniform bool is_naval = false;
uniform bool is_green_ferry = false;
uniform bool is_supply_boat = false;
uniform bool is_western_pier = false;
uniform bool is_pier = false;
uniform bool is_doorway = false;
uniform bool is_rail = false;
uniform bool is_launch_deck = false;
uniform bool is_express = false;
uniform bool is_moored = false;
uniform float backlight_gain = 0.;
uniform bool is_cafe = false;
uniform bool is_fore_rail = false;
uniform bool is_park = false;
uniform bool is_beam = false;
uniform bool is_wooden = false;
uniform bool is_fairlight = false;
uniform bool is_flag = false;
uniform float flag_clock = 0.;
uniform bool liner = false;
uniform bool is_berthed = false;
uniform bool is_pontoon = false;
uniform sampler2D window_reflection : filter_linear, repeat_disable;
uniform int reflection_kind = 0;
uniform bool is_guest = false;
uniform bool is_passenger = false;
uniform vec2 walking_cycle;
uniform float head_turn = 0.;
uniform bool is_gangway = false;
uniform vec3 doorway_origin = vec3(.105, 3.85, 4.6);
uniform bool is_ferry_deck = false;
uniform bool is_ferry_neighbour = false;
uniform bool is_pile = false;
uniform int terminal_section = 0;
uniform bool is_quay_ferry = false;
uniform bool scaffold = false;
varying vec3 wp;
#include "res://shaders/include/tideline.gdshaderinc"
varying vec3 model;

float basin_noise(vec2 a) {
	vec3 p = fract(a.xyx * vec3(.1217, .109, .1231));
	p += dot(p, p.yzx + 32.31);
	return fract((p.x + p.y) * p.z);
}

float timber_grain(vec2 st) {
	vec2 p = floor(st);
	vec2 f = fract(st);
	f = f * f * (3. - 2. * f);
	return mix(mix(basin_noise(p), basin_noise(p + vec2(1, 0)), f.x),
	           mix(basin_noise(p + vec2(0, 1)), basin_noise(p + vec2(1, 1)), f.x), f.y);
}

uniform bool is_landing = false;
uniform bool is_south_gate = false;
uniform float western_light = 0.;

void vertex() {
#ifdef BATCHED_PAINT
	paint = vec3(UV, UV2.x);
#endif
	if (is_passenger) {
		float angle =
		    head_turn * (.39 * smoothstep(.94, 1.36, VERTEX.y) + .61 * smoothstep(1.4, 1.506, VERTEX.y));
		mat2 glance = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle)));
		VERTEX.xz = glance * VERTEX.xz;
		NORMAL.xz = glance * NORMAL.xz;
		float side = sign(VERTEX.x);
		float swing = side * sin(walking_cycle.x) * walking_cycle.y;
		if (VERTEX.y < .91 && !(abs(VERTEX.x) > .204 && VERTEX.y > .73)) {
			float phase = side * cos(walking_cycle.x);
			float toe = max(0., phase) * walking_cycle.y;
			float ratio = 1. - clamp(VERTEX.y / .91, 0., 1.);
			VERTEX.z += .264 * swing * ratio - .103 * toe * sin(3.14159 * ratio);
			VERTEX.y += ratio * (.078 * toe + .034 * swing * swing);
		} else if (abs(VERTEX.x) > .204) {
			VERTEX.z -= swing * .26 * max(0., 1.38 - VERTEX.y);
		}
	}

	if (is_south_gate && VERTEX.y > 10.) {
		float canopy_u = (VERTEX.x > 18. ? 20. : 17.3) - VERTEX.x;
		VERTEX.z += canopy_u * .14 * sin(canopy_u * 5. - flag_clock * 6. + VERTEX.y * .42);
		VERTEX.y += canopy_u * .072 * cos(canopy_u * 4.2 - flag_clock * 5.);
	}
	if (is_landing && VERTEX.y > 10. && VERTEX.z > 96.9 && VERTEX.z < 97.1 &&
	    (paint.b < .26 && (paint.r > .85 || paint.b > .05)) && paint.g < .85) {
		VERTEX.x = mix(VERTEX.x, VERTEX.x > 18. ? 20. : 17.3, .992);
	}
	if (is_landing && VERTEX.z > 20. && VERTEX.z <= 96.1 && VERTEX.y > 7.8) {
		VERTEX.y -= smoothstep(26., 96., VERTEX.z) * max(0., VERTEX.y - 7.8) * .58;
	}
	if (is_flag) {
		float u = clamp(VERTEX.x / 1.66, .0, 1.);
		VERTEX.z += u * (.22 * sin(9. * u - flag_clock * 6.) + .056 * sin(15. * u - flag_clock * 11.));
		VERTEX.y += u * (.086 * cos(8. * u - flag_clock * 5.2) - .19);
	}
	if (terminal_section == 9 && VERTEX.z > 9. && VERTEX.y < 1.94) {
		VERTEX.z -= .89 * smoothstep(9., 13.4, VERTEX.z) * clamp(1. - VERTEX.y / 1.94, .0, 1.);
	}
	model = VERTEX;
	// Scale the complete cross-fender about the observation point. Preserve grain coordinates.
	if (is_landing && VERTEX.z > 9.4 && VERTEX.z < 15.8 && VERTEX.y < 4.3 && (VERTEX.x < 11. || is_wooden)) {
		VERTEX = mix(vec3(1.15, 6.4, 0.), VERTEX, .58) - vec3(0., 0., 24.);
		// Put the chamfered beam and its metal eye on the rear face of the piles.
		if (is_beam) {
			VERTEX.z = -18.57 + .58 * (model.z - 11.32 - .272 * model.x);
			VERTEX.y += .035;
		}
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	if (is_south_gate || is_landing || is_cafe)
		wp = VERTEX + vec3(6190., 0., -6300.);
}

void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 d = normalize(wp - CAMERA_POSITION_WORLD);
	vec3 r = reflect(d, n);
	vec2 coords = vec2(abs(n.x) > .61 ? model.z : model.x, model.y);
	if (abs(n.y) > .65)
		coords = model.xz;
	vec3 base = paint;
	vec3 stain = texture(pores, .184 * coords).rgb;
	vec3 sky = texture(harbour_lighting, vec2(.595 + (atan(r.z, r.x) + 2.36) * .159155,
	                                          .5 - asin(clamp(abs(r.y), 0., .99)) * .31831))
	               .rgb;
	float lum = dot(base, vec3(.21, .72, .07));
	float edge = pow(1. - abs(dot(n, d)), 3.);
	float seam = texture(pores, coords * vec2(.072, .021)).g;
	float rough = .48;
	float met = .12;
	vec3 add = vec3(0.);
	if (liner && wp.y > 21.7 && wp.y < 46.0 && lum > .06 && lum < .26 && abs(n.y) < .38) {
		vec2 st = vec2((model.z + 1.46) / 2.92, (model.y - 21.82) / 3.04);
		vec2 uv = fract(st);
		float pane = basin_noise(floor(st));
		float shade = .34 + .45 * pane;
		float blind = step(.61, pane) * smoothstep(.42, .52, uv.y) * step(uv.x, .67);
		float wall = smoothstep(.024, .066, uv.x) * (1. - smoothstep(.95, .98, uv.x));
		base = mix(vec3(.18, .2, .18), vec3(.036, .065, .058) * shade + blind * .063, wall);
		base += vec3(.09, .11, .096) * (1. - smoothstep(.21, .38, uv.y));
		base *= .55 + .39 * smoothstep(.0, .24, uv.y);
		add = min(sky, vec3(1.8)) * (.04 + .064 * edge) * shade;
		rough = .29;
	} else if (scaffold && wp.y > 3. && abs(wp.x + 342.) < 30. && wp.z > 542. && wp.z < 566.) {
		vec2 uv = fract(coords * vec2(3.5, 4.4));
		vec2 aa = clamp(fwidth(coords) * vec2(3.5, 4.4), .01, 1.);
		float mesh = smoothstep(.32 - aa.x, .46 + aa.x, abs(uv.x - .5)) +
		             smoothstep(.28 - aa.y, .51 + aa.y, abs(uv.y - .5));
		base *= .38 + .38 * mesh + .58 * stain.g;
		base *= .86 + .22 * sin(coords.x * 6.28 + seam * 1.52);
		rough = .86;
	} else {
		base *= clamp(.78 + .85 * stain.g + .14 * seam, .66, 1.29);
		if (lum < .092 && wp.y > 2.2) {
			add = min(sky, vec3(2.)) * vec3(.034, .043, .055) * (.29 + edge);
			rough = .32;
		}
		if (is_green_ferry) {
			coords = vec2(model.z, model.y);
			float f = fract(coords.x * .5);
			float shade = .62 + .34 * basin_noise(floor(coords * vec2(.5, .01)));
			vec2 st = vec2(coords.x * .95, model.y);
			float k = basin_noise(vec2(floor(st.x), 1.));
			vec2 q = vec2(fract(st.x) - .5, st.y - 2.95 - .32 * k);
			float head = 1. - smoothstep(.1, .19, length(q));
			float torso = 1. - smoothstep(.19, .29, length(vec2(q.x, (q.y + .61) * .48)));
			float shadow = max(head, torso) * step(.38, k);
			base *= shade * (1. - .74 * shadow) * (.6 + .38 * smoothstep(.0, .06, min(f, 1. - f)));
			add = min(sky, vec3(1.3)) * vec3(.054, .096, .088) * (.28 + edge) * shade;
			rough = .18;
		}
		if (liner && is_naval && wp.y < 16.24 && paint.r > .56 && paint.b > .62) {
			base = vec3(.013, .021, .055) * (.87 + .36 * stain.g);
			add = vec3(.004, .007, .016);
		}
		if (liner && wp.y < 16.) {
			float plate = 1. - smoothstep(.43, .495, abs(fract(wp.y * .62) - .5));
			float hatch = smoothstep(.26, .34, length(vec2(fract(coords.x * .28) - .5, (wp.y - 7.5) * .29)));
			if (is_berthed) {
				// berth copy: deep navy enamel, welded strakes and butts, white
				// sheer line, red boot topping; no blue lift, no constant glow.
				float butt =
				    1. - smoothstep(.0, .012, abs(fract(coords.x * .083 + .5 * floor(wp.y * .62)) - .5));
				base = vec3(.017, .022, .036) * (.9 + .2 * stain.g) * (.86 + .14 * plate) * (1. - .12 * butt);
				base *= .45 + .55 * hatch;
				base = mix(base, vec3(.6, .61, .6), (1. - smoothstep(.0, .05, abs(wp.y - 14.9) - .17)));
				base = mix(vec3(.2, .022, .016) * (.8 + .3 * stain.g), base, smoothstep(2.3, 2.42, wp.y));
				base = mix(base, vec3(.55), (1. - smoothstep(.0, .04, abs(wp.y - 2.52) - .09)));
				base *= mix(vec3(.4, .5, .4), vec3(1.), smoothstep(.13, 1.31, wp.y + seam * .55));
				add = vec3(.0015, .002, .003) * stain.g;
				rough = .44 + .12 * stain.b;
				met = .08;
			} else {
				base *= vec3(1.18, 1.3, 2.2) * (.82 + .18 * plate);
				base *= .28 + .72 * hatch;
				add += vec3(.001, .006, .02) * (.54 + .46 * stain.b);
				base *= mix(vec3(.31, .52, .38), vec3(1.), smoothstep(.13, 1.31, wp.y + seam * .55));
				add += vec3(.004, .006, .01) * stain.g;
				met = .31;
			}
		}
	}
	// BERTH
	if (watsons) {
		float timber = 1. - smoothstep(1.95, 2.48, wp.y);
		float grain = texture(pores, vec2(coords.x * 1.4, model.y * .082)).r;
		float wet = 1. - smoothstep(.15, .86, wp.y + .24 * grain);
		base *= mix(1., .36 + 2.6 * grain, timber);
		if (model.y < 3.85 && abs(n.y) < .42 && model.z > 5.8) {
			base *= .38 + 1.56 * grain;
			rough = .71;
		}
		base = mix(base, base * vec3(.22, .32, .17), wet);
		rough = mix(rough, .24, wet);
		vec2 dock_d = abs(model.xz - vec2(11.7, -1.23)) - vec2(7.6, 3.54);
		float ao = 1. - smoothstep(.02, 1.86, length(max(dock_d, vec2(0.))));
		if (model.y > 2.12 && model.y < 5.43) {
			float rain = texture(pores, model.xz * .14).g;
			float floor_dock = 1. - smoothstep(2.18, 2.88, model.y);
			base *= 1. - ao * (.22 + .36 * floor_dock);
			base *= .83 + .55 * rain;
		}
		if (model.y > 5.54 && abs(n.y) > .54) {
			float seam = abs(fract(model.z * 3.03) - .5);
			base *= .92 + .12 * grain - .16 * smoothstep(.438, .5, seam);
		}
		if (model.y > 2.33 && model.y < 5.36 && model.z > 2.16 && model.z < 2.43) {
			base *= 1. - .39 * smoothstep(3.96, 5.36, model.y);
		}
	}
	if (is_supply_boat) {
		float h = model.y;
		float grains = texture(pores, model.zy * vec2(.22, .75)).r;
		float spray = 1. - smoothstep(.25, 1.75, h + .27 * grains);
		float shell = fract(model.z * .272);
		float variation = basin_noise(vec2(floor(model.z * .272), floor(h * .32)));
		if (paint.g > paint.r * 2. && h < 2.1) {
			base *= .82 + .55 * grains + .13 * variation;
			base *= 1. - .074 * smoothstep(.473, .498, abs(shell - .5));
			base = mix(base, base * vec3(.38, .46, .51), spray);
			rough = .29 + .19 * grains;
			add += vec3(.002, .019, .009) * (1. - spray);
		}
		if (lum < .042 && h > 2.65) {
			float u = abs(n.x) > .36 ? model.z : model.x;
			float k = basin_noise(vec2(floor(u * .71), floor(h * .4)));
			vec2 pane = vec2(fract(u * .71), fract((h - .28) / 2.72));
			float mask = smoothstep(.05, .17, pane.x) * (1. - smoothstep(.88, .96, pane.x));
			base *= .26 + .49 * k;
			add = min(sky, vec3(1.34)) * vec3(.032, .042, .053) * (.26 + edge) * (.34 + .8 * k) +
			      vec3(.007, .005, .001) * mask;
			rough = .175;
		}
		if (paint.r > .4) {
			base *= 1.15;
			add += base * .084;
		}
		if (h > 2.1 && h < 7.65 && paint.r > .4) {
			float spray_floor = fract((h - 2.08) / 2.72);
			base *= 1. - .46 * smoothstep(.53, .92, spray_floor);
			base *= .88 + .36 * grains;
		}
	}
	if (is_rail) {
		float canopy = 1. - smoothstep(9., 12.4, model.y);
		float pontoon_sill = smoothstep(1.2, 3.7, model.y);
		base *= mix(vec3(.78, .75, .72), vec3(.19, .19, .22), canopy * pontoon_sill);
		add *= .32;
		rough = max(.54, rough);
		float wet = 1. - smoothstep(.17, 2.63, model.y + stain.r * .79);
		float crust = texture(pores, model.zy * vec2(.37, .16)).r;
		base *= mix(1., .22 + .92 * crust, wet);
		if (model.y > 2.4 && model.y < 9.2 && lum < .08) {
			add *= .29;
			base *= .51 + .41 * basin_noise(floor(model.xy * .81));
			add += vec3(.006, .012, .013) * max(.1, edge);
		}
		if (model.y > 9.8 && lum > .28) {
			float grout = fract((model.y - .2) * 1.74);
			base *= .8 + .48 * stain.r + .11 * crust - .08 * step(.963, grout);
		}
	}
	if (is_western_pier) {
		vec2 pier_coord = abs(n.y) > .63 ? model.xz : vec2(abs(n.x) > .64 ? model.z : model.x, model.y);
		float pier_p = texture(pores, pier_coord * .29).r;
		float pier_band = texture(pores, pier_coord * vec2(.73, .077)).g;
		float stained = 1. - smoothstep(.26, 2.48, model.y + .62 * pier_band);
		float pier_shadow = 1. - smoothstep(1.85, 4.25, model.y);
		base *= .81 + .27 * pier_p + .18 * pier_band;
		if (is_pier) {
			if (model.y < 5.2) {
				base *= mix(.52, 1., smoothstep(2.76, 4.69, abs(model.z)));
				base *= 1. - stained * .69;
				base = mix(base, vec3(.085, .067, .025) * (.22 + pier_band), stained * .48);
				float corrosion = smoothstep(.49, .71, pier_band + stained * .32) * pier_shadow;
				base *= 1. - corrosion * vec3(.18, .33, .42);
			}
			if (model.y > 5.12 && abs(model.z) < 5.23) {
				base *= .82 + .16 * smoothstep(.04, .22, abs(fract(model.x * .39) - .5));
			}
			if (paint.g > paint.r * 2.4 && model.y > 5.)
				add += vec3(.0, .065, .025);
		}
		if (lum < .103 && model.y > 2.6 && !is_pier) {
			float u = fract(pier_coord.x * .682);
			float glow = basin_noise(floor(pier_coord * vec2(.38, .31)));
			rough = .21;
			base *= .48 + .76 * glow;
			add += min(vec3(1.6), sky) * vec3(.071, .088, .112) * (.22 + edge + .6 * glow);
			base += vec3(.033, .024, .014) * step(.83, glow) * smoothstep(.12, .48, u);
		}
		if (is_doorway) {
			base *= .77 + .18 * smoothstep(5., 18., model.y);
			float lamp = length(vec2(mod(pier_coord.x, .42) - .21, mod(pier_coord.y, .49) - .245));
			if (model.y > 14. && paint.g > .32 && paint.r > paint.g * 1.28)
				add += vec3(.22, .12, .03) * (1. - smoothstep(.022, .057, lamp));
		}
	}
	if (!is_moored && !is_park && wp.x > 6100. && wp.z < -6000.) {
		float weather = texture(pores, vec2(model.x * 1.3 + model.z * .93, model.y * .18)).r;
		if (wp.y < 4.3 && lum > .55) {
			float flake = texture(pores, coords * vec2(1.43, .43)).g;
			base *= .61 + .62 * flake + .34 * weather;
			base *= mix(vec3(.64, .60, .56), vec3(1.), smoothstep(.03, .32, weather + .24 * flake));
			rough = .72;
		}
		if (wp.x > 6204. && wp.y < 6.49) {
			float dock_soffit = smoothstep(5.15, 6.44, wp.y);
			base *= 1. - dock_soffit * .69;
			add *= 1. - .82 * dock_soffit;
			if (wp.y < 2.43) {
				base *= .24;
				add *= .21;
			}
		}
		if (wp.x < 6204. && wp.y > 5.03 && wp.y < 13.28) {
			if (lum < .045) {
				float dock_pane = basin_noise(floor(vec2(coords.x / 1.61, model.y / 2.78)));
				float strip = smoothstep(.66, 1., fract(model.y * .346));
				add = min(sky, vec3(1.)) * vec3(.017, .033, .053) * (.14 + .69 * dock_pane + edge) *
				      (.38 + .49 * strip);
				base *= .29 + .71 * dock_pane;
				rough = .12;
			} else if (lum > .35) {
				base *= 1.04;
				add += vec3(.016, .013, .009);
			}
		}
		if (wp.x > 6203. && wp.x < 6234. && wp.z > -6348. && wp.z < -6199.) {
			float dock_roof = smoothstep(6199., 6210., wp.x);
			float cove_shade = (1. - smoothstep(5.95, 7.82, wp.y)) * dock_roof;
			float dock_gap = .43 + .57 * smoothstep(.05, .63, abs(sin(.74 * model.z)));
			base *= mix(1., .32 * dock_gap, cove_shade);
			add *= 1. - cove_shade * .78;
			if (wp.y < 2.45)
				base *= .29;
		}
		if (wp.x < 6203. && wp.z > -6270. && wp.z < -6150.) {
			if (wp.y < 4.51) {
				base *= .32;
				add *= .07;
			}
			if (lum < .065 && wp.y > 4.51) {
				base *= .31;
				add *= .36;
			}
		}
		float wharf_wet = 1. - smoothstep(.3, 1.86, wp.y + stain.g * .31);
		base *= 1. - wharf_wet * .56;
		if (wp.y < 4.65 && lum < .16) {
			base *= vec3(.03, .087, .065);
			add *= .24;
		}
		if (wp.x > 6203. && wp.x < 6211. && wp.y < 6.32) {
			float wharf_ao = smoothstep(6204., 6209., wp.x);
			base *= 1. - .62 * wharf_ao;
			add *= 1. - .68 * wharf_ao;
		}
	}
	if (is_wooden) {
		float cx = model.x < 1.48 ? -.71 : (model.x < 5. ? 3.69 : (model.x < 8. ? 6.11 : 9.31));
		vec2 rad = model.xz - vec2(cx, 10.2);
		float dock_arc = atan(rad.y, rad.x) * .44 + cx;
		bool dock_beam = paint.r < .29;
		float dock_long = dock_beam ? model.x : model.y;
		float bend = dock_beam ? model.z : dock_arc;
		vec2 st = vec2(bend, dock_long);
		float knot = timber_grain(st * vec2(15., 3.5));
		st.x += .009 * knot + .002 * sin(16. * st.y + 23. * st.x);
		float grain = timber_grain(st * vec2(289., 6.2));
		float worm = timber_grain(st * vec2(78., 2.3));
		float chips = timber_grain(st * vec2(87., 49.));
		float streak = 1. - smoothstep(.14, .36, grain * .57 + worm * .29 + chips * .14);
		float bleach = .56 + .30 * worm + .24 * grain - .39 * streak;
		float dock_sky = smoothstep(-.43, -.018, dot(n, normalize(vec3(.93, .5, .28))));
		base = paint * bleach * mix(vec3(.31, .34, .47), vec3(1.45, 1.41, 1.42), dock_sky);
		base = mix(base, vec3(.074, .059, .052), .74 * streak);
		if (abs(n.y) > .61 && !dock_beam) {
			float radius = length(rad) + knot * .007;
			float rings = sin(radius * 327. + .45 * grain);
			base = vec3(.185, .18, .18) * (.36 + .55 * chips + .37 * knot + .14 * rings);
			base *= .64 + .36 * smoothstep(.046, .19, radius);
		}
		if (dock_beam)
			base *= .9 - .55 * (1. - smoothstep(.36, .66, length(rad)));
		vec3 dock_tangent = normalize(vec3(-n.z + .001, 0., n.x));
		NORMAL = normalize(mat3(VIEW_MATRIX) *
		                   (n + dock_tangent * (grain - .5) * .42 + vec3(0., (chips - .5) * .13, 0.)));
		rough = .86;
		met = .018;
		add = vec3(.0);
	}
	if (is_fairlight) {
		if (model.y < 4.86 && lum < .16) {
			float broad = smoothstep(.22, .76, abs(n.x));
			base = vec3(.001, .051, .038) * (.12 + .85 * broad) * (.71 + .4 * seam);
			add = vec3(.0, .023, .019) * broad * smoothstep(.1, 1.3, model.y);
			if (model.y < .51)
				base *= vec3(.34, .41, .38);
			rough = .37;
		}
		if (model.y > 5.31 && model.y < 13.3 && lum < .047) {
			float pane = fract(coords.x / 1.54);
			float blind = basin_noise(vec2(floor(coords.x / 1.54), floor(model.y / 2.8)));
			float line = step(.8, blind) * (.8 + .18 * sin(model.y * 55.));
			vec3 reflection =
			    texture(harbour_lighting, vec2(.53 + atan(r.z, r.x) * .159 + .027 * blind, .422 - r.y * .38))
			        .rgb;
			add = min(vec3(1.4), reflection) * vec3(.033, .042, .063) * (.23 + blind + edge) +
			      line * vec3(.026, .024, .023);
			base *= .56 + .9 * blind;
			rough = .16;
		}
		if (model.y > 13.17 && lum < .18)
			base *= vec3(1.1, 2.63, 1.58);
	}
	if (is_fairlight) {
		float dock_side = smoothstep(4.48, 6.53, abs(model.x));
		float deck = smoothstep(15., 23., abs(model.z));
		if (model.y < 4.8) {
			float green = dock_side * (1. - smoothstep(23., 28., abs(model.z)));
			base *= .13 + .72 * green;
			add *= .02 + .52 * green;
			rough = .58;
		} else if (model.y < 13.4) {
			float dock_under = (1. - deck) * dock_side;
			base *= 1. - .77 * dock_under;
			add *= 1. - .88 * dock_under;
			if (lum < .11) {
				float dock_glass = basin_noise(vec2(floor(model.x * .7), floor(model.z * .44)));
				add *= .25 + .46 * dock_glass;
			}
			if (abs(model.z) > 20. && lum > .58 && model.y > 7.2 && model.y < 8.42) {
				base *= vec3(1.02, .92, .74);
			}
		}
	}
	if (wp.x > 6202. && wp.x < 6231. && wp.z > -6337. && wp.z < -6199. && !is_fairlight) {
		if (model.y > 6.8 && model.y < 9.95) {
			base *= vec3(.76, .84, .93) * (.73 + .27 * stain.r);
		}
		if (model.y > 2.4 && model.y < 6.3 && model.z > 32. && model.z < 72. && model.x > 15.5) {
			base *= .28;
			add *= .25;
		}
	}
	if (is_wooden && paint.r < .29) {
		float along = model.x;
		float dock_across = model.y + (model.z - .272 * model.x - 11.32) * .66;
		vec2 uv_dock = vec2(along, dock_across);
		float moss = timber_grain(uv_dock * vec2(3., 15.));
		float dock_flake = timber_grain(uv_dock * vec2(46., 71.));
		float scratch = timber_grain(uv_dock * vec2(9., 192.) + moss * 3.);
		float dock_stain = .22 + .69 * scratch + .41 * dock_flake + .45 * moss;
		float dock_shadow =
		    1. - smoothstep(.44, .52, abs(model.x - 3.16 + .12 * (model.z - 12.1) + .45 * (model.y - 1.27)));
		dock_shadow =
		    max(dock_shadow,
		        1. - smoothstep(.58, .67,
		                        abs(model.x - 5.67 + .15 * (model.z - 12.73) + .41 * (model.y - 1.27))));
		dock_shadow = max(dock_shadow, 1. - smoothstep(.46, .54, abs(model.x + 1.23)));
		base = vec3(.295, .291, .302) * dock_stain * mix(vec3(1.), vec3(.058, .066, .10), dock_shadow);
		base *= .5 + .5 * smoothstep(.67, .74, model.y);
		add = vec3(0.);
		NORMAL = normalize(mix(NORMAL, normalize(mat3(VIEW_MATRIX) * n), .9));
	}
	if (is_fairlight && model.y < 4.78) {
		float flank = 1. - smoothstep(22., 28., abs(model.z));
		base *= .15 + .85 * flank;
		add *= .1 + .74 * flank;
		met = .04;
		rough = .76;
		if (model.y > 3.77 && model.y < 4.46)
			base += vec3(.003, .058, .026);
	}
	if (is_fairlight && abs(model.z) > 17. && model.y > 7.34 && model.y < 9.28 && lum > .33) {
		add += vec3(.098, .078, .034);
	}

	if (is_wooden && paint.r > .29 && model.x < .1) {
		float peel = timber_grain(vec2(model.y * 5., model.x * 28.)) + timber_grain(model.xy * 69.) * .22;
		base *= mix(.18, 1.52, smoothstep(.23, .39, peel));
	}
	if (wp.x > 6190.7 && wp.x < 6191.93 && wp.z > -6288.69 && wp.z < -6288.22 && wp.y > 1.04 && wp.y < 1.68 &&
	    !is_wooden) {
		float dock_rust = timber_grain(model.xy * 53.);
		base = mix(vec3(.038, .019, .011), vec3(.44, .105, .031), dock_rust);
		rough = .78;
		met = .21;
		add = vec3(0.);
	}
	if (wp.x > 6202. && wp.x < 6232. && wp.z > -6347. && wp.z < -6163. && !is_fairlight) {
		if (model.y < 3.15) {
			float dock_wet = smoothstep(1.4, 2.65, model.y);
			base *= vec3(.115, .104, .09) * (.4 + .6 * dock_wet);
			add *= .042;
			met = .026;
			rough = .82;
		} else if (model.y > 7.57 && model.y < 10.4 && model.x < 14.) {
			base = vec3(.24, .196, .17) * (.4 + .6 * smoothstep(13.21, 13.28, model.x));
			add = vec3(.037, .032, .03);
			rough = .75;
		} else if (model.y < 5.82 && model.x < 15.13 && lum > .51) {
			base *= 1.21;
			add = vec3(.013, .014, .019);
			base *= .6 + .4 * smoothstep(3.2, 3.81, model.y);
		}
	}
	if (is_fairlight && model.y < 3.5 && abs(model.z) > 24.) {
		base *= .15;
		add *= .04;
		rough = .85;
		met = .02;
	}
	if (is_fairlight && model.y < 3.57 && abs(model.z) > 24.) {
		base *= .27;
		add = vec3(0.);
		met = .78;
		rough = .96;
	}
	if (wp.x > 6203. && wp.x < 6206. && wp.z > -6281. && wp.z < -6210. && model.y < 2.6) {
		base *= .26;
		add = vec3(0.);
		rough = .93;
		met = .67;
	}
	if (is_express) {
		vec2 panel_dock = vec2(model.z, model.y);
		float paintgrain = texture(pores, panel_dock * .41).r;
		float salt = timber_grain(panel_dock * vec2(19., 1.6));
		if (paint.b > paint.r * 3. && paint.b > .3) {
			float wear = (1. - smoothstep(.13, .72, model.y)) * (.35 + .7 * salt);
			base = vec3(.001, .048, .322) * (.78 + .32 * paintgrain + .15 * salt);
			base *= 1. - .42 * wear;
			rough = .22 + .23 * wear;
			met = .17;
			add = vec3(.001, .009, .053) + vec3(.018, .03, .066) * pow(max(0., 1. - abs(r.y) * 5.), 3.);
			float seams = smoothstep(.483, .5, abs(fract(model.z * .318) - .5));
			base *= 1. - .19 * seams;
		}
		if (lum < .05 && model.y <= 2.4) {
			base = vec3(.002, .003, .005) * (.67 + .66 * salt);
			rough = .61;
			met = .22;
			add = vec3(.0015);
		}
		if (lum < .05 && model.y > 2.46) {
			// Parallax in tinted panes, seats behind the mullions and overhead lights
			vec2 par = panel_dock + d.zy * (.86 / max(.29, abs(d.x)));
			float level = model.y > 4.75 ? 5.09 : 2.45;
			vec2 dock_f = vec2(fract(par.x / 1.14), par.y - level);
			float dock_seat =
			    (1. - smoothstep(.18, .29, abs(dock_f.x - .5))) * (1. - smoothstep(.38, .53, dock_f.y));
			float dock_lit = basin_noise(vec2(floor(par.x / 1.14), floor(model.y / 2.)));
			float dock_head = 1. - smoothstep(.083, .148, length(dock_f - vec2(.51, .53)));
			float pillars = smoothstep(.462, .49, abs(fract(model.z * .683) - .5));
			float lining = 1. - smoothstep(.01, .035, abs(dock_f.y - .89));
			float inside = (.22 + .66 * dock_seat) * (.13 + .54 * dock_lit) +
			               dock_head * step(.46, dock_lit) * .69 + lining * .22;
			vec3 dock_shine = min(sky, vec3(1.4)) * vec3(.051, .058, .07);
			float dock_sheen = pow(max(0., dot(r, normalize(vec3(-.98, .14, .17)))), 29.);
			base = vec3(.014, .021, .032) * (.74 + .28 * paintgrain);
			add = dock_shine * (.52 + .74 * edge) + inside * vec3(.117, .104, .098) +
			      dock_sheen * vec3(.061, .058, .056);
			add *= 1. - .54 * pillars;
			rough = .185;
			met = .16;
		}
		if (paint.r > .81 && paint.g > .32 && paint.b < .15) {
			base = paint * vec3(.93, .74, .66);
			add = vec3(.09, .055, .007);
		}
		if (lum > .69) {
			float eave = smoothstep(3.62, 3.84, model.y) * (1. - smoothstep(4., 4.19, model.y)) *
			             smoothstep(7., 9., -model.z);
			base = paint * (.83 + .31 * paintgrain) * (1. - .45 * eave);
			add = vec3(.43, .43, .49) * (1. - .62 * eave);
			rough = .4;
			met = .032;
		}
	}
	if (is_launch_deck) {
		base = paint * (.76 + .32 * stain.r);
		rough = .66;
		met = .039;
		add = .11 * paint;
		if (model.y < 3.72 && paint.r > paint.g * 2.) {
			base = vec3(.24, .022, .025) * (.67 + .47 * stain.g);
			add = base * .08;
		}
	}
	// Materials for the eastern shore
	if (is_moored) {
		float boot = smoothstep(.08, .6, model.y);
		if (lum > .56) {
			base = paint * (.51 + .31 * boot);
			add = vec3(.16, .21, .26) * boot;
			float sail = step(3.7, model.y);
			add += vec3(.74) * sail;
			float marina_shade = step(1.6, model.y) * step(model.y, 2.49);
			base *= 1. - .34 * marina_shade;
		} else if (model.y > 1.78) {
			base = vec3(.017, .036, .059);
			add = min(sky, vec3(1.)) * vec3(.07, .11, .14);
			rough = .18;
		}
	}
	if (is_park) {
		float marina_grit = texture(pores, coords * .13).g;
		float foliage = step(paint.r * 1.09, paint.g);
		base = paint * (.66 + .72 * marina_grit) * mix(1., .64, foliage);
		if (paint.r > paint.g * 1.6) {
			base = mix(base, vec3(.063, .039, .029), .46);
		}
		add = vec3(.009, .009, .008) * foliage;
		met = 0.;
		rough = .89;
		if (lum < .075 && foliage < .5) {
			base *= .55;
			add = min(sky, vec3(.7)) * vec3(.023, .037, .052);
		}
	}
	if (is_cafe) {
		float sunny = smoothstep(13., 16., model.x) * step(-42., model.z);
		float soaked = smoothstep(.42, 2.31, wp.y + .42 * stain.r);
		float cafe_shadow = 1. - smoothstep(2.1, 3.37, wp.y);
		base = paint * (.6 + .55 * stain.g) * (.24 + .76 * soaked) * (1. - .63 * cafe_shadow);
		rough = .91;
		met = .0;
		SPECULAR = .06;
		add = paint * (.018 + .28 * sunny) * (1. - cafe_shadow);
		if (model.z < -42.2 && model.y < 5.7) {
			base *= .31;
			add *= .54;
		}
		if (lum > .65 && model.y > 5.7) {
			base *= 1.14;
			add += vec3(.19, .198, .21);
		}
		if (lum < .065 && model.y > 4.5) {
			add = min(sky, vec3(1.5)) * vec3(.012, .016, .018);
			rough = .56;
		}
	}
	if (is_fore_rail) {
		base = paint * (.81 + .5 * stain.g);
		add = paint * .13;
		met = .12;
		rough = .59;
		if (model.y < 3.98 && paint.g < .17) {
			base *= .59;
			add *= .27;
		}
		if (lum > .68) {
			add += vec3(.17, .2, .26);
			rough = .41;
		}
	}
	if (is_cafe) {
		float cafe_side = step(-41., model.z) * step(12., model.x);
		float cafe_shade = smoothstep(4., 9., model.y);
		if (!is_fore_rail && model.y < 7.7) {
			base *= 1. - .28 * cafe_side * (1. - cafe_shade);
			add *= 1. - .39 * cafe_side * (1. - cafe_shade);
		}
		if (model.y < 3.13)
			base *= .68;
		if (model.y > 3.6 && model.y < 5.87 && model.z < -42. && model.x < 13.) {
			base *= 1.65;
			add += paint * .067;
		}
	}
	if (is_fore_rail) {
		if (paint.r > .4 && paint.g < .49) {
			base *= vec3(.55, .44, .41);
			add *= .37;
		}
		if (paint.r < .49 && paint.g < .11) {
			base *= vec3(.77, .44, .44);
			add *= .37;
		}
	}
	if (is_cafe && model.z < -100. && model.y > 4. && paint.r < .12) {
		float leaf = timber_grain(model.xz * 3.9 + model.y) + .38 * timber_grain(model.xy * 12.);
#ifdef CAFE_CANOPY
		if (leaf < .46)
			discard;
#endif
		base *= .48 + .99 * leaf;
		rough = .96;
	}
	if (is_fore_rail) {
		if (paint.r > .62 && paint.g > .19 && paint.b < .14 && model.y > 4.16) {
			base *= .58 + .41 * smoothstep(.0, 3., model.x);
		}
		if (model.y < 4.14 && paint.g < .11) {
			base *= .67;
			add *= .68;
		}
	}
	if (is_cafe) {
		float cafe_underside = 1. - smoothstep(6.05, 7.35, model.y);
		float face = smoothstep(12.5, 14.4, model.x) * smoothstep(-41., -32., model.z);
		base *= 1. - backlight_gain * face * (.33 + .28 * cafe_underside);
		add *= 1. - backlight_gain * face * .84;
		if (model.y > 3.3 && model.y < 7.3 && model.x > 17. && lum > .64) {
			add += vec3(.21, .215, .217) * (1. - backlight_gain);
		}
		if (model.y < 3.2 && model.z < -41.0) {
			base += paint * .44;
			add += paint * vec3(.04, .06, .08);
		}
	}

	if ((is_landing || is_south_gate) && model.z > 12. && model.x > 12.) {
		if (model.x < 16. && model.y > 6.6) {
			base *= vec3(.37, .4, .48);
			add *= .26;
		}
		if (model.y < 6.1 && model.x > 13. && model.z < 90.) {
			base *= .21;
			add *= .12;
			rough = .94;
			met = .0;
		}
	}
	if (is_south_gate) {
		rough = .87;
		met = .0;
		if (model.z > 98.8 && model.y > 3.8 && model.y < 7.65) {
			float canopy_glass = basin_noise(floor(model.xy * vec2(1.05, .5)));
			add = paint * (.42 + .51 * canopy_glass) + vec3(.003, .008, .01);
			float canopy_slat = fract((model.x - 16.895) / .95);
			float canopy_frame = smoothstep(.03, .1, canopy_slat) * (1. - smoothstep(.9, .98, canopy_slat));
			vec3 tone = vec3(.034, .065, .045) * (.42 + .47 * canopy_glass);
			base = mix(vec3(.117, .13, .084), tone, canopy_frame);
			add = canopy_frame * min(sky, vec3(1.)) * vec3(.015, .021, .018) * (.34 + canopy_glass);
			rough = .91;
			met = .02;
		}
		if (model.x < 13.5 && model.y < 6.1) {
			base *= mix(.16, .97, smoothstep(1.28, 5.72, model.y)) * (.59 + .54 * stain.r);
			add *= .28;
		}
	}
	if (is_south_gate && model.z > 12. && model.z < 56.4 && model.x > 13.4 && model.y > 6.24 && lum > .23) {
		base = paint * vec3(.44, .49, .53);
		add = paint * .066;
		rough = .87;
	}
	if (is_south_gate && model.x < 12.86 && model.y > 1.76 && model.z < 58. && lum > .39) {
		float curvature = clamp(dot(n, normalize(vec3(-.46, .28, -.79))), 0., 1.);
		float damp_dock = smoothstep(1.77, 4.84, model.y);
		base = paint * (.11 + .38 * damp_dock) * (.37 + .62 * stain.g);
		add = paint * vec3(.14, .16, .189) * (.33 + .57 * damp_dock) * (.31 + 1.17 * curvature);
		met = .08;
		rough = .57;
	}
	if (is_south_gate && model.z < 32.5 && model.z > 12. && model.x > 13.91 && model.y > 3.14) {
		base = paint * .42 * (.73 + .49 * stain.r);
		add = paint * vec3(.036, .05, .071);
		rough = .79;
		if (lum < .1) {
			base *= .49;
			add += min(sky, vec3(.62)) * vec3(.034, .053, .063);
		}
	}
	if (is_landing && model.z > 17. && model.z < 65. && model.y > 3.25 && model.y < 6.4 && model.x > 15.) {
		add += paint * vec3(.055, .066, .069);
	}
	if (is_south_gate && model.z > 33. && model.z < 55. && model.y > 3.35 && model.y < 5.95) {
		add += paint * .17;
	}
	if (is_south_gate && model.x < 13.8 && model.y < 6.1 && model.z > 19. && model.z < 90.) {
		float lee = smoothstep(18., 35., model.z) * (1. - smoothstep(79., 93., model.z));
		if (model.x > 12.96 || lum < .22) {
			base *= 1. - lee * .78;
			add *= 1. - lee * .76;
		}
	}
	if (is_south_gate && model.x > 13.83 && model.z > 7. && model.z < 24. && model.y > 3.) {
		add += paint * vec3(.37, .37, .35);
	}
	if ((is_south_gate || is_landing) && model.x < 16. && model.z > 10. && model.z < 91. && model.y > 1.9) {
		float deep = smoothstep(14., 32., model.z) * (1. - smoothstep(5.2, 6.45, model.y));
		float glint = smoothstep(.12, .65, lum) * (1. - smoothstep(12.85, 13.05, model.x));

		float dock_light = smoothstep(.3, .95, lum) * (1. - smoothstep(20., 31., model.z));
		base *= 1. - deep * .66 * (1. - glint * .67);
		add *= 1. - deep * .68;
		if (is_south_gate && model.x < 12.52 && model.y > 8.7) {
			base *= .41;
			add *= .32;
		}
		if (model.x > 13. && model.z < 28.)
			add += dock_light * paint * vec3(.14, .13, .11);
	}
	if (is_south_gate && model.x < 12.52 && model.y > 8.8 && model.z > 32.4 && model.z < 37.55) {
		base = vec3(.001, .032, .018);
		add = vec3(.001, .032, .014);
		met = .0;
		SPECULAR = .12;
		rough = .62;
	}
	if (is_south_gate && model.x < 12.88 && model.y > 6.84 && model.z > 38.) {
		base *= .29;
		add *= .28;
	}
	if (is_landing && is_wooden && n.z > .3) {
		base *= .26;
		add *= .23;
	}
	if (is_fore_rail) {
		if (model.y < 4.12 && paint.g < .12) {
			base = paint * vec3(.58, .31, .3);
			add *= .16;
			rough = .79;
		}
		if (model.y < 4.58 && paint.r > .45 && paint.g > .15 && paint.b < .21) {
			float pen = smoothstep(.19, .26, model.x - .58 * (5.06 - model.y));
			base *= mix(vec3(.29, .27, .36), vec3(.81, .72, .59), pen);
			add *= .41;
		}
		if (model.y > 4.6 && model.z > -4.58 && paint.r < .11) {
			base *= vec3(.47, .82, .66);
			add *= .81;
		}
	}
	if (is_cafe && model.x > 11.9 && model.z > -20. && model.z < 4.9) {
		float dock_wash = smoothstep(2.03, 3.33, model.y);
		if (lum > .52) {
			base *= 1.12;
			add += paint * vec3(.27, .26, .25) * dock_wash;
		}
		if (model.x < 13.1 && model.y < 2.65) {
			base *= .71;
			add *= .27;
		}
		if (model.x > 13.8 && model.y > 4.78 && model.y < 6.8 && lum < .11) {
			float sky_dock = basin_noise(floor(model.zy * vec2(3., 1.5)));
			base = paint * .48;
			add = vec3(.018, .029, .026) * (.31 + sky_dock);
			rough = .38;
		}
	}
	if (is_cafe && model.y < 4.16 && model.x < 11. && model.z > -16.5 && model.z < -14.) {
		base *= vec3(.62, .74, .87);
		add += paint * vec3(.082, .115, .132);
	}
	if (is_fairlight) {
		SPECULAR = .125;
		if (model.y < 4.11 && paint.g > paint.r * 2. && paint.g > .06) {
			float beam_dock = smoothstep(26., 28., abs(model.z));
			base = mix(paint * .77, vec3(.002, .009, .006), beam_dock);
			add = paint * (.057 - .05 * beam_dock);
			met = .07;
			rough = .57;
			if (model.y < 3.47 && abs(model.z) < 26.) {
				float wet_dock = smoothstep(.08, .97, model.y);
				add += paint * .051 * wet_dock;
			}
			if (model.y > 3.77) {
				base = paint * .71;
				add = paint * .125;
			}
			if (model.y < 3.76 && abs(model.z) > 27.8) {
				base = vec3(.0007, .0016, .001);
				add = vec3(.00035, .0021, .0016);
				met = .0;
				rough = .97;
				SPECULAR = .002;
			}
		}
		if (abs(model.z) > 28.01 && abs(model.x) < .59 && model.y > 3.14) {
			base = vec3(.49, .46, .39);
			add = vec3(.186, .178, .136);
			rough = .53;
		}
		if (model.y < 5.8 && model.y > 3.95 && abs(model.z) > 26. && lum > .22) {
			base = paint;
			add = paint * .18;
			rough = .6;
		}
		if (abs(model.z) > 21.4 && model.y > 5.93 && model.y < 7. && lum > .44) {
			base = paint * 1.16;
			add = paint * .374;
		}
		if (model.y > 11.97 && paint.g > paint.r * 2.) {
			base = paint * .85;
			add = paint * .075;
			rough = .68;
		}
		if (lum > .51 && model.y > 6.) {
			base = paint * 1.13;
			add = paint * .32;
			met = .03;
			rough = .63;
		}
		if (lum < .06 && model.y > 6.96 && model.y < 11.99 && paint.b > paint.r) {
			float panel_glint = basin_noise(floor(coords * vec2(.68, .53)));
			add = min(sky, vec3(.89)) * (.026 + .05 * panel_glint) + vec3(.004, .005, .006);
			base = paint * .34;
			rough = .42;
			met = .18;
		}
	}
	if (is_south_gate && model.z < 8. && model.z > -16.6 && model.x > 12. && model.y > 1.64 &&
	    model.y < 4.39) {
		float dock_face = smoothstep(2.21, 2.87, model.y);
		if (lum > .16) {
			add = paint * (.27 + .54 * dock_face);
			base = paint * (.43 + .37 * stain.y);
		}
	}
	if (is_cafe && model.z > -18. && model.z < 6.5 && model.x > 12.) {
		if (lum > .4 && model.y > 2.74) {
			add += paint * vec3(.41, .46, .47);
		}
		if (model.x < 13.21 && model.y > 1.5 && lum > .43) {
			float rust_dock =
			    timber_grain(model.zx * 30.) * .68 + timber_grain(vec2(model.x * 14., model.y * 1.1)) * .45;
			float stain_dock = smoothstep(.38, .84, rust_dock) * (1. - smoothstep(1.48, 2.73, model.y));
			add *= mix(vec3(1.), vec3(.52, .13, .035), stain_dock);
			base *= mix(vec3(1.), vec3(.71, .24, .041), stain_dock);
		}
	}
	if (is_cafe && model.z < -100. && model.y > 4. && lum > .14) {
		float dock_level = smoothstep(.01, .17, fract((model.y - .12) / 3.01));
		base *= .58 + .19 * dock_level;
		add *= .4;
	}
	if (is_fore_rail) {
		if (model.y < 4.12 && paint.g < .12) {
			base *= vec3(.55, .46, .51);
			add *= .12;
			rough = .97;
			met = 0.;
			SPECULAR = .09;
		}
		if (model.y < 4.58 && paint.r > .45 && paint.g > .15 && paint.b < .21) {
			base *= .78;
			add *= .73;
		}
		if (model.x < .16 && model.y > 4.58 && model.z < -3.) {
			base *= .73;
			add *= .64;
		}
	}
	if ((is_cafe || is_south_gate) && model.z > -21. && model.z < 8. && model.x > 11.9) {
		float ledge = smoothstep(2.46, 2.89, model.y) * (1. - smoothstep(3.06, 3.27, model.y));
		float pillar = (1. - smoothstep(12.88, 13.13, model.x)) * smoothstep(.43, .77, lum);
		float east_shade = 1. - western_light;
		base *= 1. - east_shade * .38;
		add *= 1. - east_shade * .97;
		add += east_shade * paint * (.028 + .242 * pillar);
		if (lum > .15 && model.y > 2.22) {
			add += western_light * paint * (.33 + .37 * ledge);
		}
		if (model.y > 3.12 && model.y < 4.33 && model.x > 12.8 && model.x < 13.13) {
			add *= .21;
			base *= .55;
		}
		if (model.y > 4.6 && model.x > 13.8 && lum < .19) {
			add += western_light * vec3(.028, .036, .022) * (.25 + .85 * stain.b);
		}
	}
	if (is_cafe) {
		if (model.z > -18.33 && model.z < -17.84 && model.y > 3.79 && model.x < 6.3) {
			float inner_grain = timber_grain(model.xz * 58. + .31 * model.y);
			float white = smoothstep(3.85, 4.10, model.y + .17 * inner_grain);
			base = mix(base, vec3(.53, .52, .497) * (.53 + .72 * inner_grain), white);
			add += white * vec3(.066, .073, .081);
		}
		if (model.z > -17.82 && model.z < -17.52 && model.x < 6.3 && model.y < 4.1) {
			base *= .49;
			add *= .54;
			float inner_back = smoothstep(.33, .98, -n.z);
			float wood = timber_grain(model.xy * vec2(2., 36.));
			add += inner_back * vec3(.095, .085, .069) * (.67 + .63 * wood);
		}
		if (model.y < 5.14 && model.y > 2.31 && model.x < 11. && model.z > -36. && model.z < -23.) {
			base *= .43 + .19 * stain.b;
			add *= .26;
		}
		if (model.z < -125. && model.x < 13. && model.y > 4.) {
			base *= .66;
			add *= .73;
		}
		if (model.z > -17.83 && model.z < -17.5 && model.y < 4.21 && model.x < 9.5) {
			add += vec3(.009, .017, .026);
		}
		if (model.z > -16. && model.z < 6.3 && model.x > 12.26 && model.x < 12.99 && model.y > 1.63 &&
		    model.y < 5.42 && lum > .36) {
			float rim_dock = max(dot(n, normalize(vec3(-.57, .08, .85))), 0.);
			float dock_salt = timber_grain(model.xz * 26. + .55 * model.y);
			float rust_edge = smoothstep(1.81, 2.55, model.y - .66 * dock_salt);
			add *= mix(vec3(.46, .19, .067), vec3(.41 + .66 * rim_dock), rust_edge);
			base *= mix(vec3(.59, .23, .088), vec3(.61 + .44 * rim_dock), rust_edge);
		}
	}
	if (is_fore_rail && model.z < -4.1 && model.y > 4.55) {
		if (lum > .54) {
			base *= vec3(.83, .88, .94);
			add *= .69;
		}
		if (model.x < .68 && model.y > 4.56) {
			float dock_rail = smoothstep(.08, .11, model.x - .72 * (5.07 - model.y));
			base *= .37 + .63 * dock_rail;
			add *= .42 + .58 * dock_rail;
		}
	}
	// Local shelter occlusion, edge wear on steel, salt and tidal band.
	if (is_pontoon || (scaffold && wp.z < 524. && wp.y < 21.5)) {
		float ceiling = is_pontoon ? 7.58 : (wp.z < 480. ? 7.36 : 10.);
		float pontoon_cover =
		    (1. - smoothstep(ceiling - .28, ceiling + .06, wp.y)) * smoothstep(1., 3.6, wp.y);
		float pontoon_inset = is_pontoon ? 1. - smoothstep(7.25, 9., abs(model.x)) : 1.;
		float pontoon_sky = 1. - pontoon_cover * mix(.38, .78, pontoon_inset);
		if (n.y < -.55)
			pontoon_sky *= .43;
		float pontoon_tide = 1. - smoothstep(.48, 1.8, wp.y + (stain.r - .43) * .82);
		vec3 pontoon_patina = mix(vec3(1.), vec3(.34, .236, .155), pontoon_tide);
		if (scaffold && wp.z > 483. && wp.y < 21.)
			pontoon_sky *= .35;
		if (is_pontoon && wp.y < 2.6)
			pontoon_sky *= .71;
		if (is_pontoon && !is_pile) {
			float tide = 1. - smoothstep(.8, 1.96, model.y + .54 * (stain.r - .5));
			float lip = 1. - smoothstep(2.79, 3.26, model.y);
			pontoon_sky *= mix(.23, .57, 1. - lip);
			float mooring_stain = smoothstep(.22, .5, stain.r + .19 * stain.g);
			if (abs(model.x) > 8.56 && model.y < 4.4) {
				float mooring_oxide = (1. - smoothstep(1., 3.5, model.y)) * mooring_stain;
				pontoon_patina *= mix(vec3(1.), vec3(.21, .15, .1), mooring_oxide);
			}
			pontoon_patina *= mix(vec3(1., .86, .72), vec3(.16, .086, .054), tide);
			if (abs(model.x) > 8.5 && model.y > 3.)
				pontoon_sky *= .44 + .38 * stain.g;
		}
		base *= pontoon_patina * pontoon_sky * (.68 + stain.g * .52);
		add *= pontoon_sky * .51;
		rough = mix(rough, .32, pontoon_tide);
	}
	if (is_rail && model.z > -6.) {
		float quay_shadow = (1. - smoothstep(10.2, 17.7, model.y)) * (.65 + .21 * stain.r);
		base *= 1. - quay_shadow;
		add *= 1. - quay_shadow;
		if (model.y > 9. && model.y < 17. && abs(model.x) < 22.) {
			base *= vec3(.65, .72, .81);
		}
	}
	if (is_quay_ferry) {
		float pontoon_wet = 1. - smoothstep(.21, 1.12, model.y + .17 * stain.b);
		float trim = smoothstep(.21, .41, lum);
		if (lum < .105 && model.y > 2.25) {
			base *= .29;
			add *= .42;
			add += min(sky, vec3(.7)) * (.012 + .052 * edge);
		}
		base *= mix(vec3(.57, .49, .37), vec3(1.13, 1.04, .86), trim) * (1. - .62 * pontoon_wet);
		if (n.y < -.3)
			base *= .43;
		if (model.y < 4.4 && paint.g > paint.r * 2.1) {
			float steel = fract(model.z * .51 + stain.g * .03);
			float joint = 1. - smoothstep(.005, .018 + fwidth(steel) * .15, abs(steel - .5));
			base *= vec3(1.32, 1.64, 1.11) * (.85 + .23 * stain.g - .086 * joint);
			add += vec3(.002, .012, .003) * smoothstep(.33, 1.8, model.y);
		}
		if (lum > .49 && model.y > 3.7)
			add += vec3(.076, .059, .028);
		rough = mix(rough, .24, pontoon_wet);
	}
	if (is_pile) {
		// Chips expose oxide on the shaded side of the pile, down to the tide mark.
		vec2 gallery_uv = vec2(atan(model.x, model.z) * .398, model.y);
		vec3 grit = texture(pores, gallery_uv * .82).rgb;
		float facing = dot(normalize(model.xz + vec2(.001)), vec2(.88, -.46));
		float patina = texture(pores, gallery_uv * 3.72).r;
		float gallery_mask =
		    .25 * stain.r + .35 * grit.b + .22 * grit.g + .18 * patina - .267 * facing + .003;
		float rust = smoothstep(.456, .526,
		                        gallery_mask + .048 * sin(42. * grit.r + 32. * patina + 21. * stain.g) -
		                            .021 * (model.y - 2.65));
		rust *= 1. - smoothstep(4.31, 4.54, model.y);
		vec3 ivory = vec3(.87, .883, .891) * (.67 + .58 * grit.r);
		vec3 oxide = mix(vec3(.021, .012, .009), vec3(.196, .077, .032), grit.r * grit.g);
		base = mix(ivory, oxide, rust) * (.34 + .66 * smoothstep(.09, .91, model.y));
		add = vec3(.135) * (1. - rust) * smoothstep(1., 4., model.y);
		rough = .82;
		met = .08;
		SPECULAR = .16;
	}
	if (is_ferry_neighbour) {
		if (lum < .093 && model.y > 2.52) {
			vec2 gallery_uv = vec2(abs(n.x) > .6 ? model.z : model.x, model.y);
			float gallery_mullion = smoothstep(.442, .485, abs(fract(gallery_uv.x * 1.53) - .5));
			float gallery_pane = .22 + .78 * fract(sin(floor(gallery_uv.x * 1.53) * 42.718) * 4051.52);
			base = paint * .42;
			add = (min(sky, vec3(.84)) * vec3(.053, .056, .067) + vec3(.012, .009, .007)) * gallery_pane *
			      (1. - .86 * gallery_mullion);
			met = .06;
			rough = .28;
			SPECULAR = .21;
		}
		if (model.y < 2.07 && paint.g > paint.r * 2.) {
			base *= vec3(1.12, 1.44, 1.22);
			add += vec3(.001, .011, .004) * smoothstep(.19, 1.21, model.y);
		}
		float damp = 1. - smoothstep(.38, 1.11, model.y + .13 * stain.g);
		float skirt = (1. - smoothstep(1.91, 2.11, model.y)) * (1. - smoothstep(-.87, -.58, n.z));
		float local_gallery = smoothstep(2.13, 2.44, model.y) * (1. - smoothstep(4.23, 4.53, model.y));
		float open = 1. - smoothstep(-10.6, -7.13, model.z);
		float gallery_light =
		    (1. - .89 * damp) * (1. - mix(.82, .49, open) * local_gallery) * (1. - .18 * skirt);
		base *= gallery_light;
		add *= gallery_light;
		if (model.y > 4.4 && model.y < 6.64) {
			float chimney_shade = smoothstep(-9., -6., model.z) * smoothstep(.55, .89, abs(n.x));
			base *= 1. - .51 * chimney_shade;
			add *= 1. - .54 * chimney_shade;
			if (lum < .093) {
				add = add * .41 + vec3(.009, .007, .005) * stain.g;
				SPECULAR = .11;
			}
		}
		if (model.y > 6.78 && model.y < 10. && lum > .42) {
			float soot = smoothstep(6.77, 7.18, model.y);
			base *= mix(.53, 1.04, soot) * (.88 + .22 * stain.r);
			add *= .41;
		}
		if (model.y < 2.41) {
			float transom = 1. - smoothstep(-12.56, -11.73, model.z);
			float mooring_wet = 1. - smoothstep(.37, .82, model.y + .18 * stain.g);
			vec3 mooring_paint =
			    mix(mix(vec3(.51, .37, .48), vec3(1.2, 1.12, 1.23), smoothstep(-1., 1., model.x)),
			        vec3(.65, .38, .57), transom);
			base *= mooring_paint * (1. - .58 * mooring_wet);
			add *= mooring_paint * (1. - .8 * mooring_wet);
			if (n.y < -.5) {
				base *= .2;
				add *= .14;
			}
		}
		if (model.z < -6. && model.y < 5.57) {
			float rear = smoothstep(.53, .98, -n.z);
			float moored_return = open * (1. - smoothstep(4.6, 5.56, model.y));
			if (lum > .37) {
				add += paint * vec3(.16, .12, .056) * moored_return * (.48 + .52 * rear);
				base *= 1. + moored_return * .29;
			}
			if (paint.g > paint.r * 2. && model.y < 2.42) {
				float dry = smoothstep(.7, 1.5, model.y);
				add += vec3(.019, .093, .051) * open * dry * rear;
				base *= 1. + .65 * rear * dry;
			}
		}
		if (model.y < 2.1)
			SPECULAR = .18 * (1. - .72 * damp);
	}
	if (is_passenger) {
		base = paint * (.42 + .34 * stain.r + .18 * max(n.y, 0.)) *
		       (.42 + .28 * smoothstep(1.04, 1.39, model.y));
		rough = .86;
		met = .015;
		add *= .16;
	}
	if (is_ferry_deck) {
		float under =
		    (1. - smoothstep(8.3, 8.66, model.y)) * (1. - smoothstep(8.58, 9.58, abs(model.z - .25)));
		float gloss = smoothstep(.04, .25, edge);
		if (paint.b > paint.r * 2.4 && paint.b > .025) {
			vec3 hdr = min(sky, vec3(1.15));
			float sill = 1. - smoothstep(-.14, .05, r.y);
			float axis = abs(n.x) > .5 ? model.z : model.x;
			float rib = 1. - smoothstep(.006, .027, abs(fract(axis * .67 + r.z * 1.4) - .5));
			vec3 reflected =
			    mix(hdr * vec3(.26, .32, .42), vec3(.023, .037, .043) * (.61 + .35 * stain.r), sill);
			base = vec3(.012, .025, .04);
			add = reflected * (.44 + .64 * gloss) * (.88 + .16 * seam) + vec3(.018, .028, .046) + rib * .032;
			bool side_glass = abs(model.x) > 3.887 && abs(model.z) < 8.54;
			bool front_glass = model.z > 8.5 && model.y < 8.12;
			if (reflection_kind == 1 && front_glass) {
				vec2 coord = vec2(1. - SCREEN_UV.x, SCREEN_UV.y);
				vec3 surface = texture(window_reflection, coord).rgb;
				float deck_paint = .86 + .09 * gloss;
				add = mix(add, vec3(.003, .005, .008) + surface * vec3(.17, .19, .21), deck_paint);
			}
			met = .17;
			rough = .27;
			if (side_glass) {
				add *= .38;
				base *= .15;
				met = .025;
				rough = .41;
				if (reflection_kind == 2) {
					// Transmitted view into the saloon. Intersect the camera ray with
					// the cabin in ferry-local metres; keep the far windows aligned to the hull.
					vec3 window_v = normalize((vec4(d, 0.) * MODEL_MATRIX).xyz);
					vec3 safe =
					    mix(vec3(-1.), vec3(1.), step(vec3(0.), window_v)) * max(abs(window_v), vec3(.0001));
					vec3 exit =
					    (mix(vec3(-3.90, 5.37, -8.4), vec3(3.90, 8.11, 8.56), step(vec3(0.), safe)) - model) /
					    safe;
					float travel = max(.0, min(exit.x, min(exit.y, exit.z)));
					vec3 hit = model + window_v * travel;
					float lintel = abs(hit.y - 6.69);
					float grid = abs(fract((hit.z + 7.57) / 1.66 + .5) - .5) * 1.66;
					float port = (1. - smoothstep(.60, .67, lintel)) * (1. - smoothstep(.65, .73, grid)) *
					             smoothstep(3.78, 3.89, abs(hit.x));
					float cabin = (.005 + .018 * max(window_v.y, 0.)) * (.78 + .4 * stain.r);
					float panel = smoothstep(.015, .053, abs(fract(hit.x * .77) - .5));
					vec3 interior = vec3(.84, .83, .73) * cabin * (.5 + .5 * panel);
					interior +=
					    port * mix(vec3(.11, .19, .21), vec3(.54, .64, .71), smoothstep(-.2, .1, window_v.y));
					float seat = 1. - smoothstep(6.39, 6.58, hit.y);
					interior *= 1. - seat * .64;
					vec2 window_uv = vec2(1. - SCREEN_UV.x, SCREEN_UV.y);
					vec3 scene = texture(window_reflection, window_uv).rgb;
					float mu = clamp(abs(dot(n, d)), 0., 1.);
					float window_fres = .052 + .60 * pow(1. - mu, 4.);
					float rim = smoothstep(.647, .719, abs(fract((model.z + 7.57) / 1.66 + .5) - .5) * 1.66);
					float band = 1. - smoothstep(.008, .019, abs(model.y - 6.61));
					float seal = max(rim, band);
					vec3 film = pow(max(scene, vec3(0.)), vec3(1.37));
					vec3 window_reflected = film * vec3(.94, 1., 1.03) * (.10 + .385 * window_fres);
					vec3 haze = vec3(.002, .003, .005) * (.81 + .4 * stain.g);
					base = vec3(.001, .0012, .0014);
					add = (window_reflected + interior * (1. - window_fres) * .56 + haze) * (1. - .72 * seal);
					met = .015;
					SPECULAR = .055;
					rough = .29;
				}
			}
		} else if (paint.r > paint.g * 1.8) {
			base *= vec3(.79, .69, .78) * (.63 + .62 * stain.r);
			float deck_seam = abs(fract(model.x * 6.3) - .5);
			if (n.y > .7)
				base *= .74 + .26 * smoothstep(.001, .056, deck_seam);
			rough = .62;
		} else {
			base *= mix(vec3(1.06), vec3(.58, .49, .46), under);
			if (n.y < -.4)
				base *= .52;
			if (paint.r > .42)
				add += paint * vec3(.075, .057, .031);
			if (paint.b > .34 && abs(paint.r - paint.b) < .19) {
				met = .44;
				rough = .37;
				add += min(sky, vec3(1.2)) * .048;
			}
		}
	}
	if (is_ferry_deck && paint.b < paint.r * 2.4) {
		float cover = 1. - smoothstep(8.25, 9.7, abs(model.z));
		float deck_ao = 1. - .43 * cover * (1. - smoothstep(7.78, 8.24, model.y));
		base *= deck_ao;
		add *= deck_ao;
	}
	if (is_ferry_deck && abs(model.x) > 3.8 && abs(model.z) < 8.55 && model.y > 7.37 && model.y < 8.17 &&
	    paint.r > .48 && paint.r > paint.b * 1.24) {
		float sheen = .55 + .45 * stain.r;
		base *= vec3(.85, .83, .41) * sheen;
		add *= vec3(.79, .75, .35);
		float window_edge = pow(1. - clamp(abs(dot(n, d)), 0., 1.), 4.);
		add += min(sky, vec3(1.75)) * window_edge * .082 * sheen;
		add += vec3(.024, .016, .003) * sheen;
		rough = .32;
	}
	if (is_ferry_deck && model.z > 16.65 && model.y > 6.49 && paint.g > paint.r * 2.) {
		base = mix(vec3(.23, .107, .036), vec3(.014, .143, .064), smoothstep(.2, .6, n.y));
		add = vec3(.002, .007, .003);
		rough = .42;
		met = .02;
		SPECULAR = .24;
	}
	if (terminal_section == 1) {
		float concourse_under = (1. - smoothstep(8.01, 8.47, model.y)) * smoothstep(-6., 1.1, model.z);
		float grime = .68 + .26 * stain.g + .23 * seam;
		base = paint * grime * (1. - .77 * concourse_under);
		add = vec3(0.);
		if (model.y > 7.7 && lum < .32) {
			base *= .82;
			if (n.y < -.21)
				base *= .31;
		}
		if (model.y > 19.1 && model.z < 0. && lum > .19) {
			base *= 1.29;
			add += paint * .24;
		}
		if (model.y < 7.1 && model.y > 2.7 && lum > .38) {
			base = paint * .82;
			add = paint * .09;
		}
		if (model.y > 8. && model.y < 9.6)
			add += paint * .22;
		if (model.y > 7.6 && model.y < 20.5 && lum < .27)
			add += vec3(.007, .007, .008);
		if (model.y < 2.56) {
			float concourse_wet = smoothstep(.18, 1.61, model.y + (stain.r - .56) * .56);
			base *= mix(vec3(.23, .27, .2), vec3(1.37, 1.36, 1.29), concourse_wet);
			base *= .84 + .22 * basin_noise(floor(model.xy * vec2(.78, 2.23)));
			add = base * .042;
		}
		if (paint.r > .94 && paint.g > .85)
			add = vec3(1.47, 1.18, .68);
		rough = .84;
		met = .02;
		SPECULAR = .17;
	}
	if (terminal_section == 3) {
		base = paint * (.34 + stain.r * .35 + .34 * basin_noise(floor(model.xz * 8. + model.y * 3.4)));
		add = paint * .027;
		met = 0.;
		SPECULAR = .08;
		rough = .91;
	}
	if (terminal_section == 2 || terminal_section == 4 ||
	    (terminal_section == 5 && wp.z > 473. && wp.y > 8.)) {
		float concourse_pane = (terminal_section == 4 || abs(n.z) > .68) ? model.x : model.z;
		float local = concourse_pane + 19.95;
		vec2 cell = vec2(local / 1.39, (model.y - 8.23) / 3.16);
		vec2 concourse_in = fract(cell);
		float room = basin_noise(floor(cell));
		float glass = step(paint.r * 1.22, paint.b);
		if (glass > .5) {
			vec3 ray = normalize(r + vec3(.008 * (room - .5), .028 * room - .01, .007 * seam));
			vec3 env = texture(harbour_lighting, vec2(.595 + (atan(ray.z, ray.x) + 2.36) * .159155,
			                                          .5 - asin(clamp(abs(ray.y), 0., .99)) * .31831))
			               .rgb;
			float concourse_shade =
			    smoothstep(.29, .36, room) * smoothstep(.63, .68, concourse_in.y + room * .21);
			float mullion = smoothstep(.008, .047, min(concourse_in.x, 1. - concourse_in.x));
			vec3 tint = mix(vec3(.022, .044, .073), vec3(.102, .152, .203), room);
			base = vec3(.012, .018, .033) + concourse_shade * vec3(.072, .061, .043);
			add = mullion * (.79 * tint + min(env, vec3(1.15)) * vec3(.051, .081, .14) * (.31 + edge * .72));
			rough = .34;
			met = .24;
			SPECULAR = .17;
		} else {
			base = paint * .55;
			add = vec3(.003);
			rough = .74;
			met = .21;
		}
	}
	if (terminal_section == 7 || terminal_section == 8) {
		// Corrugated steel below a deep roof return. Local height is relative to the pier.
		float roof = terminal_section == 7 ? 7.78 + .447 * max(abs(model.x) - 7.38, 0.) : 7.4;
		float underside = 1. - smoothstep(-.66, -.13, n.y);
		float inner = 1. - smoothstep(0., .53, model.y - roof);
		float moored_light = mix(.54, .88, smoothstep(2.6, 5.6, model.y));
		float moored_depth = clamp(roof - model.y, 0., 3.);
		float skylight = mix(.24, .78, smoothstep(0., 3., moored_depth));
		float trough = 1. - smoothstep(.018, .16, abs(fract(model.z * 4.2) - .5));
		float stripe = 1. - .43 * trough * (1. - smoothstep(.039, .14, fwidth(model.z)));
		float moored_steel = mix(1., stripe, underside);
		float factor = moored_light * mix(1., skylight, inner) * (1. - .74 * underside) * moored_steel;
		if (model.y > roof - .31 && n.y < .24)
			factor *= .58;
		base = paint * factor * (.79 + .37 * stain.r);
		add = paint * .025 * factor;
		met = .12;
		SPECULAR = .18;
		rough = .69;
		if (terminal_section == 8) {
			// Light bounced from the apron and open water beneath the eaves.
			float cabin_edge = smoothstep(.32, 2.23, model.x);
			float cabin_sky = .42 + .58 * cabin_edge;
			float cabin_grain = .93 + .09 * stain.r;
			if (model.y < 6.3) {
				float cabin_wall = smoothstep(3.79, 4.15, model.y) * (1. - smoothstep(5.62, 6.38, model.y));
				float aperture = 1. - smoothstep(1.1, 11.9, model.z);
				float cabin_shade = (.89 + .11 * cabin_wall) * mix(.685, 1.31, aperture);
				if (model.z > 14.)
					cabin_shade = 1.24;
				base = paint * vec3(.257, .268, .327) * cabin_grain * cabin_shade;
				add = paint * vec3(.203, .203, .251) * cabin_grain * cabin_shade;
				if (paint.r > .97)
					add += vec3(.84, .72, .52);
			} else {
				float inset = .86 + .14 * smoothstep(-.75, .52, model.x);
				float direct = mix(.28, .65, cabin_edge) * inset;
				base = paint * direct * cabin_grain;
				add = paint * vec3(.39, .366, .339) * cabin_sky * cabin_grain;
			}
			if (model.z < -4.45) {
				float wash = .86 + .14 * stain.r;
				float opening = smoothstep(-.65, 2.15, model.x);
				if (model.y > 7.392 && n.y < -.75) {
					add += paint * vec3(.24, .24, .23) * opening;
				} else if (model.y < 3.68 && model.y > 3.408 && model.z > -11.55) {
					float path = smoothstep(.62, .75, model.x) * (1. - smoothstep(1.74, 1.92, model.x));
					float gangway_joint = abs(fract((model.z + 11.52) / .432) - .5);
					float gangway_edge = smoothstep(.33, .49, gangway_joint);
					float gangway_rust = path * gangway_edge * (.25 + .61 * stain.r);
					vec3 lay = paint * mix(vec3(1.), vec3(.42, .26, .17), gangway_rust) * wash;
					base = lay * .85;
					add = lay * (.54 + .27 * opening);
				} else if (model.z < -11.6 && paint.b > paint.r * 1.3 && paint.g > paint.r * 1.3) {
					float fres = pow(1. - clamp(abs(dot(n, r)), 0., 1.), 3.);
					base = paint * .28;
					add = (paint * .29 + min(sky, vec3(1.2)) * (.22 + .36 * fres)) * wash;
				} else if (model.y < 7.4) {
					base = paint * .53 * wash;
					add = paint * .165;
				}
			}
			if (model.z < -4.4 && model.y < 6.25 && model.y > 3.7 && paint.b > .5 &&
			    abs(paint.r - paint.g) < .03) {
				base *= .7;
				add += paint * .085;
			}
			met = .045;
			SPECULAR = .12;
			rough = .77;
		}
	}
	if (terminal_section == 6) {
		float arc = smoothstep(.45, .72, paint.r);
		float top = clamp(.49 + .55 * n.y, .0, 1.);
		base = paint * (.83 + .16 * top + .06 * stain.g);
		add = paint * (.044 + .32 * arc) * (.71 + .38 * top);
		rough = .61;
		met = .045;
		SPECULAR = .29;
	}
	if (terminal_section == 5 && wp.z < 420.) {
		float rise = fract((wp.y - 9.12) / 3.14);
		float eastern_reveal = smoothstep(.07, .26, rise) * (1. - smoothstep(.65, .97, rise));
		float eastern_light = smoothstep(.52, .91, abs(n.y));
		base *= mix(vec3(.107, .126, .161), vec3(.23, .25, .28), eastern_light + .25 * eastern_reveal);
		add = add * .23 + vec3(.007, .009, .018) * eastern_reveal;
		if (wp.y > 9. && wp.z < 412.) {
			SPECULAR = .13;
			rough = .71;
			base *= .74;
		}
		if (wp.y > 9. && wp.z < 412. && abs(n.y) < .56) {
			float terminal_room = basin_noise(floor(vec2(wp.z / 3.1, (wp.y - 9.12) / 3.14)));
			float terminal_rim = 1. - smoothstep(.017, .055, abs(rise - .354));
			float terminal_pane = (1. - smoothstep(.055, .26, lum)) * (1. - smoothstep(.52, .84, rise));
			base *= .63 + .35 * terminal_room;
			add += vec3(.017, .018, .019) * terminal_rim;
			add += terminal_pane * (.032 + .055 * terminal_room) * min(sky, vec3(1.26)) * vec3(.72, .87, 1.);
			rough = mix(rough, .23, terminal_pane);
			met = mix(met, .36, terminal_pane);
		}
	}
	if (terminal_section == 9) {
		float hull = 1. - smoothstep(1.4, 2.04, model.y);
		base *= mix(vec3(.51, .55, .65), vec3(.14, .19, .34), hull);
		add *= .19;
		if (paint.b > paint.r * 2. && model.y > 2.1) {
			base *= .58;
			rough = .2;
			add += vec3(.009, .016, .029) * (.56 + .39 * sin(model.z * .9));
		}
	}
	if (terminal_section == 10 && paint.b > paint.r * 2. && paint.r < .03) {
		float lounge_room = fract(model.z * .984 + .35);
		float lounge_rail = 1. - smoothstep(.014, .038, abs(fract((model.y + .1) * 1.3) - .49));
		float lounge_shadow = smoothstep(.02, .18, lounge_room) * smoothstep(.02, .18, 1. - lounge_room);
		vec3 mirror = min(sky, vec3(1.45)) * (.113 + .12 * smoothstep(-.12, .24, r.y));
		base = vec3(.019, .038, .057) * lounge_shadow;
		add = mirror + vec3(.08, .11, .12) * lounge_rail + vec3(.011, .016, .012) * lounge_shadow;
		rough = .15;
		met = .32;
	}
	if (is_ferry_deck && model.y > 4.73 && model.y < 4.81 && model.z < -10. && paint.b > .58)
		add += vec3(2.3, 1.94, 1.29);
	if (is_ferry_deck && model.z < -9.8 && model.y > 2.45 && model.y < 5.15 && paint.r > paint.b * 1.4) {
		base *= vec3(.41, .295, .174);
		add *= .22;
	}
	if (terminal_section == 10 && paint.r < .09 && paint.b > .044 && model.y > 5.55) {
		base *= .42;
		add *= .18;
	}
	if (terminal_section == 10) {
		float lounge_under = smoothstep(-11.5, -9.6, model.z);
		float lounge_rim = smoothstep(-12.7, -9.0, model.x);
		float lounge_shadow = mix(1., .22 + .18 * lounge_rim, lounge_under);
		if (model.y > 5.75 && n.y < .3)
			lounge_shadow *= .42;
		if (model.x < -13.8 && paint.r > .4 && paint.g < .44 && paint.b < .07)
			base = paint * vec3(1.25, 1.04, .63);
		base *= lounge_shadow;
		add *= lounge_shadow;
		if (paint.r > .92 && paint.g > .78 && model.y > 4.89 && model.y < 5.066)
			add += vec3(1.24, 1.18, .99);
	}
	if (is_ferry_deck && model.z < -9.8 && model.y > 4.87 && model.y < 5.11 && n.y < -.75) {
		base = vec3(.26, .136, .045) * (.77 + .24 * stain.r);
		add = vec3(.038, .018, .003);
	}
	if (is_ferry_deck && model.y < 5.14 && model.y > 2.01 && model.x < -2.85) {
		float guest_cover = smoothstep(-5.45, -3.1, model.x);
		if (model.y > 4.88 && n.y < -.6) {
			base = vec3(.21, .099, .024) * (.66 + .29 * stain.r);
			add = vec3(.023, .011, .002);
		} else if (model.y < 4.81) {
			base *= mix(vec3(.93), vec3(.33, .26, .19), guest_cover);
			add *= 1. - .82 * guest_cover;
		}
		if (model.y > 4.81 && model.y < 4.88 && paint.b > .55)
			add += vec3(1.8, 1.46, 1.);
		SPECULAR = .14;
	}
	if (is_passenger) {
		SPECULAR = .12;
		add *= .33;
	}
	if (terminal_section == 10 && model.x < -13.7) {
		SPECULAR = .17;
		add *= .38;
		if (paint.r > .4 && paint.g < .44 && paint.b < .07)
			base = paint * vec3(.73, .64, .4);
	}
	// Painted underside and shaded wicket. Separate the return from the reflective glass.
	if (terminal_section == 10 && model.y > 5.2 && model.z > -10.64) {
		if (n.y < -.68 && model.y < 5.66) {
			float fabric_stripe = abs(fract((model.z + .12) * .988) - .5);
			float occlusion = smoothstep(.01, .115, fabric_stripe);
			float back = smoothstep(-13.87, -8.3, model.x);
			vec3 fabric_c = vec3(.014, .045, .062) * (.34 + .66 * occlusion) * (.35 + .65 * back);
			base = fabric_c * (.67 + .57 * stain.r);
			add = fabric_c * .23 + vec3(.065, .052, .044) * pow(edge, 2.);
			rough = .55;
			met = .12;
			SPECULAR = .19;
			if (paint.r > .86 && paint.g > .7)
				add += vec3(1.45, 1.29, .99);
		} else if (n.y > -.68 && model.y < 5.8) {
			base = paint * 1.25;
			add = paint * .19;
			rough = .58;
			met = .06;
		}
	}
	if (terminal_section == 10 && model.x < -13.75 && model.z > -9.54) {
		base *= .27;
		add *= .22;
		SPECULAR = .11;
	}
	if (terminal_section == 8 && model.z < -11.6 && model.y < 4.64) {
		base *= .46;
		add *= .24;
		SPECULAR = .12;
	}
	if (is_guest) {
		vec2 rel = wp.xz - vec2(-329.94, 430.4);
		float fabric_x = dot(rel, vec2(.993509, .113753));
		float fabric_z = dot(rel, vec2(-.113753, .993509));
		// Skylight projected through the slot between the two eaves.
		float proj = fabric_x - .37 * (5.22 - wp.y);
		float gap = smoothstep(-8.15, -7.88, proj) * (1. - smoothstep(-5.54, -5.32, proj));
		float fabric_wash = .32 + .68 * max(0., dot(n, normalize(vec3(-.6, .76, -.21))));
		float fabric_up = smoothstep(.1, 1.41, model.y);
		float crease = sin(model.y * 117. + model.x * 29. + sin(model.x * 42.) * 2.);
		float cloth = smoothstep(.92, 1., model.y) * (1. - smoothstep(1.32, 1.42, model.y));
		base *= 1. + .081 * crease * cloth;
		add += paint * vec3(1.04, .98, .88) * fabric_wash * gap * fabric_up * 1.95;
		float hall = smoothstep(-8., -4., fabric_z) * (1. - smoothstep(-11.34, -10.81, fabric_x));
		float dock_rim = pow(max(.0, edge), 2.);
		float fall = .29 + .41 * max(0., n.y) + .29 * max(0., -n.x);
		float dock_bounce = .19 + .54 * smoothstep(3., 18., fabric_z);
		if (hall > .001) {
			float wrap = .25 + .75 * smoothstep(-.58, .82, dot(n, normalize(vec3(-.72, .49, .28))));
			// Warm light reflected from the slats and grazing the shoulders.
			float door = smoothstep(-4.5, -2., fabric_z) * (1. - smoothstep(1.7, 4.5, fabric_z));
			float hall_sky = .31 + .69 * max(0., dot(n, normalize(vec3(.39, .74, -.53))));
			add += door * fabric_up *
			       (base * vec3(.64, .51, .38) * hall_sky + vec3(.067, .058, .052) * dock_rim);
			// Afternoon strip between the ramp roof and the awning, in pier coordinates.
			float slit = fabric_z - .46 * (4.86 - wp.y) - .19 * (fabric_x + 12.);
			float beam = smoothstep(-6.96, -6.63, slit) * (1. - smoothstep(-5.09, -4.85, slit));
			float awning_facing = max(0., dot(n, normalize(vec3(.61, .71, -.47))));
			float awning_sheen =
			    pow(max(0., dot(normalize(n), normalize(normalize(vec3(.61, .71, -.47)) +
			                                            normalize(CAMERA_POSITION_WORLD - wp)))),
			        8.);
			float weave = timber_grain(vec2(model.x * 33. + model.y * 7., model.y * 56.));
			float drape =
			    sin(54. * model.x + 1.5 * sin(18. * model.y + walking_cycle.x * .35) + 9. * model.y);
			float shoulder = smoothstep(1.23, 1.51, model.y);
			float textile = 1. + cloth * (.21 * drape + .32 * (weave - .5) + .14 * crease);
			float shine =
			    .026 + .072 * dock_rim + .044 * awning_sheen + shoulder * (.046 + .13 * awning_sheen);
			add += beam * hall * fabric_up * vec3(1., .91, .83) * textile *
			       (base * (.41 + 2.41 * awning_facing) + shine * awning_facing);
			float dock_step = sin(walking_cycle.x) * walking_cycle.y;
			float spine = model.x - .009 * sin(model.y * 24. + dock_step);
			float neck = length(vec2(spine * .86, model.y - 1.441));
			float dock_back = smoothstep(.0, .061, model.z);
			float dock_seam = 1. - smoothstep(.001, .004, abs(neck - .084));
			float folds = sin(spine * 68. + 2.7 * sin(16. * model.y) + .7 * dock_step);
			float diagonal = sin(model.y * 82. + spine * 26. + 3. * sin(14. * spine + dock_step));
			float dock_shade =
			    1. - .46 * exp(-pow(abs(spine) * 8., 2.) - pow(abs(model.y - 1.377) * 14., 2.));
			float wrinkle = 1. + .063 * folds + .11 * diagonal * (1. - smoothstep(.97, 1.18, model.y));
			float cotton = cloth * dock_back * hall;
			base *= mix(1., wrinkle * dock_shade * (.78 + .42 * wrap), cotton);
			float hair = smoothstep(1.50, 1.58, model.y) * dock_back;
			float lock = .5 + .5 * sin(model.x * 376. + 1.7 * sin(model.y * 68. + model.x * 37.));
			add += hall * hair * vec3(.055, .046, .038) * (.3 + .7 * lock) * wrap;
			add += cotton * vec3(.019, .016, .015) * (dock_seam + .68 * pow(max(0., edge), 3.)) +
			       .019 * hall * fabric_up * wrap;
			if (paint.r > .29 && paint.g < .19) {
				float strap = abs(spine + .66 * (model.y - 1.161));
				base = mix(base, vec3(.016, .012, .011), cotton * (1. - smoothstep(.016, .023, strap)));
			}
		}
		add +=
		    hall * fabric_up * (paint * dock_bounce * fall + vec3(.042, .036, .029) * (.33 + .64 * dock_rim));
		add += vec3(.013, .012, .011) * fabric_up * (.32 + .68 * edge);
	}
	if (terminal_section == 10 && model.y > 5.24 && model.y < 5.68 && n.y < -.45 && paint.r < .12) {
		base = vec3(.012, .04, .052) * (.62 + .49 * stain.r);
		add = base * .38 + vec3(.027, .023, .018) * edge;
		rough = .61;
		SPECULAR = .12;
		met = .07;
	}
	if (terminal_section == 8 && model.y < 3.84 && model.y > 3.58 && n.y < -.65 && model.z < -11.6) {
		base = vec3(.015, .032, .046);
		add = base * .51;
	}
	// Return light from the sunlit approach. Coordinates in ferry and pier metres.
	if (is_ferry_deck && model.y > 2.06 && model.y < 5.16 && model.x < -3.) {
		float local_port = smoothstep(-14.15, -11.82, model.z);
		float port_edge = (1. - smoothstep(-5.29, -4.72, model.x));
		float lit = local_port * (.1 + .9 * port_edge);
		float port_paint = smoothstep(.19, .53, paint.r);
		float bounce = clamp(.29 - .57 * n.x - .29 * n.y, 0., 1.);
		add += lit * port_paint * vec3(.22, .16, .096) * bounce;
		if (model.y > 4.32 && model.z > -11.72) {
			add += paint * vec3(.088, .075, .06) * local_port * (.48 + .38 * port_edge);
		}
	}
	if (terminal_section == 8 && model.z < -4. && model.z > -18. && model.y > 4.) {
		float port_roof = smoothstep(5.89, 7.38, model.y);
		add += paint * (.27 + port_roof * .61) * (.58 + .61 * stain.r);
	}
	if (terminal_section == 10 && model.y > 5.72 && model.z > -10.76) {
		add += paint * (.33 + .78 * max(0., n.y));
	}
	if (terminal_section == 10 && model.z > -6.9 && model.x > -10.9 && model.y < 4.87) {
		float port_open = smoothstep(-10.52, -8.34, model.x);
		add +=
		    paint * vec3(1.03, .94, .81) * (.13 + port_open * .34) * (.35 + .78 * max(0., n.y - n.z * .66));
	}
	// Zinc sleeve and brushed collars around the existing landing post.
	if (terminal_section == 8 && abs(model.x - 1.03) < .184 && abs(model.z + 12.7) < .161 && model.y < 3.91) {
		float port_band = 1. - smoothstep(.014, .024, abs(abs(model.y - 2.046) - .162));
		float port_joint = 1. - smoothstep(.003, .01, abs(fract(model.y * 1.64) - .5));
		vec3 metal = mix(vec3(.383, .394, .392), vec3(.12, .135, .15), port_band);
		base = metal * (.66 + .31 * stain.r) * (1. - .43 * port_joint);
		add = metal * (.25 + .63 * edge) * (.55 + max(0., -n.z));
		met = .43;
		rough = .57;
		SPECULAR = .23;
	}
	// The actual shifted support stays in the shade below the eaves.
	if (terminal_section == 10 && model.y > 2.87 && model.y < 5.4 &&
	    distance(model.xz, vec2(-8.92, -5.22)) < .241) {
		float ring = 1. - smoothstep(.0, .028, abs(fract(model.y * 1.82) - .5));
		base = vec3(.137, .133, .126) * (.65 + .46 * stain.r) * (1. - .58 * ring);
		add = base * (.13 + .65 * edge);
		rough = .54;
	}
	if (terminal_section == 8 && model.y < 3.84 && model.z < -10.5 && model.z > -11.65) {
		base *= vec3(.43, .41, .39);
		add *= .37;
	}
	if (is_passenger) {
		vec2 lamp_rel = wp.xz - vec2(-329.94, 430.4);
		vec2 lamp_local = vec2(dot(lamp_rel, vec2(.993509, .113753)), dot(lamp_rel, vec2(-.113753, .993509)));
		float fade = smoothstep(-11., -9.7, lamp_local.y) * (1. - smoothstep(-4.3, -3.3, lamp_local.y));
		float sun = smoothstep(-12.86, -10.6, lamp_local.x) * (1. - smoothstep(-8.38, -7.21, lamp_local.x));
		float lamp_shoulder = max(0., dot(n, normalize(vec3(.73, .65, -.25))));
		float lamp_light = fade * sun * smoothstep(.56, 1.42, model.y);
		add += vec3(1., .94, .84) * lamp_light *
		       (paint * (.19 + 1.33 * lamp_shoulder) + .13 * pow(edge, 2.) + .062 * lamp_shoulder);
	}
	float local_inlet = 1. - smoothstep(96., 265., length(CAMERA_POSITION_WORLD.xz - vec2(-327., 412.)));
	if (terminal_section == 5 && wp.z < 420.) {
		base *= 1. - .12 * local_inlet;
		add *= 1. - .16 * local_inlet;
		SPECULAR = .31;
	}
	if (liner) {
		float upper = smoothstep(14., 22., model.y);
		float inlet_cabin = 1. - smoothstep(.12, .36, lum);
		base *= 1. - local_inlet * (.12 + upper * (.27 + .36 * inlet_cabin));
		add *= 1. - .52 * local_inlet;
	}
	if (terminal_section == 9) {
		float inlet_shade = 1. - smoothstep(1.84, 4.4, model.y);
		base *= 1. - .56 * inlet_shade;
		if (model.y > 2.25 && model.y < 5.08 && paint.b > paint.r * 1.6) {
			float terminal_cell = fract(model.z * 1.03);
			float terminal_pane =
			    smoothstep(.03, .082, terminal_cell) * (1. - smoothstep(.91, .98, terminal_cell));
			add = vec3(.009, .013, .024) + add * .53 +
			      min(sky, vec3(1.25)) * vec3(.006, .013, .023) * terminal_pane * (.42 + edge);
			SPECULAR = .15;
		}
		if (paint.r > .64 && model.y > 2. && model.y < 5.6)
			add += vec3(.26, .265, .27) * (.4 + .6 * max(.0, n.y));
		if (model.y < 1.6) {
			base *= vec3(.45, .71, .94);
			add += vec3(.019, .054, .153) * smoothstep(-.23, 1.28, model.y);
			add *= .4;
			rough = .37;
			SPECULAR = .14;
		}
		add *= 1. - .39 * inlet_shade;
	}
	if (terminal_section == 11) {
		// Wood fender board, wet piles and the separate white sleeves above them.
		float dock_damp = 1. - smoothstep(.09, .71, wp.y + .095 * stain.r);
		float sleeve = smoothstep(2.40, 2.46, model.y);
		float dock_timber = smoothstep(.56, .63, model.z) * smoothstep(.64, .84, model.y);
		float slat = abs(fract((model.z - .4685) / .163) - .5);
		float join = smoothstep(.374, .50, slat);
		float fibre = texture(pores, vec2(model.x * .21, model.z * 5.7)).g;
		vec3 post = mix(vec3(.025, .029, .030), vec3(.49, .47, .425), sleeve);
		vec3 dock_floor = vec3(.259, .192, .139) * (.60 + fibre) * (1. - .69 * join);
		base = mix(post, dock_floor, dock_timber) * (.66 + .48 * stain.g) * (1. - .67 * dock_damp);
		add = base * (.026 + .066 * max(.0, n.y));
		rough = mix(.73, .36, dock_damp);
		met = .03;
		SPECULAR = .18;
	}

	// Project the gap between the ferry roof and quay eave onto the landing.
	// Evaluate this in pier metres so that each moving passenger crosses the same light.
	if (is_passenger || is_ferry_deck || terminal_section == 8 || terminal_section == 10 || is_gangway) {
		vec2 delta = wp.xz - vec2(-329.94, 430.4);
		vec2 pier = vec2(dot(delta, vec2(.993509, .113753)), dot(delta, vec2(-.113753, .993509)));
		float near = smoothstep(-18., -13., pier.y) * (1. - smoothstep(-3.5, 1., pier.y)) *
		             smoothstep(-17., -14., pier.x) * (1. - smoothstep(-3.3, .4, pier.x));
		if (near > .001) {
			vec2 ramp_roof = pier + max(0., 5.33 - wp.y) * vec2(.39, -.32);
			float ramp_gap =
			    smoothstep(-10.32, -9.58, ramp_roof.x) * (1. - smoothstep(-7.87, -6.91, ramp_roof.x));
			float ramp_sun = ramp_gap * smoothstep(-11.3, -10.7, ramp_roof.y) *
			                 (1. - smoothstep(-4.75, -4.2, ramp_roof.y));
			float ramp_top = smoothstep(4.83, 5.52, wp.y);
			// The fascia occludes the high beam and the top of the bollards.
			float covered = smoothstep(3.76, 4.84, wp.y);
			ramp_sun *= 1. - covered;
			float outer = max(ramp_sun, ramp_top);
			if (is_ferry_deck && wp.y < 5.16)
				outer = max(outer, .095);
			if (is_passenger)
				outer = max(outer, .30);
			if (!is_passenger && !is_ferry_deck) {
				float across = smoothstep(-9.94, -7.28, pier.x);
				outer = max(outer, .17 * across);
			}
			if (is_passenger && model.y > 1.38) {
				float skin = smoothstep(.03, .18, paint.r - paint.b);
				ramp_sun *= 1. - skin * .51;
			}
			float ramp_sky = mix(doorway_origin.x, 1., outer);
			float ramp_facing = max(0., dot(n, normalize(vec3(.424, 1., -.274))));
			float ramp_direct = max(ramp_sun, ramp_top) * (.055 + .945 * ramp_facing);
			if (ramp_top > .0)
				ramp_direct += ramp_top * .15 * max(.0, -n.z);
			if (is_passenger)
				ramp_direct *= mix(.97, .56, smoothstep(1.31, 1.56, model.y));
			vec3 ramp_tint = vec3(1., .956, .875);
			base *= mix(1., ramp_sky, near);
			add *= mix(1., ramp_sky, near);
			SPECULAR *= mix(1., sqrt(ramp_sky), near);
			// Sky return from the upper platform. The deck below stays in shade.
			if (!is_passenger && !is_ferry_deck) {
				float west = smoothstep(-10.85, -8.14, pier.x);
				float ramp_edge = smoothstep(4.41, 4.81, wp.y) * (1. - smoothstep(5.15, 5.5, wp.y));
				add += near * (west * .125 + ramp_edge * .18) * paint * vec3(1., .97, .94);
			}
			float gain = mix(doorway_origin.y, doorway_origin.z, ramp_top);
			add += near * ramp_tint * gain * ramp_direct * (paint + .032);
			if (is_passenger) {
				float grazing = pow(clamp(edge, 0., 1.), 3.);
				add += near * ramp_sun * ramp_tint * gain * (.012 + .095 * grazing) *
				       smoothstep(.88, 1.57, model.y);
			}
		}
	}
	if (terminal_section == 5 && wp.z > 228. && wp.z < 447.) {
		if (wp.y < 2.32 && wp.y > -.36 && abs(n.y) < .46) {
			vec2 dock_uv = vec2(wp.z + wp.x * .14, wp.y) * vec2(.244, .368);
			vec3 sandstone = texture(block_base, dock_uv).rgb;
			vec3 relief = texture(block_normal, dock_uv).xyz * 2. - 1.;
			float coarseness = texture(block_rough, dock_uv).r;
			float dock_dry = smoothstep(.19, .78, wp.y + .17 * relief.x);
			float dock_l = dot(sandstone, vec3(.3, .56, .14));
			base = mix(sandstone, dock_l * vec3(1.16, .94, .746), .78) * mix(.24, .96, dock_dry);
			base = mix(base, vec3(.018, .036, .023), .35 * (1. - dock_dry));
			vec3 tangent = normalize(cross(n, vec3(0., 1., 0.)));
			NORMAL =
			    normalize(mat3(VIEW_MATRIX) * (n + .43 * (relief.x * tangent + relief.y * vec3(0., 1., 0.))));
			rough = mix(.31, .51 + .44 * coarseness, dock_dry);
			add = base * .054;
		}
		if (wp.y > 9.07 && wp.z < 412. && wp.x > -239.) {
			float row = fract((wp.y - 9.12) / 3.14);
			float reveal = smoothstep(.33, .44, row) * (1. - smoothstep(.81, .97, row));
			float dock_panel = basin_noise(floor(vec2((wp.z - .14 * wp.x) / 3.1, (wp.y - 9.12) / 3.14)));
			float rail = 1. - smoothstep(.04, .071, abs(row - .34));
			float bay = wp.z > 300. ? dot(wp.xz - vec2(-210., 360.), vec2(-.12269, .99244))
			                        : dot(wp.xz - vec2(-197., 260.), vec2(-.33914, .94073));
			float frame = abs(fract(bay / (wp.z > 300. ? 3.05882 : 3.05)) - .5);
			float arcade_line = smoothstep(.436, .487, frame);
			float shade_dock = smoothstep(.39, .47, row) * (1. - smoothstep(.76, .94, row));
			float shade_pos = basin_noise(floor(vec2((bay + .01) / 3.06, (wp.y - 9.12) / 3.14)));
			float veil = smoothstep(.57, .92, shade_pos) * smoothstep(.55, .64, row);
			base *= .86 + .38 * dock_panel;
			add *= vec3(.85, .77, .69) * (.43 + .79 * shade_pos);
			add += .016 * arcade_line + .018 * veil + .015 * shade_dock * dock_panel;
			if (row < .36)
				add += vec3(.009, .01, .012);
			if (lum > .35) {
				base *= .78;
				add += vec3(.013, .014, .016) * rail;
			}
			add += vec3(.009, .011, .014) * reveal * (.47 + .62 * dock_panel);
			// Occlusion under the overhang. Maintain the sign of the slab normal.
			base *= .86 + .17 * dock_panel;
			float soffit = smoothstep(.45, .96, -n.y);
			base *= 1. - .35 * soffit;
			SPECULAR = .07;
			rough = max(rough, .48);
		} else if (wp.y > 2.37 && wp.x > -235. && wp.z < 411.) {
			base *= .62 + .19 * smoothstep(2.8, 6., wp.y);
			add *= .53;
		}
	}
	if (terminal_section == 13) {
		float bow_shade = 1. - .36 * (1. - smoothstep(6.74, 8.17, model.y));
		if (model.y < 5.87) {
			bow_shade *= .644 + .233 * basin_noise(vec2(floor(model.z * 2.), 0.));
			add *= .381;
			if (model.y < 1.24)
				bow_shade *= 1.945;
			if (abs(model.x) < 4.31 && model.y > 1.32)
				bow_shade *= .58;
		}
		base *= bow_shade;
	}
	// South gate. Soft return off the harbour under the roof, and a
	// different glazing response between the uprights and over the public hall.
	if ((is_south_gate || is_landing) && model.z > 61. && model.y > 1.36) {
		float span = smoothstep(61., 94., model.z);
		float daub = smoothstep(.16, .68, lum);
		float room_return = mix(.44, 1., smoothstep(1.61, 3.87, model.y));
		float leak = (.135 + .189 * span) * (.65 + .48 * stain.g + .14 * edge);
		add += paint * leak * room_return * (.213 + .715 * daub);
		if (model.z > 98.4 && model.z < 99.25 && model.y > 3.82 && model.y < 7.54 && model.x > 16.7 &&
		    model.x < 32.4) {
			float room_open = smoothstep(.16, .92, abs(n.z));
			float room_frame = 1. - smoothstep(.32, .46, abs(fract((model.x - 16.9) / .95) - .5));
			float room_panel = basin_noise(vec2(floor((model.x - 16.9) / .95), .71));
			float room_floor = smoothstep(4.5, 6.9, model.y + .037 * room_panel);
			vec3 room_interior = mix(vec3(.004, .009, .011), vec3(.026, .038, .032), room_panel);
			vec3 room_glass = room_interior + min(sky, vec3(1.66)) * vec3(.027, .046, .054) *
			                                      (.45 + .54 * room_floor + .33 * room_panel);
			add = mix(add, room_glass, room_frame * room_open * .77);
			base *= 1. - .58 * room_frame * room_open;
			rough = mix(rough, .25, room_frame * room_open);
		}
		if (model.z > 95. && model.y > 2.61 && model.y < 3.28)
			add += vec3(.026, .029, .026) * (.46 + .38 * stain.b);
	}
	if (wp.y < 1.7 && !(liner || is_quay_ferry || is_moored || is_express || is_passenger || is_guest ||
	                    is_ferry_neighbour || is_pontoon || is_naval || is_supply_boat || is_fairlight)) {
		// piles, fenders and wharf faces carry the same oyster line.
		vec2 tidal_factors = tidal_grain(wp, distance(wp, CAMERA_POSITION_WORLD));
		float surface_wetness;
		vec3 wet_colour = shore_wetness(base, wp.y + tidal_factors.x, tidal_factors.y, surface_wetness);
		float up = 1. - smoothstep(.6, .9, n.y);
		float low = up * (1. - smoothstep(.7, 1., wp.y));
		base = mix(base, wet_colour, up);
		rough = mix(rough, .62, .5 * low);
		met *= 1. - low;
	}
	ALBEDO = base;
	EMISSION = add;
	ROUGHNESS = rough;
	METALLIC = met;
}
