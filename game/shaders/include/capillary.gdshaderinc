// capillary band. Three taps of the 768 px ripple slope map at
// 2.3 m, 1.7 m and 0.61 m tiles give 3 mm to 6 cm texels, i.e. real detail
// under the 2.8 cm floor of capillary_frames. Counter-advected so the pattern
// interferes instead of sliding. Explicit footprint LOD: the band fades
// out with range instead of aliasing. Slicks and lee patches switch it off
// so calm lanes stay glassy and break the texture up.
vec2 caps = vec2(0.);
{
	float capillary_gain = clamp(.16 + .76 * rough, .14, 1.25) * (1. - .95 * calm) * open * scale;
	capillary_gain *= (1. - .85 * under) * (1. - .7 * smoothstep(.05, .5, foam));
	float fp = max(wave_px * .62, .0009);
	if (fp < .34 && capillary_gain > .01) {
		vec2 ride = q + .31 * spec.yz + .11 * air.ba;
		float l1 = max(0., log2(fp * 333.9));
		float l2 = max(0., log2(fp * 451.8));
		float l3 = max(0., log2(fp * 1259.));
		vec2 s1 = textureLod(waves, ride * vec2(.4348, .4348) + vec2(.093, -.041) * t, l1).xy - .5;
		vec2 r2 = vec2(ride.x * .731 + ride.y * .682, -ride.x * .682 + ride.y * .731);
		vec2 s2 = textureLod(waves, r2 * .588 + vec2(-.061, .087) * t, l2).xy - .5;
		s2 = vec2(s2.x * .731 - s2.y * .682, s2.x * .682 + s2.y * .731);
		vec2 r3 = vec2(ride.x * .342 - ride.y * .940, ride.x * .940 + ride.y * .342);
		vec2 s3 = textureLod(waves, r3 * 1.639 + vec2(.17, .118) * t + s1 * .05, l3).xy - .5;
		s3 = vec2(s3.x * .342 + s3.y * .940, -s3.x * .940 + s3.y * .342);
		float capillary_falloff = 1. - smoothstep(.17, .34, fp);
		caps = (s1 * .50 + s2 * .44 + s3 * mix(.34, .19, smoothstep(.035, .09, fp))) * capillary_gain *
		       capillary_falloff;
	}
}
field_wave += caps;
// Per-axis slope deviation of the whole short-wave spectrum (Cox-Munk
// gives about .13 at 6 m/s) and the fraction a pixel cannot resolve.
float slope_sigma = (.055 + .075 * rough) * (1. - .6 * calm) * (.5 + .5 * open);
float unres = smoothstep(.02, .5, wave_px);
