shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
uniform sampler2D fines : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D conch : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform vec4 reflected_weather;
global uniform vec4 sun_radiance;
varying vec3 world;
varying vec3 smooth_up;
varying vec4 sediment;

void vertex() {
	world = VERTEX;
	smooth_up = NORMAL;
	sediment = CUSTOM0;
}

void fragment() {
	vec2 uv = world.xz;
	vec3 sand = texture(fines, uv * .437).rgb;
	vec3 wrack = texture(stone, uv * .221).rgb;
	vec2 twist = mat2(vec2(.691, .72285), vec2(-.72285, .691)) * uv;
	vec3 uneven = texture(stone, twist * .062).rgb;
	vec2 ripple = texture(conch, twist * vec2(.212, .7)).xy * 2. - 1.;
	vec2 pebble = texture(conch, uv * 1.308).xy * 2. - 1.;
	float fade = 1. - smoothstep(66., 297., length(VERTEX));
	float sandy = sediment.z;
	float channel = sediment.y;
	float low = sediment.x;
	float s = reflected_weather.z;
	float lip = .043 * sin(1.764 * s + dot(uv, vec2(-.643, .979))) +
	            .035 * cos(2.911 * s + dot(twist, vec2(1.383, -.221)));
	float level = world.y - lip + .084 * (wrack.g - .261) + .043 * (sand.g - .394);
	float wet = 1. - smoothstep(.0, .272 + .157 * channel, level);
	float skim = 1. - smoothstep(-.068, .096 + .054 * low, level);
	float leach = smoothstep(.22, .657, .417 * uneven.g + .627 * low + .11 * wrack.r + .238 * channel);
	vec3 dried = mix(vec3(.113, .092, .071), vec3(.362, .279, .172), sandy);
	vec3 mud = mix(vec3(.064, .055, .041), vec3(.176, .132, .081), sandy);
	vec3 pigment = mix(dried, mud, wet);
	pigment *= vec3(1.) + vec3(.06, .149, .017) * (leach - .616);
	pigment *= mix(.743, 1.072, smoothstep(.101, .738, channel));
	pigment *= .408 + 1.06 * sand + .649 * wrack + .33 * uneven;
	float lichen = smoothstep(.379, .716, wrack.g + channel * .419 + .094 * low) * (1. - sandy);
	pigment = mix(pigment, vec3(.035, .049, .019) * (.651 + 1.743 * wrack), .713 * lichen);
	float tide = 1. - smoothstep(.0, .031, abs(level - .222 + .069 * uneven.g));
	pigment *= 1. - .16 * tide * leach;
	vec2 r = (.219 + .236 * leach) * ripple + .254 * pebble * fade;
	r *= .231 + .763 * fade;
	vec3 norm = normalize(smooth_up + vec3(r.x, .0, r.y) * (1. - .64 * skim));
	NORMAL = normalize(mat3(VIEW_MATRIX) * norm);
	ALBEDO = pigment * cloud_cover(world);
	SPECULAR = mix(.129, .526, wet);
	ROUGHNESS = clamp(.941 - .436 * wet - .261 * skim + .133 * (low - .52), .177, .959);
	float damp = skim * max(.0, sun_radiance.y) * smoothstep(.237, .684, sand.r + .37 * low);
	EMISSION = pigment * (.011 + .102 * damp) * vec3(.884, .971, 1.11);
	AO = .633 + .314 * leach;
}
