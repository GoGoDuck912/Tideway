shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, diffuse_burley, specular_schlick_ggx;
#define LOOSE_FIBRES
#define FLYAWAY_STRANDS
#include "res://shaders/include/strand_guides.gdshaderinc"
// Optical diameter stays in millimetres as the camera backs away. Resolve
// a subpixel fibre by analytic coverage, not by thickening the silhouette.
varying vec2 hair_mask;
varying vec3 outside;

void vertex() {
	vec3 path;
	vec2 lit;
	hair_wind(VERTEX, NORMAL, UV, UV2, CUSTOM2, mat3(MODEL_MATRIX), mat3(MODELVIEW_MATRIX), path, lit);
	comb = path;
	shelter = lit;
	lane = float(int(round(UV2.y)) % 7);
	shade = CUSTOM2.a;
	outside = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	vec4 p = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	vec4 d = PROJECTION_MATRIX * vec4(comb, .0);
	vec2 dir = (d.xy * p.w - p.xy * d.w) * VIEWPORT_SIZE;
	vec2 ortho = normalize(vec2(-dir.y, dir.x) + vec2(.000003, .0));
	float span =
	    clamp(.00025 * abs(UV2.x * PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y / max(.05, p.w), .0, 3.);
	float w = sign(UV2.x) * (span + .64);
	hair_mask = vec2(w, span);
	p.xy += ortho * w * (2. * p.w) / VIEWPORT_SIZE;
	POSITION = p;
}

void fragment() {
	float w = hair_mask.x;
	float width = hair_mask.y;
	float coverage = clamp(min(w + .5, width) - max(w - .5, -width), .0, 1.);
	axis = normalize(comb);
	vec3 n = normalize(outside);
	float mask = smoothstep(-.54, .32, dot(n, VIEW));
	vec3 warp = normalize(cross(axis, n) + vec3(.00001));
	NORMAL = normalize(n + warp * (.236 * w / (.483 + width)) + .326 * VIEW);
	float color = clamp(shade - .142 + .084 * cos(UV.x * 19.352 + lane * 14.41 + UV.y * 7.63), .04, .982);
	float under = smoothstep(.0, .9, color);
	vec3 tone = mix(vec3(.035, .014, .005), vec3(.614, .387, .167), color * color);
	tone *= mix(.436, 1., smoothstep(-.429, .117, UV.y));
	float wet = moisture * (.414 + .579 * smoothstep(-.361, .336, UV.y));
	tone *= mix(vec3(1., .986, 1.), vec3(.641, .583, .547), wet);
	tone *= mix(.618, 1.174, shelter.x);
	ALBEDO = tone;
	ROUGHNESS = .418 - .133 * wet;
	SPECULAR = .141 + .167 * wet;
	BACKLIGHT = tone * .218;
	ALPHA = clamp(coverage * mask * (.54 + .437 * under), .0, .951);
}

#include "res://shaders/include/groom_light.gdshaderinc"
