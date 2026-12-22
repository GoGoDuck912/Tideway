shader_type spatial;
render_mode cull_disabled;
uniform sampler2D leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform int kind;
global uniform vec4 reflected_weather;
varying vec4 coat;
varying vec3 site;

void vertex() {
	site = VERTEX;
	coat = vec4(pow(CUSTOM0.rgb, vec3(2.19)), CUSTOM0.a);
	if (kind == 1) {
		float gust = sin(reflected_weather.z * 1.05 + VERTEX.x * .153 + VERTEX.z * .141) +
		             .43 * sin(reflected_weather.z * 2.11 + VERTEX.y * .38);
		VERTEX.xz += vec2(-.098, .044) * coat.a * gust;
	}
}

void fragment() {
	vec3 base = coat.rgb;
	float d = distance(CAMERA_POSITION_WORLD, site);
	if (kind == 1) {
		vec4 twig = texture(leaf, UV);
		ALPHA = twig.a;
		ALPHA_SCISSOR_THRESHOLD = .52 - .142 * smoothstep(44., 362., d);
		base *= mix(twig.rgb, vec3(dot(twig.rgb, vec3(.23, .58, .19))), .36) * 3.29;
		SPECULAR = .05;
		EMISSION = vec3(.0061, .0092, .0092);
		BACKLIGHT = base * .416;
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0., 1., 0.) * .77 + NORMAL * .33);
	} else {
		SPECULAR = .23;
		vec2 pos = site.xz + site.y * vec2(.26, -.373);
		float v = .5 + .5 * sin(dot(floor(pos * 7.), vec2(23.35, 2.11)));
		base *= .92 + .095 * v * (1. - smoothstep(1.6, 51., d));
	}
	ALBEDO = base;
	ROUGHNESS = .866;
}
