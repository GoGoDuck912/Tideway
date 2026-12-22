shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
uniform sampler2D branches : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D canopy : filter_linear_mipmap, repeat_disable;
uniform float seconds;
uniform int variety;
uniform float branch_wind = 1.;
uniform vec4 sunward = vec4(-.48, .76, -.41, 0.);
uniform vec4 leaf_palette = vec4(1., 1., 1., 1.);
varying flat vec4 individual;
varying flat vec3 habitat;
varying flat float fade;
varying float straight;
varying vec3 wp;
varying vec3 sphere;
varying float green;

void vertex() {
	individual = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	float height = length(MODEL_MATRIX[1].xyz);
	vec3 local = VERTEX;
	float phase = individual.z;
	vec3 world = (MODEL_MATRIX * vec4(local, 1.)).xyz;
	// Wind is coherent over the stand and separates into shorter, weaker
	// waves on the tips. Root position is unchanged. Game time freezes all
	// branches in photo mode, including the reflected camera.
	float moisture = .5 + .27 * sin(root.x * .029 + root.z * .062) + .23 * sin(root.x * .11 - root.z * .044);
	float arid = .5 + .5 * cos(root.z * .146 + root.x * .037 + sin(root.z * .074));
	float beta = seconds * (1.414 + .182 * phase);
	float travelling = seconds * 1.034 + root.x * .057 + root.z * .093;
	float gust = sin(travelling) + .46 * sin(1.374 * travelling + beta * .281);
	float beat = cos(2.19 * beta + world.z * 1.16 + .837 * world.y);
	float roll = sin(1.963 * beta - world.x * .688 + .718 * world.z);
	float bend = (.0018 + .0023 * beat + .0013 * roll) * (.65 + .47 * phase);
	float gain = clamp(.396 + .62 * branch_wind, .2, 1.86);
	vec3 drive = vec3(-1., .0, .353);
	float stiffness = .38 + .62 * phase;
	float action = smoothstep(.233, .981, local.y) * leaf_palette.w;
	vec3 offset = (drive * (gust * .0118 + bend) + vec3(.00172 * roll, .001412 * beat, .00247 * beat)) *
	              stiffness * gain * action;
	vec3 desired = (mat3(MODEL_MATRIX) * offset);
	vec3 motion = mix(desired, offset * height, .81);
	// Rotation, shear-free bend and three independent positive scales.
	mat3 m = mat3(MODEL_MATRIX);
	vec3 size = vec3(dot(m[0], m[0]), height * height, dot(m[2], m[2]));
	VERTEX += (transpose(m) * motion) / max(size, vec3(.00001));
	wp = world + motion;
	habitat = vec3(moisture, arid, smoothstep(1., 6.41, height));
	vec3 eye = world - CAMERA_POSITION_WORLD;
	vec3 axis = normalize(mat3(MODEL_MATRIX) * NORMAL);
	straight = abs(dot(normalize(eye), axis));
	fade = smoothstep(14., 84., length(eye) / max(.21, height));
	vec3 center = variety == 1 ? vec3(.026, .653, .106) : vec3(.021, .68, -.02);
	sphere = (mat3(MODEL_MATRIX) * (local - center)) / height;
	green = local.y;
}

void fragment() {
	vec4 branch = texture(branches, UV, .431);
	float longview = smoothstep(.02, .44, fade);
	float threshold = .429 - .141 * fade - .065 * longview;
	float axis = smoothstep(.025, .481, straight);
	float cut = threshold + (1. - axis) * .527;
	ALPHA = branch.a;
	ALPHA_SCISSOR_THRESHOLD = clamp(cut, .08, .996);
	// RG points towards the open hemisphere in plant coordinates. B is
	// sky access from thirteen views, A separates leaf and woody return.
	vec4 leaf_sample = texture(canopy, UV, .312);
	vec2 slope = leaf_sample.xy * 2. - 1.;
	float sky = leaf_sample.z;
	float leaf = smoothstep(.09, .866, leaf_sample.w);

	vec3 bentLocal = vec3(slope.x, .096 + .348 * sky, slope.y);
	vec3 bent = normalize(mat3(MODEL_MATRIX) * bentLocal);
	float core = smoothstep(.19, .86, green);
	vec3 q = sphere + vec3(.0, .059 + .136 * core, .0);
	vec3 leaf_axis = normalize(q + vec3(.0, .009, .0));
	vec3 normal = normalize(.9 * leaf_axis + .36 * bent * leaf_palette.z + vec3(.0, .24, .0));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
	float sun = max(.0, dot(sunward.xyz, normal));
	float window = smoothstep(.021, .79, sky);
	float rim = clamp(.57 + .73 * length(sphere), .46, 1.);
	float bleed = clamp(dot(-normalize(CAMERA_POSITION_WORLD - wp), sunward.xyz), 0., 1.);
	float translucency = pow(bleed, 5.) * (.28 + .72 * window);
	float seed = individual.x;
	float moist = habitat.x;
	float arid = habitat.y;
	float scale = habitat.z;
	float grey = dot(branch.rgb, vec3(.274, .612, .114));
	float age = clamp(.7 * seed + .56 * arid - .25 * moist, .0, 1.);
	vec3 fresh = mix(vec3(.657, .828, .671), vec3(.865, .839, .652), moist);
	vec3 dust = vec3(1.048, .791, .491);
	vec3 leafColor = mix(fresh, dust, smoothstep(.143, .941, age) * leaf_palette.y);
	float pale = 1. - smoothstep(.046, .774, seed);
	vec3 ash = mix(vec3(.743, .885, .928), vec3(.853, .927, .724), age);
	if (variety == 2)
		leafColor = mix(leafColor, ash, .569 * pale + .191);
	if (variety == 1)
		leafColor *= vec3(1., .931, .823);
	float boost = variety == 0 ? .823 : (variety == 1 ? .784 : .913);
	vec3 native = mix(branch.rgb, grey * vec3(.85, .936, .961), .151);
	vec3 warmBark = mix(branch.rgb, grey * vec3(1.14, 1.013, .847), .544);
	vec3 colour = mix(warmBark, native * leafColor, leaf);
	// grey-olive foreshore foliage, matched to the billboard stands.
	float leaf_grey = dot(colour, vec3(.3, .59, .11));
	vec3 olive = mix(colour, vec3(leaf_grey) * vec3(.93, 1., .84), .34) *
	             mix(vec3(.84, .9, .93), vec3(1., .93, .74), moist) * .86;
	if (variety == 0)
		olive *= vec3(.8, .9, .8);
	colour = mix(colour, olive, leaf);
	float local = .714 + .431 * individual.y + .128 * arid;
	float shoulder = mix(.571, 1.01, core);
	float facing = .56 + .444 * window;
	float unlit = mix(.846, 1.086, rim) * mix(.814, 1., scale);
	float response = local * boost * shoulder * unlit;
	float energy = clamp(response, .191, 1.41) * leaf_palette.x;
	vec3 a = colour * energy * mix(.884, 1.094, window);
	float mild = 1. - sunward.w * .88;
	vec3 fill = vec3(.0062, .0097, .0092) * (.261 + .739 * rim);
	float outer = smoothstep(.29, .787, branch.a);
	vec3 median = vec3(.117, .147, .067) * energy;
	float soft = .053 + .346 * (1. - outer);
	a = mix(a, median, soft * leaf);
	// broad light and shadow masses. The crown sphere decides which
	// side is lit; the interior is darker than the shell; thin shell leaves
	// glow when the sun is behind them.
	float crown_rim = smoothstep(.12, .5, length(sphere));
	float mass = dot(leaf_axis, sunward.xyz);
	a *= mix(1., mix(.76, 1.16, smoothstep(-.45, .6, mass)) * mix(.78, 1.04, crown_rim),
	         leaf * (1. - .75 * sunward.w));
	a *= mix(vec3(.93, .97, 1.08), vec3(1.06, 1.02, .9), smoothstep(-.3, .6, mass) * leaf);
	ALBEDO = a * cloud_cover(wp);
	EMISSION = fill * (.607 + window * .243) * mild;
	AO = clamp(.491 + .42 * sky + .163 * rim, .4, 1.);
	AO_LIGHT_AFFECT = .12;
	ROUGHNESS = .658 + .187 * (1. - sky);
	SPECULAR = .077 + .049 * sun * leaf;
	BACKLIGHT = ALBEDO * vec3(.25, .3, .1) * leaf *
	            (.72 + 1.49 * translucency + 1.3 * crown_rim * bleed * bleed) * facing;
}
