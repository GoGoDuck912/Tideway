shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D radar : filter_nearest, repeat_disable;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform int kind;
uniform vec4 sunward = vec4(-.482, .73, -.482, 0.);
varying vec3 wp;
varying vec3 wn;
varying vec4 coating;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	coating = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
}

float room_hash(vec2 v) {
	vec3 p = fract(v.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec2 rnd2(vec2 q) {
	return vec2(room_hash(q), room_hash(q.yx + vec2(117.4, 197.1)));
}

float slit(float q, float fat, float fw) {
	float a = clamp(fw * .568, .001, .493);
	return mix(1. - smoothstep(fat - a, fat + a, abs(fract(q) - .5)), 2. * fat, smoothstep(.54, 1.28, fw));
}

vec3 room_sky(vec3 r, float rough) {
	float late = sunward.w;
	float orient = mix(-2.36, -.35, late);
	vec2 uv = vec2(.595 + (atan(r.z, r.x) - orient) * .159155, .5 - asin(clamp(r.y, .014, .9999)) * .31831);
	vec3 sky = textureLod(panorama, uv, rough).rgb;
	vec3 tint = mix(vec3(.87, 1., 1.19), vec3(1.49, .77, .45), late);
	float glow = pow(max(dot(sunward.xyz, r), .0), 98.);
	return min(sky, vec3(7.5)) * tint * mix(1.2, .56, late) + vec3(.54, .46, .33) * glow;
}

// March along the reflected view direction through a roof-height field.
// Planar water, terrain, canopy and taller windows are distinguished. Tilted
// panes reflect different sky elevations from one storey to the next.
vec3 room_horizon(vec3 o, vec3 r, vec3 sky) {
	vec3 hit = vec3(.0);
	float t = 3.6, stepSize = 3.89;
	float m = 1.;
	for (int j = 0; j < 32; j++) {
		vec3 p = o + r * t;
		if (p.y > 324. || t > 2200.)
			break;
		vec2 texel = (p.xz + vec2(3620., 3196.)) / 6144.;
		vec4 layer = textureLod(radar, texel, 0.);
		if (layer.r * 318.75 >= p.y) {
			float h = layer.r * 318.75;
			if (j > 0) {
				float closest = t, far = t - stepSize * .858;
				for (int k = 0; k < 3; k++) {
					float halfway = .5 * (closest + far);
					vec3 q = o + r * halfway;
					vec4 pane_sample = textureLod(radar, (q.xz + vec2(3620., 3196.)) / 6144., 0.);
					if (pane_sample.r * 318.75 > q.y) {
						closest = halfway;
						layer = pane_sample;
					} else {
						far = halfway;
					}
				}
				t = closest;
				p = o + r * t;
				h = layer.r * 318.75;
			}
			float late = sunward.w;
			vec3 reflected = vec3(0.);
			if (layer.g < .034) {
				vec3 waterSky = room_sky(vec3(r.x, -r.y, r.z), 3.4);
				reflected = mix(vec3(.012, .093, .105), waterSky * .465, .62 * pow(1. - abs(r.y), 3.) + .086);
			} else if (layer.g < .32) {
				vec3 green = mix(vec3(.024, .048, .023), vec3(.126, .122, .109), step(.185, layer.g));
				reflected = green * (.834 + .76 * layer.a);
			} else {
				float seed = layer.b;
				float azimuth = seed * 29.39;
				vec2 direction = vec2(sin(azimuth), cos(azimuth));
				float facing = smoothstep(-.48, .74, -dot(direction, sunward.xz));
				vec2 grid = vec2(dot(p.xz, direction) * .411, p.y * .28);
				vec2 room = floor(grid);
				float s = room_hash(room);
				vec3 wall =
				    mix(vec3(.29, .275, .22), vec3(.074, .116, .153), smoothstep(.429, .867, layer.g));
				float strip = step(.19, fract(grid.y)) * step(.071, fract(grid.x));
				float ceiling = step(abs(h - p.y), 1.25);
				reflected =
				    wall * mix(.34, 1.28, facing) * (.48 + .91 * layer.a) * (1. - strip * (.19 + s * .319));
				reflected = mix(reflected, vec3(.269, .279, .284) * layer.a, ceiling);
				reflected += vec3(.42, .215, .102) * step(.92, s) * late * strip;
			}
			float air = smoothstep(105., 2420., t) * .643;
			return mix(reflected * mix(1., .427, late), sky * .68, air);
		}
		t += stepSize;
		stepSize *= 1.158;
	}
	return sky;
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(n, v) < 0.)
		n = -n;
	vec2 panel = floor(UV);
	vec2 width = max(fwidth(UV), vec2(.0001));
	float vis = 1. - smoothstep(.29, 1.16, max(width.x, width.y));
	vec2 seed = rnd2(panel);
	vec3 axis = normalize(cross(n, vec3(0., 1., .0)));
	vec2 roll = sin(6.28318 * (fract(UV) + .041 * seed)) * .00249;
	vec3 pn = normalize(n + vis * (axis * roll.x + cross(axis, n) * roll.y + axis * (seed.x - .5) * .0048));
	vec3 r = reflect(-v, pn);
	float fr = pow(1. - clamp(dot(v, pn), .0, 1.), 3.82);
	vec3 sky = room_sky(r, 1.21 + (1. - vis) * 2.);
	vec3 reflectance = room_horizon(wp + n * 4.65, r, sky);
	float rim = max(slit(UV.x + .5, .018, width.x), slit(UV.y + .5, .017, width.y));
	float glare = pow(max(.0, dot(r, sunward.xyz)), 2362.);
	float late = sunward.w;
	float upper = smoothstep(17.98, 18.31, wp.y);
	float incidence = abs(pn.y);
	float patch = clamp(4.13 * incidence, 0., 1.) * upper * step(.0, -pn.y);
	vec3 spectral = vec3(.385, .491, .554) * (.933 + seed.x * .131);
	vec3 light =
	    reflectance * spectral * (.452 + fr + .329 * patch) + vec3(.039, .063, .071) * (.95 - late * .8);
	float s = dot(wp.xz - vec2(-1497., 1847.), vec2(-.4706259, -.8823329));
	vec3 spectrum = .5 + .5 * cos(s * .095 + vec3(2., 4.2, .21));
	light += spectrum * spectrum * vec3(.29, .22, .61) * smoothstep(26., 40., wp.y) * late;
	NORMAL = normalize(mat3(VIEW_MATRIX) * pn);
	ALBEDO = mix(coating.rgb * .144, vec3(.061, .077, .086), rim);
	SPECULAR = .18;
	ROUGHNESS = .107;
	EMISSION = mix(light + vec3(1.38, 1.21, .95) * glare, vec3(.012, .021, .026), rim);
	ALPHA = clamp(.28 + .111 * upper + .122 * patch + fr * .548 + .244 * rim - .068 * late, .17, .956);
}
