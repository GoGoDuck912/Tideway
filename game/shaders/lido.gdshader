shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
// Curved enamel on the Milsons Point entrance, and painted wheel members.
// Ornament lines are defined in local metres on the carved relief, filtered
// across one screen footprint so the paint also reads from the south shore.
uniform int kind;
uniform vec4 sunward;
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 p;
varying vec4 base;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	base = vec4(pow(CUSTOM0.rgb, vec3(2.2)), CUSTOM0.a);
}

float fuzz(vec2 v) {
	return exp(-dot(v, v));
}

float edge(float d, float aa) {
	return 1. - smoothstep(-aa, aa, d);
}

vec3 enamel(vec2 uv, vec3 albedo, float pixel) {
	vec2 q = vec2(abs(uv.x), uv.y);
	float side = sign(uv.x);
	float x = q.x;
	float y = q.y;
	float w = max(.006, pixel * .54);
	float lively = fuzz((q - vec2(3.19, 10.42)) / vec2(1.273, .933));
	float rouge = fuzz((q - vec2(3.422, 10.53)) / vec2(1.819, 1.296));
	float orbit = fuzz((q - vec2(2.15, 12.29)) / vec2(1.33, .722));
	float eyelet = fuzz((q - vec2(2.28, 12.817)) / vec2(1.856, .731));
	float film = fuzz((q - vec2(.8, 9.911)) / vec2(.229, .134));
	vec3 coat = albedo * (1. - .368 * orbit - .41 * eyelet - .47 * film);
	coat = mix(coat, vec3(.573, .057, .071), .329 * rouge + .497 * smoothstep(.268, .552, lively));
	float nose = length((q - vec2(.195, 10.586)) / vec2(1.271, .719));
	coat *= 1. - .275 * edge(abs(nose - 1.) - .023, w + .04) * smoothstep(-10.57, -10.21, -q.y);
	coat += vec3(.119, .084, .069) * edge(length((q - vec2(3.61, 10.866)) / vec2(.159, .073)) - 1., w * 11.);

	coat = mix(coat, vec3(.205, .049, .037), .674 * fuzz((q - vec2(.666, 10.037)) / vec2(.181, .084)));
	float lip = y - 7.862 - .022 * x * x;
	float brush = clamp((3.98 - x) * 1.8, .0, 1.);
	float upper = lip - (.272 + .144 * smoothstep(2.76, 3.74, x)) + .037 * cos(3. * x);
	float lower = -lip - .468;
	float smile = edge(max(upper, lower) + .656 * smoothstep(3.32, 3.82, x), w);
	smile = max(smile, edge(length((q - vec2(3.58, 8.122)) / vec2(.219, .355)) - 1., 3. * w));
	coat = mix(coat, mix(vec3(.128, .007, .009), vec3(.348, .009, .014), smoothstep(-.435, .21, lip)), smile);
	coat *= 1. - .287 * edge(abs(lip + .383) - .048, w) * brush;
	float dx = x - 2.123;
	float arch = 14.261 + .411 * (1. - pow(abs((x - 2.355) * .711), 2.)) + .047 * dx;
	float thickness = max(.0, .221 * (1. - pow(abs(dx * .719), 2.)));
	float brow = edge(max(abs(y - arch) - thickness, abs(dx) - 1.376), w);
	coat = mix(coat, vec3(.017, .014, .019), brow);
	float dz = y - 12.151 - .126 * dx;
	float a = normalize(vec2(dx + .0001, dz + .0001)).y;
	float eye = length(vec2(dx, dz * mix(2.678, 1.572, smoothstep(-.22, .31, a)))) - .975;
	float line = edge(eye - .081, w);
	float crown = length(vec2(dx, dz * 1.382));
	float lash = smoothstep(.214, .411, dz) * edge(abs(crown - 1.019) - .122, w);
	float ticks = .5 + .5 * cos(atan(dz, dx) * 47.);
	coat *= 1. - lash * (.273 + .457 * ticks * (1. - smoothstep(.037, .154, pixel)));
	coat *= 1. - .131 * edge(abs(crown - 1.235) - .036, w);
	float fade = edge(eye, w);
	coat = mix(coat, vec3(.031, .015, .017), line);
	coat = mix(coat, mix(vec3(.36, .283, .221), vec3(.874, .803, .733), smoothstep(.0, .387, -eye)), fade);
	float pupil = length(vec2(dx + .147 + .026 * side, dz + .131));
	coat = mix(coat, vec3(.018, .042, .057), fade * edge(pupil - .526, w));
	coat = mix(coat, mix(vec3(.016, .078, .183), vec3(.146, .279, .319), smoothstep(-.342, .496, dz)),
	           fade * edge(pupil - .454, w));
	coat = mix(coat, vec3(.004, .006, .013), fade * edge(pupil - .328, w));
	coat += vec3(.688, .653, .636) * fade * edge(length(vec2(dx + .073 + .158 * side, dz - .123)) - .112, w);
	float seam = abs(y - 16.764 + .096 * x * x + .0027 * x * x * x * x);
	return coat * (1. - .327 * edge(seam - .061, w));
}

void fragment() {
	vec3 paint = base.rgb;
	float occlusion = .32 + .68 * base.a;
	vec3 light = vec3(.001);
	float rough = .494;
	if (kind == 29) {
		vec3 grain = texture(stone, UV * .297).rgb;
		vec3 aging = texture(stone, UV * .061).rgb;
		float pixel = max(length(dFdx(UV)), length(dFdy(UV)));
		paint = enamel(UV, paint, pixel) * (.656 + .32 * grain.g + .169 * aging.r) * vec3(.944, .876, .736);
		rough = .389 + .19 * grain.g;
		light = paint * (.038 + .415 * sunward.w);
	} else if (kind == 32) {
		vec2 d = p.xz + vec2(461., 850.);
		float span = dot(d, vec2(.7451744, .6668696)) * 1.544;
		float w = clamp(.571 * fwidth(span), .008, .5);
		float r =
		    mix(1. - smoothstep(.026 - w, .026 + w, abs(fract(span) - .5)), .052, smoothstep(.218, .491, w));
		paint *= .883 - .335 * r;
		rough = .56 - .121 * r;
	} else if (kind == 31) {
		vec2 uv = vec2(p.x * .234 + p.z * .312, p.y * .567);
		float grain = texture(stone, uv).g;
		float soak = smoothstep(.111, 1.271, p.y + .611 * grain);
		float ring = 1. - smoothstep(.0, .412, abs(p.y - .338 - .413 * grain));
		paint *= mix(vec3(.21, .256, .211), vec3(.768, .819, .869), soak) * (.633 + grain * 1.617);
		paint = mix(paint, vec3(.043, .054, .022), ring * .737);
		rough = .311 + .354 * soak;
	} else {
		paint *= .912;
		light = paint * (.114 + .376 * sunward.w);
		rough = .366;
	}
	ALBEDO = paint * occlusion * cloud_cover(p);
	EMISSION = light * occlusion;
	ROUGHNESS = rough;
	SPECULAR = .396;
	AO = occlusion;
}
