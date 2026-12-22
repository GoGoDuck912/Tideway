// Storey-height screens and pins on the harbour. Their original geometric
// width is baked in metres, along with a local (non-atlas) glass direction.
// A feature narrower than a pixel returns both metal and neighbouring sky.
// This works on thin geometry even when screen derivatives are degenerate.
uniform vec4 louvre_shape = vec4(1., 1., 1., 1.);
varying flat vec2 support;

vec3 under_screen(vec3 pos, vec3 view, float code, float shade) {
	float family = floor(code * .125 + .5);
	float angle = code - family * 8.;
	vec3 axis = vec3(cos(angle), 0., sin(angle));
	vec3 r = reflect(-view, axis);
	float facing = abs(dot(view, axis));
	float f = pow(1. - facing, 4.);
	float sky = smoothstep(11., 109., pos.y);
	float late = sunward.w;
	// Compressed approximation to the receiving panel under unresolved
	// frames. Direct and grazing light have different footprints.
	vec3 hue = vec3(.017, .03, .047);
	if (family < 2.5)
		hue = vec3(.067, .114, .187);
	if (family > 3.5)
		hue = vec3(.029, .044, .059);
	if (family > 5.5)
		hue = vec3(.051, .036, .023);
	float basin = .63 + .28 * sky + .277 * abs(r.x) + .55 * clamp(-r.y, .0, 1.);
	vec3 rim = vec3(.046, .081, .118) * f;
	return (hue * basin + rim) * (.78 + .22 * shade) * mix(1., .279, late);
}

void brushed_metal(vec2 span, vec3 normal, vec3 point, vec3 eye, float texels, float sky, inout vec3 a,
                   inout vec3 light, inout float m, inout float rough, inout float shine) {
	vec3 towards = normalize(eye - point);
	float pixel = span.x * texels * max(.26, abs(dot(normal, towards)));
	float lost = 1. - smoothstep(.127 * louvre_shape.x, 1.72 * louvre_shape.x, pixel);
	float high = smoothstep(4.3, 21., point.y);
	float covered = lost * (.57 + .43 * high) * louvre_shape.y;
	float glaze = step(4., span.y);
	float risk = clamp(covered * (.445 + .555 * glaze), 0., 1.);
	// Broadening just the unresolved glint avoids masking a visible face.
	float gloss = clamp(lost * louvre_shape.z, 0., 1.);
	shine *= 1. - .907 * gloss;
	m *= 1. - .971 * gloss;
	rough = mix(rough, .768, gloss);
	float luminance = max(.002, dot(a, vec3(.213, .715, .072)));
	float toe = clamp(.102 / luminance, .053, 1.);
	a *= mix(1., toe, lost * .912);
	if (glaze > .5) {
		vec3 plate = under_screen(point, towards, span.y, sky) * louvre_shape.w;
		light += plate * risk;
		a *= 1. - risk * .943;
	} else {
		a *= 1. - .587 * risk;
	}
}
