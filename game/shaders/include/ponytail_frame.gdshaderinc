// A parallel transported frame remains well-defined when the tail
// aligns with the vertical or points forward as a rider turns.
uniform vec4 hair_joints[16];
uniform vec4 hair_tangents[16];
uniform vec4 hair_frames[16];
uniform sampler2D fibres : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float air = 0.;
uniform float tick = 0.;
varying vec4 pigment;
varying vec3 comb;
varying vec3 axis;
varying float length_unit;

void vertex() {
	float u = VERTEX.z * (15. / .496);
	int i = int(clamp(floor(u), 0., 14.));
	float t = u - float(i);
	vec4 span = mix(hair_joints[i], hair_joints[i + 1], t);
	vec3 tangent = normalize(mix(hair_tangents[i].xyz, hair_tangents[i + 1].xyz, t));
	vec3 side = normalize(mix(hair_frames[i].xyz, hair_frames[i + 1].xyz, t));
	vec3 up = normalize(cross(tangent, side));
	side = cross(up, tangent);
	mat3 rot = mat3(side, up, tangent);
	vec3 pos = VERTEX;
	float free = smoothstep(.107, .486, pos.z);
	float flutter = free * air;
	float seed = CUSTOM2.a * 1.23;
	pos.xy *= 1. - flutter * .063;
	pos.y += flutter * .0061 * sin(28. * pos.z - 7.2 * tick + seed);
	pos.x += flutter * .0057 * cos(14. * pos.z - 5.1 * tick + seed);
	VERTEX = span.xyz + rot * vec3(pos.xy, 0.);
	NORMAL = normalize(rot * NORMAL);
	pigment = CUSTOM2;
	vec3 heading = rot * normalize(CUSTOM2.rgb * 2. - 1.);
	comb = normalize(mat3(MODELVIEW_MATRIX) * heading);
	length_unit = clamp(pos.z / .496, .0, 1.);
}

void fragment() {
	axis = normalize(comb);
	vec2 coord = vec2(UV.x * .223, UV.y * 1.349);
	vec4 fibre = texture(fibres, coord);
	vec4 glint = texture(fibres, coord * vec2(.475, .783) + vec2(.115, .307));
	float s = UV.x * 76. + .537 * sin(11.3 * UV.y + .13 * UV.x);
	float stripe = 1. + .23 * sin(3.43 * s) * (1. - smoothstep(.6, 1.2, fwidth(s)));
	float depth = smoothstep(.01, .316, length_unit);
	float clump = .93 + .146 * sin(s * .699) + .193 * cos(s * .367 + UV.y * 3.267);
	float tint = clamp(.371 * fibre.y + .38 * glint.y + .746 * pigment.a - .267, .04, 1.);
	vec3 dye = mix(vec3(.063, .021, .006), vec3(.563, .306, .103), tint);
	vec3 gold = dye * clump * stripe * (.483 + .547 * fibre.r + .539 * glint.r);
	gold *= .331 + .641 * depth;
#ifdef OUTER
	float edge = 1. - smoothstep(.289, 1., abs(UV2.x) + .115 * (glint.y - .5));
	float hair = smoothstep(.0, .878, .478 * fibre.a + .362 * glint.a + .842 * (fibre.r - .523));
	float tip = 1. - smoothstep(.593, 1., UV.y + .065 * (glint.y - .5));
	float root = smoothstep(.031, .217, UV.y);
	ALPHA = hair * edge * tip * root * UV2.y;
#else
	gold *= UV2.x;
	if (UV2.y < -.2)
		gold = pow(pigment.rgb, vec3(2.2));
#endif
	vec3 across = normalize(cross(axis, NORMAL) + vec3(.0001));
	NORMAL = normalize(NORMAL + across * (.216 * (fibre.b - .5) + .154 * (glint.b - .5)));
	ALBEDO = gold;
	SPECULAR = .132;
	ROUGHNESS = .485;
	BACKLIGHT = gold * .172;
}

#include "res://shaders/include/groom_light.gdshaderinc"
