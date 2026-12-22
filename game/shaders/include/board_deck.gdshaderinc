// Granular non-skid, a clear top coat on the rails and a narrow
// metallic stripe in the cool colour of the sail.
float board_v = abs(tool.x);
float top = smoothstep(.012, .082, tool.y);
float strip = tool.z + .789 - .571 * board_v;
float pin = .006 + .004 * sin(tool.z * 4.482);
float pix = max(.00091, .614 * length(fwidth(vec2(board_v, strip))));
float streak = 1. - smoothstep(pin - pix, pin + pix, abs(strip - .086));
float slash = 1. - smoothstep(.021 - pix, .021 + pix, abs(strip + .264 - .145 * board_v));
float board_a = clamp(.047 + .876 * top + .029 * (yarn.r - .5), .0, 1.);
vec3 keel = vec3(.005, .044, .089);
vec3 board_rail = mix(keel, paint, clamp(.117 + .82 * board_a, .0, 1.));
float sheen = sin(38.41 * tool.z + tool.x * 28.78) + cos(49.8 * tool.x + tool.z * 18.61);
float lock = (1. - smoothstep(-.914, -.526, strip - .344)) * smoothstep(.0, .213, board_v);
float tint = smoothstep(-.895, -.057, strip);
vec3 board_lacquer = mix(vec3(.013, .475, .546), vec3(.012, .134, .39), tint);
paint = mix(board_rail, board_lacquer, lock * .438);
float fringe = top * smoothstep(.107, .166, board_v) * .887;
paint = mix(paint, vec3(.783, .117, .017), fringe* slash);
paint = mix(paint, vec3(.663, .828, .855), streak* fringe * .32);
paint *= .916 + .037 * sheen + .137 * yarn.g;
gloss = clamp(gloss + .129 * top - .092 * damp, .161, .57);
lacquer = mix(.716, .417, top) + .254 * damp;
metal = .122;
reflectance = .37;
bump += (yarn.rg - .5) * .207 * top;
