shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
uniform int kind = 39;
uniform vec4 sunward;
varying vec3 site;
varying vec3 outward;
varying vec4 body;

void vertex() {
	site = VERTEX;
	outward = NORMAL;
	body = vec4(pow(CUSTOM0.rgb, vec3(2.18)), CUSTOM0.a);
}

// Exact area of a periodic strip under one box footprint. Include the
// sliver at the other end of the period. Integrate distant strips to DC.
float panel_edge(float q, float radius, float px) {
	float w = clamp(px * 1.114, .0007, 1.);
	float d = abs(fract(q) - .5);
	float mid = clamp((w * .5 + radius - d) / w, 0., min(1., 2. * radius / w));
	float other = max(.0, (w * .5 + radius + d - 1.) / w);
	return mix(mid + other, 2. * radius, smoothstep(.61, 1.311, px));
}

float panel_seam(float u, float size) {
	return panel_edge(u + .5, size, fwidth(u));
}

float glass_frost(vec2 id) {
	vec3 p = fract(id.xyx * vec3(.105, .117, .143));
	p += dot(p, p.yzx + 33.284);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 n = normalize(outward);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - site);
	if (dot(n, eye) < .0)
		n = -n;
	NORMAL = mat3(VIEW_MATRIX) * n;
	float glancing = pow(clamp(1. - abs(dot(eye, n)), .0, 1.), 3.);
	float px = max(.0001, -VERTEX.z) * 2. / max(.01, abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float open = clamp(body.a * .782 + .341, .286, 1.);
	float day = 1. - sunward.w * .842;
	vec3 light = vec3(0.);
	vec3 base = body.rgb;
	float spec = .223;
	float metal = .048;
	float rough = .531;
	if (kind == 35) {
		float rail = 1. - smoothstep(.119, .693, px);
		float viewY = UV.y + .014 * dot(eye, vec3(0., 1., 0.));
		float fw = fwidth(viewY);
		float fwx = fwidth(UV.x);
		float slab = panel_edge(viewY + .466, .048, fw);
		float guard = panel_edge(viewY + .324, .089, fw);
		float cap = panel_edge(viewY + .239, .022, fw);
		float trim = panel_edge(UV.x + .5, .032, fwx);
		float bar = panel_edge(UV.x * 3. + .5, .026, 3. * fwx);

		float over = 1. - smoothstep(.173, .459, px);
		float individual = glass_frost(floor(vec2(UV.x * 2., UV.y)));
		float front = smoothstep(.037, .141, body.r);
		float heading = smoothstep(.131, .745, abs(dot(eye, n)));
		vec3 stone = vec3(.044, .061, .069);
		vec3 dark = vec3(.009, .014, .021);
		vec3 green = vec3(.021, .042, .044);
		vec3 lightedge = vec3(.117, .138, .162);
		vec3 inside = mix(dark, green, .17 + .29 * individual);
		vec3 panel = mix(inside, stone, guard);

		vec3 border = mix(vec3(.073, .086, .094), lightedge, over * .49);
		vec3 finish = mix(panel, border, clamp(.69 * slab + .74 * cap + .131 * bar + .317 * trim, .0, 1.));
		finish = mix(finish, vec3(.064, .081, .091) * (.81 + .287 * heading), front);
		base = finish * .356;
		light = finish * mix(.557, .727, heading) * day + vec3(.018, .022, .027) * glancing * day;
		light += vec3(.077, .047, .031) * sunward.w * step(.748, individual) * (.62 + .14 * cap);
		spec = .111;
		rough = .647 - .166 * rail;
	} else if (kind == 39) {
		// Fine vertical folds on the white north elevation. Keep the
		// shadow of each stepped arch and the thick bronze wordmark.
		float u = (site.x + 1515.11) / 1.048;
		float v = (site.y - 11.311) * .266;
		float join = panel_seam(u, .00731);
		float floorband = panel_seam(v, .00247);
		float occlusion = panel_seam(u + .112, .14);
		float panel = glass_frost(floor(vec2(u, v)));
		base = vec3(.641, .654, .621) * (.946 + .043 * panel);
		base *= 1. - .635 * join - .391 * floorband - .022 * occlusion;
		float under = 1. - smoothstep(8.1, 22.6, site.y);
		light = vec3(.016, .02, .025) * under * day;
		rough = .527;
	} else if (kind == 37) {
		// The curved Anadara screen changes opacity across each arched bay.
		// The deeper partition behind it supplies colour through the openings.
		float u = UV.x;
		float story = UV.y;
		float window = step(.358, body.r);
		float facade_side = 2. * fract(u) - 1.;
		float crest = .17 * sqrt(max(0., 1. - facade_side * facade_side));
		float hole = (1. - panel_seam(u, .091)) * smoothstep(.248, .351, story) *
		             (1. - smoothstep(.691 + crest, .742 + crest, story));
		float slots = panel_seam(u * 7., .172);
		float perforation = panel_seam(story * 41., .111);
		float fill = max(.0, 1. - px * 1.731);
		float solid = .727 + .089 * slots + .073 * perforation - .492 * hole;
		float occlusion = mix(1., solid, window);
		float dap = glass_frost(floor(UV + vec2(floor(site.y * .287), 0.)));
		float upper = smoothstep(.54, .981, story);
		vec3 liner = mix(vec3(.086, .122, .134), vec3(.144, .171, .183), upper);
		vec3 skin = vec3(.524, .523, .511) * (.847 + .071 * dap);
		base = mix(liner, skin, occlusion) * (.967 + .045 * slots * fill);
		base *= 1. - .322 * panel_seam(story, .047) * window;
		base = mix(vec3(.113, .162, .176), base, window);
		light = vec3(.028, .036, .047) * day * (1. + .59 * glancing);
		light += vec3(.122, .079, .028) * hole * sunward.w * step(.71, dap);
		rough = .387;
	} else if (kind == 38) {
		// Return screens flank each of the three International Towers.
		float height = site.y;
		float side = site.z < 817. ? -.403 : (site.z < 899. ? -.18 : .081);
		float along = site.z * cos(side) + site.x * sin(side);
		float shaft = smoothstep(.097, .214, body.g);
		float y = height * .429;
		float pin = panel_seam(y, .037);
		float mullion = panel_seam(along * .417, .034);
		float groove = panel_seam(height * 4.41, .191);
		float tray = panel_seam(along * .193, .121);
		float ledge = panel_seam(height * .223, .053);
		float lift = dot(abs(n.xz), vec2(.341, .489));
		float wash = .856 + .151 * glass_frost(floor(vec2(along * .134, height * .157)));
		float mask = .821 + .31 * groove + .086 * tray - .462 * pin - .321 * mullion;
		vec3 deck = mix(vec3(.011, .023, .026), body.rgb * .763, .722);
		vec3 shingle = mix(deck, vec3(.138, .163, .166), shaft);
		base = shingle * wash * mask * (.848 + .37 * lift);
		light = vec3(.0121, .0229, .0261) * day * (.511 + glancing) * mask;
		light += vec3(.016, .023, .029) * ledge * (.278 + .469 * shaft);
		metal = .24;
		rough = .445;
	} else {
		// Sun fins. High angular velocity moves the highlight between frames,
		// so integrate the underlying glazed floor as each blade narrows.
		float seen = clamp(dot(eye, n), .0, 1.);
		float unresolved = smoothstep(.113, .609, px / max(.349, seen));
		float shaft = .487 + .438 * smoothstep(6.723, 28.747, site.y);
		base *= shaft * mix(.937, .333, unresolved);
		light = vec3(.048, .071, .092) * (.317 + .65 * unresolved) * day;
		rough = .351 + .33 * unresolved;
		spec = .378 - .256 * unresolved;
		metal = .367 * (1. - unresolved);
	}
	AO = open;
	AO_LIGHT_AFFECT = .137;
	ALBEDO = base * open * cloud_cover(site);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = light * (.536 + .464 * open);
}
