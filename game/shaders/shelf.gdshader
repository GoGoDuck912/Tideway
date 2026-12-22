shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/tideline.gdshaderinc"
uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sandstone : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 crest;
varying flat vec4 hue;

void vertex() {
	crest = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	hue = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 w = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	float d = distance(CAMERA_POSITION_WORLD, crest);
	vec2 plane = vec2(abs(w.x) > abs(w.z) ? crest.z : crest.x, -crest.y) * vec2(.184, .357);
	if (abs(w.y) > .56)
		plane = crest.xz * vec2(.159, .237);
	vec3 vein = texture(sandstone, plane).rgb;
	float grain = dot(vein, vec3(.31, .57, .12));
	vec3 local = texture(albedo, UV).rgb;
	vec3 bias = mix(vec3(.806, .903, 1.06), vec3(1.135, 1.02, .965), hue.x) * (.734 + .46 * hue.w);
	vec3 surface = mix(local, vein * vec3(1.08, .875, .737), .135 + .585 * smoothstep(43., 158., d));
	vec2 t = crest.xz;
	float exposure = crest.y + grain * .53 + .076 * sin(1.81 * TIME + .772 * t.x - .634 * t.y) - .113 * hue.z;
	float pool = smoothstep(.045, .522, exposure);
	float splash = smoothstep(.37, 1.147, exposure);
	vec3 wrack = mix(vec3(.22, .404, .286), vec3(.58, .655, .585), pool);
	surface *= bias * mix(wrack, vec3(1.05, .993, .952), splash);
	surface *= .912 + .38 * grain;
	float light_sample = dot(surface, vec3(.3, .59, .11));
	surface = mix(vec3(light_sample) * vec3(1.28, 1., .7), surface, .55) * 1.1;
	surface = mix(surface, vec3(light_sample) * vec3(.7, .69, .66),
	              .4 * smoothstep(.45, .9, w.y) * smoothstep(.3, .65, grain) * splash);
	float surface_wetness;
	surface =
	    mix(surface, shore_wetness(surface, exposure * .8 - .05, clamp(grain * 1.7, 0., 1.), surface_wetness),
	        1. - .75 * smoothstep(.5, .85, w.y));
	float shelf = smoothstep(5730., 6150., crest.x) * (1. - smoothstep(-5100., -4872., crest.z));
	float slate = dot(surface, vec3(.26, .667, .073));
	surface = mix(surface, vec3(1.026, .981, .926) * slate, .78 * shelf);
	ALBEDO = surface;
	ROUGHNESS = .3 + .5 * pool + .3 * splash;
	SPECULAR = .33 - .189 * pool;
	NORMAL_MAP = texture(detail, UV).rgb;
	NORMAL_MAP_DEPTH = .73 * (1. - smoothstep(35., 135., d));
}
