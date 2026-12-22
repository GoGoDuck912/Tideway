// The forward renderer applies ALBEDO to DIFFUSE_LIGHT after light().
// The primary lobe is the reflection from the cuticle. The secondary
// broad lobe carries the tint of the cortex along the combed direction.
void light() {
	vec3 hv = normalize(LIGHT + VIEW);
	float cosine = dot(axis, LIGHT);
	float fibre_sine = sqrt(max(.0, 1. - cosine * cosine));
	float wrapped = clamp(.24 + .76 * dot(NORMAL, LIGHT), .0, 1.);
	float sheen = clamp(.18 + .82 * dot(NORMAL, hv), .0, 1.);
	float transmission = smoothstep(.364, 1., -dot(VIEW, LIGHT));
	float n = dot(axis, hv);
	float t = dot(NORMAL, hv);
	float k = n + .064 * t;
	float v = n - .155 * t;
	// Blurred cuticles produce a softer white return than water films.
	// The integrated energy of wet ends rolls off at grazing angles.
	float coat = smoothstep(.0, .213, .444 - ROUGHNESS);
	float primary = exp(-mix(119., 213., coat) * k * k);
	float secondary = exp(-(36. + 19. * coat) * v * v);
	vec3 illumination = LIGHT_COLOR * ATTENUATION / PI;
	float scattered = mix(wrapped, fibre_sine, .238);
#ifdef FLYAWAY_STRANDS
	illumination *= .643 + .414 * shelter.x;
#endif
	// Light filtered through pale ends gives a warm grazing lobe. It is
	// strongest where the tangent crosses a low back light.
	vec3 shift = mix(vec3(.217, .175, .123), vec3(.891, .724, .502), sqrt(ALBEDO));
	float rim = transmission * transmission * fibre_sine * (1. - .76 * wrapped);
	float back = (1. - .43 * coat) * (.076 + .156 * primary);
#ifdef FLYAWAY_STRANDS
	float fringe = clamp(.235 + .881 * shelter.x, .0, 1.);
	back *= mix(.647, 1.186, fringe * shelter.y);
#endif
	vec3 hair_return = rim * back * shift;
	DIFFUSE_LIGHT += illumination * (.576 * scattered + .175 * transmission * fibre_sine);
	hair_return += (.143 + .857 * sheen) * fibre_sine *
	               (vec3(.082, .083, .086) * primary + vec3(.123, .119, .114) * secondary * sqrt(ALBEDO));
	vec3 incident = hair_return * illumination;
	float flash = max(max(incident.x, incident.y), incident.z);
	SPECULAR_LIGHT += incident / (1. + (.689 + .932 * coat) * max(.0, flash - .053));
}
