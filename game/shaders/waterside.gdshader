shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/tideline.gdshaderinc"
#include "res://shaders/include/cutwater.gdshaderinc"
#include "res://shaders/include/roomsection.gdshaderinc"
uniform sampler2D masonry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roofing : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rooms : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D metal : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D finish : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/include/ground_bounce.gdshaderinc"
varying vec3 p;
varying flat vec4 tone;
varying flat vec4 parcel;

void vertex() {
	p = VERTEX;
	tone = vec4(pow(CUSTOM0.rgb, vec3(2.2)), floor(CUSTOM0.a * 255. + .5));
	parcel = floor(CUSTOM1 * 255. + .5);
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < .0)
		n = -n;
	NORMAL = n;
	vec3 N = normalize(mat3(INV_VIEW_MATRIX) * n);
	vec3 V = mat3(INV_VIEW_MATRIX) * VIEW;
	float l = length(VERTEX);
	int k = int(tone.a + .05);
	vec3 c = tone.rgb;
	float shade = 1.;
	vec3 glow = vec3(.0);
	float spec = .194;
	float surface = .781;
	vec3 tangent = normalize(vec3(-N.z, .0001, N.x));
	float seed = parcel.x * (1. / 255.);
	float bays = parcel.y;
	float levels = parcel.z;
	float wide = parcel.w;
	float late = sunward.w;
	vec4 site = textureLod(heights, quay_uv(p + N * 2.54), .67);
	vec2 masonry_uv = vec2(dot(p, tangent), -p.y) * vec2(.38, .51);
	vec2 aa = max(vec2(.0009), fwidth(UV));
	float far = smoothstep(404., 918., l);
	if (k > 0 && k < 10) {
		float ex = clamp(UV.y, .0, levels);
		float base = 1. - smoothstep(-.127, .09, UV.y);
		float count = step(1., bays);
		vec2 bay = floor(UV);
		vec2 tile = fract(UV);
		float edge = min(tile.x, 1. - tile.x);
		float jitter = quay_hash(bay + vec2(parcel.x, levels));
		float pick = fract(seed * 7.51);
		bool glasshouse = k == 5 || k == 6;
		float m = glasshouse ? .393 + .053 * pick : (k == 4 || k == 3 ? .34 : .213 + .064 * pick);
		float column = quay_band(UV.x, aa.x, m);
		float head = quay_band(UV.y - .062, aa.y, glasshouse ? .402 : (k == 3 || k == 4 ? .318 : .235));
		float sill = quay_band(UV.y - .064, aa.y, glasshouse ? .44 : (k == 3 || k == 4 ? .35 : .28));
		float trim = quay_band(UV.x, aa.x, m + .036);
		float tint = .82 + .21 * seed;
		float metalwork = 0.;
		if (k == 8) {
			column = quay_band(UV.x, aa.x, .371);
			if (seed < .417)
				head = quay_band(UV.y - .237, aa.y, .107);
			else
				head = quay_band(UV.y + .083, aa.y, .344);
			trim = column;
			sill = head;
			metalwork = .624;
			count *= step(2., bays);
		}
		float pane = column * head * count * (1. - base);
		float frame = trim * sill * count * (1. - base);
		float dots = quay_band(UV.x, aa.x, .0091) * .754;
		float thin = quay_band(UV.x * 2., aa.x * 2., .012) * .87;
		if (k == 1 || k == 7)
			pane *= 1. - .75 * dots;
		else
			pane *= 1. - dots * .74 - thin * .44;
		if (l < 925.) {
			vec3 grit = texture(finish, masonry_uv * .461).rgb;
			float rain = clamp(grit.g * 1.51 + .69, .69, 1.211);
			if (k == 1 || k == 7 || k == 4 && pick > .48) {
				vec3 brick = texture(masonry, masonry_uv).rgb;
				c *= clamp(brick.g * 3.62 + .584, .34, 1.42);
			} else if (k == 2 || k == 8 || k == 9) {
				float laps = k == 2 ? p.y * 5.1 : dot(tangent, p) * 4.124;
				float lap = quay_band(laps, max(.005, fwidth(laps)), .047);
				c *= .993 - .264 * lap;
			}
			c *= mix(rain, 1., far);
		}
		// Dark top of a room, creamy sill and the shadow underneath an eave.
		float floor_lip = quay_band(UV.y + .5, aa.y, .036);
		float shade_top = quay_band(UV.y - .38, aa.y, .118);
		float fascia = 1. - smoothstep(.061 - max(.011, aa.y), .061 + aa.y, levels - UV.y);
		float seat = min(UV.x, bays - UV.x);
		float flank = 1. - smoothstep(.036 - aa.x, .036 + aa.x, seat);
		if (glasshouse || k == 3 || k == 4) {
			vec3 linen =
			    mix(vec3(.377, .313, .217), vec3(.714, .68, .62), smoothstep(.17, .743, fract(seed * 1.94)));
			float pilaster = quay_band((UV.x - 1.5) * .3333, aa.x * .333, .023);
			c = mix(c, linen, max(.213 * flank, .34 * pilaster));
			c = mix(c, mix(vec3(.031, .039, .04), linen, step(.326, seed)), floor_lip * .86);
			shade *= 1. - .247 * shade_top;
		}
		c *= 1. - .42 * fascia * (1. - far);
		c = mix(c, c * .48 + .021, base);
		c = mix(c, mix(vec3(.027, .032, .034), vec3(.694, .642, .587), step(.614, pick)), frame * .89);
		// Perspective into twelve residential rooms. Independent block selection
		// keeps light falloff continuous at the corner of a window reveal.
		if (pane > .016) {
			vec3 reflection = reflect(-V, N);
			float facing = max(.074, dot(V, N));
			float fresnel = pow(1. - facing, 4.);
			vec3 inside = mix(vec3(.034, .038, .03), vec3(.079, .073, .057), jitter);
			vec3 outer =
			    mix(vec3(.051, .077, .102), vec3(.142, .195, .225), smoothstep(-.064, .242, reflection.y));
			if (l < 978.) {
				float wobble = (jitter - .5) * .049;
				reflection = normalize(reflection + N * wobble + vec3(.0, .429 * wobble, .0));
				outer = mix(quay_reflection(p, reflection, N, l, jitter), outer, far);
				vec2 sight = vec2(dot(V, tangent), V.y) / facing;
				float index = mod(floor(127.83 * seed) + bay.x * (seed > .371 ? 5. : 7.) + bay.y * 3., 12.);
				float ld = log2(max(.11, max(aa.x * 408., aa.y * 306.)));
				vec3 back =
				    sample_interior(rooms, vec2(3., 4.), index, tile, -sight * vec2(.403, .544), pick, ld);
				vec3 inner = back * (.484 + pick * .21) + vec3(.004);
				float shut = smoothstep(.67, .756, quay_hash(bay + vec2(seed, 4.)));
				float slats = quay_band(UV.y * 21., 21. * aa.y, .27);
				inner = mix(inner, vec3(.178, .164, .125) * (.613 + .44 * slats), shut * .656);
				inside = mix(inner, inside, far);
			}
			float powered = step(.791, jitter);
			vec3 room_lit = (vec3(.013, .008, .003) +
			                 inside * mix(vec3(2.379, 1.713, 1.093), vec3(1.739, 1.614, 1.234), seed)) *
			                powered * late;
			vec3 green = mix(vec3(.43, .68, .636), vec3(.498, .679, .879), pick);
			float amount = .076 + .084 * pick + .267 * fresnel;
			if (k == 6)
				amount += .142;
			float sheltered = glasshouse ? .536 + .307 * pick : .86;
			glow += (outer * green * amount * sheltered + inside * .321 + room_lit * .79) * pane;
			c = mix(c, vec3(.0097, .017, .021) + inside * .116, pane);
			surface = mix(surface, .288, pane);
			spec = mix(spec, .237, pane);
		}
		shade *= mix(.68, 1., smoothstep(-.241, 1.43, UV.y));
		if (k == 8)
			spec += metalwork * .12;
		float occluded = 1. - smoothstep(.0, 11.44, p.y - site.r * 255. + 2.1);
		shade *= 1. - .227 * occluded * site.b;
		if (l < 1021.) {
			vec3 s = p + N * 3.717 + sunward.xyz * 10.45;
			float h = textureLod(heights, quay_uv(s), .194).r * 255.;
			shade *= 1. - .287 * smoothstep(1., 6., h - s.y);
		}
	} else {
		if (k == 10 || k == 13) {
			vec2 uv = abs(N.y) > .979 ? p.xz : vec2(dot(p, tangent), dot(p.xz, N.xz) * 1.7 + p.y);
			vec3 cement = texture(roofing, uv * vec2(.327, .411)).rgb;
			c *= clamp(.46 + cement.r * 2.54, .536, 1.444);
			c *= .891;
		} else if (k == 12) {
			float ridges = quay_band(p.x * 4.85, max(.002, fwidth(p.x) * 4.85), .118);
			c *= .941 - .356 * ridges;
			c *= .743 + texture(metal, p.xz * .126).r;
			spec = .342;
			surface = .576;
		} else if (k == 11) {
			c *= .449 + texture(finish, p.xz * .081).g * .854;
		}
	}
	if (p.y < 2.3) {
		vec2 tidal_factors = tidal_grain(p, l);
		float surface_wetness;
		c = mix(c, shore_wetness(c, p.y + tidal_factors.x, tidal_factors.y, surface_wetness),
		        1. - smoothstep(.6, .9, N.y));
	}
	c *= mix(1., .82, reflected_weather.x) * shade;
	surface -= .132 * reflected_weather.x;
	c *= cloud_cover(p);
	float veil = smoothstep(1983., 7190., l);
	ALBEDO = c * (1. - veil * .476);
	EMISSION = glow + vec3(.0036, .0048, .0053) + vec3(.086, .116, .154) * veil +
	           ground_bounce(c, N, (1. - late) * (1. - veil) * mix(.6, 1., shade));
	ROUGHNESS = surface;
	SPECULAR = spec;
}
