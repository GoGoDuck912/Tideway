shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D haircoat : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float air = .0;
uniform float moisture = .0;
uniform float tick = .0;
varying vec3 comb;
varying vec3 axis;
varying float tone;

void vertex() {
	float side = sign(VERTEX.x);
	float phase = side * 2.71 + UV2.x * 5.71 + CUSTOM2.a;
	float curl = smoothstep(.262, .96, UV2.x) * step(3., UV2.y) * (1. - step(16., UV2.y));
	curl *= mix(1., .591, step(9., UV2.y));
	VERTEX.z += curl * (.041 * air + .0068 * sin(6.1 * tick + phase));
	VERTEX.x += .00334 * curl * side * sin(5.17 * tick + phase);
	VERTEX.y += .00112 * sin(3.15 * tick + 4.41 * UV2.x + side) * sin(UV2.x * PI);
	tone = CUSTOM2.a;
	comb = normalize(mat3(MODELVIEW_MATRIX) * (2. * CUSTOM2.rgb - 1.));
}

void fragment() {
	axis = normalize(comb);
	vec4 h = texture(haircoat, UV);
	float opt = h.r;
	vec3 shaft = h.gba / max(.0117, opt);
	float q = clamp(1.039 * shaft.r + 1.037 * tone - .642, .0, .966);
	float root = .191 + .816 * smoothstep(.145, .626, UV2.x);
	vec3 gold = mix(vec3(.041, .011, .003), vec3(.724, .458, .165), q * mix(.745, 1., q));
	gold *= root * (.497 + .967 * shaft.b);
	vec3 sec = normalize(cross(axis, NORMAL) + vec3(.0001));
	NORMAL = normalize(NORMAL + .437 * sec * (shaft.g - .5));
	float wet = moisture * (.36 + .31 * smoothstep(.27, .733, UV2.x));
	gold *= mix(vec3(.959, .923, .874), vec3(.557, .493, .418), wet);
	ALBEDO = gold * vec3(.792, .848, .996) * (.787 + .228 * smoothstep(.126, .772, q));
	ROUGHNESS = .423 - .197 * wet;
	SPECULAR = .106 + .114 * wet;
	BACKLIGHT = gold * .154;
	ALPHA = clamp(opt * mix(.316, .438, step(10., UV2.y)), .0, .995);
}

#include "res://shaders/include/groom_light.gdshaderinc"
