shader_type spatial;
render_mode cull_disabled;
// Coordinates in true metres along the walkway. Original geometry alone
// selects the bridge, red-brick entrance, cove paving and service street.
uniform int kind;
uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wash : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 wp;

void vertex() {
	wp = VERTEX;
}

float heel_roll(vec2 p) {
	vec3 r = fract(p.xyx * vec3(.10131, .117, .11369));
	r += dot(r, r.yzx + 30.971);
	return fract((r.x + r.y) * r.z);
}

float paving_band(float x, float half_width, float softness) {
	float t = max(softness, .61 * fwidth(x));
	return 1. - smoothstep(half_width - t, half_width + t, abs(x));
}

// Patchwork of overlapping, rotated aggregate samples. The same patch
// transform follows a grid vertex on both sides of the triangle. Explicit
// gradients prevent visible mip edges where the neighbouring IDs change.
vec3 sample_paving(vec2 uv, vec2 dx, vec2 dy, vec2 key) {
	float a = heel_roll(key + vec2(.768, -1.871)) * 6.283185;
	float co = cos(a), si = sin(a);
	mat2 rot = mat2(vec2(co, si), vec2(-si, co));
	vec2 shift = vec2(heel_roll(key + 6.49), heel_roll(key - 1.761));
	return textureGrad(ground, rot * uv + shift, rot * dx, rot * dy).rgb;
}

vec3 walk_track(vec2 uv) {
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	vec2 a = vec2(uv.x - .577350269 * uv.y, 1.154700538 * uv.y) * .937;
	vec2 k = floor(a), p = fract(a);
	float side = step(1., p.x + p.y);
	vec3 w = vec3(abs(1. - p.x - p.y), abs(p.x - side), abs(p.y - side));
	w *= w;
	w /= w.x + w.y + w.z;
	return w.x * sample_paving(uv, dx, dy, k + side) + w.y * sample_paving(uv, dx, dy, k + vec2(1., 0.)) +
	       w.z * sample_paving(uv, dx, dy, k + vec2(0., 1.));
}

void fragment() {
	bool bridge = kind == 94 || kind == 95;
	float ang = bridge ? .2016 : 1.096;
	vec2 u = vec2(cos(ang), sin(ang));
	vec2 v = vec2(-u.y, u.x);
	vec2 off = wp.xz - (bridge ? vec2(-1540.2, 1491.6) : vec2(-522.443, 42.752));
	vec2 p = vec2(dot(off, u), dot(off, v));
	float x = p.x;
	float y = p.y;
	float lateral = abs(y);
	float low = texture(wash, p * vec2(.0321, .05713)).r;
	float slow = texture(wash, p.yx * vec2(.1523, .08465)).g;
	vec2 uv = p * (kind == 95 ? .50505 : kind == 96 ? .16 : .33333);
	vec3 paint = texture(ground, uv).rgb;
	vec2 bump = texture(relief, uv).rg * 2. - 1.;
	float rough = texture(variation, uv).r;
	float spec = .22;
	float occ = 1.;
	float grit = .22;
	vec3 colour = paint;
	if (kind == 95) {
		// Red brown herringbone beyond the twin gate piers.
		colour = paint * vec3(.796, .623, .784) + vec3(.012, .011, .01);
		colour *= .816 + .48 * slow + .41 * low;
		occ = 1. - .43 * smoothstep(7.14, 8.28, lateral);
		grit = .462;
		rough = .44 + .314 * rough;
	} else if (kind == 96) {
		// The dark aggregate bands are aligned with the pale stone insets.
		vec2 pos = p / vec2(1.13, .61525);
		pos.x += .5 * mod(floor(pos.y), 2.);
		vec2 coord = abs(fract(pos) - .5);
		vec2 fw = clamp(fwidth(p) / vec2(1.13, .61525), vec2(.001), vec2(.58));
		vec2 joints = smoothstep(vec2(.492, .487) - fw * .5, vec2(.492, .487) + fw * .5, coord);
		float shade = heel_roll(floor(pos));
		colour = vec3(.228, .207, .175) * (.69 + 1.02 * paint.r) * (.826 + .266 * shade);
		colour *= 1. - .351 * max(joints.x, joints.y);
		colour *= .914 + .29 * low + .17 * slow;
		grit = .181;
		rough = .62 + .143 * rough;
	} else {
		// The aggregate scan is blended with a second oblique footprint to
		// avoid repeating any individual crack across the bridge.
		vec2 du = vec2(dot(uv, vec2(.636, -.912)), dot(uv, vec2(.912, .636))) + vec2(6.146, 2.715);
		colour = mix(walk_track(uv), max(paint, texture(ground, du).rgb), .252);
		colour = clamp(colour, vec3(.023), vec3(.457));
		colour = colour * (.889 + .47 * low + .22 * slow);
		rough = .382 + .43 * rough;
		if (kind == 94) {
			colour = vec3(.026, .019, .017) + colour * vec3(1.089, .991, .904);
			// Repaired tar strips, sealant at the swing-span ends, scuffed joins.
			float north = paving_band(y + .186, 1.01, .023) * paving_band(x - 112., 11., .063);
			float patch = paving_band(y - .147, 1.116, .043) * paving_band(x - 154.48, 8.812, .033);
			float seam = paving_band(x - 100., .129, .038) + paving_band(x - 169., .129, .038);
			float band = paving_band(lateral - 2.03 + .051 * sin(x * 1.371) + .21 * (low - .18), .043, .012);
			band *= smoothstep(.091, .31, slow + .38 * low);
			colour = mix(colour, colour * vec3(.537, .678, .784), max(north, patch));
			colour *= 1. - .50 * seam;
			float slip = paving_band(x - 100.294, .062, .023) + paving_band(x - 168.706, .062, .023);
			colour = mix(colour, vec3(.584, .568, .531), .536 * slip + .241 * band);
			float distance_post = abs(mod(x - 5.48 + 5.122, 10.244) - 5.122);
			float contact = exp(-.89 * distance_post * distance_post - 3.1 * pow(abs(lateral - 4.276), 2.));
			float lamp_x = 5.48 + 10.244 * floor((x - 5.48) / 10.244 + .5);
			if (lamp_x > 128. && lamp_x < 137.)
				contact = 0.;
			float kerb = abs(lateral - 4.369);
			occ = 1. - .601 * contact - .209 * exp(-8. * kerb) - .391 * smoothstep(7.57, 8.21, lateral);
			colour *= 1. - .085 * smoothstep(3.61, 5.54, lateral);
			float start = paving_band(x - 13.12, .167, .015) + paving_band(x - 13.95, .167, .015) +
			              paving_band(x - 14.78, .167, .015);
			colour = mix(colour, vec3(.675, .643, .574), .755 * start);
		} else {
			colour *= .867;
		}
	}
	vec3 n =
	    normalize(vec3(0., 1., 0.) + vec3(u.x, 0., u.y) * bump.x * grit - vec3(v.x, 0., v.y) * bump.y * grit);
	ALBEDO = colour * max(.19, occ);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = clamp(occ, .19, 1.);
	AO_LIGHT_AFFECT = .16;
}
