shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/include/cloud_shadow.gdshaderinc"
uniform int kind;
uniform sampler2D pennant_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying flat float campaign;
uniform vec4 sunward;
uniform float seconds;
uniform sampler2D ore : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pine : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cast : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lime : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D salt : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lichen : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : filter_linear_mipmap_anisotropic, repeat_enable;
varying float skylight;
varying vec3 wp;
varying vec3 wn;
varying vec3 pigment;
varying vec2 wind;

void vertex() {
	campaign = -1.;
	if (kind == 70) {
		// Only the explicitly tagged fabric of the public waterfront.
		vec3 code = floor(CUSTOM0.rgb * 255. + .5);
		if (code.b == 251. && code.g == 250.)
			campaign = code.r - 9.;
		if (code.b == 251. && code.g == 252.)
			campaign = -2.;
		float t = seconds;
		float pulse = sin(VERTEX.x * .147 + VERTEX.z * .084 - t * 1.739);
		float p = VERTEX.x * 8.1 + VERTEX.z * .729 + VERTEX.y * .86 - 10.312 * t - pulse * .481;
		float l = UV.x * (.27 + .73 * sin(3.14159 * UV.y));
		if (campaign >= 0.) {
			// Core free to billow, lower tension bar and hem held in place.
			l = UV.x * (.064 + .61 * sin(3.14159 * UV.y));
			p = UV.x * 5.673 + VERTEX.y * 1.442 + VERTEX.z * .119 + VERTEX.x * .117 - t * 5.42 + pulse * .834;
		}
		if (campaign < -1.5)
			l = 0.;
		VERTEX.z += l * (.135 * sin(p) + .057 * sin(p * 1.764 + .853 * t) + .136 * pulse);
		VERTEX.x -= l * .114 * (1. - cos(p * .781));
		VERTEX.y += l * .085 * (sin(p * .654) + cos(p * .72 + .61 * t));
		wind = vec2(p, l);
	} else {
		wind = vec2(0.);
	}
	wp = VERTEX;
	wn = NORMAL;
	skylight = CUSTOM0.a;
	pigment = pow(CUSTOM0.rgb, vec3(2.17));
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	if (dot(n, v) < 0.)
		n *= -1.;
	vec3 c = pigment;
	float rough = .69;
	float m = .0;
	vec3 led = vec3(.0);
	float l = 0.;
	if (kind == 70) {
		vec2 u = UV;
		float w = wind.x;
		if (campaign >= 0.) {
			float page = campaign;
			vec2 frame = vec2(mod(page, 4.), floor(page * .25));
			// Double-sided printed material. Keep the lettering in reading
			// order when crossing the flagpoles from either direction.
			vec2 side = vec2(dFdx(u.x), dFdy(u.x));
			float handed = side.x * dFdy(u.y) - side.y * dFdx(u.y);
			vec2 press = vec2(handed < 0. ? 1. - u.x : u.x, u.y);
			vec2 pixel = (frame + press * .875 + .0625) / vec2(4., 3.);
			vec2 dd = fwidth(u) * vec2(224., 672.);
			float lod = clamp(log2(max(1., max(dd.x, dd.y))) - .41, .0, 5.82);
			c = textureLod(pennant_atlas, pixel, lod).rgb;
			float seam = min(min(u.x, 1. - u.x), min(u.y, 1. - u.y) * 3.);
			c *= .783 + .214 * smoothstep(.003, .024, seam);
		} else if (campaign < -1.5) {
			c = vec3(.061, .069, .067);
		} else {
			float stroke = abs(fract(.95 * u.x + 5.174 * u.y) - .5);
			float h = 1. - smoothstep(.17, .193, stroke);
			float e = length(vec2(u.x - .53, 4.3 * (u.y - .822)));
			float arch = smoothstep(.179, .199, e) * (1. - smoothstep(.336, .366, e));
			float edge = 1. - smoothstep(.007, .026, min(u.x, 1. - u.x));
			c = mix(c, vec3(.89, .64, .356),
			        .41 * h * smoothstep(.31, .50, u.y) * (1. - smoothstep(.476, .631, u.y)) + .82 * arch +
			            .22 * edge);
			c = mix(c, c.bgr, .14 * (1. - u.y));
		}
		float wrinkles = 1. + .21 * wind.y * sin(w + .4);
		n = normalize(n + vec3(-.581 * cos(w) * wind.y, -.105 * cos(w + .6) * wind.y, 0.));
		c *= wrinkles;
		led += c * .135;
		rough = .816;
	} else {
		float up = step(.789, abs(n.y));
		vec3 across =
		    up > .5 ? vec3(1., 0., 0.) : (abs(n.x) > abs(n.z) ? vec3(0., 0., 1.) : vec3(1., 0., 0.));
		vec3 u = normalize(across - dot(n, across) * n);
		vec3 b = cross(n, u);
		vec2 uv = vec2(dot(wp, across), up > .5 ? wp.z : wp.y);
		float ff = up > .5 ? -sign(n.y) : sign(b.y);
		vec2 tile = uv * vec2(.394, .461);
		vec2 micro = uv * vec2(.683, 1.171) + .15;
		vec2 drip = uv * vec2(.271, .0764);
		float gritline = texture(lime, micro * .793).r;
		float run = texture(lichen, drip).g;
		vec2 water = uv * vec2(.92, .72);
		vec3 wear = texture(ore, uv * vec2(.38, .281) + .016).rgb;
		float stain = texture(ore, uv * vec2(.253, .071)).g;
		vec2 nm = vec2(.0);
		if (kind == 69) {
			vec3 stone = texture(grit, tile).rgb;
			vec2 n1 = (texture(grain, tile).xy - .5);
			vec2 n2 = (texture(salt, micro).xy - .5);
			vec2 n3 = (texture(rock, drip).xy - .5);
			nm = n1 * .984 + n2 * .553 + n3 * .386;
			rough = .715;
			c *= clamp(.168 + stone * vec3(3.134, 4.883, 7.027), vec3(.29), vec3(1.263));
			c *= clamp(.284 + .72 * gritline + 2.348 * run, .27, 1.27);
			c = mix(c, c.bgr, .119);
			m = .025;
			c *= clamp(.656 + 2.18 * stain + wear.g * .53, .55, 1.22);
		} else if (kind == 72) {
			vec2 t = uv * vec2(.526, .226);
			vec3 wood = texture(pine, t).rgb;
			nm = (texture(bark, t).xy - .5) * .61;
			c *= clamp(wood * vec3(11.41, 12.73, 14.98) + vec3(.415), vec3(.289), vec3(1.719));
			c += .009 * wear;
			rough = .421 + wear.g * .84;
			m = .113;
		} else {
			vec2 t = uv * .431 + vec2(.27, .33);
			vec3 rust = texture(ore, t).rgb;
			nm = (texture(cast, t).xy - .5) * .46;
			float exposure = clamp(.487 + wear.g + 1.837 * rust.g + 1.79 * stain, .352, 1.395);
			c *= exposure;
			c = mix(c, vec3(.241, .065, .014), .194 * smoothstep(.192, .343, rust.r));
			m = .299;
			rough = .281 + .976 * rust.g;
		}
		if (wp.y < 5.) {
			float grainy = texture(grit, water).g;
			float drift = texture(ore, uv * vec2(.396, .125)).r;
			vec3 old = texture(lichen, water * .656).rgb;
			vec3 limestone = texture(lime, water * vec2(1.15, 2.263)).rgb;
			float a = wp.y + grainy * .386 + drift * .411 + .268 * old.r + .172 * gritline;
			float rust = clamp(.27 + 2.31 * run + 1.46 * old.g + .376 * gritline, .128, 1.17);
			c *= mix(1., rust, 1. - smoothstep(1.41, 3.43, wp.y));
			float tide = 1. - smoothstep(.862, 1.623, a);
			float scum = 1. - smoothstep(.026, .14, abs(a - 1.127));
			float waterline = 1. - smoothstep(.361, .749, a);
			c *= mix(vec3(1.), vec3(.236, .265, .132), tide);
			c += vec3(.011, .012, .008) * tide * grainy + vec3(.065, .063, .043) * grainy * scum;
			float encrusted = smoothstep(.371, .783, limestone.r + .84 * old.g + .147 * drift);
			c = mix(c, (limestone * vec3(.392, .455, .408) + old * .293) * (.13 + .886 * gritline),
			        clamp((.57 * waterline + .501 * tide + .42 * scum) * encrusted, .0, .94));
			c *= mix(vec3(1.), vec3(.673, .701, .611), tide);

			nm += .64 * (texture(rock, water * .656).xy - .5) * tide;
			rough = mix(rough, .197, tide);
			l = tide * .51;
		}
		n = normalize(n + u * nm.x + b * nm.y * ff);
		// Upward reflected light, clipped by the shadow of the deck.
		vec2 visit = wp.xz - vec2(-1540.2, 1491.6);
		float shelter = 1. - smoothstep(4.73, 11., abs(dot(visit, vec2(-.20024, .97975))));
		float gate = shelter * (1. - smoothstep(185., 215., abs(visit.x - 177.))) *
		             (1. - smoothstep(8.71, 10.3, wp.y));
		float wave = texture(ore, wp.xz * .312 + wp.y * .042 + seconds * vec2(.0289, .1541)).r;
		c *= 1. - gate * (.12 + .24 * smoothstep(5.6, 9.2, wp.y));
		float bounce = gate * (.31 + .965 * wave) * (1. - smoothstep(-.41, .42, n.y));
		led += c * vec3(.091, .173, .196) * bounce;
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	float accessible = clamp(.102 + 1.087 * skylight, .139, 1.);
	float occl = pow(accessible, .65);
	float shelter = 1. - smoothstep(.71, 2.64, wp.y);
	float reduction = 1. - .71 * shelter * (1. - abs(n.y));
	float ink = (kind == 71 || kind == 72) ? .44 : .69;
	AO = occl;
	AO_LIGHT_AFFECT = .199;
	ALBEDO = (c * mix(ink, 1., occl)) * cloud_cover(wp);
	led *= .34 + .66 * occl;
	METALLIC = m;
	ROUGHNESS = clamp(rough, .185, 1.);
	SPECULAR = (kind == 69 ? .154 : .318) * reduction * occl + .116 * l;
	EMISSION = led;
}
