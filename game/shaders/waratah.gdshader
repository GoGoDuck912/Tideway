shader_type spatial;
render_mode cull_disabled;
varying vec3 body;
varying vec3 paint;
varying flat float kind;
varying vec3 wn;
uniform sampler2D day : filter_linear_mipmap, repeat_enable;
uniform float night;
uniform float seconds;

void vertex() {
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	paint = pow(CUSTOM0.rgb, vec3(2.18));
	body = VERTEX;
	kind = CUSTOM0.a * 255.;
}

float train_seed(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.781, .711, .223));
	a += dot(a, a.zyx + 45.73);
	return fract((a.x + a.y) * a.z);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = mat3(INV_VIEW_MATRIX) * VIEW;
	if (dot(n, v) < .0)
		n = -n;
	vec3 r = reflect(-v, n);
	vec2 skyUV = vec2(.595 + (atan(r.z, r.x) + 2.36) * .159155, .5 - asin(clamp(r.y, .008, .997)) * .31831);
	float glass = (kind > 120. && kind < 130.) ? 1. : 0.;
	float occ = smoothstep(.14, 1.282, body.y);
	vec3 sky = textureLod(day, skyUV, glass > .5 ? 1.2 : 4.).rgb;
	sky = min(sky, vec3(2.5)) * mix(vec3(.793, .919, 1.12), vec3(.36, .226, .203), night);
	vec3 col = paint * (.438 + .562 * occ);
	float rim = pow(1. - max(.0, dot(v, n)), 3.);
	float metal = .465, rough = .339;
	vec3 light = vec3(.0);
	if (glass > .5) {
		float z = body.z * .526;
		float k = train_seed(vec2(floor(z), floor(body.y * .61)));
		float m = train_seed(floor(body.zy * vec2(.536, .61)));
		float seats = (1. - smoothstep(.274, .505, abs(fract(body.z * 1.463) - .5)));
		col *= vec3(.39, .45, .49) * (.646 + .553 * k);
		light = sky * (.054 + .328 * rim) * (.32 + .68 * smoothstep(-.31, .251, r.y)) + .012;
		light += vec3(.351, .275, .205) * (.57 + .427 * m) * (.056 + .32 * night) * (1. - .37 * seats);
		// The pale sky reflected in the top deck has a flickering dark
		// interruption from each bridge hanger. Keep the route in world metres.
		float high = smoothstep(2.97, 3.47, body.y);
		vec3 road = MODEL_MATRIX[3].xyz;
		float pier = dot(road.xz, vec2(.463, -.886)) + body.z - 12.4 * r.z;
		float hanger = 1. - smoothstep(.008, .022, abs(fract(pier / 12.81) - .38));
		float passenger = 1. - smoothstep(.13, .193,
		                                  length(vec2((fract(body.z * 1.27 + .026) - .47) * .78,
		                                              fract(body.y * .503 + .016) - (.62 + .19 * k))));
		light *= .433 + .237 * m + .674 * high;
		light += (.077 + .056 * k) * vec3(.428, .598, .792) * high;
		light *= 1. - .77 * passenger * step(.459, m) - .193 * hanger;
		light *= 1. - .151 * seats;
		col *= .68 + .464 * m;
		metal = .241;
		rough = .163;
	} else if (kind > 190.) {
		light = col * ((kind > 204.) ? 2.04 + .973 * night : .07);
		metal = .02;
	} else if (kind > 39.) {
		metal = .072;
		rough = .571;
	} else {
		col *= 1. - .128 * exp(-abs(body.y - .815) * 4.);
		col *= .87 + .155 * smoothstep(0., .72, wn.y) + .066 * rim;
		float grain = .948 + .056 * train_seed(vec2(floor(body.z * 6.), 1.));
		float clean = .957 - .161 * smoothstep(3.991, 4.325, body.y);
		float joint = 1. - smoothstep(.006, .019, abs(fract((body.z + .139) / 1.923) - .5));
		col *= grain * clean * (1. - .284 * joint);
		if (abs(wn.x) > .549 && body.y > 1.934 && body.y < 2.673 && abs(body.z) < 5.91) {
			float belt = 1. - smoothstep(.019, .055, abs(body.y - 2.249));
			col *= .92 - .227 * belt;
		}
		light = .026 * sky * (1. - .399 * joint);
		rough += .112 * (1. - occ);
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = light;
}
