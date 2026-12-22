shader_type spatial;
render_mode cull_disabled;
global uniform vec4 cloud_offset;
global uniform vec4 sun_radiance;
uniform int part;
uniform sampler2D scan : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fine : filter_linear_mipmap, repeat_enable;
varying float access;
varying vec3 albedo;
varying vec3 local;

void vertex() {
	access = CUSTOM0.a;
	albedo = pow(CUSTOM0.rgb, vec3(2.23));
	vec2 q = VERTEX.xz + vec2(428., 501.);
	local = vec3(dot(q, vec2(.886, .463)), VERTEX.y, dot(q, vec2(.463, -.886)));
}

float flecks(vec2 q) {
	vec3 p = fract(q.xyx * vec3(.1031, .103, .0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Larger changes in colour stay visible from Walsh Bay, after individual
// blocks have fallen below the pixel footprint. Never sharpen a distant joint.
float silty(vec2 q) {
	vec2 a = floor(q);
	vec2 b = fract(q);
	b = b * b * (3. - 2. * b);
	return mix(mix(flecks(a), flecks(a + vec2(1., 0.)), b.x),
	           mix(flecks(a + vec2(0., 1.)), flecks(a + 1.), b.x), b.y);
}

vec3 bump(vec3 n, vec2 uv, vec2 slope, vec3 pos) {
	vec3 ex = dFdx(pos), ey = dFdy(pos);
	vec2 du = dFdx(uv), dv = dFdy(uv);
	vec3 dx = cross(ey, n), dy = cross(n, ex);
	vec3 t = dx * du.x + dy * dv.x, b = dx * du.y + dy * dv.y;
	float k = inversesqrt(max(.000000001, max(dot(t, t), dot(b, b))));
	return normalize(n + (t * slope.x + b * slope.y) * k * sign(dot(dx, ex)));
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.)
		n = -n;
	vec3 paint = albedo;
	vec3 norm = mat3(INV_VIEW_MATRIX) * n;
	float facing = clamp(dot(VIEW, n), .0, 1.);
	float d = length(VERTEX);
	float rough = .66;
	float metal = .044;
	if (part == 1 || part == 2) {
		// Each course is laid in metres. Long mineral streaks span several
		// courses. The much smoother trim must stand out on the tower.
		vec3 w = abs(vec3(dot(norm.xz, vec2(.886, .463)), norm.y, dot(norm.xz, vec2(.463, -.886))));
		vec2 coord = w.x > w.z ? local.zy : local.xy;
		if (w.y > .69)
			coord = local.xz;
		float border = step(.5, float(part - 1));
		vec2 st = coord / vec2(4.44, 5.147) + vec2(2.49, 1.563) * step(.0, local.z);
		vec2 swizzle = mat2(vec2(.239, .971), vec2(-.971, .239)) * st + vec2(.716, 2.326);
		vec2 large = coord * vec2(.037, .049);
		st = mat2(vec2(.895, -.446), vec2(.446, .895)) * st + texture(scan, large).rg * .115;
		vec3 granite = texture(scan, st).rgb;
		vec3 small = texture(scan, swizzle * 1.347).rgb;
		float mineral = texture(scan, mat2(vec2(.836, .548), vec2(-.548, .836)) * coord * vec2(.113, .084)).g;
		float lichen = texture(scan, swizzle / vec2(7.24, 7.81)).g;
		float runoff = texture(scan, coord / vec2(28.622, 97.21) + .17 * vec2(mineral, lichen)).r;
		float sampleA = dot(granite, vec3(.307, .533, .16));
		float profile = clamp(.914 + .546 * sampleA + .229 * small.g, .489, 1.613);
		vec2 m = coord * vec2(.728, 1.473);
		m.x += 2. * sign(local.x) * step(.0, norm.z);
		vec2 footprint = max(fwidth(m), vec2(.00033));
		float course = floor(m.y);
		float size = .815 + .32 * flecks(vec2(course, 61.189));
		m.x = m.x * size + .51 * mod(course, 2.) + .183 * flecks(vec2(course, .187));
		vec2 cell = fract(m) - .5;
		vec2 rim = .5 - abs(cell);
		vec2 joint =
		    1. - smoothstep(vec2(.008, .019) - .45 * footprint, vec2(.021, .037) + .45 * footprint, rim);
		joint *= min(vec2(1.), vec2(.249, .365) / footprint);
		float varstone = flecks(floor(m));
		float mask = 1. - smoothstep(.42, 1.71, max(footprint.x, footprint.y));
		float bed = 1. - smoothstep(.006, .058 + footprint.y, abs(rim.y - .071));
		vec2 bevel = sign(cell) * (1. - smoothstep(vec2(.017, .033), vec2(.059, .092) + footprint, rim));
		// Do not stack the source granite joints over the measured course lines.
		vec2 normalrg = (texture(fine, st * 1.073 + vec2(varstone * 2.39, course * .334)).rg - .5) * .209;
		normalrg += (texture(fine, swizzle * 1.887 + vec2(course * .711, varstone)).rg - .5) * .107;
		normalrg += (vec2(flecks(floor(m) + 2.68), varstone) - .5) * .103 * mask;
		float distressed = (1. - .734 * border);
		n = bump(n, coord,
		         (normalrg * distressed + bevel * vec2(.155, .227) * mask) * (1. - smoothstep(157., 507., d)),
		         VERTEX);
		float shade = clamp(.913 + .413 * mineral + .388 * lichen + .169 * runoff, .784, 1.212);
		vec3 ochre =
		    mix(vec3(.954, .976, 1.), vec3(1., .893, .832), smoothstep(.125, .364, runoff + .71 * mineral));
		paint *= mix(vec3(.535, .524, .503), vec3(.588, .576, .55), border) *
		         mix(vec3(1.), ochre, .64 * distressed);
		paint *= mix(1., profile * shade, distressed) * (.998 + .286 * (varstone - .5) * mask);
		paint *= 1. + .061 * bed * mask - .54 * max(joint.x, joint.y) * mask;
		paint *= .66 + .34 * access;
		vec2 wh = coord + sign(local.xz) * vec2(13.354, 41.217);
		float rain = silty(wh * vec2(.396, .049) + mineral * .11);
		float tide = silty(wh * vec2(.123, .393) + rain * .24);
		float rust = silty(wh * vec2(.079, .073));
		float veins = silty(wh * vec2(2.307, .209) + mineral * .349);
		float debris = mix(.68, 1., distressed);
		float ash = (rain - .5) * .172 + (tide - .5) * .192 + (rust - .5) * .154 + (veins - .5) * .122;
		paint *= 1. + ash * debris;
		paint *= mix(vec3(.943, .972, 1.045), vec3(1.076, 1.013, .943), rust);
		float height = local.y;
		float u = abs(abs(local.z) - 282.386);
		float depth = max(0., 9.98 - min(79., max(0., height)) * .0585);
		float lintel = 1. - smoothstep(.02, .64, abs(height - 86.2));
		float cap = 1. - smoothstep(.0, 2.34, max(.0, 78.93 - height));
		float upperShade = (1. - smoothstep(78.8, 79.2, height)) * cap;
		float down = (1. - smoothstep(84.66, 88.6, height)) * smoothstep(69.5, 76., height);
		float edgeShade = 1. - smoothstep(.0, .81, max(0., u - 4.55));
		float fluted = (1. - smoothstep(74.8, 76.1, height)) * smoothstep(51.2, 53., height);
		float wallY = (1. - smoothstep(.64, .91, w.z)) * step(.5, w.x);
		float jamb = smoothstep(4.18, 4.63, u) * edgeShade * fluted * wallY;
		float sillRun = smoothstep(29.4, 49., height) * (1. - smoothstep(49.9, 50.03, height));
		float efflorescence = smoothstep(.13, .74, rain * .83 + .34 * veins);
		float buttress = 1. - smoothstep(.0, .69, abs(abs(local.x) - 20.21 - depth + .54));
		float underLip = (1. - smoothstep(5.041, 6.755, u)) * sillRun * wallY;
		float weathering = (.42 * underLip + .148 * buttress + .414 * down + .173 * fluted * wallY);
		paint *= 1. - (.26 * lintel + .271 * upperShade + .199 * jamb + weathering * efflorescence * .824);
		paint *= 1. - .296 * (1. - smoothstep(.0, .92, abs(height - 6.42)));
		paint *= 1. - .327 * smoothstep(87.03, 87.27, height);
		paint *= 1. - .191 * (1. - smoothstep(.0, 1.34, abs(height - 57.58))) *
		                  (1. - smoothstep(.25, 1., u - 4.4)) * wallY;
		// Water traces and returns underneath the projecting stone work.
		float eave =
		    1. - smoothstep(.025, 1.13,
		                    min(abs(local.y - 76.029), min(abs(local.y - 79.173), abs(local.y - 57.35))));
		float bow = abs(abs(local.z) - 282.345);
		float window = smoothstep(45., 52.36, local.y) * (1. - smoothstep(52.184, 52.479, local.y)) *
		               (1. - smoothstep(2.691, 4.935, bow));
		paint *= 1. - .184 * eave - .362 * window;
		paint *= 1. - .151 * smoothstep(74., 78.63, local.y) * smoothstep(.086, .32, runoff);
		float foot = 1. - smoothstep(.4, 6.1, local.y);
		paint *= vec3(1.02, 1., .963) * (1. - .33 * foot);
		float ceiling = 1. - smoothstep(41., 50., local.y);
		paint *= 1. - .39 * ceiling * (1. - smoothstep(16., 28., abs(local.x)));
		float upper = 1. - smoothstep(50.1, 53.8, local.y);
		float edge = 1. - smoothstep(3.7, 5.5, abs(abs(local.z) - 282.4));
		paint *= 1. - .214 * edge * upper * smoothstep(42., 49.7, local.y);
		rough = clamp(.797 + .143 * (mineral - .22) + .13 * (rain - .5), .66, .90);
	} else if (part == 8) {
		// Recessed vents, flashing, glazing and the short service roof.
		float low = 1. - smoothstep(48., 96., local.y);
		float gloss = smoothstep(86., 91., local.y);
		float dark = smoothstep(.083, .174, dot(paint, vec3(.32, .5, .18)));
		float vein = silty(local.zy * vec2(.92, 1.15) + local.x * .27);
		paint *= (.7 + vein * .29) * (.78 + .174 * gloss + .063 * low);
		metal = .574 - .286 * dark;
		rough = .69 - .063 * low + .088 * vein;
		AO = .49 + .176 * gloss + .185 * dark;
		AO_LIGHT_AFFECT = .532;
	} else if (part == 3) {
		vec2 p = UV;
		float a = abs(p.x);
		float aa = clamp(fwidth(p.x), .02, .81);
		float lane = abs(fract((p.x + 13.44) / 3.376 + .5) - .5) * 3.376;
		float line = 1. - smoothstep(.061 - .43 * aa, .064 + .51 * aa, lane);
		float stripe = 1. - smoothstep(.16, .21, abs(fract(p.y / 9.) - .5));
		if (a > 14.) {
			line = 1. - smoothstep(.052 - .43 * aa, .064 + .51 * aa, abs(p.x - 18.12));
			if (p.x < 0.)
				line = .0;
		}
		float wear = texture(scan, p / vec2(5.46, 17.9)).g;
		float grit = texture(scan, p / vec2(45., 59.)).r;
		float tyre = abs(lane - .953);
		float track = 1. - smoothstep(.164, .417, tyre);
		float film = .75 + .25 * flecks(floor(.5 + p / vec2(3.376, 354.)));
		paint *= .687 + 1.58 * wear + .93 * grit;
		if (a < 13.48)
			paint *= 1. - .171 * film * track;
		if (a > 13.48)
			paint *= 1. - .53 * (1. - smoothstep(.04, .45, min(abs(a - 13.58), abs(a - 22.07))));
		paint = mix(paint, vec3(.639, .614, .569), line * stripe * (1. - smoothstep(.08, .94, aa)));
		if (a > 22.)
			paint = vec3(.177, .162, .142) * (.73 + 3.3 * wear);
		rough = .823;
	} else {
		// Silvered paint on the weather faces. Angle-section edges and worn
		// rivet heads resolve only near enough to cover several pixels.
		float rim = 1. - facing;
		float iron = part == 6 ? .768 : 1.;
		// 'bridge grey' is a mid neutral grey; the baked vertex paint was
		// a navy near-black. Lift and neutralise it, keep the relative values.
		float lum = dot(paint, vec3(.3, .55, .15));
		paint = mix(paint, vec3(lum) * vec3(.985, 1., 1.01), .72) * 2.55;
		paint *= iron * (.756 + .235 * max(0., norm.y));
		if (part == 0 || part == 6) {
			vec2 uv = vec2(UV.x * .238, UV.y * .168 + local.z * .024);
			vec3 surface = texture(scan, uv).rgb;
			float value = dot(surface, vec3(.28, .64, .08));
			float weather = clamp(.744 + 3.725 * value, .76, 1.31);
			vec2 profile = texture(fine, uv).rg * 2. - 1.;
			n = bump(n, uv, profile * .337 * (1. - smoothstep(67., 203., d)), VERTEX);
			vec2 bolt = vec2((fract(UV.x * 3.32) - .5) * .3012, (abs(UV.y) - .717) * .61);
			float aa = clamp(length(fwidth(UV)), .004, 3.);
			float head = 1. - smoothstep(.017, .046, length(bolt));
			float seam = smoothstep(.873, .971, abs(UV.y));
			float rivet = (head * .78 + .295 * seam) * (1. - smoothstep(.024, .186, aa));
			// Built-up section: plate laps every 3.6 m with a double rivet row,
			// and the shadowed re-entrant between flange angle and web plate.
			float lapx = abs(fract(UV.x / 3.6) - .5) * 3.6;
			float near = 1. - smoothstep(.02, .09, aa);
			float lapline = (1. - smoothstep(.012, .03 + aa, abs(lapx - .05))) * near;
			float laprow = (1. - smoothstep(.02, .05,
			                                length(vec2(min(abs(lapx - .14), abs(lapx - .3)),
			                                            (fract(UV.y * 4.2) - .5) * .24)))) *
			               near * step(abs(UV.y), .86);
			float fillet =
			    (1. - smoothstep(.03, .12 + aa, abs(abs(UV.y) - .6))) * (1. - smoothstep(.04, .22, aa));
			rivet += .7 * laprow;
			paint *= weather * (1. + rivet * .57) * (1. - .3 * lapline) * (1. - .2 * fillet);
			vec2 pat = vec2(local.z * .086, local.y * .021 + local.x * .063);
			float macro = texture(scan, pat).g;
			paint *= .94 + 1.01 * macro;
			float boltFalloff = 1. - smoothstep(.037, .081, length(bolt));
			paint *= 1. - .199 * (boltFalloff - head) * (1. - smoothstep(.019, .209, aa));
			rough = clamp(.631 - .2 * value - .098 * rivet, .399, .695);
		}
		float cavity = 1. - smoothstep(.0, 2.24, local.y - (54. - .000055 * local.z * local.z));
		paint *= 1. - .241 * cavity;
		metal = .218;
		paint += .004 * rim * rim;
	}
	// the span stands over sunlit water. Faces turned away from the sun
	// or downwards receive the light returned by the harbour and the low sky,
	// so backlit steel and granite read mid-grey instead of a cut-out.
	float away = smoothstep(-.5, .35, -dot(norm, sun_radiance.xyz));
	float under = .5 - .5 * norm.y;
	vec3 back = mix(vec3(.82, .9, 1.), vec3(.62, .84, .9), under) * (.1 + .2 * under) * (.3 + .7 * away);
	EMISSION = paint * back * cloud_offset.w * (.35 + .65 * cloud_offset.z);
	NORMAL = n;
	ALBEDO = paint;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = .327;
}
