shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Pink aggregate of the podium and the separate salt-stained precast
// promenade. Coordinates are aligned with the west side of the podium.
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D veins : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D age : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cut : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 sunward = vec4(-.46, .759, -.46, .0);
uniform float seconds = .0;
varying vec3 world_pos;
varying vec3 plane_n;
varying vec4 pigment;

void vertex() {
	world_pos = VERTEX;
	plane_n = NORMAL;
	pigment = vec4(pow(CUSTOM0.rgb, vec3(2.18)), CUSTOM0.a);
}

float tidal_seed(vec2 a) {
	vec3 t = fract(a.xyx * vec3(.1031, .11369, .13787));
	t += dot(t, t.yzx + 33.33);
	return fract((t.x + t.y) * t.z);
}

float tide_pattern(vec2 u) {
	vec2 s = fract(u);
	s = s * s * (3. - 2. * s);
	vec2 f = floor(u);
	return mix(mix(tidal_seed(f), tidal_seed(f + vec2(1., .0)), s.x),
	           mix(tidal_seed(f + vec2(.0, 1.)), tidal_seed(f + 1.), s.x), s.y);
}

void fragment() {
	vec3 p = world_pos;
	vec3 normal = normalize(plane_n);
	vec3 view = normalize(CAMERA_POSITION_WORLD - p);
	if (dot(normal, view) < .0)
		normal = -normal;
	vec3 left = vec3(.97366, .0, .22801);
	vec3 inland = vec3(-.22801, .0, .97366);
	vec3 relative = p + vec3(65.93, .0, 64.09);
	vec2 local = vec2(dot(relative, left), dot(relative, inland));
	vec3 along = abs(normal.y) > .72 ? left : normalize(cross(normal, vec3(.0, 1., .0)));
	vec3 up = normalize(cross(along, normal));
	along = normalize(cross(normal, up));
	vec2 s = vec2(dot(p, along), dot(p, up));
	vec2 slab = abs(normal.y) < .7 ? s : local;
	vec2 a = slab * vec2(.363, .431) + vec2(.79, 1.36);
	vec2 b = slab * vec2(.936, .584) + local * .102;
	vec2 c = slab * vec2(.1333, .072);
	// The fine mineral inclusions are distinct from the broad runoff. Keep the
	// latter in world space across seam lines and at the ends of the plinth.
	float g = texture(aggregate, a).r;
	float x = texture(veins, b).g;
	float old = texture(age, c).r;
	vec2 nm = texture(cut, b).xy - .5;
	float wash = tide_pattern(local * .621 + vec2(p.y * .022, .0));
	float coarse = tide_pattern(local * .162 + vec2(.0, p.y * .109));
	float streak = tide_pattern(local * 3.731 + vec2(.0, p.y * .187));
	float skin = clamp(1. + .73 * (g - .174) + 1.15 * (x - .142) + 1.41 * (old - .175), .734, 1.179);
	float mottled = .877 + .097 * wash + .042 * coarse + .051 * streak;
	vec3 colour = pigment.rgb * vec3(.91, .935, .967) * skin * mottled;
	float side = 1. - abs(normal.y);
	float shadow = clamp(.131 + 1.14 * pigment.a, .13, 1.);
	float top = smoothstep(.689, .957, normal.y);

	float gloss = .689 + .167 * old;
	// The water-facing walls have a different finish below the coping.
	float salt = side * (1. - smoothstep(3.37, 3.55, p.y));
	float tide = p.y - .083 * sin(p.x * .766 + p.z * .452 + seconds * 2.48) -
	             .048 * sin(p.z * 2.671 - p.x * .92 - seconds * 1.47);
	float splash = .204 * wash + .135 * streak + .292 * coarse + 2.78 * (x - .142);
	float wet = (1. - smoothstep(.41, .81, tide - splash * .689)) * salt;
	float rush = (1. - smoothstep(.017, .391, tide - splash * .247)) * salt;
	float wrack = 1. - smoothstep(.013, .158, abs(p.y - (.912 + .176 * wash + .106 * streak)));
	float bands = clamp(
	    1. - .202 * (1. - smoothstep(.72, 1.97, p.y - .31 * splash)) - .175 * wrack * (1. - streak), .51, 1.);
	colour *= mix(1., bands * (.712 + .279 * wash + .145 * streak), salt);
	colour = mix(colour, colour * vec3(.386, .426, .323), wet);
	colour = mix(colour, vec3(.0198, .0247, .0134) * (1.96 * wash + .63 * streak + .27), rush * .897);
	float ripple = tide_pattern(local * .227 + vec2(seconds * .72, -seconds * .47) + p.y * 1.15);
	float focus = exp(-abs(ripple - .61) * 27.);
	vec3 swell = vec3(.057, .071, .055) * focus * (1. - smoothstep(.15, 1.614, p.y)) * salt;
	float water_glint = max(.0, dot(sunward.xyz, normal)) * (1. - sunward.w);
	gloss = mix(gloss, .239 + .076 * streak, wet);
	// Preserve the dark recesses under the balcony and foyer overhangs.
	float bay = smoothstep(8.52, 13.63, local.x) * (1. - smoothstep(16.8, 19., local.x));
	bay *= smoothstep(21., 26., local.y) * (1. - smoothstep(122., 130., local.y));
	float soffit = smoothstep(4.7, 7.39, p.y) * (1. - smoothstep(7.45, 7.61, p.y));
	float line = .93 + .064 * top - .343 * soffit * side * bay - .16 * (1. - smoothstep(3.77, 4.45, p.y));
	float corner = 1. - .221 * (1. - top) * exp(-abs(p.y - 3.892) * 4.784);
	colour *= line * corner * mix(.628, 1., shadow);
	colour *= .712 + .288 * smoothstep(-.72, .24, normal.y);
	vec3 perturbed = normalize(normal + (.107 + .079 * salt) * (along * nm.x + up * nm.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * perturbed);
	ALBEDO = colour;
	SPECULAR = .217 + .174 * wet;
	ROUGHNESS = gloss;
	AO = shadow;
	AO_LIGHT_AFFECT = .184;
	EMISSION = swell * water_glint;
}
