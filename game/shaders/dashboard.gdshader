shader_type spatial;
render_mode cull_back;
uniform sampler2D instrument_glass : source_color, filter_linear, repeat_disable;
uniform sampler2D droplet_map : filter_linear_mipmap, repeat_enable;
uniform float cockpit_dusk;

void fragment() {
	float fade = 1. - smoothstep(.052, .177, length(fwidth(UV)));
	vec2 w = max(fwidth(UV) * .288, vec2(.00146, .0031));
	vec4 drop = texture(droplet_map, UV * vec2(1.713, .77));
	vec2 centre = UV + (drop.rg - .5) * .0041;
	vec3 rgb = texture(instrument_glass, centre).rgb;
	rgb +=
	    (texture(instrument_glass, centre + w).rgb + texture(instrument_glass, centre - w).rgb +
	     texture(instrument_glass, centre + vec2(-w.x, w.y)).rgb + texture(instrument_glass, centre + vec2(w.x, -w.y)).rgb) *
	    .25;
	float edge = 1. - max(dot(NORMAL, VIEW), .0);
	ALBEDO = vec3(.006, .012, .017);
	EMISSION = (.81 - .32 * cockpit_dusk) * rgb * fade + vec3(.012, .018, .021) * pow(edge, 2.);
	ROUGHNESS = .316 - .16 * drop.a;
	SPECULAR = .137;
	CLEARCOAT = .14 + .5 * drop.a;
	CLEARCOAT_ROUGHNESS = .24;
}
