shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, specular_disabled, diffuse_lambert, shadows_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Each section has a world-space centreline, tangent and full physical
// radius. Integrate the actual projected width over a pixel, per eye,
// with the beam ends still behind the real carriages and hubs.
uniform vec4 sunward;
varying vec3 paint;
varying vec2 radial;
varying vec3 along;
varying vec3 world;

void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(VERTEX, 1.)).xyz;
	vec3 tangent = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	vec3 outward = cross(tangent, normalize(-centre));
	float metre = max(.00001, 2. * max(.001, -centre.z) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y));
	float radius = 1.247 * abs(UV.x) * length(MODEL_MATRIX[0].xyz);
	float d = sign(UV.x) * (radius + 1.066 * metre);
	POSITION = PROJECTION_MATRIX * vec4(centre + outward * (d / max(.0001, length(outward))), 1.);
	radial = vec2(d, radius) / metre;
	along = tangent;
	paint = pow(CUSTOM0.rgb, vec3(2.2));
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	float d = radial.x;
	float r = radial.y;
	float width = 1.27;
	float u = clamp((d + r) / width + .5, .0, 1.);
	float v = clamp((d - r) / width + .5, .0, 1.);
	float alpha = clamp(u - v, .0, 1.);
	vec3 t = normalize(along);
	vec3 crosswire = cross(t, VIEW);
	vec3 surface = normalize(cross(crosswire, t) + vec3(.0001));
	vec3 face = normalize(surface + .57 * crosswire * clamp(d / max(.783, r), -1., 1.));
	NORMAL = face;
	vec3 tint = paint * cloud_cover(world);
	ALBEDO = tint * .749;
	ROUGHNESS = .574;
	EMISSION = tint * (.135 + .19 * sunward.w);
	ALPHA = alpha;
}
