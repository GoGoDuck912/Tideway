shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/plots.gdshaderinc"
#include "res://shaders/include/tideline.gdshaderinc"
uniform sampler2D grove_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D cover_map : source_color, filter_linear_mipmap, repeat_disable;
// AHD elevations in metres. Tilt the bedding across the entire harbour,
// independently of the geometry seams or the orientation of any rock.
uniform sampler2D quartz : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D spall : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grains : filter_linear_mipmap, repeat_enable;
uniform sampler2D joints : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf : source_color, filter_linear_mipmap, repeat_enable;
global uniform vec4 reflected_weather;
global uniform vec4 sun_radiance;
varying vec3 where;
varying vec3 pigment;
varying float crag;
varying flat float honed;

void vertex() {
	where = VERTEX;
	pigment = pow(CUSTOM0.rgb, vec3(2.2));
	crag = step(.132, CUSTOM0.a);
	honed = 1. - step(.0017, abs(CUSTOM1.g - 197. / 255.));
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	if (honed > .5) {
		// Preserve broken faces at a fault. Ease the shading only across
		// connected edges on the weathered sandstone, never on the seawall.
		vec3 joined = dot(n, NORMAL) < .0 ? -NORMAL : NORMAL;
		n = normalize(mix(n, joined, .63 * smoothstep(.12, .733, dot(n, joined))));
	}
	vec3 N = normalize(mat3(INV_VIEW_MATRIX) * n);
	float L = length(VERTEX);
	float mid = smoothstep(165., 875., L);
	float far = smoothstep(1402., 5400., L);
	vec3 p = where;
	// Joint scale of about 4–14 metres, dark channel erosion at ~80m.
	vec2 axis = vec2(-.578, .816);
	vec2 big = vec2(dot(axis, p.xz), dot(vec2(axis.y, -axis.x), p.xz));
	vec3 wash = texture(joints, big * .004536).rgb;
	vec3 field = texture(joints, p.xz * .01784).bgr;
	float dip = -p.y + .0268 * p.x - .0385 * p.z - .61 * wash.r - .35 * field.r;
	vec3 q = vec3(p.x, dip, p.z);
	vec3 w = pow(abs(N), vec3(4.149));
	w /= max(.0001, dot(w, vec3(1.)));
	vec2 metres = vec2(.0171, .0246);
	vec3 beds = texture(joints, q.zy * metres).rgb * w.x;
	beds += texture(joints, q.xy * metres).rgb * w.z + field * w.y;
	vec2 span = vec2(dot(axis, p.xz), .73 * dip) + field.gr * .651;
	vec3 scale = texture(joints, span * vec2(.00661, .00987)).rgb;
	vec2 uv = (w.z > w.x ? q.xy : q.zy);
	if (w.y > .59)
		uv = p.xz;
	uv = uv * vec2(.091, .149) + wash.rb * .087 + field.rg * .054;
	vec3 stone = texture(quartz, uv).rgb;
	vec3 grit = texture(spall, uv * vec2(1.983, 1.562)).rgb;
	vec2 b = texture(normal_map, uv).rg * 2. - 1.;
	vec2 c = texture(grains, uv * vec2(1.983, 1.562)).rg * 2. - 1.;
	float wave = scale.g * .313 + wash.b * .358 + beds.g * .262 + grit.r * .124;
	float stain = smoothstep(.346, .68, wave);
	float wet_face = .38 * wash.g + .27 * scale.b + .386 * beds.b;
	float pit = smoothstep(.132, .77, mix(scale.r, beds.r, .618));
	// Silicified ledges retain light; dripping water darkens the uprights.
	vec3 sandstone = mix(vec3(.312, .233, .162), vec3(.204, .146, .099), stain);
	sandstone = mix(sandstone, vec3(.152, .145, .138), smoothstep(.488, .713, wet_face));
	float lift = .549 + 1.04 * pit;
	// a second, finer albedo octave so slabs keep grain at 20-300 m.
	float quartz_detail = texture(quartz, uv * vec2(3.71, 3.37) + .37).g;
	lift *= mix(1., .52 + 1.55 * quartz_detail, 1. - smoothstep(160., 520., L));
	vec3 body = sandstone * (.304 + 1.62 * stone + .606 * grit) * lift;
	body *= mix(.335, 1.475, smoothstep(.139, .648, wet_face));
	body *= mix(.72, 1.29, smoothstep(.28, .73, scale.r));
	vec3 mineral = clamp(pigment * vec3(2.53, 3.206, 4.701), vec3(.171), vec3(1.522));
	body *= mix(vec3(.907, .952, 1.05), mineral, crag);
	// Hawkesbury sandstone is pale honey / cream-grey. Pull the clay
	// orange back, keep iron only as local staining, and let the exposed
	// tops and drip lines weather to grey-black.
	float luma = dot(body, vec3(.3, .59, .11));
	float iron = smoothstep(.5, .78, .55 * scale.g + .5 * beds.r + .25 * grit.r);
	body = mix(vec3(luma) * vec3(1.15, 1.02, .74), body, .4 + .45 * iron) * 1.38;
	float crust = smoothstep(.3, .95, N.y + .9 * (field.g - .45) + .7 * (grit.g - .3)) *
	              (.45 + .55 * smoothstep(.2, .55, wash.g));
	crust = max(crust, .7 * smoothstep(.55, .8, wet_face + .25 * grit.g));
	body = mix(body, vec3(luma) * vec3(.68, .66, .62) + vec3(.012),
	           .5 * crust * mix(1., mix(.45, 1., smoothstep(.3, .55, N.y)), smoothstep(300., 900., L)));
	float near = 1. - smoothstep(120., 420., L);
	if (near > .0) {
		// Crisp bedding partings and blocky vertical joints at 20-300 m.
		float bed = dip * .83 + .9 * scale.r;
		float part = 1. - smoothstep(.0, .035 + 1.5 * fwidth(bed), abs(fract(bed) - .5));
		float along = dot(axis, p.xz) * .21 + floor(bed) * .37 + .35 * wash.r;
		float jw = fwidth(along);
		float joint = (1. - smoothstep(.0, .02 + 1.5 * jw, abs(fract(along) - .5))) *
		              step(.45, fract(floor(along) * .618 + floor(bed) * .37));
		float cut = max(part * smoothstep(.2, .5, beds.g + .2), joint * (1. - smoothstep(.2, .6, jw))) *
		            (1. - smoothstep(.45, .8, N.y));
		body *= 1. - .75 * cut * near;
	}
	float floor_light = smoothstep(.747, 6.131, p.y);
	body *= .67 + .33 * floor_light;
	float soil = (1. - crag) * smoothstep(.167, .721, UV.x + .302 * field.r + .52 * wash.b - .289) *
	             smoothstep(.117, .572, N.y);
	vec2 st = p.xz * .0947;
	vec3 leaves = texture(turf, st).rgb;
	vec3 green = mix(vec3(.096, .078, .032), vec3(.119, .154, .071),
	                 smoothstep(.259, .59, .37 * field.g + .62 * wash.b));
	// bush headland tops carry heath and leaf litter under the crowns,
	// not lawn. Same metre mapping as the base terrain canopy raster.
	vec2 bank_uv = (p.xz + vec2(4450., 9500.)) / vec2(14852., 12552.);
	float canopy = smoothstep(.024, .729, texture(cover_map, bank_uv).a);
	float root = texture(grove_texture, bank_uv).r;
	float bush = max(canopy, smoothstep(.1, .8, root));
	vec3 heath =
	    mix(vec3(.058, .056, .03), vec3(.05, .068, .034), smoothstep(.2, .6, field.g + .4 * wash.b - .2));
	green = mix(green, heath, .86);
	green = mix(green, mix(vec3(.019, .035, .024), vec3(.06, .082, .05), smoothstep(.1, .5, leaves.g)),
	            .8 * bush);
	soil = max(soil, (1. - crag) * .9 * bush * smoothstep(.62, .9, N.y) * smoothstep(1.6, 3.4, p.y));
	vec3 hit = mix(body, green * (.4 + 2.2 * leaves + .633 * grit.r), soil);
	hit *= 1. - .45 * soil * smoothstep(.14, .9, root);
	float occlusion = (1. - .738 * clamp(UV.y, .0, 1.));
	if (crag > .5)
		occlusion = clamp(UV.x, .26, 1.);
	float line = p.y + .357 * beds.b + .249 * grit.r - .306;
	float splash = 1. - smoothstep(.312, 1.158, line);
	float tide =
	    1. - smoothstep(-.118, .679, line + .056 * cos(2.361 * reflected_weather.z + p.x * 1.793 + p.z));
	hit *= mix(vec3(1.), vec3(.50, .575, .456), splash);
	float wet;
	hit = mix(hit * mix(vec3(1.), vec3(.209, .309, .331), tide),
	          shore_wetness(hit, line * .8 + .02, clamp(.55 * grit.g + .9 * beds.r, 0., 1.), wet),
	          .94 * (1. - .7 * smoothstep(.5, .85, N.y)));
	hit *= .63 + .37 * smoothstep(-.423, .245, N.y);
	if (honed > .5) {
		float macro = smoothstep(-.17, .81, N.y + 1.79 * (grit.r - .25) + .27 * (wash.r - .4));
		float shrub = smoothstep(.88, 2.81, p.y + .375 * wash.b) *
		              smoothstep(.356, .637, field.r * .43 + scale.b * .35 + leaves.g * .41);
		float fissure = smoothstep(.625, .839, .616 * beds.b + .353 * scale.g + .198 * wash.r - .12 * grit.b);
		float tone = .832 + .62 * grit.g + .136 * c.x;
		hit *= tone * (1. - .51 * fissure);
		hit = mix(hit, green * (.511 + 2.23 * leaves + .389 * stone), .71 * macro * shrub);
		float tide_edge = 1. - smoothstep(.064, .289, abs(line - .246 + grit.r * .306));
		hit += vec3(.069, .074, .055) * tide_edge * smoothstep(.1, .45, grit.g);
	}
	vec2 detail = mix(b, c, .37);
	vec3 tangent = w.y > .58 ? vec3(detail.x, .0, detail.y)
	                         : (w.x > w.z ? vec3(.0, detail.y, detail.x) : vec3(detail.x, detail.y, .0));
	N = normalize(N + tangent * mix(.448, .142, mid));
	float close = 1. - smoothstep(18., 150., L);
	if (close > .0) {
		vec2 rock_noise = texture(grains, uv * vec2(8.31, 6.57)).rg * 2. - 1.;
		vec3 rock_detail = w.y > .58 ? vec3(rock_noise.x, .0, rock_noise.y)
		                             : (w.x > w.z ? vec3(.0, rock_noise.y, rock_noise.x)
		                                          : vec3(rock_noise.x, rock_noise.y, .0));
		N = normalize(N + (tangent * .3 + rock_detail * .42) * close);
	}
	NORMAL = mat3(VIEW_MATRIX) * N;
	vec3 base = greenbelt(hit, p, length(VERTEX), abs(N.y)) * cloud_cover(p) * occlusion;
	ALBEDO = base * (1. - .211 * far);
	float water = .47 + .219 * cos(dot(p.xz, vec2(.59, 1.13)) + .924 * reflected_weather.z) +
	              .215 * sin(2.18 * p.x + .965 * p.z - 1.763 * reflected_weather.z);
	EMISSION = vec3(.0042, .0054, .0064) + vec3(.131, .174, .215) * far;
	EMISSION += base * (vec3(.065, .085, .115) * (.41 + .59 * mid) + vec3(.19, .41, .48) * splash * water);
	ROUGHNESS = .836 - .293 * tide - .114 * reflected_weather.x;
	SPECULAR = .204 + .166 * tide;
}
