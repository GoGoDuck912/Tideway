
uniform vec4 water_sun = vec4(.48, .73, -.48, 1.);
uniform float board_blend = 0.;
uniform vec2 pump_motion = vec2(0.);
uniform vec4 turbulence_shape = vec4(.664, .886, .778, .975);
uniform vec4 water_grade = vec4(.565, .682, .647, .931);
uniform vec4 reflection_filter = vec4(.961, .768, .934, 1.03);
uniform vec4 sheltered_wind = vec4(1.135, .931, .794, .845);
uniform vec4 ripple_gain = vec4(.42, 1.217, .966, .873);
uniform sampler2DArray crossing_waves : filter_linear_mipmap, repeat_enable;
uniform float quay_blend = 0.;
uniform vec4 express_pose;
uniform float express_wash = 0.;
uniform vec3 catamaran_pose;
uniform float local_ferry_speed = 0.;
uniform vec4 local_ferry_pose;
uniform float manly_approach = 0.;
uniform float stern_view = 0.;
render_mode cull_disabled, world_vertex_coords, specular_schlick_ggx;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
#include "res://shaders/include/rain_ripples.gdshaderinc"
uniform float clock;
uniform float breeze;
uniform vec2 boat;
uniform vec2 heading;
uniform float throttle;
uniform vec4 ferry;
uniform vec4 white_tender;
uniform vec4 blue_tender;
uniform vec4 passing = vec4(10000., 10000., 0., 1.);
uniform bool active_passage = false;
uniform float cruise = 0.;
uniform bool quay_traffic = false;
uniform vec4 moored_ferry;
uniform vec2 berth_post;
uniform vec2 pier_origin;
uniform vec2 berth_inverse_scale;
uniform float reflection_crop = 1.;
uniform float reflection_aspect = 1.;
uniform sampler2D shoreline_cover : filter_linear_mipmap, repeat_disable;
uniform sampler2D lagoon_map : filter_linear_mipmap, repeat_disable;
#include "res://shaders/include/water_shelf.gdshaderinc"
uniform sampler2D rock_profile : filter_linear_mipmap, repeat_disable;
uniform sampler2D quay_map : filter_linear, repeat_disable;

// Indirection lives in a reserved pocket of this R8 atlas. The 10.67 m
// aprons overlap so a travelling wake never sees the edge of a tile.
float mooring_wash(vec2 p) {
	vec2 tile = (p + vec2(16000., 9600.)) / 64.;
	ivec2 id = ivec2(floor(tile));
	if (id.x < 0 || id.y < 0 || id.x >= 512 || id.y >= 256)
		return 8.;
	id.x *= 2;
	float sx = round(texelFetch(quay_map, id, 0).r * 255.);
	if (sx < .5)
		return 8.;
	float sy = round(texelFetch(quay_map, id + ivec2(1, 0), 0).r * 255.);
	vec2 uv = (vec2(sx - 1., sy) * 128. + 16. + 96. * fract(tile)) / vec2(textureSize(quay_map, 0));
	return 10. * textureLod(quay_map, uv, .0).r - 2.;
}

uniform sampler2D seabed_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D mirror : filter_linear, repeat_disable;
uniform sampler2D blurred_mirror : filter_linear, repeat_disable;
uniform sampler2D waves : filter_linear_mipmap, repeat_enable;
uniform sampler2D distancefield : filter_linear, repeat_disable;
uniform sampler2D wake_texture : filter_linear, repeat_disable;
uniform vec4 wake_transform = vec4(0.);

vec2 wake_uv(vec2 point) {
	return (point - wake_transform.xy) * wake_transform.z + .5;
}

uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 landing;
uniform vec4 impact_frame = vec4(.0, -1., .0, .0);

// Point of pressure moves forward after impact, and outward more
// quickly on the loaded rail. Store the impact frame in world space.
vec3 slam_front(vec2 impact_point, float impact_age) {
	vec2 d = impact_point - landing.xy;
	float side = dot(d, vec2(-impact_frame.y, impact_frame.x));
	float depth = clamp(impact_frame.z * .042, .0, 1.19);
	float rush = (1. - exp(-impact_age * 3.51)) * depth;
	float hull = dot(d, impact_frame.xy) - 1.492 * rush;
	float arms = side * (1. - clamp(.38 * impact_frame.w * sign(side), -.19, .19));
	float lead = hull * (1. - .422 * depth / (1. + .36 * impact_age));
	float dst = length(vec2(arms, lead));
	float pressure = dst - (.676 + 3.41 * impact_age + .201 * rush);
	float weight = .37 + .61 * smoothstep(.024, .604, abs(arms) / max(.102, dst));
	weight *= 1. - .38 * smoothstep(.0, 3., -hull);
	return vec3(pressure, weight, dst);
}

uniform float lift;
uniform float heel;
varying vec3 p;
varying float wake;
varying vec2 slope;
varying vec4 local_climate;
uniform sampler2D current_field : filter_linear, repeat_disable;
varying vec4 local_current;
varying vec4 climate_coords;
varying vec2 shear;
varying vec4 local_swell;
varying vec4 swell_mass;
varying vec2 airs;

uniform vec4 traffic[4];
uniform int vessel_count = 0;
uniform vec4 vessel_bounds[9];
uniform vec4 vessel_extents[9];
uniform vec4 vessel_shapes[9];
uniform vec4 propeller_foam = vec4(.739, 1.062, 1.097, 1.05);
uniform vec4 screw_vortices = vec4(.889, .031, .161, .733);
uniform vec4 vessel_tracks[108];
uniform sampler2D marina_shelter : filter_linear_mipmap, repeat_disable;
uniform sampler2D south_map : filter_linear, repeat_disable;
uniform sampler2D pier_map : filter_linear, repeat_disable;

// Water next to vertical decks stays deep. Suppress beach waves but retain hull wakes.
float quays(vec2 q) {
	return 1. - smoothstep(320., 525., length((q - vec2(-1515., clamp(q.y, 1100., 1830.))) * vec2(1.1, .78)));
}

float shelter(vec2 q) {
	vec2 d = q - vec2(-1578., 1055.);
	vec2 uv = vec2(dot(d, vec2(.95938, .28212)), dot(d, vec2(-.28212, .95938)));
	return (1. - smoothstep(42., 86., abs(uv.x + 26.))) * (1. - smoothstep(86., 115., abs(uv.y)));
}

float breaker(vec2 q, float d, float t) {
	if (d >= 19. || d < .04)
		return 0.;
	vec2 a = q + vec2(.36, -.09) * t;
	float strand = sin(a.x * .217 - a.y * .068 + .26 * t) + .62 * sin(a.x * .09 + a.y * .36 - .39 * t);
	float crossing = cos(a.x * .108 + a.y * .128 + .51 * t) + .54 * sin(a.x * .292 - a.y * .315 + .68 * t);
	float phase = d * .946 + 2.547 * t + strand * 1.31 + dot(q, vec2(.054, .097));
	float second = d * 1.517 + 3.718 * t + 1.44 * crossing + dot(q, vec2(-.197, .052));
	float energy = .24 + .85 * smoothstep(-1.02, 1.36, crossing * .76 - strand * .47);
	float reach = 1. - smoothstep(1.8, 13.1 + 5.46 * energy, d);
	float crest = max(0., .74 * cos(phase) + .41 * cos(second));
	return reach * smoothstep(.04, 1.42, d) * energy * crest * crest;
}

float spray_seed(vec2 v) {
	vec3 r = fract(v.xyx * vec3(.1153, .1187, .1371));
	r += dot(r, r.yzx + 17.71);
	return fract((r.x + r.y) * r.z);
}

float spray_noise(vec2 v) {
	vec2 cell = floor(v);
	vec2 g = smoothstep(vec2(0.), vec2(1.), fract(v));
	return mix(mix(spray_seed(cell), spray_seed(cell + vec2(1, 0)), g.x),
	           mix(spray_seed(cell + vec2(0, 1)), spray_seed(cell + vec2(1, 1)), g.x), g.y);
}

float band(float x) {
	return exp(-x * x);
}

float speedwake(vec2 x, vec2 h, float size) {
	float a = -dot(x, h) / size;
	float b = abs(dot(x, vec2(-h.y, h.x))) / size;
	return smoothstep(.3, 2., a) * (1. - smoothstep(4., 35., a)) *
	       band((b - .34 * a - .35) / (.33 + .055 * a));
}

uniform sampler2DArray swell_frames : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray estuary_frames : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray chop_frames : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray current_frames : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray capillary_frames : filter_linear_mipmap, repeat_enable;
uniform sampler2D fetch_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D wind_front_map : filter_linear, repeat_enable;
uniform sampler2D turbulence_map : filter_linear_mipmap, repeat_enable;

vec3 spectrum_frame(float time, float period, float count) {
	float wave_a = fract(time / period) * count;
	return vec3(floor(wave_a), mod(floor(wave_a) + 1., count), fract(wave_a));
}

vec4 long_swell(vec2 wave_uv, vec3 wave_f, float wave_mip) {
	vec4 wave_a = textureLod(swell_frames, vec3(wave_uv, wave_f.x), wave_mip);
	vec4 wave_b = textureLod(swell_frames, vec3(wave_uv, wave_f.y), wave_mip);
	return (mix(wave_a, wave_b, wave_f.z) * 2. - 1.) * vec4(3.85, 2.14524, 2.14524, 2.57972);
}

vec4 short_chop(vec2 wave_uv, vec3 wave_f, float wave_mip) {
	vec4 wave_a = textureLod(chop_frames, vec3(wave_uv, wave_f.x), wave_mip);
	vec4 wave_b = textureLod(chop_frames, vec3(wave_uv, wave_f.y), wave_mip);
	return (mix(wave_a, wave_b, wave_f.z) * 2. - 1.) * vec4(3.85, 16.95328, 16.95328, 20.38685);
}

vec4 capillary_band(vec2 wave_uv, vec3 wave_f, float wave_mip) {
	vec4 wave_a = textureLod(capillary_frames, vec3(wave_uv, wave_f.x), wave_mip);
	vec4 wave_b = textureLod(capillary_frames, vec3(wave_uv, wave_f.y), wave_mip);
	return (mix(wave_a, wave_b, wave_f.z) * 2. - 1.) * vec4(3.85, 99.2998, 99.2998, 119.411);
}

// Two dimensional advection. The cells shear at different speeds, so even
// the very longest spectral band does not restart with the same wave fronts.
vec2 wave_warp(vec2 pos, float time) {
	vec2 qc = pos + vec2(.189, -.161) * time;
	vec2 dx = vec2(7.2 * sin(qc.y * .032 + qc.x * .011) + 2.6 * cos(qc.x * .052),
	               5.3 * cos(qc.x * .027 - qc.y * .014) + 2.48 * sin(qc.y * .049));
	return qc + dx +
	       vec2(2.55, 2.18) *
	           sin(vec2(.013, .021) * pos.yx + pos * vec2(.031, -.019) + vec2(.074, -.063) * time);
}

vec4 wind_state(vec2 pos, float wave_t) {
	vec4 site = textureLod(fetch_map, (pos + vec2(15714., 9500.)) / vec2(26116., 12552.), 0.);
	vec2 wave_run = pos + vec2(4.08, -1.62) * wave_t;
	vec2 wave_w = vec2(dot(wave_run, vec2(.931, -.365)), dot(wave_run, vec2(.365, .931)));
	float field_wave = textureLod(turbulence_map, wave_w / vec2(834., 676.), 0.).r;
	float ambient = textureLod(turbulence_map, (pos + vec2(2.3, 1.126) * wave_t) / 1123., 0.).g;
	float wave_energy = .39 + 1.19 * smoothstep(.24, .765, .69 * field_wave + .31 * ambient);
	return vec4(.036 + .072 * site.x + .033 * site.w, .013 + .082 * site.y + .019 * site.z, wave_energy,
	            .33 + .47 * site.x + .21 * site.w);
}

mat2 turn() {
	return mat2(vec2(.724, -.69), vec2(.69, .724));
}

// The four bands have different phase speeds. The secondary swell is
// sampled obliquely on a larger scale so a grid does not appear at altitude.
void wave_phase(vec2 pos, float wave_t, out vec4 coords, out vec2 jacobian) {
	// Two area-preserving shears bend the secondary swell where currents cross.
	// Horizontal and vertical changes compose without folding the water plane.
	vec2 drift_flow = pos + vec2(.115, .233) * wave_t;
	vec2 cross_x = drift_flow.yy * vec2(.01973, .04677) + wave_t * vec2(-.0132, .0157);
	drift_flow.x += dot(sin(cross_x), vec2(10.42, 3.216));
	vec2 cross_z = drift_flow.xx * vec2(.02137, .04912) + wave_t * vec2(.011, -.019);
	drift_flow.y += dot(sin(cross_z), vec2(9.72, 2.87));
	coords = vec4(wave_warp(pos, wave_t), drift_flow);
	jacobian = vec2(dot(cos(cross_z), vec2(9.72 * .02137, 2.87 * .04912)),
	                dot(cos(cross_x), vec2(10.42 * .01973, 3.216 * .04677)));
}

// Synthetic rising water from a depth-weighted continuity solve. Allow
// counterflow and the shoulders of the tide to redistribute wave energy.
vec4 sample_current(vec2 q) {
	vec2 uv =
	    clamp((q + vec2(15714., 9500.)) / vec2(26116., 12552.), vec2(.00054, .00064), vec2(.99946, .99936));
	vec4 field = textureLod(current_field, uv, .0);
	field.xy = field.xy * 2. - 1.;
	return field;
}

vec2 refract_current(vec2 q, float t, vec4 reach) {
	float along = 11.93 + 4.93 * sin(q.x * .01196 - q.y * .00913 + t * .0561);
	float bend = 3.74 * sin(q.x * .01814 + q.y * .01345 - t * .069);
	return reach.xy * along + vec2(-reach.y, reach.x) * bend + vec2(-1.94, 2.16) * reach.w;
}

void current_spread(vec4 reach, vec2 drift, inout vec4 weather, inout vec4 phase) {
	float opposing = dot(reach.xy, vec2(-.931, .365));
	weather.x *= clamp(.974 + .31 * reach.z - .185 * opposing - .194 * reach.w, .63, 1.38);
	weather.y *= .922 + .412 * reach.w + .216 * abs(opposing);
	weather.z *= .956 + .246 * reach.z + .126 * abs(opposing);
	phase -= vec4(drift, .67 * drift);
}

// Crossing local seas. Normalised heights and principal slopes for
// two independent directional spectra, activated by separate wave groups.
vec2 current_sector(vec2 q, vec2 bent, float t) {
	vec2 axis = q + .635 * bent + vec2(3.42, -1.23) * t;
	return textureLod(wind_front_map, axis / vec2(8765., 5379.), .0).rg;
}

vec4 wave_packets(vec2 q, vec2 bent, float t, vec4 s, vec2 group, float mip) {
	vec2 uv = (q + .764 * bent + vec2(.194, .053) * t) / 57.43;
	vec3 f = spectrum_frame(t, 14.29, 96.);
	vec4 a = textureLod(current_frames, vec3(uv, f.x), mip);
	vec4 b = textureLod(current_frames, vec3(uv, f.y), mip);
	vec4 trains = (mix(a, b, f.z) * 2. - 1.) * vec4(4.12, 5.27, 4.07, 7.97);
	vec2 v = group * vec2(.0492, .0317) * (.24 + .76 * s.w) * (.68 + .33 * s.z);
	vec2 stream_across = vec2(-.951057, .309017) * trains.y * v.x + vec2(.406737, .913545) * trains.w * v.y;
	float h = dot(trains.xz, v);
	return vec4(h, stream_across, dot(trains.xz, v * vec2(1.18, 1.864)));
}

vec4 wave_field(vec2 pos, float wave_t, vec4 state, float wave_footprint, vec4 coords, vec2 jacobian,
                float direct, vec4 base, vec2 system, out vec4 wave_main) {
	vec2 warped = coords.xy;
	vec2 drift_flow = coords.zw;
	float wave_mip = log2(max(.00001, wave_footprint));
	wave_main = base;
	if (direct > 0.) {
		vec4 wave_x = long_swell(warped / 176.3, spectrum_frame(wave_t, 27.7, 128.), max(0., wave_mip + .35));
		vec4 wave_y = long_swell(turn() * drift_flow / 264.7 + vec2(.27, .73),
		                         spectrum_frame(wave_t * .807 + 10.72, 27.7, 128.), max(0., wave_mip - .24));
		wave_y.yz = transpose(turn()) * wave_y.yz * .66605;
		// The normals are gradients. Pull them back by the transposed Jacobian.
		wave_y.y += wave_y.z * jacobian.x;
		wave_y.z += wave_y.y * jacobian.y;
		vec4 value = (wave_x * state.x + wave_y * state.y) * (.42 + .273 * state.z);
		vec2 stream_turn = warped - pos - vec2(.189, -.161) * wave_t;
		value += wave_packets(pos, stream_turn, wave_t, state, system, max(0., wave_mip + 1.68));
		wave_main = mix(base, value, direct);
	}
	vec2 delta = warped - pos - vec2(.189, -.161) * wave_t;
	vec2 estuary_site = (pos + vec2(-.132, .201) * wave_t + delta * .63) / 71.48;
	vec3 estuary_time = spectrum_frame(wave_t, 16.93, 96.);
	float estuary_step = max(0., wave_mip + 1.248);
	vec4 estuary_a = textureLod(estuary_frames, vec3(estuary_site, estuary_time.x), estuary_step);
	vec4 estuary_b = textureLod(estuary_frames, vec3(estuary_site, estuary_time.y), estuary_step);
	vec4 estuary_bay =
	    (mix(estuary_a, estuary_b, estuary_time.z) * 2. - 1.) * vec4(3.85, 5.331489, 5.331489, 6.411284);
	vec4 estuary_short = estuary_bay * (.020 + .027 * state.w) * (.52 + .48 * state.z);
	vec4 medium = short_chop((warped + pos * .412) / 33.35144, spectrum_frame(wave_t, 10.79, 120.),
	                         max(0., wave_mip + 2.712));
	return wave_main + estuary_short + medium * (.0258 * state.w * state.z);
}

uniform vec4 passing_launch;
uniform vec4 flybridge_pose;
uniform vec4 flybridge_trail[10];
uniform float flybridge_power = 0.;

// Local tangent and radial distance to the ferry's historical positions.
vec3 ferry_wash(vec2 q) {
	vec2 d = q - passing_launch.xy;
	float back = -dot(d, passing_launch.zw);
	if (back < 6. || dot(d, d) > 102400.)
		return vec3(0.);
	float radial = 465. + dot(d, vec2(passing_launch.w, -passing_launch.z));
	float along = 465. * atan(back, radial);
	float across = abs(length(vec2(back, radial)) - 465.);
	float travel = max(0., along - 16.);
	float strip = (across - 3.65 - .156 * travel) / (1.18 + .023 * travel);
	float shoulder = smoothstep(6., 19., along) * (1. - smoothstep(73., 302., along)) * exp(-strip * strip);
	float jet = smoothstep(15., 20., along) * (1. - smoothstep(38., 189., along)) *
	            (1. - smoothstep(2., 6. + .068 * travel, across));
	return vec3(shoulder, jet, travel);
}

uniform int local_vessel_mask = 0;

vec4 vessel_path(vec2 q, int traffic_n, out float nearest) {
	nearest = 1.e7;
	float traffic_x = 0.;
	float traffic_s = 0.;
	vec2 traffic_t = vec2(1., .0);
	int index = traffic_n * 12;
	vec4 traffic_start = vessel_tracks[index];
	for (int traffic_j = 1; traffic_j < 12; traffic_j++) {
		vec4 end = vessel_tracks[index + traffic_j];
		vec2 traffic_edge = end.xy - traffic_start.xy;
		vec2 traffic_delta = q - traffic_start.xy;
		float inv = 1. / max(.024, dot(traffic_edge, traffic_edge));
		float seg = clamp(dot(traffic_delta, traffic_edge) * inv, 0., 1.);
		vec2 traffic_e = traffic_delta - traffic_edge * seg;
		float metric = dot(traffic_e, traffic_e);
		if (metric < nearest) {
			nearest = metric;
			traffic_s = mix(traffic_start.z, end.z, seg);
			traffic_t = traffic_edge * sqrt(inv);
			traffic_x = dot(traffic_e, vec2(-traffic_t.y, traffic_t.x));
		}
		traffic_start = end;
	}
	return vec4(traffic_s, traffic_x, traffic_t);
}

// Height and derivative of the divergent pair. The nearest segment is also
// used to lay out the turbulence, so acceleration and turns leave one trace.
vec2 vessel_crest(float arc, float side, vec4 ship) {
	float rim = abs(side) - 1.2 - .252 * arc;
	if (abs(rim) > 8. + .155 * arc)
		return vec2(0.);
	float gain =
	    ship.w * smoothstep(.32 * ship.x, 1.07 * ship.x, arc) * (1. - smoothstep(.227, .86, arc / ship.z));
	float k = 1. / (.66 + .168 * ship.y + .018 * arc);
	float x = k * rim;
	float a = exp(-x * x);
	float b = exp(-.72 * (x + 2.22) * (x + 2.22));
	return gain * (.047 + .029 * ship.y) * vec2(a - .387 * b, k * (-2. * x * a + .55728 * (x + 2.22) * b));
}

float vessel_lift(vec2 q) {
	float dz = 0.;
	for (int i = 0; i < vessel_count; i++) {
		if ((local_vessel_mask & (1 << i)) == 0)
			continue;
		vec4 bounds = vessel_bounds[i];
		if (any(lessThan(q, bounds.xy)) || any(greaterThan(q, bounds.zw)))
			continue;
		float best;
		vec4 contact = vessel_path(q, i, best);
		dz += vessel_crest(contact.x, contact.y, vessel_extents[i]).x;
	}
	return dz;
}

void vertex() {
	vec2 q = VERTEX.xz;
	float t = clock;
	float s = breeze;
	vec4 state = wind_state(q, t);
	// Low-pass the mesh beyond the point where neighbouring vertices can resolve the waves.
	float mesh = smoothstep(10., 176., distance(q, MODEL_MATRIX[3].xz));
	vec4 surface_phase;
	vec2 derivative;
	wave_phase(q, t, surface_phase, derivative);
	local_current = sample_current(q);
	climate_coords = surface_phase;
	shear = derivative;
	local_climate = state;
	current_spread(local_current, refract_current(q, t, local_current), state, surface_phase);
	vec4 swell_low;
	airs = current_sector(q, surface_phase.xy - q - vec2(.189, -.161) * t, t);
	vec4 spectrum =
	    wave_field(q, t, state, mesh * mesh * 10., surface_phase, derivative, 1., vec4(.0), airs, swell_low);
	local_swell = swell_low;
	vec2 swell_wind = vec2(dot(q, vec2(.931, -.365)), dot(q, vec2(.365, .931)));
	swell_mass =
	    textureLod(turbulence_map, (swell_wind + vec2(3.86, -.21) * t) * vec2(.000231, .000329) + .197, .0);
	vec3 w = vec3(spectrum.yz, spectrum.x);
	float depth = max(
	    0., (textureLod(distancefield, (q + vec2(15714., 9500.)) / vec2(26116., 12552.), 0.).r * 255. - 32.) *
	            .8);
	vec2 ocean_shelf = (q + vec2(15714., 9500.)) / vec2(26116., 12552.);
	if (any(lessThan(ocean_shelf, vec2(0.))) || any(greaterThan(ocean_shelf, vec2(1.))))
		depth = 179.;
	float lee = shelter(q);
	s *= 1. - .52 * lee;
	float lip = .0;
	if (depth < 19. && depth > .04) {
		float bed_break = textureLod(seabed_map, ocean_shelf, 0.).a;
		lip = breaker(q, depth, t) * (1. - max(lee, quays(q))) * (.276 + .867 * bed_break);
	}
	float compress = 1.;

	float fw = .0;
	if (vessel_count == 0 || cruise > 0.) {
		fw = speedwake(q - ferry.xy, ferry.zw, 6.);

		for (int i = 0; i < 4; i++) {
			vec4 v = traffic[i];
			fw += .48 * speedwake(q - v.xy, v.zw, 2.45);
		}
	}
	vec2 offset = q - boat;
	float longitudinal = dot(offset, heading);
	float lateral = dot(offset, vec2(-heading.y, heading.x));
	float jet = speedwake(offset, heading, 1.) * throttle * (1. - smoothstep(2., 6., -longitudinal));
	float bow = band((abs(lateral) - (.53 - .24 * longitudinal)) / .22) * band((longitudinal + .22) / .795) *
	            throttle;
	bow *= 1. - clamp(heel * lateral * 1.8, -.58, .58);
	float age = clamp(t - landing.z, 0., 2.);
	float swellRing = .0;
	if (landing.w > .0 && age < 1.47) {
		vec3 footprint = slam_front(q, age);
		swellRing = band(footprint.x / (.473 + .582 * age)) * landing.w * (1. - smoothstep(.16, 1.46, age)) *
		            footprint.y;
	}
	// A coarse offshore vertex must not stretch local wake foam to 50 m.
	float local = 1. - smoothstep(48., 138., distance(q, MODEL_MATRIX[3].xz));
	fw *= local;
	float mouth = (1. - board_blend) * throttle;
	// The high pressure shoulders were stacking two displaced surfaces
	// on top of the release point. Separate the hollow just abaft the
	// running board from the water kicked up by the bow.
	float jet_trough = .0;
	if (mouth > .001 && abs(longitudinal + 2.39) < 3.28 && abs(lateral) < 2.38) {
		float jet_offset = lateral - pump_motion.y * clamp(-longitudinal - 1.47, .0, 3.) * .074;
		float trench = band((longitudinal + 2.49) * .862) * band(jet_offset * (1.536 + .21 * abs(heel)));
		float jet_shelf = band((longitudinal + 1.613) * 1.253) * band(lateral * 1.829);
		jet_trough = mouth * (.026 + .081 * pump_motion.x) * (.821 * trench + .563 * jet_shelf);
	}
	vec4 limb = shelf_sample(q);
	lip *= 1. - .952 * limb.b;
	VERTEX.y = s * ((1. - .397 * limb.b) * w.z + .23 * lip) + fw * .53 +
	           jet * .155 * (1. - mouth * turbulence_shape.x) + .115 * bow * (1. - mouth * .18) +
	           .17 * swellRing - jet_trough;
	// Divergent crests heave the mesh, even after a change of heading.
	if (wake_transform.w > .0 && dot(offset, offset) < 5500.) {
		vec2 map = wake_uv(q);
		float rail_pressure = textureLod(wake_texture, map, .0).a;
		VERTEX.y += .187 * rail_pressure * (1. - smoothstep(44., 72., length(offset)));
	}
	VERTEX.y += .164 * ferry_wash(q).x;
	if (local_vessel_mask != 0 && local > .001)
		VERTEX.y += local * vessel_lift(q);
	if (flybridge_power > .001 && distance(q, flybridge_pose.xy) < 94.) {
		vec2 flybridge_d = q - flybridge_pose.xy;
		float flybridge_b = -dot(flybridge_d, flybridge_pose.zw);
		float flybridge_s = abs(dot(flybridge_d, vec2(-flybridge_pose.w, flybridge_pose.z)));
		float wave = (flybridge_s - 1.8 - .23 * flybridge_b) / (.83 + .018 * max(0., flybridge_b));
		VERTEX.y += .098 * flybridge_power * exp(-wave * wave) * smoothstep(4., 10., flybridge_b) *
		            (1. - smoothstep(28., 92., flybridge_b));
	}
	wake = fw * (vessel_count > 0 ? .22 : 1.) + .21 * jet + .13 * bow;
	slope = s * w.xy / max(.65, compress);
	p = VERTEX;
}

void fragment() {
	vec2 q = p.xz;
	float t = clock;
	float dist = length(VERTEX);
	vec4 a = texture(waves, q * vec2(.04, .075) + vec2(.047, .012) * t);
	vec4 b = texture(waves, vec2(q.y * .17, -q.x * .09) + vec2(.012, -.049) * t);
	vec4 c = texture(waves, q * .315 + vec2(.042, .023) * t);
	vec2 fine = (a.xy - .5) * .33 + (b.yx - .5) * vec2(-.225, .225) + (c.xy - .5) * .106;
	vec2 shoreuv = (q + vec2(15714., 9500.)) / vec2(26116., 12552.);
	float dep = max(0., (texture(distancefield, shoreuv).x * 255. - 32.) * .8);
	vec2 ocean_edge = min(shoreuv, 1. - shoreuv);
	float ocean_out = 1. - smoothstep(-.0009, .000009, min(ocean_edge.x, ocean_edge.y));
	dep = mix(dep, 179., ocean_out);
	// Survey-derived water column. The original navigation shoreline still
	// bounds the mesh and the player. The new chart controls the optics.
	vec4 bed_shelf = texture(seabed_map, shoreuv);
	float bed_column = mix(25. * bed_shelf.r * bed_shelf.r, 25., ocean_out);
	float broken = bed_shelf.a;
	float shoal = (1. - smoothstep(3.9, 10.5, bed_column)) * (1. - ocean_out);
	float shore = (1. - smoothstep(1., 28., dep)) * (.231 + .769 * shoal);
	float lee = shelter(q);
	float wall = quays(q);
	float under = 0.;
	vec2 basin_uv = (q - vec2(-1720., 900.)) / vec2(240., 270.);
	if (all(greaterThan(basin_uv, vec2(0.))) && all(lessThan(basin_uv, vec2(1.)))) {
		float clearance = texture(pier_map, basin_uv).r * 255.;
		under = (1. - smoothstep(1., 14., clearance)) * smoothstep(.1, .99, clearance);
	}
	vec2 localuv = (q - vec2(-1580., 1210.)) / vec2(420., 680.);
	vec2 cover = (q + vec2(2064., 964.) + .213 * (a.xy - .5) + .196 * (c.yx - .5)) / 3072.;
	float anchor = texture(marina_shelter, cover).r;
	float sill = mooring_wash(q);
	float quay_post = 1. - smoothstep(.08, 3.61, sill);
	float quay_shadow = 1. - smoothstep(-.237, 1.664, sill + .211 * (a.y - .515) + .081 * (c.x - .5));
	under = max(under, .551 * quay_post + .231 * quay_shadow);
	anchor = max(anchor, .793 * quay_shadow);
	wall = max(wall, .742 * (1. - smoothstep(.093, 5.337, sill)));
	float deckShadow = 0.;
	float rebounded = 0.;
	if (all(greaterThan(localuv, vec2(0.))) && all(lessThan(localuv, vec2(1.)))) {
		float gap = texture(south_map, localuv).r * 255.;
		float patch_band = smoothstep(.4, 2., gap) * (1. - smoothstep(3., 13., gap));
		float patch_chop = sin(gap * 1.46 + t * 3.8 + b.r * 3.1);
		// Short glancing returns with gaps. Flat water between tied pontoons.
		vec4 berth_patch =
		    textureLod(turbulence_map, (q + vec2(.38, -.06) * t + .571 * (b.xy - .5)) * vec2(.067, .117), .0);
		float exposed = smoothstep(.477, .734, berth_patch.r * .578 + berth_patch.a * .327 + .211 * b.z);
		float stain = smoothstep(.534, .843, a.w * .27 + b.w * .34 + .285 * c.z + .229 * patch_chop);
		rebounded = patch_band * exposed * stain * (.32 + .41 * berth_patch.b) * (1. - .929 * anchor);
		fine += patch_band * vec2(patch_chop, .42 * cos(gap + t * 4.)) * .067;
		under = max(under, 1. - smoothstep(0., 13., gap));
		vec2 reflection_offset = q - vec2(-1540.2, 1491.6);
		float reflection_across = dot(reflection_offset, vec2(-.20024, .97975));
		deckShadow = 1. - smoothstep(6.9, 11.1, abs(reflection_across));
	}
	fine *= 1. - lee * .49;
	vec4 tide = shelf_sample(q);
	float wash = 0.;
	if (dep < 11.) {
		vec2 estuary_wind = q + 1.35 * (a.xy - .5) + .53 * (b.xy - .5);
		vec4 estuary_reach = textureLod(turbulence_map, (estuary_wind + t * vec2(.36, -.13)) / 117.34, 0.);
		float estuary_group = smoothstep(.27, .738, estuary_reach.y * .54 + estuary_reach.z * .46);
		float collapse = breaker(q, dep + .52, t - .39);
		float flow = 1.1 + 2.36 * estuary_group + 1.79 * collapse;
		wash = (1. - smoothstep(.03, flow, dep + 1.82 * (b.w - .48))) * (.15 + .88 * estuary_group);
		wash += collapse * .38;
		wash *= (.21 + .916 * broken) * (1. - .942 * tide.b);
	}
	vec2 off = q - boat;
	float range = length(off);
	float trail = 0.;
	float braid = 0.;
	float behind = -dot(off, heading);
	vec2 wash_ridge = vec2(0.);
	float silk = 0.;
	float trail_gas = 0.;
	if (wake_transform.w > .0 && range < 238.) {
		// Fine sheet edges live in water coordinates. The same wide sweep is
		// used for both the air in the water and the displaced surface.
		vec2 pull = (a.rg - .5) * .126 + (b.gr - .5) * .088;
		vec2 surface = wake_uv(q + pull);
		vec4 trail_contact = textureLod(wake_texture, surface, .0);
		trail = trail_contact.r;
		braid = trail_contact.g;
		silk = trail_contact.b;
		trail_gas = max(.81 * trail, .58 * silk + .36 * braid);
		if (trail_contact.a > .002) {
			vec2 trail_px = vec2(1. / 1216., .0);
			float gx = textureLod(wake_texture, surface + trail_px, .0).a -
			           textureLod(wake_texture, surface - trail_px, .0).a;
			float gz = textureLod(wake_texture, surface + trail_px.yx, .0).a -
			           textureLod(wake_texture, surface - trail_px.yx, .0).a;
			wash_ridge = -vec2(gx, gz) * 1.46;
			wash_ridge *= 1. - smoothstep(41., 105., range);
		}
	}
	float age = clamp(t - landing.z, 0., 2.);
	float splash = .0;
	if (landing.w > .0 && age < 1.996) {
		vec3 impact_anchor = slam_front(q, age);
		float impact_burst = (a.w - .5) * 1.72 + (b.z - .5) * .846 + (c.w - .5) * .261;
		float impact_rim = impact_anchor.x + impact_burst * (.38 + .552 * age);
		float impact_lace = smoothstep(.147, .653, .38 * a.b + .367 * b.a + .267 * c.b);
		float impact_fold = band(impact_rim / (.422 + .924 * age));
		float basin = band(impact_anchor.z / (.795 + 2.436 * age));
		float impact_mass = (.39 + .772 * impact_lace) * impact_anchor.y * impact_fold;
		splash = landing.w * (1. - smoothstep(.016, 1.976, age)) *
		         (impact_mass + basin * (.563 + .47 * impact_lace));
	}
	float f = a.w * .49 + b.z * .35 + c.w * .23;
	float foam =
	    clamp((wash * .82 * (1. - .96 * max(wall, lee)) + wake * .93) * smoothstep(.21, .93, f) * 1.4 +
	              smoothstep(.87, 1.2, f) * (wake + .14 * shore * (1. - wall)),
	          0., 1.);
	float bubbles = texture(waves, q * .65 + fine * .42 + vec2(.056, -.048) * t).z;
	float froth = smoothstep(.33, .67, f + .28 * (bubbles - .5));
	// Interpolating shore foam from coarse triangle corners drew white spikes
	// tens of metres into deep water. Evaluate both crests at the current pixel.
	float beach_line = .0;
	if (dep < 19.) {
		float beach_lip = breaker(q, dep, t);
		float beach_edge = breaker(q, dep + b.w, t);
		float beach_group = textureLod(turbulence_map, (q + vec2(.123, .201) * t) / vec2(130., 75.), 1.3).b;
		float release = 1. - smoothstep(6., 16., dep);
		beach_line = (beach_lip * .49 + beach_edge * .65) * (1. - max(wall, lee)) * release;
		beach_line *= (.68 + .46 * smoothstep(.17, .71, beach_group)) * (.193 + .997 * broken);
	}
	beach_line *= 1. - .976 * tide.b;
#include "res://shaders/include/rock_apron.gdshaderinc"
	foam = clamp(foam + froth * (beach_line + .32 * wake), 0., 1.);
	float frothDensity = texture(waves, q * .212 + vec2(.089, -.124) * t + .11 * fine).w;
	foam *= mix(.42, 1., smoothstep(.24, .71, .61 * frothDensity + .39 * bubbles));
	foam *= .93;
	foam = max(foam, inlet);
	if (tide.b > .054) {
		float shelf_curl = 1. - smoothstep(.0, .049, abs(p.y + 1.69 - 2.956 * tide.r));
		foam = max(foam, tide.b * shelf_curl * .267 * max(.0, froth - .084) * smoothstep(.26, .61, bubbles));
	}
	// Little discontinuous lines of reflected chop around a floating
	// pontoon, without running a shallow-water breaker down its sides.
	if (sill < 4.165) {
		float quay_pulse = .5 + .5 * sin(t * 2.213 - sill * 4.1 + 2.45 * a.w + 1.268 * b.g);
		float quay_phase = sill + .19 * (a.r + b.g - 1.) - .115 * quay_pulse;
		float quay_seam = band((quay_phase - .081) / .292);
		float quay_spill = band((quay_phase - .627) / .784);
		float tear = smoothstep(.325, .722, .536 * bubbles + .294 * a.b + .173 * c.w);
		float daub = (.151 + .731 * tear) * (.22 + .77 * frothDensity);
		float quay_curl = (.576 * quay_seam + .376 * quay_spill * quay_pulse) * daub;
		foam = max(foam, quay_curl);
		rebounded = max(rebounded, .603 * quay_spill * quay_pulse * daub);
	}
	// Local foam is advected with the water. The propulsion streak follows
	// the hull. Behind the spray it breaks up instead of scrolling with the craft.
	float water_light = 0.;
	float jet_shadow = .0;
	vec2 foam_normal = vec2(0.);
	float agitate = max(max(trail, braid), max(silk, splash));
	float wash_across = dot(off, vec2(-heading.y, heading.x));
	vec2 wash_pixel = vec2(length(dFdx(q)), length(dFdy(q)));
	float wash_mip = max(0., log2(max(.0001, min(wash_pixel.x, wash_pixel.y) * 364.)));
	if (agitate > .003 || (range < 6.4 && throttle > .003) || (wash > .13 && dist < 68.)) {
		vec2 wash_pocket = (a.xy + b.yx - 1.) * .206 + (c.xy - .5) * .087;
		vec2 chart = q + vec2(.196, -.133) * t + wash_pocket;
		vec4 lace = textureLod(foam_noise, chart / 5.864, wash_mip);
		vec4 detail = textureLod(foam_noise, (turn() * chart - vec2(.056, .072) * t) / 1.94, wash_mip + 1.42);
		float pock = clamp(.58 * lace.r + .41 * detail.g + .16 * b.w, 0., 1.);
		float cells135v = smoothstep(.098, .493, pock);
		foam_normal = (lace.ba - .5) * .63 + (detail.ba - .5) * .31;
		float prop = band((wash_across + .103 * heel + .082 * (a.y - .5)) / (.145 + .092 * max(behind, 0.))) *
		             smoothstep(.92, 1.67, behind) * (1. - smoothstep(2.36, 5.33, behind)) * throttle *
		             (1. - board_blend);
		prop *= 1. - smoothstep(3.14, 5.14, range);
		float rear = behind + .44;
		float wash_hull = mix(.525, .321, board_blend);
		float wash_ribbon =
		    abs(wash_across + .124 * heel) - wash_hull - max(-.24, rear) * .213 + wash_pocket.y * .47;
		float sides = band(wash_ribbon / (.137 + .038 * max(0., rear))) * smoothstep(-.62, .27, rear) *
		              (1. - smoothstep(1.51, 3.31, rear)) * throttle;
		float ice = smoothstep(.114, .475, (.39 * lace.g + .28 * c.z + .351 * detail.r));
		// Air below a collapsing sheet stays in the green-blue column.
		// Break the white periphery into islands before it can form a solid rail.
		float torn = smoothstep(.31, .74, .29 * a.w + .22 * b.z + .237 * c.w + .25 * lace.g + .12 * detail.r);
		float trail_lace = smoothstep(.24, .68, .43 * lace.r + .23 * detail.g + .34 * froth);
		float ledge = braid * (.155 + .47 * cells135v + .33 * ice) * (.48 + .671 * torn) +
		              silk * (.056 + .393 * trail_lace);
		float wash_track = trail * (.062 + .271 * cells135v + .166 * ice + .317 * trail_lace + .206 * torn);
		float spray = prop * (.72 + .4 * ice) +
		              sides * (.41 + .59 * ice) * clamp(1. + heel * wash_across * 1.25, .24, 1.43);
		float wash_dot = splash * (.18 + .95 * cells135v + .22 * froth);
		float total = max(wash_dot, max(ledge, wash_track) + .67 * spray) * (1. - .29 * board_blend);
		if (board_blend < .5 && range < 23. && agitate + throttle > .001) {
			float jet_far = 1. - smoothstep(7.63, 22.4, range);
			float local_jet = pump_motion.x;
			float steer = pump_motion.y * clamp(behind - 1.381, .0, 4.1) * .087;
			float at = max(.0, behind - 1.525);
			float needle = (wash_across - steer + .093 * (c.g - .5)) / (.127 + .056 * min(4.3, at));
			float jet_patch =
			    clamp(.376 * a.a + .167 * b.g + .342 * c.b + .309 * lace.r + .084 * detail.g, .0, 1.);
			float tap = smoothstep(.316, .63, jet_patch);
			float upset = smoothstep(.146, .716, lace.r * .637 + .457 * detail.g + .14 * ice);
			float jet_open = smoothstep(.285, .752, .364 * ice + .327 * upset + .317 * tap);
			// Dark moving pockets between boiling water and the first broken
			// crest. The jet follows the steering axis, even on countersteer.
			float leg =
			    band(needle) * smoothstep(1.324, 1.846, behind) * (1. - smoothstep(2.63, 4.92, behind));
			float flame = leg * (.544 + .514 * jet_open) * throttle * (.197 + .803 * local_jet);
			float jet_air = mix(.242 + .425 * jet_open, 1.183, tap * turbulence_shape.z);
			float jet_lift = .179 + .72 * jet_open + .262 * upset;
			float jet_braid = (.537 * ledge + .671 * wash_track) * (.39 + .782 * tap);
			float jet_stem = sides * (.369 + .631 * ice) * clamp(1. + heel * wash_across * 1.37, .224, 1.54);
			float jet_side = ledge * clamp(.23 + jet_lift * .91, .184, 1.21) + .57 * jet_stem * jet_air;
			float jet_middle = max(wash_track * (.431 + .73 * jet_air), flame * .739);
			float boil = max(max(jet_side, jet_middle), .616 * jet_braid);
			float hood = 1. - smoothstep(.434, 1.87, abs(wash_across) + 1.51 * max(.0, behind - 1.626));
			float jet_release = throttle * hood * smoothstep(.0, .361, behind);
			float jet_inlet = smoothstep(.0, .093, agitate + throttle);
			float jet_clearance = (.146 + .398 * local_jet) * jet_release;
			float aerated = boil * (1. - jet_clearance) * turbulence_shape.w;
			float jet_fade = jet_far * turbulence_shape.y * jet_inlet;
			total = mix(total, max(wash_dot, aerated), jet_fade);
			jet_shadow = jet_fade * (1. - min(1., wash_dot)) * (.526 * (1. - jet_open) + .31 * jet_clearance);
			foam_normal *= 1. + jet_fade * (.326 + .47 * upset);
			ledge *= 1. - jet_fade * (1. - .81 * jet_open);
			wash_track *= 1. - jet_fade * (1. - .79 * jet_open);
			spray = mix(spray, (.463 * flame + .681 * jet_stem * jet_air), jet_fade);
			trail_gas *= 1. - .521 * jet_shadow;
		}
		foam = max(foam, min(.985, total));
		foam = max(foam, wash * (1. - max(wall, lee)) * (.09 + .77 * ice));
		water_light = (1. - .53 * board_blend) *
		              (.423 * wash_track + .524 * ledge + .426 * spray + .504 * wash_dot) *
		              (.63 + .67 * detail.g);
	}

#ifndef MANLY_FREE
	if (local_ferry_speed > .5) {
		float ferry_channel = 1. - smoothstep(95., 285., length(q - vec2(6321.807, -6253.464)));
		float driven = max(throttle, max(trail, splash));
		foam *= 1. - .85 * ferry_channel * (1. - clamp(driven * 1.74, .0, 1.));
	}

#else

#endif
	// Long wakes from moving harbour traffic. The centroid, V fronts and
	// bright turbulent core follow the actual world path left by each boat.
	float churn = 0.;
	float waterline = .0;
	float interlace = .0;
	float trough = .0;
	float plume = 0.;
	vec2 tangent = vec2(.0);
	float glass = 0.;
	vec2 swell_waves = vec2(.0);

#ifndef QUIET_WATER
	int visible = local_vessel_mask == 0 && distance(q, MODEL_MATRIX[3].xz) < 120. ? 0 : vessel_count;
	for (int traffic_n = 0; traffic_n < visible; traffic_n++) {
		vec4 box = vessel_bounds[traffic_n];
		if (any(lessThan(q, box.xy)) || any(greaterThan(q, box.zw)))
			continue;
		vec4 traffic_hull = vessel_extents[traffic_n];
		float nearest;
		vec4 swell_cross = vessel_path(q, traffic_n, nearest);
		float traffic_s = swell_cross.x;
		float traffic_x = swell_cross.y;
		vec2 traffic_t = swell_cross.zw;
		float swell_slope = vessel_crest(traffic_s, traffic_x, traffic_hull).y;
		swell_waves += swell_slope * (sign(traffic_x) * vec2(-traffic_t.y, traffic_t.x) - .252 * traffic_t);
		// Shape the spray rail around the actual waterline. On a displacement
		// hull both shoulders start together. The rivercat pierces with two stems.
		vec4 fit = vessel_shapes[traffic_n];
		float twin = fit.x;
		float keel = fit.y;
		float flared = fit.z;
		float pace = fit.w;
		float L = traffic_hull.x;
		float B = traffic_hull.y;
		float em = traffic_hull.w;
		float ut = clamp(pace / 6.3, .01, 1.);
		float hull_fr = pace * inversesqrt(19.62 * L);
		int slot = traffic_n * 12;
		vec2 rail_aft = vec2(vessel_tracks[slot].w, vessel_tracks[slot + 1].w);
		vec2 rail_off = q - vessel_tracks[slot].xy;
		float rail_along = dot(rail_off, rail_aft);
		vec2 rail_out = vec2(-rail_aft.y, rail_aft.x);
		float rail_side = dot(rail_off, rail_out);
		float high = rail_along + L;
		float traffic_arc = max(traffic_s - L * .906, .0);
		float hull_age = traffic_arc / max(.963, pace);
		bool local_bow = high > -2.21 && high < 3. * L && abs(rail_side) < 3.68 * B + 3.34 + .391 * L;
		float norm = traffic_s / max(1., traffic_hull.z);
		float bow_burn = em * smoothstep(.801 * L, 1.041 * L, traffic_s) * (1. - smoothstep(.29, .989, norm));
		bool bow_trail = bow_burn > .00007 && abs(traffic_x) < B * 3.491 + .493 * traffic_arc + 8.;
		if (!local_bow && !bow_trail)
			continue;
		// Water and ambient ripples are in world metres. Acute angles fall
		// back to the low frequencies without a disappearing line under the hull.
		vec2 advected = q + vec2(.198, -.083) * t + .574 * (a.xy - .5) + .314 * (b.yx - .5);
		float print = max(.0, wash_mip - 4.13);
		vec4 sea = textureLod(turbulence_map, advected * vec2(.0277, .041), print);
		vec4 hull_fine = textureLod(foam_noise, turn() * advected / 10.74, max(.0, wash_mip - 1.13));
		float hull_broken =
		    smoothstep(.21, .693, .26 * a.w + .25 * b.z + .201 * frothDensity + .161 * bubbles + .172 * c.z);
		float hull_cloud = smoothstep(.164, .83, .617 * sea.g + .18 * a.w + .203 * sea.b);
		float hull_lace =
		    smoothstep(.082, .617, .409 * hull_fine.g + .264 * hull_fine.b + .236 * b.w + .221 * c.z);
		float fray = .47 * (sea.g - .5) + .328 * (b.x - .5) + .38 * (a.g - .5) + .46 * (sea.a - .5);
		float tip = mix(.0, .87, flared) + mix(.18, .713, twin);
		float hull_u = high - tip;
		float len = 2. * L - 1.4 * tip;
		float hull_r = clamp(hull_u / len, .0, 1.);
		float aftCut = 1. - smoothstep(.886, 1.041, hull_r) * mix(.19, .0, flared);
		float hull_y = 1. - abs(2. * hull_r - 1.);
		float manlyWidth = 1. - pow(1. - hull_y, 3.006);
		float hull_v = clamp((hull_u + .15 * B) / (.54 * L), .0, 1.);
		float rounded = 1. - (1. - hull_v) * (1. - hull_v);
		float hull_breadth = mix(rounded * aftCut, manlyWidth, flared) * mix(.918, .932, flared);
		hull_breadth = mix(hull_breadth, .872 + .062 * hull_v, twin);
		float onset = smoothstep(-.561, .263 + flared * .708, hull_u);
		float final = 1. - smoothstep(len - .04 * L, len + .084 * L, hull_u);
		float approach = 1. - smoothstep(2.06 * L, 2.727 * L, high);
		float absolute = abs(rail_side);
		float hull_d = absolute - hull_breadth * B;
		if (local_bow) {
			float dye = em * onset * approach;
			float edge = mix(1., smoothstep(.231 * B, .669 * B, absolute), twin);
			float footprint = onset * final * (1. - smoothstep(-.198, .393 + .115 * B, hull_d)) * edge;
			float hull_second = onset * final * (1. - smoothstep(.0, .526 + .417 * B, hull_d)) * edge;
			waterline = max(waterline, footprint * .79 + hull_second * .195);
			// Build a compact, wind-torn contact ribbon and a separated bow wave.
			float knuckle = hull_u / (L * .29);
			float crestGain = 1. - smoothstep(.172, .981, knuckle);
			float spill = mix(.251, .076, flared) * max(.0, hull_u);
			float spurt = (.184 + .189 * ut) * sin(1.33 * high + 2.477 * t + 4.13 * fray);
			float hull_spread = (.16 + .228 * ut) * (.47 + 1.31 * crestGain);
			float hull_travel =
			    fray * (.38 + .086 * B + .021 * high) + .476 * spurt + (.124 + .17 * ut) * (b.z - .5);
			float hull_dx = hull_d + hull_travel;
			float hull_e = .671 + .239 * hull_cloud + .353 * hull_lace;
			float chine = band((hull_dx - .133) / (.184 + .06 * B + .105 * ut + .119 * crestGain));
			float width = (.247 + .081 * B + .016 * hull_u);
			float shoulder = band((hull_dx - .121 - spill * .683) / width);
			float bowWave = band((absolute - B * mix(.21, .81, twin) -
			                      max(.0, hull_u) * (.28 + .25 * hull_fr) + hull_travel * 1.23) /
			                     (.269 + .116 * B + .024 * max(.0, hull_u)));
			bowWave *= smoothstep(.09 * L, .51 * L, high) * (1. - smoothstep(1.071 * L, 2.41 * L, high));
			// Only one bow for the double-ender and the yacht. Turbulence on
			// the inside of paired demi-hulls closes slowly aft of the transom.
			float fork = band((hull_dx + .19 * B + .154 * hull_u) / (.229 + .047 * B)) * twin *
			             (1. - smoothstep(.132, .78, hull_r));
			float front = band((hull_dx - .236 - .796 * hull_spread) / (.394 + .027 * B + .125 * crestGain)) *
			              crestGain;
			float finalGain = onset * (1. - smoothstep(.753, 1.026, hull_r));
			float flareOff = mix(1., 1. - smoothstep(.139, .744, hull_r), flared);
			float ribbon = finalGain * (.729 * chine + .443 * shoulder * flareOff + .246 * fork);
			float white = dye * hull_e * (.321 + hull_broken * .751) * (.814 + .359 * hull_lace);
			float crush =
			    ribbon * (.433 + .51 * crestGain + .418 * hull_lace) + front * 1.233 + bowWave * .227;
			float hull_surface = white * crush * (1.16 - keel * .386);
			float shield = dye * (.82 * chine + .251 * bowWave + .55 * shoulder + .29 * front) *
			               (.532 + hull_cloud * .637);
			float hull_sway = sin(high * 1.356 - .611 * absolute + spurt + t * .488);
			swell_waves += rail_out * sign(rail_side) * dye *
			               (.21 * shoulder * (hull_dx - .22 - spill * .671) / width +
			                .149 * bowWave * hull_sway + .155 * front);
			interlace = max(interlace, .291 * dye * bowWave * (.39 + .71 * hull_broken));
			foam = max(foam, min(.986, hull_surface));
			plume = max(plume, min(.821, .684 * hull_surface));
			churn = max(churn, min(.867, shield));
		}
		float hull_base = bow_burn;
		if (bow_trail) {
#include "res://shaders/include/propeller_wash.gdshaderinc"
		}
	}
#endif
	foam = max(foam, clamp(plume, .0, .984));
	float scale = clamp(breeze * .76 + .23, .4, 1.4);
	float fade = smoothstep(10., 145., dist);
	fine *= 1. - .36 * fade;
	vec2 grad = slope * (1. - .76 * smoothstep(36., 185., dist)) + fine * scale * (1. + foam);
	float dusk_air = smoothstep(7., 65., CAMERA_POSITION_WORLD.y);
	vec2 dusk_g = texture(waves, q * .025 + vec2(.028, -.017) * t).xy - .5;
	grad += dusk_air * (dusk_g * .26 + fine * .86);
	vec2 jet_shift = vec2(0.);

	float wash_strength = 0.;

#ifndef MANLY_FREE
	if (flybridge_power > .001 && distance(q, flybridge_pose.xy) < 100.) {
		vec2 rel = q - flybridge_pose.xy;
		float flybridge_aft = -dot(rel, flybridge_pose.zw);
		float flybridge_wide =
		    abs(dot(rel, vec2(-flybridge_pose.w, flybridge_pose.z))) + 1.4 * (a.y - .5) + .73 * (c.z - .5);
		float flybridge_chine =
		    (flybridge_wide - 1.8 - .23 * flybridge_aft) / (.83 + .018 * max(0., flybridge_aft));
		float swell = exp(-flybridge_chine * flybridge_chine) * smoothstep(4., 10., flybridge_aft) *
		              (1. - smoothstep(28., 92., flybridge_aft));
		// Project onto the recent stern track. Interpolate distance, speed and age.
		vec2 stern_warped = q + 1.6 * (a.xy - .5) + .92 * (c.xy - .5);
		float stern_best = 1e5;
		vec3 stern_sample = vec3(0.);
		for (int stern_k = 0; stern_k < 9; stern_k++) {
			vec4 stern_p = flybridge_trail[stern_k], stern_e = flybridge_trail[stern_k + 1];
			vec2 stern_seg = stern_e.xy - stern_p.xy;
			float stern_u = clamp(
			    dot(stern_warped - stern_p.xy, stern_seg) / max(dot(stern_seg, stern_seg), .0001), 0., 1.);
			vec2 err = stern_warped - stern_p.xy - stern_seg * stern_u;
			float sq = dot(err, err);
			if (sq < stern_best) {
				stern_best = sq;
				stern_sample = vec3(mix(stern_p.zw, stern_e.zw, stern_u), float(stern_k) + stern_u);
			}
		}
		float stern_age = stern_sample.z;
		float stern_beam = 1.7 + .084 * stern_sample.x;
		float stern_mix = smoothstep(.22, .74, .41 * bubbles + .36 * frothDensity + .23 * b.z);
		float stern_jet = (1. - smoothstep(.22, 1.28, sqrt(stern_best) / stern_beam)) *
		                  (1. - smoothstep(1., 9., stern_age));
		float sheet = stern_jet * (.16 + 1.13 * stern_mix * stern_mix) * min(1., 1.86 * stern_sample.y);
		float stern_crest = swell * flybridge_power * (.04 + .49 * stern_mix * stern_mix);
		wash_strength = max(sheet, stern_crest);
		grad += (a.xy - .5) * (.32 * wash_strength);
		foam = max(foam, wash_strength);
	}
	if (abs(q.x - passing_launch.x) < 335. && abs(q.y - passing_launch.y) < 335.) {
		// The pair of peaks still uses the physical 465 m circular route.
		// At altitude, a widening jet of bubbles lives longer than either peak.
		vec2 vessel_delta = q - passing_launch.xy;
		float astern = -dot(vessel_delta, passing_launch.zw);
		float vessel_radial = 465. + dot(vessel_delta, vec2(passing_launch.w, -passing_launch.z));
		float vessel_aft = max(0., 465. * atan(astern, vessel_radial) - 14.);
		float vessel_breadth = length(vec2(astern, vessel_radial)) - 465.;
		vec2 swirl = q + 1.6 * (a.xy - .5) - vec2(.136, -.154) * t;
		vec4 vessel_grain = textureLod(turbulence_map, swirl / vec2(56., 49.),
		                               max(.0, log2(.001 + min(wash_pixel.x, wash_pixel.y) * 8.9)));
		float vessel_offset = (vessel_grain.r - .5) * (.94 + .034 * vessel_aft) + .74 * (a.g - .5);
		float vessel_x = abs(vessel_breadth + vessel_offset);
		float swash = band((vessel_x - 3.61 - .156 * vessel_aft) / (1.05 + .025 * vessel_aft));
		float exhaust = band((vessel_x - 2.56 - .015 * vessel_aft) / (1.4 + .038 * vessel_aft));
		float vessel_shoulder = band((vessel_x - 3.64 - .066 * vessel_aft) / (1.3 + .014 * vessel_aft));
		float vessel_grit =
		    smoothstep(.285, .774, .27 * bubbles + .22 * frothDensity + .36 * vessel_grain.g + .15 * c.z);
		float stem = smoothstep(5., 17., astern) * (1. - smoothstep(79., 277., vessel_aft));
		float vessel_j = exhaust * smoothstep(13.8, 20., astern) * (1. - smoothstep(9., 197., vessel_aft));
		float crossing_white = stem * (.11 * swash + .39 * vessel_shoulder) + .943 * vessel_j;
		crossing_white *= .143 + .74 * vessel_grit + .28 * abs(a.r - b.y);
		wash_strength = max(wash_strength, crossing_white * .693);
		foam = max(foam, crossing_white);
		glass = max(glass, swash * stem * (.67 + .32 * vessel_grit));
		churn = max(churn, .57 * vessel_j + .13 * vessel_shoulder * stem);
		grad += (swash * stem * .137 + crossing_white * .39) * (b.xy - .5);
	}

#else

#endif

#ifndef MANLY_FREE
	vec2 cove_quay =
	    mat2(vec2(.9393727128, -.3428978075), vec2(.3428978075, .9393727128)) * (q - vec2(6345.81, -6319.22));
	float cove_sheltered = 1. - smoothstep(95., 264., length(cove_quay));
	if (cove_sheltered > .0) {
		float cove_shade = 1. - smoothstep(3., 64., abs(cove_quay.x - 16.));
		float cove_gate = 1. - smoothstep(40., 106., abs(cove_quay.y - 28.));
		float cove_u = cove_sheltered * cove_gate * cove_shade;
		// Small short-crested wind waves and a counter-propagating reflection from the wall.
		vec2 incident = normalize(vec2(.72, .41));
		float cove_phase = dot(cove_quay, incident) * 4.48 - t * 6.63 + a.y * .65;
		float cove_back =
		    dot(cove_quay - vec2(15., 0.), incident * vec2(-1., 1.)) * 4.48 - t * 6.63 + b.y * .74;
		vec2 cove_detail = incident * cos(cove_phase) + incident * vec2(-1., 1.) * .44 * cos(cove_back);
		float ferry_crossing = dot(cove_quay, vec2(-4.62, 6.77)) - 8.97 * t + 1.5 * b.x;
		vec2 capillary = vec2(-.56, .83) * sin(ferry_crossing) * .021;
		vec2 harbour_wind = vec2(0.);
		for (int j = 0; j < 3; j++) {
			vec4 harbour_index = vec4(0., 1., 2., 3.) + float(j) * 4.;
			vec4 harbour_k = vec4(2.59, 3.47, 4.66, 5.33) + float(j) * vec4(1.73, 2.17, 2.79, 3.14);
			vec4 harbour_a = vec4(.37, -.56, .81, -.17) + float(j) * vec4(-.41, .42, -.22, .31);
			vec4 kx = sin(harbour_a);
			vec4 kz = cos(harbour_a);
			vec4 theta = (kx * cove_quay.x + kz * cove_quay.y) * harbour_k + harbour_index * 8.387 -
			             sqrt(9.81 * harbour_k) * t;
			vec4 harbour_steep = (cos(theta) + .19 * cos(theta * 2.)) * (.039 - float(j) * .007);
			harbour_wind += vec2(dot(kx, harbour_steep), dot(kz, harbour_steep));
		}
		grad = grad * (1. - .55 * cove_u) + cove_detail * .025 * cove_u + capillary * cove_sheltered +
		       harbour_wind * cove_u * (.41 + .59 * (1. - smoothstep(-8., 4., cove_quay.x)));
	}

#else
	float cove_sheltered = .0;
#endif
	// Sheltered basin. Work in the local axes of the two landing stages.
	float inner = (1. - smoothstep(115., 206., abs(q.x + 357.))) * smoothstep(125., 384., q.y) *
	              (1. - smoothstep(494., 574., q.y));
	float occlusion = 0.;
	float hull_gap = 80.;
	float pier_gap = 80.;
	vec2 berth = vec2(0.);
	float tunnel = 0.;
	if (inner > 0.) {
		grad *= 1. - .56 * inner * (1. - smoothstep(.035, .29, foam));
	}
	// Treat each fragment as an anisotropic footprint. Avoid losing wavelets
	// parallel to a grazing eye ray simply because the other axis is long.
	vec2 tx = dFdx(q), ty = dFdy(q);
	float area = abs(tx.x * ty.y - tx.y * ty.x);
	float major = max(.0001, max(length(tx), length(ty)));
	float minor = area / major;
	float oblique = smoothstep(1.47, 6.22, major / max(.00001, minor));
	// Keep the narrow edge of the footprint at normal incidence. At the
	// waterline, track the projected support of an elongated pixel as well.
	float cone_footprint = max(.13 * major, (.66 - .25 * oblique) * sqrt(area));
	float wave_px = clamp(max(cone_footprint, .302 * major * oblique), .00001, 80.);
	// Use the fine near grid to interpolate only smooth parameters.
	// Return to full per-pixel phases before the grid spacing increases.
	vec4 current_reach = local_current;
	vec4 state = local_climate;
	vec4 surface_phase = climate_coords;
	vec2 derivative = shear;
	vec2 grid = abs(q - MODEL_MATRIX[3].xz);

#ifndef NEAR_WATER
	float coarse = smoothstep(41., 81., max(grid.x, grid.y));

#else
	float coarse = .0;
#endif
	if (coarse > .0) {
		vec4 surface_direct;
		vec2 surface_flow;
		wave_phase(q, t, surface_direct, surface_flow);
		surface_phase = mix(surface_phase, surface_direct, coarse);
		derivative = mix(derivative, surface_flow, coarse);
		state = mix(state, wind_state(q, t), coarse);
		current_reach = mix(current_reach, sample_current(q), coarse);
	}
	// A 3.29 m lower cutoff for swell is well resolved by the near mesh.
	// Resume full sampling before the mesh reaches one metre per edge.
	vec2 current_drift = refract_current(q, t, current_reach);
	current_spread(current_reach, current_drift, state, surface_phase);
	float swell_area = max(grid.x, grid.y);

#ifndef NEAR_WATER
	float coast_edge = smoothstep(14.56, 24.41, swell_area);
	float swell_direct =
	    max(coast_edge, smoothstep(.08, .52, wave_px) * smoothstep(14.56, 16.16, swell_area));

#else
	float swell_direct = .0;
#endif
	vec4 swell_low;
	vec2 incoming = airs;
	if (coarse > .0)
		incoming = mix(airs, current_sector(q, surface_phase.xy - q - vec2(.189, -.161) * t, t), coarse);
	vec4 spec = wave_field(q, t, state, wave_px, surface_phase, derivative, swell_direct, local_swell,
	                       incoming, swell_low);
	vec2 wave_wind = vec2(dot(q, vec2(.931, -.365)), dot(q, vec2(.365, .931)));
	// The wind bends around headlands and across larger pressure fronts.
	// Warp the wind domain, never the eye ray, shore distance or wake track.
	// All offsets are bounded and advected in world space.
	vec4 mass = swell_mass;
	vec2 advect = (wave_wind + vec2(3.86, -.21) * t) * vec2(.000231, .000329) + .197;
	vec2 swell_dx = dFdx(advect);
	vec2 dy = dFdy(advect);
	if (coarse > .0) {
		vec4 heavy = textureGrad(turbulence_map, advect, swell_dx, dy);
		mass = mix(swell_mass, heavy, coarse);
	}
	vec2 veer = (mass.rg - .5) * vec2(405., 378.) + (mass.ba - .5) * vec2(172., 142.);
	wave_wind += veer;
	// Lift the wind coordinate map into a sheared current frame. Diverging
	// water widens the gusts. Convergence concentrates them into narrow
	// streaks. No screen-space sampling or change of phase when following.
	wave_wind += vec2(dot(current_drift, vec2(.931, -.365)), dot(current_drift, vec2(.365, .931))) *
	             vec2(-2.61, -2.03);
	vec4 air = texture(turbulence_map, (wave_wind + vec2(4.23, -.72) * t) / vec2(238., 136.));
	vec4 whitecap_cell = texture(turbulence_map, (wave_wind + vec2(2.97, .47) * t) / vec2(1295., 553.));
	vec2 whitecap_jet =
	    wave_wind + vec2(3.73, -.66) * t + whitecap_cell.ba * vec2(127., 52.) + air.rb * vec2(22., 11.);
	vec2 lane = texture(turbulence_map, whitecap_jet / vec2(508., 61.)).rg;
	float lull = smoothstep(.53, .895, whitecap_cell.r * .33 + air.b * .19 + lane.x * .48);
	float gust_fine = smoothstep(.22, .77, .49 * air.g + .16 * air.a + .35 * lane.y);
	float whitecap_sky = smoothstep(.18, .81, whitecap_cell.b * .54 + whitecap_cell.g * .25 + .21 * air.a);
	float open = (1. - .49 * lee) * (1. - .29 * cove_sheltered) * (1. - .26 * inner) * (1. - .57 * under);
	float rough =
	    clamp((state.z * .68 + .90 * gust_fine - .235) * state.w + .202, .115, 1.81) * (1. - .78 * lull);
	// Wind passing over real ridges, buildings and treetops. Long waves
	// survive in the lee, while parasitic capillaries dissipate quickly.
	vec4 front_high = texture(shoreline_cover, shoreuv) * (1. - ocean_out);
	vec2 front_advected = wave_wind + vec2(4.28, -.136) * t;
	vec4 wide = texture(turbulence_map, (front_advected + whitecap_cell.rg * 192.) / vec2(2390., 1650.));
	vec2 skew = vec2(260. * wide.b, 142. * wide.g) + vec2(126. * whitecap_cell.a, 83. * whitecap_cell.r) +
	            vec2(7., 6.) * (air.ag - .5);
	vec4 eddies = texture(turbulence_map, (front_advected + skew) / vec2(897., 238.));
	float transition = mass.b * .231 + wide.r * .347 + whitecap_cell.r * .233 + eddies.g * .189;
	// Surface slicks are narrow convergence lines. A wind-shadow may close
	// one end of a line even where the longer neighbouring swell persists.
	vec2 vessel_line = vec2(.88, -.32) * front_advected + .19 * front_advected.yx +
	                   vec2(56., 34.) * (whitecap_cell.gr - .5) + vec2(4.5, 2.1) * (air.rb - .5);
	vec4 vessel_filament = texture(turbulence_map, vessel_line / vec2(613., 105.));
	float shape = vessel_filament.g + .09 * (lane.x - .5) + .05 * (air.r - .5);
	float slack = 1. - smoothstep(.008, .085, abs(shape - .556));
	float vessel_fold = slack * smoothstep(.53, .697, whitecap_cell.g * .78 + .22 * wide.r);
	float local_front = smoothstep(.344, .626, transition);
	float front_shadow = clamp(front_high.r * .97 + front_high.a * .41 - front_high.b * .54, 0., 1.);
	float sprint = smoothstep(.47, .749, eddies.r + .23 * (wide.b - .5));
	float slick =
	    smoothstep(.486, .716, eddies.r * .52 + whitecap_cell.g * .11 + lane.r * .157 + wide.g * .213);
	float film = 1. - smoothstep(.018, .139, abs(eddies.r - .46 + .12 * (air.g - .5)));
	film *= smoothstep(.41, .67, .62 * wide.b + .38 * whitecap_cell.r);
	float calm = clamp(.602 * slick + .589 * front_shadow + .322 * film + .423 * vessel_fold, .0, .914) *
	             (1. - .52 * smoothstep(1.21, 2.02, breeze));
	float race = dot(current_reach.xy, vec2(.931, -.365));
	float current_curl = clamp(current_reach.z + .38 * max(.0, race), .0, 1.);
	float current_front = smoothstep(.32, .67, eddies.b * .32 + vessel_filament.r * .42 + .26 * air.a);
	float seam = 1. - smoothstep(.067, .28, abs(lane.g - .51 + .323 * (whitecap_cell.r - .5)));
	float still = current_front * seam * (.32 + .68 * current_curl);
	calm = clamp(calm * (1.07 - .57 * current_curl) + .49 * still - .09 * current_curl, .0, .944);
	// Lee water retains the long component. The short waves are broken
	// up by a mix of exposed lanes and sheltered areas behind the banks.
	float stream_active = clamp(.74 * incoming.x + .58 * incoming.y, .0, 1.);
	float stream_open = smoothstep(.05, .73, state.w) * (.47 + .53 * open);
	float squall = smoothstep(.264, .877, stream_active * .734 + .266 * gust_fine);
	float stream_clear = 1. - smoothstep(.096, .468, stream_active * .81 + .19 * gust_fine);
	float stream_smooth = stream_clear * stream_open;
	float dark = squall * stream_open;
	calm = clamp(calm * (.93 - .43 * dark) + .679 * stream_smooth, .0, .97);
	// Up the Parramatta, a crosswind is intercepted by both wooded banks.
	// The exposure atlas follows the local shoreline. Keep long gravity
	// waves and the separately evaluated wake response at full amplitude.
	float shade_reach = 1. - smoothstep(-10170., -3795., q.x);
	float bank = 1. - smoothstep(21., 172., dep);
	float occluded = clamp(.527 * bank + .46 * (1. - stream_open) + .41 * front_high.r, .0, 1.);
	float rain = clamp(.859 * reflected_weather.x + .327 * dark, .0, .92);
	float shade_tide = shade_reach *
	                   clamp(.275 + .742 * occluded + .231 * current_front + .133 * whitecap_cell.b, .0, 1.) *
	                   (1. - rain);
	calm = clamp(calm + (1. - calm) * .431 * shade_tide, .0, .978);
	float front_pressure = .77 + .39 * local_front + .27 * front_high.g + .075 * sprint;
	front_pressure *= 1. + .176 * dark - .327 * stream_smooth;
	front_pressure *= .943 + .44 * current_curl + .193 * (current_front - .5) - .219 * still;
	rough = clamp((rough * .804 + .217) * front_pressure * (1. - .797 * calm), .098, 1.86);
	float resolved = 1. - smoothstep(.45, 1.9, wave_px);
	float micro = 1. - smoothstep(.085, .40, wave_px);
	vec2 field_wave = spec.yz * breeze;
	// Pull the new normal back through the current deformation. Screen
	// derivatives only measure its local Jacobian. Protect the horizon.
	vec2 current_x = dFdx(current_drift), current_z = dFdy(current_drift);
	float jac = tx.x * ty.y - tx.y * ty.x;
	float current_inv = jac / max(jac * jac, 1.e-15);
	vec2 basis = field_wave * .827;
	vec2 current_dx = current_x * ty.y - current_z * tx.y;
	vec2 current_dz = current_z * tx.x - current_x * ty.x;
	field_wave -=
	    clamp(vec2(dot(current_dx, basis), dot(current_dz, basis)) * current_inv, vec2(-.074), vec2(.074));
	// At grazing angles the longitudinal footprint can exceed the transverse
	// one by 30x. Retain broken transverse reflections rather than a row of
	// continuous bars. Rotate short wind components into the local view cone.
	float distant = smoothstep(.082, .895, wave_px) * oblique;
	vec2 estuary_cross = vec2(0.);
	if (distant > .001) {
		vec2 estuary_uv =
		    turn() * q / vec2(93.9, 81.6) + air.rg * .037 + whitecap_cell.bg * .34 + vec2(.0037, -.015) * t;
		// Two samples over the long axis; each covers at least a half pixel.
		// Using only the minor axis here reintroduced subpixel flicker.
		vec2 cone_edge = dot(ty, ty) > dot(tx, tx) ? ty : tx;
		vec2 cone_span = (turn() * cone_edge) * vec2(.00264, .00304);
		float lod = max(0., log2(5.92 * max(.47 * major, minor)));
		vec4 estuary_short = (textureLod(turbulence_map, estuary_uv - cone_span, lod) +
		                      textureLod(turbulence_map, estuary_uv + cone_span, lod)) *
		                     .5;
		estuary_cross = (estuary_short.rg - .5) * .203 + (estuary_short.ba - .5) * .221;
	}
	field_wave *= .82 + .18 * local_front + .161 * front_high.g;
	field_wave = field_wave * (1. - distant * .206) + distant * estuary_cross * (.476 + .271 * rough) * scale;
	field_wave *= 1. - .443 * calm;
	float whitecap_break = 0.;
	vec2 touch = vec2(.0);
	if (micro > .001) {
		vec2 wave_uv =
		    (q + .203 * spec.yz + .062 * jet_shift + .254 * air.ba + vec2(.085, -.063) * t) / 3.976;
		vec4 tiny = capillary_band(wave_uv, spectrum_frame(t, 5.29, 88.), max(0., log2(wave_px) + 5.18));
		touch = (tiny.yz * .00314 + fine * .38) * micro * scale;
		field_wave += touch * rough;
		whitecap_break = .0014 * tiny.w * micro;
	}
	vec2 shifted = turn() * q / 26.63 + vec2(-.019, .043) * t + air.rg * .082;
	vec2 wave_crossing = transpose(turn()) * (texture(waves, shifted).xy - .5);
	field_wave += wave_crossing * .238 * resolved * rough * scale;
	field_wave *= open * (.77 + .283 * rough);
	// Short waves generated on the near side of each wind shadow decay much
	// faster than the residual swell. Their speed follows sqrt(wavelength).
	// Keep the lateral footprint of the lens, removing only unresolved slopes.
	// Across a grazing wave a camera footprint easily becomes 20x longer
	// than it is wide. Filter the two principal axes of each short wave
	// independently, preserving short lateral features between longer swells.
	vec2 gust_wide = dot(tx, tx) > dot(ty, ty) ? tx : ty;

	float flare = smoothstep(.092, .87, wave_px) * oblique;
	float gust_width = minor * (.93 + .19 * oblique);
	float gust_length = major * (.54 + .15 * flare);
	vec2 du = gust_wide * (gust_length / major);

	float bay_wind = smoothstep(.36, 1.29, breeze * rough);
	float bay_strip = smoothstep(.271, .698, .22 * whitecap_cell.a + .324 * air.x + .456 * lane.y);
	float packet = clamp(.62 + .56 * bay_strip + .14 * gust_fine, .51, 1.28);
	float resolve = (1. - smoothstep(.147, .598, gust_width)) * (1. - smoothstep(1.05, 5.84, gust_length));
	float deck = 0.;

	vec2 chop = vec2(0.);
	float funnel = clamp(.82 + .52 * front_high.g - .25 * front_high.r + .28 * sprint, .35, 1.42);
	float burst =
	    smoothstep(.334, .684, whitecap_cell.y * .231 + lane.g * .32 + air.a * .236 + eddies.b * .213);
	float pulse = (.52 + .75 * burst + .19 * bay_wind) * (.79 + .26 * bay_strip) * funnel;
	if (resolve > .001) {
		mat2 bay_axis = mat2(vec2(-.357, -.934), vec2(.934, -.357));
		vec2 bay_d = q - .46 * current_drift + vec2(-.138, .213) * t + .349 * spec.yz + air.rb * .491;
		vec2 bay_uv = bay_axis * bay_d / 10.83;
		vec3 gust_step = spectrum_frame(t * 1.479 + 7.3, 10.79, 120.);
		vec2 gust_u = bay_axis * du / 10.83;
		// Two equal lobes whose second moment follows the projected long
		// axis. Resolved pixels use the central lobe only. Short side stays
		// at native resolution until that footprint actually spans a texel.
		float pairs = oblique * smoothstep(.079, .254, gust_length);
		float ripple_lod = max(0., log2(17.73 * max(gust_width, gust_length * (.76 - .332 * pairs))));
		vec2 ripple_delta = gust_u * (.226 * pairs);
		vec2 gust_a = textureLod(chop_frames, vec3(bay_uv - ripple_delta, gust_step.x), ripple_lod).yz;
		vec2 gust_b = textureLod(chop_frames, vec3(bay_uv - ripple_delta, gust_step.y), ripple_lod).yz;
		if (pairs > .001) {
			gust_a = .5 * (gust_a +
			               textureLod(chop_frames, vec3(bay_uv + ripple_delta, gust_step.x), ripple_lod).yz);
			gust_b = .5 * (gust_b +
			               textureLod(chop_frames, vec3(bay_uv + ripple_delta, gust_step.y), ripple_lod).yz);
		}
		vec2 gust_slope = (mix(gust_a, gust_b, gust_step.z) * 2. - 1.) * 16.95328;
		vec2 bay_side = transpose(bay_axis) * gust_slope;
		float coast = (.47 + .53 * open) * (.83 + .29 * bay_wind + .21 * state.w) * (1. - .54 * calm);
		float catch = (1. - .85 * under - .12 * occlusion) * (1. - .66 * inner);
		float gust_lee = 1. - .44 * inner - .443 * cove_sheltered;
		bay_side *= 1. + .289 * current_curl - .267 * still + .196 * current_reach.w;
		float gust_ferry = deck * smoothstep(.36, .765, breeze) * gust_lee;
		float steep = clamp(.0107 * pulse + .0023, .004, .021);
		chop = bay_side * resolve * catch *
		       (coast * steep +
		        gust_ferry * (.0136 + .0057 * burst) * (.831 + .572 * smoothstep(.05, .3, wave_px)));
	}
	field_wave += chop;
	vec2 carrier = swell_low.yz * (.671 + .185 * open) * breeze;
	field_wave = mix(field_wave, .524 * carrier, stream_smooth * .64);
	field_wave *= 1. + .013 * dark;

	float speedwind = smoothstep(.19, 1.225, breeze * rough);
	float cross_drift = clamp(.4 * lane.y + .58 * air.g + .17 * local_front, .0, 1.);
#include "res://shaders/include/cross_sea.gdshaderinc"
#include "res://shaders/include/wind_shadow.gdshaderinc"
#include "res://shaders/include/capillary.gdshaderinc"
	// White water starts at a steep, wind-exposed crest. Preserve rare
	// windcaps at distance instead of stamping a repeating grid onto the mesh.
	float limit = mix(.383, .25, smoothstep(.52, 1.79, breeze * rough));
	float fold = spec.w + .12 * spec.x + whitecap_break;
	float cap = smoothstep(limit + .038, limit + .16, fold * breeze) * (1. - smoothstep(.78, 2.95, wave_px));
	float filament = smoothstep(.23, .84, .49 * a.w + .25 * b.z + .26 * air.r);
	float whitecap_drift = smoothstep(.311, .86, .63 * air.a + .37 * lane.y);
	float whitecap_foam =
	    (1. - .94 * calm) * cap * (.134 + .76 * filament) * open * whitecap_drift * clamp(rough, .12, 1.);
	whitecap_foam *= 1. - .343 * ripple_gain.z;
	float tips = clamp(cross_tint * (.31 + 1.39 * froth + .129 * frothDensity), .0, .77);
	whitecap_foam = max(whitecap_foam, tips);
	foam = max(foam, whitecap_foam);
	float blend = (1. - smoothstep(.05, .94, foam - whitecap_foam)) * (1. - .44 * max(under, occlusion));
	field_wave *= 1. - .178 * shade_tide;
	grad = mix(grad, field_wave, blend) + swell_waves * (1. - .56 * foam);
	grad += churn * (.113 * (b.xy - .5) + .22 * fine) + .116 * tangent;
	grad += .185 * wash_ridge + foam_normal * max(foam * .92, water_light);
	grad += cross_tint * .123 * (a.xy + c.yx - 1.);
	vec3 view = mat3(INV_VIEW_MATRIX) * VIEW;
	// Fetch and long-period energy survive in a narrow urban channel.
	float port = smoothstep(-816., -60., q.y) * (1. - smoothstep(-471., 715., q.x));
	float cloud_reach = smoothstep(-111., 733., q.y) * (1. - smoothstep(-981., -296., q.x));
	float az = clamp(.51 + .29 * mass.r + .17 * local_front + .29 * still, .21, 1.);
	grad *= 1. + (.08 + .19 * az) * port * (1. - .73 * foam);
	// Under a shower each resolved impact disturbs both the reflection
	// footprint and the sun response. At distance integrate the capillaries
	// into a roughness lobe, with no far-screen dither.
	float rain_pixel = min(.689, .5 * length(fwidth(q)));
	float roof = max(deckShadow, under);
	float pattern = smoothstep(.535, .987, reflected_weather.x) * rain_intensity.w * (1. - .879 * roof) *
	                (1. - .871 * foam);
	vec4 glint = vec4(.0);
	if (pattern > .001 && dist < 24.4) {
		float rain_fade = (1. - smoothstep(11.6, 24.4, dist)) * pattern;
		vec2 rain_direction = normalize(view.xz + vec2(.07, .01) + .456 * grad);
		glint = rain_ripples(q + .033 * grad, t, rain_pixel, rain_direction) * rain_fade;
		grad += glint.xy * (.147 * rain_intensity.x);
	}
	// Projected microfacets that point away from the camera are occluded.
	// Use a differentiable horizon for both the GGX and the planar path.
	float local_cone = smoothstep(.018, .331, wave_px);
	float broad = (.012 + .031 * rough) * (.62 + .64 * local_cone);
	float cone_dot = view.y + dot(grad, view.xz);
	float margin = .014 + .32 * max(.0, view.y) - cone_dot;
	float trim = .5 * (margin + sqrt(margin * margin + broad * broad));
	grad += view.xz * (trim / max(.184, dot(view.xz, view.xz)));
	vec3 n = normalize(vec3(grad.x, 1., grad.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	float cosine = clamp(dot(n, view), .045, 1.);
	float fr = .027 + .923 * pow(1. - cosine, 4.65);
	// Integrate the reflected ray over a projected footprint. The narrow
	// member of the ellipse carries ripples. The long member broadens the
	// silhouette of tall structures and stops single-pixel highlights.
	float elevated = smoothstep(19., 117., max(0., CAMERA_POSITION_WORLD.y));
	float reflection_window = smoothstep(.094, .787, wave_px);
	float reflection_long = smoothstep(38., 176., dist) * smoothstep(2.6, 8.9, oblique * 9.);
	float blur =
	    clamp(.57 * reflection_window + .29 * elevated + .17 * reflection_long + .315 * local_cone * oblique,
	          0., 1.);
	float fac = (.15 + .85 * blur) * (.67 + .33 * rough);
	vec2 density = abs(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]));
	vec3 mirror_ray = reflect(-view, n);
	float horizon = .013 + .051 * blur;
	mirror_ray.y = .001 + .5 * (mirror_ray.y + sqrt(mirror_ray.y * mirror_ray.y + horizon * horizon));
	vec3 lens = mat3(VIEW_MATRIX) * (mirror_ray * vec3(1., -1., 1.));
	vec2 mirror_source = vec2(SCREEN_UV.x, 1. - SCREEN_UV.y);
	vec2 target = .5 + .5 * density * lens.xy / max(.195, -lens.z);
	float near = 1. - smoothstep(1.1, 6.7, range);
	float anchored = max(max(.74 * cove_sheltered, .65 * inner), max(near, .37 * wall));
	float shade_river =
	    shade_tide * (1. - .646 * dusk_air) * (1. - .73 * max(foam, clamp(water_light, .0, 1.)));
	anchored = max(anchored, clamp(shade_river * (.784 + .267 * calm), .0, .929));
	vec2 deviation = (target - mirror_source) * mix(.668, .288, anchored);
	vec2 atten = .58 + 2.6 * abs(mirror_source - .5);
	vec2 mirror_reach = mix(vec2(.178, .264), vec2(.076, .109), anchored);
	deviation = deviation * mirror_reach / (mirror_reach + abs(deviation) * atten);
	deviation *= mix(.991, .544, blur) * mix(1., .627, smoothstep(2., 7.62, density.y));
	vec2 uv = mirror_source + deviation;
	uv.x = .5 + (uv.x - .5) * reflection_aspect;
	uv.y /= reflection_crop;
	vec2 pad = max(vec2(.015), abs(deviation) * .87 + .013);
	vec2 plane = vec2(.5 + (mirror_source.x - .5) * reflection_aspect, mirror_source.y / reflection_crop);
	vec2 border = smoothstep(vec2(0.), pad, min(plane, vec2(1.) - plane));
	uv = mix(plane, uv, border);
	vec2 spread = vec2(.00118, .00238) * (.52 + .57 * rough + 4.8 * fac);
	spread.y /= reflection_crop;
	spread.x *= .78 + .62 * air.g;
	// Blend by the angular spread of unresolved slopes, not by screen y.
	// This keeps reflections attached through camera pitch, bank and FOV changes.
	float filter_wide = smoothstep(.009, .148, wave_px);
	float filter_weight =
	    clamp(.064 + .558 * filter_wide + .672 * blur + .242 * oblique + .14 * rough - .269 * calm, 0., 1.);
	filter_weight *= 1. - .432 * anchored;
	vec2 extent =
	    vec2(.00403, .0116 / reflection_crop) * (.46 + .54 * rough + .996 * blur + .35 * filter_wide);
	extent *= mix(1.0, .48, anchored);
#include "res://shaders/include/reflection_footprint.gdshaderinc"
	const float sky014gain = .85;
#include "res://shaders/include/sky_reflection.gdshaderinc"
	refl = mix(refl, refl * vec3(.77, .88, 1.08) + vec3(.028, .048, .075), dusk_air);

#ifndef MANLY_FREE
	if (cove_sheltered > .0) {
		vec2 cove_blur = spread * vec2(1., 4.) * (.84 + abs(grad.y) * 2.3);
		vec3 cove_s = texture(mirror, clamp(uv + cove_blur, .002, .998)).rgb +
		              texture(mirror, clamp(uv - cove_blur, .002, .998)).rgb;
		refl = mix(refl, cove_s * .5, .26 * cove_sheltered);
	}

#else

#endif
	vec3 quay_mirror = refl;
	// Local reflections already integrate the moving sky. Do not add
	// sky radiance behind a dark reflected ship or a shaded bank.
	float wet = 1. - smoothstep(.017, .59, foam);
	float graze = 1. - smoothstep(.057, .677, abs(view.y));
	float shroud = .343 + .287 * graze;
	float subtle = smoothstep(.003, .153, wave_px);
	shroud *= .84 + .16 * subtle;
	shroud *= 1. - .139 * blur;
	RADIANCE = vec4(vec3(.0), wet * shroud);

	float grit = (a.z + b.w) * .45 + .05;
	// At high incidence a deep column has nearly constant transmittance
	// across a single crest. Moving slope facets still carry the sun and sky.
	float plunge = smoothstep(.103, .568, view.y) * smoothstep(6., 96., CAMERA_POSITION_WORLD.y);
	float through = plunge * (1. - .78 * shore) * (1. - under);
	float elevation =
	    clamp(.44 + spec.x * 1.22 + .54 * dot(field_wave, vec2(.69, -.42)) + .16 * grit, 0., 1.);
	elevation = mix(elevation, .411 + .12 * dot(field_wave, vec2(.69, -.42)), through * .91);
	vec3 body = mix(vec3(.0015, .014, .028), vec3(.003, .046, .051), elevation);
	body = mix(body, vec3(.018, .114, .092), shore * .71 * (1. - wall * .85));
	body *= .64 + .36 * smoothstep(0., 6., dep);
	float across = dot(off, vec2(-heading.y, heading.x));
	float shadow = band(across / (.68 + lift * .26)) * band(behind / 1.84) * exp(-lift * 1.42);
	body *= 1. - .64 * shadow;
	refl *= 1. - .44 * shadow;
	body += vec3(.001, .009, .006) * smoothstep(.06, .43, spec.x) * (.66 + a.z);
	float harbour = wall;
	body = mix(body, body * vec3(.56, .48, .40), harbour);
	body *= (1. - .76 * under) * (1. - .63 * deckShadow);
	refl *= (1. - .26 * deckShadow) * (1. - .52 * under) * (1. - harbour * .16);
	foam *= 1. - .92 * under;
	body *= 1. - .72 * anchor;
	refl *= 1. - .483 * anchor;
	foam = max(foam, rebounded * (.043 + .476 * bubbles));
	foam *= 1. - .716 * anchor;
	{
		// Green transmission in sun, cool reflected sky at grazing incidence.
		float beam = smoothstep(-.17, .32, spec.x + .18 * dot(grad, vec2(.6, -.8)));
		float arcade_lit = (1. - under) * (1. - deckShadow) * (1. - shadow);
		float pool = smoothstep(.8, 4.2, dep) * arcade_lit * (1. - foam);
		vec3 trans = mix(vec3(.004, .025, .031), vec3(.01, .062, .052), beam);
		body = mix(body, trans, (.36 - .287 * through) * pool);
		float reflected = clamp(.97 - .36 * cosine, .57, .97);
		refl *= mix(vec3(1.), vec3(.875, .95, .975) * reflected + .133, pool);
		// Integrate Fresnel over the remaining unresolved slope cone.
		// unresolved facets that are visible at grazing lean to the eye.
		float visibility = clamp(mix(cosine, view.y, .365 * blur) + .013 * rough + .025 * local_cone +
		                             .55 * slope_sigma * unres * smoothstep(.3, .7, open) *
		                                 (1. - .75 * smoothstep(900., 3200., dist)),
		                         .008, .991);
		fr = .021 + .952 * pow(1. - visibility, 4.96);
		float mirror_hull = 1. - smoothstep(1.4, 6.5, range);
		fr += .041 * mirror_hull * (1. - foam) * (1. - shadow);
	}

	// Multi-date colour of open water. This only changes the bulk optical
	// path. Glints and reflections still come from the current waves and lens.
	vec3 bank_bay = mix(texture(lagoon_map, shoreuv).rgb, vec3(.0, .029, .6), ocean_out);
	float deep = 1. - smoothstep(.105, .575, bank_bay.g);
	float influence = clamp(.66 * (1. - wall * .72) * (1. - under) * (1. - occlusion), .0, 1.);
	vec3 spectral = mix(vec3(.91, 1.034, .89), vec3(.655, .819, 1.043), deep) * (.76 + .38 * bank_bay.b);
	spectral *= vec3(.868, .931, 1.033);
	body = mix(body, body * spectral, influence);
	float turquoise = smoothstep(.029, .74, bank_bay.r) * (1. - under) * (1. - wall) * (1. - shadow);
	// pale aqua belongs to sand under a short column only; city
	// coves and the upper river stay opaque.
	float beach =
	    (1. - smoothstep(.7, 3.4, bed_column)) * smoothstep(.12, .55, bed_shelf.b) * (1. - ocean_out);
	float quay_water = (1. - smoothstep(150., 270., abs(q.x + 357.))) * smoothstep(-60., 150., q.y) *
	                   (1. - smoothstep(494., 574., q.y));
	float murk = max(1. - smoothstep(-5200., -3000., q.x), .8 * quay_water);
	body += vec3(.0068, .081, .044) * turquoise * (.07 + .14 * shoal + .34 * beach) * (1. - .85 * murk);
	body += vec3(.001, .005, .004) * smoothstep(.38, .91, bank_bay.g) * influence;
	refl *= mix(vec3(1.), vec3(.905, .949, 1.) * (.91 + bank_bay.b * .12), influence);
	// Changes in roughness affect both the sky component and the water below it.
	float front_lit = (.867 - .836 * foam) * (1. - .76 * shore);
	float current_depth = (current_front - .43) * (.119 + .207 * current_curl);
	body *= 1. + front_lit * (current_depth - .148 * still - .115 * current_curl);
	refl *= 1. + front_lit * (.243 * still + .14 * current_reach.w - .14 * current_depth);
	float glare = clamp(dot(-view.xz, normalize(water_sun.xz + vec2(.001))), -.92, .98);
	float stream_sky = smoothstep(.011, .367, view.y);
	float stream_streak = clamp((stream_smooth - dark) * (1. - .86 * foam) * (1. - .62 * under), -1., 1.);
	float stream_sheen = (.41 + .59 * stream_sky) * stream_streak;
	vec3 depth_tone = mix(vec3(.87, .807, .989), vec3(.857, .733, 1.16), stream_sky);
	float channel = (1. - .83 * shore) * (1. - .72 * wall);
	body *= mix(vec3(1.), depth_tone, .612 * channel);
	body *= 1. + (.226 * dark - .226 * stream_smooth) * channel;
	refl *= 1. + (.302 - .327 * stream_sky + .382 * glare) * stream_sheen + .115 * dark;
	float contrast = clamp(rough - .79, -.63, .85) * open;
	vec3 lower = mix(vec3(.88, .91, .92), vec3(1.065, 1.04, 1.08), whitecap_sky);
	body *= lower * (1. - .23 * contrast);
	refl *= 1. - .17 * contrast;
	// Softer transmission under moving cloud shadows, cooler blue in the
	// open channels, grey reflections in slicks. No effect on white water.
	float shelf = smoothstep(.014, .62, bank_bay.r) * (1. - wall) * (1. - under);
	float local_cloud = projected_cloud(p);
	float cloud = smoothstep(.285, .715, wide.g * .413 + whitecap_cell.b * .204 + mass.a * .383);
	cloud *= 1. - .617 * local_cloud;
	float front_lift = min(1., .62 * calm + .32 * film + .211 * vessel_fold);
	vec3 shade = mix(vec3(.79, .754, .847), vec3(1.126, 1.086, 1.03), cloud);
	vec3 front_medium = mix(vec3(.69, .719, .81), vec3(1.03, 1.15, 1.063), local_front);
	vec3 front_slope = mix(front_medium, vec3(.94, 1.042, 1.143), front_lift);
	body *= mix(vec3(1.), front_slope * shade, .83 * (1. - .44 * shelf));
	body *= 1. - front_high.a * .427 * (1. - .53 * wall);
	body += vec3(.001, .010, .004) * shelf * (1. - shadow);
	float sheen = (.16 + .84 * smoothstep(.23, .89, 1. - cosine));
	refl *= mix(vec3(.85, .95, 1.04), vec3(1.16, 1.083, 1.04), local_front) * (.88 + .208 * cloud);
	refl *= 1. + front_lift * (.201 + .151 * sheen) - .17 * front_high.a;
	fr = mix(fr, clamp(fr * (1.092 + .066 * sheen) + .008, 0., .993), front_lift);
	// Retain long wind streaks and bands in the path of a swell. Suppress
	// spurious vertical contrast from translating a fixed volume with every crest.
	float ocean_sky = dusk_air * smoothstep(.058, .277, view.y) * (1. - .859 * shore) * (1. - .76 * under);
	float ocean_lane = smoothstep(.358, .663, .29 * air.g + .33 * lane.g + .38 * eddies.g);
	float ocean_beam = dot(field_wave, normalize(water_sun.xz + vec2(.00001)));
	float grain = clamp(.77 * ocean_beam + .22 * wave_crossing.y + .36 * spec.w, -.377, .51);
	float wrinkles = 1. + grain * (.63 + .67 * ocean_lane) * (1. - .52 * calm);
	vec3 blue = vec3(.00138, .0204, .0322) * mix(vec3(.808, .791, .81), vec3(1.154, 1.14, 1.124), cloud);
	blue *= .908 + .119 * ocean_lane + .163 * local_front + .131 * front_high.b - .277 * front_high.r;
	blue *= 1. - .082 * vessel_fold + .095 * (mass.g - mass.b);
	blue *= .887 + .154 * bank_bay.b;
	blue *= vec3(.835, 1., 1.048);
	blue *= 1. - .46 * shadow;
	body = mix(body, blue, .70 * ocean_sky);
	body *= mix(vec3(1.), vec3(.732, .914, .876) * wrinkles, ocean_sky);
	refl *= mix(vec3(1.), vec3(.629, .792, .736) * (.979 + .149 * vessel_fold), ocean_sky);
	// Retain the response of the grazing sky in sheltered water.
	// Preserve the characteristic blue-black core of the deep reach
	// and broad wind partitions through high-altitude camera cuts.
	float pigment = dusk_air * stream_sky * (1. - .91 * shore);
	body *= mix(vec3(1.), vec3(.951, .903, 1.075) * (1. - .277 * stream_smooth + .202 * dark), pigment);
	refl *= mix(vec3(1.), vec3(.926, .897, 1.061) * (1. + .183 * dark - .172 * stream_smooth), pigment);
	float column = smoothstep(.008, .258, view.y) * dusk_air * (1. - .79 * shore);
	refl *= 1. - .183 * column * (1. - .48 * front_high.r);
	// On a clear high flight the lower part of the frame looks into the
	// water column. Keep the glancing parts, white water and shallow bar visible.
	float aerial_light = smoothstep(.178, .587, water_sun.y) * smoothstep(.41, .97, water_sun.w);
	float altitude = smoothstep(29., 241., CAMERA_POSITION_WORLD.y);
	float aerial_open = aerial_light * altitude * (1. - .842 * shore) * (1. - .867 * under);
	float incidence = aerial_open * smoothstep(.068, .456, view.y);
	float aerial_return = clamp(mix(.31, .93, calm) + .312 * front_lift, .24, 1.);
	float directional = clamp(dot(field_wave, vec2(.36, .93)) * 1.58, -.172, .214);
	float aerial_group =
	    clamp(.86 + .116 * local_front + .093 * ocean_lane + .07 * cloud + .059 * front_high.b, .77, 1.26);
	vec3 aerial_deep = vec3(.00061, .0123, .0196) * aerial_group * (1. + .77 * grain + .314 * directional);
	body = mix(body, aerial_deep, .61 * incidence);
	body *= mix(vec3(1.), vec3(.84, .945, .908), .67 * aerial_open);
	refl *= mix(vec3(1.), vec3(.489, .771, .713) * (.908 + .209 * aerial_return), aerial_open);
	refl *= 1. - .325 * incidence * (1. - .51 * aerial_return);
	// Short water columns reveal substrate. A bent ray displaces the
	// footprint with the active normal. Attenuation differs between bands.
	// A measured seagrass polygon is foliage cover, not a green paint layer.
	float reveal = shoal * (1. - .94 * under) * (1. - .94 * wall) * (1. - shadow) * (1. - .9 * occlusion);
	// Suspended particles obscure the bottom earlier in the river. The
	// visible substrate is still controlled by the local depth field.
	float shade_haze = shade_reach * (.741 + .243 * smoothstep(.19, .71, bank_bay.g));
	reveal *= 1. - .93 * shade_haze * smoothstep(.191, 2.184, bed_column);
	// Harbour water is not pool-clear: the bed fades within a few metres.
	reveal *= (1. - .8 * smoothstep(.8, 3.6, bed_column)) * (1. - .6 * murk);
	if (reveal > .003) {
		float transmission = max(.0, view.y);
		float angle = inversesqrt(.438 + .562 * transmission * transmission);
		vec2 bed_bent = (-.746 * view.xz * angle - grad * (.312 + .32 * angle)) * min(7., bed_column);
		vec2 seafloor = q + bed_bent;
		vec4 bed_sample =
		    textureLod(seabed_map, shoreuv + bed_bent / vec2(26116., 12552.), max(.0, log2(wave_px * .31)));
		float bed_length = clamp(mix(bed_column, bed_sample.r * bed_sample.r * 25., .51), .218, 14.);
		float sand = mix(bed_shelf.b, bed_sample.b, .72);
		float clear = smoothstep(.0, .568, bank_bay.r + .29 * sand);
		vec4 bed_shape =
		    textureLod(turbulence_map, seafloor / vec2(123.7, 87.5), max(.0, log2(wave_px * 5.19)));
		vec4 tuft = textureLod(turbulence_map, (turn() * seafloor + .39 * bed_shape.rg) / 21.63,
		                       max(.0, log2(wave_px * 26.)));
		float beds = mix(bed_shelf.g, bed_sample.g, .83);
		float leaves = clamp(beds * (.689 + .47 * tuft.g + .48 * bed_shape.b), 0., 1.);
		float mottling = .614 + .26 * tuft.r + .49 * bed_shape.a;
		vec3 bottom = mix(vec3(.023, .071, .058), vec3(.183, .272, .182), sand);
		bottom = mix(bottom, vec3(.0072, .046, .021) * (.63 + tuft.b), leaves * .953);
		vec3 optical = mix(vec3(.683, .322, .391), vec3(.587, .196, .236), clear);
		vec3 transfer = exp(-optical * (.46 + .54 * angle) * bed_length);
		// Moving caustic flecks are limited to sunlit, sandy shallows.
		float focus = 1. - smoothstep(.004, .112,
		                              abs(.427 * .92 - (.51 * a.w + .32 * b.z + .13 * tuft.r) +
		                                  dot(field_wave, vec2(.39, -.48))));
		float glimmer = focus * max(.0, water_sun.y) * sand * (1. - leaves) * micro;
		vec3 bed_light = bottom * mottling * (.64 + .38 * cloud + .53 * glimmer);
		vec3 scattering = vec3(.001, .043, .041) * clear * exp(-.198 * bed_length);
		vec3 bed_reach = mix(body, bed_light, transfer) + scattering;
		float bed_influence = reveal * (.59 + .34 * smoothstep(.01, .39, view.y));
		body = mix(body, bed_reach, bed_influence);
	}
#include "res://shaders/include/seabed.gdshaderinc"
	// Scattering in the inner estuary. Lower blue return, with
	// the colour varying independently of Fresnel, cast shadow and cap foam.
	float cloud_plume = clamp(.34 * port + .63 * cloud_reach, .0, 1.) * (1. - .36 * reveal);
	float cloud_lee = (1. - .72 * wall) * (1. - .72 * under) * (1. - .52 * shore);
	float cloud_light = mix(.313, 1.15, cloud) * (.532 + .81 * local_front) * (.72 + .48 * az);
	vec3 matter = mix(vec3(.0021, .039, .031), vec3(.0045, .057, .032), cloud_reach);
	float volume = clamp(.524 + 1.53 * spec.x - .82 * dot(grad, view.xz), .19, 1.146);
	body *= mix(vec3(1.), vec3(.935, 1.071, .671), cloud_plume);
	body += matter * cloud_light * cloud_plume * cloud_lee * (1. - shadow) * volume;
	refl *= mix(vec3(1.), vec3(.768, .874, .736), cloud_plume * clamp(view.y * 1.68, .32, 1.));
	body *= vec3(1.) - vec3(.093, .062, .023) * local_cloud;
#include "res://shaders/include/water_colour.gdshaderinc"
	// Separate mineral backscatter from the grazing sky reflection. The
	// long view stays slate blue. Shallow backwaters lean towards olive.
	float shade_matter =
	    clamp(.046 + .547 * shoal + .164 * bank + .139 * local_front - .163 * current_curl, .0, 1.);
	float shade_energy = min(.139, max(.0021, dot(body, vec3(.215, .668, .117))));
	vec3 shade_pigment = mix(vec3(.189, .810, 1.094), vec3(.756, .891, .678), shade_matter);
	vec3 shade_scatter = shade_pigment * (.816 * shade_energy + .0029 * plankton * live);
	body = mix(body, shade_scatter, .671 * shade_haze);
	float rayleigh = smoothstep(-.013, .09, refl.b - refl.r);
	refl *= mix(vec3(1.), mix(vec3(.919, .969, 1.039), vec3(.662, .863, 1.032), rayleigh),
	            shade_haze * water_weather);
	fr = clamp(fr + (.022 + .033 * graze) * shade_river, .0, .991);
	// Sky-facing and sun-facing micro-slopes return different colors. Use
	// a bounded response to retain volume against a cloudless reflection.
	float mill = dot(lee_ruffle, vec2(.93, -.36)) * 2.915;
	float lee_fold = mill * inversesqrt(1. + mill * mill);
	float lee_beam =
	    (1. - .67 * shadow) * (1. - .816 * under) * (.349 + .655 * water_sun.w) * sheltered_wind.w * lee_fold;
	float lee_haze = clamp(lee_capillary * sheltered_wind.w, .0, 1.);
	body *= 1. + .763 * lee_beam;
	refl *= 1. + .389 * lee_beam - .089 * lee_haze;
	body += lee_haze * vec3(.0024, .0037, .0013) * (.19 + .81 * water_weather) * (1. - .743 * shadow);
	// clear-day deep water returns a saturated blue-teal.
	// High sun only: under a low or veiled sun the body follows the sky.
	float deep_water = smoothstep(5., 60., dep) * (1. - .7 * cloud_plume) * (1. - .8 * reveal) * (1. - wall) *
	                   (1. - under) * water_weather * cloud_offset.z * smoothstep(.12, .50, water_sun.y) *
	                   (1. - .5 * smoothstep(900., 3200., dist));
	// Sheltered city coves lean emerald-teal, the open harbour blue.
	float teal = 1. - smoothstep(.45, .85, open);
	body *= mix(vec3(1.), mix(vec3(.50, 1.05, 1.24), vec3(.52, 1.06, .92), teal), deep_water);
	// Sunlit open water: the upwelling blue-green shows through the mirror.
	refl *= mix(vec3(1.), vec3(.70, .90, .95), deep_water * (1. - teal));
	// Low or veiled sun: no sky colour reaches this shader, so the body takes
	// its hue from the mirrored sky. Pink dusk and cream sunrise water stop
	// reading navy; a clear blue morning stays blue.
	float lowsun = (1. - smoothstep(.12, .50, water_sun.y)) * (1. - under) * (1. - wall);
	float skylum = dot(refl, vec3(.3, .55, .15));
	vec3 skyhue = clamp(refl / max(skylum, .002), vec3(.62), vec3(1.5));
	body = mix(body, dot(body, vec3(.3, .55, .15)) * skyhue, .62 * lowsun);
	// Upper Parramatta and Lane Cove reaches carry silt and tannin: the
	// body turns from clear turquoise to a darker olive-green upriver.
	float river = (1. - smoothstep(-5200., -3000., q.x)) * (1. - under);
	body *= mix(vec3(1.), vec3(.52, .66, .36), .9 * river);
	refl *= mix(vec3(1.), vec3(.84, .92, .72), .7 * river);
	// Shoal water away from the beach line: darker emerald, not pool aqua.
	body *= mix(vec3(1.), vec3(.60, .80, .68), shoal * (1. - beach) * (1. - under));
	// Sydney Cove: opaque emerald-teal, darker than the open coves.
	body *= mix(vec3(1.), vec3(.52, .80, .62), quay_water * (1. - under));
	ALBEDO = mix(body * (1. - .82 * fr), vec3(.45, .55, .59) * (.48 + grit * .63 + .27 * bubbles), foam);
	EMISSION = refl * (.023 + .656 * fr) * (1. - foam);
	EMISSION += vec3(.0004, .009, .0059) * cloud_plume * cloud_lee * cloud_light * volume * (1. - fr) *
	            (1. - foam) * (1. - shadow);

	float sigma =
	    clamp(.134 + .058 * grit + .061 * rough + (.065 + .089 * rough) * smoothstep(.035, 1.175, wave_px),
	          .138, .428);
	sigma *= 1. - .329 * stream_smooth + .095 * dark;
	sigma += .137 * cross_sparkle + .037 * ripple_gain.z * cross_haze + .064 * lee_haze;
	ROUGHNESS = mix(sigma * (1. - .34 * calm) + .083 * local_cone * oblique, .62, foam);

	SPECULAR = .25;

#ifndef MANLY_FREE
	if (manly_approach > 0.) {
		vec2 ferry_hull = q - ferry.xy;
		float forward = dot(ferry_hull, ferry.zw);
		float ferry_side = dot(ferry_hull, vec2(ferry.w, -ferry.z));
		float face = 1. - smoothstep(3., 11., abs(ferry_side + grad.x * 20.));
		float zone = face * smoothstep(23., 31., forward) * (1. - smoothstep(31., 59., forward));
		EMISSION *= 1. - .56 * zone * manly_approach;
		ALBEDO *= 1. - .49 * zone * manly_approach;
		vec2 direction = normalize(mat2(vec2(.9393727128, -.3428978075), vec2(.3428978075, .9393727128)) *
		                           (-view.xz + grad * .74));
		float projected = max(0., forward - 27.9) / max(.2, -dot(direction, ferry.zw));
		float ferry_lateral = ferry_side + projected * dot(direction, vec2(ferry.w, -ferry.z));
		float ferry_height = projected * max(.001, view.y + .48 * grad.y) / max(.1, length(view.xz));
		float ferry_field = (1. - smoothstep(4.6, 7.22, abs(ferry_lateral))) * smoothstep(25., 28., forward) *
		                    (1. - smoothstep(9., 15.3, ferry_height));
		float hull_shade = ferry_field * (1. - smoothstep(3., 6., ferry_height));
		float upper =
		    ferry_field * smoothstep(4.9, 6.6, ferry_height) * (1. - smoothstep(9.1, 11.9, ferry_height));
		float oc = clamp(max(hull_shade, zone * .16) * manly_approach, 0., 1.);
		EMISSION *= 1. - .81 * oc;
		SPECULAR *= 1. - .51 * oc;
		ALBEDO *= 1. - .81 * oc;
		EMISSION += manly_approach * (vec3(.002, .019, .008) * hull_shade +
		                              vec3(.038, .031, .019) * upper * (.3 + .65 * grit));
	}
	if (stern_view > .0) {
		vec2 canopy_jet = cove_quay;
		float canopy_edge = smoothstep(1., 14., canopy_jet.x + grad.x * 4.) *
		                    (1. - smoothstep(100., 109., canopy_jet.y + grad.y * 3.));
		ALBEDO *= mix(vec3(1.), vec3(.45, .58, .59) * (1. - canopy_edge * .75), stern_view);
		EMISSION *= mix(vec3(1.), vec3(.45, .57, .64) * (1. - canopy_edge * .81), stern_view);
		float canopy_front = smoothstep(9., 15., canopy_jet.x + grad.x * 6.) *
		                     (1. - smoothstep(37., 44., canopy_jet.x + grad.x * 6.)) *
		                     (1. - smoothstep(102., 115., canopy_jet.y + grad.y * 10.));
		SPECULAR *= 1. - stern_view * (.38 + .54 * canopy_front);
		EMISSION *= 1. - stern_view * .91 * canopy_front;
		ALBEDO *= 1. - stern_view * .83 * canopy_front;
		EMISSION += vec3(.0, .006, .007) * stern_view * (1. - canopy_front);
		float canopy_beam = exp(-pow(abs((view.x + .62 + grad.x * .51) * 2.35), 2.));
		float sparkle = smoothstep(.646, .767, grit + .66 * grad.y);
		EMISSION += stern_view * (1. - canopy_edge) * (1. - canopy_front) * canopy_beam *
		            (.002 + sparkle * .38) * vec3(.92, .95, 1.);
	}
	// Project reflected rays locally onto the apron and the west pile line.
	// Keep foam and the rider's own wake ahead of contact shadows.
	vec2 local_dock = cove_quay - vec2(0., 28.5);
	if (abs(local_dock.x) < 135. && abs(local_dock.y - 36.) < 114.) {
		float dock_blend = 1. - smoothstep(95., 112., length(local_dock - vec2(0., 36.)));
		float dock_surface = dock_blend * (1. - .92 * manly_approach) * (1. - smoothstep(.08, .74, foam));
		vec2 dock_ray = normalize(mat2(vec2(.9393727128, -.3428978075), vec2(.3428978075, .9393727128)) *
		                          (-view.xz + .29 * grad + .0001));
		float dock_slope = max(.001, view.y + .39 * grad.y) / max(.1, length(view.xz));
		float dock_d = max(.01, local_dock.y + 17.) / max(.03, -dock_ray.y);
		float dock_pos = local_dock.x + dock_d * dock_ray.x;
		float apron = smoothstep(-5.5, -2.7, dock_pos) * (1. - smoothstep(14., 17., dock_pos)) *
		              (1. - smoothstep(2.4, 5.8, dock_slope * dock_d)) * smoothstep(.01, .21, -dock_ray.y);
		float dock_under = (1. - smoothstep(-18., -14.3, local_dock.y + 4. * grad.y)) *
		                   smoothstep(-5., -3., local_dock.x) * (1. - smoothstep(14., 18., local_dock.x));
		float dock_side = max(.01, 12.71 - local_dock.x) / max(.03, dock_ray.x);
		float rz = local_dock.y + dock_side * dock_ray.y;
		float dock_h = dock_side * dock_slope;
		float dock_wall = smoothstep(-6., 2., rz) * (1. - smoothstep(96., 99., rz)) *
		                  smoothstep(.03, .22, dock_ray.x) * (1. - smoothstep(7., 10., dock_h));
		float dock_step = rz < 15. ? 5. : (rz < 38. ? 7.75 : (rz < 57. ? 10. : 5.));
		float dock_start = rz < 15. ? 1. : (rz < 38. ? 19. : (rz < 57. ? 43. : 60.));
		float post =
		    1. - smoothstep(.19, .55, abs(mod(rz - dock_start + .5 * dock_step, dock_step) - .5 * dock_step));
		float occ = dock_surface * max(max(dock_under * .61, apron * .09), dock_wall * .28);
		EMISSION *= 1. - occ;
		ALBEDO *= 1. - occ;
		SPECULAR *= 1. - occ;
		EMISSION += dock_surface * dock_wall * post * smoothstep(1.6, 4.2, dock_h) *
		            (1. - smoothstep(5.4, 6.2, dock_h)) * vec3(.067, .081, .097);
		float under_pier = smoothstep(6., 14., local_dock.x + 3. * grad.x) *
		                   (1. - smoothstep(16., 19., local_dock.x)) *
		                   (1. - smoothstep(14., 22., abs(local_dock.y)));
		float dock_shadow = dock_blend *
		                    max(under_pier, .82 * apron * (1. - smoothstep(-16., -9., local_dock.y))) *
		                    (1. - smoothstep(.09, .8, foam));
		ALBEDO *= 1. - .77 * dock_shadow;
		EMISSION *= 1. - .84 * dock_shadow;
		float dock_open = (1. - smoothstep(6., 15., local_dock.x)) * smoothstep(-16., -6., local_dock.y) *
		                  (1. - smoothstep(17., 40., local_dock.y));
		EMISSION += dock_surface * dock_open * (1. - occ) * vec3(.008, .014, .008) *
		            (1. - max(stern_view, step(.5, local_ferry_speed)));
		// Ripple the undercroft shadow and the short reflections of the white piles.
		float west_quay = dock_surface * smoothstep(-36., -18., local_dock.x) *
		                  (1. - smoothstep(11., 16., local_dock.x)) *
		                  (1. - smoothstep(8., 21., abs(local_dock.y + 6.)));
		// Project the reflected view onto the deck, leaving open water sky-lit.
		float inner_shelter = west_quay * max(apron, dock_under);
		// Wind-aligned capillary spectra. Mip filtered in world coordinates.
		vec2 crossing_cap = mat2(vec2(.866, .5), vec2(-.5, .866)) * local_dock;
		vec2 crossing_slope = texture(waves, crossing_cap * vec2(.39, .19) + vec2(.031, -.044) * t).xy - .5;
		float ripple = west_quay * ((grit - .47) + dot(crossing_slope, vec2(1.07, .54))) *
		               (1. - smoothstep(18., 36., dist));
		float inner_mirror = 1. - smoothstep(.19, .64, abs(mod(rz + 1.7 * grad.x + 2.5, 5.) - 2.5));
		EMISSION += west_quay * inner_mirror * smoothstep(.13, .4, dock_ray.x) *
		            smoothstep(.48, 1.92, dock_h) * (1. - smoothstep(3.5, 5.2, dock_h)) *
		            vec3(.083, .085, .081);
		ALBEDO *= 1. + .51 * ripple - .31 * inner_shelter;
		EMISSION *= 1. + .51 * ripple - .42 * inner_shelter;
		EMISSION += vec3(.001, .014, .005) * inner_shelter;
		float inner_sky = smoothstep(.64, .86, 1. - view.y + .24 * grad.y);
		EMISSION += vec3(.043, .032, .021) * inner_sky * west_quay * (1. - inner_shelter);
		float shade_hull = manly_approach * smoothstep(-7., 7., local_dock.x) *
		                   (1. - smoothstep(16., 22., local_dock.x)) *
		                   (1. - smoothstep(11., 43., abs(local_dock.y - 9.)));
		EMISSION *= 1. - .39 * shade_hull;
		ALBEDO *= 1. - .33 * shade_hull;
		float inner_basin = west_quay * smoothstep(-11., -4., local_dock.x) *
		                    (1. - smoothstep(-13., -8., local_dock.y + 3. * grad.y));
		EMISSION *= mix(vec3(1.), vec3(.34, .91, .46), inner_basin);
		ALBEDO *= mix(vec3(1.), vec3(.43, .87, .49), inner_basin);
		float dock_shoal = dock_surface * (1. - smoothstep(-45., -4., local_dock.x + grad.x * 8.)) *
		                   (1. - smoothstep(-38., 18., local_dock.y));
		EMISSION += vec3(.001, .053, .019) * dock_shoal;
		float dock_sheen = clamp(.57 + 1.7 * grad.y + .87 * grad.x, .0, 1.);
		EMISSION += vec3(.024, .039, .053) * dock_surface * (1. - occ) *
		            (.46 + 1.14 * dock_sheen + .4 * (grit - .47)) * smoothstep(-34., -4., local_dock.x) *
		            (1. - smoothstep(7., 13., local_dock.x)) * stern_view;
	}

	// Two passing launches in Manly Cove. Fixed coordinates in metres.

	// Project the reflected ray in the moving express frame.

	if (local_ferry_speed > .5) {
		vec2 ferry_delta = q - local_ferry_pose.xy;
		float ferry_aft = dot(ferry_delta, local_ferry_pose.zw) - 26.;
		float ferry_width = abs(dot(ferry_delta, vec2(local_ferry_pose.w, -local_ferry_pose.z)));
		float ferry_lane = ferry_width - 4.8 - .22 * ferry_aft;
		float ferry_throttle = clamp((local_ferry_speed - 1.) / 5., .0, 1.);
		float ferry_curl = ferry_throttle * smoothstep(-2., 6., ferry_aft) *
		                   (1. - smoothstep(17., 66., ferry_aft)) * band((ferry_lane + grad.x * 2.6) * .58);
		float ferry_contact = (1. - smoothstep(6., 11., ferry_width + grad.y * 1.26)) *
		                      (1. - smoothstep(26., 34., abs(ferry_aft + 26.) + grad.x * 2.));
		vec2 berth_local = cove_quay;
		float ferry_basin = 1. - smoothstep(90., 280., length(berth_local));
		float side_wall = smoothstep(3., 15., berth_local.x + grad.x * 7.) *
		                  (1. - smoothstep(24., 46., berth_local.x)) *
		                  (1. - smoothstep(60., 80., abs(berth_local.y - 28.)));
		float speed = smoothstep(.04, .74, throttle);
		float ferry_lee = active_passage ? 0. : ferry_basin * (1. - .76 * speed);
		SPECULAR *= 1. - ferry_lee * .37;
		ALBEDO *= mix(vec3(1.), vec3(.6, .61, .68) * (1. - side_wall * .72), ferry_lee);
		EMISSION *= mix(vec3(1.), vec3(.49, .62, .79) * (1. - side_wall * .83), ferry_lee);
		float ferry_spray = ferry_curl * smoothstep(.35, .65, .49 * grit + .51 * bubbles);
		ALBEDO = mix(ALBEDO * (1. - .75 * ferry_contact), vec3(.45, .61, .58), ferry_spray);
		EMISSION = EMISSION * (1. - .69 * ferry_contact) + .38 * ferry_spray * vec3(.46, .65, .64);
	}

	// Shorter green reflections around the quay, with shelter near the pontoons.
	float local_quay = smoothstep(7385., 7460., t) * (1. - smoothstep(180., 355., abs(q.x + 314.))) *
	                   smoothstep(-68., 216., q.y) * (1. - smoothstep(510., 690., q.y)) *
	                   (1. - smoothstep(.04, .36, foam));
	if (local_quay > .001) {
		vec3 tint = mix(vec3(1.), vec3(.94, 1.08, .77), local_quay);
		ALBEDO *= tint;
		EMISSION = EMISSION * tint + local_quay * vec3(.006, .023, .004) * (.84 + grad.x);
	}

#else

#endif
	if (inner > 0.) {
		vec3 pontoon_water = mix(vec3(1.), vec3(.87, .995, .76), inner * (1. - smoothstep(.035, .29, foam)));
		ALBEDO *= pontoon_water * (1. - .68 * occlusion);
		EMISSION *= pontoon_water * (1. - .62 * occlusion);
		EMISSION += inner * (1. - occlusion) * vec3(.005, .003, .004);
	}

	const float glitter014gain = 1.5;
#include "res://shaders/include/sun_glitter.gdshaderinc"
	{
		float ripple_micro = dot(-view.xz, chop + field_wave * .214 + crossed * .143);
		float ripple_s = 3.53 * ripple_micro;
		float ripple_flow = ripple_s * inversesqrt(1. + ripple_s * ripple_s);
		float ripple_weight = (1. - smoothstep(.03, .38, foam)) * (1. - under) * (1. - .62 * calm);
		float roll =
		    ripple_weight * (1. - smoothstep(.24, 1.63, wave_px)) * (1. - .81 * oblique * filter_wide);
		vec3 response = vec3(1.) + vec3(.254, .281, .237) * ripple_flow * roll;
		EMISSION *= response;
		ALBEDO *= response;
	}
	if (glass > .0001) {
		ALBEDO *= 1. - glass * .116;
		EMISSION *= 1. + glass * .251;
		ROUGHNESS *= 1. - glass * .13;
	}
	if (waterline > .0001 || trough > .0001) {
		float foot = (1. - .78 * foam) * clamp(waterline, .0, 1.);
		float hull_lee = (1. - .839 * foam) * min(1., trough);
		ALBEDO *= 1. - .51 * foot - .118 * hull_lee;
		EMISSION *= 1. - .479 * foot - .087 * hull_lee;
		SPECULAR *= 1. - .463 * foot - .131 * hull_lee;
	}
	if (churn > .0005) {
		EMISSION += vec3(.014, .077, .083) * churn * (1. - .679 * plume) +
		            vec3(.021, .108, .096) * interlace * (1. - .744 * foam);
		ALBEDO = mix(ALBEDO, vec3(.652, .769, .812) * (.784 + .278 * frothDensity + .157 * bubbles),
		             min(.777, plume));
		SPECULAR *= 1. - .65 * churn;
	}
	if (trail_gas > .002) {
		float gasbar = trail_gas * (.525 + .58 * frothDensity) * (1. - .91 * foam);
		EMISSION += gasbar * vec3(.038, .19, .176);
		ALBEDO = mix(ALBEDO, vec3(.15, .389, .394), min(.68, .57 * gasbar));
		SPECULAR *= 1. - .41 * gasbar;
	}
	if (water_light > .002) {
		// Shaded bubble cavities and immersed foam under the bright tips.
		ALBEDO *= 1. - .393 * jet_shadow;
		EMISSION *= 1. - .417 * jet_shadow;
		float bounce = (.088 + .222 * water_sun.w) * water_light;
		EMISSION += vec3(.45, .87, .91) * bounce;
		ALBEDO = mix(ALBEDO, vec3(.81, .884, .921), clamp(foam * water_light * .67, 0., .88));
		SPECULAR *= 1. - foam * .83;
	}
	// Radiance from facets tilted toward the reflected sky. Sub-pixel
	// scattering rolls off with the same lens footprint as the slopes.

#include "res://shaders/include/berth_piles.gdshaderinc"
	if (range < 4.35) {
		float z_fit = behind + .13;
		float sun_chine = mix(.584, .371, board_blend);
		float sun_half = mix(1.61, 1.32, board_blend);
		float abeam = abs(across + heel * .083);
		float gunwale = length(vec2(abeam / sun_chine, z_fit / sun_half));
		float seat =
		    (1. - smoothstep(.53, 1.47, gunwale + fine.x * .56)) * (1. - smoothstep(.014, .33, lift));
		float sun_rim = band((gunwale - 1.056 + .24 * grad.y) / .122);
		float displaced =
		    sun_rim * (.2 + .8 * throttle) * (.37 + .63 * bubbles) * (1. - smoothstep(.018, .17, lift));
		float attenuation = 1. - seat * .64 * (1. - foam);
		ALBEDO *= attenuation;
		EMISSION *= attenuation;
		SPECULAR *= attenuation;
		EMISSION +=
		    vec3(.11, .25, .22) * displaced * (1. - smoothstep(.6, 1.28, -behind)) * (.23 + .39 * froth);
	}
	if (pattern > .0001) {
		float pearl = glint.z * .173 + glint.w * .359;
		EMISSION += vec3(.576, .764, .813) * pearl * rain_intensity.y * (1. - .62 * shadow);
		ROUGHNESS = min(.824, ROUGHNESS + (.026 + .074 * smoothstep(.004, .078, rain_pixel)) * pattern *
		                                      rain_intensity.z);
		ALBEDO += vec3(.0012, .0021, .0029) * pattern * smoothstep(.035, .19, rain_pixel) * rain_intensity.z;
	}
	if (wash_strength > .001) {
		float eff = smoothstep(.03, .92, wash_strength);
		ALBEDO = mix(ALBEDO, vec3(.53, .68, .73), eff);
		EMISSION += eff * vec3(.66, .79, .85) * (.63 + 1.22 * bubbles);
	}
}
