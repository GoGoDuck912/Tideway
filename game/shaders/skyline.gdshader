shader_type spatial;
render_mode cull_disabled;
uniform sampler2D panorama : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 meter;

void vertex() {
	meter = VERTEX;
}

void fragment() {
	vec2 coord = (meter.xz + vec2(19000., 18300.)) / vec2(36800., 32000.);
	vec3 pixel = texture(panorama, coord).rgb;
	vec3 world = normalize(cross(dFdy(meter), dFdx(meter)));
	if (world.y < .0)
		world = -world;
	NORMAL = mat3(VIEW_MATRIX) * normalize(vec3(.62 * world.x, max(.42, world.y), .62 * world.z));
	float dist = distance(meter, CAMERA_POSITION_WORLD);
	vec3 ground = pixel * vec3(.935, .962, 1.004) * .819;
	ground *= mix(vec3(.405, .57, .567), vec3(1.), smoothstep(.27, 8., meter.y));
	float haze = smoothstep(4980., 15500., dist);
	// A low airborne lens sees the skyline through kilometres of haze.
	// Match the last visible terrain strip to the sky to soften the horizon.
	float high = smoothstep(80., 370., CAMERA_POSITION_WORLD.y);
	float thin = high * smoothstep(11400., 17540., dist);
	ALBEDO = ground * (1. - .449 * haze) * (1. - .93 * thin);
	EMISSION = mix(vec3(.0095, .013, .017), vec3(.126, .156, .206), haze) + thin * vec3(.317, .356, .46);
	ROUGHNESS = .916;
	SPECULAR = .036;
}
