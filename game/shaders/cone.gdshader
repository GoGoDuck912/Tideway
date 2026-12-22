shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D reflection : filter_linear, repeat_disable;

// A decimated, anisotropic prefilter for sub-pixel reflections. Wider
// vertically than horizontally as horizon detail is compressed by wave tilt.
void fragment() {
	vec2 px = 1. / vec2(textureSize(reflection, 0));
	vec3 value = vec3(0.);
	for (int y = -2; y <= 2; y++) {
		float fy = float(y);
		float weight = (y == 0 ? .318 : (abs(y) == 1 ? .236 : .105));
		vec2 d = vec2(.43 * fy, 3.18 * fy);
		vec2 side = vec2(2.53, -.48);
		vec3 column = texture(reflection, UV + d * px).rgb * .434;
		column +=
		    (texture(reflection, UV + (d - side) * px).rgb + texture(reflection, UV + (d + side) * px).rgb) *
		    .283;
		value += weight * column;
	}
	COLOR = vec4(value, 1.);
}
