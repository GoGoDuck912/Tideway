shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 bone_rotations[20];
uniform vec4 bone_translations[20];
uniform sampler2D weave_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D droplet_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float soaked = .69;
uniform vec4 panel_enamel = vec4(0.);
varying vec3 dress;
varying vec4 aid;

vec3 skin_rotate(vec4 q, vec3 v) {
	return v + 2. * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

#include "res://shaders/include/compliance.gdshaderinc"
#include "res://shaders/include/helmet_fit.gdshaderinc"
#include "res://shaders/include/suit_flex.gdshaderinc"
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
	respond(VERTEX, NORMAL, skin_rotate(r, VERTEX) + shift, 1. - smoothstep(.01, .26, aid.r));
	VERTEX = skin_rotate(r, VERTEX) + shift;
	NORMAL = skin_rotate(r, NORMAL);
	squeeze = bend_suit(VERTEX, NORMAL, UV2, aid);
	placed = VERTEX;
	shoulder_fit(VERTEX, dress, aid.r, UV2.x);
}

float tape(float a, float width) {
	return 1. - smoothstep(width, width + max(.001, fwidth(a) * .7), abs(a));
}

void fragment() {
	vec2 uv = normalize(UV + vec2(.0001));
	float y = UV2.x;
	float arm = smoothstep(.14, .85, UV2.y);
	float leg = smoothstep(.1, .86, -UV2.y);
	float shoulder = smoothstep(.04, .95, aid.r);
	vec2 weave = vec2(dot(dress, vec3(.866, -.12, .64)), dot(dress, vec3(-.32, .92, .397))) * 7.83;
	vec2 wrapped = vec2(atan(uv.x, uv.y) * mix(.59, .354, arm), y * mix(3.451, 2.199, arm));
	vec2 st = mix(weave, wrapped, smoothstep(.3, .9, max(arm, leg)));
	vec4 yarn = texture(weave_map, st);
	vec4 bead = texture(droplet_map, st * .871 + vec2(.076, .374));
	float patch = uv.y * .837 + uv.x * .39 + .47 * cos(3.84 * y + .124);
	float band = patch - .039 * sin(y * 11.7);
	float panelMask = smoothstep(-.019, .042, band);
	float elbow = exp(-pow(abs(y - .992) * 3.8, 2.));
	float joint = (arm + leg) * elbow;
	float guard =
	    leg * (1. - smoothstep(.18, .203, abs(y - .988) + .043 * uv.x * uv.x)) * smoothstep(.05, .25, uv.y);
	float seam = tape(band, .039) * (arm + leg);
	float pipe = tape(band - .069, .024) * (arm + leg);
	float shortpanel = smoothstep(.76, .815, y) * (1. - smoothstep(1.38, 1.54, y));
	float angle = y - .448 - .054 * uv.x - .036 * uv.y;
	float radius = max(.0001, fwidth(angle));
	float ferrule = tape(angle, .054) * arm;
	float hem = tape(y - 1.82, .043) * (leg + arm);
	float segment = tape(angle + .094, .0085) * arm;
	float weaveLine = fract(y * 68.);
	float dash = (1. - smoothstep(.18, .43, abs(weaveLine - .5)));
	dash = mix(dash, .47, smoothstep(.002, .011, radius));
	float leather = clamp((panelMask * .54 + .23 * shortpanel) * (leg + arm) + guard, .0, 1.);
	vec3 navy = vec3(.0083, .0121, .0175);
	vec3 ash = vec3(.0166, .0248, .034);
	vec3 cloth = mix(navy, ash, leather);
	cloth = mix(cloth, vec3(.0046, .0075, .012), max(seam, hem));
	cloth = mix(cloth, vec3(.055, .087, .097), pipe * (.62 + .38 * dash));
	cloth = mix(cloth, vec3(.005, .009, .011) * (.875 + .2 * sin(y * 173.)), guard);
	cloth = mix(cloth, mix(vec3(.584, .09, .016), panel_enamel.rgb * .77, panel_enamel.a), ferrule * .931);
	// Rear saddle, bias-cut side panels and a shaped gusset around the
	// waist. Flatlock rails follow the unposed garment through animation.
	vec3 fit = dress;
	fit.x = abs(fit.x);
	float back = smoothstep(.013, .07, fit.z);
	float face = 1. - smoothstep(-.09, -.024, fit.z);
	float body = (1. - arm) * smoothstep(-.36, -.19, fit.y);
	float seat = (1. - smoothstep(-.029, .128, fit.y));
	float x = fit.x;
	float lean = fit.y - .06 - .036 * cos(x * 17.2);
	float dart = fit.y - .079 - .027 * smoothstep(.022, .116, x) + .021 * cos(x * 34.);
	float hip = fit.y + .153 - .031 * cos((x - .018) * 20.) - .012 * sin(x * 28.);
	float run = x - .152 + .049 * sin((fit.y + .02) * 6.) + .023 * cos(fit.y * 12.3);
	float inset = fit.y + .067 + .042 * cos(x * 19.5) - .073 * smoothstep(.132, .19, x);
	float yoke = fit.y - .38 - .075 * smoothstep(.016, .131, x);
	float diagonal = fit.y - .482 + .53 * x - .027 * sin(x * 17.);
	float zip = x - .00227;
	float channel = (1. - smoothstep(.0, .052, abs(run))) * (1. - seat);
	float scallop = smoothstep(.003, .01, dart) * (1. - smoothstep(-.011, -.004, run)) * back;
	float sidewall = smoothstep(.0, .014, run) * smoothstep(-.059, .08, fit.y);
	float cloth_base = 1. - arm;
	float lightTape = tape(lean - .085, .0024) * body * back;
	float binding = max(tape(yoke, .0023) * back, tape(diagonal, .0018) * face) * cloth_base;
	float shut = tape(zip, .0045) * back * smoothstep(.149, .194, fit.y);
	float darts = tape(run, .0025) * smoothstep(-.091, .086, fit.y);
	float arch = tape(dart, .0029) * back;
	float bridge = max(arch, tape(inset, .0019) * back * smoothstep(.092, .14, x));
	float forms = body * max(max(bridge, darts), lightTape);
	float tick = fract((fit.x * 1.29 + fit.y + fit.z * .42) * 293.);
	float lock = 1. - smoothstep(.234, .444, abs(.5 - tick));
	lock = mix(lock, .574, smoothstep(.52, 1.32, fwidth(tick)));
	float needle =
	    max(tape(dart - .0031, .00047) * back, tape(run - .0031, .00055) * smoothstep(.016, .151, fit.y)) *
	    body;
	float lumbar = back * smoothstep(.105, .193, fit.y) * (1. - smoothstep(.364, .447, fit.y));
	float backer = clamp(.44 * scallop + .55 * channel + .27 * sidewall, .0, 1.) * body;
	cloth *= mix(vec3(1.), vec3(.78, 1.03, 1.23), backer);
	cloth *= 1. - .26 * lumbar;
	cloth = mix(cloth, vec3(.0031, .0057, .007), max(forms, max(binding, shut)) * .93);
	cloth = mix(cloth, vec3(.045, .061, .075), max(needle, .51 * tape(yoke - .0021, .0005) * back) * lock);
	float kneepad = guard * abs(cos(uv.x * 13.27 + y * 6.));
	cloth *= 1. - .174 * kneepad;
	float ladder =
	    (tape(uv.y - .421 + .117 * cos(y * 5.), .042) + tape(uv.y - .533 + .117 * cos(y * 5.), .014)) * arm *
	    smoothstep(.421, .648, y);
	cloth *= 1. - .532 * ladder;
	cloth = mix(cloth, vec3(.426, .459, .436), segment);
	float wet = smoothstep(.035, .981, bead.b * .763 + .38 * soaked - .055);
	float drop = bead.a * soaked;

#include "res://shaders/include/neoprene.gdshaderinc"
	// Microscopic weave and bead normals in the tangent plane at the pixel.
	vec2 dUV1 = dFdx(st);
	vec2 dUV2 = dFdy(st);
	vec3 r1 = cross(dFdy(VERTEX), NORMAL);
	vec3 r2 = cross(NORMAL, dFdx(VERTEX));
	vec3 T = r1 * dUV1.x + r2 * dUV2.x;
	vec3 B = r1 * dUV1.y + r2 * dUV2.y;
	float m = inversesqrt(max(1.e-16, max(dot(T, T), dot(B, B))));
	NORMAL = normalize(NORMAL + m * (T * micro.x + B * micro.y));
	ALBEDO =
	    cloth * (1.171 + .224 * yarn.b) * (1. - .074 * joint) * (1. - .153 * pearl) * mix(.524, 1., pressure);
	AO = clamp(pressure, .0, 1.);
	AO_LIGHT_AFFECT = .201;
	EMISSION =
	    water_bounce(ALBEDO, mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * VIEW, pressure, 1.);
	ROUGHNESS = suit_smooth;
	SPECULAR = (.214 + .066 * vinyl + .083 * waterline + .126 * pearl) * mix(.474, 1., pressure);
	CLEARCOAT = (.012 + .046 * runoff + .361 * pearl) * pressure;
	CLEARCOAT_ROUGHNESS = clamp(.536 - .184 * salt - .219 * pearl, .158, .592);
	RIM = .103 * (1. - .65 * runoff) * pressure;
	RIM_TINT = .664;
}
