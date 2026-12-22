shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D negative : hint_screen_texture, filter_linear, repeat_disable;
uniform vec4 shutter; // pan x, pan y, speed ratio, roll speed
uniform vec4 film; // time, gain, first person, dusk
uniform vec2 principal = vec2(.5, .367);
uniform float corner = .112;
uniform float edge_filter = 1.;
const vec3 Y = vec3(.2126, .7152, .0722);

float salt(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(.06711056, .00583715))));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 offset = uv - principal;
	float strength = length(offset * vec2(1.3, .94));
	float streak = smoothstep(.09, .66, strength);
	vec2 anchor = uv - vec2(.5, .598);
	float subject = smoothstep(.122, .225, length(anchor * vec2(1.931, 1.)));
	subject *= mix(1., 1. - smoothstep(.463, .807, uv.y), film.z);
	// The ground plane optical flow grows below the vanishing line.
	float reach = smoothstep(-.012, .484, offset.y);
	vec2 radial = offset * shutter.z * reach * 5.58;
	vec2 roll = vec2(-anchor.y, anchor.x) * shutter.w;
	vec2 sweep = (shutter.xy + radial + roll) * streak * subject;
	sweep = clamp(sweep, vec2(-4.26), vec2(4.26)) * px * film.y;
	vec3 c = texture(negative, uv).rgb;
	vec3 a = texture(negative, uv + px * vec2(-.768, -.572)).rgb;
	vec3 b = texture(negative, uv + px * vec2(.572, -.768)).rgb;
	vec3 d = texture(negative, uv + px * vec2(.768, .572)).rgb;
	vec3 e = texture(negative, uv + px * vec2(-.572, .768)).rgb;
	vec3 average = (a + b + d + e) * .25;
	vec3 hi = max(max(a, b), max(d, e));
	vec3 lo = min(min(a, b), min(d, e));
	float outlier = length(max(c - hi, vec3(0.)) + max(lo - c, vec3(0.)));
	float halo = smoothstep(.04, .23, outlier);
	float fine = 1. - smoothstep(.11, .376, dot(hi - lo, Y));
	float amount = .045 + halo * .454 + fine * .02;
	vec3 image = mix(c, average, amount * edge_filter);
	// Subpixel fireworks on distant glass read as glitter. Limit isolated peaks
	// without pushing together solid edges like a dark mast crossing the sky.
	image += clamp((c - average) * vec3(.195, .206, .17), vec3(-.016), vec3(.016)) * fine * (1. - halo);
	// restrained unsharp on solid detail; isolated peaks (halo) and noise-level
	// differences are left alone. Limited so rails and masts cannot ring.
	vec3 detail = c - average;
	float gate = smoothstep(.006, .03, dot(abs(detail), Y)) * (1. - halo);
	image += clamp(detail * .42, vec3(-.045), vec3(.045)) * gate * edge_filter;
	vec3 past = texture(negative, uv - sweep * .714).rgb;
	vec3 future = texture(negative, uv + sweep * .714).rgb;
	float velocity = clamp(length(sweep / px) * .805, 0., 1.);
	image = mix(image, (past + future) * .5, velocity * .394);
	// Slightly warm daylight on the high values, cooler open shadows. Roll
	// towards neutral at specular white so that ceramic and foam stay clean.
	float l = dot(image, Y);
	float shade = 1. - smoothstep(.079, .532, l);
	float sun = smoothstep(.063, .57, l) * (1. - smoothstep(.64, .965, l));
	float saturation =
	    1.014 - .042 * smoothstep(.397, .793,
	                              max(max(image.r, image.b), image.g) - min(min(image.r, image.g), image.b));
	vec3 pigment = mix(vec3(l), image, saturation);
	pigment *= vec3(1.) + vec3(.023, .004, -.014) * sun + vec3(-.026, .002, .021) * shade;
	pigment += vec3(.003, .0045, .006) * shade * shade;
	vec2 filmUV = uv * 2. - 1.;
	float vignette = smoothstep(.049, 1.83, filmUV.x * filmUV.x + .61 * filmUV.y * filmUV.y);
	pigment *= 1. - vignette * corner;
	float shoulder = .039 * (l - .46) * (1. - 4. * (l - .5) * (l - .5));
	float noise = salt(FRAGCOORD.xy + vec2(floor(film.x * 24.) * 5.11, .0)) - .5;
	pigment += shoulder + .0043 * noise * (.27 + .73 * smoothstep(.0, .257, l));
	COLOR = vec4(clamp(pigment, vec3(0.), vec3(1.)), 1.);
}
