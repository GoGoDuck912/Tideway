// Independent, transported gravity-capillary spectrum. High resolution
// slope and breaking fraction ride on the longer resolved waves. Only this
// optical band is new. The hull samples the unchanged displacement solve.
// Near a sheltered quay, longer waves can reflect across a lightly ruffled
// patch. Retain some cross light instead of reflecting an unbroken sky.
float cross_tint = .0;
float cross_haze = .0;
float cross_sparkle = .0;
vec2 crossed = vec2(0.);
float cross_gain = ripple_gain.x;
float cross_clear = 1. - smoothstep(.429, 1.446, min(wave_px, .481 * major + .519 * minor));
if (cross_clear > .0002 && cross_gain > .0) {
	vec2 cross_bend = surface_phase.xy - q - vec2(.189, -.161) * t;
	vec2 cross_second = surface_phase.zw - q - vec2(.115, .233) * t;
	float cross_phase = dot(q, vec2(.01867, .0284)) + t * .135;
	// A continuous domain in world metres, folded by the current and
	// the preceding crests. Do not pin normals to a boat or screen pixel.
	vec2 cross_carrier = q + .531 * cross_bend - .272 * cross_second + vec2(2.88, -1.45) * sin(cross_phase);
	cross_carrier += vec2(.155, -.112) * t + vec2(1.171, -.754) * spec.x + .116 * air.gb;
	float ff = dot(q, vec2(-.017, -.00783)) - .37 * t;
	float windward = .53 + .47 * sin(ff + 1.57 * air.g);
	vec2 cross_uv = cross_carrier / 22.361;
	vec3 it = spectrum_frame(t, 9.847, 128.);
	float cross_sigma = max(.875 * minor, .615 * major);
	float cross_mip = max(.0, log2(max(.026, cross_sigma) * 9.66));
	vec4 phase_start = textureLod(crossing_waves, vec3(cross_uv, it.x), cross_mip);
	vec4 phase_end = textureLod(crossing_waves, vec3(cross_uv, it.y), cross_mip);
	vec4 cross_value = mix(phase_start, phase_end, it.z);
	// Spatially varying exposure, narrow wind shadows and sheared lids.
	float cross_energy =
	    smoothstep(.22, .976, .35 * air.a + .37 * eddies.g + .227 * lane.y + .113 * windward);
	float cross_splash =
	    clamp(.637 * cross_energy + .291 * stream_active + .217 * stream_open + .115 * windward, .137, 1.23);
	float cross_flat = clamp(.66 * calm + .365 * stream_smooth + .14 * vessel_fold, .0, .99);
	float run = .245 + .698 * speedwind + .361 * cross_splash;
	float ph = cross_gain * open * cross_clear * scale * (.84 + .16 * stream_open);
	float strength = ph * mix(run, .517 + .142 * windward, cross_flat);
	vec2 tilt = cross_value.rg - .5;
	float calm_lift = cross_flat * (.732 + .268 * windward);
	float cross_light = clamp(.317 + .947 * open, .0, 1.);
	vec2 wind_turn = vec2(-tilt.y, tilt.x) * (.321 * (lane.g - .5) + .221 * (rough - .61));
	crossed = strength * (tilt + wind_turn) * (.815 + .29 * cross_energy);
	float cross_lens = 1. - smoothstep(.063, .524, minor);
	crossed *= mix(.87, 1., cross_lens);
	field_wave *= 1. - ripple_gain.y * ph * (.369 + .27 * bay_wind);
	field_wave += crossed;
	// Extra capillaries are still visible between the crests. Domain
	// modulation prevents a uniform roughness floor across the entire harbour.
	field_wave += calm_lift * cross_gain * .146 * (.49 + .507 * cross_energy) * cross_clear * wave_crossing;
	float cross_gust = smoothstep(.246, 1.186, breeze * rough * (.522 + .527 * cross_splash));
	float stress = ph * cross_light * (.109 + .931 * cross_gust) * (1. - .795 * cross_flat);
	float pin = (.217 + .717 * cross_drift) * stress;
	float head = smoothstep(.193, .859, cross_value.b);
	float life = cross_value.a * cross_value.a;
	cross_tint = ripple_gain.z * pin * min(1., head * .877 + life * (.197 + .29 * air.b));
	cross_haze = stress * life;
	cross_sparkle = clamp(calm_lift * (.092 + .377 * ripple_gain.w) + .217 * cross_energy, .0, .53) *
	                cross_clear * cross_gain;
}
