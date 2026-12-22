shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Garden Island naval base (navy014.bin, waterfront kind 197).
// Paint comes from CUSTOM0.rgb; UV.x selects the finish:
// 0 hull plating, 1 superstructure, 2 deck, 3 glazing/dark openings,
// 4 lattice steel, 5 shed wall, 6 shed roof. All detail is procedural from
// world position and fades with pixel footprint.
global uniform vec4 sun_radiance;
varying vec3 wp;
varying vec3 wn;
varying vec4 paint;
varying float finish;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	finish = UV.x;
	paint = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
}

float h1(vec2 v) {
	vec3 p = fract(v.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vn(vec2 q) {
	vec2 a = floor(q), b = fract(q);
	b = b * b * (3. - 2. * b);
	return mix(mix(h1(a), h1(a + vec2(1., 0.)), b.x), mix(h1(a + vec2(0., 1.)), h1(a + 1.), b.x), b.y);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	if (dot(n, v) < 0.)
		n = -n;
	// the scene key is strong: paint values are authored as sRGB swatches and
	// brought to the same albedo range as the bridge steel here.
	vec3 c = paint.rgb * .43;
	float rough = .56, metal = .12, spec = .4;
	float foot = max(length(dFdx(wp)), length(dFdy(wp)));
	// horizontal run along a wall, independent of heading
	float run = dot(wp.xz, vec2(n.z, -n.x) / max(.05, length(n.xz)));
	int f = int(finish + .5);
	if (f <= 1) {
		// welded plate: strakes 2.4 m high, butts every 7.2 m, slight oil-canning
		vec2 q = vec2(run / 7.2, wp.y / 2.4);
		q.x += .5 * floor(q.y);
		vec2 e = abs(fract(q) - .5);
		float near = 1. - smoothstep(.03, .25, foot);
		float seam = max(1. - smoothstep(.0, .006 + foot * .2, .5 - e.x),
		                 1. - smoothstep(.0, .012 + foot * .4, .5 - e.y)) *
		             near;
		float plate = h1(floor(q));
		float can = (vn(q * vec2(2., 1.) * 3.1) - .5);
		c *= 1. + .07 * (plate - .5) * near + .05 * can - .16 * seam;
		// rain streaks and rust weeps below openings and scuppers
		float streak = vn(vec2(run * .9, wp.y * .06)) * vn(vec2(run * .23, wp.y * .31 + 3.));
		float weep = smoothstep(.42, .75, streak) * (f == 0 ? 1. : .55);
		c = mix(c, c * vec3(.74, .66, .58), .42 * weep);
		float rust = smoothstep(.72, .9, vn(vec2(run * .37, 7.)) * vn(vec2(run * 2.1, wp.y * .2))) *
		             smoothstep(9., 1., wp.y) * float(f == 0);
		c = mix(c, vec3(.19, .075, .03), .5 * rust);
		// boot topping sheen and waterline grime
		float wl = 1. - smoothstep(.75, 1.5, wp.y);
		c *= 1. - .25 * wl * float(f == 0) * step(.02, dot(c, vec3(.33)));
		// black boot topping at the waterline and sky occlusion under the flare
		if (f == 0) {
			c = mix(c, vec3(.012, .012, .013), 1. - smoothstep(1.05, 1.2 + foot, wp.y));
			c *= .8 + .2 * smoothstep(1., 7., wp.y);
		}
		rough = .5 + .12 * plate + .2 * weep;
		vec3 tx = normalize(vec3(n.z, 0., -n.x) + vec3(.0001, 0., 0.));
		n = normalize(n + tx * can * .05 * near);
	} else if (f == 2) {
		// non-skid deck coating
		float g = vn(wp.xz * .35) * .5 + vn(wp.xz * 2.3) * .5;
		c *= .82 + .36 * g;
		rough = .9;
		metal = .0;
		spec = .2;
	} else if (f == 3) {
		rough = .12;
		metal = .0;
		spec = .6;
	} else if (f == 4) {
		float g = vn(wp.xy * .6 + wp.z * .4);
		c *= (.86 + .28 * g) * vec3(.6, .68, .61);
		c = mix(c, vec3(.2, .09, .04), .25 * smoothstep(.66, .9, vn(wp.yz * 1.3 + wp.x)));
		rough = .62;
		metal = .2;
	} else if (f == 5) {
		// profiled cladding / painted brick: vertical ribs at 0.3 m
		float near = 1. - smoothstep(.04, .3, foot);
		float rib = sin(run * 20.9) * near;
		c *= 1. + .07 * rib + .1 * (vn(vec2(run * .2, wp.y * .5)) - .5);
		c *= 1. - .25 * (1. - smoothstep(3., 5.5, wp.y)) * vn(vec2(run * .6, 2.));
		rough = .78;
		metal = .02;
		spec = .3;
	} else {
		float near = 1. - smoothstep(.05, .4, foot);
		float along = dot(wp.xz, vec2(.391, -.92));
		c *= 1. + .08 * sin(along * 8.4) * near + .14 * (vn(wp.xz * .11) - .5);
		rough = .5;
		metal = .35;
	}
	float sa = clamp(.25 + .8 * paint.a, .25, 1.);
	vec3 air = cloud_cover(wp);
	// light returned by the water onto hull sides turned from the sun
	float away = smoothstep(-.5, .35, -dot(n, sun_radiance.xyz));
	float low = 1. - smoothstep(2., 26., wp.y);
	EMISSION = c * vec3(.66, .86, .94) * (.05 + .12 * low) * (.3 + .7 * away) * cloud_offset.w *
	           (.35 + .65 * cloud_offset.z) * sa * float(f != 3);
	ALBEDO = c * sa * air;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	AO = sa;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}
