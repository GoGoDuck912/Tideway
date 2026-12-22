shader_type spatial;
render_mode cull_disabled;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform sampler2D harbour : filter_linear_mipmap, repeat_enable;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
uniform vec4 sunward;
uniform float seconds;
varying vec3 wp;
varying vec3 wn;
varying vec3 local;
varying vec3 tint;
varying flat float kind;
varying flat float coating;

void vertex() {
	float t = seconds + INSTANCE_CUSTOM.a;
	float phase = t * 1.628 + .383 * sin(.726 * t + 27.);
	float angle = .0178 * sin(phase) + .0072 * sin(3.163 * t);
	float pitch = .0116 * cos(.865 * phase + 2.72);
	local = VERTEX;
	mat2 yaw = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	mat2 heel = mat2(vec2(cos(pitch), sin(pitch)), vec2(-sin(pitch), cos(pitch)));
	VERTEX.xy = yaw * VERTEX.xy;
	VERTEX.zy = heel * VERTEX.zy;
	NORMAL.xy = yaw * NORMAL.xy;
	NORMAL.zy = heel * NORMAL.zy;
	VERTEX.y += .048 * cos(phase) + .027 * cos(2.673 * t - .94);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = mat3(MODEL_MATRIX) * NORMAL;
	kind = round(255. * CUSTOM0.a);
	tint = pow(CUSTOM0.rgb, vec3(2.2));
	if (kind < 9.)
		tint *= INSTANCE_CUSTOM.rgb;
	coating = fract(INSTANCE_CUSTOM.a * .79);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	if (dot(n, v) < .0)
		n *= -1.;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	// The same two directional bands as sea.gdshader. Integrate across
	// neighbouring slopes and fan the highlights up the plating. This
	// stays continuous at the corners of a transom when the hull rocks.
	vec2 p = wp.xz + (n.xz + .26 * sunward.xz) * max(.0, wp.y) * .514;
	vec4 wa = texture(harbour, p * vec2(.04, .075) + vec2(.047, .012) * seconds);
	vec4 wb = texture(harbour, vec2(p.y * .17, -p.x * .09) + vec2(.012, -.049) * seconds);
	vec2 slope = (wa.xy - .5) * .33 + (wb.yx - .5) * vec2(-.225, .225);
	float sheen = clamp(.31 + 1.834 * slope.x - 2.937 * slope.y, .0, 1.);
	float edge = wp.y + dot(slope, vec2(.37, .21));
	float water = smoothstep(-.141, .318, edge);
	float near_water = 1. - smoothstep(.12, 1.185, edge);
	vec3 r = reflect(-v, n);
	vec2 uv = vec2(.595 + (atan(r.z, r.x) + 2.36 - 2.01 * sunward.w) * .159155,
	               .5 - asin(clamp(abs(r.y), .003, .99)) * .31831);
	vec3 sky = min(textureLod(panorama, uv, 2.718).rgb, vec3(4.7));
	sky = mix(sky * vec3(.046, .173, .178), sky, smoothstep(-.411, .074, r.y));
	float grazing = pow(1. - abs(dot(n, v)), 3.74);
	vec3 a = tint;
	vec3 e = vec3(0.);
	float m = .151;
	float rough = .217;
	float g = pow(max(0., dot(r, sunward.xyz)), 1084.);
	if (kind > 120.) {
		m = .35;
		rough = .127;
		e = sky * vec3(.358, .508, .585) * (.213 + .71 * grazing);
		e += vec3(.81, .694, .607) * 2.17 * g;
		a *= .351;
	} else if (kind > 66.) {
		m = .708;
		rough = .257;
		e = sky * (.037 + .236 * grazing);
		e += vec3(1.2, .939, .704) * g * .863;
	} else {
		e = sky * (.018 + .241 * grazing);
		rough = .238 + .099 * coating - .083 * near_water;
		if (kind >= 25.) {
			rough = .434;
			m = .05;
		}
		if (kind < 9.) {
			vec3 coat = texture(harbour, vec2(local.x + local.z, local.y) * vec2(.018, .177)).rgb;
			a *= .937 + .097 * coat.r + .057 * coat.g;
			float salt = smoothstep(.234, .74, coat.b * .66 + wa.g * .317) * near_water;
			a *= mix(1., .814, salt);
			rough += .181 * salt;
		}
	}
	float occlusion = smoothstep(.09, 1.18, local.y);
	float cap = 1. - smoothstep(.47, 1.63, wp.y);
	vec3 sky_cover = cloud_cover(wp);
	a *= .628 + .373 * occlusion;
	a *= mix(vec3(.139, .24, .225), vec3(1.), water);
	float bounce = pow(sheen, 2.2) * (.28 + .72 * wa.z);
	e += vec3(.027, .069, .074) * bounce * cap * water * (1. - sunward.w * .76);
	e *= mix(.379, 1., water) * (.733 + .268 * occlusion);
	ALBEDO = a * sky_cover;
	EMISSION = e * sky_cover;
	ROUGHNESS = rough;
	SPECULAR = .379;
	METALLIC = m;
}
