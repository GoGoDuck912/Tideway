shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A moving, rotating emission frame. Once released, each bead is integrated
// in world coordinates under gravity and a size-dependent horizontal drag.
uniform vec4 source[64];
uniform vec4 nose[64];
uniform vec4 chine[64];
uniform vec4 force_state[64];
uniform vec4 jet_pressure[64];
uniform sampler2D mist_map : filter_linear_mipmap, repeat_disable;
uniform vec4 plume_shape = vec4(.718, 1.026, 1.037, .887);
varying flat vec4 breakup;
uniform float now = 0.;
uniform float exposure = 1.;
uniform bool offline = false;
uniform vec4 colour = vec4(1.);
uniform vec3 sunward = vec3(.0, 1., .0);
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
varying flat vec3 radiance;
varying flat vec3 weights;

vec4 salt_random(vec2 p) {
	vec4 q = fract(p.xyxy * vec4(.1031, .103, .0973, .1099));
	q += dot(q, q.wzxy + 33.33);
	return fract((q.xxyz + q.yzzw) * q.zywx);
}

void vertex() {
	int k = int(VERTEX.x + .1);
	float n = VERTEX.y;
	float kind = VERTEX.z;
	vec4 node = source[k];
	vec4 fwd = nose[k];
	vec4 side = chine[k];
	vec4 state = force_state[k];
	float sec = now - node.w;
	float away = smoothstep(.008, .122, state.z);
	float hit = state.w;
	float age = fwd.w;
	float load = smoothstep(4.8, 20.6, state.x);
	float water = (1. - away) * load;
	float flying = load * away * (1. - smoothstep(.642, 1.32, age));
	float intensity = kind < .5 ? flying : (kind < 1.5 ? flying * (1. - smoothstep(.293, .836, age)) : water);
	vec4 rotor = jet_pressure[k];
	float plume_wet = kind < 1.5 && water > .002 && state.z < .06 ? 1. : 0.;
	float seat = (1. - away) * smoothstep(3.21, 13.42, state.x);
	if (plume_wet > .5)
		intensity = seat * (.052 + .948 * rotor.x + .686 * rotor.w);
	breakup = vec4(.0);
	POSITION = vec4(-2., -2., 2., 1.);
	radiance = vec3(0.);
	weights = vec3(0.);
	if (sec >= -.0001 && sec < .579 && intensity > .002) {
		float id = mod(floor(node.w * 108. + .5), 4093.);
		// Breakup follows repeating groups along the chines, never screen noise.
		float sign_side = mod(n, 2.) < .5 ? -1. : 1.;
		vec4 r = salt_random(vec2(n + 1.9, id + 2.7));
		vec4 s = salt_random(vec2(n + 43.6, id - 4.2));
		vec4 q = salt_random(vec2(n + 171.5, id + .91));
		vec4 family = salt_random(vec2(floor(n / 12.) + 43.5 * sign_side, floor(id * .357) + .71));
		float delay = .00925926 * r.w;
		float t = max(.0, sec + delay);
		vec3 front = normalize(fwd.xyz);
		vec3 outboard = normalize(side.xyz) * sign_side;
		vec3 up = normalize(cross(side.xyz, front));
		vec3 dir = normalize(vec3(front.x, .0, front.z));
		vec3 base = node.xyz - dir * state.x * delay;
		base.y -= state.y * delay;
		vec3 launch = base;
		vec3 velocity = dir * state.x;
		float mist = .0;
		float width = .0;
		float fade = smoothstep(.0, .007, t) * (1. - smoothstep(.27, .56, t));
		float drag = 1. + s.y;
		float elongation = 1.;
		float life = .68;
		if (plume_wet > .5) {
			// The rotating nozzle sends a fast central lobe aft. Flecks
			// stripped from the edges travel higher and sideways faster.
			float lane = floor(mod(n, 12.) * .5);
			float core = 1. - step(.5, lane);
			float steam = 1. - step(1.5, lane);
			float clip = step(2.5, lane);
			float energy = sqrt(intensity);
			float stripe = smoothstep(.13, .871, family.z);
			float pulse = .482 + .226 * sin(node.w * 26.48 + .73 * sin(node.w * 17.29)) +
			              .316 * (family.w - .5) + .184 * sin(node.w * 43.675 + sign_side * 2.187);
			float thrust = energy * (.732 + .566 * pulse);
			float stress = abs(rotor.y);
			float turn = clamp(rotor.y * sign_side, -1., 1.);
			float cone = clamp((1. - core) * (.319 + .524 * family.z) + .232 * r.z, .0, 1.);
			float pressure = thrust * (.921 + .303 * hit + .125 * stress);
			float swirl = .72 * sin(node.w * 47.13 + .861 * sin(node.w * 34.61)) + .41 * (family.y - .5);
			float drift = (.86 + 1.084 * rotor.x) * rotor.y;
			float lift = mix(1.07 + 2.19 * family.x, .85 + 3.14 * r.x, clip) + .44 * stress;
			float angle = 6.28318 * (.27 * s.x + family.z + .076 * swirl);
			float radius = .075 * sqrt(q.y);
			launch -= front * 1.634;
			launch += up * (.096 + radius * sin(angle)) + outboard * radius * cos(angle);
			launch.y = max(launch.y, rotor.z + .006 + .038 * s.x);
			float push = 2.27 + (5.591 + 4.36 * family.z + 1.25 * s.y) * pressure;
			velocity = -dir * push;
			velocity += normalize(side.xyz) * (drift * thrust + .427 * swirl);
			velocity += outboard * cone * (.863 + 1.15 * s.y + .724 * stripe + .416 * turn) * energy;
			velocity.y =
			    (lift + core * 1.078 + .75 * q.w + 1.79 * hit) * pressure * plume_shape.y + .63 * cone;
			// In the braking pulse the residual jet bifurcates. Fade toward
			// the sides at water height instead of firing a full plume astern.
			vec3 split = dir * (.319 + 2.542 * family.x) + outboard * (3.113 + 3.17 * stripe + .661 * swirl);
			split.y = 1.417 + 1.959 * r.w + 1.627 * cone;
			velocity = mix(velocity, split, sqrt(rotor.w));
			drag = .374 + .514 * s.y + .28 * stripe + steam * .935;
			// Break apart the fast core after roughly a hull length. A short
			// lateral veil lives longer, drifting back into the white shoulder.
			float local_plume = smoothstep(.009, .093, t);
			float fork = (1. - core) * (.324 + .813 * family.y);
			velocity += outboard * (local_plume * fork * (1.414 + 2.738 * stripe));
			velocity.y += fork * local_plume * (.23 + .931 * family.x);
			fade *= (1. - smoothstep(.029, .113 + .044 * q.x + fork * .031 + .093 * rotor.w, t));
			fade *= 1. - .49 * core * local_plume;
			float growth = smoothstep(.0, .181, t);
			float h = .041 + .047 * s.x + core * .021;
			width = mix((.00196 + .00534 * r.x * r.x) * (.87 + .39 * stripe),
			            h * (.476 + 1.182 * growth + .221 * pulse), steam);
			width *= plume_shape.z;
			mist = steam;
			elongation = mix(1.06 + 1.136 * s.z, 1.135 + q.w * .751, steam);
			life = mix(.791 + .263 * stripe, (.454 + .413 * s.y + .56 * core) * plume_shape.x, steam);
			life *= .833 + .371 * pulse;
			breakup = vec4(1. + steam, family.x, q.z, cone);
		} else if (kind < .5) {
			// Residual hull film detaches along the running strakes after takeoff.
			// Outer sheets contain smaller water drops. The heavy tip stays close
			// to the moving hull while fine spray is stripped off by the air.
			float lane = floor(q.y * 4.);
			float a = lane < .5 ? .096 : (lane < 1.5 ? .333 : (lane < 2.5 ? .473 : .553));
			float z = -.847 + 2.266 * (.79 * family.x + .21 * r.x);
			float chine_y = mix(-.057, .097, smoothstep(.0, .583, a)) + .041 * smoothstep(.355, 1.5, z);
			a *= 1. - .144 * smoothstep(.74, 1.417, z);
			float ripple = sin(16.13 * node.w + family.y * 8.19 + sign_side * 2.16);
			launch += outboard * (a + .043 * (s.w - .5)) + up * (chine_y - .013) - front * z;
			velocity += outboard * (.063 + .97 * q.x + .506 * family.w) -
			            front * (.36 + 3.77 * family.y + .987 * s.y);
			velocity.y += state.y - (.156 + .84 * family.z + .73 * r.z) + .257 * ripple;
			width = (.00112 + .00367 * r.y * r.y) * (.831 + .386 * s.z);
			width *= 1.24 - .673 * smoothstep(.391, 1.21, age);
			drag = .441 + 1.64 * s.x * s.x + 1.29 * (1. - r.y);
			elongation = 1.21 + (1. - smoothstep(.0, .123, t)) * 3.13 * r.w;
			life = (.617 + .326 * q.z) * (.61 + .35 * family.z);
			fade *= exp(-age * 1.32) * smoothstep(-.04, .028, state.z - .023);
			mist = step(.972, q.w);
		} else if (kind < 1.5) {
			// The nozzle is 1.63 m aft, 0.10 m above the model origin. Its short
			// tail drains rapidly as the intake clears the surface. No dry thrust.
			float residual = exp(-3.29 * age);
			float radius = .062 * sqrt(family.x);
			float angle = 6.28318 * (family.z + .089 * s.w);
			launch -= front * 1.638;
			launch += up * (.098 + radius * sin(angle)) + outboard * radius * cos(angle);
			velocity -= front * (1.63 + residual * (8.72 + 14.35 * family.w) + 2.24 * r.x);
			velocity += outboard * (.35 + 1.15 * s.y);
			velocity.y += state.y + (s.w - .61) * 2.177 - .77;
			drag = .38 + 1.39 * s.z;
			width = (.00199 + .00633 * r.y * r.y) * (.621 + residual * 1.27);
			elongation = 1.50 + 2.98 * (1. - smoothstep(.0, .133, t));
			life = .75;
			fade *= .731 * exp(-age * 1.75);
			mist = step(.85, q.w);
		} else {
			// Pressure breaks into fast fingers as the bow loads in a turn.
			// The landing wave travels laterally and continues after impact.
			float outer = clamp(sign_side * side.w * 2.41, -1., 1.);
			float turn = clamp(abs(side.w) * 2.9, .0, 1.);
			float eddy =
			    .5 + .5 * sin(27.83 * node.w + 1.27 * sin(node.w * 17.23 + sign_side) + sign_side * 2.51);
			float force = (.421 + .427 * turn + outer * .218 + hit * 1.453 + .323 * rotor.w) * load;
			float top = smoothstep(.12, .87, family.x) * (.24 + .76 * eddy);
			float fan = (.42 + 1.171 * top) * force;
			float z = .82 - 1.764 * family.w - .09 * r.w;
			launch += outboard * (.583 + .024 * s.y) + front * z;
			launch.y = node.y + .127 + .032 * s.z - .081 * outer;
			velocity = dir * state.x * (.251 + .509 * family.x + .126 * q.z);
			velocity += outboard * (1.55 + 2.984 * s.x + 2.36 * fan);
			velocity.y += .938 + 2.62 * family.z + .94 * s.y + fan * 1.94 + hit * (.7 + 1.976 * r.y);
			drag = .672 + 1.336 * r.x + .73 * s.z;
			width = (.00142 + .00437 * q.y * q.y) * (.926 + .613 * fan);
			elongation = 1.21;
			fade *= clamp(.056 + .68 * turn + .21 * outer + .573 * rotor.w + 1.35 * hit, .0, 1.) *
			        (.45 + .55 * top);
			life = .817;
			mist = step(.948, q.w);
		}
		if (mist > .5 && plume_wet < .5) {
			width *= 7.816 + 10.29 * q.y;
			life *= .057;
			drag *= 1.489;
			elongation = 1.;
		}
		float decay = exp(-drag * t);
		vec3 v = velocity;
		vec3 p = launch + v * (1. - decay) / drag;
		p.y = launch.y + velocity.y * t - 4.905 * t * t;
		p += vec3(-.86, .0, .471) * t * t;
		v.xz *= decay;
		v.y -= 9.81 * t;
		float sun = max(.0, dot(sunward, normalize(p - CAMERA_POSITION_WORLD)));
		float phase = pow(sun, 9.);
		float glitter = pow(q.z, 5.);
		vec3 celestial = mix(vec3(.794, 1.15, 1.31), vec3(1.84, 1.94, 2.16), s.z);
		vec3 glow = mix(vec3(.95, 1., 1.04), colour.rgb, .33 + .611 * phase);
		radiance = glow * exposure * celestial * (.981 + 1.07 * phase + glitter * .69);
		vec3 centre = (VIEW_MATRIX * vec4(p, 1.)).xyz;
		if (plume_wet > .5) {
			float plume_fog = .452 + .61 * family.y + .163 * s.z;
			vec3 wet = mix(vec3(.212, .561, .674), vec3(1.301, 1.579, 1.681), plume_fog);
			vec3 lobe = wet * (.76 + .648 * s.w + glitter * .214);
			radiance = mix(radiance, glow * exposure * lobe * (.902 + 1.425 * phase), .55 + mist * .398);
			// Velocity relative to a camera following the vehicle keeps the
			// streaks aligned with expansion in the moving frame.
			v -= dir * state.x * (.683 + mist * .213);
		}
		vec2 direction = (mat3(VIEW_MATRIX) * v).xy;
		float len = length(direction);
		vec2 axis = direction / max(len, .00001);
		vec2 across = vec2(-axis.y, axis.x);
		float beam = max(.0005, width);
		float shutter = offline ? .000105 : mix(.0012, .000391, plume_wet);
		float lengthwise = beam * elongation + (1. - mist) * len * shutter;
		vec2 delta = beam * across * UV.x + lengthwise * axis * UV.y;
		POSITION = PROJECTION_MATRIX * vec4(centre + vec3(delta, .0), 1.);
		fade *= smoothstep(-.226, .116, p.y - rotor.z) * smoothstep(.38, 1.6, -centre.z);
		fade *= mix(.61, 1., float(offline)) * intensity;
		weights = vec3(life * fade, mist, s.x);
	}
}

void fragment() {
	float z = textureLod(depth_map, SCREEN_UV, 0.).r;
	float a = INV_PROJECTION_MATRIX[2].w;
	float b = INV_PROJECTION_MATRIX[3].w;
	float behind = 1. / max(.00001, z * a + b);
	float depth = 1. / max(.00001, FRAGCOORD.z * a + b);
	float visibility = smoothstep(.0002, .012 + .061 * weights.y, behind - depth);
	float rr = dot(UV, UV);
	float fog = exp(-2.62 * rr) * (1. - smoothstep(.63, 1., rr));
	float knot = 1. - smoothstep(.091, .93, rr);
	float pin = exp(-14.55 * dot(UV - vec2(.23, .187), UV - vec2(.23, .187)));
	ALBEDO = radiance * (.816 + .32 * weights.z + pin * 1.43 * (1. - weights.y));
	if (breakup.x > 1.5) {
		vec2 uv = UV * .5 + .5;
		vec2 id = floor(min(vec2(3.999), breakup.yz * 4.));
		vec2 mask = texture(mist_map, (id + .014 + uv * .972) * .25).rg;
		float cap = 1. - smoothstep(.741, .997, max(abs(UV.x), abs(UV.y)));
		fog = cap * (.22 * fog + .831 * mask.x + .853 * mask.y);
		ALBEDO *= .816 + .516 * mask.y + .24 * mask.x;
	} else if (breakup.x > .5) {
		ALBEDO *= plume_shape.w;
	}
	ALPHA = clamp(visibility * weights.x * mix(knot, fog, weights.y), .0, .93);
}
