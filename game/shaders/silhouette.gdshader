shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Painted steel and sandstone below the reflection's resolving power.
// Reconstruct face normals after rasterisation without another normal stream.
varying vec3 pigment;

void vertex() {
	pigment = pow(CUSTOM0.rgb, vec3(2.18));
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = faceforward(n, -VIEW, n);
	ALBEDO = (pigment * .92) * cloud_cover((INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz);
	ROUGHNESS = .8;
}
