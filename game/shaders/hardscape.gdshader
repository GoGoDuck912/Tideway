shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/tideline.gdshaderinc"
#include "res://shaders/include/cutwater.gdshaderinc"
#include "res://shaders/include/roomsection.gdshaderinc"
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D suites : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D sheds : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D rooms : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D destination : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D roofing : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawns : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skyline_map : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform vec4 skyline_limits = vec4(.0);
#include "res://shaders/include/ground_bounce.gdshaderinc"
varying vec3 world;
varying flat vec3 paint;
varying flat int kind;
varying flat vec4 settings;

void vertex() {
	paint = pow(CUSTOM0.rgb, vec3(2.2));
	kind = int(CUSTOM0.a * 255. + .5);
	settings = CUSTOM1;
	if (kind == 31 || kind == 32) {
		// Floating pickup: a short, compliant pennant. Fade the displacement
		// towards the fairlead so the boat and buoy can pitch independently.
		float phase = dot(VERTEX.xz, vec2(.118, .149));
		float t = reflected_weather.z;
		float lift = .051 * sin(1.672 * t + phase) + .023 * cos(2.713 * t - .785 * phase);
		VERTEX.y += lift * (kind == 31 ? 1. : 1. - smoothstep(.38, .898, VERTEX.y));
		kind = kind == 31 ? 2 : 5;
	}
	if (kind == 38 || kind == 39) {
		float off = 1.923 * reflected_weather.z + 13.811 * CUSTOM1.r + CUSTOM1.b * 6.948;
		vec2 bend = vec2(.044 * sin(off) + .023 * sin(1.377 * off), .024 * cos(.814 * off));
		VERTEX.xz += CUSTOM1.g * bend;
		VERTEX.y += .5 * CUSTOM1.g * dot(bend, bend);
	}
	world = VERTEX;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < .0)
		n = -n;
	vec3 N = normalize(mat3(INV_VIEW_MATRIX) * n);
	vec3 V = mat3(INV_VIEW_MATRIX) * VIEW;
	float l = length(VERTEX);
	float distance_blend = smoothstep(261., 764., l);
	float late = sunward.w;
	float ceiling = smoothstep(.38, .79, -N.y);
	float base = 1. - smoothstep(.06, 3.47, world.y);
	float seed = settings.x;
	vec2 planar =
	    abs(N.y) > .747 ? world.xz : (abs(N.z) > .713 ? vec2(world.x, -world.y) : vec2(world.z, -world.y));
	vec2 fine = planar * .267;
	vec2 local = planar * vec2(.137, .181);
	vec3 hit = paint;
	vec3 light = vec3(.0);
	float rough = .763;
	float gloss = .256;
	float shiny = .0;
	float wet = reflected_weather.x * .54;
	float faded = 1. - distance_blend;
	vec2 aa = max(vec2(.001), fwidth(UV));
	if (kind == 7 || kind == 8 || kind == 26) {
		bool shop = kind == 8;
		bool works = kind == 26;
		vec3 tangent = normalize(vec3(-N.z, .001, N.x));
		float facing = max(dot(V, N), .009);
		vec3 R = reflect(-V, N);
		float w = shop ? UV.x * round(settings.z * 255.) : UV.x * (works ? 1.617 : .672);
		float breaks = quay_band(w + .5, max(.001, fwidth(w)), shop ? .024 : .018);
		float glint = quay_band(w + .543, max(.001, fwidth(w)), .0061);
		float rim = pow(1. - facing, 4.);
		float shift = quay_hash(vec2(floor(w), floor(seed * 255.)));
		vec3 ref = mix(vec3(.154, .21, .261), vec3(.627, .65, .589), smoothstep(.189, .627, R.y));
		if (l < 901.) {
			vec3 delta = normalize(R + N * (shift - .5) * .017);
			ref = mix(quay_reflection(world, delta, N, l, seed), ref, distance_blend);
		}
		vec3 pane = mix(vec3(.397, .615, .663), vec3(.672, .735, .788), seed);
		float tint = mix(.031, .119, shift) + .197 * rim;
		vec3 cavity = vec3(.0);
		if (shop) {
			float code = round(settings.y * 255.);
			float bays = round(settings.w * 255.);
			float facet = UV.x * bays;
			vec2 section = vec2(fract(facet), clamp(UV.y, .001, .999));
			float stable = quay_hash(vec2(floor(facet), round(seed * 255.) + 19.477));
			vec2 ray = vec2(-dot(tangent, V), -V.y) * vec2(mix(.245, .437, stable), .533) / max(facing, .112);
			float ld = log2(max(.21, max(aa.x * bays * 587., aa.y * 406.)));
			bool home = code < 12.;
			bool work = code > 17.5;
			float flip = stable;
			if (code > 23.5) {
				// Ribbed daylight and factory clerestories
				cavity = vec3(.037, .054, .061) * (1. + .35 * step(.5, stable));
				tint += .124;
			} else {
				float key = code;
				if (home) {
					key = mod(key + 7. * floor(facet), 12.);
					cavity = sample_interior(suites, vec2(3., 4.), key, section, ray, flip, ld - .32);
				} else if (work) {
					if (code < 21.5)
						key = 2. * floor(key * .5) + mod(key + floor(facet), 2.);
					cavity = sample_interior(sheds, vec2(2., 3.), key - 18., section, ray, flip, ld);
				} else {
					if (code < 15.5)
						key = 12. + mod(key + floor(facet) * 3., 4.);
					cavity = sample_interior(rooms, vec2(2., 3.), key - 12., section, ray, flip, ld);
				}
				float dim = home ? .609 : (work ? .774 : 1.072);
				float occ = smoothstep(.196, .813, stable);
				float frame = 1. - smoothstep(.032, .312, 1. - section.y);
				float spring = clamp(1.029 - .34 * frame - .29 * rim, .42, 1.);
				cavity *= spring * dim * (mix(.71, 1.38, stable) + late * (.481 + occ * 1.862));
				if (home) {
					float blind = (step(.801, stable) * .467 + step(.947, stable) * .393);
					float draw = 1. - smoothstep(blind - .024, blind + .013, 1. - section.y);
					cavity = mix(cavity, vec3(.287, .252, .191) * (.454 + .698 * late), draw * .73);
				}
				tint += mix(.016, .064, stable);
				cavity += late * vec3(.018, .012, .007);
			}
		} else {
			float back = 1. - smoothstep(.038, .261, abs(fract(w * .538 + world.y * .013) - .5));
			cavity = mix(vec3(.027, .033, .027), vec3(.181, .168, .145), back * shift);
		}
		hit = mix(paint * .24, vec3(.012, .022, .026), .43);
		light = cavity * (shop ? .365 : .197) + ref * pane * tint;
		light = mix(light, vec3(.019, .022, .022), breaks * .74) + .037 * glint;
		hit *= 1. - .32 * breaks;
		rough = .247;
		gloss = .413;
		if (works) {
			float bar = quay_band(UV.y * 1.83, max(.0001, fwidth(UV.y) * 1.83), .042);
			float grid = max(bar, breaks);
			float patch = quay_hash(floor(UV * vec2(1.617, 1.83)));
			hit = .034 * paint;
			light = mix(light * mix(.711, 1.69, patch), paint * .39 + .021, .769 * grid);
			rough = .433;
		}
	} else if (kind == 15) {
		float wire = quay_band(UV.x * 6.65, max(.001, aa.x * 6.65), .088);
		float edge = smoothstep(.893, .953, UV.y);
		hit = mix(vec3(.023, .025, .026), paint, max(wire, edge));
		rough = .575;
	} else if (kind == 16) {
		vec3 fleck = texture(aggregate, planar * .86).rgb;
		hit *= .35 + fleck.g * 2.69;
		gloss = .067;
	} else if (kind == 17) {
		vec2 label_pixels = aa * 2048.;
		float level = clamp(log2(max(.75, max(label_pixels.x, label_pixels.y))) - .53, .0, 5.39);
		hit = textureLod(destination, UV, level).rgb;
		light = hit * (.167 + .898 * late);
		rough = .507;
	} else {
		vec3 grime = texture(aggregate, local).rgb;
		vec3 salt = texture(aggregate, fine * 1.47).rgb;
		vec2 bump = texture(relief, local).xy * 2. - 1.;
		float noise = grime.r * .58 + salt.g * .42;
		float rain = sin(.51 * world.y + .24 * noise + world.z * .041);
		hit *= mix(1., clamp(.811 + .656 * noise, .68, 1.241), faded);
		if (kind == 1 || kind == 3 || kind == 6 || kind == 14) {
			if (kind == 3) {
				hit *= mix(.72, .59 + salt.g * 1.3, .81);
				if (abs(N.y) < .71 && world.y < 5.3 && faded > .0) {
					// Salt streaks on vertical cast concrete, with a thin organic
					// band above the older dark datum. Position is continuous around
					// pilings and doesn't move with projected camera coordinates.
					float h = dot(world.xz, vec2(.734, .679));
					vec3 run = texture(aggregate, vec2(h * .653, world.y * .084)).rgb;
					float stain = smoothstep(.325, .577, .63 * run.g + .37 * grime.r);
					float salt_y = world.y + (run.g - .287) * .376 + (salt.b - .217) * .181;
					float deposit = 1. - smoothstep(.746, 1.334, salt_y);
					float dry = 1. - smoothstep(.031, .124, abs(salt_y - .91));
					float chip = smoothstep(.301, .514, salt.g + .11 * run.r);
					hit *= vec3(1.) - vec3(.177, .206, .234) * stain * faded;
					hit *= mix(vec3(1.), vec3(.435, .502, .316) + chip * .145, deposit);
					hit += vec3(.121, .113, .083) * dry * chip;
					wet += .328 * deposit;
				}
			}
			if (kind == 6) {
				vec2 rockuv = fine * vec2(.83, .739);
				vec3 paver = texture(stone, rockuv).rgb;
				float seams = quay_band(planar.y * 1.628, max(.0001, fwidth(planar.y) * 1.628), .037);
				float dx = planar.x * .739 + .41 * floor(planar.y * 1.628);
				seams = max(seams, quay_band(dx, max(.0001, fwidth(planar.x) * .739), .016));
				hit *= .317 + paver * 1.378;
				hit *= 1. - .486 * seams * (1. - distance_blend);
			}
			if (kind == 14)
				hit *= .626 + .976 * salt.g;
			vec3 t = abs(N.y) > .74 ? vec3(bump.x, .0, bump.y) : vec3(bump.x, bump.y, bump.x);
			N = normalize(N + t * (kind == 6 ? .331 : .113) * faded);
			rough = .821;
		} else if (kind == 28) {
			// Aged plate. Delamination under the wet line, dark mill scale,
			// vertical blooms from fasteners and chipped patches of top coat.
			vec2 steel = abs(N.y) > .74 ? world.xz : vec2(planar.x, -world.y);
			vec3 hull = texture(metal, steel * .217).rgb;
			float wash = texture(aggregate, steel * vec2(.514, .089)).g;
			float rust = texture(aggregate, steel * vec2(.131, .145)).r;
			float rainline = texture(stone, steel * vec2(.733, .104)).r;
			float brown = smoothstep(.132, .421, rust * .68 + wash * .821 + salt.b * .304);
			float patch = smoothstep(.24, .538, rainline * .711 + rust * .46 + hull.g * .363);
			vec3 scale = mix(vec3(.028, .021, .018), vec3(.228, .067, .029), brown);
			scale *= .568 + .416 * rainline + 1.402 * grime.g;
			float green_paint = smoothstep(.006, .033, hit.g - hit.r);
			hit = mix(hit * (hull * .844 + .714), scale, (.28 + .562 * patch) * (1. - green_paint * .733)) *
			      (.667 + .461 * rust);
			float leach = 1. - smoothstep(.338, 1.097, world.y + wash * .641 - .629 * rainline);
			hit = mix(hit, vec3(.097, .086, .032) * (.563 + salt.r * 1.44), leach * .664);
			rough = .827 + .106 * patch;
			shiny = .13;
			gloss = .259;
			N = normalize(N + vec3(bump.x, .7 * bump.y, bump.x) * .224 * faded);
		} else if (kind == 42 || kind == 44) {
			// Clapboard siding and narrow tongue and groove on the sliding doors.
			float steps = kind == 42 ? world.y * 6.12 : UV.x * 8.913;
			float texel = max(.0001, kind == 42 ? fwidth(world.y) * 6.12 : aa.x * 8.913);
			float reach = 1. - smoothstep(.312, 1.031, texel);
			float join = quay_band(steps, texel, .052);
			float plank = quay_hash(vec2(floor(steps), floor(seed * 255.)));
			vec2 wo = kind == 42 ? vec2(planar.x, -world.y) : vec2(-world.y, UV.x);
			vec3 panel = texture(grain, wo * vec2(.261, .86) + vec2(.0, .173 * plank)).rgb;
			float variation = .917 + .141 * plank;
			hit *= (.647 + 1.027 * panel) * variation * (1. - .639 * join * reach);
			hit *= mix(1., .889 + .197 * fract(steps), reach);
			hit *= .724 + .291 * smoothstep(1.563, 3.414, world.y + noise * .573);
			vec3 nib = kind == 42 ? vec3(.0, 1., .0) : vec3(-N.z, .0, N.x);
			float change = quay_band(steps + .06, texel, .067) - quay_band(steps - .056, texel, .09);
			N = normalize(N +
			              nib * ((kind == 42 ? .053 : .0) + change * .196 + (.5 - panel.g) * .121) * reach);
			rough = .613 + .15 * plank;
			gloss = .224;
		} else if (kind == 43) {
			float pitch = UV.y * 13.196;
			float fall = 1. - smoothstep(.181, .816, aa.y * 13.196);
			float taper = quay_band(UV.y / 1.291, max(.001, aa.y * .775), .012);
			vec3 galvan = texture(metal, UV * .289).rgb;
			hit *= .693 + galvan * .675;
			hit *= 1. - .491 * taper * faded;
			float rib = cos(6.283 * pitch) * fall;
			vec3 axis = normalize(vec3(-N.z, .001, N.x));
			N = normalize(N + axis * rib * .336);
			rough = .426 + .386 * grime.r;
			shiny = .129;
		} else if (kind >= 36 && kind <= 41) {
			// Through-bolted hardwood piling, zinc hardware and compliant fenders.
			float mark = world.y + .218 * (salt.r - grime.g) + .062 * cos(world.x * .93 + world.z * 1.576);
			float edge = 1. - smoothstep(.488, .819, mark);
			if (kind == 36 || kind == 37) {
				vec2 ship = vec2(dot(world.xz, vec2(.679, .734)), -world.y);
				vec3 veins = texture(grain, ship.yx * vec2(.83, 2.592)).rgb;
				float algae = smoothstep(.167, .446, .312 * veins.g + .527 * salt.r + .519 * grime.r);
				float drip = texture(aggregate, ship * vec2(.707, .087)).g;
				float scuff = clamp(.49 + drip * .69 + veins.g * 1.029 + salt.r * .392, .619, 1.336);
				vec3 bronze = vec3(.118, .081, .041) * (.677 + 1.63 * veins);
				vec3 clean = mix(hit * 1.251, bronze, .213);
				clean *= .707 + 1.136 * veins.g;
				if (kind == 37) {
					vec3 zinc = texture(metal, fine * 1.537).rgb;
					clean = mix(hit * (.574 + .896 * zinc), bronze,
					            smoothstep(.61, .87, drip + grime.g * .47) * .436);
					shiny = .221;
				}
				hit = mix(clean, vec3(.053, .069, .037) * (.513 + 1.043 * algae + .216 * veins.r),
				          edge * .831) *
				      scuff;
				float patina = (1. - smoothstep(.003, .147, abs(mark - .662))) * algae;
				hit += vec3(.086, .076, .051) * patina;
				vec3 taper = vec3(-N.z, .0, N.x);
				N = normalize(N + faded * (taper * bump.x + vec3(.0, bump.y, .0)) * (.094 + .176 * patina));
				light += hit * vec3(.069, .12, .142) * smoothstep(.0, .75, world.y) * faded;
				rough = kind == 36 ? .717 : .549;
				gloss = .28 + .16 * edge;
			} else if (kind == 38) {
				rough = .269;
				gloss = .426;
				hit *= .863 + .628 * salt.r;
				light += hit * vec3(.071, .11, .13);
			} else if (kind == 39) {
				hit *= .76 + 1.16 * noise;
				rough = .83;
			} else if (kind == 40) {
				rough = .41;
				gloss = .42;
				shiny = .61;
			} else {
				rough = .736;
				gloss = .348;
				hit *= .51 + 1.477 * noise;
			}
		} else if (kind == 27) {
			vec3 striations = texture(grain, UV.yx * vec2(.44, .36)).rgb;
			float scale = 6.419;
			float segment = floor(UV.x * scale);
			float variation = quay_hash(vec2(segment, floor(UV.y * .289)));
			float seam = quay_band(UV.x * scale, aa.x * scale, .038);
			hit *= (.801 + .247 * variation) * (vec3(.49) + striations * 1.365) * (1. - .492 * seam);
			float layer = UV.y * .268 + .367 * quay_hash(vec2(segment, seed * 119.));
			float joint = quay_band(layer, max(.0002, aa.y * .268), .0038);
			vec2 bolt = abs(fract(vec2(UV.x * scale, UV.y / .761)) - .5);
			float studs = length(vec2(abs(bolt.x - .296), bolt.y * 4.886));
			float screw = (1. - smoothstep(.021, .058 + aa.x * 3.19, studs)) *
			              (1. - smoothstep(.006, .034, max(aa.x, aa.y)));
			hit *= 1. - .591 * joint - .614 * screw;
			float seam_grad = quay_band(UV.x * scale + .043, aa.x * scale, .051) -
			                  quay_band(UV.x * scale - .043, aa.x * scale, .051);
			N = normalize(N + vec3(bump.x, 0., bump.y) * .109 + vec3(.11, .0, -.12) * seam_grad);
			rough = .776 - .206 * screw;
		} else if (kind == 23) {
			// Oxidised, corrugated sheet. Use metres along the roof ridge.
			vec2 st = UV * vec2(.912, 1.716);
			float panel = quay_hash(vec2(floor(st.x), seed * 112.));
			float pitch = UV.x * 12.21;
			float rib = quay_band(pitch, max(.0001, fwidth(pitch)), .293);
			vec3 metal_skin = texture(metal, UV * vec2(.33, .147)).rgb;
			float oxide =
			    smoothstep(.36, .81, panel * .307 + grime.g * .547 + salt.r * .37 + metal_skin.g * .19);
			hit *= mix(vec3(.85) + .32 * metal_skin, vec3(.623, .365, .228), oxide);
			hit *= .96 + .139 * panel - .236 * rib - .225 * quay_band(st.x, max(.0001, fwidth(st.x)), .024);
			shiny = .159;
			gloss = .351;
			rough = .511 + oxide * .25;
		} else if (kind == 24) {
			vec3 fine_grass = texture(lawns, world.xz * .19).rgb;
			vec3 clumps = texture(lawns, mat2(vec2(.032, .027), vec2(-.027, .032)) * world.xz).rgb;
			hit *= .437 + fine_grass * 2.21 + clumps * 1.311;
			N = normalize(N + vec3(bump.x, .0, bump.y) * .203 * faded);
			rough = .86;
		} else if (kind == 35) {
			// Individual dressed blocks with chiselled arrises and discolouration.
			vec2 ashlar = planar * vec2(.181, .169) + vec2(.16, .42);
			float salt_veil = texture(aggregate, ashlar * vec2(.37, .117)).g;
			float local_salt = texture(stone, ashlar * .83).r;
			vec2 tool = texture(relief, ashlar * 1.744).xy * 2. - 1.;
			float hair = sin(dot(ashlar, vec2(173., 26.)) + local_salt * 3.819);
			float soot = 1. - smoothstep(.088, .484, salt_veil + .316 * noise);
			hit *= mix(vec3(.941, .936, .913), vec3(.456, .43, .402), soot) *
			       (.796 + .586 * local_salt + .283 * grime.r);
			hit *= 1. + .041 * hair * (1. - smoothstep(12., 64., l));
			float salt_wet = 1. - smoothstep(.521, 1.731, world.y + noise * .633 - .126 * local_salt);
			hit *= mix(vec3(1.), vec3(.357, .382, .369), salt_wet);
			N = normalize(N + vec3(tool.x, tool.y, tool.x) * .203 * faded);
			rough = .81;
		} else if (kind == 25) {
			vec2 face = vec2(planar.x, -planar.y);
			float wash = texture(aggregate, face * vec2(.041, .016)).g;
			float streak = texture(aggregate, face * vec2(.071, .023)).r;
			float course = sin(face.x * .097 + wash * 1.7) * .36;
			vec2 coords = vec2(face.x, face.y * 1.239 + face.x * .052 + wash * .492 + course);
			float fissure = quay_band(coords.y * .418, max(.0001, fwidth(coords.y) * .418), .058);
			vec3 quartz = texture(aggregate, coords * vec2(.097, .186)).rgb;
			hit *= mix(vec3(.539) + quartz * 1.321, vec3(.368, .285, .249) + grime.bbb * 1.068,
			           smoothstep(.233, .713, streak));
			hit *= (1. - fissure * .314) * mix(.409, 1.069, smoothstep(.134, .537, wash));
			hit *= .688 + .284 * smoothstep(2., 7., world.y);
			N = normalize(N + vec3(bump.x, bump.y, bump.x) * .32 * faded);
			rough = .868;
		} else if (kind == 22) {
			vec3 tile = texture(roofing, UV * vec2(.327, .429)).rgb;
			hit *= clamp(.488 + tile.r * 2.643, .442, 1.435);
			N = normalize(N + .081 * vec3(bump.x, .0, bump.y) * faded);
			rough = .73;
			gloss = .327;
		} else if (kind == 21) {
			float course = UV.y * 5.691;
			float mouth = quay_band(course, max(.0001, aa.y * 5.69), .066);
			float line = quay_band(course - .166, max(.0001, aa.y * 5.69), .083);
			float fiber = texture(grain, UV * vec2(.146, .694)).r;
			hit *= clamp(.871 + fiber * .385, .798, 1.059) * (1. - .392 * mouth + .085 * line);
			N = normalize(N + vec3(.0023, .059 * (line - mouth), .001) * faded);
			rough = .693;
		} else if (kind == 18) {
			float seam = quay_band(UV.x * 3.812, max(.0001, aa.x * 3.812), .046);
			float facet = quay_band(UV.x * 3.812 + .092, max(.0001, aa.x * 3.812), .087);
			hit *= 1. - .39 * seam + .196 * facet;
			rough = .39;
			gloss = .443;
			shiny = .156;
		} else if (kind == 19) {
			float seam = quay_band(UV.y * 6.453, max(.0001, aa.y * 6.453), .052);
			float joint = quay_band(UV.x * .24 + .431 * floor(UV.y * 6.453), max(.0001, aa.x * .244), .0054);
			hit *= (.59 + 1.061 * texture(grain, UV * vec2(.146, .694)).r) * (1. - .64 * max(seam, joint));
			rough = .77;
		} else if (kind == 2) {
			vec3 steel = texture(metal, fine).rgb;
			hit *= mix(vec3(1.), .75 + steel * .51, faded);
			shiny = .247;
			gloss = .386;
			rough = .422;
		} else if (kind == 4) {
			hit *= .384 + texture(brick, fine * 1.23).g * 3.114;
			rough = .828;
		} else if (kind == 5) {
			hit *= .474 + texture(grain, fine.yx).r * 1.481;
		} else if (kind == 10 || kind == 11 || kind == 12) {
			float along = kind == 10 ? UV.x * 7.343 : UV.y * 7.78;
			float shadow = quay_band(along, max(.0002, fwidth(along)), kind == 12 ? .347 : .149);
			float edge = quay_band(along + .247, max(.0002, fwidth(along)), .071);
			hit *= 1. - .86 * shadow + .377 * edge;
			rough = .638;
			if (kind == 10)
				hit *= .684 + 1.214 * texture(grain, fine.yx).g;
		} else if (kind == 13) {
			light = paint * (late * .89 + .11);
			rough = .474;
		}
		if (world.y < 2.8) {
			float mark = 1. - smoothstep(.227, .683, world.y + .33 * (noise - .21) + .037 * rain);
			float surface_wetness;
			hit = mix(hit * mix(vec3(1.), vec3(.214, .338, .235), mark),
			          shore_wetness(hit,
			                        world.y + .2 * (noise - .3) +
			                            .14 * sin(world.x * .37 + world.z * .29 +
			                                      1.3 * sin(world.z * .21 - world.x * .13)),
			                        clamp(noise * 1.4, 0., 1.), surface_wetness),
			          .9 * (1. - smoothstep(.6, .9, N.y)));
			wet += .691 * mark;
			float bounce =
			    .49 + .3 * sin(world.x * 1.519 + .87 * world.z + world.y * 2. + 1.183 * reflected_weather.z) +
			    .22 * cos(world.z * 2.808 + reflected_weather.z * 1.728);
			light += hit * vec3(.044, .106, .122) * base * bounce * max(.0, sun_radiance.y);
		}
		hit *= 1. - .316 * ceiling;
		light += hit * ceiling * vec3(.021, .043, .051);
	}
	vec4 zone = world.x < 10402. ? textureLod(heights, quay_uv(world + N * 3.1), .676) : vec4(.0);
	float narrow = smoothstep(1.58, 19., zone.y * 255. - world.y);
	float shade = 1. - .186 * zone.b * narrow;
	if (kind != 7 && kind != 8) {
		float local_shadow = 0.;
		float above = 0.;
		if (l < 933. && world.x < 10402.) {
			vec3 u = world + N * 2.58 + sunward.xyz * 12.81;
			float high = textureLod(heights, quay_uv(u), .19).r * 255.;
			local_shadow = smoothstep(1.1, 6.11, high - u.y) * smoothstep(192., 478., l);
			above = 1. - smoothstep(.27, 2.433, world.y - zone.a * 255.);
		}
		shade *= 1. - .311 * local_shadow - .177 * above * zone.b;
	}
	shade *= 1. - .179 * wet;
	if (skyline_limits.z > .0 && l < 1284.) {
		vec2 ij = (world.xz - skyline_limits.xy) * skyline_limits.zw;
		if (all(greaterThan(ij, vec2(.0))) && all(lessThan(ij, vec2(1.)))) {
			vec2 metres = skyline_limits.zw;
			vec4 samples =
			    textureLod(skyline_map, ij + N.xz * .786 * metres, clamp(log2(max(1., l * .013)), .0, 2.9));
			float ao = samples.b * max(.33, smoothstep(.54, .83, N.y));
			vec3 start = world + N * .95;
			float blocker = 0.;
			float ray_share = smoothstep(71., 212., l);
			for (int j = 0; j < 4; j++) {
				float d = j == 0 ? 1.86 : (j == 1 ? 5.38 : (j == 2 ? 11.24 : 21.336));
				vec3 query = start + sunward.xyz * d;
				vec4 wall =
				    textureLod(skyline_map, (query.xz - skyline_limits.xy) * metres, .176 + float(j) * .392);
				float occ = smoothstep(.483, 1.381 + .153 * d, wall.r * 127.5 - query.y);
				float canopy = smoothstep(.66, 2.07, wall.g * 127.5 - query.y) * wall.a;
				blocker = max(blocker, max(occ, canopy * .74));
			}
			float contact = smoothstep(.69, 3.221, samples.g * 127.5 - world.y) * samples.a;
			shade *= 1. - (.392 * ao + .161 * contact + blocker * mix(.146, .404, ray_share)) *
			                  (1. - smoothstep(781., 1284., l));
		}
	}
	float veil = smoothstep(1670., 7400., l);
	ALBEDO = hit * shade * cloud_cover(world) * (1. - .49 * veil);
	if (kind == 8 || kind == 26) {
		// Covered bays receive less ambient light below balcony soffits.
		light *= mix(.416, 1., smoothstep(.372, .984, shade));
		gloss *= mix(.624, 1., shade);
	}
	EMISSION = light + vec3(.0038, .0043, .0053) + vec3(.086, .116, .154) * veil +
	           ground_bounce(hit * cloud_cover(world), N, (1. - late) * (1. - veil) * mix(.55, 1., shade));
	ROUGHNESS = clamp(rough - .153 * wet, .17, .99);
	METALLIC = shiny;
	SPECULAR = gloss;
	NORMAL = mat3(VIEW_MATRIX) * N;
}
