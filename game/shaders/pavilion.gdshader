shader_type spatial;
render_mode cull_disabled;
uniform sampler2D marine : filter_linear_mipmap, repeat_enable;
uniform sampler2D salt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float late;
uniform bool pile;
varying vec3 position;

void vertex() {
	position = VERTEX;
	position.xz = mat2(vec2(.9393727128, -.3428978075), vec2(.3428978075, .9393727128)) *
	              (VERTEX.xz - vec2(6345.81, -6319.22));
}

float variation(vec2 q) {
	vec3 v = fract(q.xyx * vec3(.146, .117, .161));
	v += dot(v, v.yzx + 21.487);
	return fract((v.x + v.y) * v.z);
}

void fragment() {
	vec3 p = position;
	if (pile) {
		float u = p.x + p.z * .613;
		vec3 block = texture(salt, vec2(u, p.y) * vec2(.365, .305)).rgb;
		vec3 streak = texture(salt, vec2(u, p.y) * vec2(1.91, .173)).rgb;
		float grit = block.r * .62 + streak.r * .38;
		float tide = smoothstep(.535, 1.626, p.y + grit * .426);
		float top = smoothstep(1.74, 1.94, p.y);
		vec3 timber = mix(vec3(.016, .027, .024), vec3(.063, .051, .038), tide);
		vec3 patina = mix(vec3(.089, .127, .108), vec3(.317, .359, .323), smoothstep(1.79, 2.971, p.y));
		float drift = variation(vec2(floor(u / .723), 0.));
		vec3 colour = mix(timber, patina, top) * (.368 + .357 * drift + 1.227 * grit);
		ALBEDO = colour;
		EMISSION = colour * .042;
		SPECULAR = .259;
		ROUGHNESS = .58 + .254 * top;
	} else {
		vec2 pane = floor(vec2(p.x * 1.056, p.y * 1.17));
		float channel = variation(pane);
		vec3 n = vec3(.028 * (UV.x - .5) + .013 * sin(8.85 * p.y + channel),
		              .014 * cos(13.46 * p.x) + .04 * (channel - .5), 1.);
		vec3 incident = mat3(INV_VIEW_MATRIX) * VIEW;
		n.xz = transpose(mat2(vec2(.9393727128, -.3428978075), vec2(.3428978075, .9393727128))) * n.xz;
		vec3 r = reflect(-incident, normalize(n));
		vec2 uv = vec2(atan(r.x, -r.z) / 6.2831853 + .314, .495 - asin(clamp(r.y, -1., 1.)) / 3.14159);
		vec3 harbor = clamp(textureLod(marine, uv, 1.15).rgb, vec3(.0), vec3(1.92));
		float edge = 1. - .64 * smoothstep(.36, .557, abs(UV.x - .5));
		float high = smoothstep(.43, .689, UV.y);
		float room = variation(vec2(floor(p.x * .255), .79));
		vec3 lobby = mix(vec3(.005, .021, .022), vec3(.036, .025, .013), high);
		float glow = (.216 + .75 * room) * smoothstep(.502, .612, UV.y) * (1. - smoothstep(.812, .964, UV.y));
		float lamp = smoothstep(.55, .87, room) * glow;
		float angle = pow(1. - min(1., abs(incident.z)), 3.);
		vec3 light = harbor * vec3(.069, .084, .077) * (.25 + .52 * high + .92 * angle);
		light += vec3(.18, .102, .014) * (.655 + late) * lamp;
		EMISSION = (lobby * (.45 + .55 * channel) + light) * edge;
		ALBEDO = lobby * .47;
		SPECULAR = .026;
		ROUGHNESS = .39;
	}
}
