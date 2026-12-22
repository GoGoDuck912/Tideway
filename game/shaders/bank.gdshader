shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/plots.gdshaderinc"
#include "res://shaders/include/tideline.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int kind;
uniform sampler2D river_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform vec4 sun_radiance;
uniform sampler2D grove_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D cover_map : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D street_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D beach_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D sand_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 p;
// Four local horizon elevations. The near field already has cascades.
// The broad term approximates sky occlusion irrespective of sun angle.
uniform sampler2D skyline_texture : filter_linear_mipmap, repeat_disable;
uniform vec4 skyline_lighting = vec4(1., 0., 0., 0.);

vec3 horizon_exposure(vec3 skyline_p, float bias, vec3 skyline_cam) {
	vec2 skyline_q = (skyline_p.xz + vec2(4450., 9500.)) / vec2(14852., 12552.);
	vec4 skyline_h = texture(skyline_texture, skyline_q) * 255.;
	vec4 skyline_shade = smoothstep(vec4(-1.8), vec4(2.75), skyline_h - vec4(skyline_p.y + bias));
	float skyline_sky = dot(skyline_shade, vec4(.25));
	float beam = dot(skyline_shade, skyline_lighting);
	float skyline_falloff = smoothstep(385., 633., distance(skyline_p, skyline_cam));
	float skyline_v = 1. - .357 * skyline_sky;
	return vec3(skyline_v) * mix(vec3(1.), vec3(.355, .415, .496), beam * skyline_falloff);
}

void vertex() {
	// The coarse eastern skirt extends inland of the true North Head bluff
	// and intersected the intertidal platform. Lower just that overlap.
	if ((kind == 1 || kind == 2) && VERTEX.x > 6430. && VERTEX.x < 6750. && VERTEX.z < -4450. &&
	    VERTEX.z > -4770.) {
		vec2 k = VERTEX.xz - vec2(6522.48, -4578.21);
		vec2 u = vec2(dot(k, vec2(.785866, .618397)), dot(k, vec2(-.618397, .785866)));
		float blend = smoothstep(-22., 12., u.x) * (1. - smoothstep(128., 146., u.x)) *
		              smoothstep(-88., -64., u.y) * (1. - smoothstep(4., 15., u.y));
		VERTEX.y = mix(VERTEX.y, min(VERTEX.y, 1.943 + .009 * u.x), blend);
	}
	if ((kind == 1 || kind == 2) && VERTEX.x > 872. && VERTEX.x < 1027. && VERTEX.z > -302. &&
	    VERTEX.z < -124.) {
		// Denison's intermediate 2m retaining-wall proxy sits above the
		// surveyed pavement and must end below the new intertidal apron.
		VERTEX.y = min(VERTEX.y, .312);
	}
	if (kind == 0 && VERTEX.x > 2780. && VERTEX.x < 2859.) {
		float shoal = 1. - smoothstep(9., 31., distance(VERTEX.xz, vec2(2825.36, -353.82)));
		VERTEX.y = mix(VERTEX.y, VERTEX.y * .15, shoal);
	}
	if (kind == 2 && VERTEX.x > 7734. && VERTEX.z < -3470.) {
		float weight = smoothstep(7734., 7804., VERTEX.x) * smoothstep(-5493., -5360., VERTEX.z) *
		               (1. - smoothstep(-3610., -3470., VERTEX.z));
		VERTEX.y = mix(VERTEX.y, min(VERTEX.y, 1.134), weight);
	}
	// Landside grading at the garden wall. The straight seam anchor had
	// produced false wedges of turf in front of the stone at high tide.
	if ((kind == 1 || kind == 2) && VERTEX.x > -4509. && VERTEX.x < -4423. && VERTEX.z > 158. &&
	    VERTEX.z < 235.) {
		float shore = 176.6 - .54 * min(0., VERTEX.x + 4430.);
		float falloff = (1. - smoothstep(.47, 4.024, VERTEX.z - shore)) *
		                smoothstep(-4509., -4495., VERTEX.x) * (1. - smoothstep(-4434., -4423., VERTEX.x));
		VERTEX.y = mix(VERTEX.y, min(-1.831, VERTEX.y), falloff);
	}
	p = VERTEX;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	vec3 w = mat3(INV_VIEW_MATRIX) * n;
	vec2 uv = abs(w.y) > .65 ? p.xz : (abs(w.z) > abs(w.x) ? vec2(p.x, -p.y) : vec2(p.z, -p.y));
	uv /= kind == 1 ? vec2(3.8, 3.1) : vec2(7.7, 5.3);
	vec3 t = texture(tex, uv).rgb;
	vec3 co = COLOR.rgb;
	if (kind == 2) {
		float grassy = step(co.r, co.g);
		if (p.x > 3900. && p.z < 1800.)
			co *= vec3(.51, .77, .59);
		co = mix(co * (.25 + t * 2.), t * vec3(.95, 1.09, .8), grassy);
	} else if (kind == 3) {
		// A darker band of damp sand between successive uprush lines.
		vec3 second = texture(tex, (p.zx + vec2(3.7, 1.15)) * vec2(.021, .047)).rgb;
		float beach_dry = smoothstep(.18, 1.02, p.y + .41 * second.r - .11 * sin(dot(p.xz, vec2(.33, .279))));
		// paler quartz sand; a broken wrack line of weed and shell grit
		// marks the last uprush.
		vec3 dune = mix(vec3(.3, .225, .15), vec3(.69, .585, .42), .34 + .66 * beach_dry);
		co = mix(dune, t, .2) * (.74 + .63 * second.r + .32 * t.g);
		float wrack = (1. - smoothstep(.03, .11, abs(p.y + .2 * second.g - .74))) *
		              smoothstep(.2, .45, t.r + .4 * second.b);
		co = mix(co, vec3(.06, .05, .036) * (.6 + t.g), .7 * wrack);
	} else {
		vec3 nm = texture(relief, uv).xyz * 2. - 1.;
		vec3 across = abs(w.z) > abs(w.x) ? vec3(1., 0., 0.) : vec3(0., 0., 1.);
		vec3 detail = across * nm.x + vec3(0., -nm.y, 0.);
		if (kind == 0) {
			vec3 weight = pow(abs(w), vec3(4.));
			weight /= max(.001, dot(weight, vec3(1.)));
			vec2 xuv = vec2(p.z, -p.y) / vec2(7.7, 5.3);
			vec2 yuv = p.xz / vec2(7.7, 5.3);
			vec2 zuv = vec2(p.x, -p.y) / vec2(7.7, 5.3);
			vec2 ox = texture(relief, xuv).xy * 2. - 1.;
			vec2 oy = texture(relief, yuv).xy * 2. - 1.;
			vec2 oz = texture(relief, zuv).xy * 2. - 1.;
			detail = vec3(0., -ox.y, ox.x) * weight.x + vec3(oy.x, 0., oy.y) * weight.y +
			         vec3(oz.x, -oz.y, 0.) * weight.z;
			t = texture(tex, xuv).rgb * weight.x + texture(tex, yuv).rgb * weight.y +
			    texture(tex, zuv).rgb * weight.z;
			float weathering = texture(tex, vec2(p.x + p.z, -p.y) * vec2(.049, .098)).g;
			co = mix(co, vec3(.27, .218, .159), .36) * (.76 + weathering * 1.45);
			float light_sample = dot(co, vec3(.3, .59, .11));
			co = mix(vec3(light_sample) * vec3(1.3, 1., .68), co, .5) * 1.22;
			co = mix(co, vec3(light_sample) * vec3(.86, .82, .74),
			         .4 * smoothstep(.45, .95, w.y + .8 * (weathering - .35)));
			float moss =
			    smoothstep(.33, .77, w.y) * smoothstep(.4, 2.35, p.y) * smoothstep(.12, .32, weathering);
			co = mix(co, co * vec3(.42, .73, .39), moss);
		}
		detail -= dot(w, detail) * w;
		n = normalize(n + mat3(VIEW_MATRIX) * detail * .54);
		float vein = sin(p.y * 17. + sin(p.x * .88 + p.z * .45) + t.r * 3.);
		co *= .39 + t * 2.31;
		if (kind == 0) {
			co *= .77 + .105 * vein + .81 * texture(tex, uv * 3.45).r;
		}
		if (kind == 1 && abs(w.y) < .6) {
			// Running-bond sandstone over older mortar. Windward staining is
			// continuous in world coordinates. Chips are local to a particular block.
			vec2 m = uv * vec2(3.8, 3.1);
			vec2 aa = clamp(fwidth(m), vec2(.0001), vec2(.851));
			float nearby = 1. - smoothstep(75., 221., length(VERTEX));
			float wetgrain = texture(tex, uv * vec2(.674, .632) + vec2(.036, .413)).g;
			float bloom = texture(tex, uv.yx * vec2(1.691, 6.537)).r;
			float salt = texture(tex, uv * vec2(4.2, .66)).r;
			float chips = clamp((bloom - .37) * 2.743, .0, 1.);
			float micro = texture(relief, uv * vec2(2.677, 3.1)).r - .5;
			float level = m.y + .013 * (salt - .45) + .057 * micro;
			vec2 stone = vec2(m.x * .759, level * 2.067);
			float row = floor(stone.y);
			float offset = fract(52.982 * fract(row * .07431));
			stone.x += .477 * mod(row, 2.) + .143 * offset + .061 * micro;
			vec2 zone = fract(stone) - .5;
			float slab = fract(52.982 * fract(dot(floor(stone), vec2(.06711, .00583))));
			vec2 joint = (.5 - abs(zone)) * vec2(1.318, .484);
			float mortar = min(joint.x, joint.y);
			float ft = min(.227, dot(aa, vec2(.533)));
			float edge = 1. - smoothstep(.003 - ft, .0151 + ft + .012 * (1. - chips), mortar);
			float lip = 1. - smoothstep(.012 - ft, .033 + ft, mortar);
			float bevel = lip * nearby * (.4 + .6 * chips);
			vec3 tilting = joint.x < joint.y ? across * sign(zone.x) : vec3(.0, -sign(zone.y), .0);
			n = normalize(n + mat3(VIEW_MATRIX) * (tilting * (.28 * bevel) + across * .183 * micro));
			vec3 bed = mix(vec3(.256, .192, .122), vec3(.437, .34, .239), slab);
			float seep = 1. - smoothstep(.326, .66, salt * (.677 + wetgrain * .818));
			vec3 dressed = bed * (.352 + .824 * t + .47 * wetgrain + .338 * chips);
			dressed *= mix(vec3(1.), vec3(.57, .602, .552), seep * .814);
			float elevation = p.y + .136 * (chips - .6) + .101 * micro + .079 * (bloom - .56) +
			                  .047 * sin(dot(p.xz, vec2(.334, .646)));
			float damp = 1. - smoothstep(.422, 1.139, elevation);
			float weep = (1. - smoothstep(.02, .343, abs(elevation - .71))) * (.167 + .895 * chips);
			float run = 1. - smoothstep(.27, 1.73, elevation - .476 * seep);
			vec3 olive = mix(vec3(.042, .059, .034), vec3(.121, .109, .069), chips);
			co = mix(dressed, olive, clamp(damp * .873 + .12 * run + .121 * weep, .0, .99));
			co += vec3(.067, .061, .044) * weep;
			co *= 1. - .142 * lip * nearby - .473 * edge * (1. - smoothstep(.021, .146, ft));
			float sill = 1. - smoothstep(.006, .022 + ft, abs(p.y - 1.826));
			float cap = smoothstep(1.825 - ft, 1.86 + ft, p.y);
			co = mix(co, co * vec3(.943, 1.029, 1.142) + vec3(.011), .681 * cap);
			co *= 1. - .382 * sill * nearby;
			// Much of the commercial basin is a concrete / timber revetment,
			// with a high tide line and streaked underside below the capping.
			if (p.x < 315. && p.x > -1975. && p.z > -630. && p.z < 1940.) {
				float block = texture(tex, uv * vec2(.433, 1.41)).g;
				float drip = texture(tex, uv * vec2(2.69, .372) + vec2(.16, .32)).r;
				float scuff = texture(tex, uv * 4.36).r;
				float toe = smoothstep(.39, 1.913, p.y + .24 * salt + .38 * scuff);
				float band = 1. - smoothstep(.036, .117, abs(p.y - 1.94));
				float crack = 1. - smoothstep(.003, .043 + .31 * fwidth(uv.x), abs(fract(uv.x * .937) - .5));
				vec3 dry = mix(co, vec3(.242, .213, .18) * (.33 + 1.94 * t.g + .361 * salt), .17);
				dry *= mix(vec3(.62, .628, .661), vec3(.947, .964, .989), smoothstep(.13, .35, block));
				float quay = smoothstep(320., 701., p.z) * (1. - smoothstep(-882., -406., p.x));
				vec3 marine = mix(vec3(.029, .043, .038), vec3(.181, .198, .165), toe);
				float film = clamp(.897 * drip + .854 * scuff + .178 * t.r, .0, 1.);
				vec3 face = mix(marine * (.484 + 1.24 * film), dry, smoothstep(.77, 1.45, p.y + .63 * film));
				face *= .803 + .191 * smoothstep(1.8, 2.59, p.y) - .393 * crack - .106 * band;
				co = mix(co, face, .649 + .342 * quay);
			}
		}
		float wet =
		    smoothstep(.078, kind == 1 ? .631 : 1.18, p.y + t.r * .32 + .067 * sin(TIME * 1.65 + p.z));
		float surface_wetness;
		co = mix(co * vec3(.19, .32, .22), co, .75 + .25 * wet);
		co = mix(co,
		         shore_wetness(co, (p.y + (t.r - .28) * .34 + .03 * sin(dot(p.xz, vec2(.41, .63)))) * .82,
		                       clamp(t.g * 2.1 + .5 * (t.r - t.b), 0., 1.), surface_wetness),
		         1. - .75 * smoothstep(.5, .85, w.y));
		co *= .83 + .56 * texture(tex, uv * .17).g;
	}
	if (kind == 0 && p.x > 4100. && p.x < 4995. && p.z > -3695. && p.z < -2060.) {
		float crossing_seam = texture(tex, vec2((p.x + p.z) * .042, -p.y * .21)).r;
		float tide = smoothstep(.5, 2.15, p.y + .52 * crossing_seam);
		float shelf = smoothstep(.22, .75, abs(w.y));
		float blocks = texture(tex, vec2((p.x + p.z) * .069, -p.y * .175)).b;
		co *= mix(vec3(.44, .47, .45), vec3(.83, .88, .94), tide) * (.42 + 1.65 * crossing_seam) *
		      (.38 + 2.05 * blocks);
		co *= vec3(.94, 1.01, 1.04) * (.73 + .57 * smoothstep(3.2, 4.1, p.y));
		co = mix(co, co * vec3(.43, .72, .38), shelf * smoothstep(3.2, 7.9, p.y));
	}
	NORMAL = n;
	float forest = (1. - smoothstep(1200., 2900., length(p.xz - vec2(5960., -5620.)))) *
	               smoothstep(430., 1160., distance(p, CAMERA_POSITION_WORLD)) * smoothstep(2., 11., p.y);
	if (kind == 2 && forest > .0) {
		float grove = texture(tex, p.xz * .007).r;
		co = mix(co, vec3(.048, .072, .057) * (.54 + grove * 2.1), .89 * forest);
	}
	if (kind == 2) {
		float coast_east =
		    smoothstep(1860., 2900., p.x) * smoothstep(-1720., -480., p.z) * smoothstep(2., 15., p.y);
		float coast_grove = texture(tex, p.xz * .006).g;
		vec3 coast_soil =
		    mix(vec3(.025, .046, .039), vec3(.085, .115, .082), smoothstep(.045, .35, coast_grove));
		co = mix(co, coast_soil, .92 * coast_east);
	}
	if (kind == 0 && p.x > 4050. && p.x < 4995. && p.z < -1860. && p.z > -3695.) {
		vec2 planes = vec2(dot(p.xz, vec2(.37, .56)), p.y);
		float fracture = texture(tex, planes * vec2(.12, .39)).r;
		float grit = texture(tex, planes * vec2(.34, .69)).g;
		float coast_vein = smoothstep(.074, .23, .76 * fracture + .24 * grit);
		co *= mix(vec3(.57, .61, .68), vec3(1.63, 1.8, 2.), coast_vein);
		co += vec3(.041, .046, .049) * smoothstep(.16, .25, grit) * smoothstep(1.6, 5., p.y);
	}
	if (kind != 3) {
		float local_coast = smoothstep(490., 1590., length(p.xz - CAMERA_POSITION_WORLD.xz)) *
		                    smoothstep(680., 2130., p.x) * (1. - smoothstep(1., 7., p.y));
		co *= mix(vec3(1.), vec3(.34, .43, .54), local_coast);
	}
	if (kind == 2) {
		// The land-use layer prevents a periodic grass pattern and keeps the
		// alignment of lanes, footpaths, parks and shore parcels in metre space.
		vec2 bank_uv = (p.xz + vec2(4450., 9500.)) / vec2(14852., 12552.);
		vec4 surface = texture(cover_map, bank_uv);
		float bank_path = texture(street_map, bank_uv).r;
		float gain = texture(tex, p.xz / vec2(78.645, 58.224)).r;
		vec2 bank_texture = p.xz + 2.59 * (gain - .155) + 2.29 * sin(.157 * p.zx + .023 * p.xz);
		vec3 litter = texture(tex, bank_texture * vec2(.0284, .0315)).rgb;
		float bank_detail = texture(tex, mat2(vec2(.593, .805), vec2(-.805, .593)) * bank_texture * .176).g;
		float modulation = .838 + .38 * litter.g + .59 * bank_detail + .19 * gain;
		vec3 understory =
		    mix(vec3(.019, .035, .024), vec3(.069, .099, .063), smoothstep(.024, .23, litter.g + gain * .31));
		float canopy = smoothstep(.024, .729, surface.a);
		vec3 open = surface.rgb * modulation;
		co = mix(open, understory, .844 * canopy);
		co *= 1. - .285 * surface.a;
		float road = smoothstep(.386, .592, bank_path);
		float pavement = smoothstep(.079, .285, bank_path);
		vec3 bank_asphalt = mix(vec3(.153, .145, .132), vec3(.047, .053, .059), road);
		vec3 path_tint = bank_asphalt * (.787 + .73 * litter.r + .43 * bank_detail);
		float fade = 1. - smoothstep(.0017, .0051, length(fwidth(bank_uv)));
		co = mix(co, path_tint, pavement * fade * (1. - .38 * canopy));
		// At an oblique angle some urban plots occupy only a few pixels.
		// Integrate the terrestrial cover in metre coordinates through the seam.
		float atlas_d = length(p.xz - CAMERA_POSITION_WORLD.xz);
		float atlas_mix = smoothstep(1653., 4330., atlas_d) * smoothstep(1.13, 8.1, p.y);
		if (atlas_mix > .0) {
			vec2 atlas_tile = (p.xz + vec2(19000., 18300.)) / vec2(36800., 32000.);
			vec3 roof = texture(river_atlas, atlas_tile).rgb * vec3(.847, .861, .89);
			// seen at a grazing angle suburbs read as canopy, not rooftops.
			roof = mix(roof, vec3(.045, .064, .05) * (.55 + 2.2 * dot(roof, vec3(.3, .59, .11))), .34);
			co = mix(co, roof, .944 * atlas_mix);
		}
		// The dry back of the beach runs beyond the tidal strip in the mesh.
		// Follow OSM natural=beach polygons and blend into the bank behind it.
		float sand_mask = texture(beach_map, bank_uv).r;
		if (sand_mask > .004) {
			vec3 beach_grain = texture(sand_texture, bank_texture * vec2(.109, .142)).rgb;
			vec3 mass = texture(sand_texture, p.zx * vec2(.021, .047)).rgb;
			float dune = smoothstep(.05, .83, sand_mask + .32 * (mass.r - .35));
			float beach_dry = smoothstep(.32, 1.36, p.y + .14 * gain);
			vec3 gold = mix(vec3(.31, .232, .155), vec3(.69, .585, .42), beach_dry);
			gold = mix(gold, beach_grain, .2) * (.74 + .63 * mass.r + .32 * beach_grain.g);
			float wrack = (1. - smoothstep(.03, .12, abs(p.y + .2 * mass.g - .78))) *
			              smoothstep(.2, .45, beach_grain.r + .4 * mass.b);
			gold = mix(gold, vec3(.06, .05, .036) * (.6 + beach_grain.g), .7 * wrack);
			co = mix(co, gold, dune * (1. - .57 * canopy));
		}
		// Crown occupancy rasterized in four size classes. A dark, cool root
		// and a coarser, offset lobe away from the near-field cascades.
		float root = texture(grove_texture, bank_uv).r;
		float grove_dist = distance(p, CAMERA_POSITION_WORLD);
		float sparse = smoothstep(.14, .97, root);
		vec2 grove_shadow = sun_radiance.xz * mix(13., 4.97, clamp(sun_radiance.y, 0., 1.));
		float grove_canopy = texture(grove_texture, bank_uv + grove_shadow / vec2(14852., 12552.)).r;
		float grove_edge = texture(tex, bank_texture * .0541).r;
		float mottled = clamp(.763 + 1.37 * litter.g + .442 * bank_detail + .939 * grove_edge, .79, 1.28);
		float planted = smoothstep(.094, .619, surface.g - .697 * surface.r + .143 * root + .41 * gain);
		float soil = smoothstep(.24, 1.75, p.y) * (1. - pavement * .927) * (1. - sand_mask);
		vec3 grove_base = mix(vec3(.893, .918, .851), vec3(.786, .873, .77), planted);
		vec3 grove_bed = mix(co, co * grove_base * mottled, soil);
		vec3 root_color = vec3(.011, .019, .014) * mottled;
		float earth = clamp(.164 * canopy + .569 * sparse, 0., .82) * (.775 + .225 * soil);
		co = mix(grove_bed, root_color, earth);
		float distant = smoothstep(174., 491., grove_dist);
		co *= mix(vec3(1.), vec3(.461, .541, .636),
		          distant * grove_canopy * smoothstep(.021, .618, sun_radiance.y));
		// Central Barangaroo. Concrete hardstand north of the completed towers.
		if (p.x > -1378. && p.z > 306. && p.x < -1158. && p.z < 603.) {
			vec2 sandstone_d = vec2(p.x + 1354. - .055 * (p.z - 356.), p.z - 320.);
			float west = min(sandstone_d.x, sandstone_d.y + .266 * (sandstone_d.x - 68.));
			float south = 224. + .299 * (sandstone_d.x - 10.) - sandstone_d.y;
			float east = 158. + max(0., sandstone_d.y - 110.) * .114 - sandstone_d.x;
			float lot = smoothstep(-1.2, 2., min(min(west, sandstone_d.y), min(east, south)));
			vec2 slabs = sandstone_d * .134;
			float sandstone_block = fract(52.982 * fract(dot(floor(slabs), vec2(.06711, .00583))));
			vec2 join = abs(fract(slabs) - .5);
			vec2 sandstone_aa = clamp(fwidth(slabs) * .55, .004, .26);
			vec2 seam = smoothstep(.496 - sandstone_aa, .496 + sandstone_aa, join);
			float groove = 1. - .347 * max(seam.x, seam.y);
			float way = min(min(abs(sandstone_d.x - 28.), abs(sandstone_d.x - 139.)),
			                min(abs(sandstone_d.y - 105.), abs(sandstone_d.y - 194.)));
			float sandstone_road = 1. - smoothstep(3.61, 4.5, way + .27 * bank_detail);
			float wear = 1. - smoothstep(.25, 1.69, abs(way - .91));
			float stock = smoothstep(.029, .213, texture(tex, sandstone_d * .0143).r + .062 * bank_detail);
			float stain = texture(tex, sandstone_d * vec2(.017, .052)).b;
			vec3 base = mix(vec3(.166, .138, .096), vec3(.251, .239, .226), stock);
			base *= .627 + .141 * sandstone_block + .222 * stain + .468 * gain + .456 * bank_detail +
			        .258 * litter.g;
			base = mix(base * groove,
			           vec3(.138, .124, .109) * (.634 + .382 * litter.r + .355 * bank_detail - .097 * wear),
			           sandstone_road * .86);
			co = mix(co, base, lot);
			float sandstone_walk =
			    smoothstep(-14., -10., sandstone_d.x) * (1. - smoothstep(-.2, 1., sandstone_d.x)) *
			    smoothstep(28., 43., sandstone_d.y) * (1. - smoothstep(214., 231., sandstone_d.y));
			co = mix(co, vec3(.205, .195, .183) * modulation * groove, sandstone_walk);
		}
	}
	if (kind == 2)
		co = greenbelt(co, p, length(VERTEX), abs(w.y)) * horizon_exposure(p, .11, CAMERA_POSITION_WORLD);
	ALBEDO = (co)*cloud_cover(p);
	ROUGHNESS = mix(.33, .93, smoothstep(0., 1., p.y));
}
