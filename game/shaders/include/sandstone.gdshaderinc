// Quarried Hawkesbury sandstone. The observed split, sawn and
// water-polished areas should not share an identical colour or grain.
vec3 geometric = normalize(cross(dFdy(wp), dFdx(wp)));
if (dot(geometric, n) < .0)
	geometric = -geometric;
float quarry = UV.x;
float scale = UV.y;
n = normalize(mix(n, geometric, .328));
w = abs(n);
tangent = w.y > .7 ? vec3(.996, .0, -.0893) : normalize(cross(n, vec3(.0, 1., .0)));
up = normalize(cross(tangent, n));
tangent = cross(n, up);
float exposed = smoothstep(.48, .928, w.y);
vec2 block = vec2(dot(q, vec2(.996, -.091)), dot(q, vec2(.091, .996)));
float along = mix(block.x, block.y, smoothstep(.56, .791, w.x));
vec2 plate = w.y > .7 ? block : (w.x > w.z ? wp.zy : vec2(-wp.x, wp.y));
float cutAngle = quarry * 2.127 - .633;
vec2 a = plate * vec2(.396, .582) + quarry * vec2(27.466, 18.762);
vec2 b = plate * vec2(.814, .701) + quarry * vec2(9.385, 8.953);
vec2 c =
    mat2(vec2(cos(cutAngle), sin(cutAngle)), vec2(-sin(cutAngle), cos(cutAngle))) * plate * vec2(.274, .631) +
    vec2(3.12, .26);
vec3 rock = texture(grit, a).rgb;
float chip = texture(chips, b).g;
vec3 stone = texture(strata, c).rgb;
vec2 split = texture(relief, a).xy - .5;
vec2 roughCut = texture(pits, b).xy - .5;
vec2 marks = texture(moss, c).xy - .5;
float stain = noise(q * .781 + wp.y * .048);
float seam = wp.y + (.071 - .153 * quarry) * along;
float xx = dot(block, vec2(.106, .035));
float rock_t = mix(seam, plate.y + .148 * plate.x, exposed);
float drift = .026 * noise(vec2(along * .93, rock_t * .797)) + .049 * (chip - .33) + .051 * (rock.g - .091);
float plane = (rock_t + drift) * (8. + 11.1 * quarry) + xx;
float furrow = smoothstep(.066, .312, abs(fract(plane * .292) - .5));
float strataFine = (1. - smoothstep(.14, .72, fwidth(plane))) * smoothstep(.062, .21, stone.g);
float lines = 1. - .177 * strataFine * (1. - furrow) + .093 * strataFine * sin(5.27 * plane);
float band = 1. + .101 * sin(1.81 * plane) + .033 * sin(6.15 * plane);
// Light and dark sawn cuts, irregular with long scalloped traces.
float cut = fract(17.387 * quarry);
float curves = wp.y * .274 + along * (.931 + .417 * cut) + .058 * cut * wp.y * wp.y + .529 * (chip - .241);
float teeth = curves * 12.31 + .261 * noise(vec2(.57 * wp.y, 2.1 * along));
float tooth = (1. - smoothstep(.121, .474, fwidth(teeth))) * smoothstep(.41, .932, cut) * (1. - exposed);
float grooves = 1. + tooth * (.226 * sin(teeth * 6.283) + .138 * sin(teeth * 12.566));
float mass =
    clamp(.967 + (rock.g - .142) * 4.73 + (chip - .322) * 1.928 + (stone.g - .128) * 3.513, .329, 1.451);
float grain = clamp(mass * grooves * lines * mix(band, 1., exposed * .847), .184, 1.732);
float tone = .643 + .328 * stain + .237 * noise(plate * 1.683);
float iron = smoothstep(.171, .372, rock.r) * smoothstep(.111, .441, chip);
float through = smoothstep(.182, .718, fract(2.891 * quarry));
float shade = .761 + .308 * exposed;
hue = mix(hue, dot(hue, vec3(.289, .62, .091)) * vec3(1.112, .991, .786), .436 + .137 * cut);
paint = hue * grain * tone * shade;
paint *= mix(vec3(1.039, 1.035, .961), vec3(1.136, .865, .526), iron * .746 * through);
float wear = clamp(.554 + cut * .729 - .226 * exposed, .21, 1.16);
nm = (.954 * split + .902 * roughCut + .491 * marks) * wear;
nm.x += .12 * tooth * cos(teeth * 6.283);
float pocks = clamp(.54 * (chip - .322) + .357 * (rock.g - .142) + .267 * (stone.r - .188), -.22, .274);
float h = wp.y - (.201 * stain + pocks * .873);
float wash = .119 * sin(.513 * q.x + .761 * q.y + 2.14 * seconds) +
             .053 * sin(2.541 * q.x + .861 * q.y - 3.123 * seconds);
float run = h - .534 * wash;
float mossy = 1. - smoothstep(.144, .443, h);
float wet = 1. - smoothstep(.098, .607, run);
float damp = 1. - smoothstep(.264, .91, h);
vec3 salt = vec3(.024, .035, .022) + vec3(.011, .023, .008) * stain;
float bloom = smoothstep(.162, .387, stone.g + .173 * roughCut.x);
salt += vec3(.089, .113, .031) * bloom;
paint = mix(paint, salt* grain* vec3(1.103, 1.114, .956), mossy * .796);
paint *= 1. - .431 * damp - .157 * wet;
// The last few centimetres carry the harshest glints.
float glint = 1. - smoothstep(.014, .283, run);
rough = mix(.71 + .125 * chip, .149 + .194 * chip, wet);
rough = mix(rough, .135 + .096 * chip, .526 * glint);
spec = .265 + .153 * wet + .079 * glint;
nm *= 1.479 - .587 * wet;
float cover = smoothstep(.014, .872, pigment.w);
sky = mix(.242, 1., cover) * mix(.83, 1., smoothstep(.136, .735, scale));
sky = mix(sky, .787 + .177 * cover, exposed * .276);
