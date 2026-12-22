shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, diffuse_burley, specular_schlick_ggx;
// Independent strands for near lenses. Store each centreline twice;
// separation depends on the projected direction of the fibre in each eye.
uniform float air = 0.;
uniform float tick = 0.;
uniform float moisture = 0.;
uniform float density = .94;
varying vec3 comb;
varying vec3 outer;
varying vec2 coverage;
varying float tone;
varying vec3 axis;

void vertex() {
	float u = UV.x;
	float phase = sign(VERTEX.x) * 2.71 + u * 5.71 + CUSTOM2.a;
	float sway = smoothstep(.224, .958, u) * UV2.x;
	float eddy = .0068 * sin(6.1 * tick + phase) + .00141 * cos(8.16 * tick + u * 12.1 + UV2.y * 9.);
	VERTEX.z += sway * (.041 * air + eddy);
	VERTEX.x += .00334 * sway * sign(VERTEX.x) * sin(5.17 * tick + phase);
	VERTEX.y += .00112 * sin(3.15 * tick + 4.41 * u + sign(VERTEX.x)) * sin(u * PI);
	vec3 tangent = normalize(2. * CUSTOM2.rgb - 1.);
	comb = normalize(mat3(MODELVIEW_MATRIX) * tangent);
	outer = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	tone = CUSTOM2.a;
	vec4 pt = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	vec4 dv = PROJECTION_MATRIX * vec4(comb, 0.);
	vec2 dir = (dv.xy * pt.w - pt.xy * dv.w) * VIEWPORT_SIZE;
	vec2 off = normalize(vec2(-dir.y, dir.x) + vec2(.000003, .0));
	// UV.y is signed diameter in mm. Project a radius in pixels with
	// enough extra raster area to integrate even a 0.12 pixel strand.
	float radius =
	    clamp(.00025 * abs(UV.y * PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y / max(.05, pt.w), .0, 6.);
	float side = sign(UV.y) * (radius + .591);
	coverage = vec2(side, radius);
	pt.xy += off * side * (2. * pt.w) / VIEWPORT_SIZE;
	POSITION = pt;
}

void fragment() {
	float w = coverage.x;
	float radius = coverage.y;
	float pixel = clamp(min(w + .5, radius) - max(w - .5, -radius), .0, 1.);
	axis = normalize(comb);
	vec3 norm = normalize(outer);
	float facing = dot(norm, VIEW);
	float trans = smoothstep(-.467, .0, facing);
	vec3 sec = normalize(cross(axis, norm) + vec3(.00001));
	NORMAL = normalize(norm + sec * (.236 * w / (.483 + radius)) + .257 * VIEW);
	float shade = .412 + .591 * smoothstep(.026, .488, UV.x);
	float q = clamp((tone - .078) * 1.131, .0, 1.);
	vec3 gold = mix(vec3(.052, .018, .006), vec3(.702, .464, .177), pow(q, 1.41));
	float wet = moisture * (.436 + .534 * smoothstep(.281, .813, UV.x));
	gold *= shade * mix(vec3(1., .983, .946), vec3(.659, .571, .506), wet);
	gold *= .792 + .373 * UV2.y;
	ALBEDO = gold;
	ROUGHNESS = .396 - .139 * wet;
	SPECULAR = .147 + .124 * wet;
	BACKLIGHT = gold * .217;
	ALPHA = clamp(pixel * density * trans * (.518 + .48 * UV2.y) * smoothstep(.0, .057, UV.x) *
	                  (1. - smoothstep(.81, 1., UV.x)),
	              .0, .967);
}

#include "res://shaders/include/groom_light.gdshaderinc"
