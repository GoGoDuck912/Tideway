shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;
#define SAIL_PANEL
uniform vec4 panel_enamel = vec4(0.);
uniform vec3 sail_border = vec3(.85);
#include "res://shaders/include/sail_shape.gdshaderinc"
#include "res://shaders/include/water_bounce.gdshaderinc"
uniform sampler2D droplet_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sail_graphics : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D daylight : filter_linear_mipmap, repeat_enable;
uniform float dusk;

float sail_ramp(float d, float w) {
	return smoothstep(-w, w, d);
}

float sail_band(float d, float r, float w) {
	float a = max(w, .000045);
	return clamp((min(d + a, r) - max(d - a, -r)) / (2. * a), .0, 1.);
}

float sail_fibre(float p, float width) {
	float w = max(.001, .5 * fwidth(p));
	float a = sail_band(fract(p + .5) - .5, width, w);
	return mix(a, 2. * width, smoothstep(.294, .74, w));
}

void fragment() {
	vec3 base = dot(NORMAL, VIEW) < .0 ? -NORMAL : NORMAL;
	vec3 right = normalize(mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX[2]);
	vec3 up = normalize(mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX[1]);
	float positive = dot(mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX[0], VIEW);
	float x = UV.x;
	float y = UV.y;
	float u = UV2.x;
	float lead = u * UV2.y;
	float tail = (1. - u) * UV2.y;
	float w = max(.00036, .476 * length(fwidth(UV)));
	float breeze = clamp(abs(pressure.x), .0, 1.12);
	vec4 rain =
	    texture(droplet_map, UV * 2.32 + vec2(.0, .026 * sin(.218 * beat) + .009 * sin(2.47 * beat + y)));
	vec4 weave = texture(weave_map, UV * 6.038);
	// The broad clear window closes against the middle rib. The foot
	// patch and reinforced clew carry their loads up into the luff.
	float b2 = y - mix(2.165, 2.174, u);
	float b3 = y - mix(2.927, 3.068, u);
	float b4 = y - mix(3.657, 3.802, u);
	float b1 = y - mix(1.405, 1.248, u);
	float b0 = y - mix(.728, .567, u);
	float clew = length((vec2(x, y) - vec2(1.858, 1.117)) * vec2(.754, 1.06));
	float lower = lead - .118 - .31 * pow(max(.0, .991 - y), 1.21) - .012 * sin(3.47 * y);
	float reinforcement = max(.0, 1.315 - y);
	float burst = .156 + clamp(reinforcement, .0, .61) * .351;
	float leech = min(tail - .018 - .055 * (1. - smoothstep(1.25, 1.682, y)), clew - burst);
	float aperture = min(min(lower, -b2 - .012), min(b0 - .023, leech));
	float clear = sail_ramp(aperture, w);
	float glass = sail_ramp(aperture - .022, w);
	float sleeve = lead - (.135 - .024 * smoothstep(1.487, 4.23, y));
	float luff = 1. - sail_ramp(sleeve, w);
	float arc = lead - .194 - .214 * smoothstep(1.9, 3.896, y);
	float bias = .224 * lead + y - 3.87 + .234 * sin(lead * 1.82 + 1.18 * y);
	float corner = tail - (.057 + max(.0, 1.254 - y) * .176);
	float hem = max(sail_band(aperture, .0185, w), sail_band(sleeve, .011, w));
	float binding = max(1. - sail_ramp(tail - .022, w), sail_ramp(y - 4.369, w));
	float hinge = sail_band(b1, .029, w);
	float strap = sail_band(y - 1.178 + .376 * (1.82 - x), .025, w) * smoothstep(.54, 1.184, x) *
	              (1. - smoothstep(1.22, 1.281, y));
	vec2 d = vec2(x - 1.804, y - 1.214);
	float rad = length(d);
	float sigma = atan(d.y, -d.x);
	float rings = sail_band(rad - .131, .014, w);
	float load = max(strap, max(rings, .79 * sail_band(sigma - .603, .107, w / max(.06, rad))));
	load *= 1. - clear;
	float seam = max(max(hem, binding), max(load, hinge));
	float double_seam = max(sail_band(aperture - .009, .00114, w), sail_band(aperture + .008, .00122, w));
	float needle = sail_fibre(213.1 * dot(UV, vec2(.734, .881)), .299) * double_seam;
	float groove = sail_band(abs(pressure.y) - .026, .0023, w);
	float tab = sail_band(lead - .181, .012, w) * sail_ramp(y - 1.38, w);
	// Woven patches, opaque aramid reinforcement and bright laminate.
	vec3 ink = vec3(.0047, .0109, .0194);
	vec3 orange = vec3(.799, .0709, .011);
	vec3 sea = vec3(.006, .186, .26);
	vec3 anodized = vec3(.012, .463, .45);
	vec3 salt = vec3(.849, .894, .805);
	vec3 rich = vec3(.0067, .0336, .079);
	orange = mix(orange, panel_enamel.rgb, panel_enamel.a);
	rich = mix(rich, .085 * panel_enamel.rgb + vec3(.005, .013, .023), panel_enamel.a);
	vec3 keels = mix(rich, sea, .366 + .074 * sin(5.1 * x + 2.4 * y));
	vec3 print = mix(vec3(.056, .616, .587), vec3(.008, .243, .367), smoothstep(2.094, 2.541, y));
	print =
	    mix(print, mix(.91 * sail_border, .63 * panel_enamel.rgb, smoothstep(2.03, 2.61, y)), panel_enamel.a);
	print = mix(print, rich, smoothstep(2.264, 3.899, y) * .934);
	print = mix(print, keels, smoothstep(-.019, .0, bias) * .36);
	print += vec3(.027, .148, .127) * sail_band(bias - .061, .026, w);
	print = mix(print, ink, .538 * (1. - sail_ramp(arc, w)));
	print = mix(print, orange, sail_ramp(b4 - .426 + .23 * (u - .5), w) * sail_ramp(.885 - u, w) * .874);
	vec3 bottom = mix(orange, vec3(.287, .016, .0078), clamp(lead * .677, .0, 1.));
	bottom = mix(bottom, rich, sail_ramp(x - .314 - .472 * y, w));
	bottom = mix(bottom, orange, sail_band(x - .288 - .472 * y, .016, w));
	bottom = mix(bottom, vec3(.008, .043, .063), .696 * sail_ramp(.334 - clew, w));
	vec3 paint = mix(bottom, print, sail_ramp(b2, w));
	paint = mix(paint,
	            mix(orange, mix(vec3(.491, .036, .008), panel_enamel.rgb * .61, panel_enamel.a), .697 * lead),
	            luff);
	paint = mix(paint, ink, .941 * seam);
	paint = mix(paint, vec3(.631, .57, .467), .55 * needle);
	paint = mix(paint, vec3(.061, .126, .139), clear);
	paint = mix(paint, ink, tab);
	paint = mix(paint, vec3(.61, .547, .464), .553 * groove);
	float solid = 1. - glass;
	float inner = sail_fibre(21.663 * x + 14.836 * y, .011) + sail_fibre(17.862 * x - 20.288 * y, .0095);
	float sail_weave = sail_fibre(137.414 * x - 39.621 * y, .139) + sail_fibre(133.04 * y + 37.11 * x, .162);
	float film = clamp(1. - luff - .618 * seam, .0, 1.) * smoothstep(1.984, 2.245, y);
	paint = mix(paint, vec3(.912, .963, .857), inner * film * .069);
	paint *= .865 + .189 * weave.b + .121 * (sail_weave - .5) * solid;
	// Print from the outer side of this panel, with matching registration
	// on the other face. Logos and numbers flex with the skin of the sail.
	float middle = x + (.5 - u) * UV2.y;
	vec2 uv = vec2(.5 + sign(positive) * (middle - x) / 1.96, y / 4.48);
	vec3 mark = texture(sail_graphics, uv).rgb;
	float brand = max(mark.r, max(mark.g, mark.b));
	paint = mix(paint, salt, mark.r);
	paint = mix(paint, orange, mark.g);
	paint = mix(paint, ink, mark.b);
	// The corner load produces angled creases whose amplitudes change
	// as the leading hand releases the wishbone. Keep film ripples fine.
	float fold = sin(sigma * 18.736 + 4.1 * rad + .67 * beat) * .022 * exp(-2.52 * rad);
	float ripple = sin(39.3 * x + 13.1 * y + 2.7 * beat + 1.14 * sin(.76 * y + 12.81 * x)) * .0043;
	float tension = (.263 + .794 * flutter + .437 * (1. - breeze));
	float hang = sin(46.7 * y - 13.77 * x + beat * 3.37) * .0121 * tension;
	vec2 pleat = vec2(fold + ripple, hang + fold * .83);
	float shadow = 1. - .286 * exp(-abs(pressure.y) * 27.) - .214 * exp(-max(lead - .086, .0) * 17.);
	vec2 fibers = (weave.rg - .5) * (.019 + .133 * luff + .053 * seam);
	vec2 drop = (rain.rg - .5) * (.16 + .142 * reflected_weather.x) * (.32 + .53 * glass);
	NORMAL = normalize(base + right * (drop.x + pleat.x + fibers.x) + up * (drop.y + pleat.y + fibers.y));
	float nv = clamp(dot(VIEW, NORMAL), .0, 1.);
	float edge = pow(1. - nv, 4.7);
	vec3 r = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	vec2 sky_uv = vec2(.595 + (atan(r.z, r.x) - mix(-2.36, -.35, dusk)) * .159155,
	                   .5 - asin(clamp(r.y, .014, .9999)) * .31831);
	vec3 hdr = min(textureLod(daylight, sky_uv, 1.27 + 1.72 * solid).rgb, vec3(3.12));
	hdr = mix(vec3(.024, .067, .094), hdr, smoothstep(-.14, .06, r.y));
	float glaze = .04 + .782 * edge;
	float water = (.51 + .32 * reflected_weather.x);
	float weaveMask = max(brand, max(luff, seam));
	float panel = clamp(1. - weaveMask, .0, 1.);
	// HDR sky luminance can be many times that of the printed film.
	// Keep contrast on the head by diffusing rather than resolving the
	// sky through the laminate. Leave the lower window visually separate.
	float opacity = .969 + .031 * weaveMask - .022 * film + .028 * smoothstep(2.72, 3.666, y);
	opacity = mix(opacity, 1., brand);
	float stress = smoothstep(.035, .211, aperture);
	float side = 1. - smoothstep(.19, .88, nv);
	float through = .079 + .087 * abs(pleat.y * 29.) + .015 * inner + .377 * edge + .317 * rain.b * water;
	through += .093 * (1. - stress) + .067 * side;
	ALPHA = clamp(mix(opacity, through, glass * (1. - brand)), .066, 1.);
	ALBEDO = paint * shadow;
	BACKLIGHT = paint * (.163 + .973 * film + .237 * glass) * panel;
	vec3 bounce =
	    water_bounce(ALBEDO, mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * VIEW, .837, .697);
	EMISSION = bounce + hdr * glaze * (.172 + .995 * glass) * panel * mix(1., .52, reflected_weather.x);
	SPECULAR = .327 + .111 * glass;
	ROUGHNESS = clamp(.36 + .104 * luff + .132 * seam - .228 * glass - .12 * rain.b * water, .087, .689);
}
