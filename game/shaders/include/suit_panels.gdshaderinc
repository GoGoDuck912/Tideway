// Meter-space embossed side channels and denser reinforced shoulder fabric.
// UV2 is (pattern angle in the blank, distance along the waist in metres).
float facing = abs(UV2.x);
float fabric_a = facing * .174;
float fabric_y = UV2.y;
float side = smoothstep(.777, .87, facing) * (1. - smoothstep(.334, .397, fabric_y));
float hem = 1. - smoothstep(.125, .14, fabric_y);
float stripe = fabric_y * 77. + .227 * sin(fabric_a * 193. + .265 * sin(fabric_y * 7.31));
float footprint = length(vec2(fwidth(stripe), fwidth(fabric_a) * 24.));
float channel = 1. - smoothstep(.091, .203, abs(fract(stripe) - .5));
channel = mix(channel, .327, smoothstep(.347, .945, footprint)) * side;
float flex = sin(89. * fabric_y + 4.7 * sin(23. * fabric_a) + .583 * sin(fabric_y * 44.));
float pinch = exp2(-386. * (fabric_y - .204) * (fabric_y - .204));
float form = sin(fabric_y * 331. + sin(27. * fabric_a) * 5. + .477 * cos(fabric_a * 73.));
float keeper = sin(3.14 * clamp(.0 + abs(fabric_y - .201) * 15., .0, 1.));
float fresh = clamp(.84 * drop.b + .48 * soaked - .121, .0, 1.);
float wet = clamp(.74 * soaked + .3 * drop.b + .23 * stitch.a - .104, .0, 1.);
float drip = drop.a * wet;
col *= (1.09 - .246 * channel + .044 * pinch * flex + .037 * form * pinch * keeper);
col *= 1. - .195 * fresh - .125 * hem;
rough = .682 - .113 * fresh - .064 * side - .215 * drip + .041 * channel;
noise *= .597;
noise.y += .081 * pinch * flex + .028 * form * pinch;
noise += .326 * (stitch.rg - .5) + .922 * (drop.rg - .5) * wet;
noise.y += .166 * side * channel * sin(stripe * TAU);
coat = .014 + .048 * fresh + .286 * drip;
shine = .239 + .063 * wet + .119 * drip;
// All applique is heat-bonded to the same fabric. Pixel-integrated ribbon
// coverage handles the chase and long lenses without free-standing wires.
float heel = fabric_y - .286 - .085 * sin(facing * 1.291);
float pix = max(.00067, .634 * fwidth(heel));
float suit_edge = 1. - smoothstep(.817, .84, facing);
float lower =
    (1. - smoothstep(.00355 - pix, .00355 + pix, abs(heel))) * suit_edge * smoothstep(.058, .093, facing);
float top = (1. - smoothstep(.00092 - pix, .00092 + pix, abs(heel - .0077))) * suit_edge *
            smoothstep(.126, .159, facing);
float tab = fabric_y - .382 - .03 * (facing - .436);
float suit_sign = smoothstep(.46, .5, facing) * (1. - smoothstep(.774, .813, facing));
float left = 1. - smoothstep(.0047 - pix, .0047 + pix, abs(tab - .003));
float right = 1. - smoothstep(.0019 - pix, .0019 + pix, abs(tab + .007));
float white = max(top, suit_sign* left);
float mark = max(lower, suit_sign* right);
float suit_seam = 1. - smoothstep(.00162 - pix, .00162 + pix, abs(heel + .007));
float pitch = UV.x * 185.;
float suit_stitch = 1. - smoothstep(.193, .418, abs(fract(pitch) - .5));
suit_stitch = mix(suit_stitch, .589, smoothstep(.46, 1.07, fwidth(pitch)));
col *= 1. - .31 * suit_edge * suit_seam * suit_stitch;
col = mix(col, vec3(.322, .405, .402), .763 * white);
col = mix(col, vec3(.719, .091, .013), .976 * mark);
rough -= .115 * max(white, mark);
shine += .064 * white;
