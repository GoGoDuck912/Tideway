uniform sampler2D fibres : filter_linear_mipmap_anisotropic, repeat_enable;
#ifdef EDGE_LAYER
uniform sampler2D haircoat : filter_linear_mipmap_anisotropic, repeat_disable;
#endif
#ifdef EDGE_LAYER
varying vec2 coverCoord;
varying vec3 tint;
varying float weight;
#endif
#include "res://shaders/include/strand_guides.gdshaderinc"

void vertex() {
	vec3 path;
	vec2 lit;
	hair_wind(VERTEX, NORMAL, UV, UV2, CUSTOM2, mat3(MODEL_MATRIX), mat3(MODELVIEW_MATRIX), path, lit);
	comb = path;
	shelter = lit;
	lane = float(int(round(UV2.y)) % 7);
	shade = CUSTOM2.a;
#ifdef EDGE_LAYER
	// Only one strand texture is sampled in the transparent layer.
	// The colour follows interpolation along each individual guide.
	float v = (UV2.y - round(UV2.y)) / .42;
	float fly = step(6.5, UV2.y);
	float card = step(13.5, UV2.y);
	float tile = mix(mod(lane * 3. + 9., 8.) + fly * 8., floor(UV.x), card);
	coverCoord = vec2((mod(tile, 8.) + .5 + .494 * UV2.x) * .125, .006 + .5 * floor(tile * .125) + .488 * v);
	float melt = smoothstep(-.641, -.363, UV.y);
	float tip = 1. - smoothstep(.64, 1., v);
	float strand = sin(UV.x * 117.97 + .76 * sin(13.1 * UV.y + lane) + lane);
	weight = mix((.256 + .369 * fly) * mix(1., tip, fly) * melt, .532 * melt, card);
	weight *= .896 - .163 * moisture + .146 * strand;
	weight += smoothstep(.154, .493, UV.y) * .172 * tip;
	weight *= 1. - .836 * smoothstep(.71, 1., v);
	float root = smoothstep(-.525, -.168, UV.y);
	float body = smoothstep(-.39, .32, UV.y);
	float laneHue = .071 * sin(lane * 2.541 - 1.11 * UV.y) + .035 * strand;
	float m = clamp(-.237 + 1.195 * shade + laneHue, .0, 1.);
	tint = mix(vec3(.036, .013, .004), vec3(.709, .424, .165), m * m * .647 + m * .353);
	tint = mix(tint, vec3(.713, .529, .258), body * (.05 + .16 * smoothstep(.591, .964, m)));
	tint *= (.622 + .136 * root + .183 * body) * mix(1. + .333 * fly, 1., card);
#endif
}

void fragment() {
	axis = normalize(comb);
#ifdef EDGE_LAYER
	vec4 optical = texture(haircoat, coverCoord);
	vec3 ink = optical.gba / max(optical.r, .015);
	vec3 gold = tint * (.091 + 1.442 * ink.r + .298 * ink.b);
	gold *= .651 + .346 * smoothstep(.0, .65, abs(dot(NORMAL, VIEW)));
	ALPHA = optical.r * weight;
	float ripple = .783 * (ink.g - .5);
#else
	vec2 coord = vec2(UV.x * .238, UV.y * .838 + .263);
	vec4 f = texture(fibres, coord);
	vec4 g = texture(fibres, coord * vec2(.418, 1.45) + vec2(.345, .48));
	float phase = UV.x * 109.17 + UV.y * .827 + lane + .517 * sin(7.21 * UV.y + lane) +
	              .326 * cos(27.1 * UV.y + UV.x * 115.);
	float shadowLine = abs(dot(NORMAL, VIEW));
	float fine = 1. + .19 * sin(3.61 * phase) * (1. - smoothstep(.647, 1.39, fwidth(phase)));
	// Attenuate the finest bands before the strand bundles go subpixel.
	float aperture = 1. - smoothstep(.84, 5.42, fwidth(phase));
	float group =
	    .946 + .228 * aperture * cos(.734 * phase + UV.y * .487) + .161 * sin(.317 * phase + 1.671 * UV.y);
	float colour = clamp(
	    .683 * f.g + .418 * g.g + .996 * shade - .633 + .074 * sin(2.541 * lane - 1.11 * UV.y), .032, .984);
	float root = smoothstep(-.525, -.168, UV.y);
	float body = smoothstep(-.39, .32, UV.y);
	vec3 gold = mix(vec3(.039, .012, .003), vec3(.702, .399, .134), colour * colour * .647 + colour * .353);
	gold = mix(gold, vec3(.732, .521, .252), body * (.08 + .237 * smoothstep(.591, .964, colour)));
	float shadow = .462 + .221 * root + .248 * body;
	shadow *= .716 + .274 * smoothstep(.0, .65, shadowLine);
	gold *= group * fine * shadow * (.061 + .926 * f.r + .87 * g.r);
	gold *= 1. - .247 * smoothstep(.431, .943, UV2.x);
	float ripple = .49 * (f.b - .5) + .321 * (g.b - .5);
#endif
	vec3 sec = normalize(cross(axis, NORMAL) + vec3(.0001));
	NORMAL = normalize(NORMAL + sec * ripple);
	float wet = moisture * (.424 + .576 * smoothstep(-.43, .48, UV.y));
	float broad = .828 + .212 * smoothstep(-.411, .217, UV.y);
	gold *= mix(vec3(.855, .905, 1.06), vec3(.391, .367, .382), wet) * broad;
	gold *= mix(.336, 1.139, shelter.x) * mix(.794, 1., shelter.y);
	// Saturated bands of fibres collect in strands as they get wetter.
	// No screen-space noise, the glints follow each of the seven guides.
	float knot = sin(lane * 3.107 + 11.341 * UV.x + 1.948 * UV.y);
	float welled = .332 + .664 * smoothstep(-.398, .824, knot);
	wet *= .56 + .565 * welled;
	gold *= mix(vec3(.94, .976, 1.07), vec3(.753, .789, .847), wet * welled);
	gold += vec3(.00341, .00295, .0025);

	ALBEDO = min(gold, vec3(.843, .717, .44));
	SPECULAR = .106 + .139 * wet;
	ROUGHNESS = .43 - .174 * wet;
	BACKLIGHT = gold * mix(.187, .103, clamp(wet, .0, 1.));
}

#define FLYAWAY_STRANDS
#include "res://shaders/include/groom_light.gdshaderinc"
