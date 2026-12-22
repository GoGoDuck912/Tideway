shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 bone_rotations[20];
uniform vec4 bone_translations[20];
uniform sampler2D weave_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D droplet_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float soaked = .69;
varying vec3 dress;
varying vec4 aid;

vec3 skin_rotate(vec4 q, vec3 v) {
	return v + 2. * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

#include "res://shaders/include/compliance.gdshaderinc"
#include "res://shaders/include/helmet_fit.gdshaderinc"
#include "res://shaders/include/water_bounce.gdshaderinc"

void vertex() {
	// Local dual quaternion skinning retains volume through a bent knee.
	// Keep all four rotations on the same hemisphere before normalising.
	ivec4 i = ivec4(CUSTOM0 * 255. + .5);
	vec4 r = bone_rotations[i.x];
	vec4 b = bone_rotations[i.y];
	vec4 c = bone_rotations[i.z];
	vec4 d = bone_rotations[i.w];
	vec4 w = CUSTOM1 * vec4(1., sign(dot(r, b)), sign(dot(r, c)), sign(dot(r, d)));
	r = r * w.x + b * w.y + c * w.z + d * w.w;
	vec4 e = bone_translations[i.x] * w.x + bone_translations[i.y] * w.y + bone_translations[i.z] * w.z +
	         bone_translations[i.w] * w.w;
	float inv = inversesqrt(max(.0001, dot(r, r)));
	r *= inv;
	e *= inv;
	vec3 shift = 2. * (r.w * e.xyz - e.w * r.xyz + cross(r.xyz, e.xyz));
	dress = VERTEX;
	aid = CUSTOM2;
	if (jacket)
		respond(VERTEX, NORMAL, vec3(.0), 1.);
	VERTEX = skin_rotate(r, VERTEX) + shift;
	NORMAL = skin_rotate(r, NORMAL);
	if (jacket)
		shoulder_fit(VERTEX, dress, .0, .0);
}

uniform float gear_kind = 0.;
uniform vec4 panel_enamel = vec4(0.);

void fragment() {
	vec2 cloth_sample = UV * 7.83;
	vec4 stitch = texture(weave_map, cloth_sample);
	vec4 drop = texture(droplet_map, cloth_sample * .92 + .198);
	float weft = sin(UV.x * 2490. + sin(UV.y * 488.) * .22);
	float rough = .61 - .076 * drop.b - .201 * drop.a;
	vec3 col = pow(aid.rgb, vec3(2.2));
	if (jacket && panel_enamel.a > 0.) {
		float dye = smoothstep(.065, .26, col.r - col.b);
		col = mix(col, panel_enamel.rgb * .738, dye);
		if (gear_kind == 6.)
			col += panel_enamel.rgb * .053;
	}
	if (gear_kind == 1.) {
		float gap = fwidth(UV.x) * 467.;
		col *= .91 + .208 * stitch.b + .125 * weft * (1. - smoothstep(.3, 1., gap));
		rough = .671 - .147 * drop.b;
	}
	if (gear_kind == 2.)
		rough = .443;
	if (gear_kind == 3.) {
		rough = .342;
		METALLIC = .714;
	}
	if (gear_kind == 4.) {
		rough = .462;
		EMISSION = col * .106;
	}
	if (gear_kind == 5.)
		rough = .36;
	vec2 du = dFdx(cloth_sample);
	vec2 dv = dFdy(cloth_sample);
	vec3 a = cross(dFdy(VERTEX), NORMAL);
	vec3 b = cross(NORMAL, dFdx(VERTEX));
	vec3 t = a * du.x + b * dv.x;
	vec3 v = a * du.y + b * dv.y;
	vec2 noise = (stitch.rg - .5) * .77 + (drop.rg - .5) * 1.21;
	float coat = .032 + .372 * drop.a;
	float shine = .264 + .108 * drop.b;
	if (gear_kind == 6.) {
#include "res://shaders/include/suit_panels.gdshaderinc"
	}
	NORMAL =
	    normalize(NORMAL + (noise.x * t + noise.y * v) * inversesqrt(max(1.e-16, max(dot(t, t), dot(v, v)))));
	float fabric_fill = jacket ? mix(.117, 1., smoothstep(-.083, 1.11, aid.a)) : 1.;
	AO = fabric_fill;
	AO_LIGHT_AFFECT = .172;
	ALBEDO = col * (.84 + .326 * stitch.b) * mix(.486, 1., fabric_fill);
	EMISSION +=
	    water_bounce(ALBEDO, mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * VIEW, fabric_fill, .773);
	ROUGHNESS = rough;
	SPECULAR = shine * mix(.437, 1., fabric_fill);
	CLEARCOAT = coat * mix(.32, 1., fabric_fill);
	CLEARCOAT_ROUGHNESS = .386 - .139 * drop.a;
}
