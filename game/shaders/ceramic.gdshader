shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Spherical roof, cast fan panels and glazed 120 mm stoneware.
// Metres across the surface are computed from geodesic arc length. The
// small infill facets use a different layout and have no radial ribs.
uniform vec4 sunward;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
varying vec3 p;
varying vec3 normal;
varying vec4 coat;

void vertex() {
	p = VERTEX;
	normal = NORMAL;
	coat = CUSTOM0;
}

float salt(vec2 ij) {
	vec3 t = fract(ij.xyx * vec3(.1031, .11369, .13787));
	t += dot(t, t.yzx + 33.33);
	return fract((t.x + t.y) * t.z);
}

// Exact box integral of a thin rectangular train across a pixel. Unlike a
// blurred threshold the coverage of a joint converges to its true area.
float stripePrimitive(float x, float width) {
	float v = x + width * .5;
	return floor(v) * width + min(fract(v), width);
}

float seamCoverage(float x, float width, float span) {
	float w = clamp(span, 0.0009, 3.);
	float w2 = w * .5;
	float c = (stripePrimitive(x + w2, width) - stripePrimitive(x - w2, width)) / w;
	return mix(clamp(c, 0., 1.), width, smoothstep(.59, 1.35, w));
}

void fragment() {
	vec3 n = normalize(normal);
	vec3 v = normalize(CAMERA_POSITION_WORLD - p);
	if (dot(n, v) < 0.)
		n = -n;
	float arc = UV.y;
	float u = UV.x;
	float fan = step(.963, coat.r);
	float w = clamp(75.2 * sin(arc / 75.2) * .043, .43, 3.26);
	float x = fract(u) - .5;
	float chevron = (arc + .71 * abs(x) * w) / 2.06;
	// Observed stoneware is nearly continuous in a wide shot. The relief
	// and change of gloss persist as the edge grout becomes sub-pixel.
	float du = max(.0001, fwidth(u));
	float dv = max(.0001, fwidth(chevron));
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float faceScale = 1. - smoothstep(.022, .118, footprint);
	float jointScale = 1. - smoothstep(.092, .62, footprint);
	float rib = seamCoverage(u, .0115 / w, du);
	float end = seamCoverage(chevron, .009 / 2.06, dv);
	float arris = max(seamCoverage(u, .168 / w, du), seamCoverage(chevron, .166 / 2.06, dv));
	float cream = fan * arris;
	vec2 field = vec2(x * w, arc);
	field = mat2(vec2(.707107, .707107), vec2(-.707107, .707107)) * field / .120;
	vec2 area = vec2(max(footprint / .12, .003));
	float grout = max(seamCoverage(field.x, .017, area.x), seamCoverage(field.y, .017, area.y));
	float grain = (salt(floor(field) + vec2(33. * floor(u), .1)) - .5) * faceScale;
	float panel = (salt(vec2(floor(u), floor(chevron))) - .5) * fan * jointScale;
	float lines = fan * jointScale * max(rib, end);
	float gloss = clamp(.989 - .53 * cream - .14 * grout * faceScale + .055 * grain - .016 * panel, .48, 1.);
	// Colour is allowed to roll from skylight at the crown into warmer,
	// reflected light at the spring. Do not paint a brown panel border.
	float low = (1. - smoothstep(10.7, 28., p.y));
	float vert = clamp(n.y, .0, 1.);
	float sky_access = clamp(.21 + .822 * coat.a, .21, 1.);
	vec3 white = mix(vec3(.738, .754, .775), vec3(.775, .78, .762), vert);
	white = mix(white, vec3(.667, .667, .641), cream * .865);
	white *= 1. - .014 * low + .032 * grain + .036 * panel - .17 * lines - .083 * grout * faceScale;
	// every glazed lid sits a fraction of a degree off the sphere, so
	// the sun band breaks into glitter. Resolved only while a tile covers
	// pixels; beyond that the same variance is folded into roughness.
	vec2 cellid = floor(field) + vec2(33. * floor(u), .1);
	vec2 tilt = (vec2(salt(cellid + 7.31), salt(cellid.yx + 19.7)) - .5) * (1. - cream) * (1. - grout);
	vec3 tx = normalize(cross(n, vec3(.31, .9, .3)));
	vec3 ty = cross(n, tx);
	float resolved = 1. - smoothstep(.03, .085, footprint);
	// pillow of the 120 mm lid: edges roll off towards the joint
	vec2 lid = (fract(field) - .5) * 2.;
	// each precast chevron lid (about 2 m) is bedded a fraction of a degree
	// off its neighbours: from the water this is what breaks the sun sheen
	// into the patchwork seen on the real roof.
	vec2 lidid = vec2(floor(u), floor(chevron));
	vec2 lidtilt = (vec2(salt(lidid + 3.7), salt(lidid.yx + 11.3)) - .5) * fan * jointScale;
	vec3 ng = normalize(n + (tx * lidtilt.x + ty * lidtilt.y) * .065 +
	                    (tx * tilt.x + ty * tilt.y) * .062 * resolved +
	                    (tx * lid.x * abs(lid.x) + ty * lid.y * abs(lid.y)) * .02 * faceScale * (1. - cream));
	vec3 dir = reflect(-v, ng);
	vec2 uv = vec2(.595 + (atan(dir.z, dir.x) - mix(-2.36, -.35, sunward.w)) * .159155,
	               .5 - asin(clamp(dir.y, .001, .9999)) * .31831);
	vec3 sky = clamp(textureLod(panorama, uv, 4.86 + 1.43 * cream - 1.6 * resolved * (1. - cream)).rgb,
	                 vec3(.0), vec3(3.18));
	vec3 env = mix(vec3(.24, .253, .25), sky, smoothstep(-.24, .04, dir.y));
	float glancing = pow(1. - clamp(dot(n, v), .0, 1.), 4.);
	vec3 bounce =
	    vec3(.104, .07, .043) * low * (1. - vert) * (.31 + .69 * sky_access) * (1. - .8 * sunward.w);
	NORMAL = normalize(mat3(VIEW_MATRIX) * ng);
	float high = pow(abs(dot(n, v)), .72);
	float overcast = .825 + .171 * vert;
	float trough = pow(max(.0, 1. - coat.a), .5);
	float curve = .764 + .198 * high;
	vec3 micro = vec3(1. - .152 * trough) * mix(vec3(.913, .969, 1.028), vec3(1., .997, .999), vert);
	ALBEDO = (white * sky_access * micro * overcast * curve) * cloud_cover(p);

	EMISSION = env * (.032 + .222 * glancing) * gloss * sky_access + bounce +
	           vec3(.095, .075, .054) * sunward.w * sky_access;
	ROUGHNESS = clamp(.261 + .267 * cream + .047 * low - .08 * grain + .086 * grout * faceScale -
	                      .1 * resolved * (1. - cream) - .05 * fan * jointScale * (1. - cream) +
	                      .16 * (salt(lidid + 5.9) - .5) * fan * jointScale * (1. - cream),
	                  .15, .642);
	SPECULAR = .363 + .088 * gloss;
	AO = sky_access;
}
