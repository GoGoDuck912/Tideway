shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D environment : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 eye = normalize(VIEW);
	vec3 n = normalize(NORMAL) * (FRONT_FACING ? 1. : -1.);
	vec3 r = normalize(mat3(INV_VIEW_MATRIX) * reflect(-eye, n));
	vec2 uv = vec2(.595 + (atan(r.z, r.x) + 2.36) * .159155, .5 - asin(clamp(abs(r.y), 0., .99)) * .31831);
	vec3 sky = min(textureLod(environment, uv, 2.7).rgb, vec3(1.28));
	float f = pow(1. - clamp(abs(dot(n, eye)), 0., 1.), 4.);
	float rim = smoothstep(4.51, 5.58, local.y) + 1. - smoothstep(1.35, 1.67, local.y);
	float tint = .93 + .14 * fract(.8231 * floor(local.z * .5));
	ALBEDO = vec3(.004, .057, .032) * tint;
	EMISSION = vec3(.001, .027, .013) * tint + sky * (.027 + .147 * f) * vec3(.41, .86, 1.);
	ALPHA = clamp(.533 + .21 * rim + .281 * f, .31, .93);
	ROUGHNESS = .17;
	SPECULAR = .18;
}
