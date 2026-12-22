shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/ground_bounce.gdshaderinc"
varying vec3 world;
uniform bool tiled_surface = false;
uniform bool timber = false;
uniform int maritime = 0;
uniform bool yacht = false;
uniform bool bayside = false;
uniform bool facades = false;
uniform bool hero = false;
uniform bool opera = false;
uniform sampler2DArray facade_layers : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skyline : filter_linear, repeat_enable;
uniform sampler2D masonry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float late;

float hash(vec2 q) {
	vec3 p = fract(q.xyx * vec3(.1031, .103, .0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float strip(float x, float gap, float aa) {
	return 1. - smoothstep(gap - aa, gap + aa, abs(fract(x) - .5));
}

// Four local horizon elevations. The near field already has cascades.
// The broad term approximates sky occlusion irrespective of sun angle.
uniform sampler2D skyline_texture : filter_linear_mipmap, repeat_disable;
uniform vec4 skyline_lighting = vec4(1., 0., 0., 0.);

vec3 horizon_exposure(vec3 skyline_p, float bias, vec3 skyline_cam, float skyline_facing) {
	vec2 skyline_q = (skyline_p.xz + vec2(4450., 9500.)) / vec2(14852., 12552.);
	vec4 skyline_h = texture(skyline_texture, skyline_q) * 255.;
	vec4 skyline_shade = smoothstep(vec4(-1.8), vec4(2.75), skyline_h - vec4(skyline_p.y + bias));
	float skyline_sky = dot(skyline_shade, vec4(.25));
	// A wall turned from the key has no beam to lose. It keeps sky and bounce.
	float beam = dot(skyline_shade, skyline_lighting) * skyline_facing;
	float skyline_falloff = smoothstep(385., 633., distance(skyline_p, skyline_cam));
	float skyline_v = 1. - .357 * skyline_sky;
	return vec3(skyline_v) * mix(vec3(1.), vec3(.355, .415, .496), beam * skyline_falloff);
}

// Residential modules. u spans a room, v runs down from the eaves.
// Account for the projected area of the opening as it drops below one pixel.
uniform sampler2D brick_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

float home_seed(vec2 q) {
	vec3 v = fract(q.xyx * vec3(.1371, .0879, .1245));
	v += dot(v, v.yzx + 31.376);
	return fract((v.x + v.y) * v.z);
}

vec3 home_finish(vec2 coord, vec2 metres, vec3 ink, vec2 key, float height, float above, float block_late,
                 vec3 skylight, out vec3 glow, out float window) {
	vec2 cell = floor(coord);
	vec2 f = fract(coord);
	vec2 dx = fwidth(coord);
	vec2 aa = clamp(.53 * dx, .003, .477);
	float detail = 1. - smoothstep(.24, .84, max(dx.x, dx.y));
	float paint = home_seed(key + vec2(18., 71.));
	float fit = home_seed(key.yx + vec2(311.8, 17.));
	float finish = home_seed(key + vec2(1.35, 53.45));
	float block_unit = home_seed(key + cell);
	float home = home_seed(key + floor(cell * vec2(.49, 1.)));
	float brick = 1. - smoothstep(.19, .467, paint);
	float block_timber = smoothstep(.776, .809, finish) * (1. - brick) * (1. - smoothstep(7., 14., height));
	float width = mix(.266, .408, fit);
	float tall = smoothstep(7., 14., height);
	float french = step(.669, home) * mix(.51, 1., tall);
	float empty = step(.909, block_unit);
	width = mix(width, .144, empty);
	float upper = .179 + .061 * finish;
	float lower = .723 + .189 * french - .15 * empty;
	float lateral = abs(f.x - .5);
	float pane = (1. - smoothstep(width - aa.x, width + aa.x, lateral)) *
	             smoothstep(upper - aa.y, upper + aa.y, f.y) *
	             (1. - smoothstep(lower - aa.y, lower + aa.y, f.y));
	float sill = (1. - smoothstep(width + .04 - aa.x, width + .04 + aa.x, lateral)) *
	             (1. - smoothstep(.024 - aa.y, .024 + aa.y, abs(f.y - lower - .021)));
	vec2 inside = vec2(lateral, abs(f.y - .5 * (upper + lower)));
	vec2 block_clear = (1. - smoothstep(vec2(width - .026, .5 * (lower - upper) - .029) - aa,
	                                    vec2(width - .026, .5 * (lower - upper) - .029) + aa, inside));
	float meeting = (1. - smoothstep(.009 - aa.x, .009 + aa.x, lateral)) * (1. - smoothstep(.022, .22, dx.x));
	float glass = block_clear.x * block_clear.y * (1. - meeting);
	float surround = max(0., pane - glass) + sill;
	float recessed = mix(.77, 1., smoothstep(upper + .004, upper + .148 + aa.y, f.y));
	float curtain = step(.69, block_unit) * (1. - smoothstep(.39 - aa.y, .39 + aa.y, f.y));
	float shade = 1. - .34 * step(.655, home) * (1. - smoothstep(.033, .106 + aa.y, f.y));
	vec3 plaster = mix(vec3(.63, .56, .46), vec3(.9, .885, .83), smoothstep(.08, .6, fit));
	plaster = mix(plaster, clamp(ink, vec3(.125), vec3(.911)), .28);
	vec3 scan = texture(brick_map, metres / vec2(1.44, 1.015)).rgb;
	vec3 wall = mix(plaster,
	                clamp(scan * vec3(2.92, 3.09, 3.16), vec3(.074, .028, .018), vec3(.58, .455, .3)) *
	                    mix(vec3(1.), vec3(1.014, 1.394, 1.568), fit),
	                brick);
	float block_panel = 1. - .184 * block_timber * smoothstep(.766, .945, fract(metres.y * 6.4)) *
	                             (1. - smoothstep(.055, .32, dx.y));
	wall *= block_panel * (.847 + .19 * home_seed(key * 2.18));
	vec3 lintel = mix(vec3(.066, .073, .068), vec3(.836, .796, .703), step(.382, finish + brick * .44));
	vec3 dark = mix(vec3(.012, .018, .022), vec3(.074, .113, .128), block_unit) * recessed;
	dark = mix(dark, vec3(.223, .203, .167), curtain);
	float solid = 1. - smoothstep(.27, .7, above);
	float meanGlass = (width * 2. - .057) * (lower - upper - .057);
	window = mix(meanGlass, glass, detail) * (1. - solid);
	vec3 colour = mix(wall, mix(dark, skylight * .39, .233), window);
	colour = mix(colour, lintel, detail * clamp(surround, 0., 1.) * .88);
	colour *= mix(.89, shade, detail);
	colour *= .672 + .328 * smoothstep(.02, .295 + aa.y, coord.y);
	colour *= .47 + .53 * smoothstep(.32, 4.82, above);
	colour = mix(colour, vec3(.127, .104, .086) * (.62 + scan * .76), solid * .71);
	glow = window *
	       (skylight * (.035 + .134 * home) + block_late * step(.87, block_unit) * vec3(.849, .483, .191));
	return colour;
}

// The datum is constant on a building, even across triangles with a vertex at
// a tile boundary. Avoid forming floor/noise keys from interpolated ULPs.
varying flat vec4 plot;
uniform sampler2D city_survey : filter_nearest, repeat_disable;

vec3 city_finish(vec3 p, vec3 r, vec3 highrise_ambient) {
	float highrise_step = 5.1;
	float t = 6.1;
	for (int i = 0; i < 18; i++) {
		vec3 q = p + r * t;
		vec2 st = (q.xz + vec2(3620., 3196.)) / 6144.;
		vec4 highrise_sample = textureLod(city_survey, st, .0);
		float forehead = highrise_sample.r * 318.75;
		if (forehead > q.y + .6 && highrise_sample.g > .073) {
			float zone = hash(vec2(highrise_sample.b, forehead));
			vec3 tile = mix(vec3(.14, .177, .196), vec3(.365, .34, .293), zone);
			vec3 ceiling =
			    mix(vec3(.021, .031, .025), vec3(.082, .13, .153), .5 * highrise_sample.g + .24 * zone);
			float b = dot(q.xz, vec2(.502, .314));
			float pane = strip(q.y * .283, .389, .067) * (.69 + .31 * strip(b, .466, .067));
			vec3 result = mix(tile, ceiling, pane) * (.377 + .554 * highrise_sample.a + .23 * zone);
			result = mix(result, highrise_ambient * .657, .037 + .826 * smoothstep(87., 942., t));
			return mix(highrise_ambient, result, smoothstep(.21, 3., forehead - q.y));
		}
		if (q.y > 329. || q.y < -2.)
			break;
		t += highrise_step;
		highrise_step *= 1.23;
	}
	return highrise_ambient;
}

void tower_finish(vec3 w, vec3 N, vec4 lot, vec3 cam, vec3 pigment, inout vec3 base, inout vec3 light,
                  inout float gloss, inout float metal, inout vec4 lean) {
	vec2 q = lot.xy;
	float extent = lot.w - lot.z;
	vec2 key = floor(q * .834 + .5);
	float form = hash(key + 12.987);
	float screen = hash(key.yx + vec2(761.38, -312.49));
	float tone = hash(key * .572 + vec2(-34.91, 15.783));
	float altitude = clamp((w.y - lot.z) / max(extent, .01), .0, 1.);
	bool hotel = extent < 84. && (screen < .46 || q.y > 2110.);
	bool basalt = form < .237;
	bool balcony = (form > .663 || (hotel && screen > .49));
	bool solid = (!balcony && !basalt && form > .378);
	bool silver = screen > .673;
	bool fin = (!hotel && tone < .331);
	// South edge of the Cockle basin. Individual blocks keep their actual
	// street headings, floor datums and changes of width at roof level.
	if (distance(q, vec2(-1085.86, 1863.68)) < 6.) {
		basalt = false;
		solid = true;
		hotel = true;
		balcony = false;
		fin = false;
		screen = .642;
		tone = .751;
	}
	if (distance(q, vec2(-832.9, 1977.86)) < 9. || distance(q, vec2(-873.04, 2118.93)) < 9.) {
		basalt = true;
		solid = false;
		balcony = false;
		fin = true;
		tone = .237;
		form = .114;
	}
	if (distance(q, vec2(-795., 2222.)) < 26. || distance(q, vec2(-1146., 2348.)) < 40. ||
	    distance(q, vec2(-1247., 2456.)) < 45.) {
		basalt = false;
		solid = false;
		balcony = true;
		fin = false;
		form = .242;
	}
	if (distance(q, vec2(-1122.5, 2591.2)) < 33.) {
		basalt = false;
		solid = false;
		balcony = false;
		fin = false;
		tone = .191;
		screen = .179;
	}
	float stepFloor = hotel ? 3.354 : (balcony ? 3.088 : 3.823);
	float levels = max(1., floor(extent / stepFloor + .5));
	float pitch = extent / levels;
	vec3 v = normalize(cam - w);
	vec3 T = normalize(vec3(N.z, .0, -N.x));
	float tangent = dot(w.xz - q, T.xz);
	float facing = clamp(dot(N, v), .022, 1.);
	float span = (hotel ? 2.379 : (balcony ? 2.11 : 1.584)) * (.959 + .147 * screen);
	float height = lot.w - w.y;
	vec2 bay = vec2(tangent / span + .5, height / pitch);
	vec2 fw = clamp(fwidth(bay) * .527, vec2(.004), vec2(2.));
	float detail = 1. - smoothstep(.161, .956, max(fw.x, fw.y));
	vec2 cell = floor(bay);
	vec2 fraction = fract(bay);
	vec2 widths = min(fw, vec2(.456));
	float column = hash(vec2(cell.x, key.x));
	float floorBand = hash(vec2(key.y, cell.y));
	float tenant = hash(floor((bay + vec2(.42, 1.)) / vec2(3.7, 1.)) + key);
	float single = hash(cell + key.yx);
	vec2 iris = vec2(dot(T, v) * .249, -v.y * .146) / max(.268, facing);
	vec2 f2 = fraction - iris;
	float recess = smoothstep(.014, .163 + widths.x, min(f2.x, 1. - f2.x)) *
	               smoothstep(.02, .176 + widths.y, min(f2.y, 1. - f2.y));
	float shade = .632 + .268 * fraction.y + .086 * column;
	float head = hotel ? .313 : (solid ? .305 : .461);
	float pier = hotel ? .388 : (solid ? .372 : .47);
	float glazing = strip(bay.y, head, widths.y) * strip(bay.x, pier, widths.x);
	float upper = strip(bay.y + .177, .041, widths.y);
	float rails = strip(bay.x * .333 + .5, .026, widths.x * .333);
	float stripes = strip(bay.y + .499, balcony ? .092 : .043, widths.y);
	float dividers =
	    strip(bay.x * (hotel ? .5 : .166667) + .5, hotel ? .054 : .013, widths.x * (hotel ? .5 : .166667));
	float bright = step(.591, tenant) * (1. - smoothstep(.17, .176 + .344 * single + widths.y, fraction.y));
	float curtain = step(.78, column) * step(.41, tenant) * (1. - smoothstep(.31, .696, fraction.x));
	float occupied = step(.921, single) * step(.24, floorBand);
	float full = 1. - smoothstep(.3, .833, fw.x + fw.y * .3);
	float stone = hash(key + 91.);
	// Bronze and gold-tinted curtain wall of the seventies and eighties.
	bool highrise_bronze = !basalt && stone > .74 && !(distance(q, vec2(-1085.86, 1863.68)) < 6.);
	vec3 grey = mix(vec3(.34, .365, .39), vec3(.62, .585, .51), tone);
	vec3 bone = mix(vec3(.66, .575, .455), vec3(.86, .85, .8), smoothstep(.1, .7, tone));
	vec3 aluminium = mix(vec3(.063, .079, .089), vec3(.229, .232, .212), form);
	vec3 frame = mix(aluminium, grey, float(silver));
	if (basalt)
		frame *= .527;
	if (hotel || solid)
		frame = mix(grey, bone, smoothstep(.18, .55, stone));
	if (hotel && tone < .256)
		frame = vec3(.434, .274, .179);
	if (fin)
		frame = mix(frame, bone, .316);
	frame *= .927 + .075 * screen + .048 * column;
	float shadow = mix(.639, 1., smoothstep(.007, .23 + widths.y, fraction.y));
	frame *= mix(.932, shadow, .72 * full);
	vec3 pane = mix(vec3(.008, .022, .036), vec3(.038, .061, .069), tone);
	vec3 highrise_inside = mix(vec3(.027, .036, .042), vec3(.112, .085, .054), tenant);
	if (highrise_bronze)
		pane = pane.bgr * vec3(1.5, 1., .7);
	pane +=
	    detail * (.227 * highrise_inside * recess + (.87 * bright + .462 * curtain) * vec3(.091, .094, .089));
	pane *= mix(.881, shade * (.577 + .532 * tenant + .253 * floorBand + .124 * single), full);
	// Each unitised panel sits a fraction of a degree out of plane, and
	// tenancies bow together. The reflected horizon breaks at every joint.
	vec3 highrise_lean = (T * (.034 * (single - .5) + .021 * (tenant - .5)) +
	                      vec3(.0, .026 * (hash(cell * 1.37 + key) - .5) + .03 * (tenant - .5), .0)) *
	                     full;
	vec3 R = reflect(-v, normalize(N + highrise_lean));
	vec2 skyUV = vec2(.595 + (atan(R.z, R.x) + 2.36) * .159155,
	                  .5 - asin(clamp(abs(R.y) + .034 + .004 * floorBand, .005, .99)) * .31831);
	vec3 horizon = min(textureLod(skyline, skyUV, .0).rgb, vec3(2.65));
	vec3 env = city_finish(w + N * 3.68, R, horizon);
	float side = pow(1. - facing, 3.);
	float airy = smoothstep(.114, .941, altitude);
	vec3 stain = mix(vec3(.427, .664, .837), vec3(.852, .881, .831), tone);
	if (basalt)
		stain *= vec3(.628, .789, .934);
	if (highrise_bronze)
		stain = mix(vec3(.93, .69, .43), vec3(1.02, .86, .62), tone);
	if (!balcony && !hotel && !solid && form < .367)
		stain *= vec3(.671, 1.031, 1.09);
	vec3 glint = env * stain * (.127 + .338 * side) * (.891 + .184 * single) * (.383 + .617 * airy);
	glint += vec3(.014, .023, .032) * airy;
	if (solid || hotel)
		glint *= .591;
	float mask = mix(solid ? head * pier * 4. : .281 + head * pier * 2., glazing, full);
	if (balcony) {
		// Recessed sliding doors, intermittent projecting balconies and soffits.
		float highrise_span = step(.31, hash(floor(vec2(bay.x * .184, screen * 2.226))));
		float highrise_level = smoothstep(1.7, 4.7, height);
		float highrise_beam = strip(bay.x * .238 + .5, .034, widths.x * .238);
		float highrise_band = strip(bay.y + .499, .079, widths.y);
		float depth = highrise_span * highrise_level;
		glint *= 1. - .421 * depth;
		pane *= 1. - .285 * depth;
		frame = mix(frame, mix(grey, bone, screen), depth);
		float balustrade = strip(bay.y - .251, .142, widths.y);
		float highrise_rim = strip(bay.y - .143, .014, widths.y);
		pane += depth * balustrade * vec3(.033, .053, .058);
		mask = mix(mask, max(.0, 1. - max(max(highrise_beam, highrise_band), .619 * highrise_rim)), depth);
		mask = mix(mask, .828, 1. - full);
	}
	float louvre =
	    step(.513, screen) * step(.778, fract((cell.y + 2.) * .056)) * step(.87, fract(cell.y * .317));
	louvre = max(louvre, step(height, .65 + .861 * tone));
	louvre *= smoothstep(5., 7., w.y - lot.z);
	if (fin) {
		mask *= 1. - .561 * rails;
		frame *= 1. - .36 * (1. - rails);
	}
	if (!balcony) {
		mask *= 1. - .736 * dividers;
	}
	float hot = mix(.88, 1.04, smoothstep(.117, .817, altitude));
	vec3 structure = mix(frame, pane, mask) * hot;
	vec3 lamp = glint * mask * (.581 + .47 * hot);
	lamp += vec3(.453, .263, .136) * (.009 + .621 * late) * occupied * full * mask;
	vec3 mechanical = mix(vec3(.056, .066, .069), vec3(.249, .238, .22), tone);
	structure =
	    mix(structure, mechanical * (.713 + .228 * strip(height * 2.13, .316, clamp(fw.y * 5., .013, .441))),
	        louvre * .854);
	lamp *= 1. - .833 * louvre;
	float foot = smoothstep(1., 13., w.y - lot.z);
	float amount = mix(.28, .944, foot);
	base = mix(base, structure, amount);
	light = mix(light, lamp, amount);
	metal = mix(metal, .063 + mask * .193, amount);
	lean = mix(lean, vec4(highrise_lean, mask * full), amount);
	gloss = mix(gloss, .696 - mask * .476, amount);
}

#include "res://shaders/include/residential.gdshaderinc"

void vertex() {
	world = VERTEX;
	plot = vec4(UV, UV2);
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	// The sails have their own smooth normals. Keep the concrete lips,
	// glazing, recesses and paving planar even where they touch the shells.
	bool shell = opera && COLOR.b > .975 && COLOR.r < .911 && COLOR.g > .896;
	if (shell) {
		vec3 tile_glaze = normalize(NORMAL);
		if (dot(tile_glaze, n) < .0)
			tile_glaze = -tile_glaze;
		n = normalize(mix(n, tile_glaze, smoothstep(.22, .74, dot(tile_glaze, n)) * .96));
	}
	NORMAL = n;
	vec3 wn = mat3(INV_VIEW_MATRIX) * n;
	vec3 c = COLOR.rgb;
	float rough = .77;
	float metallic = .0;
	vec3 add = vec3(0.);
	vec4 wall_lean = vec4(0.);
	bool wall_tall = false;
	float u = abs(wn.x) > abs(wn.z) ? world.z : world.x;
	vec2 wall = vec2(u, -world.y);
	// Integrate subpixel fenestration for the far side of the eastern bays.
	float eastern = smoothstep(1780., 2870., world.x) * smoothstep(-1680., -420., world.z);
	float fade = smoothstep(600., 1520., length(CAMERA_POSITION_WORLD.xz - world.xz)) * eastern;
	// A narrow lens still resolves office floors on the distant shore.
	float resolved = smoothstep(.51, 1.92, fwidth(world.y));
	float blend = facades && abs(wn.y) < .29 ? smoothstep(.67, .99, fade) * resolved : 0.;
	vec3 integrated = vec3(0.);
	if (blend > 0.) {
		float coast_style = hash(floor(c.rg * 248.));
		vec3 coast_panes = mix(vec3(.031, .048, .063), vec3(.092, .125, .14), coast_style);
		integrated = mix(c, coast_panes, .47);
	}
	bool residential = facades && abs(wn.y) < .25 && plot.w > 3.7 && plot.x > -1426. && plot.x < 1497. &&
	                   plot.y > -1592. && plot.y < -705.;
	if (residential) {
		shade_house(world, normalize(wn), plot, CAMERA_POSITION_WORLD, COLOR.rgb, c, add, rough, metallic);
	} else if (blend >= 1.) {
		c = integrated;
		rough = .67;
	} else if (maritime > 0) {
		vec2 paneluv = vec2(dot(world.xz + vec2(1432., -1373.), vec2(.727, -.687)), world.y);
		vec2 steeluv = maritime == 1 ? paneluv * vec2(.24, 1.22) : wall * vec2(.88, .61);
		vec2 aa = clamp(fwidth(steeluv) * .55, .003, .48);
		float plates = strip(steeluv.x, .495, aa.x) * strip(steeluv.y, .49, aa.y);
		float weather = texture(masonry, wall * .33).r;
		float seam = hash(floor(steeluv));
		float roughgrain = texture(masonry, vec2(steeluv.x * .45, world.y * .035)).g;
		if (maritime >= 5) {
			bool hall = maritime == 5;
			vec2 rel = world.xz + (hall ? vec2(1497., -1847.) : vec2(1541., -1772.));
			vec2 loc = vec2(dot(rel, vec2(.88233, -.47063)), dot(rel, vec2(.47063, .88233)));
			vec2 grid = hall ? vec2(loc.y / 1.5, (world.y - 11.) / 3.625)
			                 : vec2((abs(loc.y) > 16.5 ? loc.x : loc.y) / 1.93, (world.y - 15.) / 3.34);
			vec2 id = floor(grid);
			vec2 filt = clamp(.5 * fwidth(grid), .004, .48);
			float glass = strip(grid.x, .474, filt.x) * strip(grid.y, .456, filt.y);
			float tone = hash(id);
			vec3 ray = reflect(normalize(world - CAMERA_POSITION_WORLD),
			                   normalize(wn + vec3(.006 * tone, .012 * (tone - .45), 0.)));
			vec2 dusk_uv = vec2(.595 + (atan(ray.z, ray.x) - mix(-2.36, -.35, late)) * .159155,
			                    .5 - asin(clamp(abs(ray.y), 0., .999)) * .31831);
			vec3 dusk_sky = min(texture(skyline, dusk_uv).rgb, vec3(1.6));
			float dusk_white = smoothstep(.53, .6, tone);
			float inside = strip(grid.y - .06, .35, filt.y);
			float level = hall ? mod(floor(grid.y), 2.) : 1.;
			float ramp = abs(world.y - 15. - abs(mod(loc.y + 16., 53.) - 26.5) * .576);
			float dusk_shade = hall ? mix(.24, 1., smoothstep(.52, .94, ramp)) : .78 + .22 * dusk_white;
			c = mix(vec3(.025, .033, .039), vec3(.02, .064, .098) * dusk_shade, glass);
			add = (dusk_sky * vec3(.129, .212, .25) * (.49 + .41 * tone + .33 * ray.y) +
			       vec3(.065, .076, .076) * dusk_white * inside) *
			      glass * dusk_shade;
			add += late * glass * inside * dusk_shade * vec3(1., .57, .23) *
			       (hall ? (.21 + .43 * tone) * (.3 + .7 * level) : step(.78, hash(id + 5.)));
			rough = .19 + .08 * tone;
			metallic = .37;
		} else if (maritime == 4) {
			vec2 local = vec2(dot(world.xz - vec2(-1257., 1857.), vec2(.88233, -.47063)), world.y - 10.);
			vec2 grid = local / vec2(1.57, 3.19);
			vec2 filt = clamp(.52 * fwidth(grid), .002, .49);
			vec2 id = floor(grid);
			float blind = hash(id);
			float frame = strip(grid.x, .463, filt.x) * strip(grid.y, .452, filt.y);
			float sill = strip(grid.y - .097, .348, filt.y);
			vec3 dir = normalize(world - CAMERA_POSITION_WORLD);
			vec3 refl = reflect(dir, normalize(wn + vec3((blind - .5) * .028, .013 * (seam - .5), 0.)));
			vec2 suv = vec2(.595 + (atan(refl.z, refl.x) - mix(-2.36, -.35, late)) * .159155,
			                .5 - asin(clamp(abs(refl.y), 0., .999)) * .31831);
			vec3 env = min(texture(skyline, suv).rgb, vec3(1.6));
			float clear = smoothstep(8., 16., local.y + local.x * .13);
			float pane = mix(.25, .62 + blind * .33, clear);
			float drape = step(.61, blind) * strip(grid.x + hash(id + 1.) * .11, .33, filt.x) * sill * clear;
			c = mix(vec3(.018, .036, .042), vec3(.026, .11, .143) * pane + vec3(.073, .095, .106) * drape,
			        frame);
			add = frame * (env * vec3(.056, .158, .204) * pane * (.56 + .43 * sill) +
			               late * vec3(.91, .48, .19) * sill * step(.71, hash(id + 17.)) * clear);
			rough = .17 + .1 * blind;
			metallic = .36;
		} else if (maritime == 1) {
			float tide = smoothstep(.3, 1.5, world.y + roughgrain * .49);
			float dirt = smoothstep(.22, .64, roughgrain) * smoothstep(.63, 1., weather);
			c *= mix(vec3(.31, .38, .29), vec3(.87 + .17 * plates), tide) *
			     (.82 + .42 * weather + .094 * seam);
			c = mix(c, c * vec3(1.16, .65, .36), dirt * .54);
			c *= .75 + .25 * smoothstep(0., .55, abs(world.y - 4.86));
			rough = .4 + .29 * tide;
			metallic = .21;
		} else if (maritime == 2) {
			bool glazing = c.b > c.r * 2. && c.r < .052 && abs(wn.y) < .2;
			if (glazing) {
				vec3 r = reflect(normalize(world - CAMERA_POSITION_WORLD), wn);
				vec2 st = vec2(.595 + (atan(r.z, r.x) - mix(-2.36, -.35, late)) * .159155,
				               .5 - asin(clamp(abs(r.y), 0., .999)) * .31831);
				float panes = strip(steeluv.x, .469, aa.x) * strip(steeluv.y, .475, aa.y);
				float shade = step(.69, hash(floor(steeluv * .43)));
				c *= .195 + .48 * panes;
				add = min(texture(skyline, st).rgb, vec3(1.7)) * vec3(.098, .151, .196) * panes *
				      (.46 + .68 * seam);
				add += vec3(.63, .32, .09) * late * panes * shade;
				metallic = .36;
				rough = .23;
			} else {
				c *= (.91 + .09 * plates) * (.86 + .29 * weather);
				rough = .47;
				metallic = .12;
				if (world.y < 5. && world.y > 2.)
					add += late * vec3(.12, .044, .01);
			}
		} else {
			rough = .61;
			c *= .84 + .57 * weather;
			c *= mix(vec3(.29, .38, .31), vec3(1.), smoothstep(.14, 1.68, world.y + weather * .68));
			if (c.r > .78 && c.g > .59 && c.b < .54 && world.y > 13.9)
				add = vec3(5., 2.6, .85) * late;
		}
	} else if (timber) {
		vec2 rel = world.xz - vec2(-1578., 1055.);
		vec2 uv = vec2(dot(rel, vec2(.95938, .28212)), dot(rel, vec2(-.28212, .95938)));
		if (c.r > c.b * 1.19) {
			vec2 wood = abs(wn.y) > .65 ? uv : vec2(uv.x + uv.y, world.y);
			vec2 board = wood * vec2(.25, 5.78);
			if (abs(wn.y) < .6 && c.r < .14)
				board = wood.yx * vec2(.33, 4.2);
			board.x += hash(vec2(floor(board.y), 19.));
			vec2 aa = min(fwidth(board) * .47, vec2(.46));
			float lip = strip(board.y, .479, aa.y) * strip(board.x, .496, aa.x);
			float grain = sin(board.y * 36. + sin(board.x * 12. + board.y * 7.));
			float detail = 1. - smoothstep(.16, .53, aa.y);
			c *= .77 + .32 * hash(floor(board)) * detail + .115 * (1. - detail);
			c *= 1. - detail * (.72 * (1. - lip) + .081 * grain);
			c *= mix(vec3(.27, .34, .28), vec3(1.), smoothstep(.21, 1.65, world.y));
			rough = mix(.34, .82, smoothstep(.15, 1.21, world.y));
		}
		if (c.r > .89 && c.b < .48)
			add = vec3(5., 2.9, 1.21) * late;
	} else if (yacht) {
		float rim = pow(1. - abs(dot(n, VIEW)), 2.);
		vec3 r = reflect(normalize(world - CAMERA_POSITION_WORLD), wn);
		vec2 suv = vec2(.595 + (atan(r.z, r.x) - mix(-2.36, -.35, late)) * .159155,
		                .5 - asin(clamp(abs(r.y), 0., .999)) * .31831);
		vec3 sky = min(texture(skyline, suv).rgb, vec3(1.6));
		bool screen = c.b > 1.64 * c.r && c.r < .041 && world.y > 1.4;
		add = sky * (screen ? vec3(.13, .22, .27) : vec3(.042)) * (.53 + rim);
		c *= .59 + .41 * smoothstep(.0, 1.05, world.y);
		rough = screen ? .15 : .29;
		metallic = screen ? .36 : .11;
	} else if (bayside && c.b > c.r * 1.55 && c.r < .1 && abs(wn.y) < .22) {
		vec3 reflected = reflect(normalize(world - CAMERA_POSITION_WORLD), wn);
		vec2 skyuv = vec2(.595 + (atan(reflected.z, reflected.x) - mix(-2.36, -.35, late)) * .159155,
		                  .5 - asin(clamp(abs(reflected.y), 0., .999)) * .31831);
		vec2 coord =
		    vec2(dot(world.xz, vec2(wn.z, -wn.x)) * .67, (world.y - 2.67) / (world.x < -1450. ? 3.14 : 3.55));
		float room = hash(floor(coord * vec2(.5, 1.)));
		vec2 line = clamp(fwidth(coord) * .55, .012, .42);
		float pane = strip(coord.x, .472, line.x) * strip(coord.y, .454, line.y);
		float fabric = step(.54, room) * smoothstep(.04, .1, fract(coord.y) - (.95 - room) * 1.7);
		vec3 sky = min(texture(skyline, skyuv).rgb, vec3(1.53));
		add = sky * vec3(.095, .15, .19) * pane * (1. - .71 * fabric) * (.56 + room * .63);
		add += late * vec3(.97, .49, .18) * pane * step(.71, room) * (.23 + .47 * room);
		c = mix(vec3(.047, .054, .059), c * .32 + vec3(.148, .139, .117) * fabric, pane);
		if (world.x < -1450.) {
			vec2 local = world.xz - vec2(-1578., 1055.);
			float wing = dot(local, vec2(.95938, .28212));
			vec2 axis = wing > 0. ? vec2(.96716, .25418) : vec2(.95385, .30029);
			float along = dot(local, abs(wn.x) > .7 ? vec2(-axis.y, axis.x) : axis);
			vec2 unit = vec2(along / 1.49, (world.y - 2.84) / 3.14);
			vec2 f = fract(unit);
			vec2 aa = clamp(fwidth(unit) * .61, .007, .46);
			float blind = hash(vec2(floor(unit.x * .5), floor(unit.y) + 100.));
			float occupancy = hash(vec2(floor(unit.x * .33), floor(unit.y)));
			float pane2 = strip(unit.x, .481, aa.x) * strip(unit.y, .459, aa.y);
			float curtain = smoothstep(.24, .7, blind) * smoothstep(1. - blind, 1.06 - blind, f.y);
			float edgeShade = 1. - .61 * smoothstep(.67, 1., f.y);
			float skyband = smoothstep(-.045, .35, reflected.y);
			vec3 refl = mix(vec3(.012, .065, .086), sky * vec3(.28, .43, .48), skyband);
			add = pane2 * (refl * (.36 + blind * .8) * edgeShade * (1. - .83 * curtain) +
			               late * step(.73, occupancy) * vec3(.92, .53, .22) * (.27 + .68 * blind));
			c = mix(vec3(.23, .23, .21), vec3(.009, .017, .024) + curtain * vec3(.21, .19, .16), pane2);
		}
		metallic = .22;
		rough = .27;
	} else if (bayside && world.x < -1450. && abs(wn.y) < .17 && c.r > .067 && c.r < .335 && c.b >= c.r) {
		float y = world.y * 8.;
		float falloff = 1. - smoothstep(.17, .84, fwidth(y));
		c *= .77 + .23 * falloff * sin(y * 6.283);
		metallic = .28;
		rough = .43;
	} else if (facades && abs(wn.y) < .29) {
		float style = hash(floor(c.rg * 248.));
		bool arcade =
		    world.x < -1260. && world.x > -1370. && world.z > 535. && world.z < 1160. && world.y < 44.;
		if (arcade)
			style = .72;
		bool tower = c.b > c.r * .95 && c.r < .36;
		bool glass = arcade || (tower && style > .25);
		float bays = glass ? 1.53 : mix(2.39, 4.12, style);
		vec2 uv = vec2(dot(world.xz, vec2(wn.z, -wn.x)) / bays,
		               (world.y - (arcade ? 2.6 : 0.)) / (arcade ? 3.2 : (tower ? 4.2 : 3.25)));
		vec2 aa = clamp(fwidth(uv) * .53, .004, .495);
		vec2 tile = floor(uv);
		vec2 f = fract(uv);
		float rand = hash(tile);
		float floorvar = hash(vec2(13. + style, tile.y));
		float panes = strip(uv.x, glass ? .475 : .38, aa.x) * strip(uv.y, glass ? .445 : .302, aa.y);
		float screen = strip(uv.x * 2., .468, aa.x * 1.53);
		float blind = smoothstep(.1, .35, rand) * smoothstep(.59 + rand * .35, .65 + rand * .35, f.y);
		float deck = strip(uv.y + .41, .072, aa.y);
		float band = strip(uv.x * .25 + .5, .029, aa.x * .25);
		float wall_flat = 1. - smoothstep(.1, .47, max(aa.x, aa.y));
		wall_lean.xyz = (vec3(wn.z, .0, -wn.x) * (.036 * (hash(tile + vec2(3.7, 91.)) - .5)) +
		                 vec3(.0, .032 * (rand - .5) + .02 * (floorvar - .5), .0)) *
		                wall_flat;
		vec3 ray = reflect(normalize(world - CAMERA_POSITION_WORLD), normalize(wn + wall_lean.xyz));
		float orient = mix(-2.36, -.35, late);
		vec2 suv = vec2(.595 + (atan(ray.z, ray.x) - orient) * .159155,
		                .5 - asin(clamp(abs(ray.y) + rand * .014, 0., .999)) * .31831);
		vec3 sky = min(texture(skyline, suv).rgb, vec3(2.8));
		float rim = pow(1. - abs(dot(n, VIEW)), 2.);
		vec3 tin = mix(vec3(.27, .45, .55), vec3(.53, .6, .61), style);
		vec3 glaze = mix(vec3(.009, .024, .033), vec3(.072, .101, .118), rand) * (.54 + .55 * floorvar);
		glaze += blind * .094 + vec3(.015) * screen;
		float detail = 1. - smoothstep(.12, .68, max(aa.x, aa.y));
		vec3 wallcolor = c * (.78 + .26 * style);
		if (!tower)
			wallcolor *= .66 + texture(masonry, wall * .18).rgb * 1.5;
		vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
		vec2 tangent = vec2(wn.z, -wn.x);
		vec2 shift = vec2(dot(eye.xz, tangent), eye.y) / max(.16, dot(wn, eye));
		vec2 back = f - shift * vec2(.92, .47);
		float interior = step(.0, min(back.x, back.y)) * step(max(back.x, back.y), 1.);
		float shade = step(rand, .44) * smoothstep(.0, .04, f.y - (.34 + rand));
		vec3 room = mix(vec3(.013, .023, .03), vec3(.09, .067, .043), rand) * (.52 + .61 * interior);
		glaze = mix(glaze, room + shade * vec3(.11, .095, .078), detail * .68);
		float lit = step(.83, rand) * late;
		if (arcade) {
			wallcolor = mix(vec3(.078, .059, .045), vec3(.26, .21, .17), floorvar);
			lit += (.055 + .16 * late) * step(world.y, 6.) * (.52 + rand);
			glaze *= .52;
		}
		vec3 close = mix(wallcolor, glaze, panes);
		close = mix(close, wallcolor * .74, band * .75);
		close = mix(close, mix(wallcolor * .38, vec3(.06), float(glass)), deck * .81);
		c = mix(mix(wallcolor, glaze, glass ? .78 : .38), close, detail);
		float gl = mix(glass ? .77 : .32, panes, detail);
		wall_lean.w = float(glass) * panes * wall_flat;
		add =
		    gl * (sky * tin * (.255 + .28 * rim) * (glass ? 1. : .41) * (.61 + floorvar * .33 + rand * .16) +
		          lit * vec3(1., .61, .26) * (.38 + .62 * interior));
		// Vary groups of occupied rooms, projecting shallow blind shadows inside each reveal.
		float wall_suite = hash(floor(vec2(uv.x * .29 + style * 13., uv.y + .001)));
		float reveal = smoothstep(.02, .185 + aa.y, f.y) * (1. - smoothstep(.77 - aa.y, .99, f.y));
		float blinds = step(.74, wall_suite) * smoothstep(.12, .2 + aa.y, f.y) * smoothstep(.15, .45, rand);
		float wall_mask = detail * panes * (1. - late * .84);
		float wall_floor = .68 + .33 * floorvar + .32 * wall_suite;
		vec3 wall_lamp = mix(vec3(.008, .014, .017), vec3(.184, .148, .102), blinds);
		c = mix(c, c * wall_floor * mix(.47, 1., reveal) + wall_lamp * .59, wall_mask);
		add *= 1. - wall_mask * (.32 * (1. - reveal) + .21 * blinds + .17 * (1. - wall_suite));
		vec3 wall_glazing = mix(vec3(.66, .85, 1.03), vec3(1.18, 1.036, .89), style);
		c *= mix(vec3(1.), wall_glazing, gl * .66);
		add *= mix(vec3(1.), wall_glazing, gl * .53);
		// Stronger shadows at the foot of a block and greater variation between buildings.
		float wall_bank = smoothstep(1., 18., world.y);
		float glass_type = hash(floor(COLOR.rb * 253.));
		float wall_weather = texture(masonry, vec2(wall.x * .022, wall.y * .031)).g;
		float grime = clamp(.74 + .92 * wall_weather, .72, 1.13);
		vec3 wall_stone = mix(vec3(.92, .805, .68), vec3(.79, .88, .99), glass_type);
		float wall_tower = step(.52, glass_type) * float(tower);
		float wall_mullion = strip(uv.x * .167, .482, aa.x * .167);
		float girder = strip(uv.y * .333, .451, aa.y * .333);
		float openings = detail * (1. - .82 * wall_mullion - .18 * girder);
		c *= mix(wall_stone * grime, vec3(.67, .76, .82), gl * .55);
		c *= 1. - .43 * openings * wall_tower;
		c *= .38 + .62 * wall_bank;
		add *= mix(.61 + .46 * wall_bank, 1., late);
		add *= mix(vec3(.60, .73, .81), vec3(1.07, .98, .88), glass_type);
		add *= 1. - .62 * openings * wall_tower;
		if (world.y < 8. && abs(wn.y) < .2) {
			float arches = strip(uv.x * .38, .449, aa.x * .38);
			float arcade_line = smoothstep(3.17, 3.48, world.y) * (1. - smoothstep(5., 5.84, world.y));
			float wall_arcade = arches * arcade_line * detail;
			c = mix(c, vec3(.012, .021, .027), wall_arcade);
			add += vec3(.078, .058, .032) * wall_arcade * step(.83, wall_suite);
		}
		if (world.x > -650. && world.x < -200. && world.z > 515. && world.z < 880. && tower) {
			float weathering = texture(masonry, wall * .05).g;
			float mullion = strip(uv.x * 2., .471, aa.x * 1.6);
			float floorline = strip(uv.y, .484, aa.y);
			float basin_strip = step(.42, hash(vec2(floor(uv.x * .16), style)));
			if (world.x < -460. && world.x > -545. && world.z < 621.) {
				c = mix(vec3(.023, .078, .088), vec3(.009, .034, .047), mullion * floorline);
				add = sky * vec3(.015, .079, .078) * (.87 + .23 * rand + .013 * floorvar);
				if (world.y > 151.)
					c += vec3(.07);
				metallic = .44;
			} else {
				c *= mix(vec3(.91, .87, .85), vec3(.63, .74, .83), basin_strip);
				c *= .74 + .51 * weathering;
				add *= .48 + rand * .17;
			}
		}
		if (world.x > 6400. && world.z < -5600. && world.z > -6550.) {
			float district = smoothstep(6400., 6510., world.x) * smoothstep(-6550., -6340., world.z) *
			                 (1. - smoothstep(-5840., -5600., world.z));
			float wall_balcony = strip(uv.y + .41, .099, aa.y);
			float pier_wall = strip(uv.x * .5 + .5, .068, aa.x * .5);
			vec3 render = mix(vec3(.41, .207, .126), vec3(.86, .852, .796), smoothstep(.16, .36, style));
			vec3 wall_recess = mix(glaze * .59, render, .16 + .14 * rand);
			vec3 block = mix(wall_recess, render, max(pier_wall, wall_balcony));
			c = mix(c, mix(mix(render, glaze, panes), block, step(.43, style)), district * .88);
		}
		rough = .59 - .33 * gl;
		metallic = .14 * gl;
		// Stable building scale, independent of screen position, material colour
		// and camera rotation. The texture sheet resolves down to individual bays.
		vec2 centre = UV;
		vec2 datum = UV2;
		float city_height = datum.y - datum.x;
		float city_form = hash(floor(centre * 2.13));
		vec2 city_lot = floor(centre * .572);
		float tint = hash(city_lot.yx + vec2(12.34, 73.17));
		float city_bay = hash(city_lot + 41.81);
		bool cbd = centre.y > 36. && centre.x < -162. && centre.x > -1680.;
		bool north = centre.x > 5400. && centre.y < -4860.;
		bool offices = (city_height > 39. && cbd) || city_height > 71.;
		bool quay =
		    centre.x > -824. && centre.x < -297. && centre.y > 480. && centre.y < 855. && city_height > 101.;
		bool walsh =
		    centre.x > -1255. && centre.x < -526. && centre.y < 377. && centre.y > -287. && city_height < 33.;
		int city_sheet = offices ? (city_form > .65 ? 2 : (city_form > .315 ? 0 : 3))
		                         : (city_form < .4 ? 1 : (city_form < .57 ? 3 : 4));
		if (walsh)
			city_sheet = 1;
		if (north)
			city_sheet = city_form < .28 ? 1 : (city_form > .81 ? 0 : 4);
		if (arcade)
			city_sheet = 2;
		if (city_height > 2. && !quay) {
			float module = offices ? 3.72 : 3.16;
			float city_count = max(1., floor(city_height / module + .5));
			float city_pitch = clamp(city_height / city_count, 2.82, 4.48);
			vec2 repeat = city_sheet == 0 ? vec2(14., 8.)
			                              : (city_sheet == 3 ? vec2(16., 12.)
			                                                 : (city_sheet == 4 ? vec2(8., 8.) : vec2(6.)));
			float city_span =
			    city_sheet == 0
			        ? 1.566
			        : (city_sheet == 1 ? 3.37 : (city_sheet == 4 ? 3.98 : (city_sheet == 3 ? 2.32 : 3.66)));
			city_span *= .94 + .17 * city_bay;
			vec2 city_local =
			    vec2(dot(world.xz - centre, tangent) / city_span, (datum.y - world.y) / city_pitch);
			city_local.x += floor(tint * repeat.x) + .5;
			vec2 city_uv = city_local / repeat;
			vec2 city_width = fwidth(city_local);
			float edge = clamp(.54 * city_width.y, .009, .46);
			vec4 sheet = texture(facade_layers, vec3(city_uv, float(city_sheet)));
			vec2 city_id = floor(city_local);
			float city_room = hash(city_id + city_lot);
			float city_suite = hash(floor(city_local / vec2(3., 1.)) + tint);
			float city_lamp = step(.838, city_room) * late;
			float city_close = 1. - smoothstep(.18, .79, max(city_width.x, city_width.y));
			vec3 city_cast = mix(vec3(.804, .89, .982), vec3(1.06, .964, .838), tint);
			vec3 city_glass = mix(vec3(.75, .906, 1.096), vec3(.809, .99, .93), city_form);
			float tinted = mix(.54, .984, smoothstep(.11, .64, city_bay));
			float sash =
			    city_sheet == 4 ? 1. - smoothstep(.191, .689, sheet.a) : smoothstep(.19, .89, sheet.a);
			vec3 roughcast = mix(COLOR.rgb, vec3(.511, .498, .461), .51) * city_cast;
			vec3 city_paint = roughcast;
			if (city_sheet == 1) {
				vec3 city_brick = mix(vec3(.294, .121, .071), vec3(.511, .385, .285), city_form * 2.);
				if (north && city_bay < .5)
					city_brick = vec3(.306, .122, .086);
				city_paint = mix(roughcast, city_brick,
				                 walsh ? .79 : .42 + .42 * smoothstep(.22, .88, city_room * .09 + tint));
			}
			vec3 mapped = sheet.rgb;
			vec3 city_trim = city_paint * mix(vec3(.86), vec3(1.16), city_bay);
			if (city_sheet == 0)
				city_trim = sheet.rgb * mix(vec3(.53, .59, .65), vec3(.94, .925, .88), tint);
			if (city_sheet == 1)
				city_trim = city_paint * clamp(sheet.rgb * vec3(3.68, 4.73, 5.25), vec3(.27), vec3(1.89));
			if (city_sheet == 2)
				city_trim = mix(sheet.rgb * 1.94, city_paint, .24);
			if (city_sheet == 3)
				city_trim = city_paint * clamp(sheet.rgb * vec3(6.1, 6.86, 8.), vec3(.075), vec3(1.88));
			if (city_sheet == 4) {
				float edge_deck = strip(city_local.y + .46, .067, edge);
				float cut = strip(city_local.x, .449, clamp(.47 * city_width.x, .012, .43));
				float fascia = max(edge_deck, 1. - cut);
				vec3 real = mix(sheet.rgb * 1.55, city_trim, clamp(sheet.a * 1.03 + fascia * .82, .0, 1.));
				city_trim = mix(real, city_paint, edge_deck * .69);
				sash *= 1. - .92 * fascia;
			}
			float city_reveal = smoothstep(.015, .235 + edge, fract(city_local.y));
			float city_blind = step(.74, city_suite) * (1. - smoothstep(.14, .47, fract(city_local.y)));
			float city_occupancy =
			    mix(.94, (.614 + .55 * city_room + .26 * city_suite) * (.83 + .17 * city_reveal), city_close);
			vec3 city_window =
			    clamp(mapped * vec3(.555, .61, .68), vec3(.009, .015, .017), vec3(.118, .143, .154));
			city_window = city_window * tinted * city_occupancy * city_glass +
			              city_blind * vec3(.076, .065, .06) * city_close;
			vec3 surface = mix(city_trim, city_window, sash);
			vec3 city_sky = sky * city_glass * (.092 + .14 * rim) * (.73 + .32 * city_occupancy);
			if (!offices)
				city_sky *= .66;
			vec3 city_light = sash * (city_sky * tinted + vec3(.685, .401, .162) * city_lamp);
			float first = smoothstep(.16, mix(5., 9., float(offices)), world.y - datum.x);
			float eaves = smoothstep(.02, .66, datum.y - world.y);
			surface *= mix(.545, .93, first) * (.76 + .24 * eaves);
			float physical = (city_sheet == 4 ? .934 : .861) * (.816 + .18 * city_close);
			c = mix(c, surface, physical);
			add = mix(add, city_light * (.68 + .32 * first), physical);
			rough = mix(rough, .776 - .497 * sash, physical);
			metallic = mix(metallic, .27 * sash, physical);
			bool residence = !arcade && !walsh && !cbd && !offices && city_height < 28. &&
			                 (centre.x > 588. || centre.x < -1680. || centre.y < -1138.);
			if (residence) {
				vec2 block_key = floor(centre * 1.147);
				vec2 block_bay = vec2(dot(world.xz - centre, tangent), (datum.y - world.y));
				vec2 point = block_bay / vec2(2.73 + 1.54 * city_bay, city_pitch);
				vec3 block_light;
				float block_glass;
				vec3 block_pigment = home_finish(point, block_bay, COLOR.rgb, block_key, city_height,
				                                 world.y - datum.x, late, sky, block_light, block_glass);
				float block_amount = (.861 + .099 * tint) * (1. - smoothstep(21., 28., city_height));
				c = mix(c, block_pigment, block_amount);
				add = mix(add, block_light, block_amount);
				rough = mix(rough, .778 - .51 * block_glass, block_amount);
				metallic = mix(metallic, .18 * block_glass, block_amount);
			}
		}

	} else if (hero) {
		if (abs(wn.y) < .75 && c.r > .275 && c.b < c.r * .9) {
			c *= .52 + texture(masonry, wall / (opera ? 4.6 : 6.8)).rgb * 1.54;
			c *= .63 + .37 * smoothstep(0., 6., world.y);
			if (!opera) {
				vec2 dusk_uv =
				    vec2(dot(world.xz, abs(wn.x) > .7 ? vec2(.463, -.886) : vec2(.886, .463)), world.y) /
				    vec2(1.39, .693);
				dusk_uv.x += .5 * mod(floor(dusk_uv.y), 2.);
				vec2 dusk_width = clamp(fwidth(dusk_uv) * .62, .005, .5);
				float joints = strip(dusk_uv.x, .483, dusk_width.x) * strip(dusk_uv.y, .47, dusk_width.y);
				c *= vec3(.83, .87, .92) * (.7 + .26 * joints) * (.81 + .3 * hash(floor(dusk_uv)));
				if (distance(world.xz, vec2(-428., -501.)) < 370.) {
					float granite = dot(c, vec3(.32, .57, .11));
					c = mix(c, granite * vec3(1.05, 1., .91), .84);
					c *= .72 + .23 * smoothstep(45., 64., world.y);
					c *= 1. - .12 * smoothstep(.84, .99, fract(dusk_uv.y * .25));
					add += .11 * c;
				}
			}
		} else if (opera && c.b > .64) {
			vec2 local = vec2(dot(world.xz, vec2(.958, .287)), dot(world.xz, vec2(.287, -.958)));
			float zig = abs(fract(local.x * .29) - .5) * 1.52;
			vec2 panel = vec2(local.x * 6.3, (local.y + world.y * .51 + zig) * 6.3);
			vec2 aa = clamp(fwidth(panel) * .55, .012, .49);
			float tiles = strip(panel.x, .455, aa.x) * strip(panel.y, .455, aa.y);
			float seam = strip((local.y + world.y * .51 + zig) * .46, .479, .025);
			float rib = abs(fract((local.x * .58 + local.y * .08)) - .5);
			float lip = smoothstep(.433, .49, rib) * (1. - smoothstep(.19, .45, fwidth(local.x)));
			float amber = hash(floor(vec2(local.x * .58, (local.y + world.y * .51 + zig) * .46)));
			c *= mix(vec3(.963, .934, .91), vec3(1.), amber) * (.93 + .07 * seam) * (1. - .145 * lip);
			c *= .61 + .091 * tiles;
			float rake = abs(dot(wn, normalize(CAMERA_POSITION_WORLD - world)));
			float direction = smoothstep(.03, .53, wn.y);
			rough = mix(.185, .42, amber * .57 + .37 * (1. - tiles));
			c *= vec3(1., .991, .965) * (.84 + .26 * direction);
			add += vec3(.065, .062, .054) * (1. - late * .8) * (.75 + .64 * pow(1. - rake, 3.));
		} else if (!opera) {
			metallic = .48;
			rough = .43;
			if (distance(world.xz, vec2(-428., -501.)) < 370.)
				c *= vec3(.68, .69, .76);
		} else if (c.r < .09) {
			vec3 ray = reflect(normalize(world - CAMERA_POSITION_WORLD), wn);
			vec2 suv = vec2(.595 + (atan(ray.z, ray.x) - mix(-2.36, -.35, late)) * .159155,
			                .5 - asin(clamp(abs(ray.y), 0., .999)) * .31831);
			vec3 sky = min(texture(skyline, suv).rgb, vec3(2.));
			rough = .195;
			metallic = .18;
			add = sky * vec3(.21, .175, .137) * (.41 + 1.8 * c.g) + vec3(.15, .065, .021) * late;
			c *= vec3(.82, .685, .58);
			if (c.g <= c.r * 2. && world.y > 17.) {
				float wall_span = dot(world.xz, vec2(.958, .287));
				float wall_fin = strip(wall_span * .53, .46, clamp(fwidth(wall_span) * .33, .014, .48));
				float rail = strip(world.y * .45, .478, clamp(fwidth(world.y) * .29, .006, .49));
				float sheen = .56 + .31 * smoothstep(18., 38., world.y) + .13 * wall_fin;
				c = mix(vec3(.059, .048, .038), c, wall_fin * rail);
				add *= sheen * mix(.28, 1., wall_fin * rail) * vec3(.84, .91, 1.);
			}
			if (c.g > c.r * 2.0) {
				// Warm shuttered reveals between shell edges. Occlusion under upper ribs.
				float reveal_city = 1. - smoothstep(21., 55., world.y);
				float aperture = .65 + .35 * abs(dot(wn, normalize(world - CAMERA_POSITION_WORLD)));
				float city_join = strip(world.y * 1.04, .46, clamp(fwidth(world.y) * .7, .001, .49));
				c = mix(vec3(.066, .057, .052), vec3(.315, .299, .276), smoothstep(.10, .64, abs(wn.y))) *
				    (.91 + .09 * city_join) * aperture;
				add = sky * vec3(.047, .044, .043) * (.46 + .49 * reveal_city) * aperture;
				rough = .59;
				metallic = .04;
			}
		}
	}
	if (facades) {
		c = mix(c, integrated, blend);
		rough = mix(rough, .67, blend);
		metallic *= 1. - blend;
		add *= 1. - blend;
		vec3 coast_tint = mix(vec3(.45, .56, .63), vec3(.63, .74, .84), smoothstep(.3, .86, abs(wn.y)));
		c *= mix(vec3(1.), coast_tint, fade);
		add *= 1. - .42 * fade;
	}
	if (facades && world.z < -960. && world.x < 2200.) {
		float north_wall = smoothstep(590., 1430., distance(CAMERA_POSITION_WORLD, world)) *
		                   smoothstep(960., 1420., -world.z);
		float wall_grain = hash(floor(COLOR.rg * 253.));
		float storey = .5 + .5 * cos(world.y * 1.92);
		float glass_wall = smoothstep(32., 69., world.y);
		vec3 face = mix(vec3(.53, .63, .72), vec3(1.06, 1.03, 1.02), wall_grain);
		c *= mix(vec3(1.), face * (.68 + .37 * storey), north_wall);
		add += north_wall * max(wn.x, 0.) * (.01 + .06 * wall_grain) * vec3(.73, .84, 1.) * glass_wall;
		add *= 1. - .31 * north_wall;
	}
	// Integrate distant facade reflectance at building scale.
	if (facades) {
		float distant = smoothstep(1150., 2300., distance(CAMERA_POSITION_WORLD, world));
		float city_group = hash(floor(COLOR.rb * 251.));
		float city_high = smoothstep(18., 60., world.y);
		float city_silver = smoothstep(.51, .96, city_group) * city_high;
		// Precast, bronze and dark curtain wall survive as separate masses
		// across the harbour. The far skyline is not one blue-grey.
		float city_class = hash(floor(COLOR.rb * 251.) + vec2(7.3, 41.9));
		vec3 city_mass =
		    city_class < .3
		        ? vec3(1.3, 1.19, 1.01)
		        : (city_class < .44 ? vec3(.82, .63, .47)
		                            : (city_class < .62 ? vec3(.5, .53, .58) : vec3(.8, .8, .81)));
		vec3 city_stone = mix(city_mass, vec3(1.52, 1.45, 1.39), city_silver);
		c *= mix(vec3(1.), city_stone, distant);
		if (abs(wn.y) < .3) {
			float mid = smoothstep(700., 1500., distance(CAMERA_POSITION_WORLD, world)) * (1. - city_silver);
			float city_tone = dot(c, vec3(.3, .55, .15));
			if (city_class < .3) {
				c = mix(c, vec3(.78, .73, .63) * clamp(.45 + city_tone * 3.4, .5, 1.1), .62 * mid);
				add *= 1. - .55 * mid * (1. - late);
			} else if (city_class < .44) {
				c = mix(c, c * vec3(1.15, .84, .6) + vec3(.035, .02, .008), mid);
				add *= mix(vec3(1.), vec3(1.12, .86, .6), mid * (1. - late));
			} else if (city_class < .62) {
				c *= 1. - .3 * mid;
				add *= 1. - .2 * mid * (1. - late);
			}
		}
		float toward = max(.0, dot(normalize(wn.xz + vec2(.0001)), normalize(sun_radiance.xz + vec2(.0001))));
		add += vec3(.15, .14, .135) * distant * city_silver * mix(max(wn.x, .0), toward, 1. - late);
	}
	if (facades && !residential && world.x > 100. && world.x < 1040. && world.z < -395. && world.z > -1480.) {
		float units = hash(floor(COLOR.rb * 220.));
		vec3 terracotta = mix(vec3(.55, .32, .29), vec3(.88, .83, .79), smoothstep(.24, .62, units));
		c *= terracotta;
		float flybridge_floor = strip(world.y * .31, .103, clamp(fwidth(world.y) * .2, .03, .48));
		if (abs(wn.y) < .2)
			c = mix(c, vec3(.46, .4, .34), flybridge_floor * .48);
		add *= .68;
	}
	if (facades && world.z > 535. && world.z < 845. && world.x > -665. && world.x < -304. &&
	    abs(wn.y) < .27 && world.y > 28.) {
		// Dark recessed glass with silver perimeter fins on the western CBD crest.
		bool spire = world.x > -652. && world.x < -579. && world.z > 597. && world.z < 641. && world.y > 71.;
		bool civic = world.x > -392. && world.x < -334. && world.z > 775. && world.z < 831.;
		if (spire || civic) {
			vec2 flybridge_unit = vec2(dot(world.xz, normalize(vec2(wn.z, -wn.x))) * .253, world.y * .264);
			vec2 flybridge_aa = clamp(fwidth(flybridge_unit) * .64, .008, .5);
			float flybridge_fin = strip(flybridge_unit.x, .062, flybridge_aa.x);
			float flybridge_slab = strip(flybridge_unit.y, .061, flybridge_aa.y);
			float flybridge_edge =
			    spire ? smoothstep(26., 33., abs(world.x + 615.)) : smoothstep(23., 28., abs(world.z - 803.));
			vec3 col = spire ? vec3(.022, .029, .048) : vec3(.037, .043, .045);
			float flybridge_trim =
			    clamp(.38 * flybridge_fin + .29 * flybridge_slab + .84 * flybridge_edge, 0., 1.);
			c = mix(col, vec3(.45, .49, .51), flybridge_trim);
			add = add * .31 + vec3(.014, .018, .025) * (.45 + max(wn.x, .0));
			metallic = .39;
			rough = .32;
		}
	}
	// The two wings meet at different angles. Recesses, rails and
	// glazing are geometry rather than horizontal bands in world space.
	if (opera) {
		float facade_h = world.y;
		float facade_slab = 1. - smoothstep(17., 22., facade_h);
		if (COLOR.b > .64 && facade_h > 10.) {
			float facade_rake = abs(dot(wn, normalize(CAMERA_POSITION_WORLD - world)));
			float fan = smoothstep(.15, .66, abs(wn.y));
			c *= vec3(.97, .998, 1.069) * (.715 + .257 * fan + .086 * facade_rake);
			add *= .555 + .269 * facade_rake;
			if (shell) {
				vec2 tile_plane = vec2(dot(world.xz, vec2(.933, .36)), dot(world.xz, vec2(-.36, .933)));
				vec2 tile_xy =
				    vec2(tile_plane.x * .913 + world.y * .407, tile_plane.y * .756 + world.y * .569);
				float tile_peak = abs(fract(tile_plane.x / 3.47) - .5) * 1.74;
				vec2 field = (tile_xy + vec2(.0, tile_peak)) / vec2(.145, .142);
				vec2 tile_aa = clamp(fwidth(field) * .69, .012, 1.);
				float join = strip(field.x, .475, tile_aa.x) * strip(field.y, .47, tile_aa.y);
				float tile_rough = hash(floor(field / vec2(12., 5.)));
				float far = smoothstep(.28, 1.92, length(tile_aa));
				float tile_finish = mix(.913 + .073 * join + .024 * tile_rough, 1., far);
				float low = .625 + .375 * smoothstep(10.65, 31.4, facade_h);
				c = vec3(.754, .750, .738) * tile_finish * low;
				add = vec3(.066, .072, .081) * low * (1. - late * .7);
				rough = mix(.183, .344, mix(tile_rough, .525, far));
				metallic = .026;
			}
		} else if (COLOR.g > COLOR.r * 2.29 && COLOR.r < .045 && facade_h > 12.) {
			vec2 flow = world.xz - vec2(0., 13.);
			float ribs = dot(flow, vec2(.977, .221)) * 2.83;
			float rib_gap = strip(ribs, .317, clamp(fwidth(ribs) * .514, .008, .47));
			c = vec3(.0023, .034, .017) * (.33 + 1.17 * rib_gap);
			add *= vec3(.14, .29, .22);
			metallic = .22;
			rough = .373;
		} else if (COLOR.r > .237 && COLOR.b < COLOR.r * .95) {
			vec3 local_facade = world - vec3(-65.93, .0, -64.09);
			vec2 plane =
			    vec2(dot(local_facade.xz, vec2(.97365, .228)), dot(local_facade.xz, vec2(-.228, .97365)));
			vec2 facade_uv = abs(wn.y) > .54 ? plane : vec2(dot(world.xz, vec2(wn.z, -wn.x)), facade_h);
			facade_uv /= vec2(1.344, 1.23);
			vec2 facade_w = clamp(fwidth(facade_uv) * .56, .018, .5);
			float facade_seam = strip(facade_uv.x, .482, facade_w.x) * strip(facade_uv.y, .48, facade_w.y);
			float patina = hash(floor(facade_uv));
			c *= vec3(.718, .795, .878) * (.928 + .125 * patina) * (.787 + .213 * facade_seam);
			c *= .706 + .294 * smoothstep(.65, 2.12, facade_h);
			c *= mix(.553, 1., smoothstep(4.12, 11.56, facade_h));
			add += .023 * c;
		} else if (COLOR.r < .075) {
			c *= vec3(.655, .583, .51);
			add *= mix(vec3(.745, .65, .599), vec3(.309, .344, .37), facade_slab);
		}
	}
	// Address-level materials in Circular Quay and Barangaroo. UV is the
	// centroid of the mapped component, not the projected screen position.
	if (facades && abs(wn.y) < .48 && UV.x < -401. && UV.x > -1400. && UV.y > 260. && UV.y < 755.) {
		vec2 wall_lot = UV;
		float wall_h = world.y;
		float wall_roof = UV2.y - world.y;
		bool gate = distance(wall_lot, vec2(-515.8, 580.8)) < 1.;
		bool sales = distance(wall_lot, vec2(-615.1, 620.)) < 1.;
		bool crown = distance(wall_lot, vec2(-1320.8, 583.3)) < 2.;
		vec2 wall_cell = vec2(dot(world.xz - UV, vec2(wn.z, -wn.x)), wall_h);
		vec2 pane_wall = wall_cell / vec2(1.424, gate ? 3.39 : 4.44);
		vec2 wall_aa = clamp(fwidth(pane_wall) * .63, .005, .55);
		float pane_id = hash(floor(pane_wall));
		float suite_wall = hash(floor(pane_wall / vec2(3., 1.)));
		float wall_bar = strip(pane_wall.x + .5, .022, wall_aa.x);
		float wall_band = strip(pane_wall.y + .5, .031, wall_aa.y);
		float wall_blind = smoothstep(.71, .986, suite_wall) * strip(pane_wall.y, .322, wall_aa.y);
		float sun = smoothstep(.31, .46, abs(wn.y));
		float high = smoothstep(17., 185., world.y);
		float spec = pow(max(0., 1. - abs(dot(normalize(CAMERA_POSITION_WORLD - world), wn))), 3.);
		float lamp_wall = late * step(.811, suite_wall) * (.59 + .41 * pane_id);
		if (gate) {
			float pin = min(distance(world.xz, vec2(-525.7, 543.6)), distance(world.xz, vec2(-501.1, 575.6)));
			float wall_frame = 1. - smoothstep(1.41, 1.79, pin);
			float wall_silver = max(1. - smoothstep(1.92, 2.53, wall_roof), wall_frame * step(.72, pin));
			float wall_tint = mix(.34, 1., smoothstep(.23, .74, abs(wn.z)));
			vec3 wall_glass = mix(vec3(.018, .092, .104), vec3(.013, .043, .071), high);
			c = wall_glass * wall_tint * (.76 + .065 * pane_id + .123 * suite_wall + .16 * wall_blind);
			c *= 1. - .43 * wall_frame - .24 * wall_bar - .18 * wall_band;
			c = mix(c, vec3(.396, .373, .347), wall_silver * .83);
			add = (vec3(.006, .008, .012) + vec3(.009, .013, .016) * wall_blind +
			       vec3(.018, .021, .028) * spec) *
			      wall_tint;
			add += vec3(.78, .462, .174) * lamp_wall;
			rough = .318;
			metallic = .16;
		} else if (sales) {
			float vertical = (wall_h - 12.5) / 263.;
			// Faceted glass skin, white curved diagonal seams and a dark top lantern.
			float wall_north = world.x + .102 * (world.z - 600.);
			float wall_along = clamp((wall_north + 627.) / 47.6, 0., 1.);
			float wall_seam = abs(wall_along - (.06 + .065 * vertical + .17 * vertical * vertical));
			float secondary_seam = abs(wall_along - (.687 + .113 * vertical + .112 * vertical * vertical));
			float curve = min(wall_seam, secondary_seam) * 47.6;
			float wall_rib =
			    (1. - smoothstep(.285, .503 + min(.85, fwidth(wall_north)), curve)) * step(.61, abs(wn.z));
			float wall_edge = min(min(abs(wall_north + 626.3), abs(wall_north + 580.1)),
			                      distance(world.xz, vec2(-648., 639.6)));
			float corner = 1. - smoothstep(.48, 1.16, wall_edge);
			float floor_wall = (wall_h - 8.) / 4.44 - .07 * wall_along;
			float grille = strip(floor_wall, .047, clamp(fwidth(floor_wall) * .6, .005, .45));
			float wall_fascia = clamp(max(max(grille * .491, corner * .69), wall_rib), .0, 1.);
			vec3 wall_glass =
			    mix(vec3(.007, .014, .029), vec3(.009, .032, .047), suite_wall * .37 + .43 * high);
			c = wall_glass * (.62 + .16 * wall_blind + .12 * pane_id + spec);
			c = mix(c, vec3(.454, .49, .535), wall_fascia * (.775 + .19 * high));
			c = mix(c, vec3(.028, .043, .062) * (.42 + .63 * wall_bar), 1. - smoothstep(9., 11., wall_roof));
			add = vec3(.005, .009, .016) + vec3(.014, .018, .022) * spec + vec3(.74, .486, .25) * lamp_wall;
			add += vec3(.057, .061, .073) * wall_fascia;
			rough = .213;
			metallic = .196;
		} else if (crown) {
			vec2 radial = world.xz - wall_lot;
			float azimuth = atan(radial.y, radial.x) + .00294 * world.y;
			float flute = sin(azimuth * 3.12 + .73);
			float fillet = strip(azimuth * 1.91, .064, .041);
			float spike = pow(abs(sin(azimuth * 1.5 - .83)), 11.);
			float ring = strip(world.y / 3.72, .048, clamp(fwidth(world.y) * .21, .021, .412));
			c = mix(vec3(.009, .031, .046), vec3(.086, .129, .179), .545 + flute * .352 + suite_wall * .08);
			c *= .755 + .19 * ring + .6 * spike;
			add = vec3(.014, .026, .045) * (.56 + spike + spec) + vec3(.081, .096, .119) * fillet;
			add += vec3(.688, .486, .212) * lamp_wall;
			rough = .228;
			metallic = .24;
		} else if (wall_lot.x < -658. && wall_lot.x > -856. && wall_lot.y > 465. && wall_lot.y < 701. &&
		           UV2.y > 112.) {
			float wall_key = hash(floor(wall_lot));
			bool golden = wall_lot.x > -698.;
			bool curved = abs(wall_lot.y - 655.) < 28. && wall_lot.x < -715.;
			vec2 wall_unit = wall_cell / vec2(golden ? 1.27 : 2.63, curved ? 3.82 : 3.41);
			vec2 aa148b = clamp(fwidth(wall_unit) * .47, .014, .42);
			float ledge = strip(wall_unit.y, .149, aa148b.y);
			float wall_column = strip(wall_unit.x, .106, aa148b.x);
			vec3 bronze = mix(vec3(.174, .088, .035), vec3(.521, .324, .126), .19 + .67 * abs(wn.x));
			vec3 stone_wall = mix(vec3(.264, .242, .214), vec3(.693, .66, .605), wall_key);
			vec3 wall_screen = vec3(.014, .022, .036) * (.43 + .83 * suite_wall + pane_id * .73);
			float peak = 1. - smoothstep(4., 9., wall_roof);
			if (golden) {
				c = mix(bronze, wall_screen,
				        max(ledge * .76, step(.89, hash(floor(wall_unit.yy / 3.))) * .9));
				c *= 1. - .21 * wall_column;
			} else {
				float wall_pier = curved ? .22 : .92;
				c = mix(wall_screen, stone_wall, max(ledge, max(wall_column * wall_pier, peak)));
			}
			add = vec3(.014, .019, .021) * spec + vec3(.583, .39, .199) * lamp_wall;
			rough = .441;
			metallic = .161;
		} else if (wall_lot.x > -606. && wall_lot.x < -550. && wall_lot.y > 287. && wall_lot.y < 391. &&
		           UV2.y < 38.) {
			vec2 art = vec2(dot(world.xz - vec2(-572.7, 365.1), vec2(-.088, .996)), wall_h - 6.1);
			vec2 cellA = art / vec2(3.43, 4.12);
			vec2 da = clamp(fwidth(cellA) * .55, .013, .34);
			float voidA = strip(cellA.x + .5, .19, da.x) * strip(cellA.y, .266, da.y);
			vec3 rock = vec3(.458, .338, .231) * (.84 + .265 * texture(masonry, cellA * .559).r);
			float foil = strip(cellA.x + .5, .302, da.x) * strip(cellA.y, .342, da.y);
			c = mix(rock * (1. - .23 * foil), vec3(.013, .016, .016) * (.49 + suite_wall), voidA);
			if (art.x < -39.)
				c = mix(vec3(.022, .029, .034), vec3(.419, .463, .475), step(17.4, wall_h));
			add = vec3(.012, .018, .021) * voidA + lamp_wall * vec3(.55, .374, .192) * voidA;
			rough = .795 - .524 * voidA;
			metallic = .093 * voidA;
		}
	}
	if (facades && world.x > -285. && world.x < -260. && world.z > 535. && world.z < 563. &&
	    abs(wn.y) < .18 && world.y > 28.9) {
		float hotel_panel = dot(world.xz, vec2(wn.z, -wn.x)) / 1.442;
		vec2 hotel_st = vec2(hotel_panel, (world.y - 28.918) / 3.);
		float hotel_room = hash(floor(hotel_st));
		vec2 hotel_aa = min(fwidth(hotel_st), vec2(.31));
		float hotel_bar = 1. - smoothstep(.012, .029 + hotel_aa.x, abs(fract(hotel_st.x) - .5));
		vec3 hotel_ray = reflect(normalize(world - CAMERA_POSITION_WORLD), wn);
		vec2 hotel_env = vec2(.595 + (atan(hotel_ray.z, hotel_ray.x) + 2.36) * .159155,
		                      .5 - asin(clamp(abs(hotel_ray.y), .0, .99)) * .31831);
		vec3 ambient = min(texture(skyline, hotel_env).rgb, vec3(1.45));
		c = mix(vec3(.06, .091, .12) * (.62 + .59 * hotel_room), vec3(.38, .42, .43), hotel_bar);
		add = (1. - hotel_bar) * (.067 + .072 * hotel_room) * ambient * vec3(.7, .85, 1.);
		rough = .32;
		metallic = .23;
	}
	if (facades && world.x > -243. && world.x < -159. && world.z > 204. && world.z < 419.) {
		float eastern_floor = fract((world.y - 9.12) / 3.14);
		float eastern_blind = hash(floor(vec2((world.x + world.z) * .32, world.y / 3.14)));
		float shelf = smoothstep(.83, .99, eastern_floor);
		c *= mix(vec3(.094, .113, .148) * (.74 + .42 * eastern_blind), vec3(.39, .41, .46), shelf);
		add *= .33;
	}
	// Backlit view to Milsons Point from the passenger berths.
	float cove =
	    (1. - smoothstep(120., 410., length(CAMERA_POSITION_WORLD.xz - vec2(-327., 412.)))) * (1. - late);
	float bank = cove * (1. - smoothstep(-650., -160., world.z));
	float east = cove * smoothstep(-275., -220., world.x) * (1. - smoothstep(402., 455., world.z));
	c = mix(c, vec3(dot(c, vec3(.26, .6, .14))) * vec3(.85, .87, 1.), bank * .67);
	c *= 1. - .68 * bank;
	add *= 1. - .69 * bank;
	c *= 1. - .56 * east;
	add *= 1. - .57 * east;
	// Northern apartments. Keep floor rhythms across the water as fine
	// mullions drop below a pixel. Stagger window runs on independent floors.
	if (facades && world.z < -670. && world.x < 1900. && abs(wn.y) < .29) {
		float facade_across = smoothstep(440., 1040., length(world.xz - CAMERA_POSITION_WORLD.xz));
		float facade_group = hash(floor(COLOR.br * 231.));
		vec2 facade_local = vec2(dot(world.xz, vec2(wn.z, -wn.x)) / 4.2, world.y / 3.28);
		vec2 range = clamp(fwidth(facade_local) * .54, .011, .461);
		float facade_pane = strip(facade_local.x, .344, range.x) * strip(facade_local.y, .347, range.y);
		float facade_room = hash(floor(facade_local));
		float facade_reveal = 1. - .57 * facade_pane * (1.23 - .49 * facade_room);
		float roof = strip(facade_local.y, .416, range.y);
		vec3 sand = mix(vec3(.85, .54, .43), vec3(1.18, 1.14, 1.12), smoothstep(.19, .81, facade_group));
		c = mix(c, c * sand * (.72 + .42 * roof) * facade_reveal, facade_across);
		add += facade_across * (1. - late) * (.004 + .034 * facade_room) * facade_pane * vec3(1., .85, .74);
	}
	// Manly East Esplanade. Each centre comes from the moulding's
	// underlying address component, independent of camera and time.
	if (facades && UV.x > 6340. && UV.x < 6890. && UV.y > -6340. && UV.y < -5700.) {
		vec2 facade_cell = vec2(dot(world.xz - UV, normalize(vec2(wn.z, -wn.x) + vec2(.0001))), world.y);
		float facade_depth = UV2.y - world.y;
		float facade_address = hash(floor(UV * 1.3));
		bool facade_cove = distance(UV, vec2(6434.2, -5855.86)) < 2.;
		bool facade_gate =
		    distance(UV, vec2(6399.57, -5856.63)) < 1.6 || distance(UV, vec2(6429.65, -5896.04)) < 1.6;
		bool facade_white = distance(UV, vec2(6634.75, -6009.77)) < 2.5;
		bool flanks = distance(UV, vec2(6545.33, -5846.19)) < 2. || distance(UV, vec2(6672.38, -6049.)) < 4.5;
		bool shed = distance(UV, vec2(6445.24, -5935.17)) < 1.8 ||
		            distance(UV, vec2(6510.98, -5986.65)) < 5.5 || distance(UV, vec2(6488., -5957.)) < 9.;
		if (abs(wn.y) < .36 && (facade_cove || facade_gate)) {
			vec2 facade_zone = vec2(facade_cell.x / (facade_gate ? 3.12 : 2.66),
			                        (facade_depth - .132) / (facade_gate ? 3.01 : 3.34));
			vec2 facade_edge = clamp(fwidth(facade_zone) * .505, .005, .45);
			float facade_gloss = hash(floor(facade_zone));
			float facade_trim =
			    strip(facade_zone.x, .331, facade_edge.x) * strip(facade_zone.y, .291, facade_edge.y);
			float pane_facade =
			    strip(facade_zone.x, .248, facade_edge.x) * strip(facade_zone.y, .239, facade_edge.y);
			float wind = strip(facade_zone.x, .045, facade_edge.x);
			float gutter = 1. - smoothstep(.31, .56, facade_depth);
			float facade_lintel = strip(facade_zone.y - .305, .037, facade_edge.y);
			vec3 facade_masonry = texture(masonry, facade_cell * vec2(.26, .23)).rgb;
			vec3 ochre = facade_gate ? vec3(.455, .287, .164) : vec3(.296, .139, .089);
			c = ochre * (.84 + .54 * facade_masonry + .15 * hash(floor(facade_cell * vec2(.076, .027))));
			c *= 1. - .25 * facade_lintel;
			c = mix(c, vec3(.692, .615, .498), .91 * facade_trim);
			vec3 facade_sash = mix(vec3(.027, .038, .043), vec3(.318, .312, .313), facade_gloss);
			c = mix(c, facade_sash, pane_facade * (1. - wind * .41));
			c *= 1. - gutter * .714;
			c *= .665 + .35 * smoothstep(1.3, 6.1, world.y);
			rough = .75 - .347 * pane_facade;
			metallic = .09;
			add = vec3(.012, .021, .023) * pane_facade;
		} else if (abs(wn.y) < .36 && (facade_white || flanks || (UV2.y > 31. && facade_address > .28))) {
			vec2 facade_st = vec2(facade_cell.x / (facade_white ? 3.42 : 2.45), facade_depth / 3.17);
			vec2 facade_dx = clamp(fwidth(facade_st) * .473, .015, .45);
			float pane_facade = strip(facade_st.x, .326, facade_dx.x) * strip(facade_st.y, .338, facade_dx.y);
			float facade_rim = strip(facade_st.y - .446, .046, facade_dx.y);
			float facade_screen = hash(floor(facade_st));
			float facade_recess = step(.69, hash(floor(facade_st.xx * .83)));
			c = mix(vec3(.685, .601, .474), vec3(.825, .811, .754),
			        facade_white ? .54 : .68 * facade_address + .06);
			c = mix(c, vec3(.038, .072, .089) + .26 * facade_screen, pane_facade);
			c *= 1. - .33 * facade_rim;
			c *= 1. - facade_recess * .49;
			c *= .48 + .52 * smoothstep(2., 16., world.y);
			rough = .77 - .51 * pane_facade;
			metallic = .11;
			add = vec3(.018, .031, .036) * pane_facade + vec3(.067, .064, .063) * (1. - pane_facade);
		} else if (shed && abs(wn.y) < .36) {
			float row = strip(facade_cell.x * .454, .373, clamp(fwidth(facade_cell.x) * .208, .012, .453));
			c = mix(vec3(.637, .623, .557), vec3(.053, .096, .099),
			        row * strip(facade_depth / 3.55, .356, .083));
			add *= .51;
			rough = .42;
		} else if (abs(wn.y) > .51) {
			c = mix(c, c * vec3(.53, .465, .462), smoothstep(.005, .143, c.r - c.b));
		}
	}
	// Corrugation or course spacing resolves only when several samples fit
	// across a tile. Use filtered mineral relief for fading and surface wear.
	if (tiled_surface && abs(wn.y) > .37 && abs(wn.y) < .998) {
		vec2 slope = normalize(wn.xz + vec2(.00001));
		vec2 roof_pitch = vec2(dot(vec2(slope.y, -slope.x), world.xz), dot(slope, world.xz) / abs(wn.y));
		float clay = smoothstep(.009, .102, c.r - c.g);
		vec2 roof_grid = roof_pitch / vec2(mix(.183, .279, clay), .326);
		vec2 roof_aa = fwidth(roof_grid);
		vec2 roof_line = (1. - smoothstep(vec2(.16), vec2(.75), roof_aa)) * cos(roof_grid * 6.283185);
		float wear = texture(masonry, roof_pitch / 7.74).g;
		float rot = texture(masonry, world.zx / vec2(16.22, 10.489)).r;
		float roof_stain = clamp(.677 + .815 * wear + .423 * rot, .674, 1.24);
		c *= roof_stain * (1. + .164 * roof_line.x - .162 * clay * roof_line.y);
		vec3 block_tile = texture(roof_map, roof_pitch / vec2(7.6, 3.32)).rgb;
		c *= mix(vec3(1.), clamp(.551 + block_tile * vec3(1.254, 2.069, 3.21), vec3(.55), vec3(1.47)), clay);
		rough = mix(.34 + .12 * wear, .814, clay);
	}

	if (facades && abs(wn.y) < .23 && plot.w > 48. && plot.w - plot.z > 26.) {
		vec2 parcel = plot.xy;
		bool south = parcel.x > -2300. && parcel.x < 1061. && parcel.y > 844. && parcel.y < 2860.;
		bool middle = parcel.x > -2070. && parcel.x < 903. && parcel.y > 469. && parcel.y <= 844.;
		bool highrise_side = parcel.x > -1940. && parcel.x < 1310. && parcel.y > -3380. && parcel.y < -862.;
		if (south || middle || highrise_side) {
			// Leave the surveyed glasswork on the Circular Quay ridge alone.
			bool surveyed = (middle && parcel.x > -1081. && parcel.x < -136. && parcel.y < 759.) ||
			                (highrise_side && parcel.x > -1426. && parcel.y > -1592.);
			if (!surveyed) {
				// A later hand-built facade that restyled this fragment keeps its own finish.
				if (metallic > .001 || abs(rough - .77) > .001)
					wall_lean = vec4(0.);
				tower_finish(world, normalize(wn), plot, CAMERA_POSITION_WORLD, COLOR.rgb, c, add, rough,
				             metallic, wall_lean);
				wall_tall = true;
			}
		}
	}
	if (facades) {
		// Glazing takes the key as a real highlight on the leaning pane.
		// Only the panes of the generic grid and of tower_finish carry the mask,
		// and it fades with the same footprint terms as the lean itself.
		float wall_pane =
		    (wall_tall || (metallic < .001 && abs(rough - .77) < .001)) ? clamp(wall_lean.w, .0, 1.) : .0;
		NORMAL = normalize(n + mat3(VIEW_MATRIX) * wall_lean.xyz * wall_pane);
		rough = mix(rough, max(.16, rough * .56), wall_pane);
	}
	if (facades || tiled_surface)
		c *= horizon_exposure(world, 1.11, CAMERA_POSITION_WORLD,
		                      mix(smoothstep(-.08, .3, dot(wn, sun_radiance.xyz)), 1., late));
	c *= cloud_cover(world);
	if (facades)
		add += ground_bounce(c, wn, 1. - late);
	ALBEDO = c;
	EMISSION = add;
	ROUGHNESS = rough;
	METALLIC = metallic;
}
