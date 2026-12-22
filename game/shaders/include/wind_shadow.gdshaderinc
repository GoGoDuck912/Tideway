// A separate response to intermittent surface wind in the lee of the
// headlands. Little bands of texture travel over long unbroken waves.
// Do not wake sheltered moorings, shaded wharves or the hull's own wash.
float lee_glass = (1. - smoothstep(.134, .663, rough)) * (.464 + .536 * calm);
float covered = (1. - .947 * under) * (1. - .844 * wall) * (1. - .724 * inner);
float lee_capillary = .0;
vec2 lee_ruffle = vec2(.0);
float lee_trough = lee_glass * covered * open * cross_clear;
if (lee_trough > .0004) {
	vec2 lee_s = q - current_drift * .363 + .221 * spec.yz + vec2(1.08, -.397) * t;
	vec2 lee_local = vec2(dot(lee_s, vec2(.931, -.365)), dot(lee_s, vec2(.365, .931)));
	lee_local += vec2(6.2, 2.1) * (air.ar - .5) + vec2(1.91, 1.25) * (vessel_filament.rb - .5);
	vec2 lee_angle = (lee_local + vec2(.073 * t, -.25 * t) + .235 * wave_crossing) / vec2(65.57, 28.36);
	float lee_lod = log2(max(1., wave_px * 13.37));
	vec4 lee_power = textureLod(turbulence_map, lee_angle, lee_lod);
	float lee_pulse = .337 * lee_power.g + .281 * lee_power.b + .267 * lane.y + .126 * whitecap_cell.g;
	float lee_burst = smoothstep(.337, .663, lee_pulse);
	float cusp = smoothstep(.381, .715, .392 * air.a + .61 * lee_power.r);
	float lee_still = clamp(.617 * slack + .629 * vessel_fold + .276 * still, .0, 1.);
	float lee_gain =
	    (.584 + .672 * lee_burst + .353 * cusp) * (.926 + .183 * local_front) * (1. - .382 * lee_still);
	lee_capillary = lee_gain * lee_trough * clamp(.466 + .774 * breeze, .493, 1.179);
	// Preserve the phase of the smallest resolved waves. At higher angles
	// the transported crossover band is the main source of moving relief.
	vec2 shoulders = sheltered_wind.x * (crossed * .928 + chop * .437);
	vec2 facets = sheltered_wind.y * (touch * .768 + .126 * wave_crossing * resolved);
	vec2 passage = sheltered_wind.z * (field_wave * .642 + carrier * .321);
	lee_ruffle = (shoulders + facets + passage) * lee_capillary;
	field_wave += lee_ruffle;
}
