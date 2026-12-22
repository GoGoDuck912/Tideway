// Neoprene laminate, rough bonded jersey, waxed repair tape and a thin
// moving skin of runoff after a landing. UVs remain fixed to the garment.
vec2 micro = vec2(.0);
float foam = clamp(suit_moisture.z, 0., 1.);
float sheen = suit_moisture.y;
float suit_t = suit_moisture.x;
vec2 grain = vec2(st.x * .272, st.y * .309);
vec4 tide = texture(droplet_map, grain + vec2(.179, .589));
vec4 trickle = texture(droplet_map, st* vec2(.773, .493) + vec2(.343, .766 - .37 * suit_t));
float suit_skin = clamp(1.13 * tide.b + .35 * sheen + .37 * foam - .311, .0, 1.);
float stream = foam * smoothstep(.352, .858, tide.b);
float waterline = clamp(soaked * (.157 + .961 * suit_skin) + .237 * stream, .0, 1.);
float salt = clamp(waterline * .667 + .494 * wet + .337 * stream, .0, 1.);
float matte = 1. - smoothstep(.104, .69, leather);
float outer = arm * smoothstep(.05, .32, uv.x) + leg * smoothstep(-.041, .44, uv.x);
float skirt = leg * smoothstep(.066, .373, y) * (1. - smoothstep(.574, .768, y));
float side = skirt * smoothstep(.661, .863, uv.x);
float side_cut = skirt * tape(uv.x - .727, .026);
float suit_back = body * back * smoothstep(.046, .131, fit.x) * (1. - smoothstep(.155, .21, fit.x));
float trim = tape(dart - .028 - .026 * fit.x, .0027) * suit_back;
float veil = clamp(outer * .74 + guard * .72 + side * .68, .0, 1.);
float suit_edge = side_cut * .81 + trim;
float ribs = uv.y + .066 * sin(y * 16.4);
float suit_r = (sin(177. * y + uv.x * 7.6) + .472 * sin(87. * y + 5. * uv.x));
float suit_zone =
    leg * smoothstep(.37, .649, ribs) * smoothstep(.604, .846, y) * (1. - smoothstep(1.18, 1.391, y));
float plate = clamp(suit_zone + .37 * guard, .0, 1.);
float trim_a = (tape(ribs - .461, .037) + tape(ribs - .534, .016)) * leg * smoothstep(.683, .939, y) *
               (1. - smoothstep(1.112, 1.278, y));
float suit_arm =
    arm * smoothstep(.326, .711, uv.y) * smoothstep(.516, .636, y) * (1. - smoothstep(.814, .929, y));
float sleeve = (1. - smoothstep(.15, .74, uv.y)) * arm;
float ledge = tape(uv.y - .265, .022) * arm * smoothstep(.522, .741, y) * (1. - smoothstep(1.41, 1.719, y));
float hem_c = tape(angle - .089, .009) * arm;
cloth *= mix(vec3(.927, .949, .944), vec3(1., 1.071, 1.122), veil);
cloth *= 1. - .341 * side - .208 * sleeve - .076 * suit_back;
cloth = mix(cloth, vec3(.0057, .0084, .0111) * (.928 + .061 * suit_r), plate);
cloth = mix(cloth, vec3(.061, .085, .089), clamp(.52 * suit_edge + .34 * trim_a + .67 * ledge, .0, 1.));
cloth = mix(cloth, vec3(.264, .285, .292), hem_c * .856);
cloth *= 1. - .268 * salt;
cloth *= 1. - .132 * seam - .106 * forms;
float suit_hinge = UV2.x - .99;
float suit_arch = suit_hinge * 73. + uv.y * 5.91 + 2.17 * sin(4.77 * uv.x + 12.77 * suit_hinge);
float sharp = 1. - smoothstep(.763, 3.5, fwidth(suit_arch));
float rolled = squeeze * sharp;
micro.y += rolled * (.164 * cos(suit_arch) + .064 * cos(suit_arch * 1.89 + .371));
micro.x += rolled * .032 * sin(suit_arch);
micro.y += .046 * suit_r * suit_zone * (1. - smoothstep(.56, 2.88, fwidth(y) * 177.));
float detail = clamp(max(max(guard, suit_arm), matte * .9), .0, 1.);
float pressure = suit_occlusion(placed, leg);
float under = smoothstep(.057, .188, fit.y) * body * suit_moisture.w;
pressure *= 1. - .416 * under;
pressure *= 1. - .454 * arm * smoothstep(1.741, 1.928, y);
float pearl = clamp(max(drop * .84, trickle.a* stream), .0, 1.);
float runoff = clamp(.763 * waterline + .317 * pearl + .067 * wet, .0, 1.);
float vinyl = clamp(leather * .473 + plate * .357 + ferrule + .286 * suit_arm, .0, 1.);
float suit_smooth = clamp(.723 - .138 * vinyl - .161 * runoff - .153 * pearl + .042 * forms + .078 * seam +
                              .133 * (yarn.a - .5),
                          .246, .792);
vec2 map = (2. * yarn.rg - 1.) * (.514 - .207 * salt) * (1. - pearl);
map += (bead.rg - .5) * (1.476 * soaked) + (tide.rg - .5) * .777 * waterline;
map += (trickle.rg - .5) * stream * 1.12;
micro += map;
