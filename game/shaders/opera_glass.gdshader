shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Opera House glass walls (waterfront kind 91): topaz-tinted laminated
// glass hung in bronze mullions. Approximation from public knowledge: the
// real walls are two-layer laminate, one layer topaz tinted, on steel
// mullions with bronze fittings. UV.x counts mullion bays, UV.y transoms.
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec4 sunward = vec4(-.482, .73, -.482, 0.);
uniform int kind;
varying vec3 wp;
varying vec3 wn;
varying float access;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	access = CUSTOM0.a;
}

float h1(vec2 v) {
	vec3 p = fract(v.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float bar(float q, float fat, float fw) {
	float w = clamp(fw, .001, 1.);
	float d = abs(fract(q) - .5);
	return mix(clamp((w * .5 + fat - d) / w, .0, min(1., 2. * fat / w)), 2. * fat, smoothstep(.5, 1.2, fw));
}

vec3 skyTap(vec3 r, float lod) {
	float late = sunward.w;
	float orient = mix(-2.36, -.35, late);
	vec2 uv = vec2(.595 + (atan(r.z, r.x) - orient) * .159155, .5 - asin(clamp(r.y, .014, .9999)) * .31831);
	vec3 tint = mix(vec3(.87, 1., 1.19), vec3(1.49, .77, .45), late);
	return min(textureLod(panorama, uv, lod).rgb, vec3(7.5)) * tint * mix(1.2, .56, late);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	if (dot(n, v) < 0.)
		n = -n;
	vec2 width = clamp(fwidth(UV), .0001, 5.);
	float visibility = 1. - smoothstep(.38, 1.37, max(width.x, width.y));
	vec2 pane = floor(UV + .5);
	float seed = h1(pane);
	// each laminated sheet is very slightly out of plane
	vec3 t = normalize(cross(n, vec3(0., 1., 0.)) + vec3(.0001, 0., 0.));
	vec3 b = cross(t, n);
	vec3 pn = normalize(n + ((seed - .5) * t + (h1(pane + 9.7) - .5) * b) * .02 * visibility);
	vec3 r = reflect(-v, pn);
	float facing = abs(dot(pn, v));
	float fres = .15 + .85 * pow(1. - facing, 5.);
	vec3 sky = skyTap(r, 1.6 + 2.5 * (1. - visibility));
	// below the horizon the glass mirrors harbour water and the podium
	float down = smoothstep(.02, -.12, r.y);
	vec3 harbour =
	    mix(vec3(.06, .115, .135), vec3(.2, .15, .12), smoothstep(-.25, -.7, r.y)) * mix(1., .3, sunward.w);
	vec3 mirror = mix(sky, harbour, down);
	// interior seen through the topaz layer: dark warm foyer, concrete ribs
	// catching daylight near the top, timber and lamps lower down.
	float rise = smoothstep(8., 40., wp.y);
	float ribs = .6 + .4 * sin(wp.y * .9 + seed * 2.);
	vec3 room = mix(vec3(.05, .036, .022), vec3(.115, .098, .076) * ribs, rise * .7);
	room *= .82 + .36 * h1(floor(UV * vec2(.25, .2)) + 3.);
	vec3 topaz = vec3(.74, .5, .27);
	vec3 through = room * topaz * (1. - fres) * (.55 + .45 * facing);
	float lampseed = h1(pane + 41.);
	float lamps = smoothstep(.74, 1., lampseed) * (.35 + .65 * lampseed) * sunward.w * (.45 + .55 * ribs) *
	              (1. - fres) * (.5 + .5 * rise);
	// bronze mullions and thinner glazing bars
	float vb = bar(UV.x + .5, .045, width.x);
	float hb = bar(UV.y + .5, .028, width.y);
	float frame = clamp(max(vb, hb), 0., 1.);
	vec3 bronze = vec3(.118, .078, .043);
	float sa = clamp(.3 + .75 * access, .3, 1.);
	vec3 air = cloud_cover(wp);
	float glint = pow(max(0., dot(r, sunward.xyz)), 1800.) * (1. - sunward.w);
	vec3 reflected =
	    mirror * fres * vec3(1., .93, .82) + vec3(1., .85, .66) * min(4., glint * 5.) * visibility;
	ALBEDO = mix(through * 1.6, bronze, frame) * sa * air;
	EMISSION =
	    mix(reflected * sa + through * .35 * sa + vec3(.9, .5, .2) * lamps * .17, bronze * .05, frame) *
	    mix(vec3(1.), air, .4);
	METALLIC = mix(.0, .75, frame);
	ROUGHNESS = mix(.12, .42, frame);
	SPECULAR = mix(.12, .5, frame);
	AO = sa;
	NORMAL = normalize(mat3(VIEW_MATRIX) * pn);
}
