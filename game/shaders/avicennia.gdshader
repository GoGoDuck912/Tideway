shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
global uniform vec4 reflected_weather;
global uniform vec4 sun_radiance;
uniform sampler2D fronds : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D clumps : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D die : filter_linear_mipmap, repeat_disable;
uniform int kind = 0;
varying flat vec3 pitch;
varying vec3 place;
varying vec3 hemisphere;
varying vec4 bark;
varying float cut;
varying float height;

void vertex() {
	vec4 tag = INSTANCE_CUSTOM;
	vec3 anchor = MODEL_MATRIX[3].xyz;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	float span = length(MODEL_MATRIX[1].xyz);
	float f = clamp(VERTEX.y, .0, 1.);
	float fingers = clamp(length(VERTEX.xz) * 1.76, .0, 1.);
	float t = reflected_weather.z;
	float group = sin(.132 * anchor.x + .412 * anchor.z - t * 1.383) + .468 * cos(t * .914 + .761 * anchor.z);
	float flutter = sin(dot(p, vec3(1.332, 4.31, 1.69)) + 5.418 * t + 4.77 * tag.x);
	float gust = 1. + smoothstep(.0, 1., reflected_weather.x) * .44;
	cut = floor(CUSTOM0.a * 255. + .5);
	float swing = kind == 9 ? .0 : .006 + .018 * step(10., cut) * fingers;
	float push = span * gust * swing * f * f;
	vec3 shift = vec3(-.942, .012, .391) * (group * .566 + .231 * flutter) * push;
	shift.y += push * (.267 * flutter + .047 * group);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * shift;
	place = p + shift;
	bark = vec4(pow(CUSTOM0.rgb, vec3(2.20)), CUSTOM0.a);
	hemisphere =
	    normalize(mat3(MODEL_MATRIX) * vec3(VERTEX.x, .32 + f * .553, VERTEX.z) + vec3(.0, .001, .0));
	pitch = vec3(tag.x, tag.y, tag.z);
	height = f;
}

void fragment() {
	vec3 sun = normalize(sun_radiance.xyz);
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < .0)
		n = -n;
	vec3 hemi = normalize(mat3(VIEW_MATRIX) * hemisphere);
	float d = length(VERTEX);
	float lum = .77 + .406 * pitch.y;
	bool trunk = cut < 9.;
	vec3 albedo = bark.rgb;
	float alpha = 1.;
	if (!trunk && cut < 140.) {
		vec4 clump = texture(clumps, UV, .019);
		alpha = clump.a;
		float grey = dot(clump.rgb, vec3(.26, .636, .104));
		albedo = mix(clump.rgb, grey * vec3(.84, .987, .86), .158);
		albedo *= mix(vec3(.707, .921, .78), vec3(1.07, .932, .734), pitch.z);
	} else if (!trunk) {
		float mask = texture(die, UV, -.587).r;
		alpha = smoothstep(.158, .611, mask);
		albedo = texture(fronds, UV, -.31).rgb;
		vec3 warm = mix(vec3(.628, .882, .823), vec3(.957, .983, .77), pitch.z);
		albedo *= warm * (.613 + .158 * pitch.x);
	} else {
		float veins = sin(UV.x * 49.7 + pitch.y * 218. + 2.7 * UV.y) * sin(UV.x * 14.465 + UV.y);
		vec2 coord = vec2(place.x + .722 * place.z, .414 * place.y);
		float grain1 = texture(grain, coord * .667).r;
		float grain2 = texture(grain, coord * vec2(2.982, 1.67)).r;
		albedo *=
		    (.336 + .674 * grain1 + 1.532 * grain2 + .064 * veins) *
		    mix(vec3(.48, .454, .316), vec3(.927, .89, .747), smoothstep(.04, .71, place.y + grain2 * .567));
	}
	// Bend shading toward each real plant's crown, without changing
	// the silhouettes, depth or visibility of the backlit leaves.
	float rim = .554 + .26 * smoothstep(.13, .94, height);
	NORMAL = normalize(mix(n, hemi, trunk ? .022 : rim));
	vec3 air = cloud_cover(place);
	float occlusion = mix(.49, 1., smoothstep(.011, .87, height));
	if (trunk)
		occlusion = .641 + .27 * height;
	vec3 colour = albedo * air * lum * occlusion;
	ALBEDO = colour;
	EMISSION = colour * (trunk ? .015 : .06);
	BACKLIGHT = colour * vec3(.458, .557, .269) * (trunk ? .01 : 1.) * (.73 + .386 * pitch.z);
	ROUGHNESS = trunk ? .933 : .719;
	SPECULAR = trunk ? .171 : .092;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = mix(.478, .18, smoothstep(32., 151., d));
}
