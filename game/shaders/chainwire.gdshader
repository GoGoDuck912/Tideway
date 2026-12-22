shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 sunward;

void fragment() {
	vec2 grid = vec2(UV.x + UV.y, UV.y - UV.x) * 6.731;
	vec2 width = fwidth(grid);
	vec2 wire = abs(fract(grid) - .5);
	vec2 mask = 1. - smoothstep(vec2(.026) - .475 * width, vec2(.032) + .475 * width, wire);
	mask = mix(mask, vec2(.059), smoothstep(vec2(.497), vec2(1.13), width));
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = .565;
	ALBEDO = vec3(.051, .053, .056);
	ALPHA = .682 * (mask.x + mask.y - mask.x * mask.y);
}
