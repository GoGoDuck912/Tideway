shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
global uniform vec4 reflected_weather;
global uniform vec4 sun_radiance;
uniform sampler2D formwork : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pits : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wash : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ferric : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tarmac : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D standards : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// 1 cast concrete, 2 column, 3 road, 4 vault soffit, 5 exposed arch,
// 6 girders, 7 smooth paint, 8 ballast, 9 paint, 13 lamp, 20–24 steel.
varying flat int finish;
varying flat vec3 tint;
varying flat vec4 option;
varying vec3 pos;

void vertex() {
	tint = pow(CUSTOM0.rgb, vec3(2.2));
	finish = int(CUSTOM0.a * 255. + .5);
	option = CUSTOM1;
	if (finish == 15) {
		float u = UV.x;
		float phase = TIME * 3.27 - 11.9 * u + option.r * 1.013;
		float flutter = sin(phase + UV.y * .89) + .4 * sin(2.17 * phase + .693 * UV.y);
		VERTEX +=
		    u * vec3(.183 * sin(phase), .384 * flutter + .251 * cos(TIME * 1.94 + 8.4 * u), 1.14 * flutter);
	} else if (finish == 16) {
		// Maintain a subpixel footprint and soften distant cable contrast.
		// UV.y stores the uninflated sheath radius in metres.
		float d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.)).xyz);
		float extra = clamp(d * .00056 / max(.76, abs(PROJECTION_MATRIX[1][1])) - UV.y, .0, .327);
		VERTEX += (option.xyz * 2. - 1.) * extra;
	}
	pos = VERTEX;
}

float separation(float q, float groove, float w) {
	float screen = max(w, .0001);
	float magnitude = abs(fract(q + .5) - .5);
	return mix(1. - smoothstep(groove - .5 * screen, groove + .5 * screen, magnitude), groove * 2.,
	           smoothstep(.38, 1.20, screen));
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	vec3 N = mat3(INV_VIEW_MATRIX) * n;
	float ceiling = smoothstep(.427, .84, -N.y);
	float horizontal = smoothstep(.56, .89, abs(N.y));
	float agl = pos.y;
	float l = length(VERTEX);
	float rain = reflected_weather.x;
	vec2 xz = vec2(.615898 * pos.x + .787826 * pos.z, .787826 * pos.x - .615898 * pos.z);
	vec2 uv = abs(N.y) > .667 ? xz : vec2(abs(N.x) > .712 ? pos.z : pos.x, -agl);
	float close = 1. - smoothstep(212., 766., l);
	float temporal = reflected_weather.z;
	float side = (finish == 5 || finish == 4) ? .0 : option.x - .5;
	vec3 paint = tint;
	vec3 shine = vec3(.0);
	float roughness = .833;
	float gloss = .19;
	float metal = .0;
	float wet = .6 * rain;
	vec2 rough_uv = uv * vec2(.193, .204);
	vec3 fine = texture(formwork, rough_uv + .511 * side).rgb;
	vec3 medium = texture(wash, uv * vec2(.074, .057) + vec2(.331, .41 * side)).rgb;
	float noise = dot(medium, vec3(.24, .63, .13));
	float wet_face = .239 * noise + .19 * fine.r;
	if (finish == 15) {
		paint = texture(standards, vec2(UV.x, (clamp(UV.y, .009, .991) + option.x) * .5)).rgb;
		roughness = .85;
		shine = .061 * paint;
	} else if (finish == 16) {
		float depthFade = smoothstep(293., 1674., l);
		paint = tint * (.9 + .56 * fine.g) + depthFade * vec3(.036, .045, .054);
		roughness = .477;
		gloss = .25;
	} else if (finish >= 20) {
		vec3 red = texture(ferric, uv * vec2(.368, .119) + vec2(.435 * side, .45)).rgb;
		float erosion = (1. - smoothstep(.059, .184, red.r)) * smoothstep(.052, .211, noise);
		float stain = clamp((finish == 21   ? .242
		                     : finish == 22 ? .647
		                     : finish == 23 ? .924
		                     : finish == 24 ? .037
		                     : finish == 25 ? .22
		                                    : .114) *
		                            erosion +
		                        .257 * max(0., .265 - noise),
		                    .0, .827);
		vec3 oxide = mix(vec3(.083, .056, .027), vec3(.277, .104, .037), clamp(red.r * 3.968, .0, 1.));
		paint = mix(tint, oxide, stain * close);
		paint *= clamp((finish == 21 ? .711 : finish == 24 ? .888 : .785) + noise * .416, .669, 1.143);
		if (finish == 25) {
			vec3 oxide_pits = texture(ferric, uv * .139 + .618).rgb;
			float flake = smoothstep(.034, .197, oxide_pits.r - .293 * oxide_pits.b);
			paint = mix(paint * (.778 + .448 * fine.g),
			            mix(vec3(.149, .059, .037), vec3(.311, .142, .076), flake),
			            clamp(.042 + .556 * erosion, .041, .632));
			float salt = smoothstep(.191, .538, noise + .21 * red.g);
			paint += vec3(.349, .243, .188) * salt * salt * close;
		}
		metal = (finish == 20 ? .414 : .251) * (1. - .761 * stain);
		roughness = clamp(.399 + .203 * stain + .091 * side, .312, .569);
		gloss = .34;
		if (finish == 23)
			paint *= .72;
	} else if (finish == 13) {
		float late = clamp(1. - smoothstep(.06, .32, sun_radiance.y), 0., 1.);
		shine = tint * (.143 + 2.6 * max(.28 * rain, late));
		roughness = .485;
	} else if (finish == 9 || finish == 7) {
		paint *= .889 + .193 * fine.r + .096 * noise;
		roughness = finish == 9 ? .686 : .464;
		gloss = .267;
	} else if (finish == 3 || finish == 8) {
		vec3 stone = texture(tarmac, uv * .284).rgb;
		paint *=
		    finish == 3 ? clamp(.462 + stone * 3.793, vec3(.461), vec3(1.4)) : vec3(.437 + 2.016 * fine.g);
		roughness = .756;
	} else {
		// Projected pours with a second, lower frequency field. The fall lines
		// stay vertical as the camera passes under the arch.
		vec2 coord = vec2(.673 * pos.x + .73 * pos.z, -agl);
		vec3 cast = texture(layers, horizontal > .61 ? uv * vec2(.062, .138) : coord * vec2(.142, .061)).rgb;
		float drip = texture(wash, vec2(dot(pos.xz, vec2(.781, .554)) * .116, -agl * .022)).g;
		float fibre = clamp(.47 + .672 * fine.g + .617 * cast.g + .42 * noise, .47, 1.392);
		float soil = clamp(.78 + drip * .712, .767, 1.036);
		float amount = finish == 2 ? .889 : finish == 1 ? .712 : finish == 4 ? 1.117 : 1.;
		paint *= mix(1., fibre * soil, amount * (.447 + .553 * close));
		if (finish == 4 || finish == 5) {
			float at = UV.x;
			float v = clamp(UV.y, .0, 1.);
			float fw = max(.00001, fwidth(at));
			float seam = separation(at, .0045, fw);
			float rim = separation(at + .009, .0021, fw);
			float wetline = separation(at - .041, .028, max(fw, .036));
			float apron = smoothstep(.58, .962, v);
			float course = separation((at - .5) / 7., .0046, fw / 7.);
			float age = clamp(option.y * 1.94, .078, 1.);
			paint *= 1. - .426 * seam + .152 * rim - .152 * wetline * (.5 + drip) - .138 * course;
			if (finish == 5) {
				float groove = 1. - smoothstep(.016, .041 + fwidth(v), min(v, 1. - v));
				paint *= 1. - .291 * groove;
				paint *= mix(.913, 1.044, v) - .166 * apron * age;
				// Scuppers and run-off under the bridge flange.
				float dt = texture(layers, vec2(.446 * at + .11 * noise, .182 - .36 * v)).r;
				paint *= 1. - .548 * age * smoothstep(.256, .84, apron) * max(.0, .526 - dt) * close;
			} else {
				float shadow = (1. - smoothstep(.0, .067, max(.0, min(v, 1. - v))));
				paint *= 1. - .36 * shadow;
			}
		} else if (finish == 2) {
			float join = separation(agl * .378 + .217, .0056, fwidth(agl) * .378);
			paint *= 1. - .38 * join;
			paint *= .837 + .177 * smoothstep(.738, 5.171, agl) + .037 * side;
		} else if (finish == 6) {
			float line = separation(uv.y * 1.927, .015, fwidth(uv.y) * 1.927);
			paint *= 1. - .138 * line;
			paint *= .96 + side * .061;
		}
		if (l < 549.) {
			vec2 bump = texture(pits, rough_uv).xy * 2. - 1.;
			vec3 d = abs(N.y) > .67 ? vec3(bump.x, .0, bump.y) : vec3(bump.x, bump.y, bump.x);
			N = normalize(N + d * mix(.17, .349, close));
		}
	}
	float under = 1. - smoothstep(.107, 6.372, agl);
	if (agl < 6.372) {
		float wash_noise = texture(wash, uv * .497 + vec2(1.17, .02)).g;
		float surf = agl + .678 * (wet_face - .124) + .138 * noise + .255 * (wash_noise - .151);
		float crust = 1. - smoothstep(.365, 1.174, surf);
		float shell = (1. - smoothstep(.049, .367, abs(surf - .784))) * smoothstep(.182, .315, wash_noise);
		paint = mix(paint, vec3(.324, .294, .242), .497 * shell * close);
		float dark = 1. - smoothstep(.099, .419, agl + .671 * (wet_face - .186));
		paint *= mix(vec3(1.), vec3(.461, .521, .413), crust);
		paint *= mix(vec3(1.), vec3(.221, .337, .291), dark);
		wet = min(1., wet + .661 * crust);
		float glint = .54 + .282 * cos(1.043 * xz.x + 1.92 * temporal - 2.969 * agl) +
		              .201 * cos(1.132 * xz.y + 2.291 * temporal + agl);
		shine += paint * vec3(.087, .207, .244) * under * glint * max(.0, sun_radiance.y);
	}
	float over_water = ceiling * (1. - smoothstep(23., 65., agl));
	float ripple =
	    .481 + .124 * cos(.251 * xz.x + temporal * .591) + .153 * sin(xz.y * .461 + temporal * 1.24);
	shine += paint * vec3(.041, .084, .104) * over_water * ripple;
	paint *= 1. - .193 * ceiling - .162 * wet;
	float mist = smoothstep(1420., 6220., l);
	ALBEDO = paint * cloud_cover(pos) * (1. - mist * .432);
	EMISSION = shine + vec3(.003, .004, .0054) + vec3(.087, .106, .124) * mist;
	ROUGHNESS = clamp(roughness - wet * .181, .194, .962);
	METALLIC = metal;
	SPECULAR = gloss;
	NORMAL = mat3(VIEW_MATRIX) * N;
}
