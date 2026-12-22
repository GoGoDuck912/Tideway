shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
global uniform vec4 reflected_weather;
global uniform vec4 sun_radiance;
varying vec3 green;
varying float fibre;
varying vec3 normal;
varying float exposure;

void vertex() {
	vec4 plant = INSTANCE_CUSTOM;
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	vec3 lean = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 wind = vec3(-.971, .0, .31);
	float scale = length(MODEL_MATRIX[1].xyz);
	float range = length(root - CAMERA_POSITION_WORLD);
	float open = UV.x;
	float s = reflected_weather.z;
	float cloud = clamp(1. + .481 * reflected_weather.x, .866, 1.578);
	float phase = dot(pos.xz, vec2(1.22, .728)) + .28 * plant.x;
	float patch = sin(phase * .41 + 1.508 * s) + .48 * sin(1.347 * phase + .581 * s);
	float beat = sin(pos.x * 2.459 + pos.z * 1.31 + 4.81 * s + 3.67 * plant.y + plant.z);
	float waft = sin(6.96 * s + pos.x * .733 + 2.88 * CUSTOM0.x) +
	             .773 * cos(4.31 * s + 6.417 * plant.x + pos.z * .98);
	vec3 bow = wind * (.053 * patch + .022 * beat + .019);
	vec3 tip = vec3(.008 * waft, -.017 * abs(beat), .011 * beat + .004 * waft);
	vec3 drift = scale * cloud * open * open * (bow + tip * open);
	// Expand the last full leaf as its neighbours fall below one pixel.
	float expand = .059 + smoothstep(8., 68., range) * .953 + .884 * smoothstep(86., 186., range);
	VERTEX += TANGENT * (UV.y * expand);
	VERTEX += (transpose(mat3(MODEL_MATRIX)) * drift) / max(.0001, scale * scale);
	vec3 surface = normalize(mix(lean, vec3(.0, 1., .0), .657));
	normal = normalize(mat3(VIEW_MATRIX) * surface);
	vec3 pigment = pow(max(CUSTOM0.rgb, vec3(.0)), vec3(2.21));
	float light = .747 + .366 * plant.z;
	vec3 tone = mix(vec3(.701, .863, .917), vec3(1.126, 1.047, .644), plant.x);
	vec3 gold = mix(vec3(1.09, .96, .854), vec3(.862, .761, .636), plant.z);
	// As blades resolve to single pixels, retain the broad green/yellow
	// colour but pull isolated stalks toward the average hue in a tuft.
	float far = smoothstep(6., 71., range);
	float amber = 1. - smoothstep(.021, .227, CUSTOM0.a);
	vec3 grass_mix = mix(gold, tone, smoothstep(.02, .71, CUSTOM0.a));
	vec3 average = vec3(.113, .146, .051) * (.855 + .317 * plant.y);
	pigment = mix(pigment * grass_mix, average, .27 + .381 * far + .316 * amber);
	green = pigment * light * cloud_cover(pos);
	fibre = CUSTOM0.a;
	exposure = mix(.453, .951, smoothstep(.174, .918, open));
}

void fragment() {
	NORMAL = normalize(normal);
	vec3 shade = green * exposure;
	vec3 v = mat3(INV_VIEW_MATRIX) * VIEW;
	float sunGlow = pow(max(.0, dot(-v, sun_radiance.xyz)), 5.);
	float bleed = (.25 + .634 * sunGlow) * smoothstep(.1, .587, fibre);
	ALBEDO = shade;
	BACKLIGHT = shade * vec3(.68, .76, .39) * bleed;
	EMISSION = vec3(.0046, .0057, .0037) * (.585 + .41 * exposure);
	SPECULAR = .104;
	ROUGHNESS = .687;
	AO = .638 + .362 * exposure;
}
