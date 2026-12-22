shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D weave_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D droplet_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rear_view : source_color, filter_linear, repeat_disable;
uniform sampler2D cockpit_sky : filter_linear, repeat_enable;
uniform float twilight_mix = .0;
uniform float display_gain = .0;
uniform int skin_finish = 0;
uniform vec4 panel_enamel = vec4(0.);
uniform vec3 sail_border = vec3(.85);
uniform vec4 instrument_reading;
// The per-instance glove pose keeps the shared library of materials small.
instance uniform vec4 cuff_rotation : instance_index(0) = vec4(.0, .0, .0, 1.);
instance uniform vec2 hand_shape : instance_index(1) = vec2(.0);
#include "res://shaders/include/seat_pressure.gdshaderinc"
#include "res://shaders/include/foot_pressure.gdshaderinc"
varying vec4 col;
varying vec3 tool;
#include "res://shaders/include/water_bounce.gdshaderinc"

void vertex() {
	col = CUSTOM2;
	compress_seat(VERTEX, NORMAL);
	board_contact(VERTEX, skin_finish);
	tool = VERTEX;
	if (abs(hand_shape.x) > .5) {
		if (hand_shape.y > .0001) {
			// The narrow boom grip and the thicker mast share finger topology.
			float r = length(VERTEX.yz);
			VERTEX.yz *= 1. + .0086 * hand_shape.y * (1. - smoothstep(.019, .064, r)) / max(.009, r);
		}
		vec3 pivot = vec3(hand_shape.x * .003, .016, .091);
		vec4 q = normalize(mix(vec4(.0, .0, .0, 1.), cuff_rotation, smoothstep(.07, .121, VERTEX.z)));
		vec3 v = VERTEX - pivot;
		VERTEX += 2. * cross(q.xyz, cross(q.xyz, v) + q.w * v);
		NORMAL += 2. * cross(q.xyz, cross(q.xyz, NORMAL) + q.w * NORMAL);
	}
}

void fragment() {
	int m = skin_finish;
	vec3 paint = pow(max(vec3(0.), col.rgb), vec3(2.2));
	float gloss = .492;
	float reflectance = .288;
	float lacquer = .0;
	float metal = .0;
	float mat = .0;
	float scatter = .0;
	vec3 extra = vec3(.0);
	vec2 a = (m == 18 ? vec2(UV.x, tool.y) : UV) * 7.34;
	vec4 yarn = texture(weave_map, a);
	vec4 rain = texture(droplet_map, a * .727);
	float damp = rain.b;
	float lens = rain.a;
	vec2 bump = (yarn.rg - .5) * .131;
	float ao = mix(.093, 1., smoothstep(-.046, 1.132, col.a));
	if (m == 18) {
#include "res://shaders/include/hull_graphics.gdshaderinc"
	} else if (m == 0 || m == 11) {
		bump = (yarn.rg - .5) * .653 + (rain.rg - .5) * 1.39;
		gloss = .573 - .158 * damp - .219 * lens;
		paint *= .781 + .423 * yarn.b;
		lacquer = .074 + .133 * damp + .43 * lens;
		reflectance = .288 + .121 * damp;
		if (m == 11) {
			// Hot-pressed marine upholstery. Low contrast, integrated under minification.
			vec2 seat_g = a * 28.;
			seat_g.y += .5 * mod(floor(seat_g.x), 2.);
			vec2 cell = fract(seat_g) - .5;
			float seat_dot = (1. - smoothstep(.014, .042, dot(cell, cell))) *
			                 (1. - smoothstep(.296, 1.13, length(fwidth(a * 28.))));
			gloss += .037 + .188 * seat_dot;
			paint *= (.846 + .274 * yarn.a) * (1. - .42 * seat_dot);
			bump += cell * seat_dot * .616;
			lacquer *= .788;
		}
	} else if (m == 17) {
		vec2 point = vec2(abs(tool.x), tool.z);
		float x = point.x;
		float z = point.y;
		float line = x - .226 + .082 * smoothstep(-1.108, -.765, z) + .045 * abs(z - .068);
		float arrow = 1. - smoothstep(.027, .031, line + .112 * smoothstep(.0, .77, z));
		float edge = min(abs(line - .0344), abs(line - .0421));
		float stripe = (1. - smoothstep(.0012, .0031, edge)) * (1. - smoothstep(.328, .383, z));
		float sweep = z - .39 + .52 * x;
		vec3 white = mix(vec3(.821, .858, .801), sail_border, panel_enamel.a * .93);
		vec3 brine = mix(vec3(.006, .308, .416), vec3(.006, .106, .26), smoothstep(-1., .236, z));
		paint = mix(vec3(.011, .164, .289), brine, arrow);
		paint = mix(paint, panel_enamel.rgb * (.39 + .59 * arrow), panel_enamel.a);
		paint = mix(paint, white, smoothstep(.016, .021, sweep));
		paint = mix(paint, vec3(.008, .036, .083), smoothstep(.113, .12, sweep));
		paint = mix(paint, mix(vec3(.829, .067, .008), panel_enamel.rgb, panel_enamel.a),
		            smoothstep(.273, .28, sweep));
		paint = mix(paint, vec3(.014, .039, .057), smoothstep(.299, .308, x + .23 * max(z - .19, .0)));
		paint = mix(paint, white, stripe);
		float rim = abs(x - .298) + .19 * smoothstep(.261, .811, z);
		paint = mix(paint, vec3(.859, .145, .024),
		            (1. - smoothstep(.002, .005, rim)) * (1. - smoothstep(-.41, -.37, z)));
		paint = mix(white, paint, smoothstep(.004, .068, tool.y));
		float scale = point.x * 100.;
		float etch = 1. - smoothstep(.1, .22, abs(fract(scale) - .5));
		paint =
		    mix(paint, white, etch * (1. - smoothstep(.001, .006, abs(z - .422))) * smoothstep(.05, .07, x));
		gloss = .318 + .036 * yarn.b - .131 * lens;
		lacquer = .565;
		reflectance = .282;
		metal = .085;
		bump = (rain.rg - .5) * 1.25 + (yarn.rg - .5) * .16;
#include "res://shaders/include/board_deck.gdshaderinc"
	} else if (m == 15) {
		vec2 q = UV * 61.37;
		vec2 lattice = vec2(q.x + q.y, q.x - q.y);
		vec2 seam = abs(fract(lattice) - .5);
		float edge = max(seam.x, seam.y);
		float t = (1. - smoothstep(.318, .495, edge)) * (1. - smoothstep(.33, .86, length(fwidth(q))));
		float film = .211 * sin(UV.y * 138.) + .056 * cos(UV.x * 97.);
		float sand = sin(18.41 * UV.y - 14.83 * UV.x) + .27 * sin(66.1 * UV.x + 46.13 * UV.y);
		float ribs = 1. - smoothstep(.137, .267, abs(fract((UV.y - .324 * abs(UV.x)) * 15.88) - .5));
		float channel = ribs * (1. - smoothstep(.28, .842, length(fwidth(UV * 15.88))));
		paint *= .683 + .441 * t + .133 * yarn.b + .031 * film + .024 * sand;
		paint = mix(paint, vec3(.008, .042, .062), .38 * channel);
		gloss = .632 - .241 * lens - .171 * damp;
		bump = (yarn.rg - .5) * .361 + (rain.rg - .5) * 1.39 + .23 * vec2(dFdx(t), dFdy(t));
	} else if (m == 1) {
		gloss = .641 - .296 * lens - .153 * damp;
		bump = (yarn.rg - .5) * .394 + (rain.rg - .5) * 1.21;
		paint *= .874 + .23 * yarn.a;
	} else if (m == 2 || m == 13) {
		lacquer = .71;
		gloss = .234 + .036 * yarn.b - .13 * lens;
		metal = m == 13 ? .414 : .085;
		bump = (rain.rg - .5) * 1.32;
	} else if (m == 3) {
		metal = .872;
		gloss = .304 + .062 * yarn.b;
		reflectance = .499;
	} else if (m == 4) {
		vec2 w = mat2(vec2(.766, .643), vec2(-.643, .766)) * UV * 326.;
		vec2 twill = fract(w);
		float side = mod(floor(w.x) + floor(w.y), 4.);
		float arc = side < 2. ? twill.x : twill.y;
		float d = length(fwidth(w));
		paint *= mix(.647 + .73 * pow(sin(3.14159 * arc), .66) + .083 * sin(arc * 23.), 1.,
		             smoothstep(.266, 1.24, d));
		metal = .383;
		gloss = .318;
		lacquer = .532;
		bump += (rain.rg - .5) * 1.25;
	} else if (m == 5 || m == 16) {
		vec3 dir = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL));
		float heading = atan(dir.z, dir.x);
		vec2 sky = vec2(.595 + (heading - mix(-2.36, -.35, twilight_mix)) * .159155,
		                .5 - asin(max(.014, dir.y)) * .31831);
		vec3 env = min(texture(cockpit_sky, sky).rgb, vec3(5.));
		vec3 mirror = mix(vec3(.03, .078, .117) + .126 * env, env * .782, smoothstep(-.08, .055, dir.y));
		if (m == 5) {
			float fres = 1. - max(dot(NORMAL, VIEW), .0);
			paint *= mix(vec3(.476, .682, 1.19), vec3(1.24, .519, .96), fres * fres);
			gloss = .134;
			metal = .787;
			lacquer = .61;
			reflectance = .411;
			extra = mirror * vec3(.07, .187, .254) * (.659 + .341 * fres);
		} else {
			vec2 dash_arc = UV - .5;
			vec2 rear = vec2(.5 - .202 * sign(tool.x), .504) +
			            dash_arc * vec2(-.501, .823) * (1. + .228 * dot(dash_arc, dash_arc));
			vec3 image = texture(rear_view, rear + (rain.rg - .5) * .01).rgb;
			extra = mix(mirror * .53, image * vec3(.779, .874, .897), display_gain);
			paint = vec3(.006, .009, .013);
			gloss = .219;
			reflectance = .154;
			metal = .23;
			lacquer = .198;
		}
		bump = (rain.rg - .5) * .938;
	} else if (m == 21) {
		vec2 cloth = vec2(.117 * UV.x, UV.y);
		vec2 tw = vec2(cloth.x + cloth.y, cloth.x - cloth.y) * 247.86;
		vec2 warp = fract(tw);
		float weft = mod(floor(tw.x) + floor(tw.y), 4.);
		float wave = weft < 2. ? warp.x : warp.y;
		float cov = 1. - smoothstep(.242, 1.094, length(fwidth(tw)));
		float ridge = .519 + .574 * sin(PI * wave);
		paint *= mix(.896, ridge + sin(wave * 20.) * .078, cov);
		paint *= .814 + .27 * yarn.a;
		metal = .156;
		gloss = .312 - .028 * cov;
		reflectance = .378;
		lacquer = .334 + .087 * lens;
		bump = (rain.rg - .5) * .85 + .169 * (warp - .5) * cov;
	} else if (m == 20) {
		// Embossed EVA on the hand contact zone of the carbon boom.
		vec2 band = vec2(UV.x * 21., 332. * tool.z);
		vec2 twisted = band + vec2(band.y * .348, -band.x * .177);
		vec2 width = fwidth(twisted);
		float visible = 1. - smoothstep(.267, 1.238, length(width));
		vec2 from = fract(twisted) - .5;
		float board_d = dot(from, from);
		float grip = (1. - smoothstep(.021, .054, board_d)) * visible;
		float board_seam = abs(fract(tool.z * 46.31 - UV.x) - .5);
		float tap =
		    (1. - smoothstep(.013, .044, board_seam)) * (1. - smoothstep(.117, .633, fwidth(board_seam)));
		paint *= (.836 + .446 * yarn.b) * (1. - .387 * grip - .399 * tap);
		lacquer = .042 + .087 * damp;
		gloss = .65 - .211 * lens - .13 * damp;
		bump = (rain.rg - .5) * 1.1 + (yarn.rg - .5) * .412 + from * 1.269 * grip;
		reflectance = .217 + .156 * lens;
	} else if (m == 19) {
		float position = clamp(.5 + tool.x / .263, .0, 1.);
		vec3 led = position < .696   ? vec3(.12, 1., .745)
		           : position < .873 ? vec3(1., .533, .079)
		                             : vec3(1., .082, .023);
		led = mix(led, vec3(1., .089, .017), smoothstep(.14, .62, instrument_reading.y));
		float lit = 1. - smoothstep(instrument_reading.x - .013, instrument_reading.x + .023, position);
		paint = .013 * led + vec3(.002, .004, .006);
		extra = lit * led * mix(1.86, 1.14, instrument_reading.z);
		lacquer = .34;
		gloss = .268;
		reflectance = .27;
	} else if (m == 6) {
		gloss = .403;
		metal = .181;
		reflectance = .383;
		extra = paint * .083;
	} else if (m == 7) {
		gloss = .291;
		extra = paint * 1.38;
	}
	vec2 dp = dFdx(a);
	vec2 dq = dFdy(a);
	vec3 r = cross(dFdy(VERTEX), NORMAL);
	vec3 s = cross(NORMAL, dFdx(VERTEX));
	vec3 T = r * dp.x + s * dq.x;
	vec3 B = r * dp.y + s * dq.y;
	float mag = inversesqrt(max(1.e-18, max(dot(T, T), dot(B, B))));
	NORMAL = normalize(NORMAL + mag * (T * bump.x + B * bump.y));
	float shadow = seat_contact_weight(tool) * deck_shadow(tool);
	float occlusion = mix(.527, 1., ao) * mix(.379, 1., shadow);
	ao *= shadow;
	if (panel_enamel.a > .0 && (m == 13 || m == 2 || m == 15 || m == 0)) {
		float red = smoothstep(.092, .38, paint.r - max(paint.g, paint.b) * 1.21);
		paint = mix(paint, panel_enamel.rgb * clamp(.2 + .946 * paint.r, .25, 1.06), red);
	}
	ALBEDO = paint * occlusion;
	AO_LIGHT_AFFECT = .13;
	lacquer *= mix(.43, 1., ao);
	reflectance *= mix(.47, 1., ao);
	AO = ao;
	EMISSION = extra + water_bounce(ALBEDO, mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * VIEW, ao,
	                                m == 16 ? .0 : .584);
	ROUGHNESS = clamp(gloss, .109, .92);
	METALLIC = metal;
	SPECULAR = reflectance;
	CLEARCOAT = lacquer;
	CLEARCOAT_ROUGHNESS = .27 - .14 * lens;
	BACKLIGHT = paint * (.385 * scatter);
}
