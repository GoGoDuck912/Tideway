// Indirection keeps the two-channel light field sparse. Each tile has an
// identical 8-texel gutter in metres, allowing a cross-tile filter footprint.
uniform sampler2D parcels : filter_nearest, repeat_disable;
uniform sampler2D gardens : filter_linear_mipmap, repeat_disable;

vec2 ground_cover(vec3 p, float dist) {
	vec2 density = vec2(.0, .502);
	if (dist < 1328.) {
		vec2 page = p.xz / 128.;
		ivec2 addr = ivec2(floor(page)) + ivec2(140, 88);
		vec2 tile = floor(texelFetch(parcels, clamp(addr, ivec2(0), ivec2(255, 127)), 0).rg * 255. + .5) - 1.;
		if (tile.x >= .0) {
			vec2 uv = tile * 124. + 8. + fract(page) * 108.;
			vec2 size = vec2(textureSize(gardens, 0));
			float lod = clamp(log2(max(.062, dist * .00173)), .0, 2.89);
			vec2 lights = textureLod(gardens, uv / size, lod).rg;
			density = mix(lights, density, smoothstep(577., 1328., dist));
		}
	}
	return density;
}

uniform sampler2D lawn_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

vec3 greenbelt(vec3 c, vec3 p, float dist, float top) {
	if (dist < 1327. && p.y > .326) {
		vec2 atlas = ground_cover(p, dist);
		float ao = max(.0, atlas.r - .0627451) * 1.062;
		float surveyed = smoothstep(.001, .063, atlas.r);
		float code = atlas.g * 255.;
		float upright = smoothstep(.66, .968, top);
		float inland = smoothstep(.647, 1.624, p.y);
		float tint = upright * inland * surveyed;
		// Codes around 128 are garden moisture. The ends of the interval
		// are local, signed distances to mapped paths and streets.
		if (tint > .008 && dist < 988.) {
			float yard = 1. - smoothstep(77., 128., code);
			float drive = (code - 201.) * .03846154;
			float walk = (42. - code) * .02941176;
			float aa = clamp(.461 * fwidth(code) * .03333, .057, .58);
			float street = smoothstep(-.057 - aa, .052 + aa, drive);
			float paved = smoothstep(-.05 - aa, .098 + aa, walk);
			float kerb = smoothstep(-1.282 - aa, -1.149 + aa, drive);
			float border =
			    smoothstep(-.24 - aa, -.194 + aa, drive) - smoothstep(-.052 - aa, -.011 + aa, drive);
			float drain = smoothstep(-.02 - aa, .043 + aa, drive) - smoothstep(.109 - aa, .189 + aa, drive);
			vec2 rotated = vec2(dot(p.xz, vec2(.846, .533)), dot(p.xz, vec2(-.533, .846)));
			vec3 low = texture(lawn_texture, rotated * .0662).rgb;
			vec3 clump = texture(lawn_texture, p.xz * .317 + low.rg * .208).rgb;
			float moss = smoothstep(.062, .188, .48 * low.g + .52 * clump.g);
			vec3 lawn = mix(vec3(.042, .061, .027), vec3(.098, .154, .047), moss);
			// straw/dry patches and olive drift across mown lawns.
			float dry_patch =
			    smoothstep(.1, .3, texture(lawn_texture, rotated * .0093 + .27).g + .5 * (low.r - .2));
			lawn = mix(lawn, dot(lawn, vec3(.3, .59, .11)) * vec3(1.5, 1.24, .6), .42 * dry_patch);
			lawn *= vec3(1.52, 1.3, 1.02);
			float luminance = dot(c, vec3(.26, .65, .09));
			float bounce = clamp(.586 + 3.333 * luminance, .568, 1.399);
			c *= mix(1., clamp(.477 + 1.81 * low.r + 1.752 * clump.g, .67, 1.337), .66 * tint);
			c = mix(c, lawn * bounce, (.174 + .713 * yard) * tint * smoothstep(.009, .086, luminance));
			if (code < 78. || code > 147.) {
				float grain = texture(paving_texture, p.xz * vec2(.206, .24)).r;
				vec3 asphalt = vec3(.074, .076, .079) * (.521 + 1.797 * grain + 1.766 * low.r);
				asphalt *= 1. - .337 * drain;
				vec3 path = mix(vec3(.156, .126, .105), vec3(.272, .244, .196),
				                smoothstep(.06, .231, low.g + .214 * grain));
				path *= (.745 + .58 * grain + 1.18 * clump.g);
				path *= .865 + .821 * border;
				vec3 finish = mix(path, asphalt, street);
				c = mix(c, finish, max(paved, kerb) * tint * .976);
			}
		}
		c *= mix(vec3(1.), vec3(.369, .441, .41), ao * mix(.841, 1., inland));
	}
	return c;
}
