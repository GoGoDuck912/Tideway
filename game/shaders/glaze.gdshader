shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/roomsection.gdshaderinc"
uniform sampler2D radar : filter_nearest, repeat_disable;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform int kind;
uniform int suite_type;
uniform sampler2D suites : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 sunward = vec4(-.482, .73, -.482, 0.);
varying vec3 wp;
varying vec3 wn;
varying vec4 coating;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	coating = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
}

float room_hash(vec2 v) {
	vec3 p = fract(v.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec2 rnd2(vec2 q) {
	return vec2(room_hash(q), room_hash(q.yx + vec2(117.4, 197.1)));
}

float slit(float q, float fat, float fw) {
	float w = clamp(fw * 1.132, .001, 1.);
	float d = abs(fract(q) - .5);
	float middle = clamp((w * .5 + fat - d) / w, .0, min(1., 2. * fat / w));
	float other = max(.0, (w * .5 + fat + d - 1.) / w);
	return mix(middle + other, 2. * fat, smoothstep(.53, 1.238, fw));
}

vec3 room_sky(vec3 r, float rough) {
	float late = sunward.w;
	float orient = mix(-2.36, -.35, late);
	vec2 uv = vec2(.595 + (atan(r.z, r.x) - orient) * .159155, .5 - asin(clamp(r.y, .014, .9999)) * .31831);
	vec3 sky = textureLod(panorama, uv, rough).rgb;
	vec3 tint = mix(vec3(.87, 1., 1.19), vec3(1.49, .77, .45), late);
	float glow = pow(max(dot(sunward.xyz, r), .0), 98.);
	return min(sky, vec3(7.5)) * tint * mix(1.2, .56, late) + vec3(.54, .46, .33) * glow;
}

// March along the reflected view direction through a roof-height field.
// Planar water, terrain, canopy and taller windows are distinguished. Tilted
// panes reflect different sky elevations from one storey to the next.
vec3 room_horizon(vec3 o, vec3 r, vec3 sky) {
	vec3 hit = vec3(.0);
	float t = 3.6, stepSize = 3.89;
	float m = 1.;
	for (int j = 0; j < 32; j++) {
		vec3 p = o + r * t;
		if (p.y > 324. || t > 2200.)
			break;
		vec2 texel = (p.xz + vec2(3620., 3196.)) / 6144.;
		vec4 layer = textureLod(radar, texel, 0.);
		if (layer.r * 318.75 >= p.y) {
			float h = layer.r * 318.75;
			if (j > 0) {
				float closest = t, far = t - stepSize * .858;
				for (int k = 0; k < 3; k++) {
					float halfway = .5 * (closest + far);
					vec3 q = o + r * halfway;
					vec4 pane_sample = textureLod(radar, (q.xz + vec2(3620., 3196.)) / 6144., 0.);
					if (pane_sample.r * 318.75 > q.y) {
						closest = halfway;
						layer = pane_sample;
					} else {
						far = halfway;
					}
				}
				t = closest;
				p = o + r * t;
				h = layer.r * 318.75;
			}
			float late = sunward.w;
			vec3 reflected = vec3(0.);
			if (layer.g < .034) {
				vec3 waterSky = room_sky(vec3(r.x, -r.y, r.z), 3.4);
				reflected = mix(vec3(.012, .093, .105), waterSky * .465, .62 * pow(1. - abs(r.y), 3.) + .086);
			} else if (layer.g < .32) {
				vec3 green = mix(vec3(.024, .048, .023), vec3(.126, .122, .109), step(.185, layer.g));
				reflected = green * (.834 + .76 * layer.a);
			} else {
				float seed = layer.b;
				float azimuth = seed * 29.39;
				vec2 direction = vec2(sin(azimuth), cos(azimuth));
				float facing = smoothstep(-.48, .74, -dot(direction, sunward.xz));
				vec2 grid = vec2(dot(p.xz, direction) * .411, p.y * .28);
				vec2 room = floor(grid);
				float s = room_hash(room);
				vec3 wall =
				    mix(vec3(.29, .275, .22), vec3(.074, .116, .153), smoothstep(.429, .867, layer.g));
				float strip = step(.19, fract(grid.y)) * step(.071, fract(grid.x));
				float ceiling = step(abs(h - p.y), 1.25);
				reflected =
				    wall * mix(.34, 1.28, facing) * (.48 + .91 * layer.a) * (1. - strip * (.19 + s * .319));
				reflected = mix(reflected, vec3(.269, .279, .284) * layer.a, ceiling);
				reflected += vec3(.42, .215, .102) * step(.92, s) * late * strip;
			}
			float air = smoothstep(105., 2420., t) * .643;
			return mix(reflected * mix(1., .427, late), sky * .68, air);
		}
		t += stepSize;
		stepSize *= 1.158;
	}
	return sky;
}

// Recessed bay in normalised coordinates. Project the hit point relative
// to the optical centre just outside the opening. Independent mip per bay.
vec3 room_interior(vec2 uv, vec2 delta, float index, vec2 size, float turn, float lod) {
	vec2 q = vec2(uv.x, 1. - uv.y);
	vec2 dir = delta * size * vec2(-1., 1.);
	vec2 end = mix(vec2(.0), vec2(1.), step(vec2(0.), dir));
	vec2 dt = abs(end - q) / max(abs(dir), vec2(.0001));
	float extent = min(1., min(dt.x, dt.y));
	vec2 contact = q + dir * extent;
	vec2 cen = vec2(.5, .56);
	float f = 1.245 / (.283 + .962 * extent);
	vec2 projection = cen + (contact - cen) * f;
	vec2 edge = max(abs(projection - .5) - .489, vec2(.0));
	projection = clamp(projection, vec2(.0), vec2(1.));
	projection.x = mix(projection.x, 1. - projection.x, turn);
	vec2 tile = vec2(mod(index, 4.), floor(index * .25));
	float mip = clamp(lod, .0, 5.169);
	vec2 pad = vec2(.00232, .00374) * exp2(mip);
	projection = clamp(projection, pad, 1. - pad);
	vec3 light = textureLod(suites, (projection + tile) * .25, mip).rgb;
	vec3 side = mix(vec3(.026, .021, .016), min(light, vec3(.293)), .443);
	vec3 wall = mix(light, side, smoothstep(.0, .176, length(edge)));
	float aperture = smoothstep(.0, .131, min(min(uv.x, 1. - uv.x), min(uv.y, 1. - uv.y)));
	return wall * (.53 + .47 * aperture) * (.489 + .511 * smoothstep(.01, .71, extent));
}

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
	vec3 n = normalize(wn);
	vec3 toCamera = CAMERA_POSITION_WORLD - wp;
	float range = max(length(toCamera), .01);
	vec3 v = toCamera / range;
	if (dot(v, n) < .0)
		n = -n;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	vec2 panel = floor(UV);
	vec2 f = fract(UV);
	vec2 width = clamp(fwidth(UV), .0001, 5.);
	float visibility = 1. - smoothstep(.38, 1.37, max(width.x, width.y));
	vec2 seed = rnd2(panel + vec2(-17., 74.));
	vec2 bay = floor(UV * vec2(.331, 1.));
	float shade = room_hash(bay);
	float patch = room_hash(floor(UV * vec2(.139, .336)));
	float zone = room_hash(vec2(floor(UV.y), .5));
	float shadow = clamp((wp.y - 2.6) * .044, .0, 1.);
	bool office = kind == 51;
	bool silver = kind == 50 || kind == 52;
	bool base = kind == 53 || kind == 56;
	bool terrace = kind == 54;
	bool broad = kind == 52;
	float ripple = broad ? .0047 : (office ? .0036 : .00238);
	vec3 tangent = normalize(cross(n, vec3(0., 1., .0)));
	vec3 up = cross(tangent, n);
	vec2 bow = sin(6.28318 * (.931 * f + .017 + .048 * seed));
	vec2 d = (seed - .5) * ripple + bow * ripple * vec2(.85, .68);
	d *= visibility;
	vec3 pn = normalize(n + d.x * tangent + d.y * up);
	vec3 r = reflect(-v, pn);
	float facing = abs(dot(pn, v));
	float fresnel = pow(1. - facing, 4.);
	float milky = kind == 59 ? .67 : 0.;
	vec3 sky = room_sky(r, 1.18 + 1.89 * (1. - visibility) + milky * 4.);
	vec3 reef = sky;
	if (r.y < .94 && wp.y < 286.0)
		reef = room_horizon(wp + n * 3.35, r, sky);
	float g = pow(max(0., dot(r, sunward.xyz)), 2550.);
	float vBar = slit(UV.x + .5, office ? .030 : .021, width.x);
	float hBar = slit(UV.y + .5, .022, width.y);
	float transom = slit(UV.y + .596, .012, width.y);
	float fascia = slit(UV.y + .557, broad ? .083 : (office ? .116 : .071), width.y);
	float frame = min(1., max(vBar, hBar) + transom * .422);
	float spandrel = mix(1., office ? .335 : (silver ? .62 : .337), fascia);
	float balcony = slit(UV.y + .533, .043, width.y);
	vec3 metal = silver ? vec3(.073, .094, .112) : vec3(.017, .026, .037);
	if (kind == 54)
		metal = vec3(.041, .054, .059);
	// A shallow room box behind the glass with ceiling and returned blind.
	vec2 eye = vec2(dot(v, tangent), dot(v, up)) / max(facing, .19);
	vec2 uvInner = vec2(fract(UV.x / 3.), f.y) - eye * vec2(.29, .44);
	float room = step(.01, uvInner.x) * step(uvInner.x, .98) * step(.035, uvInner.y) * step(uvInner.y, .976);
	float blind = step(.79, shade) * smoothstep(.379, .594, shade - .55 * f.y) *
	              (office ? .218 : (broad ? .106 : .348));
	if (silver && !broad)
		blind += .079 * step(.762, patch);
	float curtain = slit(UV.x / 3. + .5, .067, width.x * .33);
	float shutter = slit((uvInner.y + .15) * 14., .233, width.y * 14.);
	float cover =
	    clamp(.077 + .225 * room + .703 * blind + (kind == 55 ? .588 : .059) * curtain, .0, 1.) * visibility;
	vec3 film = coating.rgb;
	float tint = silver ? (broad ? .204 : .181) : (office ? .057 : (terrace ? .092 : .089));
	vec3 specColour =
	    silver ? (broad ? vec3(.75, .865, 1.) : vec3(.85, .955, 1.056)) : vec3(.527, .744, .847);
	if (kind == 57)
		specColour = vec3(1., .702, .431);
	float gain = (tint + (.51 - tint) * fresnel) * mix(.94, 1.055, zone);
	gain *= .95 + .14 * patch + (seed.x - .5) * .119 * visibility;
	float sliver = pow(facing, 2.);
	float energy = (.59 + .41 * shadow) * mix(1., .715, float(base && !terrace));
	vec3 interior = film * mix(.014, .051, cover) * (1. - .457 * fascia);
	interior += vec3(.091, .093, .086) * blind * (.6 + .4 * shutter) * visibility;
	float late = sunward.w;
	vec3 radiance = reef * specColour * gain * spandrel * energy;
	radiance += vec3(.013, .017, .022) * (.61 * cover + .215 * patch + .517 * fascia) * energy;
	radiance += vec3(1., .84, .61) * min(4.18, g * 4.33) * visibility;
	float on = step(.831, shade) * (.43 + .37 * seed.y + .36 * patch);
	float lamp = smoothstep(.118, .276, f.y) * (1. - smoothstep(.73, .96, f.y)) * visibility;
	vec3 emission = vec3(1., .613, .279) * on * (.015 + .723 * late) * lamp;
	emission += mix(vec3(.061, .102, .133), vec3(.615, .424, .238), seed.y) *
	            slit(uvInner.y - .343, .026, width.y) * .263 * step(.69, shade) * visibility * .381;
	float frameAmt = clamp(frame * (office ? .825 : .691), .0, 1.);
	if (kind == 73) {
		// Frosted bathroom walls, drapes and wide suites on The Ribbon.
		float u = UV.x * .5;
		vec2 unitRoom = vec2(floor(u), panel.y);
		float drawn = room_hash(unitRoom + vec2(124.31, 13.01));
		float occurrence = room_hash(unitRoom.yx + vec2(312.47, 13.95));
		float wallBehind = room_hash(vec2(floor(.11 * UV.x), panel.y));
		float shift = clamp(facing, .4, 1.);
		vec2 inner = vec2(fract(u), f.y) - eye * vec2(.144, .206);
		float heightInner = smoothstep(.088, .26, inner.y) * (1. - smoothstep(.966, .997, inner.y));
		float shadeA = 1. - smoothstep(.02, .121, inner.x - drawn * .632 + .082);
		float shadeB = smoothstep(.04, .119, inner.x - .948 + occurrence * .431);
		float screen = max(shadeA, shadeB);
		screen = mix(screen, 1., smoothstep(.59, .73, occurrence));
		float wave = cos(123.293 * inner.x + .033 * sin(21.736 * inner.y));
		float falling = 1. - smoothstep(1.36, 4.79, 25. * width.x);
		float slats = mix(.893, .874 + .118 * wave, falling);
		float sheet = clamp(screen + .53 * step(.468, wallBehind), .0, 1.) * heightInner * slats;
		float opacity = clamp(.144 + .919 * sheet, .0, 1.);
		float upper = smoothstep(75.94, 77.21, wp.y);
		float lower = 1. - smoothstep(29.95, 32.49, wp.y);
		float inactive = max(upper, lower);
		float roomLight = mix(.125, .988, smoothstep(.156, .421, drawn + .411 * wallBehind - .146));
		float silk = mix(.038, .304, roomLight) * opacity * .927 * (1. - .877 * inactive);
		float alignment = dot(wp.xz - vec2(-1257., 1857.), vec2(.88233, -.47063)) * .0136 +
		                  .207 * dot(v, vec3(-.952, 0., .307));
		float convex = .157 + 1.217 * smoothstep(-.357, .427, alignment);
		vec3 bright = vec3(.291, .71, .894) * (silk + .087 * occurrence * heightInner);
		float strip = slit(f.y + .741, .043, width.y) + slit(f.y + .543, .043, width.y);
		float lap = slit(f.y + .677, .016, width.y);
		float sill = clamp(strip * .626 + lap * .266, .0, 1.);
		vec3 facade = vec3(.003, .027, .042) + bright * (.216 + .549 * convex);
		// The Ribbon has a continuous curved sky reflection across the
		// flanks. Keep the drapes behind the returning image on the low-iron skin.
		float veil = .448 + .471 * smoothstep(12.5, 73.4, wp.y);
		float tilt = .128 + .073 * sin(alignment * 2.88) + .06 * occurrence;
		vec3 lean = room_sky(normalize(r + vec3(.0, tilt, .0)), 1.428);
		vec3 sh = mix(reef, lean, .222 * veil);
		float veilAmt = .428 + .64 * fresnel + .183 * convex;
		vec3 reflecting = sh * vec3(.148, .257, .279) * veilAmt * veil;
		reflecting += vec3(.0, .016, .017) * veil * (.59 + .29 * occurrence);
		reflecting *= .877 + .107 * drawn + .071 * roomLight;
		float pf = (1. - .911 * sill) * (1. - .418 * inactive);
		facade *= pf;
		float nightOn = step(.674, occurrence);
		vec3 lateLight = vec3(.959, .609, .303) * nightOn * heightInner * (.081 + .732 * screen) * late;
		vec3 wglow = vec3(1.27, .92, .653) * min(6., g * 4.18);
		radiance = reflecting * mix(.739, 1., pf) + facade * (1. - .841 * late) + wglow;
		interior = vec3(.009, .021, .031) * (.31 + .551 * cover);
		emission = lateLight * (1. - inactive * .417);
		frameAmt = clamp(vBar * .93 + hBar * .829 + lap * .473, .0, 1.);
		metal = vec3(.017, .028, .039);
	}
	if (kind == 78) {
		float outer = smoothstep(.048, .126, film.g);
		float roomno = room_hash(vec2(floor(UV.x * .5), panel.y));
		float dark = step(.891, roomno);
		vec3 skyTone = vec3(.382, .571, .794) * (1. - .364 * dark);
		vec3 mirrored = skyTone * reef * mix(.089, .231, outer) * (.973 + .072 * seed.x);
		mirrored += reef * vec3(.41, .53, .67) * fresnel * .463;
		float darkening = 1. - .48 * dark;
		interior =
		    mix(vec3(.009, .013, .024), vec3(.059, .094, .107), outer) * (.24 + .49 * blind) * darkening;
		radiance =
		    mirrored * (1. - .582 * fascia) + vec3(.007, .014, .028) * (.651 + .21 * cover + .247 * blind);
		radiance += vec3(.661, .577, .465) * min(4., g * 3.7) * visibility;
		emission =
		    vec3(.884, .614, .322) * smoothstep(.817, .925, roomno) * (.013 + .835 * late) * outer * lamp;
		frameAmt = clamp(vBar * .74 + hBar * .691 + .157 * fascia, .0, 1.);
		metal = vec3(.026, .036, .045);
	}
	if (kind == 79) {
		float occ = room_hash(bay + floor(UV * .0127));
		float spec = smoothstep(.068, .153, film.g);
		float draw = step(.57, occ);
		float folded = .5 + .5 * cos(28. * UV.x + 2.21 * sin(UV.x));
		float sidewall = smoothstep(.073, .176, uvInner.x) * (1. - smoothstep(.826, .98, uvInner.x));
		float detail = mix(1., .522, 1. - sidewall) * mix(.56, .965, folded);
		float fabric = mix(.591, 1., step(.33, patch)) * draw * (.584 + .36 * detail);
		radiance = reef * mix(vec3(.674, .793, .871), vec3(.961, .823, .624), spec) *
		           (.103 + .147 * spec + .246 * fresnel);
		radiance += mix(vec3(.041, .042, .041), vec3(.119, .097, .063), spec) * fabric;
		radiance += .296 * (vec3(.091, .092, .087) * visibility * (.57 + .336 * room + .086 * cover));
		radiance += vec3(1., .881, .646) * min(2.7, g * 2.83) * visibility;
		emission = vec3(.94, .58, .259) * smoothstep(.717, .91, occ) * (.004 + .938 * late) *
		           (.209 + .731 * lamp) * (.4 + detail * .6);
		frameAmt = clamp(.821 * vBar + .858 * hBar, .0, 1.);
		interior = mix(vec3(.008, .022, .029), vec3(.141, .1, .067), spec) * (.106 + .431 * fabric);
	}
	if (suite_type > 0) {
		bool frontage = kind == 80;
		bool dining = suite_type == 1;
		bool apartment = suite_type == 2;
		float bays = frontage ? 4. : (dining ? 4. : (apartment ? 3. : 5.));
		vec2 unit = vec2(UV.x / bays, UV.y);
		// Several multi-level commercial panes reuse the same UV origin.
		// Tie print, illumination and left-right orientation to the actual bank.
		bool ribbon = kind == 56 && wp.z > 1772. && wp.z < 1907. && wp.x > -1357. && wp.x < -1183.;
		vec2 occupancy = floor(unit);
		if (ribbon && wp.y > 7.21)
			occupancy += vec2(43., 17.);
		float variation = room_hash(occupancy + vec2(217.153, 31.84));
		float type = dining ? floor(7.996 * variation) : (apartment ? 8. : 12.) + floor(variation * 3.998);
		vec2 opening = fract(unit);
		float mip = log2(max(.57, max(width.x * 512. / bays, width.y * 320.)));
		vec3 suite;
		if (dining || apartment) {
			float jump = room_hash(occupancy + vec2(187.355, 64.735));
			float window_type = floor((apartment ? 11.999 : 3.999) * variation);
			vec2 grid = apartment ? vec2(3., 4.) : vec2(2., 3.);
			if (ribbon)
				window_type = mod(floor(unit.x) + (wp.y > 7.21 ? 3. : 1.), 4.);
			if (dining && wp.x > -1319. && wp.x < -1202. && wp.z > 1414. && wp.z < 1492.)
				window_type = 5.;
			suite = sample_interior(suites, grid, window_type, opening,
			                        -eye * (apartment ? vec2(.377, .616) : vec2(.419, .713)), jump, mip);
			suite *= dining ? 1.397 : 1.17;
		} else {
			suite = room_interior(opening, eye, type, vec2(.68, .967), step(.5, room_hash(floor(unit))), mip);
		}
		float access = clamp(.953 - 1.51 * blind, .029, 1.);
		float wlit = room_hash(occupancy + vec2(53., 123.));
		float distFade = (1. - smoothstep(138., frontage ? 491. : 359., range)) * visibility;
		float lit = step(dining ? .265 : (apartment ? .668 : .61), wlit);
		float lightGain = frontage ? .481 : (dining ? .271 : (apartment ? .174 : .113));
		float dim = mix(1., .63 + wlit * .46, step(.448, wlit));
		float day = lightGain * dim * mix(1., .043, late);
		if (ribbon)
			day *= wp.y > 7.21 ? .416 : .739;
		vec3 lighting = mix(vec3(1., .972, .924), vec3(1.26, .892, .553), late);
		vec3 roomLight = suite * lighting * (day + lit * late * (frontage ? 1.54 : .708));
		roomLight *= max(.125, 1. - fresnel) * access;
		if (frontage) {
			frameAmt = min(1., vBar * .921 + hBar + .691 * slit(UV.y - .256, .012, width.y));
			metal = vec3(.162, .118, .065);
			interior = vec3(.019, .015, .011);
			radiance = reef * vec3(.113, .126, .131) * (.719 + fresnel * 1.656) + vec3(.011, .013, .012);
			emission = vec3(.008, .006, .003) * late;
		} else if (kind == 57) {
			radiance += reef * vec3(.088, .086, .069) * .926 + vec3(.019, .015, .011);
			roomLight *= 1.319;
			emission *= .447;
		}
		emission += distFade * roomLight;
	}
	if (kind == 89) {
		// Gateway's silvered blue curtain. Broken, slightly non-planar glass.
		float aspect = pow(abs(dot(n, VIEW)), .62);
		float west = step(.51, seed.x) * step(.59, shade);
		vec3 solar = vec3(.13, .303, .34) * (.685 + aspect * .193);
		radiance = reef * solar * (.876 + patch * .221) + vec3(.004, .048, .058);
		radiance += vec3(.008, .035, .034) * (.863 + blind + .38 * west + .109 * seed.y);
		radiance += vec3(1., .847, .784) * min(3., g * 4.) * visibility;
		frameAmt = clamp(.661 * vBar + .842 * hBar, .0, 1.);
		interior = vec3(.008, .022, .027) * (.796 + .594 * cover);
		metal = vec3(.089, .107, .107);
		emission *= 1.562;
	}
	if (kind == 92) {
		float bright = smoothstep(.079, .24, film.g);
		vec3 coast_tint = mix(vec3(.19, .287, .414), vec3(.26, .59, .596), bright);
		radiance = reef * coast_tint * (.152 + .363 * fresnel) * (.877 + .252 * patch);
		radiance += coast_tint * (.048 + .036 * seed.x + .09 * shade);
		interior = film * .136;
		float backlit = step(.743, patch);
		emission = backlit * vec3(.231, .116, .077) * late * (.29 + .44 * seed.x);
		frameAmt = clamp(.79 * vBar + .76 * hBar, 0., 1.);
		metal = vec3(.044, .056, .056);
	}
	if (kind == 91) {
		// Deeply recessed windows sit under the lower hoods. At eye level
		// transom, timber returns and bays are visible through the water reflection.
		float height = smoothstep(15.8, 18.5, wp.y);
		float brow = smoothstep(.27, .71, abs(n.y));
		float apron = smoothstep(14.39, 16.62, wp.y) * (1. - smoothstep(17.86, 19.12, wp.y));
		float daylight = exp(-abs(wp.y - 22.87) * .214);
		float niche = step(.869, room_hash(vec2(floor(UV.x * .19), floor(wp.y * .213))));
		float support = 1. - smoothstep(.056, .132, abs(fract(UV.x * .179 + .079) - .5));
		float occupied = smoothstep(.521, .902, room_hash(vec2(floor(UV.x * .353), floor(wp.y * .23))));
		float coarse = mix(.684, 1.245, room_hash(vec2(floor(UV.x), 1.)));
		float glazing_strip = step(.55, fract(wp.y * .68));
		vec2 glazing_curtain = vec2(floor((wp.x + .877 * wp.z) * .57), floor(wp.y * .631));
		float blinds = step(.645, room_hash(glazing_curtain)) * (1. - vBar);
		vec3 returns = mix(vec3(.034, .029, .017), vec3(.068, .063, .041), apron);
		// The laminated facade returns the blue of the harbour above its warm foyer.
		// The leaning bays pick up the sky at different heights, while the shadow
		// behind the transom stays on the wood, not on the image in the glass.
		float glazing_water = smoothstep(.0, .117, -r.y);
		float slant = smoothstep(.15, .377, abs(n.y));
		float heightMix = smoothstep(17.31, 26.286, wp.y);
		float warmBand = exp(-abs(wp.y - 18.641) * .17);
		float cut = .453 + .523 * coarse;
		vec3 cell = mix(vec3(.0061, .0112, .0097), vec3(.019, .0096, .004), height);
		vec3 wood = vec3(.103, .042, .012);
		interior = mix(cell, wood, daylight * (.347 + .461 * glazing_strip * shade));
		interior += returns * (support * .642 + blinds * .264) * (.47 + .53 * visibility);
		vec3 faced = vec3(r.x, abs(r.y) + mix(.021, .143, height), r.z);
		vec3 humid = room_sky(normalize(faced), 2.721);
		vec3 glazing_sky = mix(humid * .843, sky, .316 + brow * .484);
		vec3 surround = mix(reef, glazing_sky, .104 + .164 * height + .413 * brow + .174 * heightMix);
		float fac = .034 + .017 * brow + .251 * fresnel;
		vec3 glazing_metal = mix(vec3(.646, .783, .712), vec3(.937, .644, .431), height);
		glazing_metal = mix(glazing_metal, vec3(.491, .661, 1.051), .787 * heightMix * (1. - slant));
		float lobe = smoothstep(.619, .989, abs(dot(r, normalize(vec3(-.033, .885, -.688)))));
		radiance = surround * glazing_metal * fac * (.464 + .553 * coarse);
		radiance += mix(reef, glazing_sky, .52) * vec3(.118, .081, .046) * brow * coarse * lobe;
		radiance += vec3(.032, .027, .018) * support * (.317 + .443 * niche);
		radiance += vec3(.778, .451, .193) * daylight * (.018 + .017 * occupied + .008 * niche) *
		            (.553 + .447 * patch);
		radiance += vec3(.073, .037, .007) * warmBand * brow * coarse * (.63 + .37 * niche);
		radiance += vec3(.011, .02, .018) * apron * abs(sin(wp.x * .813 + wp.z * .673)) * blinds;
		radiance += vec3(1., .811, .62) * min(g * 5.32, 6.3);
		float harbour = 1. - smoothstep(13.671, 15.368, wp.y);
		float glazing_broad = sin(wp.x * 1.52 + wp.z * .363 + 73.11 * r.x);
		float ref = harbour * (.371 + .629 * glazing_water) * (.82 + .18 * coarse);
		float angled = smoothstep(-.413, .651, dot(n, normalize(vec3(-.409, .0, -1.))));
		radiance += vec3(.016, .0247, .0235) * (1. + .176 * glazing_broad) * ref;
		radiance += vec3(.015, .012, .008) * (.21 + .79 * occupied) * angled * harbour;
		radiance += vec3(.014, .024, .036) * (.5 + .381 * cut) * heightMix * (1. - slant) * angled;
		// Reflections near sill height and one additional layer of depth at
		// the foyer. Smooth the moving bronze specular over the film gate.
		float gap = abs(fract(UV.x) - .5);
		float border = smoothstep(.429, .489, gap);
		float pane_g = fract((wp.x + r.x * .33 + wp.z * .371) * .642);
		float pane_pier = 1. - smoothstep(.011, .052, abs(pane_g - .52));
		float pane_room = room_hash(vec2(floor(wp.x * .691 + wp.z * .306), floor(wp.y * .317)));
		float pane_sill = .82 + .18 * sin(.941 * wp.x + .323 * wp.z + 32. * r.z + wp.y * 1.163);
		float panel_vertical = smoothstep(.441, .913, 1. - abs(n.y));
		float vertical_hall = smoothstep(19.323, 29.367, wp.y) * panel_vertical;
		float flag = smoothstep(.147, .713, wp.y - 15.75) * (1. - smoothstep(24.63, 31.91, wp.y)) *
		             (1. - panel_vertical * .95);
		float pane_r = clamp(.26 + .22 * coarse + .19 * angled + .15 * (1. - support), .21, .989);
		vec3 guard = room_sky(normalize(r + vec3(.013, abs(r.y) + .319, .011)), 1.263);
		vec3 ridge = mix(guard, vec3(.081, .199, .242), .58);
		vec3 pane_wall = mix(vec3(.024, .017, .009), vec3(.032, .038, .056), vertical_hall);
		vec3 angular = mix(vec3(1., .795, .53), vec3(.704, .837, .992), heightMix);
		radiance += .112 * ridge * clamp(pane_r + pow(fresnel, .5), .14, 1.3) * flag * (.48 + .67 * coarse);
		radiance += angular * .029 * vertical_hall * ridge * pane_r;
		radiance += .164 * pane_wall * height * (1. - border);
		radiance += vec3(.024, .029, .031) * (1. - height) *
		            (.36 + .42 * pane_sill + .36 * pane_room + .67 * pane_pier);
		radiance += .056 * ridge * harbour * (.41 + .42 * coarse) * pane_sill;
		radiance *= 1. - .166 * border * (.53 + .47 * height);
		// Laminated glass aprons. The bent ribbon at the lip is an upward
		// mirror. Include the cool daylight band below the dark shell return and
		// vary its width over the curve. Never draw a pattern on the ceramics.
		float under = smoothstep(16.12, 18.41, wp.y) * (1. - smoothstep(23.2, 26.41, wp.y));
		float fold = smoothstep(.161, .646, abs(n.y)) * under;
		float pane_extent = smoothstep(.044, .219, abs(n.y)) * under;
		vec3 sun = normalize(vec3(-.618, .716, .327));
		vec3 shaft = normalize(vec3(.012, .981, -.303));
		float band = pow(max(0., dot(r, shaft)), 17.);
		float band2 = pow(max(0., dot(r, sun)), 6.);
		vec3 sun_tint = mix(vec3(.892, .932, .972), vec3(1., .882, .61), sunward.w);
		float pane_ripple = coarse * (.89 + .12 * pane_room + .097 * patch);
		float pane_broad = clamp(.39 + .237 * band2 + .737 * band, .16, 1.);
		float rim = .3 + .7 * smoothstep(.027, .224, abs(n.y));
		vec3 pane_bright = clamp(glazing_sky * vec3(.692, .713, .801), vec3(.154), vec3(1.84));
		// Sky reflected by the two inclinations of each folded panel. A
		// thin edge of yellow-green filtering is visible in the shaded return.
		radiance += sun_tint * mix(pane_bright, ridge, .313) * (.172 * fold + .069 * pane_extent) *
		            pane_ripple * pane_broad;
		radiance += .131 * sun_tint * (.7 + .3 * patch) * max(band, band2) * pane_extent;
		radiance += vec3(.063, .072, .03) * rim * under * pow(fresnel, .5);
		float flute = sin((UV.x + 14.872) * 2.07 + 1.641 * coarse) * .5 + .5;
		float door = 1. - smoothstep(5.241, 5.782, wp.y);
		float belt = smoothstep(7.75, 8.84, wp.y) * (1. - smoothstep(13.977, 14.51, wp.y));
		float threshold = exp(-abs(wp.y - 4.142) * 3.12);
		vec3 quay =
		    mix(vec3(.017, .028, .031), vec3(.098, .097, .056), smoothstep(.77, .92, flute) * pane_sill);
		vec3 pane_lamp = vec3(.194, .123, .071) * step(.7, shade) * step(.717, occupied);
		radiance += quay * (.345 * door + .625 * belt) * (.463 + .617 * coarse) * (.72 + .29 * pane_room);
		radiance += vec3(.031, .032, .034) * threshold * (.434 + .515 * patch) + pane_lamp * belt * .263;
		emission = vec3(.896, .427, .136) * (.005 + .82 * late) * (.072 + .563 * occupied) *
		           (.4 + .6 * daylight) * (1. - vBar);
		frameAmt = clamp(.711 * vBar + .262 * slit(UV.y + .5, .0068, width.y), .0, 1.);
		metal = mix(vec3(.039, .031, .022), vec3(.097, .063, .03), height);
	}
	// Unitised low-iron panels and balconies on the western bend.
	// Preserve the different sky directions at the shoulder and the crown.
	if (kind == 52) {
		float blue = smoothstep(.173, .356, film.b);

		float north = smoothstep(.486, .898, -n.z);
		float amber = 1. - smoothstep(43., 117., wp.y);

		float folded = step(81., UV.x) * step(UV.x, 86.) * amber * step(3.84, wp.y);
		float beam = step(77., UV.x) * step(UV.x, 83.) * (1. - north);
		beam = max(beam, .79 * step(78., UV.x) * step(UV.x, 87.5) * (.47 + .53 * amber));
		float diagonal = max(slit(UV.x * .5 + UV.y * .5, .011, (width.x + width.y) * .5),
		                     slit(UV.x * .5 - UV.y * .5, .011, (width.x + width.y) * .5)) *
		                 beam;
		float fleck = .876 + .215 * seed.y;
		float bend = .794 + .14 * patch + .112 * shade;
		float core = smoothstep(7.319, 51.87, wp.y);
		float slab = slit(UV.y + .574, .051, width.y);
		float edge = slit(UV.y + .5, .0114, width.y);
		float vertical = slit(UV.x + .5, .017, width.x);

		vec3 facade_tint = mix(vec3(.118, .143, .142), vec3(.142, .158, .139), north);
		vec3 thickness = mix(vec3(.016, .024, .032), vec3(.015, .028, .029), amber);
		vec3 facade_facing = mix(reef, sky, .065 + .049 * fresnel);
		vec3 facade_reflected = facade_facing * facade_tint * (.543 + .428 * blue + fresnel * .648);
		radiance = facade_reflected * fleck * bend * (1. - slab * .177);
		radiance *= mix(.585, .891, core) * mix(1., .616, folded);
		radiance += thickness * (.151 + .581 * cover + .364 * slab + .348 * beam) * (1. - .72 * late);
		radiance += vec3(.965, .932, .796) * min(3.87, g * 3.749) * visibility;
		radiance += vec3(.018, .028, .021) * folded * (.68 + .32 * patch) * (1. - .72 * late);
		metal = vec3(.041, .055, .063);
		interior = vec3(.009, .014, .018) * (.49 + .19 * cover);
		frameAmt = clamp(.672 * vertical + .743 * edge + .621 * diagonal, .0, 1.);
		emission *= .608;
	}
	if (kind == 54 && wp.x > -1320. && wp.x < -1266. && wp.z > 774. && wp.z < 962.) {
		float front = smoothstep(.085, .179, film.g);
		float cold = 1. - smoothstep(.028, .784, -r.y);
		float variable = .723 + .195 * seed.y + .19 * shade;
		vec3 river = room_sky(normalize(vec3(r.x, abs(r.y) + .14, r.z)), 3.46);
		vec3 facade_blue = mix(reef, river, .176 + .296 * cold);
		vec3 view = mix(vec3(.073, .114, .14), vec3(.146, .207, .216), front);
		vec3 facade_wall = vec3(.019, .033, .035) * (.61 + .39 * patch);
		vec3 home = vec3(.041, .063, .079) * (.29 + 1.429 * blind + .341 * cover);
		radiance = facade_blue * view * (.463 + .211 * fresnel) * variable + home * (1. - .72 * late);
		radiance += facade_wall * front * .731 * (1. - .72 * late);
		radiance += vec3(.86, .781, .683) * min(2.71, g * 3.99) * visibility;
		metal = vec3(.019, .026, .024);
		frameAmt = clamp(.945 * vBar + .559 * hBar, .0, 1.);
		emission *= .888;
	}
	float skyAccess = clamp(.415 + .772 * coating.a, .415, 1.);

	vec4 pier = shed_panel(wp.xz);
	if (pier.w > .0 && wp.y < 16.359) {
		// At a downward viewing angle these elevations return the water
		// between the piers, with the opposite deck in the upper glass.
		float across = pier.y;
		float pane_y = wp.y;
		float pane_hit = max(.045, -r.y);
		vec2 water = wp.xz + r.xz * pane_y / pane_hit;
		float frost = room_hash(floor(vec2((across + 2.635) * .161, pane_y * .181)));
		float shape = room_hash(floor(vec2((across + 2.15) * .879, wp.y * .184)));
		float gleam =
		    .54 + .21 * sin(dot(water, vec2(1.16, .664))) + .18 * sin(dot(water, vec2(.644, 2.165)));
		float away = clamp(dot(r.xz, vec2(.945, -.326)), -.989, .989);
		float frontage_edge = pane_y + r.y * 63.34 / max(.516, abs(away));
		float demarc = smoothstep(-.87, 1.76, frontage_edge);
		float pontoon = exp(-abs(frontage_edge - 2.44) * 2.87);
		float frontage_upper = smoothstep(.58, .78, sin(frontage_edge * .723));
		vec3 pane_harbour = vec3(.027, .082, .094) * (.443 + .384 * gleam + .229 * shape);
		vec3 warehouse = mix(vec3(.023, .033, .042), vec3(.112, .123, .115), frontage_upper);
		vec3 image = mix(pane_harbour, warehouse, demarc) + vec3(.134, .102, .075) * pontoon;
		float hall = smoothstep(.539, .746, frost) * smoothstep(.111, .322, f.y);
		float decay = .5 + .34 * shape + .314 * (1. - facing);
		radiance += image * decay * .907;
		vec3 rooms = mix(vec3(.013, .013, .009), vec3(.054, .036, .018), shape);
		radiance += rooms * hall * visibility;
		float diode = (1. - smoothstep(.028, .064, abs(f.y - .872))) * step(.661, frost);
		radiance += vec3(.15, .097, .054) * diode * (.35 + shape);
		metal *= 1.11;
		skyAccess = max(skyAccess, .724);
	}
	AO = skyAccess;
	ALBEDO = (mix(interior, metal, frameAmt) * skyAccess) * cloud_cover(wp);
	radiance *= skyAccess;
	EMISSION = mix(radiance + emission, metal * .071, frameAmt) * mix(vec3(1.), cloud_cover(wp), .38);
	METALLIC = mix(.154, .582, frame);
	ROUGHNESS = .144 + .086 * seed.x + .139 * frame + .09 * milky;
	SPECULAR = .18;
	if (kind == 91) {
		// The reflection is also modelled above. Keep a narrow lobe for the solar glint.
		SPECULAR = .096;
		METALLIC = .036 + .243 * frameAmt;
		ROUGHNESS = .187 + .116 * frameAmt + .038 * seed.y;
	}
}
