shader_type spatial;
render_mode cull_disabled;

void fragment() {
	float grazing = pow(1. - clamp(abs(dot(NORMAL, VIEW)), 0., 1.), 3.);
	ALBEDO = vec3(.15, .24, .25);
	ROUGHNESS = .12;
	SPECULAR = .68;
	METALLIC = .18;
	EMISSION = vec3(.032, .066, .079) * (.37 + grazing);
	ALPHA = .29 + .52 * grazing;
}
