shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
uniform vec4 trail_origin;
uniform vec4 trail_breaks[8];
uniform int break_count = 0;
uniform vec4 trail_frame;
uniform vec4 trail_samples[72];
uniform vec4 trail_flow[72];
uniform sampler2D trail_noise : filter_linear_mipmap, repeat_enable;
varying vec4 inertia;
uniform vec4 knot_speed[72];
uniform float trail_length = 0.;
uniform vec2 jet_samples[72];
varying vec2 pump;
uniform vec4 motion_samples[72];
varying vec4 speed_impulse;
uniform vec4 foam_pattern = vec4(.974, 1.057, .693, .724);
varying vec4 injection;
varying vec3 chart;
varying vec2 local_rail;

float density(float x) {
	return exp(-x * x);
}

void vertex() {
	int row = min(int(VERTEX.x + .5), int(trail_frame.y));
	float across = VERTEX.y / 6. - 1.;
	vec4 span = trail_samples[row];
	speed_impulse = motion_samples[row];
	float radius = length(span.zw);
	// Compress the inner bank before a normal line can invert across
	// the turn centre. The opposite crest is free to propagate outward.
	float fold = radius * across * speed_impulse.z;
	float off = across / (1. + max(.0, fold - .415) * 1.22);
	vec2 site = span.xy + span.zw * off;
	inertia = trail_flow[row];
	injection = knot_speed[row];
	pump = jet_samples[row];
	local_rail = vec2(across, length(span.zw));
	chart = vec3(site, radius * off);
	VERTEX = ((site - trail_origin.xy) * trail_origin.z + .5) * trail_frame.x;
}

void fragment() {
	float s = inertia.x;
	float age = inertia.y;
	float board = trail_frame.w;
	float weight = mix(1., .581, board);
	float t = trail_frame.z;
	vec2 drift = chart.xy + vec2(.187, -.132) * t;
	vec4 eddy = textureLod(trail_noise, drift / vec2(54.2, 39.8), .61);
	vec4 roll =
	    textureLod(trail_noise, (drift.yx - vec2(.14, .16) * t + eddy.ga * .77) / vec2(18.6, 14.1), 1.93);
	// Positive signed curvature is a right-hand turn in the harbour frame.
	// On the outside, the wave rolls farther and entrains more air.
	float trace = sign(chart.z);
	float accel = max(.0, speed_impulse.x);
	float release = max(.0, -speed_impulse.x);
	float bend = abs(speed_impulse.y);
	float pocket = clamp(-speed_impulse.y * trace, -1., 1.);
	float outboard = clamp(.431 * inertia.w * trace + .696 * pocket, -1., 1.);
	float turn = .399 * abs(inertia.w) + .601 * bend;
	float outer = max(.0, pocket);
	float inner = max(.0, -pocket);
	float acting = (1. - .64 * board) * smoothstep(.019, .463, inertia.z);
	float thrust = acting * accel;
	float shed = acting * release;
	// Detachment and re-entry have a finite longitudinal footprint.
	// No injection while airborne. The old turbulent water and the edge
	// waves travel at different velocities after losing the hull.
	float fuel = inertia.z;
	float wings = inertia.z;
	if (break_count > 0) {
		float closest = 1.e5;
		vec4 local_gap = vec4(0.);
		for (int j = 0; j < break_count; j++) {
			vec4 u = trail_breaks[j];
			float dist = min(abs(s - u.x), abs(s - u.y));
			if (dist < closest) {
				local_gap = u;
				closest = dist;
			}
		}
		float gap_drift = (.182 + .687 * min(2., age)) * (1.12 * (eddy.g - .5) + 1.64 * (roll.b - .5));
		float gap_roll = (.683 + min(.21 * s, 2.9)) * (.514 + roll.r);
		float e = s + gap_drift + .39 * min(age, 1.74);
		float a = 1. - smoothstep(local_gap.x - gap_roll, local_gap.x + .39 * gap_roll, e);
		float b = smoothstep(local_gap.y - .68 * gap_roll, local_gap.y + gap_roll, e);
		float mask = 1. - smoothstep(2.86, 5.47, closest);
		fuel = mix(fuel, local_gap.z * a + local_gap.w * b, mask);
		float y = e - .52 * min(abs(chart.z), 4.7) + 1.83 * (gap_roll - 1.);
		a = 1. - smoothstep(local_gap.x - gap_roll, local_gap.x + .69 * gap_roll, y);
		b = smoothstep(local_gap.y - .62 * gap_roll, local_gap.y + gap_roll, y);
		wings = mix(wings, local_gap.z * a + local_gap.w * b, mask);
	}
	// The old tail dissolves along an irregular front. A hard horizontal cut
	// across the last sample is particularly noticeable right after takeoff.
	float hit = injection.y;
	float chine = injection.z;
	float stop = injection.w;
	float rate = clamp(injection.x / (27. - 12. * board), .0, 1.28);
	float speed = smoothstep(.064, .83, rate);
	float eccentric = clamp(eddy.r * .447 + roll.b * .524 + .121 * eddy.g, .0, 1.);
	vec4 tear = textureLod(trail_noise,
	                       (drift.yx * vec2(-.194, .146) + vec2(.094, -.018) * t + roll.gb * .284), 3.314);
	float foamseed = clamp(.62 * roll.a + .489 * tear.b + .223 * eddy.b - .166, .0, 1.);
	float last = trail_length - s;
	float taper = mix(.118, .402, smoothstep(3., 42., trail_length));
	float lost = 1. - smoothstep(.692, .995, abs(local_rail.x));
	float start = smoothstep(.285, 1.19, s);
	// Foam age is local to each emitted sample. The wave front travels
	// on elapsed time, while advection and bubble half-life vary separately.
	float intake = clamp(.677 + .251 * inertia.z + .136 * pump.x + .221 * thrust + .161 * outer -
	                         .191 * inner - .356 * shed + .168 * hit,
	                     .462, 1.315);
	float foamAge = age / intake;
	float gap_active = start * lost * (1. - smoothstep(1.283, 6.99 + 1.46 * (eccentric - .5), foamAge)) *
	                   (1. - smoothstep(6.527, 7.619, age));
	gap_active *= smoothstep(.0, .166 + min(14.86, trail_length * taper) * (.32 + eccentric),
	                         last + .43 * (roll.b - .5));
	float spool = gap_active * fuel;
	float carry = gap_active * wings;
	float rolloff = smoothstep(.124, 2.03, foamAge);
	float breakup = smoothstep(.024, 1.33, age);
	float older = smoothstep(.87, 5.21, foamAge);
	float impulse = .233 * chine + .729 * hit + .265 * stop;
	float outload = clamp(1. + outboard * .495 + .351 * impulse, .47, 1.89);
	float load = clamp(.726 + .226 * speed + outboard * .467 + .267 * impulse, .301, 1.46);
	float arc = min(s, age * injection.x + 1.271);
	// Advection is set by the speed when the hull passed this point.
	// Even a stopped vessel leaves running edge waves and drifting bubbles.
	float spread = .43 + age * (1.18 + .87 * speed) + min(.128 * arc, 7.08) + .25 * abs(inertia.w) * breakup;
	spread += min(age, 1.32) * (1.019 * impulse + .197 * speed);
	spread *= weight * (1. + (.261 - .12 * older) * outboard * (.41 + .59 * speed));
	float width = (.291 + min(2.45, arc * .0553) + age * .347 + .273 * impulse) * weight;
	float curl = (.201 + .592 * sqrt(max(.0, age)) + .108 * age + .011 * arc) * weight * sqrt(outload);
	// Fast planing hull. A short outward separation tapers into a
	// slower travelling pair of wave crests. Compress the lee side
	// independently of the steering nozzle on the transom.
	float plane = (1. - board) * speed;
	float flow = pump.x;
	float loss = .39 + .61 * flow;
	float reach = clamp(.78 + .23 * speed + .16 * hit, .71, 1.21);
	float shoulder =
	    .344 + reach * (.078 * min(47., arc) + 1.71 * (1. - exp(-.239 * max(.0, arc - .83))) + age * 1.53);
	float pump_fence = .147 + .376 * sqrt(max(.0, age)) + .078 * age + .016 * min(19., arc);
	float birth = smoothstep(.303, 1.53, s);
	shoulder *= clamp(1. + outboard * (.163 + .157 * birth) + impulse * .183, .691, 1.49);
	spread = mix(spread, shoulder, plane);
	float coast = 1. - exp(-1.526 * age);
	spread += coast * weight * (.284 * thrust + .764 * shed + .661 * outer - .155 * inner);
	float rail = clamp(.79 * speed_impulse.y + .259 * speed_impulse.w, -1., 1.);
	float sweep = weight * (.268 + speed * .967) * rail * coast;
	width =
	    mix(width, (.217 + min(2.4, arc * .022) + age * .28 + .196 * impulse) * (.861 + .139 * flow), plane);
	width *= 1. + coast * (.197 * outer + .174 * thrust + .311 * shed - .107 * inner);
	curl = mix(curl, pump_fence * sqrt(outload), plane);
	curl *= 1. + coast * (.103 * thrust + .157 * outer + .286 * shed);
	float twist = .277 + .834 * min(1.85, age) + .072 * min(s, 23.);
	float stream_drift = .168 * age * (eddy.g - .053);
	float fold = ((eddy.x - .5) * 1.62 + (roll.g - .5) * .876 + (tear.a - .5) * .632) * twist + stream_drift;
	float x = chart.z + fold - inertia.w * min(width * .781, age * 1.94);
	float jet = mix(.013, .086, flow) * pump.y * min(5.51, max(.0, s - 1.376));
	float trailed = jet * exp(-.531 * age);
	float rudder = (.65 + .35 * eccentric) * inertia.w * min(width * .397, age * .519);
	float pump_fold = fold * mix(.402, .972, smoothstep(2.16, 17.4, s));
	x = mix(x, chart.z + pump_fold - trailed + rudder, plane);
	x += sweep * (.926 + .15 * (roll.g - .5));
	float side = abs(x);
	float ratio = side / max(.093, width);
	float strap = abs(chart.z + .482 * fold - inertia.w * min(.669, age * 1.62));
	strap = mix(strap, abs(chart.z + .431 * fold - inertia.w * min(.198, age * .631)), plane);
	strap = max(.0, strap + trace * sweep * .431);
	float edge = (strap - spread) / max(.056, curl);
	float fan = density(edge);
	float wake = density((strap - .727 * spread) / (.132 + .251 * width + .26 * curl + .141 * age));
	float core = density(ratio * (.756 + .39 * eccentric));
	float ring = density((side - .722 * width) / (.136 + .461 * width + .117 * age));
	float pack = smoothstep(.224, .723, foamseed);
	float smudge = smoothstep(.112, .768, .57 * roll.r + .46 * eddy.b);
	float ragged = smoothstep(.184, .737, .36 * roll.g + .347 * eddy.r + .365 * tear.b);
	float residue = (.586 + .31 * pack + .371 * smudge) * (.715 + .32 * ragged);
	float mask = clamp(1. - .317 * rolloff - .29 * older + (.24 + .695 * older) * (ragged - .55), .0, 1.09);
	float collapse = 1. - smoothstep(.12 + .71 * turn, 3.28 + .67 * speed + .634 * eccentric, foamAge);
	float foam = carry * load * mask * collapse;
	float halo = fan * (.424 + .576 * ragged + .28 * pack);
	float crest = foam * (halo * (1. - .412 * rolloff) + .151 * wake * smudge);
	// Several racing hydraulic filaments form inside the centre streak.
	// They survive longer than the diverging whitecaps but progressively
	// lose saturation as larger bubbles rupture and the water drifts.
	float nozzle = (.215 + .785 * core) * density(.761 * ratio);
	float boil = spool * residue * (.684 + .179 * speed + .477 * hit) * (nozzle + .177 * ring) * mask;
	boil *= 1. - board * (.17 + .226 * rolloff);
	crest *= 1. - board * .177;
	float bank = mix(.839, .23, smoothstep(.177, 3.341, age));
	float fence = (.12 + .608 * pack + .256 * ragged);
	float backwash =
	    carry * load * fence * (wake * .577 + fan * .174) * bank + .392 * spool * ring * fence * mask;
	// Two dispersive shoulders and a low remnant at each inner crest.
	float pressure = carry * outload * (1. - smoothstep(.31, 2.93, age));
	pressure *= 1. + .239 * outer + .108 * thrust + .421 * shed - .144 * inner;
	float fore = density((strap - spread - 1.41 * curl) / (.796 * curl + .14));
	pressure *= (fan * (.63 + .351 * pack) + .186 * fore + .202 * wake);
	// Merged front below the platform, aerated core and torn spray
	// spreading across the shoulders. Pressure stays lower until the
	// chine has cleared. Trapped air can no longer fill the gaps.
	if (plane > .001) {
		float rove = sin(dot(chart.xy, vec2(3.52, -2.138)) + .93 * t + 15.3 * (roll.g - .5));
		float branch = smoothstep(.126, .781, .286 * roll.r + .414 * tear.g + .336 * eddy.b + .209 * rove);
		float torn = smoothstep(.19, .787, .66 * ragged + .44 * branch + .226 * (pack - .45));
		float fresh = 1. - smoothstep(.0, 1.284, foamAge);
		float skim = 1. - smoothstep(.028, 1.18, age);
		float line = density((strap - (.736 + .074 * rove) * spread) / (.309 + .196 * curl + .24 * age));
		float aft = smoothstep(.986, 1.976, s);
		float pump_edge = fan * (.19 + .74 * torn + .274 * branch + .11 * pack);
		float c =
		    foam * (pump_edge * (.951 - .29 * rolloff) + .163 * wake * branch + .474 * line * skim * torn);
		float b = spool * loss * residue * mask * (1.043 + .42 * hit) *
		          (nozzle + .316 * ring * (.062 + .935 * branch)) * aft;
		float broken = carry * load * (.079 + .824 * torn + .24 * pack) * bank;
		float smear = broken * (line * (.224 + .21 * branch) + wake * .16 + fan * .268) +
		              spool * ring * loss * aft * mask * (.027 + .361 * branch);
		float low = pressure * (.437 + .238 * branch) * smoothstep(.294, 2.99, s);
		float dense = spool * loss * aft * core * (.324 + .19 * pack + .19 * branch) * (.279 + .721 * fresh);
		float V = plane * (1. - .576 * hit);
		boil = mix(boil, b * foam_pattern.y, V);
		crest = mix(crest, c * foam_pattern.x, V);
		backwash = mix(backwash, smear * foam_pattern.w, V);
		pressure = mix(pressure, low * foam_pattern.z + dense * .439, V);
	}
	// The pump stops immediately on braking. The detached bow ridge
	// persists for a shorter time, breaking up into outward-moving lobes.
	float bucket = carry * shed * (1. - smoothstep(.118, 1.744, age));
	float pocketFoam =
	    bucket * density((strap - .917 * spread) / (.45 + .739 * curl)) * (.257 + .623 * ragged);
	float cord = spool * outer * coast * density((strap - .547 * spread) / (.239 + .528 * curl)) *
	             (.179 + .798 * pack);
	boil *= 1. + .284 * thrust + .086 * bend - .23 * shed;
	crest = crest * (1. + .208 * outer - .139 * inner + .128 * thrust) + .357 * pocketFoam;
	backwash += .343 * cord + .176 * pocketFoam;
	pressure += .208 * pocketFoam;
	COLOR = vec4(min(boil, 1.34), min(crest, 1.41), min(backwash, 1.15), min(pressure, .995));
}
