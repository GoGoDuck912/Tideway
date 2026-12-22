shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, unshaded;
#include "res://shaders/include/cutwater.gdshaderinc"
varying flat vec3 colour;
varying flat float phase;
varying flat float purpose;
varying vec3 p;

void vertex() {
	colour = pow(CUSTOM0.rgb, vec3(2.2));
	phase = CUSTOM1.r;
	purpose = floor(CUSTOM0.a * 255. + .5);
	p = VERTEX;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	vec3 N = mat3(INV_VIEW_MATRIX) * n;
	vec3 V = mat3(INV_VIEW_MATRIX) * VIEW;
	float l = length(VERTEX);
	float facing = max(dot(N, V), .004);
	float angle = pow(1. - facing, 4.);
	vec3 reflected = reflect(-V, N);
	float panel = floor(UV.x * .78 + .5);
	float hue = quay_hash(vec2(panel + phase * 5.21, floor(p.y * .222)));
	reflected = normalize(reflected + vec3(.0, .013 * (hue - .5), .0));
	vec3 shore_sample = quay_reflection(p, reflected, N, l, phase);
	float fw = max(.001, fwidth(UV.x * .78));
	float join = quay_band(UV.x * .78 + .5, fw, .012);
	float catchlight = quay_band(UV.x * .78 + .518, fw, .005);
	float tint = smoothstep(.088, .319, colour.g);
	vec3 cold = mix(vec3(.51, .672, .737), vec3(.732, .919, .872), hue);
	vec3 shell = colour * mix(.173, .119, tint) + vec3(.012, .024, .028);
	vec3 sky = shore_sample * cold * (.141 + .163 * hue + angle * .465);
	vec3 glass = mix(shell + sky, vec3(.018, .024, .025), join * .77) + .16 * catchlight;
	ALBEDO = glass;
	ALPHA =
	    clamp(.345 - .194 * tint + .521 * angle + join * .431 + .064 * hue + .144 * catchlight, .09, .938);
	if (purpose > 70. && purpose < 73.) {
		bool square = purpose > 71.5;
		vec2 mesh = square ? UV * 23. : vec2(UV.x + UV.y, UV.x - UV.y) * 17.3;
		vec2 aa = max(fwidth(mesh), vec2(.001));
		float net = quay_band(mesh.x, aa.x, .028) + quay_band(mesh.y, aa.y, .027);
		float fade = smoothstep(22., 63., l);
		ALBEDO = colour * .52 + vec3(.008, .013, .011);
		ALPHA = clamp(mix(net, .093, fade) + min(.125, .139 * (1. - facing)), .04, .68);
	}
}
