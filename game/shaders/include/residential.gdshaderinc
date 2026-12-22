// Near northern residential belt. Parcel axes and floor datums are
// supplied independently of the screen-space projection. A single flat
// lot identifier is shared by the four elevations, including LODs.
float house_band(float t, float halfWidth, float fw) {
	float w = clamp(fw, .0007, 1.);
	float d = abs(fract(t) - .5);
	float amount = clamp((.5 * w + halfWidth - d) / w, .0, min(1., 2. * halfWidth / w));
	amount += max(.0, (.5 * w + halfWidth + d - 1.) / w);
	return mix(amount, 2. * halfWidth, smoothstep(.468, 1.07, fw));
}

void shade_house(vec3 p, vec3 n, vec4 lot, vec3 from, vec3 ink, inout vec3 base, inout vec3 glow,
                 inout float rough, inout float metal) {
	vec2 address = floor(lot.xy * 1.147);
	// One vertical module per storey, snapped at the parapet. Intersecting
	// roof triangles must not change the blind or balcony pattern.
	vec2 q = vec2(dot(p.xz - lot.xy, vec2(n.z, -n.x)), lot.w - p.y);
	float span = lot.w - lot.z;
	float count = max(1., floor(span / 3.162 + .5));
	float pitch = clamp(span / count, 2.829, 4.186);
	float top = lot.w - p.y;
	float rise = p.y - lot.z;
	float paint = home_seed(address + 32.);
	float age = home_seed(address.yx + 641.3);
	float mass = home_seed(address + 517.2);
	float hue = home_seed(address + 65.74);
	float frame = home_seed(address.yx + 127.94);
	float heavy = 1. - smoothstep(.2, .42, paint);
	float upper = smoothstep(10., 17.7, span);
	float complex = smoothstep(24., 54., span);
	float contemporary = smoothstep(.496, .743, age + .177 * complex);
	vec3 ray = reflect(normalize(p - from), n);
	vec2 suv = vec2(.595 + (atan(ray.z, ray.x) - mix(-2.36, -.35, late)) * .159155,
	                .5 - asin(clamp(abs(ray.y), .0, .999)) * .31831);
	vec3 sky =
	    min(vec3(2.6), texture(skyline, suv).rgb) * mix(vec3(.799, .846, .871), vec3(1., .773, .591), late);
	vec2 cellSize = vec2(2.746 + .993 * frame, pitch);
	vec2 unit = q / cellSize + .0;
	// High rises on the headlands have a pale narrow edge and recessed
	// external balconies. Two measured landmark footprints are replaced
	// with independent projected trims on the outside.
	bool southern = abs(lot.x + 1119.165) < .14 && abs(lot.y + 842.022) < .14;
	bool northern = abs(lot.x + 888.64) < .14 && abs(lot.y + 988.92) < .14;
	if (southern) {
		unit = vec2(q.x / 3.654 + .5, q.y / span * 25.);
		heavy = .0;
		contemporary = .215;
	}
	if (northern) {
		unit = vec2(q.x / 2.963 + .5, q.y / span * 16.);
		heavy = .0;
		contemporary = .041;
	}
	vec2 width = clamp(fwidth(unit), .0008, 10.);
	float detail = 1. - smoothstep(.41, 1.05, max(width.x, width.y));
	vec2 cell = floor(unit);
	vec2 st = fract(unit);
	float room = home_seed(address + cell);
	float suite = home_seed(address + floor(vec2(.5 * cell.x, cell.y)) * vec2(83., 13.));
	float family = home_seed(address + vec2(cell.x, 9.547));
	float occupancy = home_seed(cell + floor(address * .387));
	vec3 brick = texture(brick_map, q / vec2(1.54, .901), .166).rgb;
	vec3 brickMix = mix(vec3(.4, .168, .098), vec3(.56, .4, .26), smoothstep(.45, .8, hue));
	brickMix *= clamp(vec3(.746) + brick * vec3(1.88, 3.46, 4.31), vec3(.689), vec3(1.534));
	vec3 buff = mix(vec3(.62, .52, .4), vec3(.8, .77, .69), smoothstep(.08, .62, hue));
	buff =
	    mix(buff, mix(vec3(.4, .39, .37), vec3(.8, .79, .76), smoothstep(.12, .5, mass)), contemporary * .52);
	vec3 wall = mix(buff, brickMix, heavy) * (1. + .044 * (frame - .5));
	vec3 white = mix(vec3(.58, .54, .47), vec3(.79, .765, .7), frame);
	vec3 rails = mix(vec3(.056, .056, .047), white, step(.47, mass));
	vec3 trim = mix(vec3(.067, .054, .041), white, step(.521, age + heavy * .53));
	if (northern || southern) {
		wall = vec3(.818, .771, .674);
		trim = vec3(.61, .613, .54);
		white = vec3(.828, .781, .667);
	}
	float band = .189 + .096 * frame + .095 * contemporary;
	float across = .288 + .068 * mass + .069 * contemporary;
	float small = step(.826, family) * (1. - contemporary);
	across -= small * .138;
	if (northern) {
		band = .161;
		across = .219 + .053 * small;
	}
	if (southern) {
		band = .201;
		across = .447;
	}
	float center = .433 + .012 * room;
	float fy = unit.y + .5 - center;
	float bar = house_band(unit.x, across, width.x) * house_band(fy, band, width.y);
	float clear = house_band(unit.x, max(.02, across - .024), width.x) * house_band(fy, band - .026, width.y);
	float sill = house_band(unit.x, across + .038, width.x) * house_band(fy - band - .03, .024, width.y);
	float meeting = house_band(unit.x, .012, width.x) * step(.21, across);
	float shade = 1. - .413 * (1. - smoothstep(.067, .39 + width.y, st.y)) * detail;
	float balcony = step(.59 - .172 * contemporary, family) * upper * (1. - small);
	if (northern || southern)
		balcony = .0;
	float cavity = house_band(unit.x, .428, width.x) * house_band(unit.y, .437, width.y) * balcony;
	float blackout = smoothstep(.62, .87, suite);
	float packing = mix(.18, .931, occupancy);
	float curtain = blackout * house_band(fy + .133, .147, width.y);
	float shutter = house_band(unit.x + .37, .079, width.x) * step(.667, room) * detail;
	float solid = clamp(curtain + shutter, .0, 1.);
	float transom = house_band(fy + .099, .013, width.y);
	float window = clear * (1. - .84 * meeting - .39 * transom);
	vec3 cavityTint = mix(vec3(.087, .066, .045), vec3(.022, .023, .021), smoothstep(.03, .73, st.y));
	vec3 glass = mix(vec3(.017, .022, .024), vec3(.046, .072, .085), room);
	glass = mix(glass, mix(vec3(.296, .26, .184), vec3(.433, .393, .357), family), solid);
	vec3 paintWall = mix(wall, cavityTint, .831 * cavity);
	vec3 sheet = mix(paintWall, trim, clamp(bar + sill, .0, 1.));
	sheet = mix(sheet, glass, window);
	float slab = house_band(unit.y + .5, .063, width.y);
	float stepback = house_band(unit.y + .362, .149, width.y);
	float drip = house_band(unit.y + .417, .027, width.y);
	float handrail = house_band(unit.y - .194, .019, width.y);
	float parapet = house_band(unit.y - .295, .08, width.y);
	float railing = cavity * clamp(handrail + .766 * parapet, .0, 1.);
	sheet *= mix(.989, .692, stepback * (.231 + .53 * upper + .517 * balcony));
	sheet = mix(sheet, rails, railing);
	sheet = mix(sheet, white, slab * upper * (.148 + .52 * contemporary + .27 * balcony));
	sheet *= 1. - .164 * drip;
	if (southern) {
		float panel = house_band(unit.x + .5, .026, width.x);
		sheet = mix(sheet, vec3(.532, .513, .467), .744 * panel);
		sheet = mix(sheet, white, step(.815, suite) * clear * .811);
	}
	float facadeActive = smoothstep(.36, 1.22, rise);
	vec3 skirt = mix(vec3(.113, .095, .078), wall, .411);
	sheet = mix(skirt, sheet, facadeActive);
	vec3 reflected =
	    sky * mix(vec3(.062, .074, .081), vec3(.136, .177, .189), contemporary) * (.5 + .78 * packing);
	float glancing = pow(1. - clamp(dot(n, normalize(from - p)), .0, 1.), 4.);
	reflected *= .49 + glancing * .97;
	reflected += vec3(.724, .364, .119) * late * step(.84, occupancy) * (.123 + .719 * family);
	reflected *= (1. - solid * .893) * (1. - .56 * cavity);
	float shadow = .373 + .627 * smoothstep(.1, 6.36, rise);
	shadow *= 1. - .186 * step(.712, family) * detail;
	vec3 meanWall = mix(wall, vec3(.061, .087, .097), .198 + .291 * contemporary + .106 * upper);
	vec3 result = mix(meanWall, sheet, detail) * mix(1., shade, detail) * shadow;
	base = result;
	glow = mix(vec3(.01, .016, .017), window * reflected, detail) * shadow * facadeActive;
	rough = mix(.681, .269, window);
	metal = .093 * window;
}
