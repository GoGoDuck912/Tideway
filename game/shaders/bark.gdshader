shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
varying vec3 tone;
varying float rise;
varying vec3 wp;
uniform sampler2D noise_tex : source_color, repeat_enable, filter_linear_mipmap;

void vertex() {
	tone = pow(CUSTOM0.rgb, vec3(2.13));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	rise = VERTEX.y;
}

void fragment() {
	vec3 w = mat3(INV_VIEW_MATRIX) * NORMAL;
	if (dot(VIEW, NORMAL) < 0.)
		NORMAL = -NORMAL;
	vec2 uv = vec2(abs(w.z) > abs(w.x) ? wp.x : wp.z, wp.y);
	float wood = texture(noise_tex, uv * vec2(.80, .21)).r;
	float spots = texture(noise_tex, uv * vec2(.381, .286)).r;
	vec3 local = MODEL_MATRIX[3].xyz;
	float age = sin(dot(local.xz, vec2(.1631, -.2531))) + .498 * cos(dot(local.xz, vec2(.0582, .059)));
	float gum = smoothstep(-.45, .7, age) * smoothstep(1.35, 5.1, length(MODEL_MATRIX[1].xyz));
	float color = smoothstep(.071, .334, spots * .36 + .64 * wood);
	float relief = texture(noise_tex, uv * vec2(2.52, .381)).r;
	float peeled = smoothstep(.034, .231, relief * .34 + spots * .53 + .416 * wood - .127 + .062 * age);
	vec3 base = tone * vec3(1.036, .981, .895) * (.623 + .941 * wood + 1.396 * spots);
	vec3 silver = vec3(.5, .455, .4) * (.487 + .461 * color + .54 * relief);
	vec3 cut = mix(base, silver, .838 * peeled * gum);
	cut *= mix(.299, .998, smoothstep(.007, .194, rise));
	ALBEDO = cut * cloud_cover(wp);
	SPECULAR = .099;
	ROUGHNESS = .871;
}
