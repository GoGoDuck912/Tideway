shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/include/sail_shape.gdshaderinc"
#include "res://shaders/include/water_bounce.gdshaderinc"

void fragment() {
	vec3 paint = pow(max(vec3(.0), COLOR.rgb), vec3(2.2));
	NORMAL = dot(NORMAL, VIEW) < .0 ? -NORMAL : NORMAL;
	float metal = smoothstep(.723, .95, COLOR.a);
	float ribs = UV.y * 624.;
	float silk = .926 + .087 * sin(ribs * 6.283) * (1. - smoothstep(.27, .821, fwidth(ribs)));
	ALBEDO = paint * silk;
	EMISSION = water_bounce(ALBEDO, mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * VIEW, .811, .596);
	METALLIC = metal * .687;
	SPECULAR = .344 + .106 * metal;
	ROUGHNESS = .511 - .162 * metal;
}
