shader_type spatial;
render_mode cull_back, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;
#define ROOT_LAYER
#include "res://shaders/include/hair_shading.gdshaderinc"
