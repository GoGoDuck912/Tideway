shader_type spatial;
render_mode cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying float height;

void vertex() {
	int i = VERTEX_ID % 4;
	int j = (VERTEX_ID / 4) % 4;
	vec2 card = vec2(float(i == 1 || i == 2), float(i < 2));
	UV = (vec2(float(j % 2), float(j / 2)) + vec2(.19, .15) + card * vec2(.62, .49)) * .5;
	height = VERTEX.y;
	VERTEX.x += .043 * sin(TIME * 2.2 + VERTEX.z * 1.1 + VERTEX.y * .64);
	VERTEX.z += .063 * sin(TIME * 1.8 + VERTEX.x * .83);
}

void fragment() {
	vec4 tex = texture(atlas, UV);
	vec2 d = fract(UV * 2.) - vec2(.5, .395);
	ALPHA = tex.a * (1. - smoothstep(.165, .26, length(d)));
	ALPHA_SCISSOR_THRESHOLD = .32;
	ALBEDO = COLOR.rgb * (.46 + tex.rgb * 3.5);
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(d.x * 2., .62, d.y * 2.));
	ROUGHNESS = .84;
	SPECULAR = .04;
}
