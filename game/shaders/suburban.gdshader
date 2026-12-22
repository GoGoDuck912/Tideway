shader_type spatial;
render_mode cull_disabled;

uniform float seconds;
uniform float lamps;
uniform sampler2D road_profile : filter_nearest, repeat_disable;
uniform float run_length;
uniform float service_length;
uniform int sections;
varying vec3 local;
varying flat vec3 colour;
varying flat int tag;
varying flat float car_id;
varying flat float leading;
varying flat vec2 side_normal;
varying float station;

void vertex() {
	local = VERTEX;
	colour = pow(CUSTOM0.rgb, vec3(2.2));
	tag = int(CUSTOM0.a * 255. + .5);
	float speed = INSTANCE_CUSTOM.y;
	float line = INSTANCE_CUSTOM.x;
	float s = mod(97. + INSTANCE_CUSTOM.z + seconds * speed, service_length) - 97.;
	float u = s * float(sections) / run_length;
	int j = clamp(int(floor(u)), 0, sections - 1);
	vec4 a = texelFetch(road_profile, ivec2(j, 0), 0);
	vec4 b = texelFetch(road_profile, ivec2(j + 1, 0), 0);
	vec3 along = normalize(b.xyz - a.xyz);
	vec3 right = normalize(vec3(along.z, 0., -along.x));
	vec3 up = cross(along, right);
	vec3 world = mix(a.xyz, b.xyz, u - float(j));
	side_normal = right.xz;
	leading = sign(INSTANCE_CUSTOM.w);
	car_id = abs(INSTANCE_CUSTOM.w);
	vec3 shell = VERTEX * vec3(leading * sign(speed), 1., leading * sign(speed));
	station = s + shell.z;
	VERTEX = world + along * shell.z + right * (line + shell.x) + up * shell.y;
}

void fragment() {
	if (station < .0 || station > run_length)
		discard;
	vec3 N = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(N, VIEW) < .0)
		N = -N;
	vec3 wn = mat3(INV_VIEW_MATRIX) * N;
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, N);
	float side = abs(dot(side_normal, wn.xz));
	float height = local.y;
	float rim = 1. - dot(N, VIEW);
	float stripes = .5 + .5 * cos((station + ray.z * 8.) * .3172);
	float above = smoothstep(-.16, .861, ray.y);
	float sky = .177 + above * .64;
	vec3 lit = vec3(.0);
	vec3 reflected = mix(vec3(.153, .113, .071), vec3(.208, .337, .48), above);
	vec3 base = colour;
	float rough = .361;
	float metal = .372;
	if (tag == 1) {
		rough = .284;
		metal = .557;
		float cool = smoothstep(1.63, 3.77, height);
		float strip = sin(13.02 * height);
		float fw = max(.0001, fwidth(height));
		float panel_line = min(abs(height - 1.41), abs(height - 2.437));
		float press = (1. - smoothstep(.0, .035 + fw, panel_line)) * (.035 / (.035 + fw));
		base *= .65 + .178 * cool + .022 * strip + .045 * stripes - .263 * press * side;
		lit += reflected * (.031 + .126 * above + .309 * pow(rim, 4.1));
	} else if (tag == 2) {
		float spark = sin(car_id + 2.97 * local.z);
		float seat = smoothstep(.111, .222, abs(fract(local.z * 1.271) - .386));
		float low = 1. - smoothstep(.09, .446, abs(height - 1.453));
		float head =
		    1. - smoothstep(.0, .104, length(vec2(fract(local.z * .662) - .517, (height - 1.797) * .699)));
		float post = 1. - smoothstep(.041, .125, abs(fract(station / 48.463 + .521 + .073 * ray.z) - .5));
		float opacity = (.712 + .264 * seat - .341 * low * seat - .468 * head) * (.918 - .238 * post);
		base = vec3(.002, .004, .008);
		lit = opacity * (reflected * (.055 + .181 * sky + .646 * pow(rim, 3.42)) +
		                 vec3(.186, .169, .139) * lamps * (.844 + .124 * spark));
		lit += vec3(.004, .007, .011) * (1. + .37 * spark);
		rough = .166;
		metal = .149;
	} else if (tag == 3) {
		base *= vec3(.982, .843, .634);
		metal = .173;
		rough = .288;
		lit += reflected * (.038 + .272 * pow(rim, 4.1));
	} else if (tag == 4) {
		rough = .779;
		metal = .092;
	} else if (tag == 5) {
		rough = .47;
		metal = .427;
	} else if (tag == 6) {
		base = leading > .0 ? vec3(.881, .777, .658) : vec3(.34, .03, .01);
		lit = base * (leading > .0 ? 1.2 + lamps * 4.93 : .75 + lamps * 2.95);
	} else if (tag == 7) {
		float line = abs(fract((.247 * local.z + .37 * local.x + height * .119) * 54.) - .5);
		base *= .48 + .481 * smoothstep(.118, .261, line);
		if (side < .37 && height > 3.)
			lit = base * 1.8;
	}
	float occlusion = .548 + .452 * smoothstep(.539, 1.628, height);
	ALBEDO = base * occlusion;
	NORMAL = N;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = .363;
	EMISSION = lit * occlusion;
}
