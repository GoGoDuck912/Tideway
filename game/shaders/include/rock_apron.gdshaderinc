// Local cross-section of the actual Barangaroo stepped rock apron. Three
// distance fields are sampled at the *displaced* surface elevation so that a
// lower lip appears as the swell retreats. The wet, smooth film on exposed
// rock is shaded in bennelong.gdshader.
float inlet = .0;
vec2 rock_chart = (q + vec2(1428., 184.)) / vec2(224., 448.);
vec2 rock_rim = min(rock_chart, vec2(1.) - rock_chart) * vec2(224., 448.);
float rock_coast = smoothstep(.5, 5., min(rock_rim.x, rock_rim.y));
if (rock_coast > .0 && dep < 18.) {
	vec4 bed = texture(rock_profile, rock_chart);
	vec3 rock_gap = bed.rgb * 3.83;
	float height = p.y;
	float outline = mix(rock_gap.y, rock_gap.z, smoothstep(.0, .219, height));
	outline = mix(outline, rock_gap.x, smoothstep(.0, .182, -height));
	float rock_edge = rock_coast * (1. - smoothstep(2.2, 3.76, outline));
	float gust = textureLod(turbulence_map, (q - vec2(.277, .152) * t) / 28.763, 1.).g;
	float rock_surge = sin(2.46 * t + dot(q, vec2(.726, -.318)) + 1.3 * (c.w - .427));
	float level = clamp(.311 + .432 * gust + .34 * rock_surge + height * .84, .0, 1.);
	vec2 rock_curl = vec2(.081, -.12) * t + q + .13 * a.yx + fine * .171;
	vec4 rock_swash = texture(foam_noise, rock_curl / 3.367);
	vec4 rock_broken = texture(foam_noise, (q.yx + .49 * b.xy + vec2(.082, .073) * t) * .679);
	float rock_lace =
	    smoothstep(.153, .649, .371 * rock_swash.r + .31 * rock_broken.g + .19 * bubbles + .246 * f);
	float bead = smoothstep(.306, .628, .42 * rock_swash.g + .29 * rock_broken.r + .366 * c.w);
	float bath = bed.w * 1.78 - .723 - height;
	float pinch = smoothstep(-.499, -.01, bath);
	float neck = outline + .375 * (a.w - .5) + .226 * (b.z - .5);
	float blade = 1. - smoothstep(.016, .197 + .189 * level, neck);
	float rock_plume = 1. - smoothstep(.076, .43 + .903 * level, neck);
	float burn = clamp(.86 * blade + .342 * rock_plume * level + .398 * pinch, .0, 1.);
	float brush = clamp(.048 + .691 * rock_lace + .471 * bead, 0., 1.);
	// Wind- and crest-driven release, with dark pockets between the swash.
	inlet = rock_edge * burn * (.41 + .61 * level) * brush;
	float rock_seam = rock_coast * (1. - smoothstep(3.35, 9.67, dep));
	wash *= 1. - .887 * rock_seam;
	beach_line *= 1. - .81 * rock_seam;
	foam = clamp((wash * .82 * (1. - .96 * max(wall, lee)) + wake * .93) * smoothstep(.21, .93, f) * 1.4 +
	                 smoothstep(.87, 1.2, f) * (wake + .14 * shore * (1. - wall)),
	             0., 1.);
}
