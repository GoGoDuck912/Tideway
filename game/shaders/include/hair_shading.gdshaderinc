// Mesh tangent follows the real direction of combing. The second lobe
// colours the backlit, transmitted highlight in the outer ribbons.
uniform sampler2D fibres : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D portrait : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 comb;
varying float tint;
varying vec3 rest;
varying vec3 axis;

void vertex() {
	rest = VERTEX;
	comb = normalize(mat3(MODELVIEW_MATRIX) * (2. * CUSTOM2.rgb - 1.));
	tint = CUSTOM2.a;
}

void fragment() {
	vec2 coord = vec2(UV.x * 1.64, UV.y * .738 + .102);
	vec4 fibre = texture(fibres, coord);
	vec4 glint = texture(fibres, coord * vec2(.491, 1.3) + vec2(.215, .022));
	float shade = clamp(.314 * fibre.y + .333 * glint.y + .821 * tint - .217, .03, 1.);
	float depth = smoothstep(-.035, .384, UV.y) * (1. - .57 * smoothstep(.717, 1., UV.y));
	float warm = .78 + .22 * depth;
	vec3 gold = mix(vec3(.178, .079, .029), vec3(.842, .612, .343), shade);
	gold *= mix(vec3(.394, .274, .211), vec3(.961, .984, .979), warm * depth + .19);
	gold *= .488 + .572 * fibre.r + .383 * glint.r;
	float fine = 1. + .482 * (fibre.g - .5) + .347 * (glint.g - .5);
	float rootShade = .74 + .276 * depth;
	vec2 sheet = vec2(UV.x * 363., UV.y);
	float stems = sheet.x + .681 * sin(sheet.y * 7.76 + sheet.x * .171) +
	              .516 * sin(sheet.x * .061 + 3.675 * sheet.y) +
	              .241 * sin(sheet.y * 18.856 - sheet.x * .079);
	float stripe = 1. + .15 * (1. - smoothstep(.64, 1.54, fwidth(stems))) * sin(2.796 * stems);
	float cluster = .854 + .278 * sin(.579 * stems + UV.y * 2.18) + .169 * cos(.254 * stems + .89);
	gold = pow(gold, vec3(1.183, 1.237, 1.312)) * vec3(.969, .903, .736) * rootShade *
	       (.084 + .942 * cluster) * fine * stripe;
	float strength = .887;
#ifdef EDGE_LAYER
	float v = UV2.y;
	float u = clamp(mod(v + .01, 2.) - .01, 0., 1.);
	float fly = smoothstep(1.3, 1.6, v);
	float ear = smoothstep(3.2, 3.6, v);
	float cut = 1. - smoothstep(.283, 1., abs(UV2.x) + .127 * (glint.y - .5));
	float root = mix(smoothstep(.0, .122, u), smoothstep(.0, .217, u), fly);
	float tail = 1. - smoothstep(.661, .991, u + .047 * (fibre.y - .5));
	float hairs = smoothstep(.01, .849, .73 * fibre.a + .277 * glint.a + .632 * (fibre.r - .56));
	float alpha = cut * root * tail * hairs;
	ALPHA = alpha * mix(.582, .632, fly) * mix(1., .442, ear);
	strength = mix(.725, .746, fly);
	gold *= mix(1., 1.35, ear);
#else
	float temple = smoothstep(.036, .069, abs(rest.x));
	float foot = .077 - .024 * temple;
	float top = .115 - .023 * temple;
	float roots = smoothstep(foot - .016, foot + .004, rest.y) * (1. - smoothstep(top - .019, top, rest.y));
	roots *= smoothstep(.013, .062, -rest.z) * (1. - smoothstep(.062, .078, abs(rest.x)));
	vec2 uv = vec2(.502 - 4.156 * rest.x, .112 - 4.16 * (rest.y - .09));
	vec3 original = texture(portrait, uv).rgb * vec3(.813, .762, .711);
	gold = mix(gold, original, roots * .431 * (1. - smoothstep(.42, .68, original.r)));
#ifdef ROOT_LAYER
	float front = smoothstep(.012, .06, -rest.z);
	float feather = .017 * (fibre.r - .5) + .028 * (glint.g - .5) + .016 * (fibre.a - .689);
	float start = mix(.003, .011, front);
	float side = smoothstep(.049, .071, abs(rest.x)) * (1. - smoothstep(.023, .055, rest.y));
	float low = UV.y + feather - start - .027 * side;
	// On the temple the opaque edge transitions to separate damp locks.
	float ear = smoothstep(.011, .046, rest.y + feather * .247 + .007 * fibre.g);
	float wispy = clamp(.496 * fibre.a + .394 * glint.a + .26 * fibre.r, .127, 1.);
	ALPHA = smoothstep(.0, .066 + front * .012 + .028 * side, low) *
	        mix(wispy, 1., smoothstep(.038, .113, low)) *
	        mix(1., ear, side * (1. - smoothstep(.097, .136, UV.y)));
#endif
#endif
	axis = normalize(comb);
	vec3 cross_fibre = normalize(cross(axis, NORMAL) + vec3(.0001));
	NORMAL = normalize(NORMAL + cross_fibre * (.237 * (fibre.b - .5) + .176 * (glint.b - .5)));
	// Darker undercoat. The lightened tips are confined to the
	// individual layers above the scalp and to their lifted ends.
	float cap = smoothstep(-.017, .087, rest.z) + .475 * smoothstep(.06, .143, rest.y);
	gold *= mix(vec3(.784, .88, .996), vec3(.418, .47, .568), clamp(cap, .0, 1.));
	ALBEDO = clamp(gold * strength, vec3(.004), vec3(.438, .264, .147));
	ROUGHNESS = .463;
	SPECULAR = .164;
	BACKLIGHT = ALBEDO * .157;
}

#include "res://shaders/include/groom_light.gdshaderinc"
