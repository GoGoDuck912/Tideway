shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Exterior cut-out channel letters, printed banners, enamel graphics,
// lamp boxes and backlit independent film. Precise outward bearing is
// supplied by the builder so a mirrored local facade is unambiguous.
uniform sampler2D marquee_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D signage_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 sunward = vec4(.31, .74, -.45, .0);
global uniform vec4 reflected_weather;
varying flat vec4 ink;
varying flat vec4 field;
varying vec3 P;

void vertex() {
	P = VERTEX;
	ink = vec4(pow(CUSTOM0.rgb, vec3(2.2)), floor(CUSTOM0.a * 255. + .5));
	field = vec4(floor(CUSTOM1.r * 255. + .5), CUSTOM1.g * 2040., CUSTOM1.ba * 2. - 1.);
}

void fragment() {
	vec3 outward = normalize(vec3(field.z, 0., field.w));
	vec3 eye = CAMERA_POSITION_WORLD - P;
	float l = length(eye);
	float face = dot(outward, eye) / max(.001, l);
	int family = int(ink.a + .5);
	vec2 pitch = fwidth(UV) * vec2(textureSize(marquee_atlas, 0));
	float level = clamp(log2(max(.73, max(pitch.x, pitch.y))) - .561, .0, 4.98);
	vec2 footprint = fwidth(UV2);
	vec4 paint = textureLod(marquee_atlas, UV, level);
	if (l > field.y || face < .029)
		discard;
	float dusk = clamp(sunward.w, .0, 1.);
	vec3 shade = paint.rgb * ink.rgb;
	float light = .113 + .061 * dusk;
	float reflection = .0;
	if (field.x > .5) {
		float index = field.x - 1.;
		vec2 tile = vec2(mod(index, 4.), floor(index * .25));
		vec2 tail = vec2(.018, .013) + min(footprint * .399, vec2(.152));
		vec2 fieldUV = UV2;
		if (family == 6)
			fieldUV.x = .5 + (UV2.x - .5) * .593333;
		vec2 picUV = (tile + clamp(fieldUV, tail, 1. - tail)) * .25;
		float lod = clamp(log2(max(.731, max(footprint.x * 362., footprint.y * 543.))) - .261, .0, 5.69);
		vec3 paper = textureLod(signage_texture, picUV, lod).rgb;
		float rim = 1. - smoothstep(.094, .171, abs(UV2.y - .532) - .256);
		float glaze = .92 + .079 * rim;
		float fade = smoothstep(.566, .921, UV2.y);
		if (family == 5)
			fade *= .107;
		paper *= glaze * (1. - .861 * fade) * (.981 - .221 * pow(abs(UV2.x - .5) * 2., 4.));
		shade = mix(paper, shade, paint.a);
		reflection = .0128 * pow(1. - face, 3.);
	} else if (family <= 1) {
		// Hold very small strokes at sub-pixel scales, with a soft
		// distance threshold instead of filtering into neighbouring words.
		float mask = paint.a;
		float tiny = smoothstep(.044, .287, footprint.y);
		float limit = mix(.427, .275, tiny);
		if (mask < limit)
			discard;
		shade *= .82 + .18 * smoothstep(limit, .734, mask);
	} else if (paint.a < .144)
		discard;
	if (family == 1)
		light = .338 + dusk * 1.081;
	if (family == 2)
		light = .092 + .056 * dusk;
	if (family == 3)
		light = .331 + dusk * .419;
	if (family == 4) {
		float dot_screen = 1. - smoothstep(.0014, .0051, max(footprint.x, footprint.y));
		shade *= 1. - .071 * dot_screen * (.5 + .5 * sin(1321. * UV2.y));
		light = .961 + dusk * .946;
		reflection += .0086 * pow(1. - face, 2.);
	}
	if (family == 6)
		light = .586 + dusk * .917;
	if (family == 5)
		light = .149 + .161 * dusk;
	vec3 n = normalize(mat3(VIEW_MATRIX) * outward);
	NORMAL = n;
	ALBEDO = shade * cloud_cover(P) * (family == 4 ? .33 : .941);
	EMISSION = shade * light + vec3(.274, .394, .478) * reflection;
	ROUGHNESS = family < 2 ? .481 : (family == 4 ? .352 : .702);
	SPECULAR = family == 4 ? .246 : .134;
}
