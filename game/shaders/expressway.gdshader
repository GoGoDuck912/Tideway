shader_type spatial;
render_mode cull_disabled;
uniform float seconds;
uniform vec4 sunward;
varying vec3 pigment;
varying vec3 wn;
varying vec3 wp;

void vertex() {
	// Rigid cars follow the camber at their midpoint. Position wraps under cover
	// to the south of the public landing. UV is station in metres and lane.
	mat2 a = mat2(vec2(.882332859, -.47062589), vec2(.47062589, .882332859));
	vec2 origin = vec2(-1257., 1857.);
	vec2 p = transpose(a) * (VERTEX.xz - origin);
	float t = UV.x;
	float lane = UV.y;
	float x = mod(t + 169.4 + seconds * (12.023 + lane * 1.284), 316.783) - 169.4;
	float u = max(0., -x - 34.);
	float v = max(0., x - 46.);
	float h = 14.314 - .0176 * x + .000448 * u * u;
	float z = -25.122 - .001751 * (x + 4.01) * (x + 4.01) + .00577 * u * u - .002576 * v * v;
	float dz = -.003502 * (x + 4.01) - .01154 * u - .005152 * v;
	float slope = -.0176 - .000896 * u;
	vec2 right = normalize(vec2(1., dz));
	mat2 curve = mat2(right, vec2(-right.y, right.x));
	float off = (lane - 1.) * 3.526;
	vec2 road = vec2(x, z + off) + curve * (p - vec2(t, off));
	VERTEX.xz = origin + a * road;
	VERTEX.y += h + slope * (p.x - t);
	NORMAL.xz = a * curve * transpose(a) * NORMAL.xz;
	wn = NORMAL;
	wp = VERTEX;
	pigment = pow(CUSTOM0.rgb, vec3(2.18));
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 ray = normalize(CAMERA_POSITION_WORLD - wp);
	if (dot(n, ray) < .0)
		n *= -1.;
	float facing = dot(ray, n);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	float glass = step(pigment.r + .003, pigment.b) * step(pigment.b, .1);
	float edge = pow(1. - abs(facing), 2.89);
	ROUGHNESS = .241 - .137 * glass;
	METALLIC = .369;
	ALBEDO = pigment;
	float brake = step(.387, pigment.r) * step(pigment.g, .026);
	float bulb = step(.918, pigment.r) * step(.817, pigment.g);
	EMISSION = vec3(.086, .148, .213) * (edge * .631 + glass * .374) +
	           pigment * (brake + bulb) * (.391 + sunward.w * 3.37);
}
