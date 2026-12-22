shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec4 sunward;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(n, v) < .0)
		n = -n;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	vec3 r = reflect(-v, n);
	float fr = pow(1. - abs(dot(n, v)), 3.);
	vec2 uv = vec2(.595 + (atan(r.z, r.x) + 2.36) * .159155, .5 - asin(clamp(abs(r.y), .016, .999)) * .31831);
	vec3 sky = min(textureLod(panorama, uv, 4.).rgb, vec3(2.13));
	ALBEDO = vec3(.034, .108, .087);
	ROUGHNESS = .114;
	SPECULAR = .28;
	EMISSION = sky * vec3(.109, .186, .225) * (.623 + fr);
	ALPHA = .219 + .451 * fr;
}
