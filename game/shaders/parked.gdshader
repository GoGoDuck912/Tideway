shader_type spatial;
render_mode cull_disabled;
uniform float lamps = .0;
varying flat vec3 paint;
varying flat float feature;
varying vec3 body;
varying flat float family;
varying flat float pace;
varying flat vec2 forward_axis;
varying flat vec2 cross_axis;

void vertex() {
	feature = UV.x;
	family = UV.y;
	body = VERTEX;
	forward_axis = normalize(MODEL_MATRIX[2].xz);
	cross_axis = normalize(MODEL_MATRIX[0].xz);
	paint = INSTANCE_CUSTOM.xyz;
	pace = INSTANCE_CUSTOM.w;
}

#include "res://shaders/include/bonnet.gdshaderinc"
