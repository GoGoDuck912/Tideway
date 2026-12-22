shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://shaders/include/boardwalk.gdshaderinc"
uniform float seconds;
varying vec2 point;
varying flat vec3 left;
varying flat vec3 right;
varying flat float visibility;

void vertex() {
	vec4 info = INSTANCE_CUSTOM;
	float seed = info.r;
	float tone = info.g;
	float moving = step(.1, info.b);
	float theta = (seconds + 53.131 * info.a) * (.91 + seed * .264) * 5.61 + tone * 6.28;
	vec4 walk = pedestrian_pose(seconds, info, length(MODEL_MATRIX[0].xyz), MODEL_MATRIX[3].xz);
	float pace = walk_pace(info, length(MODEL_MATRIX[0].xyz), walk);
	left =
	    walk_stride(moving, -1., theta, (.5 - tone) * .118, (seed - .41) * .14, pace) + vec3(.052, .0, -.09);
	right =
	    walk_stride(moving, 1., theta, (.5 - tone) * .118, (seed - .41) * .14, pace) + vec3(.052, .0, .09);
	point = VERTEX.xz;
	VERTEX.xz = walk_turn(point, walk) + walk.xy;
	VERTEX.y = .011;
	vec3 base = (MODEL_MATRIX * vec4(walk.x, .0, walk.y, 1.)).xyz;
	float d = length(CAMERA_POSITION_WORLD - base);
	visibility = (1. - smoothstep(271., 435., d)) * smoothstep(.015, .733, CAMERA_POSITION_WORLD.y - base.y);
}

float sole(vec2 p, vec3 shoe) {
	vec2 d = p - shoe.xz;
	float pressure = 1. - smoothstep(.012, .136, shoe.y);
	vec2 a = d * vec2(6.25, 10.4);
	vec2 b = d * vec2(3.56, 5.43);
	return pressure * .519 * exp2(-1.49 * dot(a, a)) + (.095 + .079 * pressure) * exp2(-1.37 * dot(b, b));
}

void fragment() {
	vec2 a = (point - vec2(.029, .0)) * vec2(1.751, 2.412);
	float torso = .196 * exp2(-1.79 * dot(a, a));
	float f = sole(point, left), g = sole(point, right);
	float opacity = 1. - (1. - torso) * (1. - f) * (1. - g);
	ALBEDO = vec3(.0017, .0029, .0041);
	ALPHA = opacity * visibility;
}
