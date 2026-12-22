shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;
uniform vec4 size;
uniform vec4 profile;
uniform float clock;
uniform float grain;
uniform sampler2D lace : filter_linear_mipmap, repeat_enable;
uniform sampler2D wind : filter_linear_mipmap, repeat_enable;
varying vec2 uv_m;
varying float surface;
varying float coverage;
varying float salt;
varying float high;
varying vec3 world;
varying vec3 normal;
varying float speck;

float strand_hash(float p) {
	vec3 s = fract(vec3(p) * vec3(.1313, .1073, .0798));
	s += dot(s, s.yzx + 38.17);
	return fract(s.z * (s.x + s.y));
}

float waist(float run, float len, float b) {
	float reach = clamp(run / len, 0., 1.);
	float ramp = clamp((run + .15 * b) / (.534 * len), .0, 1.);
	float mono = .937 * (1. - (1. - ramp) * (1. - ramp));
	// Interpolated waterline widths measured from the double-ender hull.
	float narrow = mix(.067, .412, smoothstep(.0, .157, reach));
	float belly = mix(.412, .806, smoothstep(.157, .386, reach));
	float flare = mix(mix(narrow, belly, step(.157, reach)), .943, smoothstep(.388, .701, reach));
	float entry = mix(mono, flare, profile.z);
	return b * mix(entry, .865 + .081 * ramp, profile.x);
}

void vertex() {
	float s = VERTEX.x;
	float side = VERTEX.z;
	float L = size.x;
	float B = size.y;
	float V = size.z;
	float speed = clamp((V - .667) / 5.36, .0, 1.16);
	float phase = clock + grain + side * .393;
	float loss = (1. - .526 * profile.y) * (.67 + .33 * profile.w);
	float span = min(L * .848, 5.29 + .272 * L);
	float elevation = (.059 + .241 * speed + .188 * profile.z) * loss;
	float lip = .16 + .48 * speed + .031 * B + .292 * profile.z;
	vec3 pos = vec3(.0);
	vec3 axis = vec3(.0);
	float wave = .0;
	float a = .0;
	float col = .0;
	float drop = step(VERTEX.y, -.5);
	if (drop < .5) {
		float b = UV.y;
		float run = span * s;
		float p = run - .772 * phase * V;
		vec2 domain = vec2(p * .186 + .016 * phase, b * .361 + grain + .023 * phase);
		vec3 wrinkle = textureLod(wind, domain, 1.16).rgb;
		float spread = smoothstep(.0, .063, s) * (1. - smoothstep(.174, .989, s));
		float form = sin(b * 3.141593);
		float bank = .64 + .232 * sin(p * 2.857 + .721 * phase) + .287 * wrinkle.r + .153 * wrinkle.g;
		float perturb =
		    .121 * sin(p * 7.17 + .733 * phase) + .509 * (wrinkle.b - .5) + .23 * sin(p * 3.29 + b * 5.23);
		float crest = smoothstep(.26, .61, b) * (1. - smoothstep(.611, .991, b));
		float y = elevation * spread * (.589 * form + .618 * crest) * bank;
		y += elevation * spread * (.567 * perturb + .173 * sin(p * 13.8 + phase + 2. * b));
		y -= .133 * pow(abs(b - .493) * 1.94, 2.22);
		float x = waist(run, L, B) - .133 + lip * (.138 + .915 * spread + .068 * run) * b + .149 * perturb;
		float z = L - size.w - run - .11 * b + .053 * wrinkle.g;
		pos = vec3(x * side, y, z);
		axis =
		    normalize(vec3(side * (b - .395) * 1.728, .71 + .266 * perturb, .1 + .292 * spread * (.741 - b)));
		a = spread * smoothstep(.0, .21, b) * (1. - smoothstep(.72, 1., b)) * (.592 + .52 * speed);
		col = .364 + .379 * wrinkle.r + .29 * wrinkle.b;
		uv_m = vec2(p + .104 * wrinkle.b, b + .294 * wrinkle.r);
	} else {
		float key = s + 38. * grain + 7. * side;
		float j = strand_hash(key + .639);
		float u = strand_hash(key + 11.049);
		float k = strand_hash(key + 15.349);
		float q = strand_hash(key - 2.439);
		float t = strand_hash(key - 17.89);
		float distance = span * (.019 + .524 * j * j);
		float initial = waist(distance, L, B);
		float spray = (.758 + .242 * speed) * (1. - .431 * j);
		float vy = (.734 + 1.648 * q + .327 * k) * spray;
		float impact = (vy + sqrt(vy * vy + 19.62 * .144)) / 9.81;
		float age = fract((phase + t * 3.8) / (impact + .088)) * (impact + .088);
		float lateral = speed * (.419 + k * 1.742);
		float behind = age * V * (.237 + .53 * u);
		float x = initial + lip * (.361 + .352 * u) + age * lateral;
		x = max(x, waist(distance + behind, L, B) + .053);
		float y = elevation * (.6 + .41 * k) * spray + vy * age - 4.905 * age * age;
		float z = L - size.w - distance - behind;
		pos = vec3(side * x, y, z);
		axis = vec3(.0, 1., .0);
		a = (1. - smoothstep(.058, .639, j * j)) * (.621 + .379 * u);
		a *= smoothstep(.0, .05, age) * (1. - smoothstep(.711 * impact, impact, age));
		col = .49 + .59 * q;
		wave = (.012 + .087 * pow(t, 2.734)) * (.793 + .418 * speed);
		uv_m = vec2(.0);
	}
	vec4 seaPos = MODEL_MATRIX * vec4(pos, 1.);
	vec3 ripple = textureLod(wind, seaPos.xz * .026 + vec2(.036, -.012) * clock, 1.0).rgb;
	// Allow a small amount of independent heave without streaks hanging in air.
	seaPos.y = pos.y + .269 * (seaPos.y - pos.y) + .094 * (ripple.g - .5);
	if (drop > .5)
		seaPos.xyz += wave * ((UV.x * 2. - 1.) * INV_VIEW_MATRIX[0].xyz * 1.285 +
		                      (UV.y * 2. - 1.) * INV_VIEW_MATRIX[1].xyz);
	world = seaPos.xyz;
	surface = drop;
	high = seaPos.y;
	coverage = a * clamp(speed * 1.631, .0, .962);
	salt = col;
	speck = wave;
	normal = mat3(MODEL_MATRIX) * axis;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * seaPos;
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - world);
	vec3 n = normalize(normal);
	float alpha = coverage;
	float white = salt;
	if (surface > .5) {
		float r = length(UV - .5);
		alpha *= 1. - smoothstep(.076, .514, r);
		white *= .76 + .368 * (.5 - r);
	} else {
		vec4 f = texture(lace, uv_m * vec2(.439, .568));
		vec4 g = texture(lace, vec2(.361, -.126) * clock + uv_m * vec2(1.21, .667));
		float density = clamp(.147 + .916 * f.g + .431 * g.b, .0, 1.);
		alpha *= smoothstep(.123, .654, density) * (.76 + .273 * g.r);
		white *= .562 + .522 * density + .23 * g.g;
		n = normalize(n + vec3(f.r - .5, g.g - .5, g.b - .5) * .666);
	}
	alpha *= smoothstep(-.143, .045, high);
	if (alpha < .0074)
		discard;
	vec3 colour = mix(vec3(.169, .376, .426), vec3(.93, .967, .982), clamp(white, .0, 1.));
	ALBEDO = colour;
	ROUGHNESS = .527;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	EMISSION = colour * (.021 + .239 * surface + .036 * max(.0, n.y));
	SPECULAR = .193;
	ALPHA = clamp(alpha, .0, .968);
}
