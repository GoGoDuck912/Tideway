shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/ground_bounce.gdshaderinc"
uniform sampler2DArray facade_layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skyline : filter_linear, repeat_enable;
uniform float late = 0.;
varying flat float construction;
varying vec3 stone;
varying vec3 pos;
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

void vertex() {
	pos = VERTEX;
	stone = pow(CUSTOM0.rgb, vec3(2.196));
	construction = floor(CUSTOM0.a * 255. + .5);
}

float lotto(vec2 q) {
	vec3 v = fract(q.xyx * vec3(.1439, .2179, .1795));
	v += dot(v, v.yzx + 29.19);
	return fract((v.y + v.x) * v.z);
}

void fragment() {
	vec3 paint = stone;
	vec3 surface = paint;
	float rough = .788;
	float shine = .157;
	vec3 light = vec3(0.);
	vec2 aa = fwidth(UV);
	if (construction >= 10.) {
		float count = construction - 13.;
		float floors = max(1., count - .82);
		vec2 key = floor(stone.rg * 255. + stone.b * vec2(54., 102.));
		vec3 sky = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		vec2 polar = vec2(atan(sky.x, -sky.z) / 6.2831853 + .5, acos(clamp(sky.y, -1., 1.)) / 3.141593);
		vec3 fill = clamp(textureLod(skyline, polar, 3.6).rgb, vec3(.0), vec3(.86));
		float window;
		surface = home_finish(UV, vec2(UV.x * 3.33, -pos.y), stone, key, 3.08 * floors,
		                      (floors - UV.y) * 3.08, late, fill, light, window);
		rough = mix(.79, .274, window);
		shine = .143 + .15 * window;
	} else {
		vec3 n = mat3(INV_VIEW_MATRIX) * NORMAL;
		vec2 dir = abs(n.x) > abs(n.z) ? UV.yx : UV;
		float facing = construction == 2. ? 3.42 : 1.35;
		vec2 tiles = dir * vec2(facing, 3.64);
		float show = 1. - smoothstep(.119, .56, max(aa.x, aa.y) * facing);
		vec2 grain = fract(tiles);
		float edge = smoothstep(.847, .965, grain.y);
		float drift = lotto(floor(tiles));
		float corrugation = cos(grain.x * 6.2831853);
		surface *= .974 + show * (.094 * corrugation - .268 * edge + .185 * (drift - .5));
		if (construction == 2.) {
			vec3 tile = texture(roof_map, dir / vec2(7.6, 3.32)).rgb;
			surface *= clamp(.554 + tile * vec3(1.19, 2.03, 3.25), vec3(.5), vec3(1.38));
		}
		surface *= .871;
		rough = construction == 1. ? .33 + .1 * drift : .76;
		if (construction == 1.)
			shine = .42;
	}
	surface *= horizon_exposure(pos, 1.04, CAMERA_POSITION_WORLD) * cloud_cover(pos);
	light += ground_bounce(surface, mat3(INV_VIEW_MATRIX) * NORMAL, 1. - late);
	ALBEDO = surface;
	ROUGHNESS = rough;
	SPECULAR = shine;
	EMISSION = light;
}
