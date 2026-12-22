shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 spray_origins[64];
uniform vec4 spray_loads[64];
uniform sampler2D foam_atlas : filter_linear_mipmap, repeat_disable;
uniform vec4 bow_load;
uniform vec4 spindrift_shape = vec4(.853, 1.113, 1.209, 1.12);
uniform vec4 spray_shell = vec4(.58, .862, .782, .94);
uniform vec2 spray_wind;
varying flat vec3 jet_fan;
varying vec3 bubble;
uniform vec4 spray_headings[64];
uniform vec4 spray_masses[64];
uniform float spray_intensity = 1.;
uniform float spray_clock;
uniform bool blended_spray = false;
uniform vec3 spray_sun = vec3(.0, 1., .0);
// Relative optical depth of sheet, beads, fine suspended veil and near fog.
// Keep the emission stream and ballistic timing common to all boats.
uniform vec4 spray_opacity = vec4(.936, 1.04, .802, .654);
uniform vec4 spray_tint = vec4(1.);
uniform vec4 bow_pose;
uniform vec4 emitter_heading;
uniform vec4 emitter_wake;
varying flat vec3 tint_spray;

vec3 spray_rim(vec3 position, float veil, vec3 lens) {
	vec3 toward = normalize(position - lens);
	float forward = max(.0, dot(spray_sun, toward));
	float rim = pow(forward, 6.);
	vec3 amber = mix(vec3(.958, .986, 1.024), spray_tint.rgb, .23 + .58 * rim);
	float energy = .962 + .149 * rim + (.298 + .537 * veil) * pow(forward, 23.);
	return energy * amber;
}

// Soft intersections for spray, water and the moving hull. Both depth
// values are reversed-Z and come from the same active camera.
uniform sampler2D hull_depth : hint_depth_texture, filter_nearest, repeat_disable;
varying flat float softness;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform int first_spray;
uniform int spray_count = 1;
varying vec4 volume;
varying vec2 water;
varying flat vec4 lightpack;
varying flat vec2 phase;

vec4 spray_hash(vec2 p) {
	vec4 a = fract(p.xyxy * vec4(.1031, .1030, .0973, .1099));
	a += dot(a, a.wzxy + 33.33);
	return fract((a.xxyz + a.yzzw) * a.zywx);
}

#include "res://shaders/include/board_release.gdshaderinc"

// A camera outside a bank can fly *through* a lobe of spray. Very close
// fog consists of large, defocused highlights. Prevent dozens of soft
// quads between eye and rider from accumulating into a solid white card.
// The luminous tips and particles either side of that line stay intact.
float lens_aperture(vec3 p, vec3 eye) {
	vec3 mark = bow_pose.xyz + vec3(.0, .869, .0) - eye;
	float radius = max(.018, dot(mark, mark));
	float inv = inversesqrt(radius);
	float flank = (1. - smoothstep(.236, .513, abs(mark.y) * inv)) * smoothstep(5., 26., radius);
	float along = clamp(dot(p - eye, mark) / radius, .0, 1.);
	vec3 h = p - eye - along * mark;
	float spread = dot(h, h);
	float open = 1. - smoothstep(.051, 1.756, spread);
	return 1. - .817 * flank * open * (1. - smoothstep(.328, .94, along));
}

void vertex() {
	int j = int(VERTEX.x + .5);
	float i = VERTEX.y;
	vec4 origin = spray_origins[j];
	vec4 helm = spray_headings[j];
	vec4 mass = spray_masses[j];
	float age = spray_clock - origin.w;
	float power = mass.x;
	float hit = mass.y;
	float board = mass.z;
	lightpack = vec4(0.);
	phase = vec2(0.);
	tint_spray = vec3(1.);
	softness = .048;
	POSITION = vec4(-3., -3., 2., 1.);
	volume = vec4(-1.);
	water = vec2(0.);
	jet_fan = vec3(0.);
	bubble = vec3(0.);
	if (board > .5 && (VERTEX.z > 1.5 || VERTEX.z < .5)) {
		i += VERTEX.z < .5 ? 128. : 0.;
#include "res://shaders/include/planing_spray.gdshaderinc"
	} else if (VERTEX.z > 1.5) {
#include "res://shaders/include/jet_plume.gdshaderinc"
	} else if (VERTEX.z > .5) {
		// A sheet curls out from each chine. Cross sections correspond to the
		// sampled positions of the hull. Forward motion and yaw cannot drag old
		// water around. A third strip joins the pump nozzle to the broken wash.
		int plume_step = int(VERTEX.x + .5);
		int row = (first_spray - min(max(plume_step - 1, 0), spray_count - 1) + 64) % 64;
		vec4 o = spray_origins[row];
		vec4 plume_h = spray_headings[row];
		vec4 plume_w = spray_masses[row];
		if (plume_step == 0) {
			o = bow_pose;
			plume_h = emitter_heading;
			plume_w = emitter_wake;
		}
		float plume_t = clamp(spray_clock - o.w, 0., .70);
		float plume_u = UV.x;
		float plume_side = sign(VERTEX.y);
		float plume_jet = 1. - abs(plume_side);
		float size = mix(1., .63, plume_w.z);
		vec4 force = plume_step == 0 ? bow_load : spray_loads[row];
		float outer = clamp(force.x * plume_side, -1., 1.);
		float heavy = max(.0, outer);
		float jet_lip = (force.y * .69 + force.z * .82 + .391 * force.w + plume_w.y) * (1. - plume_jet);
		float plume_power =
		    clamp(plume_w.x * (1. + .623 * outer + .365 * jet_lip) + plume_w.y * 1.54, 0., 2.16);
		float flow = sqrt(max(.04, plume_power));
		float plume_seed = sin(o.w * 42. + plume_side * 4.) * .09 + sin(o.w * 72. + plume_u * 3.) * .055;
		float plume_length = clamp(.353 + .072 * outer + .091 * plume_w.y, .266, .505);
		float plume_v = clamp(plume_t / mix(plume_length, .146, plume_jet), 0., 1.);
		float plume_spread =
		    (.29 + plume_u * .712) * plume_t * (5.13 + 1.24 * heavy + jet_lip) * (1. - .33 * plume_t) * flow;
		float jet_break = sin(29.71 * o.w + plume_side * 1.68 + 1.7 * plume_u + sin(o.w * 17.61));
		float jet_patch = .39 * sin(14.34 * o.w + plume_side * 2.21) + .48 * jet_break +
		                  .27 * sin(63.17 * o.w + 5.71 * plume_u + plume_seed * 5.);
		plume_spread *= 1. + .157 * jet_patch;
		float lift = flow * size * (1.22 + 1.84 * plume_u + .52 * outer + .93 * plume_w.y + .571 * jet_lip);
		float plume_x = plume_side * (.505 + plume_spread + plume_seed * plume_v) * size;
		float plume_y = .027 + plume_t * (lift - 5.06 * plume_t) + plume_seed * plume_v + .039 * outer;
		plume_y += plume_t * jet_patch * (.57 + .56 * plume_u + .626 * heavy) * plume_power;
		float plume_z =
		    .356 - 1.37 * plume_u + plume_t * plume_h.z * (.26 + .131 * plume_u + .041 * jet_patch);
		if (plume_w.z > .5 && plume_jet < .5) {
			vec4 rail_press = rail_turn(plume_side, plume_h, force, plume_w);
			float throw = sqrt(.018 + plume_w.x * (.72 + .28 * rail_press.w));
			float rail_reach = .017 + plume_u * .978 - .119 * rail_press.z;
			float spine = plume_side * board_width(rail_reach);
			float bevel = 1. + .151 * jet_patch + .064 * sin(plume_u * 15. + o.w * 48.2);
			float thrust = throw *(2.619 + 2.68 * plume_u + 1.894 * rail_press.y + rail_press.z) * bevel;
			float thrown =
			    throw *(.627 + 1.241 * plume_u + .963 * rail_press.y + .981 * rail_press.z) * bevel;
			plume_x = spine + plume_side * plume_t * thrust * (1. - .32 * plume_t);
			plume_y = .013 + .012 * jet_patch + board_spray(plume_w, force, spine, rail_reach) +
			          plume_t * (thrown - 5.36 * plume_t);
			plume_z = -rail_reach + plume_t * plume_h.z * (.266 + .152 * plume_u + .044 * jet_patch);
			plume_v = clamp(plume_t / (.296 + .114 * rail_press.y), .0, 1.);
			plume_power = rail_press.x;
		}
		if (plume_jet > .5) {
			float ujet = plume_u * 2. - 1.;
			float jet_pressure = plume_w.w;
			float plume_pulse = sin(o.w * 26.48 + .73 * sin(o.w * 17.29));
			float split = .53 + .204 * plume_pulse + .144 * jet_patch + .178 * jet_break;
			float bend = -force.x;
			float rate = (5.6 + 2.86 * split) * jet_pressure;
			float plume_pressure = sqrt(max(.0, jet_pressure)) * (.736 + .264 * flow);
			plume_x = ujet * (.105 + plume_t * (1.38 + .745 * split)) + .27 * plume_seed * plume_v +
			          bend * plume_t * (.44 + .184 * rate);
			float hump = 1. - ujet * ujet;
			plume_y =
			    .023 + .044 * hump +
			    (.125 + .875 * hump) * plume_t * ((1.47 + 2.32 * split) * plume_pressure - 7.93 * plume_t);
			plume_y += plume_seed * plume_v * .253 + .067 * plume_t * jet_patch;
			plume_z = -1.61 - (1.42 + rate) * plume_t;
			plume_v = clamp(plume_t / (.063 + .077 * plume_pressure), .0, 1.);
			plume_power = plume_w.x * (.166 + 1.129 * plume_pressure);
		} else if (plume_w.z < .5) {
			// The chine flings a thin curving sheet above the contact line.
			float horn = sin(17.11 * o.w + 23.161 * plume_u + 8.64 * jet_break);
			plume_x += plume_side * plume_t * (.712 + .141 * horn) * flow;
			plume_y += plume_t * (.525 + .219 * horn + .317 * jet_patch) * flow;
			plume_y += .038 * (1. - smoothstep(.071, .381, plume_t));
		}
		vec3 plume_p = o.xyz + vec3(plume_h.x * plume_z - plume_h.y * plume_x, plume_y,
		                            plume_h.y * plume_z + plume_h.x * plume_x);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(plume_p, 1.);
		bubble = plume_p - CAMERA_POSITION_WORLD;
		tint_spray = spray_rim(plume_p, .24, CAMERA_POSITION_WORLD);
		float live = clamp(.694 * plume_power, 0., 1.) * (1. - smoothstep(.118, .746, plume_v));
		live *= smoothstep(-.107, .091, plume_y) * (1. - plume_w.z * mix(.53, 1., plume_jet));
		if (plume_w.z > .5 && plume_jet < .5) {
			live = clamp(plume_power * .778, .0, .872) * (1. - smoothstep(.183, .875, plume_v));
			live *= smoothstep(.0, .092, plume_v) * (.632 + .167 * jet_patch);
			// Foam breaks along the contact line. Vary detachment across the
			// sheet, not the support point at the rail.
			float flutter = sin(26.8 * plume_u + 41.7 * o.w + 4.13 * jet_patch);
			live *= .751 + .294 * flutter;
			live *= 1. - smoothstep(.059, .36, plume_v + .063 * flutter);
		}
		live *= 1. - smoothstep(float(spray_count) - 2.2, float(spray_count) - .9, float(plume_step));
		volume = vec4(plume_u, plume_v, live, plume_jet);
		jet_fan = vec3(3. + plume_w.z, .0, .0);
		water = vec2(.28 * plume_u + .146 * plume_seed + plume_v * .6,
		             .81 * plume_v + .081 * plume_seed - .92 * spray_clock);
	} else if (age >= -.0001 && age < .8 && power + hit > .004) {
		float seq = mod(floor(origin.w * 80. + .5), 4093.);
		vec4 r = spray_hash(vec2(i + 1.2, seq));
		vec4 s = spray_hash(vec2(i + 71.7, seq + 12.39));
		vec4 v = spray_hash(vec2(i + 533.5, seq - .17));
		float pass = floor(i / 76.);
		float fine = step(.5, pass);
		float fine_mist = step(2.5, pass);
		float side = mod(i, 76.) < 38. ? -1. : 1.;
		float lane = mod(i, 38.);
		float mist = mix(step(lane, 6.5), step(lane, 1.5) * fine_mist, fine);
		float veil = step(lane, 1.5) * (1. - fine);
		float stern = (1. - board) * (step(30.5, lane) + step(5.5, lane) * step(lane, 6.5));
		float outside = clamp(helm.w * side * 2.16, -1., 1.);
		float pressure = (.926 + .644 * outside) * power;
		float collapse = .54 + .46 * sin(origin.w * 13.518 + 1.5 * sin(origin.w * 7.13 + side * 2.56) + side);
		float bow_rip = smoothstep(.49, .954, collapse) * (.417 + .568 * smoothstep(.35, .85, s.x));
		float plume =
		    fine * clamp(.35 * bow_rip + .42 * hit + .42 * max(.0, outside) + .26 * pressure, .0, 1.);
		float fan = .91 + .084 * bow_rip + .25 * plume;
		float pressure2 = pressure * .87 + hit * .91;
		float strength = clamp(pressure2, 0., 1.87);
		float alive = clamp((1.34 * pressure + hit) * (.89 + .33 * s.x), 0., 1.) * (1. - .65 * board);
		float time = max(0., age - (r.y - .5) * .0125);
		vec3 f = vec3(helm.x, 0., helm.y);
		vec3 axis = vec3(-helm.y, 0., helm.x);
		// The rail sheds a low, thin fan. The outside of the turn produces
		// more volume. The stern jet and landing burst have separate origins.
		float edge = mix(.536, .32, board);
		float fore = mix(.58 - 1.63 * r.x, -1.418 - .115 * r.w, stern);
		float across = mix(side * (edge + .025 * s.y), side * .197 * r.x, stern);
		fore = mix(fore, fore * 1.25 + v.z - .42, hit * .57);
		vec3 spawn = origin.xyz + f * (fore - (r.y - .5) * helm.z * .0125) +
		             axis * (across + side * .026 * (1. - stern));
		spawn.y += .034 - .082 * outside + .042 * s.z;
		// Aperiodic energy packets shed from each rail. Short bursts of
		// droplets clear the sheet. Mist loses speed and drifts with the wind.
		float trail_pulse = .119 * sin(origin.w * 39.4 + side * 1.26) +
		                    .085 * cos(origin.w * 17.51 - side * 2.03) + .108 * sin(origin.w * 9.125 + side);
		float windup = .917 + trail_pulse;
		float lateral = mix(2.31 + 2.82 * s.x + .58 * outside, .53 + 1.31 * v.y, stern) * fan;
		float up = mix(1.61 + 1.96 * r.w + .866 * v.x + .07 * mist, 2.58 + 1.59 * r.y, stern);
		float drive = mix((.056 + .393 * r.w) * helm.z, -1.18 - 2.46 * s.x, stern);
		alive *= mix(1., .189 + .711 * mass.w, stern);
		float weight = mix(1., .61, board);
		float impulse = sqrt(strength) * weight * windup;
		vec3 velocity = axis * side * (lateral * impulse + hit * (1.36 + 1.75 * v.y)) +
		                f * (drive + hit * 4. * (v.x - .5));
		velocity.y = (up * impulse + hit * (1.39 + .81 * v.x)) * (1. - .26 * veil);
		velocity.y *= .962 + .152 * bow_rip + .311 * plume;
		float drag = .31 + mist * .83 + .73 * r.z + fine * (.092 + .791 * v.y);
		velocity += axis * side * plume * (.18 + .54 * v.z) - f * plume * (.44 + 1.2 * r.z);
		float flight = (1. - exp(-drag * time)) / drag;
		vec3 p = spawn + velocity * flight + vec3(-.718 * mist, -5.27, .281 * mist) * time * time;
		velocity = velocity * exp(-drag * time) + vec3(-1.436 * mist, -10.54, .562 * mist) * time;
		tint_spray = spray_rim(p, mist, CAMERA_POSITION_WORLD);
		vec3 center = (VIEW_MATRIX * vec4(p, 1.)).xyz;
		vec2 slope = (mat3(VIEW_MATRIX) * velocity).xy;
		vec2 dir = normalize(slope + vec2(.0001, .0001));
		vec2 right = vec2(-dir.y, dir.x);
		float fade = (1. - smoothstep(.43, .788, time)) * smoothstep(-.083, .045, p.y - origin.y) *
		             smoothstep(.41, 1.58, -center.z);
		float growth = smoothstep(.004, .38, time);
		float radius = mix(.004 + .009 * s.y * s.y, .056 + .091 * s.z, mist);
		radius = mix(radius, .143 + .077 * r.x, veil);
		radius *= mix(.81 + .46 * strength, .85 + growth * 2.1, mist) * mix(1., .77, board);
		if (fine > .5) {
			radius = mix((.00135 + .0039 * s.y * s.y) * (.861 + .628 * strength),
			             (.023 + .045 * s.z) * (.91 + growth * 2.18), mist);
			radius *= .931 + .25 * plume;
		}
		// Leave motion blur to temporal supersampling in the offline path.
		float streak = blended_spray ? .00048 : .00135;
		float stretch = mix(streak * length(slope) + radius * 1.21, radius * (1.14 + .29 * r.y), mist);
		vec2 xy = UV * 2. - 1.;
		vec2 off = right * radius * xy.x + dir * stretch * xy.y;
		POSITION = PROJECTION_MATRIX * vec4(center + vec3(off, 0.), 1.);
		// A thin veil over a dense spray of individual grains. Do not let a
		// partly submerged quad leave a straight white line in the distance.
		softness = mix(.018, radius * .517 + .048, mist);
		float alpha = mix(.74 + .26 * v.z, (.074 + .142 * v.x) * (1. + .89 * trail_pulse), mist);
		alpha = mix(alpha, .153 + .101 * r.z, veil);
		if (fine > .5)
			alpha *= mix(.832, .56, mist) * (.53 + .57 * plume);
		if (blended_spray)
			alpha *= mix(1., .796, mist);
		if (mist > .5)
			fade *= lens_aperture(p, CAMERA_POSITION_WORLD);
		lightpack = vec4(fade * alpha * alive, mist, veil, s.y);
		phase = r.zw;
	}
}

void fragment() {
	float z = textureLod(hull_depth, SCREEN_UV, 0.).r;
	float depth_a = INV_PROJECTION_MATRIX[2].w;
	float depth_b = INV_PROJECTION_MATRIX[3].w;
	float beyond = 1. / max(.000004, z * depth_a + depth_b);
	float surface = 1. / max(.000004, FRAGCOORD.z * depth_a + depth_b);
	float fade = smoothstep(.0003, softness, beyond - surface);

	if (volume.x >= -.5) {
		// Surface-area compensation keeps a foreshortened sheet from
		// reading as a long opaque blade when the camera skims it.
		vec3 foam_plane = cross(dFdx(bubble), dFdy(bubble));
		float horizon = abs(dot(foam_plane, bubble)) / max(1.e-9, length(foam_plane) * length(bubble));
		vec2 uvol = volume.xy;
		vec4 plume_l = texture(foam_noise, water);
		vec4 plume_f =
		    texture(foam_noise, 1.79 * water.yx + vec2(.15, -.17) * spray_clock + plume_l.ba * .093);
		float plume_edge = smoothstep(.0, .15, uvol.x) * (1. - smoothstep(.68, .997, uvol.x));
		if (volume.w > .5)
			plume_edge = smoothstep(.0, .237, uvol.x) * (1. - smoothstep(.763, 1., uvol.x));
		float core = 1. - smoothstep(.04, .56, uvol.y);
		float cell = .62 * plume_l.g + .36 * plume_f.r;
		float torn = smoothstep(.052, .682, .44 * plume_l.r + .49 * plume_f.g + .26 * plume_l.b);
		float crest = smoothstep(.024, .423, horizon);
		plume_edge *= mix((.021 + .889 * crest) * (1. - smoothstep(.12, .49, uvol.y)) * (.261 + .534 * torn),
		                  1., volume.w);
		plume_edge *= 1. - smoothstep(.13, .74 + .16 * torn, uvol.y + .181 * (1. - torn));
		if (jet_fan.x > 3.5) {
			float fold = length(fwidth(uvol));
			float liq = smoothstep(.126, .711, horizon) * (1. - smoothstep(.027, .194, fold));
			plume_edge *= .614 * liq;
		}
		float plume_alpha =
		    volume.z * plume_edge * (.025 + .766 * smoothstep(.148, .419, cell)) * (.628 + .786 * torn);
		plume_alpha *= .87 + .26 * volume.w + .22 * core;
		ALBEDO = tint_spray * spray_intensity *
		         mix(vec3(.54, .76, .81), vec3(1.67, 1.79, 1.77), clamp(cell * 2.39, 0., 1.));
		if (volume.w > .5) {
			float plume_depth = clamp(.851 + .218 * torn + .138 * cell, .6, 1.);
			ALBEDO *= plume_depth;
			plume_alpha *= .599 * plume_depth;
		}
		// Preserve transmitted green through the short-lived outer sheet.
		// The liquid lip still catches sunlight, with a thin clear crest
		// against the dense entrained layer and the foam behind it.
		float light_rim = smoothstep(.069, .523, uvol.y + .106 * (plume_l.g - plume_f.g));
		float light_lens = 1. - smoothstep(.91, 5.63, surface);
		float light_cut = smoothstep(.098, .429, cell + .079 * (plume_f.b - plume_l.g));
		float optical = plume_alpha * spray_opacity.x * (1. - .259 * light_lens);
		optical *= mix(1., .372 + .457 * light_cut, light_rim);
		ALBEDO *= mix(vec3(.956, 1., 1.), vec3(.742, .901, .986), light_rim * (1. - .667 * light_cut));
		ALPHA = (1. - exp2(-1.835 * optical)) * fade;
	} else {
		vec2 center = UV * 2. - 1.;
		float r = dot(center, center);
		float mist = lightpack.y;
		float veil = lightpack.z;
		float pearl = 1. - smoothstep(.018, .8, r);
		float fog = exp(-2.82 * r) * (1. - smoothstep(.53, 1., r));
		float grain = .55;
		if (mist > .5 && jet_fan.x < .5) {
			vec2 f = texture(foam_noise, phase + UV * (.078 + .124 * veil)).rg;
			grain = clamp(.047 + 2.69 * f.x + .377 * f.y, .06, 1.53);
		}
		float sparkle = exp(-11. * dot(center + vec2(.16, .17), center + vec2(.16, .17)));
		vec3 shade = mix(vec3(.396, .642, .754), vec3(1.59, 1.74, 1.82), lightpack.w);
		ALBEDO = tint_spray *
		         (mix(shade, vec3(1.19, 1.39, 1.44), mist * .71) + vec3(.64 * sparkle * (1. - mist))) *
		         spray_intensity;
		if (jet_fan.x > .0) {
			float hazy = jet_fan.y;
			float rip = jet_fan.z;
			float thread = .0;
			if (mist > .5) {
				// Four by four pressure atlas. X is optical density, Y is fine spray.
				// The ID is fixed for the life of the lobe, including temporal samples.
				vec2 id = floor(min(vec2(3.999), phase * 4.));
				vec2 atlas = (id + UV * .972 + .014) * .25;
				vec2 jet = texture(foam_atlas, atlas).rg;
				float rim = 1. - smoothstep(.724, .997, max(abs(center.x), abs(center.y)));
				fog = mix(.186 * fog + .712 * jet.x, .216 * fog + .402 * jet.x, veil);
				fog += mix(.68, .491, veil) * jet.y;
				fog *= rim;
				thread = jet.y;
				grain = .937 + .462 * thread;
			}
			float seed = exp(-15. * dot(center - vec2(.141, .195), center - vec2(.141, .195)));
			vec3 frost = mix(vec3(.54, .856, .942), vec3(1.82, 1.963, 2.078), lightpack.w);
			vec3 salt = mix(frost, vec3(1.35, 1.476, 1.492), mist * .805) +
			            (.792 * seed + .47 * sparkle) * (1. - mist);
			ALBEDO = tint_spray * salt * spray_intensity * (.884 + .463 * rip - .16 * hazy + .31 * thread);
			if (jet_fan.x > 1.5 && mist < .5) {
				float scatter = smoothstep(.11, .89, phase.x + .104 * phase.y);
				vec3 hue = mix(vec3(.089, .181, .238), vec3(1.126, 1.34, 1.46), scatter);
				float spec = exp(-14. * dot(center - vec2(-.08, .291), center - vec2(-.08, .291)));
				float rim = exp(-23. * (r - .447) * (r - .447));
				vec3 bead = hue + .134 * rim + spec * vec3(1.46, 1.52, 1.32);
				ALBEDO = tint_spray * bead * spray_intensity * (.698 + .415 * rip + .468 * lightpack.w);
			}
			grain = clamp(grain, .024, 1.26);
			pearl = mix(pearl, 1. - smoothstep(.0, .849, r), .636);
		}
		// Preserve hard bead highlights while breaking up the veil. Wispy
		// droplets crossing the lens should leave the steering cues legible.
		float glass = smoothstep(.91, 5.65, surface);
		float thin = mix(spray_opacity.w, 1., glass);
		float mist_vapour = spray_opacity.z * thin * mix(.84, 1.07, smoothstep(.18, .91, grain));
		// A resolved bead carries a small, off-centre caustic and an
		// illuminated edge. Avoid solid white dashes over the far skyline.
		float light_length = clamp(fwidth(center.y) + fwidth(center.x), .0, 1.);
		if (mist < .5) {
			float light_salt = fract(9.381 * phase.x + 5.141 * phase.y);
			vec2 offset = vec2(.376 * (light_salt - .5), mix(-.31, .183, phase.y));
			vec2 tile = center - offset;
			float light_spec = exp2(-mix(31., 11., light_length) * dot(tile, tile));
			float light_edge = exp2(-43. * (r - .328) * (r - .328));
			float blend = mix(.632, .22, light_length);
			vec3 illuminated =
			    ALBEDO * (.412 + .472 * light_edge) + tint_spray * light_spec * 1.566 * spray_intensity;
			ALBEDO = mix(ALBEDO, illuminated, blend);
			pearl *= mix(.726 + .228 * light_edge + .438 * light_spec, 1., .48 * light_length);
		}
		float mist_grain = pearl * .818 * spray_opacity.y + .047 * fog;
		float air = fog * grain * mist_vapour * (.681 + .456 * smoothstep(.097, .891, grain * fog));
		float raw = mix(mist_grain, air, mist);
		ALPHA = min(.878, lightpack.x * raw * fade);
	}
}
