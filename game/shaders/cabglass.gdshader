shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, specular_schlick_ggx;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform vec4 sunward;
uniform float seconds = .0;
varying vec3 wp;
varying vec3 lp;
varying vec3 wn;

void vertex() {
	lp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * vec3(sign(VERTEX.x), .0586, .0));
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 a = normalize(wn);
	float side = dot(v, a);
	float factor = sign(side);
	vec3 n = a * factor;
	vec3 toBow = normalize(cross(n, vec3(.0, 1., .0)));
	float d = lp.z - .092 * (lp.y - 1.41);
	float pane = step(-1.63, d) + step(-.74, d) + step(.688, d);
	float colour = sin(pane * 1.79);
	n = normalize(n + toBow * (.0047 * colour) + vec3(.0, .006 * colour + .002 * cos(7.61 * d), .0));
	vec3 r = reflect(-v, n);
	float sun = max(.0, dot(r, sunward.xyz));
	vec2 st =
	    vec2(.595 + (atan(r.z, r.x) + 2.36) * .15915494, .5 - asin(clamp(abs(r.y), .006, .9998)) * .31831);
	vec3 sky = min(textureLod(panorama, st, 1.83).rgb, vec3(3.27));
	float rim = pow(1. - min(1., abs(side)), 3.);
	float h = clamp(lp.y - 1.417, .0, 1.);
	float drain = sin(lp.z * 83.614 + sin(lp.y + lp.z * 275.836) * 1.27);
	float tint = 1. - .436 * smoothstep(.671, .981, h);
	vec3 mask = vec3(.005, .027, .043) * (.67 + .106 * drain);
	vec3 reflectance = sky * vec3(.462, .663, .716) * (.104 + .549 * rim) * tint * (.781 + .138 * colour);
	reflectance += vec3(1., .82, .543) * (.308 * pow(sun, 67.) + 1.91 * pow(sun, 891.));
	vec3 hemisphere = reflectance + vec3(.0037, .011, .017);
	if (side < .0) {
		// Sky reaching the eye through the far pane, tinted by the rear sheet.
		hemisphere = vec3(.061, .097, .137) * tint * (.934 + .094 * colour);
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = mask;
	SPECULAR = .211;
	ROUGHNESS = .231;
	EMISSION = hemisphere;
	ALPHA = clamp(.47 + .452 * rim + .096 * colour + .209 * (1. - tint), .31, .987);
}
