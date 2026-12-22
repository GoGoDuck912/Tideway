shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Model-space outcrop. No world-space tiling of surface colour between blocks.
uniform sampler2D grit : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D chips : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pits : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D strata : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sward : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 sunward;
uniform int kind;
uniform float seconds;
varying vec3 wp;
varying vec3 wn;
varying vec4 pigment;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	pigment = vec4(pow(CUSTOM0.rgb, vec3(2.21)), CUSTOM0.a);
}

float hash(vec2 a) {
	vec3 q = fract(a.xyx * vec3(.097, .063, .139));
	q += dot(q, q.yzx + 35.971);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 t) {
	vec2 f = fract(t);
	f = f * f * (3. - 2. * f);
	vec2 u = floor(t);
	return mix(mix(hash(u), hash(u + vec2(1., .0)), f.x),
	           mix(hash(u + vec2(.0, 1.)), hash(u + vec2(1., 1.)), f.x), f.y);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	if (dot(v, n) < .0)
		n = -n;
	vec3 w = abs(n);
	vec3 tangent = w.y > .7 ? vec3(1., 0., 0.) : normalize(cross(n, vec3(0., 1., 0.)));
	vec3 up = cross(tangent, n);
	tangent = cross(n, up);
	float sky = clamp(.264 + pigment.w * .916, .265, 1.);
	vec3 hue = pigment.rgb;
	vec2 q = wp.xz;
	vec3 paint = hue;
	vec2 nm = vec2(0.);
	float rough = .81;
	float spec = .24;
	if (kind == 84) {
#include "res://shaders/include/sandstone.gdshaderinc"
	} else {
		vec2 u = q + 2.431 * vec2(noise(q * .493), noise(q * .271));
		vec3 g = texture(sward, u * .176).rgb * .464 + texture(sward, q * .074).rgb * .536;
		float soil = texture(strata, u * .366).g;
		float dry = .691 * noise(q * .067 + vec2(12.34, 17.42)) + .309 * noise(q * .267);
		float light = noise(q * .317) + .344 * noise(q * .814);
		vec2 base = texture(pits, q * .357).xy - .5;
		nm = base * .527;
		float speckle = clamp((g.r + g.g) * 2.39 + soil * 1.45, .25, 1.41);
		paint = mix(hue * vec3(.936, 1.164, .987), hue * vec3(1.322, 1.078, .846), dry);
		paint *= speckle * (.798 + .253 * light);
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * (n + tangent * nm.x + up * nm.y));
	ALBEDO = paint * sky * cloud_cover(wp);
	AO = sky;
	METALLIC = .018;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
