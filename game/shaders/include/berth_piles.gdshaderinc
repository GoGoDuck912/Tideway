// Short water column in the lee of the floating berth. The coarse shade
// field is shared with other pontoons. Resolve the sloped roofline and
// individual contact rings at the two exposed piling lines near the gate.
vec2 mooring = q + vec2(461., 850.);
if (dot(mooring, mooring) < 1480.) {
	vec2 pile_v = vec2(.7451744, .6668696);
	vec2 pile_u = vec2(-pile_v.y, pile_v.x);
	vec2 pier = vec2(dot(mooring, pile_v), dot(mooring, pile_u));
	vec2 walk = pier + vec2(14.076, -11.26);
	vec2 local_pile = pier - vec2(clamp(round(pier.x / 7.23), -2., 2.) * 7.23, 4.884);
	vec2 pile_end = walk - vec2(clamp(round(walk.x * .2), -1., 1.) * 5., sign(walk.y) * 3.6);
	float toe = min(length(local_pile) - .648, length(pile_end) - .612);
	float ahead = length(max(abs(pier) - vec2(14.96, 4.414), vec2(.0)));
	float stern = length(max(abs(walk) - vec2(5.19, 3.914), vec2(.0)));
	float pile_shelter = min(ahead, stern);
	float pile_sparkle = sin(.893 * q.x + 3.15 * t + q.y * .58);
	float pile_wave = .323 * grad.y + .142 * pile_sparkle + .105 * (b.y - .5);
	float ring = toe + pile_wave * .4;
	float flood = (1. - smoothstep(.017, .196 + .127 * b.x, abs(ring - .117 - .23 * (c.x - .51)))) *
	              (.32 + .68 * bubbles);
	vec4 pile_bubbles =
	    textureLod(foam_noise, (q + vec2(-.114, .166) * t + .438 * b.yz + .217 * c.xy) * .48, .52);
	float pile_white =
	    smoothstep(.236, .567, .44 * pile_bubbles.g + .45 * pile_bubbles.a + .24 * c.x + .162 * pile_sparkle);
	float pocket = 1. - smoothstep(.347, 3.269, pile_shelter + pile_wave);
	float pile_shade = max(pocket, 1. - smoothstep(.217, 2.32, ring));
	float chapel = .844 * anchor + .156 * pile_shade;
	float pile_tint = 1. - smoothstep(2., 17., pile_shelter + pile_wave);
	float falloff = 1. - smoothstep(725., 1466., dot(mooring, mooring));
	float pile_pressure = max(.819 * chapel, .89 * pile_shade) * falloff;
	float pile_spray = max(foam * .882, clamp(wake, .0, 1.));
	float effect = pile_pressure * (1. - .782 * pile_spray);
	ALBEDO *= mix(vec3(1.), vec3(.118, .223, .185), effect) *
	          mix(vec3(1.), vec3(.696, .852, .643), pile_tint * falloff * (1. - foam));
	EMISSION *= mix(vec3(1.), vec3(.218, .301, .279), effect);
	SPECULAR *= 1. - .646 * effect;
	float pile_stain = flood * (.015 + .242 * pile_white) * (1. - foam);
	ALBEDO = mix(ALBEDO, vec3(.228, .292, .241), pile_stain);
	EMISSION += vec3(.087, .116, .102) * pile_stain;
}
