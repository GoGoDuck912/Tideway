shader_type spatial;
uniform vec4 water_sun = vec4(.48, .73, -.48, 1.);
uniform float board_blend = 0.;
uniform float quay_blend = 0.;
uniform vec4 express_pose;
uniform float express_wash = 0.;
uniform vec3 catamaran_pose;
uniform float local_ferry_speed = 0.;
uniform vec4 local_ferry_pose;
uniform float manly_approach = 0.;
uniform float stern_view = 0.;
render_mode cull_disabled, world_vertex_coords, specular_schlick_ggx;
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
// Fraction of split demi-hulls, sailboat, flared end, speed in metres/sec.
uniform vec4 vessel_shapes[9];

float hull_cutout(vec2 q) {
	return (1. - smoothstep(135., 206., abs(q.x + 389.))) * smoothstep(112., 269., q.y) *
	       (1. - smoothstep(482., 603., q.y));
}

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
	float rim = abs(side) - (.647 * ship.y + .217 * arc);
	if (abs(rim) > 11. + .315 * arc)
		return vec2(0.);
	float gain =
	    ship.w * smoothstep(.19 * ship.x, .794 * ship.x, arc) * (1. - smoothstep(.278, .896, arc / ship.z));
	float k = 1. / (.396 + .131 * ship.y + .0137 * arc);
	float x = k * rim;
	float y = x + 2.183;
	float a = exp(-x * x);
	float b = exp(-.63 * y * y);
	float water = .037 + .025 * ship.y;
	float reg = sin(.327 * arc + .51 * side);
	float h = water * gain * (.869 + .131 * reg);
	float wakeGrad = k * (-2. * x * a + .45738 * y * b);
	float qx = x + 4.386;
	float f = exp(-.41 * qx * qx);
	return h * vec2(a - .363 * b + .167 * f, wakeGrad - .13694 * k * qx * f);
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
		lip = breaker(q, depth, t) * (1. - .97 * hull_cutout(q)) * (1. - max(lee, quays(q))) *
		      (.276 + .867 * bed_break);
	}
	float compress = 1.;

	float fw = .0;
	if (vessel_count == 0 || cruise > 0.) {
		fw = speedwake(q - ferry.xy, ferry.zw, 6.);
		if (cruise > 0.)
			fw *= cruise * .27;
		if (t > 2900. && cruise > 0.) {
			vec2 shelter_hull = q - ferry.xy;
			float shelter_wake = -dot(shelter_hull, ferry.zw);
			float bank = abs(dot(shelter_hull, vec2(ferry.w, -ferry.z)));
			float shelter_spread = bank - 6. - .156 * max(0., shelter_wake - 15.);
			float shelter_push = band(shelter_spread / 1.5) * smoothstep(-18., -4., shelter_wake) *
			                     (1. - smoothstep(10., 84., shelter_wake));
			fw += .45 * shelter_push * (1. + .39 * sin(shelter_wake * 2.7 + bank * 3. + t * 6.1));
		}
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
	vec4 limb = shelf_sample(q);
	lip *= 1. - .952 * limb.b;
	VERTEX.y =
	    s * ((1. - .397 * limb.b) * w.z + .23 * lip) + fw * .53 + jet * .155 + .115 * bow + .17 * swellRing;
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
	float jetty = hull_cutout(q);
	shore *= 1. - .864 * jetty;
	float under = 0.;
	vec2 basin_uv = (q - vec2(-1720., 900.)) / vec2(240., 270.);
	if (all(greaterThan(basin_uv, vec2(0.))) && all(lessThan(basin_uv, vec2(1.)))) {
		float clearance = texture(pier_map, basin_uv).r * 255.;
		under = (1. - smoothstep(1., 14., clearance)) * smoothstep(.1, .99, clearance);
	}
	vec2 localuv = (q - vec2(-1580., 1210.)) / vec2(420., 680.);
	vec2 cover = (q + vec2(2064., 964.) + .213 * (a.xy - .5) + .196 * (c.yx - .5)) / 3072.;
	float anchor = texture(marina_shelter, cover).r;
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
	// Deep water under the wharves. There is no sand beach to generate
	// continuous white breakers. Short spreading ripples still catch light.
	foam *= 1. - .98 * jetty;
	if (jetty > .001 && dep < 10.) {
		float hull_edge = smoothstep(.3, 1.46, dep) * (1. - smoothstep(1.284, 8.9, dep));
		float hull_drift = .413 * a.r + .36 * b.g + .227 * c.z;
		foam += .156 * hull_edge * jetty * smoothstep(.623, .788, hull_drift);
		fine += vec2(.042, .038) * hull_edge * jetty * sin(dep * 3.476 + clock * 3.187 + hull_drift * 2.58);
	}

	float frothDensity = texture(waves, q * .212 + vec2(.089, -.124) * t + .11 * fine).w;
	foam *= mix(.42, 1., smoothstep(.24, .71, .61 * frothDensity + .39 * bubbles));
	foam *= .93;
	foam = max(foam, inlet);
	if (tide.b > .054) {
		float shelf_curl = 1. - smoothstep(.0, .049, abs(p.y + 1.69 - 2.956 * tide.r));
		foam = max(foam, tide.b * shelf_curl * .267 * max(.0, froth - .084) * smoothstep(.26, .61, bubbles));
	}
	// Local foam is advected with the water. The propulsion streak follows
	// the hull. Behind the spray it breaks up instead of scrolling with the craft.
	float water_light = 0.;
	float shelter_shade = 0.;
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
		foam = max(foam, min(.985, total));
		foam = max(foam, wash * (1. - max(wall, lee)) * (.09 + .77 * ice));
		water_light = (1. - .53 * board_blend) *
		              (.423 * wash_track + .524 * ledge + .426 * spray + .504 * wash_dot) *
		              (.63 + .67 * detail.g);
	}

	if (local_ferry_speed > .5) {
		float ferry_channel = 1. - smoothstep(95., 285., length(q - vec2(6321.807, -6253.464)));
		float driven = max(throttle, max(trail, splash));
		foam *= 1. - .85 * ferry_channel * (1. - clamp(driven * 1.74, .0, 1.));
	}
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
		float after = max(.0, rail_along - L);
		float crownWidth = .094 + .158 * B;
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
		if (high > -2.21 && high < 3. * L && absolute < 3.68 * B + 3.34 + .391 * L) {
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
		float norm = traffic_s / max(1., traffic_hull.z);
		float linger = 1. - smoothstep(.326, .969, norm);
		float hull_base = em * smoothstep(.753 * L, 1.021 * L, traffic_s) * linger;
		if (hull_base > .00007 && abs(traffic_x) < B * 3.491 + .493 * traffic_arc + 8.) {
			float hull_tail = hull_base * mix(.97, .283, keel);
			float waveL = clamp(.647 * pace * pace, .673, 41.);
			float pressure = sin((.398 * traffic_arc + .906 * traffic_x + 2.11 * fray) - .346 * t);
			float warp = (sea.r - .5) * (.514 + .038 * traffic_arc + .257 * B) +
			             fray * (.426 + .0526 * traffic_arc) + (.237 * b.w + .121 * c.z - .163) +
			             pressure * (.112 + .015 * traffic_arc);
			float sway = abs(traffic_x + warp);
			vec2 across = vec2(-traffic_t.y, traffic_t.x);
			float hull_run = smoothstep(.069, 1., hull_age / 16.);
			float hull_mix = smoothstep(1.1, 8.73, hull_age);
			float window = (1. - smoothstep(0., 6.24 + 3.86 * ut, hull_age));
			float split = B * mix(.16, .682, twin) * mix(1., .423, hull_mix);
			float dcore = sway - split;
			float rw = B * mix(.49, .264, twin) + .084 + .0321 * traffic_arc + .13 * hull_mix;
			float core = band(dcore / rw);
			float shift = sin(.382 * traffic_arc + 1.05 * traffic_x + .779 * t + 9.81 * fray);
			float wrap = band((sway - B * (.871 - .446 * hull_mix) - .0476 * traffic_arc) /
			                  (.216 + .141 * B + .024 * traffic_arc));
			float span = band((sway - B * .86 - .166 * traffic_arc) / (.277 + .123 * B + .023 * traffic_arc));
			float wingWidth = .71 + .123 * B + .034 * traffic_arc;
			float wingMark = sway - B * .696 - .284 * traffic_arc;
			float wing = band(wingMark / wingWidth);
			float twist = abs(.51 * shift + .337 * (a.w - .319) + .418 * (b.y - .583));
			float streak = .53 + .47 * smoothstep(.131, .728,
			                                      .436 * hull_lace + .417 * hull_cloud + .381 * twist +
			                                          .343 * hull_broken - .208);
			float hull_bubbles = clamp(.536 * hull_lace + .573 * hull_broken + .386 * twist +
			                               .533 * hull_cloud - .436 - .21 * hull_mix,
			                           .038, 1.);
			float palm = core * (.426 + .773 * window) * (.361 + 1.014 * hull_bubbles);
			float curl = wrap * (.356 + .371 * window) * (.117 + .839 * streak);
			float arcs = span * (.122 + .67 * twist) * (.237 + .413 * ut) + .186 * wing * hull_broken;
			float line = hull_tail * (.669 + .436 * ut) * (palm * .851 + curl * .77 + arcs) * streak;
			line *= clamp(.143 + .671 * hull_bubbles + .336 * hull_lace + .053 * window, .12, 1.);
			float gas = hull_tail * (.756 + .324 * streak) *
			            min(1., .813 * core + .43 * span + .447 * wrap + .149 * wing);
			if (line > plume) {
				plume = min(line, .978);
				tangent = across * sign(traffic_x) * wrap * hull_tail;
			}
			churn = max(churn, min(1., gas));
			interlace = max(interlace, gas * .56 * (1. - .6 * line) * (.252 + .752 * hull_broken));
			// Divergent wave groups travel outside the bright propeller wake and
			// interrupt the reflected building shapes even after their air is gone.
			float origin = abs(traffic_x) + .293 * warp - .287 * traffic_arc - .683 * B;
			float ray = 6.283185 * (origin + .146 * traffic_arc) / max(.633, .59 * waveL);
			float teeth = exp(-abs(origin) / (.47 * B + .103 * traffic_arc + .571));
			float breadth = mix(.899, 1.29, hull_cloud) * teeth;
			vec2 hull_axis = normalize(across * sign(traffic_x) * .928 - traffic_t * .369);
			swell_waves += hull_axis * breadth * hull_base *
			               (.187 * sin(ray) + .083 * sin(1.893 * ray + .352 * t)) * (1. - .246 * core);
			trough = max(trough, teeth * hull_base * max(.0, -cos(ray)) * (1. - .77 * core));
			glass = max(glass, teeth * (.533 + .467 * shift) * hull_base);
		}
	}
	foam = max(foam, clamp(plume, .0, .984));
	float scale = clamp(breeze * .76 + .23, .4, 1.4);
	float fade = smoothstep(10., 145., dist);
	fine *= 1. - .36 * fade;
	vec2 grad = slope * (1. - .76 * smoothstep(36., 185., dist)) + fine * scale * (1. + foam);
	float dusk_air = smoothstep(7., 65., CAMERA_POSITION_WORLD.y);
	vec2 dusk_g = texture(waves, q * .025 + vec2(.028, -.017) * t).xy - .5;
	grad += dusk_air * (dusk_g * .26 + fine * .86);
	vec2 jet_shift = vec2(0.);
	if (cruise > 0. || active_passage) {
		vec2 tex = q * .021 + vec2(.014, .006) * t;
		jet_shift = texture(waves, tex * .32).xy - .5;
		vec2 jet_chop =
		    texture(waves, mat2(vec2(.79, .61), vec2(-.61, .79)) * tex + .126 * jet_shift).xy - .5;
		vec2 small = texture(waves, (q + jet_shift) * vec2(.24, .35) + vec2(.043, -.116) * t).xy - .5;
		grad = grad * .66 + jet_chop * .61 + fine * .96 + small * .128;
	}
	if (cruise > 0. || (active_passage && t > 7354.)) {
		vec2 tow = q - passing.xy;
		float tail = -dot(tow, passing.zw);
		float basin_spread = abs(dot(tow, vec2(passing.w, -passing.z)));
		float basin_f = band((basin_spread - 3.9 - max(0., tail - 9.) * .18 + bubbles - .5) /
		                     (1.1 + .034 * max(tail, 0.)));
		foam = max(foam, basin_f * smoothstep(-11., 7., tail) * (1. - smoothstep(12., 100., tail)) *
		                     (.21 + bubbles));
		vec2 jet_rel = q - ferry.xy;
		float aft = -dot(jet_rel, ferry.zw);
		float jet_side = abs(dot(jet_rel, vec2(ferry.w, -ferry.z)));
		float run = max(aft - 14., 0.);
		float noise = .63 * bubbles + .37 * frothDensity;
		float local_jet = band((jet_side - 3.95 - .022 * run + 1.74 * (noise - .5)) / (1.78 + .075 * run));
		float jet_edge = band((jet_side - 5.6 - .29 * run + 1.82 * (noise - .5)) / (.64 + .027 * run));
		float jet_wash = local_jet * smoothstep(13., 18., aft) * (1. - smoothstep(20., 112., run));
		jet_wash += jet_edge * smoothstep(-15., -6., aft) * (1. - smoothstep(7., 82., run));
		foam =
		    max(foam * .21, clamp(cruise * jet_wash * (.16 + 1.85 * noise) * (.35 + frothDensity), 0., 1.));
		// Passenger catamarans. Keep spray and turbulence fixed to the water,
		// displacing the shoulder by current, propeller vortices and local chop.
		// Explicit narrow-axis LOD keeps breaking crests visible at water level.
		if (t < 271. && aft > -20. && aft < 147. && jet_side < 36. && cruise > .035) {
			float foam_across = dot(jet_rel, vec2(ferry.w, -ferry.z));
			vec2 foam_drift = q + vec2(-.227, .123) * t + .47 * (a.xy - .5) + .55 * (b.yx - .5);
			vec4 local_foam =
			    textureLod(foam_noise, (turn() * foam_drift) / 11.77, max(.0, wash_mip - 1.342));
			vec4 mist =
			    textureLod(foam_noise, (foam_drift - .17 * ferry.zw * t) / 5.17, max(.0, wash_mip - .23));
			vec4 foam_curl =
			    textureLod(turbulence_map, foam_drift / vec2(45., 51.), max(.0, wash_mip - 4.73));
			vec4 boil = textureLod(turbulence_map,
			                       (turn() * foam_drift + .36 * (foam_curl.xy - .5)) / vec2(14.35, 17.21),
			                       max(.0, wash_mip - 3.31));
			float foam_phase = clamp(run / 91., 0., 1.);
			float foam_shift = (foam_curl.g - .5) * (2.12 + 7.41 * foam_phase) + (boil.r - .5) * 1.737 +
			                   .63 * (mist.g - .29);
			float push = abs(foam_across + foam_shift);
			float foam_width = 1.29 + .053 * run;
			float impulse = band((push - 3.44 + .0139 * run) / foam_width);
			float nozzle = smoothstep(11.1, 14.7, aft) * (1. - smoothstep(22., 126., run));
			float foam_jet = impulse * nozzle;
			float foam_fleck = smoothstep(
			    .145, .385, .348 * local_foam.r + .32 * mist.g + .198 * boil.g + .134 * foam_curl.b);
			float foam_fold =
			    smoothstep(.201, .536, .371 * boil.g + .302 * foam_curl.b + .327 * local_foam.g);
			float foam_crest = band((push - 4.94 - .21 * run + .63 * (boil.r - .5)) / (.641 + .019 * run));
			float foam_shoulder =
			    foam_crest * smoothstep(-13.47, -6.7, aft) * (1. - smoothstep(.1, 61., run));
			float foam_bow =
			    band((push - 4.69 + .135 * max(.0, -aft - 6.)) / .815) * band((aft + 8.71) / 4.39);
			float skirt = band((push - 3.947 - .074 * run) / (1.27 + .044 * run)) *
			              smoothstep(-8., 11., aft) * (1. - smoothstep(8., 81., run));
			float knots = clamp(.028 + 1.07 * foam_fleck + .811 * foam_fold - .998 * foam_phase, 0., 1.47);
			float foam_churn =
			    foam_jet * (.631 + .34 * foam_fold) + .31 * skirt + .72 * foam_shoulder + .91 * foam_bow;
			float knot_dose = 1. - smoothstep(5., 21., run) * .23;
			float foam_streak = clamp(knots * foam_churn * cruise * knot_dose, 0., 1.);
			// A hull carries a short wind shadow across the water. Use its
			// position, not the camera, to locate the occlusion.
			vec2 shelter_edge = vec2(jet_side - 4.56, abs(aft) - 12.84);
			float shelter_cover = length(max(vec2(.0), shelter_edge));
			float shelter_tunnel = 1. - smoothstep(1.02, 4.18, shelter_cover + .93 * (boil.b - .5));
			shelter_shade = max(shelter_shade, .687 * shelter_tunnel);
			float foam_shadow = (1. - smoothstep(4.5, 7., jet_side)) * (1. - smoothstep(10., 16., abs(aft)));
			foam = max(.059 * foam, foam_streak);
			churn = max(churn, .845 * foam_jet * (.34 + .62 * foam_fold) * cruise);
			water_light = max(water_light, foam_streak * (.88 + .476 * foam_fold));
			foam_normal +=
			    (.117 * foam_churn + .049 * foam_jet) * ((boil.xy - .5) + .68 * (foam_curl.xy - .5));
			trail_gas = max(trail_gas, .58 * foam_jet * (.13 + foam_fold));
			grad *= 1. - .21 * foam_shadow;
		}
		if (t > 271. && t < 370.) {
			// Low-speed sightseeing catamaran. Bow wave runs along both chines,
			// patchy momentum jets decay before the next ship length.
			float bow_s = clamp((aft - 14.) * .039, 0., 1.);
			float bow_broken = texture(waves, q * .297 + vec2(.083, -.047) * t).x;
			float pockets = smoothstep(.43, .68, .38 * noise + .34 * bow_broken + .28 * frothDensity);
			float bow_stern = band((jet_side - 3.12 + 2.24 * (noise - .5)) / (1.02 + 1.59 * bow_s));
			float bow_side = band((jet_side - 4.92 + (.5 - noise) * 2.1) / (.54 + .049 * max(aft, 0.)));
			float bow_white = bow_stern * smoothstep(14., 17.5, aft) * (1. - smoothstep(18., 43., aft));
			bow_white += bow_side * smoothstep(-14., -10., aft) * (1. - smoothstep(9., 18., aft));
			foam = clamp(bow_white * (.163 + 1.09 * pockets) + foam * .064, 0., 1.);
		}
		if (t > 1800. && (t < 2500. || t > 2900.)) {
			vec2 track = vec2(jet_side, aft);
			vec2 bend = texture(waves, track * vec2(.053, .019) + vec2(t * .031, -t * .082)).xy - .5;
			float spray_r = max(0., aft - 15.);
			float spray_churn =
			    band((jet_side - 3.02 - .062 * spray_r + 2.85 * bend.x) / (2.52 + .069 * spray_r));
			float curl = band((jet_side - 5.65 - .262 * spray_r + 2.1 * bend.y) / (.98 + .021 * spray_r));
			float spray_break = texture(waves, vec2(jet_side * .37, aft * .14 - t * 1.04) + bend * .59).z;
			float pocket = smoothstep(.23, .67, .49 * spray_break + .29 * bubbles + .22 * frothDensity);
			float surge = spray_churn * smoothstep(11., 21., aft) * (1. - smoothstep(28., 113., spray_r));
			surge += curl * smoothstep(-17., -6., aft) * (1. - smoothstep(18., 91., spray_r));
			foam = max(foam * .70, clamp(surge * (.35 + 1.52 * pocket), 0., 1.));
			if (t > 2900.) {
				vec2 shelter_eddy = vec2(dot(jet_rel, vec2(ferry.w, -ferry.z)), aft - t * 1.9);
				vec2 whirl = texture(waves, shelter_eddy * .048 + jet_shift * .18).xy - .5;
				vec4 shelter_break = texture(waves, shelter_eddy * vec2(.28, .132) + whirl * .55);
				float shelter_void =
				    smoothstep(.28, .74, shelter_break.w * .36 + shelter_break.x * .35 + bubbles * .29);
				float shelter_jet =
				    band((jet_side - 3.35 - .048 * spray_r + whirl.x * 3.8) / (.93 + .043 * spray_r));
				float shelter_ridge =
				    band((jet_side - 6.25 - .156 * spray_r + whirl.y * 2.87) / (.68 + .024 * spray_r));
				float shelter_streak =
				    (shelter_jet * smoothstep(14., 24., aft) + shelter_ridge * smoothstep(-16., -6., aft)) *
				    (1. - smoothstep(19., 107., spray_r));
				float shelter_fleck = smoothstep(.33, .66, .43 * shelter_break.z + .57 * frothDensity);
				foam = clamp(foam * (.08 + .71 * shelter_void) * (.24 + shelter_fleck) +
				                 shelter_streak * (.3 + 1.54 * shelter_void),
				             0., 1.);
				float shelter_contact =
				    band((jet_side - 5.91 + 1.61 * whirl.y) / .72) * (1. - smoothstep(9., 20., abs(aft)));
				foam = max(foam, shelter_contact * (.39 + .61 * shelter_fleck));
				if (foam > .003 && aft < 137.) {
					vec2 shelter_cell = shelter_eddy * vec2(1.55, .92) + whirl * 3.1;
					float shelter_white =
					    .57 * spray_noise(shelter_cell) + .43 * spray_noise(shelter_cell * 3.6 + t * .65);
					float shelter_mist = smoothstep(.27, .61, shelter_white);
					foam = clamp(foam * (.17 + 1.45 * shelter_mist) + .38 * shelter_mist * surge, 0., 1.);
				}
				grad += whirl * (.08 + .51 * shelter_streak);
			}
			grad += bend * surge * .42;
		}
	}
	float wash_strength = 0.;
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
	foam *= mix(1., .09 + .49 * clamp(cruise, 0., 1.), manly_approach);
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
		if (quay_traffic && q.y > 359.) {
			mat2 pontoon_local = mat2(vec2(.99351, -.11375), vec2(.11375, .99351));
			vec2 pontoon_a = pontoon_local * (q - vec2(-352., 410.));
			vec2 pontoon_b = pontoon_local * (q - pier_origin);
			vec2 pontoon_span =
			    abs(vec2(abs(pontoon_a.x) < abs(pontoon_b.x) ? pontoon_a.x : pontoon_b.x,
			             (abs(pontoon_a.x) < abs(pontoon_b.x) ? pontoon_a.y : pontoon_b.y) - 25.)) -
			    vec2(9.25, 34.);
			vec2 quay_hull = abs(pontoon_local * (q - vec2(-374., 428.)));
			float quay_half =
			    6.3 - 2.5 * smoothstep(18., 30., quay_hull.y) - 3.6 * smoothstep(30., 34.5, quay_hull.y);
			vec2 pontoon_f = quay_hull - vec2(quay_half, 34.4);
			// Ship-local waterline. Separate port and starboard floats from the open tunnel.
			vec2 mooring_local =
			    (mat2(moored_ferry.zw, vec2(-moored_ferry.w, moored_ferry.z)) * (q - moored_ferry.xy)) *
			    berth_inverse_scale;
			berth = mooring_local;
			float mooring_bow = smoothstep(6., 12.7, mooring_local.y);
			vec2 pontoon = vec2(abs(abs(mooring_local.x) - 3.29) - (1.395 - 1.26 * mooring_bow),
			                    abs(mooring_local.y) - 12.7);
			hull_gap = length(max(pontoon, vec2(0.)));
			tunnel = (1. - smoothstep(1.48, 2.31, abs(mooring_local.x))) *
			         (1. - smoothstep(12.31, 13.8, abs(mooring_local.y)));
			pier_gap = length(max(pontoon_span, vec2(0.)));
			float pontoon_gap = min(pier_gap, length(max(pontoon_f, vec2(0.))));
			occlusion = 1. - smoothstep(0., 6.7, pontoon_gap + grad.y * 4.);
		}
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
	float coarse = smoothstep(41., 81., max(grid.x, grid.y));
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
	float swell_direct = max(smoothstep(11., 22., swell_area), smoothstep(.08, .52, wave_px));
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
	float front_pressure = .77 + .39 * local_front + .27 * front_high.g + .075 * sprint;
	front_pressure *= 1. + .176 * dark - .327 * stream_smooth;
	front_pressure *= .943 + .44 * current_curl + .193 * (current_front - .5) - .219 * still;
	rough = clamp((rough * .804 + .217) * front_pressure * (1. - .797 * calm), .098, 1.86);
	float resolved = 1. - smoothstep(.27, 1.22, wave_px);
	float micro = 1. - smoothstep(.048, .216, wave_px);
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
	if (micro > .001) {
		vec2 wave_uv =
		    (q + .203 * spec.yz + .062 * jet_shift + .254 * air.ba + vec2(.085, -.063) * t) / 3.976;
		vec4 tiny = capillary_band(wave_uv, spectrum_frame(t, 5.29, 88.), max(0., log2(wave_px) + 5.18));
		field_wave += (tiny.yz * .00314 + fine * .38) * micro * rough * scale;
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
	if (cruise > 0. || active_passage) {
		deck = .35 + .65 * smoothstep(5700., 6160., t);
	}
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
	if (cruise > 0. || active_passage) {
		float interior = 1. - .75 * under - .26 * occlusion;
		float low = 1. - smoothstep(.57, 1.1, rough * breeze);
		field_wave +=
		    (.16 * field_wave * low + spec.yz * (.045 + .427 * low) * (.72 + .28 * open)) * interior * deck;
	}
	// White water starts at a steep, wind-exposed crest. Preserve rare
	// windcaps at distance instead of stamping a repeating grid onto the mesh.
	float limit = mix(.383, .25, smoothstep(.52, 1.79, breeze * rough));
	float fold = spec.w + .12 * spec.x + whitecap_break;
	float cap = smoothstep(limit + .038, limit + .16, fold * breeze) * (1. - smoothstep(.78, 2.95, wave_px));
	float filament = smoothstep(.23, .84, .49 * a.w + .25 * b.z + .26 * air.r);
	float whitecap_drift = smoothstep(.311, .86, .63 * air.a + .37 * lane.y);
	float whitecap_foam =
	    (1. - .94 * calm) * cap * (.134 + .76 * filament) * open * whitecap_drift * clamp(rough, .12, 1.);
	foam = max(foam, whitecap_foam);
	float blend = (1. - smoothstep(.05, .94, foam - whitecap_foam)) * (1. - .44 * max(under, occlusion));
	grad = mix(grad, field_wave, blend) + swell_waves * (1. - .56 * foam);
	grad += churn * (.113 * (b.xy - .5) + .22 * fine) + .116 * tangent;
	grad += .185 * wash_ridge + foam_normal * max(foam * .92, water_light);
	vec3 view = mat3(INV_VIEW_MATRIX) * VIEW;
	// Fetch and long-period energy survive in a narrow urban channel.
	float port = smoothstep(-816., -60., q.y) * (1. - smoothstep(-471., 715., q.x));
	float cloud_reach = smoothstep(-111., 733., q.y) * (1. - smoothstep(-981., -296., q.x));
	float az = clamp(.51 + .29 * mass.r + .17 * local_front + .29 * still, .21, 1.);
	grad *= 1. + (.08 + .19 * az) * port * (1. - .73 * foam);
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
	vec2 bias = extent * vec2(.26, 1.07);
	vec3 soft = texture(blurred_mirror, uv).rgb * .41;
	soft += (texture(blurred_mirror, uv + bias).rgb + texture(blurred_mirror, uv - bias).rgb) * .295;
	if (blur > .033) {
		vec2 filter_cross = extent * vec2(-1.43, .57);
		vec2 filter_base = mix(uv, plane, .43);
		vec3 edges = texture(blurred_mirror, filter_base + filter_cross).rgb +
		             texture(blurred_mirror, filter_base - filter_cross).rgb;
		soft = mix(soft, edges * .5, .356 * blur);
	}
	vec3 refl = soft;
	if (filter_weight < .994) {
		vec2 filter_near = spread * vec2(.76, 1.21);
		vec3 sharp = texture(mirror, uv).rgb * .51;
		sharp += .245 * (texture(mirror, uv + filter_near).rgb + texture(mirror, uv - filter_near).rgb);
		refl = mix(sharp, refl, filter_weight);
	}
	refl = mix(refl, refl * vec3(.77, .88, 1.08) + vec3(.028, .048, .075), dusk_air);
	if (cove_sheltered > .0) {
		vec2 cove_blur = spread * vec2(1., 4.) * (.84 + abs(grad.y) * 2.3);
		vec3 cove_s = texture(mirror, clamp(uv + cove_blur, .002, .998)).rgb +
		              texture(mirror, clamp(uv - cove_blur, .002, .998)).rgb;
		refl = mix(refl, cove_s * .5, .26 * cove_sheltered);
	}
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
	if (cruise > 0. || active_passage) {
		float spray_sigma = smoothstep(79., 187., t);
		RADIANCE = vec4(vec3(.0), wet * mix(.818 * shroud + .152,
		                                    .147 + .416 * deck * (1. - .33 * cove_sheltered), spray_sigma));
	}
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
	if (cruise == 0. && !active_passage) {
		// Green transmission in sun, cool reflected sky at grazing incidence.
		float beam = smoothstep(-.17, .32, spec.x + .18 * dot(grad, vec2(.6, -.8)));
		float arcade_lit = (1. - under) * (1. - deckShadow) * (1. - shadow);
		float pool = smoothstep(.8, 4.2, dep) * arcade_lit * (1. - foam);
		vec3 trans = mix(vec3(.004, .025, .031), vec3(.01, .062, .052), beam);
		body = mix(body, trans, (.36 - .287 * through) * pool);
		float reflected = clamp(.97 - .36 * cosine, .57, .97);
		refl *= mix(vec3(1.), vec3(.875, .95, .975) * reflected + .133, pool);
		// Integrate Fresnel over the remaining unresolved slope cone.
		float visibility =
		    clamp(mix(cosine, view.y, .365 * blur) + .013 * rough + .025 * local_cone, .008, .991);
		fr = .021 + .952 * pow(1. - visibility, 4.96);
		float mirror_hull = 1. - smoothstep(1.4, 6.5, range);
		fr += .041 * mirror_hull * (1. - foam) * (1. - shadow);
	}
	if (cruise > 0. || active_passage) {
		body = mix(body, mix(vec3(.002, .040, .036), vec3(.003, .031, .047), smoothstep(2600., 5500., q.x)),
		           .84);
		vec3 hue = mix(vec3(.26, .38, .46), vec3(.538, .612, .611), 1. - smoothstep(81., 196., t));
		refl *= hue;
		float bay = 1. - smoothstep(230., 420., length(q - vec2(-350., 262.)));
		body *= mix(vec3(1.), vec3(1.47, 1.29, .96), bay);
		refl *= 1. + bay * .59;
		fr *= .76;
		float basin_inner = smoothstep(280., 420., q.y) * bay;
		body = mix(body, vec3(.009, .044, .017), basin_inner * .84);
		refl *= mix(vec3(1.), vec3(.78, .65, .29), basin_inner);
		float basin_high = smoothstep(15., 21., CAMERA_POSITION_WORLD.y);
		float west = (1. - smoothstep(200., 335., CAMERA_POSITION_WORLD.y)) * smoothstep(-500., -258., q.x);
		float basin_main = (1. - smoothstep(140., 280., CAMERA_POSITION_WORLD.z)) * west;
		body += basin_main * vec3(.012, .008, .002);
		refl += basin_main * vec3(.04, .028, .009);
		body *= 1. - basin_high * bay * .78;
		refl *= 1. - basin_high * bay * .78;
		vec3 solar = normalize(vec3(-.65, .49, .59));
		float lobe = dot(reflect(-view, n), solar);
		float fleck = pow(max(0., lobe), 530.);
		refl += vec3(8., 7.2, 5.9) * fleck * bay;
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
	// (shared with surface466): pale aqua only over sand under a
	// short column; Sydney Cove and the upper river stay opaque.
	float beach =
	    (1. - smoothstep(.7, 3.4, bed_column)) * smoothstep(.12, .55, bed_shelf.b) * (1. - ocean_out);
	float quay_water = (1. - smoothstep(150., 270., abs(q.x + 357.))) * smoothstep(-60., 150., q.y) *
	                   (1. - smoothstep(494., 574., q.y));
	float river = (1. - smoothstep(-5200., -3000., q.x)) * (1. - under);
	float murk = max(river, .8 * quay_water);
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
	float cloud = smoothstep(.285, .715, wide.g * .413 + whitecap_cell.b * .204 + mass.a * .383);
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
	body *= mix(vec3(1.), vec3(.52, .66, .36), .9 * river);
	refl *= mix(vec3(1.), vec3(.84, .92, .72), .7 * river);
	// Shoal water away from the beach line: darker emerald, not pool aqua.
	body *= mix(vec3(1.), vec3(.60, .80, .68), shoal * (1. - beach) * (1. - under));
	body *= mix(vec3(1.), vec3(.52, .80, .62), quay_water * (1. - under));
	ALBEDO = mix(body * (1. - .82 * fr), vec3(.45, .55, .59) * (.48 + grit * .63 + .27 * bubbles), foam);
	EMISSION = refl * (.023 + .656 * fr) * (1. - foam);
	EMISSION += vec3(.0004, .009, .0059) * cloud_plume * cloud_lee * cloud_light * volume * (1. - fr) *
	            (1. - foam) * (1. - shadow);

	float sigma =
	    clamp(.134 + .058 * grit + .061 * rough + (.065 + .089 * rough) * smoothstep(.035, 1.175, wave_px),
	          .138, .428);
	sigma *= 1. - .329 * stream_smooth + .095 * dark;
	ROUGHNESS = mix(sigma * (1. - .34 * calm) + .083 * local_cone * oblique, .62, foam);
	if (cruise > 0. || active_passage) {
		float local_basin = 1. - smoothstep(190., 600., length(q - vec2(-326., 267.)));
		float basin_shore = smoothstep(135., 405., CAMERA_POSITION_WORLD.z) * local_basin;
		float midday = smoothstep(181., 191., t) * (1. - smoothstep(225., 255., t));
		EMISSION += vec3(.018, .019, .009) * local_basin * midday * (.62 + grit * .63);
		EMISSION += vec3(.004, .007, .001) * basin_shore * (1. - foam);
		EMISSION *= vec3(1., 1. - .16 * basin_shore, 1. - .43 * basin_shore);
	}
	if (cruise > 0. || active_passage) {
		float inland = 1. - smoothstep(0., 250., length(q - vec2(-335., 370.)));
		ALBEDO *= mix(vec3(1.), vec3(.91, .92, .75), inland);
		EMISSION *= mix(vec3(1.), vec3(.84, .92, .68), inland);
		if (t < 1.8352) {
			float foam_open = 1. - smoothstep(.065, .819, foam);
			EMISSION *= mix(vec3(1.), vec3(.924, .847, .727), foam_open);
			ALBEDO *= mix(vec3(.87, 1., 1.06), vec3(.773, .812, .711), foam_open);
		}
	}
	SPECULAR = .21;
	if (cruise > 0. || active_passage) {
		float wake_harbour = 1. - smoothstep(220., 1000., length(q - vec2(6060., -1480.)));
		vec2 dp = q - vec2(6073., -1479.);
		vec2 wake_bay = vec2(dot(dp, vec2(.97865, -.20552)), dot(dp, vec2(.20552, .97865)));
		vec2 wake_edge = abs(wake_bay - vec2(11., 0.)) - vec2(11., 7.72);
		float sheltered =
		    1. -
		    smoothstep(-.35, 3.1, length(max(wake_edge, vec2(0.))) + min(max(wake_edge.x, wake_edge.y), 0.));
		float sunlight = 1. - smoothstep(17., 113., length(dp));
		ALBEDO = mix(ALBEDO, ALBEDO * vec3(.72, 1.06, .79), wake_harbour);
		ALBEDO = mix(ALBEDO, vec3(.005, .049, .028) * (.52 + .95 * grit), sunlight * .67);
		EMISSION *= mix(vec3(1.), vec3(.67, .79, .52), sunlight);
		ALBEDO *= 1. - sheltered * .86;
		EMISSION *= 1. - sheltered * .81;
		if (t >= 1800.) {
			float quay = smoothstep(305., 437., q.y) * (1. - smoothstep(0., 560., q.x));
			float bridge = smoothstep(2800., 2930., t);
			float moving = 1. - smoothstep(190., 385., length(q - ferry.xy));
			ALBEDO *= mix(vec3(1.), vec3(.8, .94, .7), bridge * (1. - foam));
			EMISSION *= mix(vec3(1.), vec3(.81, .85, .74), bridge * (1. - foam));
			ALBEDO *= 1. - .36 * quay;
			EMISSION *= 1. - .34 * quay;
			EMISSION += vec3(.36, .39, .38) * foam * moving;
			vec2 shelter_delta = q - ferry.xy;
			float shelter_beam = abs(dot(shelter_delta, vec2(ferry.w, -ferry.z)));
			float shelter_axis = dot(shelter_delta, ferry.zw);
			float shelter_hull = (1. - smoothstep(4., 10., shelter_beam + grad.x * 5.)) *
			                     (1. - smoothstep(15., 24., abs(shelter_axis) + grad.y * 6.));
			ALBEDO *= 1. - shelter_hull * .67 * (1. - foam);
			EMISSION *= 1. - shelter_hull * .56 * (1. - foam);
			float spray_jet = exp(-pow(length(q - vec2(4346., 1324.)) * .035, 2.)) *
			                  smoothstep(2023., 2037., t) * (1. - smoothstep(2044., 2060., t));
			EMISSION += vec3(.044, .16, .086) * spray_jet * (.3 + grit);
		}
		if (t > 3000.) {
			float ease = smoothstep(3000., 3035., t);
			float pier_port = 1. - smoothstep(42., 144., length(q - vec2(-464., -838.)));
			float liner_east = smoothstep(4400., 4540., t);
			float liner_blue = smoothstep(4900., 5090., t);
			float liner_wind = clamp(.52 + grad.y * 1.12, .0, 1.);
			vec2 local_liner = q - vec2(-422., 78.);
			float liner_shade = (1. - smoothstep(13., 39., abs(dot(local_liner, vec2(.984, .179))))) *
			                    (1. - smoothstep(137., 166., abs(local_liner.y)));
			ALBEDO *=
			    mix(vec3(1.), vec3(.58, 1.08, 1.68), liner_blue) * (1. - .56 * liner_east * liner_shade);
			EMISSION += liner_east * (1. - foam) * (vec3(.002, .022, .032) * liner_wind + refl * .18 * fr);
			vec2 liner_wash = q - CAMERA_POSITION_WORLD.xz;
			float liner_froth = exp(-abs(liner_wash.x + .24 * liner_wash.y) * .12) *
			                    smoothstep(8., 30., -liner_wash.y) *
			                    (1. - smoothstep(31., 86., -liner_wash.y));
			EMISSION += vec3(.36, .66, .54) * smoothstep(4960., 4980., t) *
			            (1. - smoothstep(4990., 5010., t)) * liner_froth * liner_wind;
			float sun = 1. - smoothstep(3130., 3210., t);
			vec2 pier_warp = (q - vec2(-461., -850.));
			vec2 is_pier = abs(vec2(dot(pier_warp, vec2(.745, .667)), dot(pier_warp, vec2(-.667, .745)))) -
			               vec2(15.5, 5.3);
			float shade_pier = 1. - smoothstep(0., 4., length(max(is_pier, vec2(0.))) + grad.y * 1.15);
			ALBEDO *= mix(vec3(1.), vec3(1.14, 1.48, 1.12), ease * (1. - foam));
			EMISSION += vec3(.015, .019, .018) * ease * (1. - foam);
			EMISSION += refl * (.061 + .48 * fr) * ease * (.54 + .46 * pier_port);
			ALBEDO *= 1. - .8 * shade_pier;
			EMISSION *= 1. - .84 * shade_pier;
			vec3 pier_glint = normalize(vec3(-.29, .45, -.84));
			EMISSION +=
			    vec3(2.7, 2.6, 2.41) * ease * sun * pow(max(0., dot(reflect(-view, n), pier_glint)), 288.);
		}
		float wake_sea = smoothstep(1000., 1060., t) * (1. - .64 * smoothstep(1505., 1535., t));
		vec3 star = normalize(vec3(-.61, .4, .61));
		float flash = pow(max(dot(reflect(-view, n), star), 0.), 682.);
		EMISSION += wake_sea * (1. - sheltered) * (vec3(.006, .005, .003) + vec3(2.4, 2.2, 1.7) * flash);
	}
	if (cruise > 0. || active_passage) {
		float rose = 1. - smoothstep(490., 1130., length(CAMERA_POSITION_WORLD.xz - vec2(4418., 1454.)));
		float local_channel = 1. - smoothstep(30., 139., length(q - vec2(4410., 1452.)));
		float swirling = clamp(.18 + 1.33 * grit * .55 + .32 * bubbles, 0., 1.);
		vec2 channel_jet = q - passing.xy;
		float channel_behind = -dot(channel_jet, passing.zw);
		float channel_across = abs(dot(channel_jet, vec2(passing.w, -passing.z)));
		float channel_churn =
		    band((channel_across - 3.2 + 2.2 * (bubbles - .5)) / (1.94 + .065 * max(channel_behind, 0.)));
		float disturbed = channel_churn * smoothstep(12., 20., channel_behind) *
		                  (1. - smoothstep(26., 104., channel_behind));
		ALBEDO *= mix(vec3(1.), vec3(1.48, 1.17, .88), rose);
		EMISSION += rose * (vec3(.011, .005, .001) + vec3(.006, .023, .007) * local_channel) * swirling;
		EMISSION += rose * disturbed * swirling * vec3(.24, .36, .29) *
		            (.28 + 1.54 * smoothstep(.22, .78, frothDensity));

		if (t > 4380. && t < 4550.) {
			vec2 wharf_bridge = q - vec2(-428., -501.);
			float wharf_span = abs(dot(wharf_bridge, vec2(.886, .463)));
			float wharf_deep = (1. - smoothstep(28., 93., wharf_span)) * smoothstep(4400., 4462., t) *
			                   (1. - smoothstep(4486., 4530., t));
			ALBEDO *= 1. - .59 * wharf_deep;
			EMISSION *= 1. - .64 * wharf_deep;
		}
		if (t > 5400.) {
			float wharf_north = smoothstep(5400., 5440., t);
			vec2 wharf_pier = cove_quay - vec2(0., 28.5 * manly_approach);
			vec2 sky_angle = mat2(vec2(.9393727128, -.3428978075), vec2(.3428978075, .9393727128)) * view.xz;
			float cove = 1. - smoothstep(100., 470., length(wharf_pier));
			// The roof stops at local x=41 m and the wooden pile line at 15 m.
			// The previous one-sided test extended the deck into open water.
			float east_edge = 1. - smoothstep(41., 64., wharf_pier.x + grad.x * 4.);
			float canopy = east_edge * smoothstep(-11., 14., wharf_pier.x + grad.x * 4.) *
			               (1. - smoothstep(71., 119., abs(wharf_pier.y - 25.)));
			vec2 wharf_local = q - ferry.xy;
			float wharf_long = dot(wharf_local, ferry.zw);
			float wharf_side = abs(dot(wharf_local, vec2(ferry.w, -ferry.z)));
			float wharf_hull =
			    (1. - smoothstep(6., 14., wharf_side)) * (1. - smoothstep(25., 38., abs(wharf_long)));
			float wharf_deep = max(wharf_hull * .92, canopy * .84) * cove;
			wharf_deep = max(wharf_deep, cove * .59 * (1. - smoothstep(6., 62., wharf_pier.y)));
			vec2 cove_right = vec2(ferry.w, -ferry.z);
			float cove_cross = dot(wharf_local, cove_right) + grad.x * 4.7;
			float cove_reflected = (1. - smoothstep(5., 10., abs(cove_cross))) *
			                       smoothstep(24., 32., wharf_long) * (1. - smoothstep(32., 61., wharf_long));
			float cove_dark =
			    east_edge * (1. - smoothstep(0., 6.,
			                                 length(vec2(max(0., 14. - wharf_pier.x),
			                                             max(0., abs(wharf_pier.y - 24.) - 67.)))));
			wharf_deep =
			    max(wharf_deep, max(cove_reflected * (.73 - .64 * manly_approach), cove_dark * .93) * cove);
			float wharf_ripple = clamp(.56 + grad.x * .92 + grad.y * .48, .0, 1.);
			ALBEDO *= mix(vec3(1.), vec3(.69, .74, .57), wharf_north) * (1. - wharf_deep);
			EMISSION *= mix(vec3(1.), vec3(.54, .54, .61), wharf_north) * (1. - wharf_deep);
			EMISSION += wharf_north * (1. - wharf_deep) * (.08 + .4 * fr) * refl * wharf_ripple;
			EMISSION += wharf_north * (1. - foam) * (1. - wharf_deep) * vec3(.014, .024, .011) * wharf_ripple;
			float cove_wall = east_edge * smoothstep(1., 16., wharf_pier.x) *
			                  (1. - smoothstep(64., 120., abs(wharf_pier.y)));
			EMISSION *= 1. - cove_wall * cove * .38;
			ALBEDO *= 1. - cove_wall * cove * .37;
			float cove_shimmer = clamp(.16 + grad.y * .88 + .32 * grit, 0., 1.);
			// Tide-green lee and interrupted reflection of the ferry hull and cream bridge.
			float ferry_shelter =
			    smoothstep(10., 25., wharf_pier.y) * (1. - smoothstep(65., 96., wharf_pier.y));
			float ferry_near = 1. - smoothstep(23., 91., length(wharf_pier - vec2(0., 19.)));
			float pier_shade = east_edge * smoothstep(-6., 15., wharf_pier.x) * ferry_shelter;
			float ferry_line = smoothstep(-6., 8., wharf_pier.x);
			float ferry_facet = clamp(.48 + grad.x * .91 + .46 * grad.y, 0., 1.);
			vec2 current = vec2(dot(wharf_local, ferry.zw), dot(wharf_local, cove_right));
			float ferry_wake = 1. - smoothstep(4., 10., abs(current.y + grad.x * 14.));
			float ferry_sheen =
			    smoothstep(26., 38., current.x) * (1. - smoothstep(45., 85., current.x)) * ferry_wake;
			ALBEDO *= mix(vec3(1.), vec3(1.04, 1.17, .74), ferry_near * ferry_line);
			EMISSION *= mix(vec3(1.), vec3(1.14, 1.20, .77), ferry_near * ferry_line);
			EMISSION += ferry_near * ferry_line * vec3(.008, .018, .006) * (.71 + .58 * ferry_facet) *
			            (1. - pier_shade);
			EMISSION += ferry_sheen * (1. - manly_approach) * vec3(.069, .053, .012) *
			            smoothstep(.31, .8, ferry_facet);
			ALBEDO *= 1. - .65 * pier_shade;
			EMISSION *= 1. - .70 * pier_shade;

			// Cull apron and post calculations outside the local support of all masks.
			if (cove > 0. || cove_reflected > 0.) {
				float cafe_shade = (1. - smoothstep(11., 19., abs(wharf_pier.x - 1. + grad.x * 4.))) *
				                   (1. - smoothstep(9., 17., abs(wharf_pier.y + 51. + grad.y * 3.)));
				float cafe_cove = (1. - smoothstep(17., 63., abs(wharf_pier.x))) *
				                  (1. - smoothstep(21., 52., abs(wharf_pier.y + 23.))) *
				                  (1. - smoothstep(-3., 3., wharf_pier.y));
				ALBEDO *= 1. - cafe_shade * .33;
				EMISSION *= 1. - cafe_shade * .35;
				EMISSION +=
				    cafe_cove * (1. - cafe_shade * .88) * vec3(.011, .039, .026) * (.46 + .57 * wharf_ripple);
				float cafe_depth = smoothstep(9., 36., -wharf_pier.y + grad.x * 5.);
				float cafe_dock = smoothstep(6., 15., wharf_pier.x + grad.y * 3.);
				float cafe_occlusion = cafe_cove * clamp(.36 * cafe_depth + .36 * cafe_dock, .0, .98);
				ALBEDO *= 1. - cafe_occlusion;
				EMISSION *= 1. - cafe_occlusion;
				EMISSION += vec3(.004, .014, .011) * cafe_cove * (1. - smoothstep(38., 54., -wharf_pier.y));
				SPECULAR *= 1. - .49 * cafe_occlusion;
				ROUGHNESS = mix(ROUGHNESS, .46, cafe_occlusion);
				float cafe_under = cafe_shade * smoothstep(25., 39., -wharf_pier.y);
				ALBEDO *= 1. - .36 * cafe_under;
				EMISSION *= 1. - .44 * cafe_under;
				float cafe_column = exp(-pow(abs((wharf_pier.x - 14.8 + grad.x * 4.) / .84), 2.)) *
				                    (1. - smoothstep(12., 22., abs(wharf_pier.y + 21.)));
				EMISSION += cafe_column * vec3(.068, .064, .051) * wharf_ripple;
				if (cafe_cove > .001 && wharf_pier.x > 0.) {
					vec2 to_wall = vec2(14.63 - wharf_pier.x, 0.);
					float ray_dist = max(0., to_wall.x) / max(.08, -sky_angle.x);
					float reflected_z = wharf_pier.y - ray_dist * (sky_angle.y + grad.y * 1.09);
					float reflected_height = ray_dist * max(.0, view.y + .64 * grad.x);
					float near_post = min(
					    min(abs(reflected_z + 35.), abs(reflected_z + 28.)),
					    min(abs(reflected_z + 21.), min(abs(reflected_z + 15.7), abs(reflected_z + 10.92))));
					float ghosts = (1. - smoothstep(.11, .47, near_post)) *
					               smoothstep(1.2, 2.1, reflected_height) *
					               (1. - smoothstep(4.73, 6.2, reflected_height));
					EMISSION += vec3(.18, .159, .126) * ghosts * cafe_cove *
					            smoothstep(.09, .48, -sky_angle.x) * (.21 + .89 * wharf_ripple);
				}

				float harbour_berth =
				    (1. - smoothstep(26., 94., wharf_pier.y)) * smoothstep(1., 12., wharf_pier.y) * cove;
				float dock = smoothstep(5., 15., wharf_pier.x + grad.x * 5.) * harbour_berth;
				float harbour_lee = smoothstep(-14., 4., wharf_pier.x) * harbour_berth;
				vec3 harbour_tint = mix(vec3(1.), vec3(1.02, 1.01, .91), harbour_lee);
				ALBEDO *= harbour_tint;
				EMISSION *= harbour_tint;
				float harbour_chop = clamp(.52 + grad.y * 2.2 + grad.x * .49, .0, 1.);
				EMISSION +=
				    harbour_lee * vec3(.011, .019, .012) * (.22 + .97 * harbour_chop) * (1. - dock * .77);
				EMISSION += cove_reflected * vec3(.056, .028, .006) * harbour_chop;
				float harbour_fold =
				    mix(1., .69 + .62 * harbour_chop, harbour_berth * (1. - .71 * harbour_lee));
				EMISSION *= harbour_fold;
				EMISSION += vec3(.007, .013, .008) * dock;
				EMISSION *= mix(vec3(1.), vec3(.96, 1.17, .67), dock);
				ALBEDO *= mix(vec3(1.), vec3(.91, 1.08, .58), dock);
				ALBEDO *= harbour_fold;
				float harbour_coast = smoothstep(-11., 3., wharf_pier.x) * harbour_berth;
				vec3 quiet = mix(vec3(1.), vec3(.73, .67, .51), harbour_coast);
				EMISSION *= quiet;
				ALBEDO *= quiet;
				EMISSION += harbour_berth * (1. - harbour_coast) * vec3(.006, .001, .0);
				EMISSION += dock * vec3(.004, .008, .002);

				EMISSION += cove * cove_reflected * cove_shimmer * vec3(.009, .028, .009);
				ALBEDO *= mix(vec3(1.), vec3(.91, .9, .88), cove);
				EMISSION *= mix(vec3(1.), vec3(.9, .92, .94), cove);
			}
		}
	}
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
	if (stern_view > .0 && local_dock.y > 2. && local_dock.y < 100.) {
		float dock_rim = smoothstep(-31., -8., local_dock.x) * (1. - smoothstep(4., 13., local_dock.x));
		float dock_ripple = smoothstep(.51, .85, grit + .59 * grad.x + .67 * grad.y);
		float dock_fade = smoothstep(2., 14., local_dock.y) * (1. - smoothstep(63., 100., local_dock.y));
		EMISSION += stern_view * dock_rim * dock_fade *
		            (vec3(.005, .009, .012) + dock_ripple * vec3(.049, .066, .082));
	}
	// Two passing launches in Manly Cove. Fixed coordinates in metres.
	if (t > 6181. && t < 6223.) {
		for (int tender_j = 0; tender_j < 2; tender_j++) {
			vec4 tender_pos = tender_j == 0 ? white_tender : blue_tender;
			vec2 tender_rel = q - tender_pos.xy;
			float tender_back = -dot(tender_rel, tender_pos.zw);
			float tender_span = abs(dot(tender_rel, vec2(tender_pos.w, -tender_pos.z)));
			if (tender_back < -4.5 || tender_back > 62. || tender_span > 14.)
				continue;
			vec3 tender_chop = texture(waves, .165 * q + vec2(.064, .046) * t).rgb;
			float tender_age = max(.0, tender_back - 3.);
			vec2 breaker_footprint =
			    q + vec2(.193, -.138) * (t - 6202.) + .66 * (a.xy - .5) + .49 * (b.xy - .5);
			vec4 peel =
			    textureLod(turbulence_map, breaker_footprint / vec2(34., 59.), max(0., wash_mip - 4.42));
			vec4 breaker_film =
			    textureLod(foam_noise, (turn() * breaker_footprint) / 10.625, max(.0, wash_mip - .948));
			float tender_warp =
			    (tender_chop.x - .5) * .85 + (bubbles - .5) * .86 + (peel.b - .5) * (.87 + .039 * tender_age);
			tender_span = abs(dot(tender_rel, vec2(tender_pos.w, -tender_pos.z)) + tender_warp * .713);
			float head = band((tender_span - 1.1 + .21 * tender_warp) / .46) *
			             smoothstep(-3.1, .0, tender_back) * (1. - smoothstep(2., 4., tender_back));
			float tender_stern = band((tender_span + .29 * tender_warp) / (.78 + tender_age * .027)) *
			                     smoothstep(2.63, 3.81, tender_back);
			float tender_rim = band((tender_span + .44 * tender_warp - 1.13 - tender_age * .184) /
			                        (.46 + tender_age * .029)) *
			                   smoothstep(-2., 5., tender_back);
			float tender_bubbles = smoothstep(
			    .318, .654, .34 * peel.g + .23 * tender_chop.z + .19 * bubbles + .24 * frothDensity);
			float flake = smoothstep(.22, .421, .42 * breaker_film.r + .31 * breaker_film.g + .27 * peel.b);
			float tender_trail = (head * .95 + tender_stern * .882 + tender_rim * .62) *
			                     (.146 + .56 * tender_bubbles + .68 * flake);
			float decay = 1. - smoothstep(4., tender_j == 0 ? 61. : 28., tender_age);
			float tender_foam = clamp(tender_trail * decay * (tender_j == 0 ? 1. : .57), 0., 1.);
			float tender_cover =
			    (1. - smoothstep(.94, 1.97, tender_span)) * (1. - smoothstep(2.4, 4.32, abs(tender_back)));
			ALBEDO = mix(ALBEDO * (1. - .47 * tender_cover), vec3(.55, .76, .84), .84 * tender_foam);
			EMISSION = mix(EMISSION * (1. - .62 * tender_cover), vec3(.67, .79, .84), tender_foam);
		}
	}
	// Project the reflected ray in the moving express frame.
	if (passing.x > 6100. && passing.x < 6410. && t > 6199. && t < 6296.) {
		vec2 sideways = vec2(passing.w, -passing.z);
		vec2 lens_film = q - passing.xy;
		vec2 vessel_rel = vec2(dot(lens_film, sideways), dot(lens_film, passing.zw));
		vec2 eye = vec2(dot(view.xz, sideways), dot(view.xz, passing.zw));
		float aft_vessel = -vessel_rel.y;
		float vessel_width = abs(vessel_rel.x);
		float vessel_in = smoothstep(6210., 6236., t);
		float vessel_local = smoothstep(6220., 6236., t) * (1. - smoothstep(6254., 6264., t));
		float rate = clamp((t - 6210.) / 36., 0., 1.);
		float vessel_t = t - 6246.;
		float vessel_dist = length(vessel_rel);
		ALBEDO *= mix(vec3(1.), vec3(.56, .71, .88), vessel_local);
		EMISSION *= mix(vec3(1.), vec3(.63, .74, .85), vessel_local);
		if (vessel_dist < 190.) {
			vec2 world = vec2(vessel_rel.x, cove_quay.y - 174.);
			vec4 patches = texture(waves, world * vec2(.072, .046) + vec2(.093, -.071) * vessel_t);
			vec4 vessel_bubbles = texture(waves, world * .41 + grad * .33 + vec2(-.116, .243) * vessel_t);
			vec4 vessel_lobe =
			    texture(waves, world * vec2(.21, .102) + patches.xy * .34 + vec2(.09, -.29) * vessel_t);
			vec2 breaker_chart = q + vec2(.123, -.161) * vessel_t + .66 * (a.xy - .5) + .191 * (c.xy - .5);
			vec4 breaker_curl =
			    textureLod(turbulence_map, breaker_chart / vec2(61.53, 47.8), max(.0, wash_mip - 4.758));
			vec4 skin = textureLod(foam_noise, turn() * breaker_chart / 13.48, max(.0, wash_mip - 1.25));
			float breaker_pocket = smoothstep(.262, .534, .51 * skin.g + .29 * breaker_curl.g + .2 * skin.r);
			float branch = .77 * (breaker_curl.b - .5) + .23 * (breaker_curl.g - .5);
			float vessel_warp =
			    (patches.y - .5) * 2.28 + (vessel_lobe.z - .5) * 1.21 + (vessel_bubbles.g - .5) * .58;
			float vessel_lee = max(0., aft_vessel - 14.);
			float offset_vessel =
			    .073 * vessel_lee + sin(vessel_lee * .38) * .17 + vessel_warp * (1.43 + .025 * vessel_lee);
			float breaker_side = abs(vessel_rel.x + branch * (1.63 + .031 * vessel_lee));
			float vessel_rim = breaker_side - offset_vessel + 1.18 * (skin.a - .5);
			float vessel_age = smoothstep(11.6, 18., aft_vessel) * (1. - smoothstep(55., 180., aft_vessel));
			float vessel_jet = band((vessel_rim - 3.12) / (1.03 + .041 * vessel_lee)) * vessel_age;
			float vessel_tide = .52 * patches.z + .28 * vessel_bubbles.r + .20 * vessel_lobe.x;
			float spume = .12 + 1.02 * smoothstep(.37, .64, vessel_tide + .17 * (vessel_bubbles.g - .5));
			float vessel_core = band((vessel_width + vessel_warp) / (2.5 + .067 * vessel_lee)) * vessel_age *
			                    smoothstep(12., 29., aft_vessel);
			float curtain = smoothstep(-16., -13.25, aft_vessel) * (1. - smoothstep(-10., 1., aft_vessel));
			float vessel_flare = smoothstep(10., 16., -aft_vessel);
			float vessel_waterline = 4.37 - .86 * vessel_flare;
			float vessel_lip =
			    band((vessel_width - vessel_waterline - .17 + .31 * vessel_warp) / (.19 + .17 * curtain));
			vessel_lip *= smoothstep(-16.1, -14.7, aft_vessel) * (1. - smoothstep(13., 16., aft_vessel));
			float vessel_wave =
			    band((vessel_width - 4.05 - .16 * max(0., aft_vessel + 11.) + .61 * vessel_warp) /
			         (.29 + .023 * max(0., aft_vessel + 10.)));
			vessel_wave *= smoothstep(-16., -8., aft_vessel) * (1. - smoothstep(1., 66., aft_vessel));
			float vessel_boil = band((vessel_rim - 3.94) / 1.51) * smoothstep(9.8, 15., aft_vessel) *
			                    (1. - smoothstep(16., 24., aft_vessel));
			float vessel_wash = (vessel_jet * .858 + vessel_core * .448 + vessel_boil * 1.45 +
			                     vessel_lip * (.77 + .84 * curtain) + vessel_wave * .47) *
			                    spume;
			float vessel_film = clamp(vessel_wash * (1. - .97 * smoothstep(38., 168., aft_vessel)) *
			                              vessel_in * (.7 + .62 * vessel_bubbles.w),
			                          0., 1.);
			float breaker_age = smoothstep(12., 48., aft_vessel);
			vessel_film *=
			    mix(.688 + .48 * breaker_pocket,
			        .062 + .615 * breaker_pocket + .38 * smoothstep(.365, .613, breaker_curl.r), breaker_age);
			float breaker_crest = band((breaker_side - 4.7 - .176 * vessel_lee + .66 * vessel_warp) /
			                           (.657 + .024 * vessel_lee)) *
			                      vessel_age;
			float breaker_front = (.78 + .16 * breaker_curl.g + .06 * a.b) * breaker_crest *
			                      (1. - smoothstep(22., 148., aft_vessel));
			vessel_film = clamp(vessel_film + .24 * breaker_front * breaker_pocket, 0., 1.);
			ALBEDO *= 1. - .38 * breaker_front;
			EMISSION *= 1. - .29 * breaker_front;
			float vessel_edge = max(vessel_width - vessel_waterline, 0.);
			float vessel_travel = vessel_edge / max(.23, abs(eye.x));
			float zhit = vessel_rel.y - vessel_travel * (eye.y + grad.y * .86);
			float vessel_height = vessel_travel * max(.0, view.y + grad.x * .32 + grad.y * .24);
			float vessel_hull = (1. - smoothstep(12., 16.4, abs(zhit))) *
			                    (1. - smoothstep(2.7, 5.7, vessel_height)) * smoothstep(.21, .49, abs(eye.x));
			float vessel_angle = band((zhit - .27) / 6.7);
			float vessel_flash = band((vessel_height - 1.43) / 1.13) * vessel_angle * vessel_hull;
			float shard =
			    smoothstep(.46, .626, .54 * vessel_bubbles.x + .33 * vessel_lobe.z + .13 * patches.z);
			vec3 vessel_reflected =
			    mix(vec3(.001, .024, .111), vec3(.051, .065, .107), smoothstep(.19, 2.08, vessel_height));
			float vessel_glimmer =
			    vessel_flash * (.17 + .59 * shard + pow(shard, 5.) * 3.6 * smoothstep(.25, .92, abs(eye.x)));
			ALBEDO *= 1. - .49 * vessel_hull;
			EMISSION =
			    mix(EMISSION, vessel_reflected, .61 * vessel_hull) + vec3(1., .73, .49) * vessel_glimmer;
			// Two churning jets close to the transom. Tiny entrained bubbles
			// give the older trail a diffuse return below the broken upper layer.
			float old = smoothstep(25., 77., aft_vessel);
			float seabed_trail = clamp(.78 * vessel_jet + .41 * vessel_core + .34 * breaker_front, 0., 1.);
			float seabed_layer = seabed_trail * old * vessel_in * (.48 + .86 * breaker_pocket);
			EMISSION += seabed_layer * vec3(.009, .036, .041);
			ALBEDO = mix(ALBEDO, vec3(.036, .182, .20), clamp(.28 * seabed_layer, 0., .69));
			vessel_film *= 1. - old * (.89 + .10 * breaker_curl.b);
			vessel_film *= 1. - .617 * smoothstep(76., 134., aft_vessel);
			ALBEDO = mix(ALBEDO, vec3(.51, .68, .73), vessel_film);
			EMISSION = mix(EMISSION, vec3(.61, .82, .87) * (.59 + .66 * vessel_bubbles.z), vessel_film);
		}
	}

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

	// Open reach of the return channel, also visible from the player camera.
	float shore_reach = (1. - smoothstep(1250., 1820., abs(q.x - 4540.))) *
	                    (1. - smoothstep(1650., 2460., abs(q.y + 2660.))) * smoothstep(2800., 4240., q.x);
	if (shore_reach > 0.) {
		float rip = clamp(dot(grad, vec2(.8, 1.25)), -.59, .59);
		vec3 shore_hue = vec3(.73, .87, .88) * (1. + rip * .39);
		vec3 shore_filter = mix(vec3(1.), shore_hue, shore_reach * (1. - smoothstep(.06, .51, foam)));
		float cloud_pocket = (1. - smoothstep(380., 890., length(q - vec2(4700., -2350.)))) *
		                     (1. - smoothstep(21., 65., dist));
		shore_filter *= mix(vec3(1.), vec3(.89, .97, .81), cloud_pocket);
		// Distant grazing reflection carries more sky blue. Keep foam independent.
		float glazing_long = smoothstep(38., 98., dist);
		vec3 glazing_tint = mix(vec3(.966, .934, .926), vec3(1.093, 1.042, 1.108), glazing_long);
		shore_filter *= mix(vec3(1.), glazing_tint,
		                    (1. - smoothstep(660., 1520., length(q - vec2(4480., -2310.)))) *
		                        (1. - smoothstep(.08, .6, foam)));
		EMISSION *= shore_filter;
		ALBEDO *= shore_filter;
	}
	float fair = (1. - smoothstep(690., 1280., abs(q.x - 2200.))) *
	             (1. - smoothstep(430., 1160., abs(q.y + 410.))) * smoothstep(6993., 7003., t);
	if (fair > .001) {
		float tower_chop = clamp(dot(grad, vec2(1.08, .38)), -.61, .68);
		// Compress grazing-wave troughs while preserving glints and the wake.
		float grazing = 1. - smoothstep(.067, .221, abs(view.y));
		float tower_spec = clamp(.909 + tower_chop * (1.82 + .56 * grazing), .34, 2.07);
		float tower_size = 1. - smoothstep(50., 220., dist);
		float tower_wind = fair * (1. - smoothstep(.06, .46, foam)) * tower_size;
		ALBEDO *= mix(1., tower_spec, tower_wind);
		EMISSION *= mix(1., tower_spec, tower_wind);
		vec3 city_scatter = mix(vec3(.98, .965, .895), vec3(1.19, 1.185, 1.245), grazing);
		// Windward faces east of the headland carry more of the bright sky.
		float city_east = smoothstep(2930., 3210., q.x);
		float city_basin = 1. - smoothstep(2160., 2740., q.x);
		city_scatter *= mix(vec3(.977, .972, .984), vec3(1.27, 1.18, 1.205), city_east) *
		                mix(vec3(1.), vec3(.86, .903, .923), city_basin);
		EMISSION *= mix(vec3(1.), city_scatter, tower_wind);
		ALBEDO *= mix(vec3(1.), city_scatter, tower_wind);
	}
	// Shorter fetch inside the bridge and the lower harbour.
	float flybridge_inner = smoothstep(7174., 7221., t) * (1. - smoothstep(1050., 1630., q.x)) *
	                        (1. - smoothstep(920., 1560., abs(q.y + 375.)));
	if (flybridge_inner > .001) {
		float flybridge_f = 1. - smoothstep(.06, .45, foam);
		float flybridge_shore = smoothstep(.055, .19, abs(view.y));
		vec3 flybridge_filter = mix(vec3(1.09, 1.09, 1.13), vec3(.956, 1., .99), flybridge_shore);
		float flybridge_facet = clamp(1. + dot(grad, vec2(.74, .61)), .69, 1.35);
		// Wind-facing facets pick up a cooler, less coherent reflection at a distance.
		float gleam = 1. - smoothstep(.048, .17, abs(view.y));
		float basin_exposure = smoothstep(600., 1000., q.x) * (1. - smoothstep(1000., 1330., q.x));
		vec3 veil = vec3(.064, .147, .214);
		float haze = flybridge_inner * flybridge_f * gleam * (.23 + .1 * basin_exposure);
		EMISSION = mix(EMISSION, veil * (.93 + dot(grad, vec2(.96, .47))), haze);
		float flybridge_west = 1. - smoothstep(235., 610., q.x);
		flybridge_filter *= mix(vec3(1.), vec3(.91, .901, .881), flybridge_west);
		float stern_basin = smoothstep(7220., 7264., t) * (1. - smoothstep(610., 900., q.x)) *
		                    smoothstep(.069, .185, abs(view.y));
		flybridge_filter *= mix(vec3(1.), vec3(.978, .916, .822), stern_basin);
		vec3 flybridge_tint =
		    mix(vec3(1.), flybridge_filter * flybridge_facet, flybridge_inner * flybridge_f);
		EMISSION *= flybridge_tint;
		ALBEDO *= flybridge_tint;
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
	if (inner > 0.) {
		vec3 pontoon_water = mix(vec3(1.), vec3(.87, .995, .76), inner * (1. - smoothstep(.035, .29, foam)));
		ALBEDO *= pontoon_water * (1. - .68 * occlusion);
		EMISSION *= pontoon_water * (1. - .62 * occlusion);
		EMISSION += inner * (1. - occlusion) * vec3(.005, .003, .004);
		if (quay_traffic && q.y > 255.) {
			float quay_calm = inner * smoothstep(255., 398., q.y) * (1. - smoothstep(.03, .29, foam));
			// Preserve high reflectance on sunlit glazing and painted hulls.
			float glint = smoothstep(.12, .73, dot(quay_mirror, vec3(.21, .72, .07)));
			vec3 reflection = min(quay_mirror, vec3(1.75)) * (.014 + .070 * fr + .038 * glint);
			EMISSION += quay_calm * vec3(.004, .010, .004) * (1. - .6 * occlusion);
			EMISSION += quay_calm * reflection * vec3(1., .91, .86) * (1. - .35 * occlusion);
			// Near-field attenuation beneath the twin hulls and apron overhang.
			float mooring_lee = (1. - smoothstep(.45, 4.4, hull_gap + grad.y * .53)) * quay_calm;
			float mooring_under = quay_calm * max(tunnel, 1. - smoothstep(.15, 1.47, pier_gap));
			float mooring_aft = 1. - smoothstep(-14.5, -11.8, berth.y);
			float pier_side = smoothstep(1.63, 5.7, berth.x) * (1. - mooring_aft);
			float shadow_side = (1. - smoothstep(-6., -3., berth.x)) * (1. - mooring_aft);
			float mooring_contact = max(mooring_lee * (1. - .35 * mooring_aft), mooring_under);
			float shimmer = clamp(.89 + grad.x * 2.97 + grad.y * 2.1 + .39 * (grit - .5), .23, 1.93);
			float mooring_shoal = quay_calm * (1. - smoothstep(9., 25., hull_gap)) * (1. - .91 * occlusion);
			// Diffuse return from the shallow basin, with direct light cut off under the deck.
			vec3 green = vec3(.038, .053, .025) * shimmer;
			EMISSION = EMISSION * mix(vec3(1.), vec3(1., .91, .64), mooring_shoal) + green * mooring_shoal;
			EMISSION += green * quay_calm * pier_side * (1. - smoothstep(6., 13., hull_gap)) * .37;
			EMISSION *= 1. - .935 * mooring_contact;
			float mooring_shade = quay_calm * shadow_side * (1. - smoothstep(1.4, 4., hull_gap));
			EMISSION *= mix(vec3(1.), vec3(.52, .62, .45), mooring_shade);
			ALBEDO *= 1. - .46 * mooring_shade;
			ALBEDO *= 1. - .88 * mooring_contact;
			SPECULAR *= 1. - .78 * mooring_under;
			ROUGHNESS = mix(ROUGHNESS, .40, mooring_contact * .63);
			// Short, broken reflection of the light quay edge. Never paint through foam or an occluder.
			float mooring_wall = smoothstep(451., 467., q.y) * (1. - smoothstep(481., 490., q.y)) *
			                     (1. - occlusion) * quay_calm;
			EMISSION += mooring_wall * (1. - mooring_contact) * min(quay_mirror, vec3(1.3)) *
			            vec3(.076, .069, .064) * shimmer;
			// Solve the reflected ray against the white mooring posts, with wave roughness.
			vec3 quay_r = reflect(-view, n);
			vec2 quay_az = normalize(quay_r.xz + vec2(.00001));
			vec2 piles[5] = vec2[5](vec2(-322.46, 433.), berth_post, vec2(-362.6, 403.),
			                        vec2(-343.29, 402.46), vec2(-358.78, 400.69));
			for (int quay_k = 0; quay_k < 5; quay_k++) {
				vec2 quay_rel = piles[quay_k] - q;
				float quay_reach = dot(quay_rel, quay_az);
				float quay_edge = abs(dot(quay_rel, vec2(-quay_az.y, quay_az.x)));
				float quay_y = p.y + quay_r.y * quay_reach / max(length(quay_r.xz), .1);
				float quay_broad = .11 + .016 * max(0., quay_reach);
				float quay_post = (1. - smoothstep(.28, (quay_k < 3 ? .51 : .395) + quay_broad, quay_edge)) *
				                  .38 / (.28 + quay_broad);
				quay_post *= smoothstep(.0, .5, quay_reach) * smoothstep(.7, 1.65, quay_y) *
				             (1. - smoothstep(4.4, 5., quay_y));
				EMISSION += quay_calm * quay_post * vec3(.29, .27, .26);
			}
		}
	}
	if (quay_blend > .001) {
		// Relative positions are in metres, with +Z on the catamaran pointing at the bow.
		vec2 sun_axis = express_pose.zw;
		vec2 sun_rel = q - express_pose.xy;
		vec2 right = vec2(sun_axis.y, -sun_axis.x);
		float sun_z = dot(sun_rel, sun_axis);
		float sun_x = dot(sun_rel, right);
		float sun_reach = abs(sun_x);
		vec2 sun_az = normalize(q - CAMERA_POSITION_WORLD.xz + vec2(.0001));
		float east = smoothstep(.23, .94, sun_az.x);
		float key = dot(sun_az, vec2(.668, -.744));
		float local_sun = smoothstep(.802, .998, key);
		float sun_sheltered = 1. - smoothstep(-.25, .40, sun_az.x);
		// Two groups of gravity waves with oblique wave vectors and dispersion.
		vec2 sun_k = vec2(1.43, 2.88);
		vec2 sun_j = vec2(-2.51, 1.07);
		vec2 sun_broad = texture(waves, q * vec2(.023, .039) + vec2(.012, -.051) * t, .47).xy - .5;
		// Continuous distortion of the wave phases removes the fixed diamond grid
		// but leaves the vessel's large-scale motion and water height alone.
		vec2 facade_chop =
		    texture(waves, q * vec2(.067, .049) + vec2(-.025, -.037) * t + .191 * sun_broad, .76).xy - .5;
		vec2 sun_crest = vec2(dot(q, sun_k), dot(q, sun_j)) -
		                 t * sqrt(vec2(length(sun_k), length(sun_j)) * 9.81) + sun_broad * 5.6 +
		                 facade_chop * 3.24;
		vec2 rise = cos(sun_crest) + .16 * cos(sun_crest * 2.);
		float sun_front = dot(rise, vec2(.64, .36));
		vec2 sun_cap = texture(waves, q * vec2(.48, .73) + vec2(.132, -.185) * t + grad * .068).xy - .5;
		vec2 sun_lens = grad * .77 + sun_cap * 1.36 + sun_broad * .35 + vec2(.068, .082) * sun_front;
		float sun_angle = dot(sun_lens, vec2(.78, .63));
		float sun_grain = smoothstep(.185, .355, sun_angle);
		float spark = sun_grain * local_sun *
		              (1. + 1.97 * smoothstep(.48, .66, sun_az.x) * (1. - smoothstep(.71, .87, sun_az.x))) *
		              (.4 + .6 * smoothstep(5., 20., dist));
		float sun_fade = 1. - smoothstep(22., 71., dist);
		float sun_swell =
		    clamp(.89 + .155 * sun_front * sun_fade + .59 * sun_broad.x + .37 * grad.y, .31, 1.36);
		float violet = smoothstep(-.35, .31, sun_az.x);
		float sun_wall =
		    smoothstep(.50, .88, sun_az.x + sun_angle * .17) * (1. - smoothstep(40., 136., dist));
		vec3 sun_shadow = mix(vec3(1.), vec3(.39, .66, .235), sun_wall);
		sun_shadow *= 1. - .62 * smoothstep(-314., -265., q.x);
		vec3 sun_cast = vec3(.41, .75, .66) * sun_swell;
		vec3 bounced =
		    vec3(.019, .045, .066) * sun_swell + vec3(.053, .088, .133) * smoothstep(23., 135., dist);
		bounced += vec3(.057, .075, .099) * violet * sun_fade * (.72 + .28 * sun_front);
		vec3 sun_base = EMISSION * sun_cast + bounced;
		sun_base = mix(sun_base, vec3(.096, .164, .218) * (.95 + .43 * sun_front + 1.18 * sun_broad.y),
		               .52 * sun_sheltered * sun_fade);
		// Ray from water to both floating decks. Their local axes follow the same yaw as the mesh.
		vec2 pier_a = mat2(vec2(.993509, -.113753), vec2(.113753, .993509)) * (q - vec2(-333.71, 396.));
		vec2 pier_b = mat2(vec2(-.009204, .999958), vec2(-.999958, -.009204)) * (q - vec2(-304.1, 402.8));
		vec2 sun_box = vec2(2.99, 1.55);
		vec2 loc = vec2(-2.55, 1.98);
		vec2 deck_a = abs(pier_a - loc) - sun_box;
		vec2 deck_b = abs(pier_b - loc) - sun_box;
		float sun_edge = min(max(deck_a.x, deck_a.y), max(deck_b.x, deck_b.y));
		pier_a.x += 5.1 * step(pier_a.x, -2.55);
		pier_b.x += 5.1 * step(pier_b.x, -2.55);
		sun_edge = min(sun_edge, min(length(pier_a), length(pier_b)) - .34);
		float sun_deck = 1. - smoothstep(-.10, 1.27, sun_edge + grad.y * .37);
		float sun_width = 4. - .98 * smoothstep(6., 13., sun_z);
		float sun_hull = max(sun_reach - sun_width, abs(sun_z) - 12.9);
		float sun_keel = 1. - smoothstep(.0, 1.31, sun_hull + grad.x * .6);
		float sun_length = 1. - smoothstep(8., 14., abs(sun_z));
		float sun_blue = sun_length * (1. - smoothstep(3., 12., sun_reach + grad.x * 3.2));
		float sun_shade = max(sun_keel, sun_deck);
		float sun_tail = sun_z - 11.6;
		float sun_streak = sun_reach - (2.8 + .195 * sun_tail);
		float sun_trail = smoothstep(0., 1.45, sun_tail) * (1. - smoothstep(6., 38., sun_tail));
		float stripe = band((sun_streak + grad.x * 2.1) / (.54 + .065 * max(0., sun_tail)));
		float sun_trim = 1. - smoothstep(.07, .48, abs(sun_hull + grad.y * .71));
		float sun_wash = sun_trail * stripe + .28 * sun_trim * sun_length;
		// Project a water-reflected ray onto the hull side, then filter its waterline
		// by footprint. The boat reverses along sun_axis. No painted screen-space stripe.
		if (abs(sun_z) < 31. && sun_reach < 28.) {
			vec3 sun_incident = reflect(-view, n);
			float toward = -sign(sun_x) * dot(sun_incident.xz, right);
			float sun_run = (sun_reach - 3.89) / max(.07, toward);
			float ordinate = p.y + sun_incident.y * sun_run;
			float sun_end = sun_z + dot(sun_incident.xz, sun_axis) * sun_run;
			float sun_ray = smoothstep(.06, .39, toward) * smoothstep(-.2, .4, sun_run);
			sun_ray *= 1. - smoothstep(8., 23., sun_run);
			sun_ray *= 1. - smoothstep(10.8, 13.3, abs(sun_end));
			float hull_band = smoothstep(-.45, .22, ordinate) * (1. - smoothstep(1.18, 2.29, ordinate));
			float cabin_band = smoothstep(1.6, 2.6, ordinate) * (1. - smoothstep(3.76, 5.5, ordinate));
			sun_blue = max(sun_blue, .74 * sun_ray * hull_band);
			sun_base += vec3(.05, .065, .07) * sun_ray * cabin_band;
		}
		sun_base *= mix(vec3(1.), vec3(.26, .38, .56), sun_blue);
		sun_base *= sun_shadow * vec3(.99, 1.015, .84);
		sun_base += vec3(11.6, 11.47, 10.94) * spark * (1. - sun_blue * .73);
		sun_base += vec3(.93, 1.05, 1.12) * sun_wash * express_wash * (.17 + 1.74 * bubbles);
		float sun_basin = smoothstep(13., 33., dist) * (1. - smoothstep(98., 260., dist));
		float north = smoothstep(-.34, .31, sun_az.x) * (1. - smoothstep(.49, .77, sun_az.x));
		sun_base += vec3(.036, .067, .12) * sun_basin * north * (.83 + .64 * sun_front);
		sun_base *=
		    mix(vec3(1.), vec3(.67, .71, .44), smoothstep(.65, .91, sun_az.x) * (.32 + .68 * sun_basin));
		vec2 sun_fold = texture(waves,
		                        vec2(dot(q, vec2(-.056, .062)), dot(q, vec2(.047, .043))) +
		                            vec2(.03, -.054) * t + .041 * sun_broad,
		                        .83)
		                    .xy -
		                .5;
		float curve = clamp(.94 + 1.34 * sun_fold.y + .082 * sun_front, .51, 1.45);
		float sun_local = sun_fade * (1. - .76 * local_sun);
		sun_base *= mix(vec3(1.), vec3(.95, .97, .92) * curve, sun_local);
		sun_base.b *= 1. - .23 * east;
		// De-correlate long parallel streaks with oblique wave groups.
		float crimp = sin(dot(q, vec2(-4.28, 2.04)) - 6.82 * t + 6.1 * sun_fold.x + 4.1 * facade_chop.y);
		float sun_capillary =
		    sin(dot(q, vec2(3.34, 5.23)) + 7.8 * t + 6. * sun_broad.y + 5.8 * facade_chop.x);
		float diffuse = (.141 * crimp + .082 * sun_capillary + .16 * rise.y);
		float sun_clear = (1. - smoothstep(10., 28., dist)) * (1. - .76 * east);
		vec3 sky_return = vec3(.147, .246, .318) * (.75 + diffuse + .46 * sun_broad.x);
		sun_base =
		    mix(sun_base, sky_return, sun_clear * .38 * (1. - sun_grain * local_sun) * (1. - sun_blue));
		sun_base *= 1. + (.092 * crimp + .054 * sun_capillary) * sun_fade;
		sun_base *= mix(vec3(1.), vec3(.73, .73, .55), sun_basin * east);
		// Cool open channel, then darker green sky occlusion under the eastern waterfront.
		float express_arc = smoothstep(13., 37., dist) * (1. - smoothstep(86., 154., dist));
		float express_coast = smoothstep(.55, .91, sun_az.x + .12 * grad.x + .048 * sun_broad.x);
		float express_river = smoothstep(.28, .45, sun_az.x) * (1. - smoothstep(.48, .67, sun_az.x));
		float fringe = express_coast * express_arc;
		sun_base += vec3(.001, .002, .076) * express_river * express_arc;
		sun_base *= mix(vec3(1.), vec3(.33, .63, .117), fringe * (1. - .91 * sun_blue));
		// Local loss of skylight and the green return from the eastern seawall.
		float express_rim = smoothstep(-21., -10., sun_z) * (1. - smoothstep(16., 48., sun_z));
		float express_shade =
		    express_rim * (1. - smoothstep(6., 17., sun_reach + 1.61 * grad.y + 1.83 * sun_broad.x));
		sun_base *= mix(vec3(1.), vec3(.32, .49, .23), express_shade);
		// Tint behind the pontoons, before adding the sunlit whitewater.
		float express_pocket = .81 * smoothstep(9., 14., sun_z) * (1. - smoothstep(18., 37., sun_z)) *
		                       (1. - smoothstep(5., 13., sun_reach));
		sun_base *= mix(vec3(1.), vec3(.56, .71, .54), express_pocket);
		// Twin streams remain in hull space, with their foam advected into open water.
		// Positive local Z is aft of the direction of travel during this manoeuvre.
		if (sun_z > -16. && sun_z < 48. && sun_reach < 18.) {
			float express_age = max(0., sun_z + 12.7);
			float express_phase = sun_z - 1.14 * clamp(t - 7643., -14., 13.);
			float express_torn =
			    spray_noise(vec2(sun_x * 3.7, express_phase * 2.62) + sun_cap * 1.63 + .11 * t);
			float express_burst = spray_noise(vec2(sun_x * 6., express_phase * 6.8) + grad * 2.1);
			float express_gap = smoothstep(.27, .70, express_torn * .71 + express_burst * .29);
			vec2 express_churn =
			    texture(waves, vec2(.22 * sun_x, .087 * express_phase) + grad * .05, .25).rg - .5;
			float eddy = dot(express_churn, vec2(.86, .65)) + .23 * grad.x +
			             .11 * sin(express_phase * 1.93 + sun_x * 3.);
			float express_ripple = sun_reach - 5.86 - .16 * express_age - eddy;
			float express_run = smoothstep(-13., -7., sun_z) * (1. - smoothstep(15., 39., sun_z));
			float ridge = band(express_ripple / (.51 + .052 * express_age)) * express_run;
			float secondary =
			    band((express_ripple - 1.13 - .042 * express_age) / (.31 + .014 * express_age)) * express_run;
			float express_spread = max(0., sun_z - 11.);
			float stern = smoothstep(11.4, 13.1, sun_z) * (1. - smoothstep(17., 46., sun_z));
			float express_jet = (.28 + .72 * smoothstep(-3., 2., -sun_x)) *
			                    band((sun_reach - 2.92 - .088 * express_spread + eddy * 1.4) /
			                         (.53 + .074 * express_spread)) *
			                    stern;
			float express_bow =
			    band((sun_z + 12.91 + .18 * sun_reach + eddy) / .52) * (1. - smoothstep(3., 5.9, sun_reach));
			float express_air = .24 + 1.62 * bubbles + .48 * express_churn.y;
			float express_sheen = smoothstep(-.145, .16, dot(sun_cap, vec2(.89, .48)) + .52 * sun_angle);
			float express_break = (ridge + .41 * secondary) * (.18 + 1.96 * express_sheen) +
			                      .73 * express_jet + .78 * express_bow;
			float fizz = (1. + 1.94 * stern) * express_break * max(.06, express_air) *
			             (.006 + (1.55 + .28 * stern) * express_gap * express_gap);
			sun_base += express_wash * vec3(1.88, 1.96, 1.93) * fizz * (.87 + 1.06 * express_sheen);
		}
		float mask = (1. - .94 * sun_shade) * (1. - .24 * express_shade) *
		             (1. - .21 * fringe * (1. - .96 * sun_blue)) * (1. - .095 * express_pocket);
		// Across the quay the shadow of the arcade intersects the wind roughness.
		// Keep the sun path narrow on short crests. Use the same waves as the hull.
		float arcade_shoal = smoothstep(.39, .86, sun_az.x + .22 * sun_angle);
		float arcade_fine = smoothstep(-.12, .13, sun_angle + .18 * crimp);
		float arcade_near = 1. - smoothstep(8., 55., dist);
		vec3 arcade_green = mix(vec3(.68, .78, .82), vec3(.50, .64, .415), arcade_shoal);
		float arcade_eddies = 1. + arcade_near * (.10 * sun_front + .06 * sun_capillary +
		                                          .31 * (arcade_fine - .5) + .55 * facade_chop.y);
		sun_base *= mix(arcade_green * arcade_eddies, vec3(.86, .91, .98), sun_blue);
		float facade_roll = smoothstep(-.17, .2, sun_fold.y + .35 * facade_chop.y - .13 * sun_angle);
		float facade_lee = arcade_near * (1. - .71 * sun_blue);
		sun_base =
		    mix(sun_base, sun_base * vec3(.84, .95, .77) + vec3(.008, .017, .007), facade_lee * facade_roll);
		sun_base += vec3(.006, .014, .011) * arcade_near;
		sun_base += vec3(.74, .78, .83) * local_sun * pow(arcade_fine, 12.) * smoothstep(.13, .29, sun_angle);
		vec3 mirror_front =
		    mix(sun_base, sun_base * .847 + quay_mirror * (.019 + .46 * fr) * (1. - foam), .66);
		EMISSION = mix(EMISSION, mirror_front * mask, quay_blend);
		ALBEDO *= mix(vec3(1.), sun_cast * sun_shadow * mask * arcade_green, quay_blend);
		SPECULAR *= mix(1., (.88 - .21 * sun_sheltered - .10 * sun_wall) * mask, quay_blend);
	}
	if (quay_traffic && catamaran_pose.z > .01 && abs(q.y - catamaran_pose.y) < 26.) {
		float inlet_aft = catamaran_pose.x - q.x;
		float inlet_rim = abs(abs(q.y - catamaran_pose.y) - 2.6 - .18 * inlet_aft + grad.y * 6.);
		float inlet_white = (1. - smoothstep(.22, 1.84, inlet_rim)) * smoothstep(1., 16., inlet_aft) *
		                    (1. - smoothstep(20., 94., inlet_aft));
		EMISSION += vec3(.54, .65, .66) * catamaran_pose.z * inlet_white * (.18 + bubbles);
	}
	if (cruise == 0. && !active_passage) {
		// Sun glints follow actual light direction, exposure and wind strength.

		float noon = smoothstep(.08, .50, water_sun.y);
		float facing = dot(normalize(-view.xz + vec2(.00001)), normalize(water_sun.xz));
		float path = smoothstep(.56, .987, facing);
		if (path > .001 && dist < 307.) {
			vec2 sun_grain = texture(waves, q * vec2(.59, .41) + vec2(-.116, .091) * t + grad * .13).xy - .5;
			float gloss = smoothstep(.003, .073, wave_px);
			vec2 mirror_cell = sun_grain * (.272 + .293 * rough) * micro * (1. - .785 * gloss);
			vec3 facet = normalize(vec3(n.x + mirror_cell.x, n.y, n.z + mirror_cell.y));
			float radiance = max(0., dot(reflect(-view, facet), water_sun.xyz));
			float far = smoothstep(.035, .687, wave_px);
			// Convolve the sun with the unresolved slope distribution. The
			// lobe amplitude follows its inverse solid angle below.
			float exponent = mix(851., 104., far) / (.682 + .491 * rough + 1.327 * gloss);
			float sun_glint = pow(radiance, exponent) * (exponent * .0081) + .103 * pow(radiance, 42.);
			float peak = sun_glint * path * (1. - smoothstep(100., 307., dist)) * (1. - .87 * deckShadow);
			EMISSION += mix(vec3(1., .56, .22), vec3(1., .97, .87), noon) * water_sun.w *
			            (.41 + .74 * cloud) * peak * (1. - foam) * (1. - under) * (1. - shadow);
		}
	}
	if (cruise == 0. && !active_passage) {
		float ripple_micro = dot(-view.xz, chop + field_wave * .214);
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
		            vec3(.031, .138, .144) * interlace * (1. - .674 * foam);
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
		float bounce = (.088 + .222 * water_sun.w) * water_light;
		EMISSION += vec3(.45, .87, .91) * bounce;
		ALBEDO = mix(ALBEDO, vec3(.81, .884, .921), clamp(foam * water_light * .67, 0., .88));
		SPECULAR *= 1. - foam * .83;
	}
	// Radiance from facets tilted toward the reflected sky. Sub-pixel
	// scattering rolls off with the same lens footprint as the slopes.
	if (cruise > 0. || active_passage) {
		ALBEDO *= 1. - shelter_shade * (1. - foam);
		EMISSION *= 1. - shelter_shade * (1. - foam);
		SPECULAR *= 1. - shelter_shade * (1. - foam);
		float bay_sky = clamp(dot(vec2(-grad.x, -grad.y), view.xz), -.34, .34);
		float bright = smoothstep(.008, .225, bay_sky);
		float bay_dark = smoothstep(.014, .24, -bay_sky);
		float bay_wave = .74 + .53 * resolve;
		float ferries = smoothstep(5890., 6180., t);
		float bay_sheltered = (1. - smoothstep(168., 542., length(q - vec2(6363., -6274.))));
		float pier = clamp(under + .7 * occlusion + .24 * cove_sheltered + .23 * inner, .02, .91);
		float bay_clear = (1. - smoothstep(.032, .659, foam)) * (1. - .72 * pier);
		float humid = 1. - smoothstep(.5, .926, breeze * rough);
		// Short wave slopes face alternating parts of the sky and the water
		// column. Integrate the unoccluded slope before horizon clipping,
		// and retain the small bright caps viewed from the passenger deck.
		float cliff_ridge = dot(-view.xz, field_wave - swell_low.yz * .817 * breeze);
		float local_cliff = 1. - .766 * cove_sheltered - .22 * inner;
		float strength = clamp((.36 + .74 * deck) * local_cliff, .0, 1.);
		float up = cliff_ridge * (4.7 + .61 * burst);
		float cliff_response = up * inversesqrt(1. + up * up);
		float cliff_active = bay_clear * strength * (1. - smoothstep(.68, 2.3, wave_px));
		float wind = smoothstep(.05, .304, wave_px);
		float ripple_low = 1. - .41 * cove_sheltered - .33 * inner;
		vec3 cliff_shade = mix(vec3(.672, .492, .572), vec3(.876, .771, .855), wind) *
		                   (1. + cliff_response * (.532 + .301 * wind) * ripple_low);
		float bay_shade = clamp(1. + (.074 + humid * .229) * (bright - bay_dark) * bay_wave, .33, 1.64);

		float bay_rough = smoothstep(.71, 1.1, breeze);
		vec3 bay_noon = mix(vec3(.707, .614, .67), vec3(1.048, .824, .932), bay_rough);
		bay_noon = mix(bay_noon, vec3(.96, .789, .83), bay_sheltered);
		bay_noon = mix(bay_noon, vec3(1.092, 1.16, .915), inner);
		vec3 bay_water = mix(vec3(.932, 1.045, .863), bay_noon, ferries);
		vec3 tilt = mix(vec3(.96, 1.015, .99), vec3(1.073, 1.031, 1.11), bright);
		// Keep specular energy local to the glints in a dock. Diffuse
		// transmission remains cool and carries a muted green absorption peak.
		bay_water *= mix(vec3(1.), vec3(.884, .951, .743), quay_blend);
		vec3 bay_energy = mix(vec3(1.), bay_water * mix(1., bay_shade, deck) * tilt, bay_clear);
		float calm_pier = .044 * smoothstep(.53, 1., ferries) * (1. - .41 * humid) * bay_clear;
		float blue_view = 1. - smoothstep(.64, .94, view.y);
		vec3 bay_diffuse = vec3(.046, .102, .136) * (.836 + .109 * blue_view + .121 * bay_sky);
		EMISSION = mix(EMISSION, bay_diffuse, calm_pier);
		bay_energy *= mix(vec3(1.), cliff_shade, cliff_active);
		ALBEDO *= bay_energy;
		EMISSION *= bay_energy;
		// Return from pale sand in the small cove. The shadow stays connected
		// to the decking, with the strongest transmission on the sunlit side.
		vec2 m = cove_quay;
		float seabed_basin = 1. - smoothstep(110., 316., length(m - vec2(81., -2.)));
		if (seabed_basin > .001 && t > 5400.) {
			vec2 away = max(abs(m - vec2(28., 24.)) - vec2(13., 69.), vec2(.0));
			float seabed_open = smoothstep(1., 14., length(away) + 2.1 * grad.x);
			float seabed_east = smoothstep(34., 58., m.x);
			float seabed_sand = (1. - smoothstep(34., 142., m.y)) * (1. - smoothstep(37., 97., -m.y));
			float seabed_shelf = seabed_basin * seabed_open * bay_clear * (.24 + .76 * seabed_sand);
			float seabed_incidence = clamp(.65 + .35 * bright - .47 * bay_dark, .12, 1.);
			float local_seabed = .57 + .28 * grit + .27 * seabed_incidence;
			// Just off the wharf head, the reflected southern face shades part
			// of the shallow sand. Its return falls off through the outer channel.
			float wake_across = smoothstep(-51., 4., m.x) * (1. - smoothstep(115., 186., m.x));
			float wake_length = smoothstep(56., 98., m.y) * (1. - smoothstep(126., 163., m.y));
			float fan = wake_length * wake_across * seabed_open * bay_clear;
			float wake_facing = smoothstep(-.006, .66, dot(view.xz, vec2(-.3428978, .9393727)));
			float wake_body = fan * (.12 + .88 * wake_facing);
			float wake_green = 1. - smoothstep(10., 53., abs(m.x - 27.));
			float lit = clamp(.83 + .65 * bright - .52 * bay_dark + .49 * (grit - .5), .12, 1.78);
			EMISSION += vec3(.014, .028, .019) * seabed_shelf * (.71 + .29 * seabed_incidence);
			float wake_glass = smoothstep(.706, .955, bright + .33 * grit);
			float glow = pow(wake_glass, 4.) * smoothstep(31., 92., dep) * wake_body;
			EMISSION += vec3(.002, .016, .009) * seabed_shelf * seabed_east * local_seabed;
			EMISSION *= mix(vec3(1.), vec3(.873, 1.003, .873), seabed_shelf * (.25 + .75 * seabed_east));
			ALBEDO *= mix(vec3(1.), vec3(.862, 1.012, .817), seabed_shelf * (.26 + .74 * seabed_east));
			EMISSION += mix(vec3(.027, .103, .155), vec3(.021, .056, .021), wake_green) * wake_body * lit;
			// Broken reflection of the lit apron and the row of timber piles.
			vec2 room_ray = normalize(mat2(vec2(.9393727, -.3428978), vec2(.3428978, .9393727)) *
			                          (-view.xz + grad * vec2(.85, .77) + vec2(.001)));
			float to = (m.y - 101.49) / max(.03, -room_ray.y);
			float intercept = m.x + to * room_ray.x;
			float room_rise = max(.0, to) * max(.0, view.y + .71 * grad.x + .86 * grad.y);
			float room_mask = smoothstep(.15, .39, -room_ray.y) * smoothstep(.01, 1.3, to) *
			                  (1. - smoothstep(10.8, 13.65, abs(intercept - 26.)));
			float room_strip = (1. - smoothstep(.23, .79, abs(room_rise - 3.16))) * room_mask;
			float mullion = (1. - smoothstep(.087, .243, abs(fract(.378 * intercept) - .5))) * room_mask;
			float room_post =
			    smoothstep(1.6, 2., room_rise) * (1. - smoothstep(4.8, 6.3, room_rise)) * mullion;
			float scatter = .58 + .38 * grit + .39 * bright;
			EMISSION += bay_clear * scatter * (.061 * room_strip + .046 * room_post) * vec3(.917, .98, 1.);
			EMISSION += vec3(.029, .051, .056) * glow;
			EMISSION *= mix(vec3(1.), vec3(.976, 1., .716), wake_green * wake_body);
			ALBEDO *= mix(vec3(1.), vec3(.87, 1., .626), wake_green * wake_body);
		}
	}
	if (cruise == 0. && range < 4.35) {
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
	if (wash_strength > .001) {
		float eff = smoothstep(.03, .92, wash_strength);
		ALBEDO = mix(ALBEDO, vec3(.53, .68, .73), eff);
		EMISSION += eff * vec3(.66, .79, .85) * (.63 + 1.22 * bubbles);
	}
}
