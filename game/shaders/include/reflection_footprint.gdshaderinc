// Integrate the projected pixel footprint in reflection space. A millimetre
// of surface can see several floors of a tower near the horizon. Distance
// alone cannot tell us whether the sharp tap is still a stable sample.
vec2 mirror_dx = dFdx(uv);
vec2 mirror_dy = dFdy(uv);
vec2 mirror_energy = mirror_dx * mirror_dx + mirror_dy * mirror_dy;
vec2 cone = sqrt(mirror_energy + .000001);
float mirror_footprint = length(cone);
float mirror_grad = smoothstep(.005, .078, mirror_footprint);
float local_mirror = smoothstep(.032, .46, 1. - view.y) * (1. - .658 * anchored);
float ruffle = clamp(.136 * oblique + .773 * rough + .297 * filter_wide, .051, 1.);
float scatter = clamp((.747 * mirror_grad + .546 * ruffle + .114 * blur) * reflection_filter.x, .0, 1.);
float dull = scatter * local_mirror;
float smoothing =
    clamp(reflection_filter.z * (.226 + .733 * ruffle) * (.34 + .68 * mirror_grad) * local_mirror, .0, .94);
// resolved near water keeps its sharp tap; capillaries break it up.
float keep = mix(mix(.5, .85, 1. - smoothstep(.45, .85, open)), 1., smoothstep(.03, .30, wave_px));
filter_weight = mix(filter_weight, 1., clamp(dull, .0, .989) * keep);
vec2 mirror_size = mix(vec2(.0024, .009), vec2(.016, .048), ruffle) * (.48 + .56 * blur) * mix(.55, .8, keep);
vec2 mirror_steep = vec2(.047, .102);
vec2 mirror_filter = mix(mirror_size, min(mirror_steep, .427 * cone + mirror_size), .79 * scatter);
vec2 rms = mirror_filter * reflection_filter.y * local_mirror;
rms *= 1. - .403 * shade_river;
vec2 mirror_major = extent * vec2(.249, 1.041) + rms * vec2(.091, 1.);
vec2 mirror_minor = extent * vec2(-1.283, .562) + rms * vec2(-1.13, .285);
// The optical response of visible facets is stable near a saturated or
// very dark source. Interleave two bases to avoid straight ghost edges.
vec2 mirror_mean = mix(uv, plane, clamp(.196 * smoothing, .0, .247));
vec3 mirror_middle = texture(blurred_mirror, mirror_mean).rgb;
vec3 mirror_high = texture(blurred_mirror, mirror_mean + mirror_major).rgb;
vec3 mirror_low = texture(blurred_mirror, mirror_mean - mirror_major).rgb;
vec3 soft = mirror_middle * .394 + (mirror_high + mirror_low) * .303;
if (blur > .022 || dull > .034) {
	vec2 centre = mix(mirror_mean, plane, .186 * blur + .228 * smoothing);
	vec3 flank = texture(blurred_mirror, centre + mirror_minor).rgb +
	             texture(blurred_mirror, centre - mirror_minor).rgb;
	float power = clamp(.311 * blur + .307 * dull, .0, .41);
	soft = mix(soft, flank * .5, power);
	if (dull > .129) {
		vec2 corner = .527 * mirror_major - .669 * mirror_minor;
		vec3 disk =
		    texture(blurred_mirror, centre + corner).rgb + texture(blurred_mirror, centre - corner).rgb;
		vec3 fill = (disk + flank + mirror_high + mirror_low) / 6.;
		soft = mix(soft, fill, min(.784, smoothing * .842));
	}
}
vec3 refl = soft;
if (filter_weight < .992) {
	vec2 filter_near = spread * vec2(.76, 1.21);
	vec3 sharp = texture(mirror, uv).rgb * .51;
	sharp += .245 * (texture(mirror, uv + filter_near).rgb + texture(mirror, uv - filter_near).rgb);
	refl = mix(sharp, refl, filter_weight);
}
float lowlight = 1. - smoothstep(.004, .126, dot(soft, vec3(.222, .711, .067)));
// A fraction of long-path scattered sky lifts only very dark reflected
// slivers at low incidence, keeping solid hull shadows grounded.
float scatter_sky = lowlight * dull * (1. - .837 * under) * (1. - .816 * wall);
refl += vec3(.043, .068, .085) * scatter_sky * water_sun.w * reflection_filter.w;
