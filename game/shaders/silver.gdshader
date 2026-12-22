shader_type spatial;
render_mode cull_disabled;
uniform float seconds;
// Length of the flight path, turning radius, time of the crossing, velocity.
uniform vec4 reach;
uniform vec2 direction;

mat2 arc(float a) {
	float c = cos(a), s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	float t = seconds - reach.z;
	float tau = t * reach.w / reach.x * (1. + .056 * r.z) + r.x / reach.x;
	float cyc = sin(tau);
	float forward = cos(tau);
	vec2 off = vec2(-direction.y, direction.x);
	float yr =
	    .43 * r.y + .56 * sin(1.67 * tau + 4.6 * r.z + .051 * seconds) + .13 * cos(2.82 * tau + r.w * 8.);
	vec2 lateral = direction * (reach.x * cyc) + off * ((1. - forward) * reach.y + r.w * 3.76);
	vec2 v = normalize(direction * (reach.x * forward) + off * (reach.y * cyc));
	float speed = reach.w * length(vec2(forward, (reach.y / reach.x) * cyc));
	vec3 toward =
	    normalize(vec3(v.x, (.03 + .054 * r.z) * cos(1.67 * tau + r.z * 4.6 + .051 * seconds), v.y));
	vec3 right = vec3(-v.y, .0, v.x);
	mat3 flight = mat3(right, cross(-toward, right), -toward);
	float bank =
	    -atan(reach.w * reach.w * reach.y / (9.81 * reach.x * reach.x)) + .055 * sin(tau * 3.65 + r.y);
	// Bow at the elbow and a later turn of the primaries. A short active
	// downstroke alternates with longer holds in the updraft.
	float stride = (2.99 + .29 * r.w + .006 * speed) * seconds * 6.28318 + r.z * 5.4;
	float stroke = sin(stride + .115 * sin(stride + 1.21));
	float flap =
	    smoothstep(-.39, .343,
	               sin(1.391 * seconds + 6.2 * r.w + 2. * r.z) + .44 * sin(.739 * seconds + 2.1 * r.y) - .17);
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	if (UV.x > .5 && UV.x < 1.5) {
		float side = sign(p.x);
		float x = abs(p.x);
		float lift = side * (.139 + .048 * sin(1.073 * seconds + r.w * 3.) + flap * .818 * stroke);
		float bend =
		    side * (-.305 - .058 * cos(1.178 * seconds + r.y) + flap * (-.498 * cos(stride - .18) - .13));
		float ext = smoothstep(.188, .319, x);
		float twist = (.037 - .231 * cos(stride) * flap) * smoothstep(.079, .49, x);
		mat2 wrist = arc(bend * ext);
		mat2 shoulder = arc(lift * smoothstep(.022, .072, x));
		mat2 incidence = arc(twist);
		p.yz = incidence * (p.yz - vec2(.012, .047)) + vec2(.012, .047);
		n.yz = incidence * n.yz;
		p.xy = wrist * (p.xy - vec2(.252 * side, .022)) + vec2(.252 * side, .022);
		p.xy = shoulder * (p.xy - vec2(.038 * side, .022)) + vec2(.038 * side, .022);
		n.xy = shoulder * wrist * n.xy;
	} else if (UV.x > 1.5) {
		float fan = -.109 + .083 * flap * stroke;
		p.yz = arc(fan) * (p.yz - vec2(.012, .084)) + vec2(.012, .084);
		n.yz = arc(fan) * n.yz;
	}
	p.xy = arc(bank) * p.xy;
	n.xy = arc(bank) * n.xy;
	p.y -= .018 * flap * stroke;
	VERTEX = flight * p * (1. + r.w * .089) + vec3(lateral.x, yr, lateral.y);
	NORMAL = flight * n;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .742;
	SPECULAR = .257;
	EMISSION = COLOR.rgb * .067;
}
