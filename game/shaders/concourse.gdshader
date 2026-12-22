shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/boardwalk.gdshaderinc"
uniform float seconds;
uniform sampler2D tailoring : source_color, filter_linear_mipmap, repeat_disable;
varying flat vec4 persona;
varying flat float outfit;
varying vec3 garment;
varying float occlusion;

mat2 orbit(float angle) {
	float c = cos(angle), s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

void vertex() {
	vec4 info = INSTANCE_CUSTOM;
	float seed = info.x;
	float tone = info.y;
	float phase = info.w;
	float moving = step(.1, info.z);
	float t = (seconds + 53.131 * phase) * (.91 + seed * .264);
	float scale = length(MODEL_MATRIX[0].xyz);
	vec4 walk = pedestrian_pose(seconds, info, scale, MODEL_MATRIX[3].xz);
	float pace = walk_pace(info, scale, walk);
	garment = VERTEX;
	outfit = round(UV.x);
	persona = info;
	float theta = t * 5.61 + tone * 6.28;
	float gait = sin(theta);
	float side = sign(VERTEX.z);
	float lift = max(.0, side * cos(theta)) * moving;
	float posture = (seed - .41) * .14;
	float spread = (.5 - tone) * .118;
	vec3 normal = NORMAL;
	vec3 actor = VERTEX;
	vec4 blend = CUSTOM0;
	int mat = int(outfit) % 10;
	int cut = int(outfit) / 10;
	bool bag = (mat == 2 && fract(seed * 15.871 + phase * 9.721) > .411);
	bool hat = (mat == 6 && fract(seed * 5.694 + phase * 11.216) < .708);
	bool glasses = (mat == 7 && fract(seed * 17.41 + phase * 6.283) > .308);
	if (bag || hat || glasses) {
		// Collapse unused attached pieces. A point emits no triangles.
		actor = vec3(.0, 1.21, .0);
		blend = vec4(.0);
	}
	if (mat == 4 && (cut == 0 || cut == 2 || cut == 4 || cut == 7) &&
	    fract(seed * 5.694 + phase * 11.216) >= .708) {
		actor.y -= .039 * smoothstep(1.73, 1.821, actor.y);
	}
	if (mat == 4 && (cut == 1 || cut == 5)) {
		float swing = 1. - smoothstep(1.29, 1.639, actor.y);
		actor.z += swing * (.021 * sin(t * 2.921) + .036 * gait * moving);
		actor.x -= swing * (.014 + .021 * moving) * (.78 + .54 * cos(t * 2.417));
	}
	float frame = fract(3.551 * phase + 1.147 * seed);
	float upper = smoothstep(.73, 1.158, actor.y) * (1. - smoothstep(1.38, 1.537, actor.y));
	actor.x *= 1. + upper * (frame - .391) * .33;
	actor.z *= 1. + upper * (frame - .391) * .203;
	if (blend.z > .001) {
		float f = clamp(1. - (actor.y - .104) / .821, .0, 1.);
		vec3 shoe = walk_stride(moving, side, theta, spread, posture, pace);
		float lever = f * f * (3. - 2. * f);
		vec3 offset = shoe * vec3(f, lever, f);
		offset.x += lift * (.119 * (f - smoothstep(.5, .95, f)) + .119 * sin(3.14159 * f));
		float roll = (.61 * lift + .21 * side * gait * moving) * (1. - smoothstep(.055, .178, actor.y));
		offset.y -= max(-.061, actor.x - .056) * roll * .38;
		actor += offset * blend.z;
		normal.xy = orbit(-.31 * roll + .8 * shoe.x * (1. - lever)) * normal.xy;
	}
	if (blend.x > .002) {
		// Rotate independently around the fitted shoulder and elbow centres.
		float gesture = step(.567, fract(phase * 23.321 + side * .319)) * (1. - moving);
		float idle = .079 * sin(t * 1.474 + side) * (.63 + .41 * phase);
		float swing = -.443 * side * gait * moving + idle + .143 * (seed - .461) +
		              .074 * sin(9.616 * phase + side * 7.234);
		float bend = gesture * (.603 + .275 * sin(t * 1.22) + .161 * sin(t * .619)) +
		             .113 * moving * (1. - side * gait);
		vec2 elbow = vec2(-.019, 1.174);
		vec2 pivot = vec2(.006, 1.439);
		vec2 arm = mix(actor.xy, orbit(bend) * (actor.xy - elbow) + elbow, blend.y);
		actor.xy = mix(arm, orbit(swing) * (arm - pivot) + pivot, blend.x);
		actor.z += blend.x * side * (.009 + .018 * sin(t * 1.59) + .022 * gesture) *
		           (1. - smoothstep(.848, 1.421, actor.y));
		normal.xy = orbit(blend.x * swing + blend.y * bend) * normal.xy;
	}
	if (blend.w > .001) {
		float look = (posture * 3.11 + .213 * sin(t * 1.216) + .137 * sin(t * .571)) * blend.w;
		float nod = (.029 * sin(2.414 * t) - .134 * step(.641, phase) + .043 * seed) * blend.w;
		actor.xy = orbit(nod) * (actor.xy - vec2(.027, 1.574)) + vec2(.027, 1.574);
		actor.xz = orbit(look) * (actor.xz - vec2(.024, 0.)) + vec2(.024, 0.);
		normal.xy = orbit(nod) * normal.xy;
		normal.xz = orbit(look) * normal.xz;
	}
	float turn =
	    moving * gait * (.138 * smoothstep(1.064, 1.478, actor.y) - .038 * smoothstep(.59, .871, actor.y));
	turn += .058 * sin(t * 1.437 + phase) * smoothstep(1.181, 1.579, actor.y);
	actor.xz = orbit(turn) * actor.xz;
	normal.xz = orbit(turn) * normal.xz;
	float chest = smoothstep(.81, 1.57, actor.y);
	actor.z += chest * (.021 * gait * moving + .009 * sin(t * 1.373) + .044 * posture);
	actor.x += chest * (.014 + .006 * sin(t * 1.26) + .139 * posture);
	actor.y += smoothstep(.0, .884, actor.y) * (.033 * moving * (1. - gait * gait) + .004 * sin(3.61 * t));
	occlusion = UV.y * (.67 + .33 * smoothstep(.057, .692, actor.y));
	actor.xz = walk_turn(actor.xz, walk) + walk.xy;
	normal.xz = walk_turn(normal.xz, walk);
	VERTEX = actor;
	NORMAL = normalize(normal);
}

vec3 fabric(float x) {
	if (x < .133)
		return vec3(.754, .741, .708);
	if (x < .224)
		return vec3(.057, .189, .265);
	if (x < .303)
		return vec3(.461, .119, .077);
	if (x < .426)
		return vec3(.029, .055, .097);
	if (x < .541)
		return vec3(.173, .328, .458);
	if (x < .616)
		return vec3(.462, .343, .291);
	if (x < .738)
		return vec3(.061, .142, .118);
	if (x < .839)
		return vec3(.223, .103, .137);
	if (x < .92)
		return vec3(.54, .629, .709);
	return vec3(.491, .276, .096);
}

void fragment() {
	int style = int(outfit * .1);
	int part = int(outfit) - style * 10;
	float seed = persona.r;
	float tone = persona.g;
	float phase = persona.a;
	float hue = fract(phase * 6.784 + seed * 7.126);
	vec4 t = texture(tailoring, UV2);
	vec3 base = t.rgb;
	float value = dot(base, vec3(.278, .644, .078));
	float rough = .736;
	float spec = .183;
	float skin = 0.;
	if (part == 1) {
		vec3 pants = phase < .275  ? vec3(.041, .073, .113)
		             : phase < .5  ? vec3(.193, .161, .121)
		             : phase < .78 ? vec3(.029, .04, .056)
		                           : vec3(.116, .211, .293);
		vec3 jacket = fabric(seed);
		float waist = smoothstep(.972, 1.051, garment.y);
		if (style == 0) {
			vec3 wool = mix(vec3(.792, .772, .783), pants * 9., .831);
			base *= mix(wool, vec3(1.), smoothstep(.071, .173, value));
		} else if (style == 6) {
			base *= mix(pants * 6.7, jacket * 4.731, waist);
		} else {
			float response = style == 2 ? .694 : style == 1 || style == 7 || style == 5 ? .192 : .101;
			if ((style == 1 || style == 7) && hue < .631 && garment.x > .067 && abs(garment.z) < .108 &&
			    garment.y > 1.212 && garment.y < 1.471) {
				value = mix(value, .184, smoothstep(.19, .44, value));
			}
			float body = mix(1., value / response, .828);
			vec3 calf = style == 3 ? base * 1.44 : mix(pants * (.324 + value * 4.78), base, .24);
			base = mix(calf, jacket * body, waist);
			base = mix(base, t.rgb, style == 3 ? .204 : .052);
		}
	} else if (part == 3) {
		if (style == 6) {
			base *= mix(vec3(.768, .591, .53), vec3(1.87, 1.84, 1.79), tone);
		} else {
			base *= mix(vec3(.182, .132, .113), vec3(1.047, .962, .917), smoothstep(.032, .85, tone));
		}
		rough = .624;
		spec = .232;
		skin = 1.;
	} else if (part == 4 || part == 9) {
		if (t.a < (part == 4 ? .34 : .213))
			discard;
		vec3 brown = hue > .821 && tone > .394 ? vec3(.249, .147, .063)
		                                       : mix(vec3(.012, .009, .008), vec3(.081, .039, .017), hue);
		if (hue < .136)
			brown = vec3(.24, .226, .222);
		float scale = style == 0 ? .021 : style == 1 ? .047 : style == 2 ? .059 : style == 7 ? .543 : .022;
		base = brown * min(2.91, .227 + .77 * value / scale);
		rough = .548;
		spec = .237;
	} else if (part == 5) {
		base = mix(base, vec3(value) * vec3(.642, .671, .72), step(.641, hue));
		rough = .49;
		spec = .337;
	} else if (part == 2) {
		vec3 nylon = mix(vec3(.015, .022, .033), vec3(.154, .062, .031), smoothstep(.44, .93, hue));
		base = nylon * (.441 + 1.24 * UV2.x);
		if (UV2.x > .74)
			base = mix(base, vec3(.357, .383, .396), .619);
		rough = .625;
	} else if (part == 7) {
		base = UV2.x > .46 ? vec3(.008, .008, .007) : vec3(.016, .026, .034);
		rough = .184;
		spec = .528;
	} else if (part == 6) {
		base *= mix(vec3(.712, .687, .591), vec3(2.71, 2.36, 1.99), seed);
	} else if (part == 8) {
		spec = .527;
		rough = .266;
		base *= .71;
	}
	float shading = .441 + .559 * occlusion;
	ALBEDO = base * shading;
	AO = mix(.347, 1., occlusion);
	BACKLIGHT = base * (.048 + skin * .12) * shading;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
