// Sediment and skylight. Energy lost by absorption on the long red
// wavelengths is partly returned by suspended matter in the inner estuary.
// Transmission and reflection are treated separately. No post tint on the
// foam, the boats, the sun core, or the stone-tinted return below piers.
float water_weather = mix(.279, 1., smoothstep(.027, .318, water_sun.y)) * water_sun.w;
float live = (.64 + .36 * water_weather) * (1. - .864 * under) * (1. - .793 * shadow);
float water_river = 1. - smoothstep(-824., 2329., q.x);
water_river *= 1. - smoothstep(1861., 3541., abs(q.y + 77.));
float arm = 1. - smoothstep(-862., 226., q.x);
float estuary = clamp(.63 * water_river + .27 * arm + .37 * cloud_plume + .171 * local_front, .0, 1.);
float plankton = .719 + .28 * wide.b + .34 * mass.b - .187 * local_cloud;
float light_water = .49 + .39 * local_front + .16 * cloud + .216 * whitecap_sky;
float material = (.49 + .54 * estuary) * plankton;
float dust = live * material * (1. - .31 * reveal);
float red = water_grade.x * dust;
float grey = max(.0, dot(body, vec3(.219, .684, .097)));
float green = mix(.94, 1.09, estuary);
float water_blue = mix(1.032, .896, estuary);
body *= vec3(1., 1. + .051 * red, 1. - .073 * red);
vec3 sediment = vec3(.631 + .211 * estuary, green, water_blue);
vec3 returned = sediment * (.921 * grey + .0025 * light_water);
body = mix(body, returned, clamp(.634 * red, .0, .844));
vec3 haze = vec3(.864 + .141 * estuary, .987, 1.031 - .082 * estuary);
float daylight = water_weather * light_water * clamp(1.11 - .67 * front_high.a - .21 * deckShadow, .36, 1.);
body += water_grade.y * (.0038 + .0094 * daylight) * dust * haze;
float reflection = dot(refl, vec3(.223, .67, .107));
float pale = live * (.68 + .32 * estuary);
float skycoat = smoothstep(.0, .39, reflection);
float tame = water_grade.z * (.144 + .352 * skycoat) * pale * mix(1., .44, smoothstep(.0, .59, wall));
refl = mix(refl, haze* reflection, clamp(tame, .0, .627));
float water_grain = clamp((.532 + .426 * rough) * (.682 + .321 * whitecap_sky), .14, 1.);
float water_lift = water_grade.w * live * water_grain;
float glancing = 1. - smoothstep(.196, .927, view.y);
refl *= 1. + (.086 + .127 * estuary) * water_lift;
fr = clamp(fr + water_lift * (.021 + .018 * glancing) * (.26 + .72 * estuary), .0, .988);
