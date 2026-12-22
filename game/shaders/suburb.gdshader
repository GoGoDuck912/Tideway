shader_type spatial;
// Distant mass beyond the playable bank. Deliberately only resolve low
// frequency features this far from the water. Each block is an OSM building.
varying vec3 world;
varying flat vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	float range = length(VERTEX);
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	float roof = max(.0, n.y);
	vec3 mortar = pow(tint.rgb, vec3(2.2));
	float head = smoothstep(.05, .971, tint.a);
	float rooms = fract(world.y / 3.26 + tint.a);
	float aa = smoothstep(.157, 1.13, fwidth(world.y / 3.26));
	float level = (1. - aa) * smoothstep(.29, .44, abs(rooms - .47)) + .269 * aa;
	vec3 facade = mix(vec3(.088, .116, .149), mortar, .766) * (.58 + .39 * level + .24 * head);
	vec3 top = mortar * vec3(.967, .955, .99) * (.917 + .297 * head);
	float haze = smoothstep(4090., 14610., range);
	float thin = smoothstep(78., 373., CAMERA_POSITION_WORLD.y) * smoothstep(10300., 16400., range);
	ALBEDO = mix(facade, top, roof) * (1. - .57 * haze) * (1. - .86 * thin);
	EMISSION = vec3(.007, .009, .016) + haze * vec3(.123, .157, .193) + thin * vec3(.305, .359, .442);
	ROUGHNESS = .89;
	SPECULAR = .064;
}
