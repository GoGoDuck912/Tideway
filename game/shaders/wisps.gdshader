shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#define EDGE_LAYER
#include "res://shaders/include/hair_shading.gdshaderinc"
