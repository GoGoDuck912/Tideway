shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/plots.gdshaderinc"
#include "res://shaders/include/cutwater.gdshaderinc"
#include "res://shaders/include/roomsection.gdshaderinc"
// Harbour houses. CPU emits each real eave, main wall, reveal, sill and
// overhang. All fine repeat rates are in local metres or integer window bays.
uniform sampler2D render_sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pits : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brickwork : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D boards : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sandstone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D interior : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D hedge_texture : source_color, filter_linear_mipmap, repeat_enable;
#include "res://shaders/include/ground_bounce.gdshaderinc"
varying vec3 world;
varying flat vec4 paint;
varying flat vec4 parcel;

void vertex() {
	world = VERTEX;
	paint = vec4(pow(CUSTOM0.rgb, vec3(2.2)), floor(CUSTOM0.a * 255. + .5));
	parcel = vec4(CUSTOM1.r, floor(CUSTOM1.g * 255. + .5), CUSTOM1.b, CUSTOM1.a);
}

float lip(float t, float halfwidth) {
	float aa = max(.001, .5 * fwidth(t));
	return 1. - smoothstep(halfwidth - aa, halfwidth + aa, abs(fract(t) - .5));
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	vec3 face = mat3(INV_VIEW_MATRIX) * n;
	vec3 V = mat3(INV_VIEW_MATRIX) * VIEW;
	vec3 tangent = abs(face.y) > .925 ? vec3(1., .0, .0) : normalize(cross(vec3(.0, 1., .0), face));
	vec3 up = normalize(cross(face, tangent));
	vec2 m = abs(face.y) > .925 ? world.xz : vec2(dot(world, tangent), dot(world, up));
	float dist = length(VERTEX);
	vec3 c = paint.rgb;
	vec3 e = vec3(.0);
	int k = int(paint.a + .1);
	int base = k >= 20 && k < 26 ? k - 20 : k;
	float seed = parcel.x;
	float a = 1.;
	float rough = .817;
	float spec = .167;
	float shadow = .0;
	vec2 fine_normal = vec2(0.);
	float far = smoothstep(185., 726., dist);
	float px = max(.0001, fwidth(dist));
	float phase = parcel.x * 2.7;
	if (base == 1 || base == 3 || base == 4 || base == 5) {
		if (dist < 830.) {
			vec2 stucco = m * .469 + phase;
			vec3 speckle = texture(render_sand, stucco).rgb;
			float dirt = clamp(.765 + speckle.g * .41, .71, 1.056);
			if (base == 1) {
				c *= dirt;
				if (dist < 130.)
					fine_normal = (texture(pits, stucco).xy - .5) * .284;
				rough = .794;
			} else if (base == 3) {
				vec3 block = texture(sandstone, m * vec2(.262, .291) + seed).rgb;
				c *= clamp(.442 + block.g * 2.12, .413, 1.35) * dirt;
				a *= .987;
				rough = .86 - .22 * smoothstep(.12, .3, block.g);
			} else if (base == 5) {
				vec3 brick = texture(brickwork, m * vec2(.439, .467) + phase).rgb;
				c *= clamp(.431 + brick.g * 3.89, .347, 1.356) * dirt;
				rough = .83 - .2 * smoothstep(.05, .16, brick.g);
			} else {
				vec2 plank = m.yx * vec2(.291, .37);
				float groove = lip(m.y * 5.96, .044);
				vec3 wood = texture(boards, plank).rgb;
				c *= clamp(.66 + wood.g * 1.174, .671, 1.31) * (.991 - .294 * groove);
				// Each weatherboard leans out to its drip edge above the next lap.
				float lap = fract(m.y * 5.96 + .44);
				fine_normal = vec2(.0, (.16 - .5 * smoothstep(.86, .99, lap)) *
				                           (1. - smoothstep(.2, .8, fwidth(m.y) * 5.96)));
				rough = .6 + .2 * wood.g;
				spec = .22;
			}
		}
	} else if (base == 2) {
		rough = .416;
		spec = .464;
		c *= .943;
	} else if (base == 6 || base == 18 || base == 19) {
		vec2 wood = base == 6 ? m : m.yx;
		float grain = texture(boards, wood * vec2(.23, .294) + seed).r;
		float gap = lip(wood.y * (base == 19 ? 7.91 : 6.17), base == 19 ? .087 : .038);
		c *= clamp(.523 + grain * 1.56, .56, 1.399) * (1. - gap * .57);
		rough = .576;
		spec = .227;
	} else if (base == 9 || base == 13) {
		vec2 st = UV;
		float ridges = quay_band(st.x * 4.77, .002 + fwidth(st.x) * 4.77, .158);
		float line = quay_band(st.y * 3.28, .002 + fwidth(st.y) * 3.28, .061);
		vec3 patina = texture(tile, st * vec2(.307, .373)).rgb;
		c *= clamp(.57 + patina.r * 2.81, .521, 1.414) * (1. - line * .174 + ridges * .116);
		if (dist < 226.) {
			vec2 b0 = fract(st * vec2(4.77, 3.28) + .5) - .5;
			float sherd = quay_hash(floor(st * vec2(4.77, 3.28) + .5) + seed);
			c *= mix(.938, 1.076, sherd);
			fine_normal = vec2(sin(6.283 * b0.x) * .183, -.21 * exp(-abs(b0.y) * 12.)) *
			              (1. - smoothstep(73., 187., dist));
		}
		c *= base == 9 ? .737 : .784;
		rough = base == 9 ? .763 : .71;
		spec = .156;
	} else if (base == 10 || base == 11) {
		float seam = quay_band(UV.x * 2.332, .002 + fwidth(UV.x) * 2.332, .047);
		float grit = texture(render_sand, m * .224 + phase).r;
		c *= base == 10 ? (.919 + .159 * grit - .311 * seam) : .796 + .21 * grit;
		vec2 stains = texture(sandstone, world.xz * .073 + phase).rg;
		c *= .692 + .173 * stains.x - .092 * stains.y;
		c *= mix(1., .937, quay_band(UV.y * .194, .003 + fwidth(UV.y) * .194, .019));
		rough = base == 10 ? .36 + .12 * grit : .76;
		spec = base == 10 ? .4 : .125;
	} else if (base == 12) {
		float grid = max(lip(UV.x + .5, .022), lip(UV.y + .5, .015));
		c *= .46;
		c = mix(c, vec3(.26, .271, .285), grid);
		rough = .273;
		spec = .34;
		e = quay_sky(reflect(-V, face), 3.47) * vec3(.049, .076, .126);
	} else if (base == 14 || base == 40) {
		// Shallow courtyards reflect their own sky. This is separate from the
		// navigable harbour and never contributes to gameplay collision.
		vec2 cell = world.xz * 4.597;
		vec2 nn =
		    vec2(sin(cell.x + sin(cell.y * 1.81) + TIME * .671), cos(cell.y + cos(TIME * .57 - cell.x)));
		nn += .317 * vec2(sin(1.38 * cell.x + 1.17 * cell.y + TIME * 1.49),
		                  sin(.817 * cell.x + 1.87 * cell.y - TIME * 1.248));
		vec3 wave = normalize(face + vec3(nn.x, .0, nn.y) * .032);
		if (base == 40) {
			// Painted black T on the floor, seen through a slightly disturbed
			// surface. Eight 50 m lanes. The lane ropes are separate geometry.
			vec2 race = UV + .033 * nn;
			vec2 px = max(vec2(.001), fwidth(race));
			float wall = min(50. - race.x, race.x);
			float across = abs(fract(race.y) - .5);
			float stroke = 1. - smoothstep(.041, .05 + .693 * px.y, across);
			float goal = (1. - smoothstep(.074, .084 + .676 * px.x, abs(wall - 1.91))) *
			             (1. - smoothstep(.211, .238 + px.y * .471, across));
			float grout = max(lip(race.x * 3., .021), lip(race.y * 6.24, .021));
			c = mix(c, vec3(.018, .116, .189), .932 * max(goal, stroke * smoothstep(1.88, 1.951, wall)));
			c *= .917 + .093 * smoothstep(.04, .47, wall) - .158 * grout;
		}
		float shimmer = abs(nn.x + .331 * nn.y) * abs(nn.y - .206 * nn.x);
		c *= 1. + .256 * (1. - smoothstep(.0, .098, shimmer)) * (1. - smoothstep(43., 137., dist));
		vec3 R = reflect(-V, wave);
		float F = pow(max(.0, 1. - dot(wave, V)), 3.);
		c *= .47;
		e = c * .42 + quay_sky(R, 2.54) * (.133 + .43 * F);
		rough = .16;
		spec = .66;
	} else if (base == 15 || base == 17) {
		vec3 g = texture(grass, m * .22 + seed).rgb;
		c *= clamp(.629 + g.g * 2.018, .651, 1.423);
		rough = .943;
		spec = .069;
	} else if (base == 16) {
		float seam = max(lip(m.x * 1.366, .012), lip(m.y * 1.92, .02));
		c *= .881 + .134 * texture(render_sand, m * .53).g - .211 * seam;
		rough = .543;
	}
	if (base == 31) {
		// Exposed sandstone terrace. The joints remain aligned in metres.
		vec2 Q = vec2(m.x * 1.184, m.y * 2.362);
		Q.x += .50 * floor(Q.y);
		vec2 edge = max(vec2(.001), fwidth(Q));
		float groove = max(quay_band(Q.x + .5, edge.x, .013), quay_band(Q.y + .5, edge.y, .025));
		vec3 block = texture(sandstone, m * vec2(.221, .277) + phase).rgb;
		float variation = quay_hash(floor(Q) + vec2(31., 85.));
		float rough_seam = smoothstep(.27, .79, block.r);
		float grit = texture(render_sand, m * .317 + seed).r;
		vec3 weather = vec3(.626, .701, .563);
		float height = textureLod(heights, quay_uv(world), .154).a * 255.;
		float root = 1. - smoothstep(-.021, .832, (world.y - height) + .47 * (grit - .68));
		float seep = pow(abs(sin(.87 * m.x + seed * 6.14 + .72 * grit)), 9.);
		float stain = clamp(.507 * root + .197 * seep, .0, 1.);
		c *= clamp(.397 + block.g * 1.947, .398, 1.512) * (.879 + .219 * variation);
		c *= mix(vec3(.958), weather, stain) * (1. - groove * .351);
		c *= .928 + .129 * rough_seam;
		rough = .869 - .203 * stain;
		spec = .183;
	} else if (base == 32) {
		vec2 v = m * vec2(.576, .551);
		vec3 cover = texture(grass, v + seed).rgb;
		float leaf = texture(grass, v * 2.52 + phase).g;
		vec2 nd = texture(pits, v * 1.21).rg - .5;
		vec3 tips = texture(hedge_texture, v * .824 + nd * .125 + vec2(seed * .7, -.216 * seed)).rgb;
		float tuft = smoothstep(.028, .281, tips.g + .557 * leaf);
		vec3 leaf_tint = mix(vec3(.019, .031, .012), vec3(.091, .133, .056), tuft);
		c = mix(c, leaf_tint, .59) * clamp(.36 + 2.93 * cover.g + 1.88 * leaf, .418, 1.586);
		c *= .68 + tuft * .693;
		e += c * (.112 + .317 * tuft);
		fine_normal = nd * 1.57 + vec2(tips.g - leaf, cover.g - tips.r) * .983;
		rough = .939;
		spec = .086;
	} else if (base == 35) {
		float ripple = texture(render_sand, m * 2.9).r;
		c *= .883 + ripple * .162;
		e += c * .061;
		rough = .756;
	}
	if ((k >= 20 && k < 26) || k == 8) {
		// The same sliding doors continue behind the modelled balustrade.
		int kind = k == 8 ? 3 : int(parcel.y + .1);
		vec2 aa = max(fwidth(UV), vec2(.0001));
		vec2 cell = fract(UV);
		vec2 tile_id = floor(UV) + vec2(seed * 3.47);
		float roll = quay_hash(tile_id);
		float shadeRoof = clamp((.982 - parcel.z) * 4.25, .0, 1.);
		float down = kind == 1 ? .246 : (kind == 5 ? .399 : (kind == 4 ? .123 : .039));
		float top = kind == 1 ? .855 : (kind == 5 ? .783 : .871);
		float band = kind == 1 ? .281 : (kind == 5 ? .227 : (kind == 3 ? .449 : .392));
		if (kind == 6) {
			band = .334;
			down = .066;
			top = .841;
		}
		if (kind == 7) {
			band = .262;
			down = .229;
			top = .823;
		}
		if (kind == 8) {
			band = .399;
			down = .238;
			top = .824;
		}
		float u = quay_band(UV.x, aa.x, band);
		float v = quay_band(UV.y + .5 - (top + down) * .5, aa.y, (top - down) * .5);
		float frame = quay_band(UV.x, aa.x, band + .024) *
		              quay_band(UV.y + .5 - (top + down) * .5, aa.y, (top - down) * .5 + .023);
		float leaf = kind == 1 || kind == 5 || kind == 7 ? 2. : (kind == 3 || kind == 8 ? 4. : 3.);
		float s = (UV.x + band - .5) * leaf / (band * 2.);
		float post = quay_band(s + .5, max(.001, aa.x * leaf / (band * 2.)), .019);
		float slider = 1. - post * .935;
		if (kind == 1 && seed > .36)
			slider *= 1. - .78 * quay_band(UV.y - .192, aa.y, .012);
		if (kind == 7) {
			slider *= 1. - .959 * quay_band(UV.y - .035, aa.y, .0184);
			slider *= 1. - .537 * quay_band(s * 2. + .5, aa.x * 3.78, .036);
		}
		if (kind == 6 && seed > .38)
			slider *= 1. - .892 * quay_band(UV.y - .193, aa.y, .014);
		float pane = u * v * slider;
		float thickness = quay_band(UV.y - (down - .52), aa.y, .019) * u;
		float shelf = quay_band(UV.y - (top - .453), aa.y, .106);
		a *= 1. - shelf * .203 * (1. - far);
		// Small returns under the lintel, the masonry reveals and joint seals
		// are tied to the exact bay proportions on the CPU.
		float x_side = abs(cell.x - .5) - band;
		float by = cell.y - down;
		float opening = smoothstep(-.112, -.003, x_side) * v;
		float footshade = exp(-abs(by) * 13.) * u;
		a *= 1. - (.181 * footshade + .266 * opening * frame) * (1. - far);
		float runoff = texture(render_sand, vec2(m.x * .397, m.y * .024) + phase).g;
		float streak = smoothstep(.036, .197, runoff) * .197;
		c *= 1. - streak * smoothstep(.002, .215, down - cell.y) * smoothstep(.312, .449, abs(cell.x - .5));
		c *= .893 + .084 * seed;
		float ledge = quay_band(UV.y - .491, aa.y, .013);
		c *= 1. - ledge * .139 * (1. - far);
		a *= .709 + .292 * parcel.z;
		vec3 metal = mix(vec3(.022, .025, .029), vec3(.567, .565, .54), parcel.w);
		c = mix(c, metal * .764, frame * .941);
		c = mix(c, vec3(.545, .521, .453), thickness * .61);
		if (pane > .002) {
			float angle = max(.072, dot(face, V));
			float outband = max(0., (cell.y - down) / max(.03, top - down));
			float eclipse = shadeRoof * smoothstep(.13, .996, outband);
			float reveal = 1. - smoothstep(.015, .111, band - abs(cell.x - .5));
			float alcove = 1. - .482 * eclipse - .287 * (1. - parcel.z);
			alcove *= 1. - .338 * reveal * (1. - far);
			float f = pow(1. - angle, 4.);
			vec3 refl = reflect(-V, face);
			refl.y += .009 * (quay_hash(vec2(floor(s), tile_id.x)) - .5);
			vec3 outside = mix(vec3(.029, .058, .074), vec3(.18, .259, .318), smoothstep(-.052, .18, refl.y));
			vec3 within = vec3(.038, .031, .024);
			if (dist < 588.) {
				vec3 surf = quay_reflection(world, refl, face, dist, seed);
				outside = mix(surf, outside, far);
				vec2 xy = (cell - vec2(.5 - band, down)) / vec2(2. * band, top - down);
				vec2 shift = vec2(dot(V, tangent), V.y) / angle;
				// Coprime advances on consecutive bays. The next room and the
				// one directly upstairs cannot both select this room.
				float advance = seed > .51 ? 5. : 7.;
				vec2 bay = floor(UV);
				float key = mod(floor(seed * 295.7) + bay.x * advance + bay.y * (seed > .23 ? 4. : 3.), 12.);
				if (kind == 5)
					key = mod(key + 2., 12.);
				float roomtone = quay_hash(tile_id + vec2(91.3, 4.4));
				vec2 ray = shift * vec2(.41, -.58) * (.89 + .365 * roll);
				float ld = log2(max(.19, max(aa.x * 268. / band, aa.y * 298. / (top - down))));
				within = sample_interior(interior, vec2(3., 4.), key, xy, ray, fract(seed * 3.57 + roll), ld);
				float sceneEV = mix(.42, .779, roomtone);
				if (key == 6.)
					sceneEV *= .674;
				within *= sceneEV * (.888 + .169 * roll);
				within = mix(vec3(dot(within, vec3(.201, .713, .086))), within, .762 + .181 * sunward.w);
				float blind = step(.611, quay_hash(tile_id + vec2(4., 8.)));
				float part = smoothstep(.966 * roll - .12, .966 * roll - .104, xy.y) * blind;
				float slat = quay_band(xy.y * 31., aa.y * 31., .227);
				vec3 linen = mix(vec3(.47, .425, .355), vec3(.094, .089, .081), roll);
				within = mix(within, linen * (.74 + .238 * slat), part * .793);
				float pleat = abs(sin((xy.x + roll) * 124.));
				float overlap = .053 + .147 * roll;
				float curtain =
				    (1. - smoothstep(overlap * .442, overlap, min(xy.x, 1. - xy.x))) * step(.342, roll);
				within = mix(within, linen * (.478 + .419 * pleat), curtain * .78);
			}
			float cool = (.034 + .124 * quay_hash(tile_id + vec2(4., 3.)) + .229 * f) * alcove;
			float gloss = quay_hash(vec2(seed, 2.63));
			cool *= .63 + .55 * gloss;
			vec3 water_hue = mix(vec3(.625, .707, .674), vec3(.835, .832, .817), seed);
			float pane_id = quay_hash(vec2(floor(s), seed));
			vec3 fade_tint = mix(vec3(.815, .814, .701), vec3(.888, .98, .964), gloss);
			water_hue *= fade_tint;
			cool *= .827 + .294 * pane_id;
			vec3 deep = mix(vec3(.069, .066, .054), vec3(.111, .129, .119), seed);
			float switched = smoothstep(.584, .724, roll) * clamp(sunward.w, .0, 1.);
			vec3 lamp = (vec3(.021, .011, .004) +
			             pow(max(vec3(.0), within), vec3(.922)) * vec3(2.558, 1.956, 1.431)) *
			            switched;
			within *= 1. - sunward.w * .677 * (1. - switched);
			lamp = lamp / (1. + .287 * lamp);
			c = mix(c, .028 * deep + within * .204 * alcove, pane);
			e += (outside * water_hue * cool * (.72 + .284 * parcel.z) +
			      within * mix(.146, .449, roll) * alcove + lamp * .831 * alcove) *
			     pane;
			rough = mix(rough, .183 + .147 * pane_id, pane);
			spec = mix(spec, .165 * alcove, pane);
		}
	}
	float wall_openness = 1. - clamp(sunward.w, .0, 1.);
	if (dist < 398. && base != 14) {
		float ground = textureLod(heights, quay_uv(world), .24).a * 255.;
		float contact = smoothstep(.083, 2.275, world.y - ground);
		float indirect = max(.0, ground_cover(world, dist).r - .0627451) * 1.062;
		a *= mix(.84 - .41 * indirect, 1., contact);
		e *= mix(.79 - .188 * indirect, 1., contact);
		wall_openness *= mix(.7 - .4 * indirect, 1., contact);
	}
	c *= cloud_cover(world) * a * (1. - .127 * reflected_weather.x);
	if (base != 14 && base != 40 && base != 12)
		e += ground_bounce(c, face, wall_openness);
	NORMAL = normalize(n + mat3(VIEW_MATRIX) * (tangent * fine_normal.x + up * fine_normal.y));
	ALBEDO = c;
	EMISSION = e + vec3(.0023, .0036, .004);
	ROUGHNESS = rough;
	SPECULAR = spec;
}
