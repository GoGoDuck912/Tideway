// Twin screws occupy two narrow lanes, with open water in the middle.
// A large double-ender trails a broader pocket of green aerated water
// behind its tapered stern. The foam breaks up at two different scales.
float hull_tail = hull_base * mix(.96, .312, keel);
float waveL = clamp(.641 * pace * pace, .673, 41.);
float pressure = sin(.383 * traffic_arc + .846 * traffic_x + 2.11 * fray - .361 * t);
float screw_blue = smoothstep(.16, 2.89, hull_age);
float window = 1. - smoothstep(.54, 5.79 + 4.38 * ut, hull_age);
float screw_coast = smoothstep(2.4, 10.93, hull_age);
float hull_mix = smoothstep(1.28, 8.73, hull_age);
// The high frequency sheet is stretched into the flow at birth.
// The residual patches are left in harbour space, even in a bend.
vec2 across = vec2(-traffic_t.y, traffic_t.x);
vec2 screw_grain = turn() * (advected * .047 + .0068 * t * vec2(-.66, .37));
vec4 spot = textureLod(turbulence_map, screw_grain + .0135 * sea.xy, print + .18);
float vortex_release = vessel_tracks[slot + 2].w - traffic_s;
// The two streams spin in opposite directions. They intersect as
// the narrow foaming core opens up and leaves a darker returning flow.
float vortex_phase = vortex_release * .41 + 4.74 * sea.r + .57 * hull_age;
float vortex_ribbon = sin(vortex_phase + abs(traffic_x) * .774 + 2.516 * spot.b);
float weave = .257 * vortex_ribbon * (.56 + .072 * traffic_arc) + .14 * (b.y - .48);
vec2 coils = vec2(vortex_release + .831 * hull_age + (.134 + .26 * hull_mix) * traffic_x * sign(traffic_x),
                  traffic_x + weave + fray * .779);
vec4 stream = textureLod(turbulence_map, coils* screw_vortices.yz + spot.rg * .0121, print + .281);
float turns = .933 * (stream.a - .491) + .586 * (stream.g - .55) + .26 * (spot.g - .521);
float pockets = smoothstep(-.167, .254, turns + .269 * fray + .318 * (hull_fine.r - .219));
float screw_pressure = (spot.b - .519) * .846 + (sea.a - .477) * .642 + .634 * (hull_fine.g - .304);
float streak = (spot.g - .5) * .721 + (sea.b - .514) * .89 + .56 * (a.z - .46);
float warp =
    ((sea.r - .5) * (.676 + .041 * traffic_arc + .176 * B) + fray * (.499 + .036 * traffic_arc) +
     pressure * (.142 + .011 * traffic_arc) + streak * (.217 + .032 * traffic_arc) + .322 * (b.w - .51)) *
    propeller_foam.z;
float sway = abs(traffic_x + warp);
float split = B * mix(.143, .688, twin) * mix(1., .62, hull_mix);
float screw_prop = 1. - .42 * flared * (1. - smoothstep(.0, 3.93, hull_age));
float rw = B * mix(.425, .197, twin) * screw_prop + .092 + .0276 * traffic_arc + .138 * hull_mix;
float screw_turn = .757 * screw_pressure + .334 * streak;
float screw_shear = (.4 + .81 * hull_mix) * screw_turn * propeller_foam.z;
sway = abs(traffic_x + warp * (.93 - .14 * screw_blue) +
           screw_vortices.w * (weave + turns * (.43 + .066 * traffic_arc)));
float screw_centre = split + .046 * traffic_arc * (1. - .703 * twin) - screw_shear;
float core = band((sway - screw_centre) / max(.206, rw * (1. + .354 * screw_turn)));
float wrap = band((sway - B * (.839 - .343 * hull_mix) - .0476 * traffic_arc + screw_shear) /
                  (.186 + .117 * B + .024 * traffic_arc));
float span = band((sway - B * .86 - .144 * traffic_arc) / (.227 + .114 * B + .018 * traffic_arc));
float wingMark = sway - B * .709 - .283 * traffic_arc;
float wing = band(wingMark / (.509 + .119 * B + .028 * traffic_arc));
float shift = sin(.362 * traffic_arc + .88 * traffic_x + .626 * t + 7.61 * fray);
float twist = abs(.51 * shift + .337 * (a.w - .319) + .418 * (b.y - .583));
float strand =
    smoothstep(.163, .714, .342 * hull_lace + .351 * hull_cloud + .267 * twist + .359 * hull_broken - .16);
float fizz = .42 * screw_pressure + .39 * streak + .205 * (hull_fine.r - .172) + .16 * (hull_broken - .501);
float ingress = smoothstep(.0, 2.34, hull_age);
float decay = smoothstep(4.56, 14.42, hull_age);
float vortex_shape = screw_vortices.x * (.29 + .71 * ingress);
fizz = mix(fizz, fizz * .401 + .759 * turns + .042 * vortex_ribbon, vortex_shape);
float knots = smoothstep(-.064, .312, .071 + fizz + .169 * twist - .054 * screw_coast);
float veins = smoothstep(.103, .578, hull_fine.r + .27 * hull_fine.g + .13 * hull_fine.b);
// Gaps open up first between the two propellers, then in the outer ridge.
float holes = smoothstep(-.053, .325, fizz + .206 * veins + .225 * (1. - screw_blue) - .138 * screw_coast);
float crust = mix(1., .072 + .736 * holes + .291 * veins, propeller_foam.y);
crust *= mix(1., .144 + 1.256 * pockets + .349 * veins, vortex_shape);
float screw_start = smoothstep(.871 * L, 1.09 * L, traffic_s + .183 * warp);
float screw_base = crust * mix(.483, 1.184, strand) * (.536 + .573 * knots + .212 * twist);
float screw_rush = core * (.653 + .699 * window) * (.796 + .396 * knots) * screw_start;
float curl = wrap * (.347 + .561 * window) * (.448 + .761 * strand) * (1. - .77 * flared * (1. - screw_blue));
float arcs =
    (span * (.102 + .656 * twist) * (.232 + .384 * ut) + .236 * wing * hull_broken) * (.834 + .288 * knots);
float line = hull_tail * propeller_foam.x * (.72 + .366 * ut) *
             (screw_rush * .891 + curl * .697 + arcs * .823) * screw_base;
line *= 1. - .219 * decay * screw_vortices.x;
line = .964 * line / max(.942, line + .158);
float gas = hull_tail * min(1., .842 * core + .33 * span + .347 * wrap + .124 * wing);
float screw_jet = (.172 + .441 * screw_pressure + .47 * knots) * (1. - screw_coast * .36);
if (line > plume) {
	plume = line;
	tangent = across * sign(traffic_x) * wrap * hull_tail;
}
churn = max(churn, gas* clamp(.278 + .542 * screw_jet, .071, .81));
interlace =
    max(interlace, gas* propeller_foam.w * (.169 + .522 * knots + .09 * pockets) * (.92 - .683 * line));
// Outside the prop wash, short gravity waves move in separate groups.
float origin = abs(traffic_x) + .347 * warp - .287 * traffic_arc - .683 * B;
float ray = 6.283185 * (origin + .146 * traffic_arc) / max(.633, .59 * waveL);
float teeth = exp(-abs(origin) / (.47 * B + .103 * traffic_arc + .571));
float breadth = mix(.954, 1.32, hull_cloud) * teeth;
vec2 hull_axis = normalize(across * sign(traffic_x) * .928 - traffic_t * .369);
swell_waves += hull_axis * breadth * hull_base * (.189 * sin(ray) + .091 * sin(1.893 * ray + .352 * t)) *
               (1. - .246 * core);
trough = max(trough, teeth* hull_base* max(.0, -cos(ray)) * (1. - .77 * core));
glass = max(glass, teeth * (.533 + .467 * shift) * hull_base);
