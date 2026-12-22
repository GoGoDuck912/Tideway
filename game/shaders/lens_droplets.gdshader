shader_type canvas_item;
render_mode unshaded, blend_mix;
uniform sampler2D plate : hint_screen_texture, filter_linear, repeat_disable;
uniform vec2 key = vec2(.4, -.9165);
uniform vec3 sun = vec3(1., .973, .871);
varying flat vec4 seed;

void vertex() {
	seed = COLOR;
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float l = seed.x * 27.241;
	float mild = seed.w;
	p.x += .043 * sin(p.y * 5.73 + l) + .073 * p.y * sin(l * 1.228);
	p.y *= 1. + .144 * p.x + .063 * sin(p.x * 6. + l * 2.);
	p.y += .062 * sin(l);
	float r2 = dot(p, p);
	if (r2 > .925)
		discard;
	float r = sqrt(r2 + .0001);
	float flare = seed.y;
	vec2 n = p * inversesqrt(r2 + .063);
	float bulge = 1. - smoothstep(.04, .953, r);
	float radius = (4.23 + 27.8 * seed.z) * (1.37 - .92 * bulge);
	vec2 bend = -p * (.38 + 1.45 * (1. - bulge)) * radius;
	vec2 uv = SCREEN_UV + SCREEN_PIXEL_SIZE * bend;
	vec2 span = SCREEN_PIXEL_SIZE * (.61 + 1.59 * seed.z);
	vec3 milk =
	    (texture(plate, uv + span).rgb + texture(plate, uv - span).rgb +
	     texture(plate, uv + vec2(span.y, -span.x)).rgb + texture(plate, uv + vec2(-span.y, span.x)).rgb) *
	    .25;
	float caustic = max(0., dot(n, -key));
	float rim = exp(-24. * pow(abs(r - .59), 2.));
	float fleck = smoothstep(.84, .999, dot(n, key)) * exp(-35. * pow(abs(r - .46), 2.));
	float secondary = smoothstep(.39, .97, caustic) * rim;
	float high = dot(milk, vec3(.22, .71, .07));
	vec3 bead = milk * mix(.704, 1.019, bulge);
	bead += sun * (secondary * .247 + fleck * .483) * (.625 + .794 * high);
	bead += vec3(.032, .054, .064) * bulge;
	float boundary = 1. - smoothstep(.4 + .17 * mild, .948, r);
	float veil = (.416 + .38 * rim) * boundary;
	COLOR = vec4(bead, clamp((veil + .32 * fleck) * flare, .0, .872));
}
