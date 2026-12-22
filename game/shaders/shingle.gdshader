shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/tideline.gdshaderinc"
uniform sampler2D earth : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap, repeat_enable;
uniform sampler2D lichen : source_color, filter_linear_mipmap, repeat_enable;
global uniform vec4 reflected_weather;
global uniform vec4 sun_radiance;
varying flat vec4 bedding;
varying vec3 wp;
varying float top;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	top = VERTEX.y;
	bedding = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	vec3 normal = mat3(INV_VIEW_MATRIX) * n;
	vec2 uv = vec2(wp.x + .881 * wp.z, -wp.y);
	if (abs(normal.y) > .676)
		uv = wp.xz;
	else if (abs(normal.z) < .562)
		uv = vec2(wp.z, -wp.y);
	float seed = bedding.x;
	float warmth = bedding.y;
	vec2 group = wp.xz * .082;
	uv = uv * vec2(.117, .184) + seed * .342;
	vec3 salt = texture(earth, uv).rgb;
	vec3 flecks = texture(lichen, uv * 3.241).rgb;
	vec2 bump = texture(relief, uv * 2.24).xy * 2. - 1.;
	float low = texture(lichen, group).g;
	float soot = smoothstep(.16, .69, wp.y + .36 * (flecks.r - .22) + .341 * (low - .15));
	float tide = 1. - soot;
	float aged = 1. - smoothstep(.528, 1.169, wp.y + .917 * (low - .12));
	float marbling = smoothstep(.2, .46, salt.r - .051 * flecks.g);
	vec3 base = mix(vec3(.122, .091, .061), vec3(.264, .183, .112), warmth);
	base = mix(base, vec3(.164, .152, .122), .61 * (1. - marbling));
	base *= mix(.448, 1.217, seed) * (.36 + .974 * salt + .746 * flecks);
	if (bedding.z > .18 && bedding.z < .77) {
		float layer = .5 + .5 * cos(wp.y * 17.116 + wp.x * .246 + wp.z * .372 + .512 * flecks.r + 3.6 * low);
		base *= .873 + .294 * layer;
	}
	base *= .686 + .314 * smoothstep(-.149, .378, top);
	base *= mix(vec3(1.), vec3(.657, .718, .586), aged);
	float light_sample = dot(base, vec3(.3, .59, .11));
	base = mix(vec3(light_sample) * vec3(1.3, 1., .68), base, .65) * 1.22;
	base = mix(base, vec3(light_sample) * vec3(.74, .72, .68),
	           .25 * smoothstep(.3, .9, normal.y) * smoothstep(.25, .65, low + .3 * flecks.g));
	float surface_wetness;
	base = mix(base * mix(vec3(1.), vec3(.302, .426, .33), tide),
	           shore_wetness(base, (wp.y + .3 * (flecks.r - .22) + .3 * (low - .15)) * .85,
	                         clamp(flecks.g * 1.8, 0., 1.), surface_wetness),
	           .9 * (1. - .75 * smoothstep(.5, .85, normal.y)));
	float far = smoothstep(177., 704., length(VERTEX));
	vec3 grain = abs(normal.y) > .676 ? vec3(bump.x, .0, bump.y) : vec3(bump.x, bump.y, bump.x);
	normal = normalize(normal + grain * mix(.466, .043, far));
	NORMAL = mat3(VIEW_MATRIX) * normal;
	float wet = clamp(reflected_weather.x * .314 + tide, .0, 1.);
	ROUGHNESS = mix(.804, .419, wet);
	SPECULAR = mix(.137, .273, wet);
	ALBEDO = base * cloud_cover(wp);
	float light = .43 + .2 * cos(1.36 * wp.x + wp.z * .557 + reflected_weather.z * 1.047) +
	              .22 * sin(2.77 * wp.z - .74 * wp.y - 1.943 * reflected_weather.z);
	EMISSION = mix(vec3(.0035, .0041, .0045), vec3(.02, .025, .034), far * .34);
	EMISSION += base * vec3(.117, .223, .271) * light * max(.0, sun_radiance.y) * aged;
}
