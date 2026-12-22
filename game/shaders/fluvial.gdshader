shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/plots.gdshaderinc"
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D district : filter_linear_mipmap, repeat_disable;
uniform sampler2D greens : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D coarse : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tide : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weather : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 pos;
varying vec3 ortho;
varying vec4 mix1;

void vertex() {
	// Landside grading at the garden wall. The straight seam anchor had
	// produced false wedges of turf in front of the stone at high tide.
	if (VERTEX.x > -4509. && VERTEX.x < -4423. && VERTEX.z > 158. && VERTEX.z < 235.) {
		float shore = 176.6 - .54 * min(0., VERTEX.x + 4430.);
		float falloff = (1. - smoothstep(.47, 4.024, VERTEX.z - shore)) *
		                smoothstep(-4509., -4495., VERTEX.x) * (1. - smoothstep(-4434., -4423., VERTEX.x));
		VERTEX.y = mix(VERTEX.y, min(-1.831, VERTEX.y), falloff);
	}
	pos = VERTEX;
	ortho = NORMAL;
	mix1 = CUSTOM0;
}

void fragment() {
	vec2 q = (pos.xz + vec2(15714., 9500.)) / vec2(11264., 12552.);
	vec2 r = (pos.xz + vec2(19000., 18300.)) / vec2(36800., 32000.);
	vec4 d = texture(district, q);
	vec3 topo = texture(panorama, r).rgb;
	float dist = distance(pos, CAMERA_POSITION_WORLD);
	vec3 up = normalize(ortho + vec3(.0, .001, .0));
	float inland = d.w * 26. - 4.;
	float edge_grass = smoothstep(.081, .568, d.x);
	float flood_edge = 1. - smoothstep(.42, 1.68, pos.y);
	float strand = mix(2.47, 8.4, smoothstep(.19, .727, mix1.y));
	float waterline = max(flood_edge * (1. - smoothstep(1., 6., inland)),
	                      (1. - smoothstep(.19, strand, inland)) * (1. - smoothstep(.931, 2.43, pos.y)));
	vec3 green = mix(vec3(.089, .112, .041), vec3(.068, .104, .04), mix1.w);
	green *= mix(.88, 1.33, smoothstep(.19, .86, d.x));
	vec3 bare = mix(vec3(.113, .109, .077), vec3(.191, .17, .135), smoothstep(.1, .62, d.z));
	vec3 albedo = mix(bare, green, smoothstep(.057, .792, d.x));
	vec3 tint = clamp(topo * 2.23 + .18, .38, 1.53);
	albedo *= tint;
	albedo = mix(albedo, topo * vec3(.93, .88, .85), smoothstep(785., 3370., dist) * .78);
	albedo = mix(albedo, vec3(.088, .083, .078), smoothstep(.21, .687, d.z));
	float far = smoothstep(481., 1499., dist);
	float wetland = smoothstep(.14, .69, mix1.z);
	float beach = smoothstep(.18, .87, mix1.y);
	float slope = 1. - smoothstep(.58, .97, up.y);
	float lawn = smoothstep(.096, .637, d.x) * (1. - .85 * beach);
	float bank = max(slope * (1. - .842 * lawn), waterline);
	float damp = 0.;
	if (dist < 1880.) {
		// The coarse grain and the near strata are in different world-space
		// frames. Stay in metres even under telephoto and reflection cameras.
		vec2 field = pos.xz * .083;
		vec3 grass = texture(greens, field).rgb;
		vec2 uv = vec2(pos.x * .8 + pos.z * .6, pos.x * -.6 + pos.z * .8);
		vec3 spot = texture(coarse, uv * .018).rgb;
		vec3 desert = texture(coarse, pos.xz * .291).rgb;
		vec2 ux = abs(up.z) > .59 ? vec2(pos.x, -pos.y) : vec2(pos.z, -pos.y);
		vec2 rockuv = abs(up.y) > .728 ? uv : ux;
		vec3 basalt = texture(tide, rockuv * vec2(.162, .284)).rgb;
		vec2 detail = texture(weather, rockuv * vec2(.162, .284)).xy * 2. - 1.;
		float cracks =
		    clamp(.51 + dot(grass, vec3(.58, 1.27, .514)) + .39 * dot(spot, vec3(.435, .51, .18)), .44, 1.61);
		float s = 1. - far;
		float dark = smoothstep(.06, .31, spot.g);
		vec3 earth = albedo * mix(1., cracks, s);
		vec3 meadow = mix(vec3(.063, .108, .039), vec3(.119, .146, .046), smoothstep(.081, .576, spot.g)) *
		              (.49 + 2.19 * grass.g + .612 * spot.g);
		// summer couch/kikuyu is olive with straw patches, never one green.
		float dry_patch = smoothstep(.22, .62, texture(coarse, uv * .0043 + .31).r + .6 * (spot.r - .3));
		float gm = dot(meadow, vec3(.3, .59, .11));
		meadow = mix(meadow, vec3(gm) * vec3(1.04, 1., .7), .3);
		meadow = mix(meadow, vec3(gm) * vec3(1.42, 1.2, .6), .5 * dry_patch);
		meadow *= vec3(1.3, 1.2, 1.);
		meadow *= .8 + .5 * smoothstep(.08, .4, texture(greens, field * .173 + .4).g);
		earth = mix(earth, meadow,
		            clamp((lawn * .381 + edge_grass * .35) * (1. - d.z) * (1. - beach) * s, .0, .774));
		float ge = dot(earth, vec3(.3, .59, .11));
		earth = mix(earth, vec3(ge) * vec3(1.4, 1.2, .62), .5 * dry_patch * lawn * (1. - beach) * s);
		earth *= mix(1., .78 + .55 * smoothstep(.08, .4, texture(greens, field * .173 + .4).g), lawn * s);
		float dampmap = pos.y + .315 * (basalt.r + desert.r - .49) + .068 * sin(.63 * uv.y);
		damp = 1. - smoothstep(.173, .699, dampmap);
		float g = smoothstep(.094, .46, desert.r);
		float hard = smoothstep(.419, .86, mix1.x);
		vec3 grit = mix(vec3(.182, .129, .071), vec3(.3, .27, .214), g);
		grit = mix(grit, vec3(.363, .284, .172), beach * .91);
		grit = mix(grit, vec3(.127, .112, .079), wetland * .93);
		grit *= .46 + desert * 1.23 + spot * .49;
		vec3 stone = mix(vec3(.193, .154, .109), vec3(.155, .166, .153), hard) * (.52 + basalt * 2.04);
		stone *= .73 + .25 * dark + .16 * cracks;
		vec3 coast =
		    mix(grit, stone, clamp(.48 + .55 * slope + .29 * hard - .91 * beach - .49 * wetland, 0., 1.));
		albedo = mix(earth, coast, mix(bank, bank * .53, far));
		up = normalize(up + vec3(detail.x, .17 * (detail.x + detail.y), detail.y) * (.124 + .252 * bank) * s);
	} else {
		damp = 1. - smoothstep(.17, .68, pos.y);
	}
	NORMAL = mat3(VIEW_MATRIX) * up;
	vec3 moss = mix(vec3(.272, .333, .232), vec3(.224, .262, .241), wetland);
	albedo *= mix(vec3(1.), moss, damp);
	albedo *= mix(vec3(1.), vec3(.371, .428, .498), d.y * (1. - .37 * waterline));
	albedo *= mix(vec3(1.), vec3(.468, .518, .384), wetland * waterline);
	albedo = greenbelt(albedo, pos, dist, abs(up.y)) * cloud_cover(pos);
	float veil = smoothstep(4750., 14980., dist);
	ALBEDO = albedo * (1. - veil * .446);
	EMISSION = mix(vec3(.0042, .0054, .0062), vec3(.117, .15, .18), veil);
	ROUGHNESS = mix(.921, .5, damp);
	SPECULAR = .106 + .164 * damp;
}
