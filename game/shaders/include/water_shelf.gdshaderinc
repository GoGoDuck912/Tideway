// Shelf colour and wind shadow use the same projected foreshore.
// The tile scale is in metres. Collision is evaluated on a separate grid.
uniform sampler2D shallows_map : filter_linear_mipmap, repeat_disable;

vec4 shelf_sample(vec2 p) {
	if (p.x > -5288. || p.x < -12576. || p.y < -2236. || p.y > 209.)
		return vec4(.0);
	vec2 a = vec2(-1.);
	if (p.x < -12224. && p.y < -1680.)
		a = (p + vec2(12576., 2236.)) * 2.;
	else if (p.x > -8350. && p.x < -8102. && p.y > -518. && p.y < -94.)
		a = vec2(720., 0.) + (p + vec2(8350., 518.)) * 2.5;
	else if (p.x > -5456. && p.y > 34.)
		a = vec2(1360., 0.) + (p + vec2(5456., -34.)) * 4.;
	if (a.x < .0)
		return vec4(.0);
	return textureLod(shallows_map, a / vec2(2048., 1152.), .0);
}
