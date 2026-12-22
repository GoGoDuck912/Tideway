shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
global uniform vec4 reflected_weather;
const float tree_stem[20] = float[20](.007, -.031, .008, .065, .0, -.188, -.064, .187, .023, .0, -.088, .020,
                                      .042, .01, .0, -.189, -.218, .070, .281, .0);
uniform sampler2DArray crowns : source_color, filter_linear_mipmap, repeat_disable;
varying flat vec4 tree;
varying flat vec4 climate;
varying flat vec3 tree_right;
varying flat vec3 front;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	tree = INSTANCE_CUSTOM;
	// The solar pass sees exactly the same surface as the receiver.
	// A second billboard facing the light cuts a black diagonal in each crown.
	vec3 view = MAIN_CAM_INV_VIEW_MATRIX[3].xyz - root;
	float range = max(.01, length(view));
	vec3 horizontal = normalize(vec3(view.x, .0, view.z + .0001));
	front = horizontal;
	vec3 right = vec3(horizontal.z, 0., -horizontal.x);
	tree_right = right;
	float overhead = smoothstep(.251, .91, view.y / range);
	vec3 up = normalize(mix(vec3(0., 1., 0.), -horizontal, overhead * .92));
	float crown = 1. - UV.y;
	float tilt = smoothstep(.35, .93, view.y / range);
	float stem = mix(height, width, tilt);
	float plumb = tree_stem[clamp(int(tree.x + .5), 0, 19)] * (1. - 2. * tree.z);
	// Pivot the textured stem instead of the centre of the crown.
	float axis = ((UV.x - .5) - plumb * (1. - .873 * crown) * (1. - tilt)) * width;
	vec3 ground = root + vec3(0., height * (.485 + .19 * tilt), 0.);
	vec3 v = ground + axis * right + (crown - .485) * stem * up;
	float gust = sin(reflected_weather.z * 1.343 + root.x * .047 + root.z * .018) +
	             .53 * cos(reflected_weather.z * 2.08 - root.z * .127);
	v.xz += vec2(-.05, .019) * clamp(height * .181, .17, 2.091) * crown * crown * gust * (.49 + .69 * tree.y);
	climate = vec4(overhead, smoothstep(690., 2350., range), smoothstep(100., 492., range),
	               smoothstep(3., 18., height));
	if (tree.z > .5)
		UV.x = 1. - UV.x;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(v, 1.);
	VERTEX = (v - root) / vec3(width, height, 1.);
}

void fragment() {
	float layer = floor(tree.x + .5);
	vec4 leaf = texture(crowns, vec3(UV, layer));
	if (climate.x > .005) {
		vec4 top = texture(crowns, vec3(UV, floor(layer * .2) * 5. + 4.));
		vec3 mixed = mix(leaf.rgb * leaf.a, top.rgb * top.a, climate.x);
		leaf.a = mix(leaf.a, top.a, climate.x);
		leaf.rgb = mixed / max(.03, leaf.a);
	}
	// mip-averaged alpha thins crowns with range; restore coverage so
	// distant stands close up instead of sparkling.
	ALPHA = clamp(leaf.a * (1. + .4 * climate.z + .75 * climate.y), 0., 1.);
	ALPHA_SCISSOR_THRESHOLD = .387 - .147 * climate.y - .056 * climate.z;
	vec3 albedo = leaf.rgb;
	float gray = dot(albedo, vec3(.26, .59, .15));
	albedo = mix(albedo, vec3(gray) * vec3(.83, .967, 1.03), .346);
	vec3 tint = mix(vec3(.743, .886, .891), vec3(1.098, 1.014, .715), tree.y);
	vec3 forest = mix(vec3(1.), vec3(.765, .789, .879), tree.w);
	float elevation = 1. - UV.y;
	float genus = floor(layer * .2);
	float var = (.979 + .057 * tree.y - .089 * tree.w);
	if (genus == 1.)
		var *= .869;
	if (genus == 2.)
		var *= 1.178;
	if (genus == 3.)
		var *= .891;
	float edge = abs(UV.x - .5);
	float fullness = clamp(1. - edge * 1.41 - .82 * abs(elevation - .657), .086, 1.);
	float tree_crown = smoothstep(.263, .971, elevation);
	albedo = mix(albedo, gray * vec3(1.029, .913, .736), .112) * vec3(.897, .912, .784);
	tint = mix(vec3(.833, .884, .811), vec3(1.224, 1.072, .821), tree.y);
	albedo *= var;
	// Sydney foreshore canopy is grey-olive, not lime. Desaturate,
	// darken, and drift hue per stand (about 150-400 m patches) between
	// eucalypt blue-grey, olive and the dark green of figs.
	vec2 stand = MODEL_MATRIX[3].xz;
	float tree_d = .5 + .5 * sin(stand.x * .019 + 1.9 * sin(stand.y * .013 + .7));
	float tree_e = .5 + .5 * sin(stand.y * .027 - stand.x * .011 + 2.1 * sin(stand.x * .0071));
	float grove_grey = dot(albedo, vec3(.3, .59, .11));
	albedo = mix(albedo, vec3(grove_grey) * vec3(.93, 1., .84), .36);
	vec3 drift = mix(vec3(.84, .9, .93), vec3(1.0, .93, .74), tree_d);
	drift = mix(drift, vec3(.7, .84, .7), .75 * smoothstep(.62, .95, tree_e) * (1. - .5 * tree.y));
	albedo *= drift * .86;
	tint = mix(tint, vec3(.96, .95, .84), .62);
	// Illustrative species split of the four baked crowns: the open island
	// crowns stand in for eucalypt/angophora (blue-grey leaf, pale smooth
	// bole), the dense jacaranda dome for Port Jackson / Moreton Bay fig.
	if (genus == 2.)
		albedo *= vec3(.74, .86, .72);
	else if (genus != 1.) {
		albedo = mix(albedo, vec3(grove_grey) * vec3(.9, 1., .92), .22);
		float bole = smoothstep(.0, .05, leaf.r - leaf.g) * (1. - smoothstep(.3, .52, elevation));
		albedo = mix(albedo, vec3(.46, .42, .36) * (.55 + 1.6 * grove_grey), .7 * bole);
	}
	float skydome = mix(.644, 1.188, tree_crown) * mix(.84, 1., smoothstep(.2, .81, abs(fullness - .697)));
	vec3 normal =
	    normalize(vec3(0., .32 + .604 * tree_crown, 0.) +
	              tree_right * ((UV.x - .5) * 1.404 * (1. - 2. * tree.z)) + front * (.133 + .667 * fullness));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
	ALBEDO =
	    (albedo * tint * forest * skydome * mix(.813, .715, climate.y)) * cloud_cover(MODEL_MATRIX[3].xyz);
	ALBEDO *= mix(.878, 1.12, climate.w);
	ALBEDO *= 1. - .33 * climate.x;
	// darker crown interior and underside, lighter shoulder.
	ALBEDO *= mix(.8, 1.1, smoothstep(.3, .95, elevation)) *
	          mix(1., .86, smoothstep(.35, .95, fullness) * (1. - tree_crown));
	ROUGHNESS = .887;
	float window = (.337 + .663 * tree_crown) * (.62 + .38 * climate.z);
	EMISSION = vec3(.00322, .00493, .00329) * (.34 + window);
	SPECULAR = .039;
	BACKLIGHT = ALBEDO * .252;
}
