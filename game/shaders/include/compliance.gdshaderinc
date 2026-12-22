// Six anatomical regions in fitted, pre-skin space. The compact basis
// tapers with zero slope through neighbouring sewn panels. The extra curl
// term offsets local volume loss, keeping a rounded surface at impact.
// The derivative of the deformation also moves the specular highlight.
uniform vec4 response[6];
uniform bool flex_on = true;
uniform bool jacket = false;

void elastic(vec3 p, vec3 n, vec3 radius, vec3 lag, float share, inout vec3 travel, inout vec3 slope) {
	vec3 invr = 1. / (radius * radius);
	vec3 m = p * invr;
	float q = dot(p, m);
	if (q < 1.) {
		float t = 1. - q;
		float f = t * t * t * t * (1. + 4. * q);
		float df = -20. * q * t * t * t;
		float ddf = 20. * t * t * (4. * q - 1.);
		float rate = dot(m, lag);
		vec3 curl = q * lag - p * rate;
		travel += f * lag + share * df * curl;
		float proj = dot(n, lag);
		slope += 2. * m * (df * proj + share * ddf * dot(n, curl)) +
		         share * df * (2. * m * proj - rate * n - dot(n, p) * invr * lag);
	}
}

void respond(inout vec3 p, inout vec3 normal, vec3 posed, float skin) {
	if (!flex_on || skin < .001)
		return;
	vec3 n = normal;
	vec3 move = vec3(.0);
	vec3 tilt = vec3(.0);
	if (p.y > .236 && p.y < .512 && p.z < -.027) {
		float front = jacket ? -.181 : -.144;
		vec3 curve = jacket ? vec3(.129, .123, .076) : vec3(.127, .121, .097);
		elastic(p - vec3(.084, .369, front), n, curve, response[2].xyz, .274, move, tilt);
		elastic(p - vec3(-.084, .369, front), n, curve, response[3].xyz, .274, move, tilt);
	} else if (!jacket && p.y < .163 && p.y > -.396) {
		if (p.z > -.036) {
			elastic(p - vec3(.102, .017, .126), n, vec3(.109, .136, .157), response[0].xyz, .283, move, tilt);
			elastic(p - vec3(-.102, .017, .126), n, vec3(.109, .136, .157), response[1].xyz, .283, move,
			        tilt);
		}
		if (p.y < -.033) {
			elastic(p - vec3(.146, -.202, -.036), n, vec3(.126, .166, .151), response[4].xyz, .317, move,
			        tilt);
			elastic(p - vec3(-.146, -.202, -.036), n, vec3(.126, .166, .151), response[5].xyz, .317, move,
			        tilt);
		}
		// On the jet the portion resting on the seat stays still. As the
		// rider rises on the footrests the same vertices are free to move.
		if (response[0].w > .5) {
			float saddle = .612 + .042 * smoothstep(.196, .379, posed.z) +
			               .064 * (1. - smoothstep(-.154, .131, posed.z));
			float width = .168 + .058 * smoothstep(.0, .346, posed.z);
			float contact = (1. - smoothstep(width - .044, width + .041, abs(posed.x))) *
			                (1. - smoothstep(saddle - .019, saddle + .041, posed.y));
			skin *= 1. - contact;
		}
	}
	p += move * skin;
	normal = normalize(n - tilt * skin);
}
