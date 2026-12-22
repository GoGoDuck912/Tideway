shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D weave_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D droplet_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skin_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D face_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int skin_finish = 0;
uniform float dew = .0;
uniform sampler2D harbour : filter_linear, repeat_enable;
uniform float evening = .0;
uniform float mist = .0;
uniform float opening = .0;
uniform float eyelid_blend = .128;
uniform vec2 gaze_target = vec2(.0);
varying vec4 col;
varying vec3 tool;
uniform vec4 expression = vec4(.0);

// Per-expression deformations are local to the three-dimensional skull.
// x takes the brow, y the cheek and lip corners, z relaxes the jaw.
// w supplies a small asymmetric action at the leading side.
float bell(vec2 offset) {
	return exp(-dot(offset, offset));
}

#include "res://shaders/include/water_bounce.gdshaderinc"

void vertex() {
	col = CUSTOM2;
	tool = VERTEX;
	if (skin_finish == 8) {
		tool = VERTEX - (CUSTOM0.rgb * 255. - 128.) / 31000.;
		vec3 p = tool * 1000.;
		float x = abs(p.x);
		float f = smoothstep(67., 94., -p.z);
		float asym = expression.w * sign(p.x);
		float brow = bell(vec2((x - 30.) / 20., (p.y - 53.) / 9.5)) * f;
		float pin = bell(vec2((x - 13.) / 12., (p.y - 51.) / 11.)) * f;
		float cheek = bell(vec2((x - 36.) / 23., (p.y - 7.) / 15.)) * f;
		float corner = bell(vec2((x - 20.) / 10., (p.y + 33.) / 9.1)) * f;
		float smile = expression.y;
		float jaw = expression.z * smoothstep(11., 49., -p.y) * (1. - smoothstep(35., 72., x));
		float lip = bell(vec2(x / 19., (p.y + 37.) / 7.4)) * smoothstep(32.1, 36.9, -p.y) * f;
		float cheekbone = bell(vec2((x - 42.) / 17., (p.y - 19.) / 11.)) * f;
		float pull = 1.23 * smile + .573 * asym;
		VERTEX.x += .001 * sign(p.x) *
		            (pin * min(.0, expression.x) * 1.17 + .77 * corner * pull + .71 * cheek * smile);
		VERTEX.y += .001 * (brow * (expression.x * 1.85 + .43 * asym) + .97 * cheek * smile + corner * pull -
		                    1.54 * jaw - .44 * lip * expression.z + .58 * cheekbone * eyelid_blend);
		VERTEX.z += .001 * (1.3 * jaw - .87 * smile * cheek + .38 * pin * min(.0, expression.x));
		// The outer corners close softly against the cheeks, with the lower
		// lip rolling out just a little on the exhale.
		float seam = -34.31 + 1.68 * smoothstep(.38, 17.62, x);
		float delta = p.y - seam;
		float purse = bell(vec2(x / 24.81, delta / 4.17)) * f;
		float depth = smoothstep(89., 102., -p.z);
		// Less projection where the lips join, support the lower vermilion.
		float contact = bell(vec2(x / 17., delta / 2.6)) * depth;
		VERTEX.y += .001 * (-.163 * delta * depth * purse - .051 * delta * contact +
		                    .11 * expression.z * sin(delta * .67) * purse);
		VERTEX.z -= .00051 * purse;
		float motion = col.g * 12. - 9.;
		float close = (eyelid_blend - (motion < .0 ? opening : .0)) * motion;
		VERTEX.y += close * .001;
		if (skin_finish == 8 && abs(motion) > .09) {
			// Slide over the front of the cornea.
			vec2 centre = vec2(abs(VERTEX.x) - .031268, VERTEX.y - .03624);
			float cover = -.07608 - sqrt(max(.000024, .000257 - dot(centre, centre))) - .00054;
			float rim = smoothstep(.1, .5, abs(motion));
			VERTEX.z = mix(VERTEX.z, min(cover, VERTEX.z), rim * eyelid_blend);
		}
	}
	if (skin_finish == 9) {
		vec3 axis = vec3(sign(VERTEX.x) * .031268, .03624, -.076081);
		vec2 f = gaze_target - vec2(sign(axis.x) * .024, -.016);
		mat3 turn = mat3(vec3(cos(f.x), .0, sin(f.x)), vec3(.0, 1., .0), vec3(-sin(f.x), .0, cos(f.x))) *
		            mat3(vec3(1., .0, .0), vec3(.0, cos(f.y), sin(f.y)), vec3(.0, -sin(f.y), cos(f.y)));
		VERTEX = axis + turn * (VERTEX - axis);
		NORMAL = turn * NORMAL;
	}
}

void fragment() {
	int m = skin_finish;
	vec3 paint = pow(max(vec3(0.), col.rgb), vec3(2.2));
	float gloss = .492;
	float reflectance = .288;
	float lacquer = .0;
	float metal = .0;
	float mat = .0;
	float scatter = .0;
	vec3 extra = vec3(.0);
	vec2 a = UV * 7.34;
	vec4 yarn = texture(weave_map, a);
	vec4 rain = texture(droplet_map, a * .727);
	float damp = rain.b;
	float lens = rain.a;
	vec2 bump = (yarn.rg - .5) * .131;
	float ao = col.a;
	if (m == 8) {
		// Smooth blend between the original atlas and the face detail.
		// The side, jaw line and ear retain their native islands.
		vec3 base = texture(skin_texture, UV).rgb * vec3(.822, .644, .548);
		vec3 face = texture(face_texture, UV2).rgb;
		vec3 soft = textureLod(face_texture, UV2, 4.64).rgb;
		vec3 skin = mix(face, face / max(vec3(.32), sqrt(soft * vec3(2.61, 5.9, 9.2))), .142);
		paint = mix(base, skin * vec3(.872, .825, .783), col.a);
		float f = smoothstep(.00021, .00102, length(fwidth(UV2)));
		vec2 pores = texture(weave_map, UV * 20.94).rg - .5;
		vec2 capillary = texture(weave_map, UV * 7.1).ba;
		float noseOil = bell(vec2(tool.x / .018, (tool.y - .003) / .031)) * smoothstep(.077, .1, -tool.z);
		float templeWet =
		    bell(vec2((abs(tool.x) - .048) / .022, (tool.y - .018) / .067)) * smoothstep(.042, .085, -tool.z);
		vec3 micro = face - soft;
		bump = (pores * .093 + vec2(dFdx(micro.g), dFdy(micro.g)) * .4) * (1. - f);
		// Variation is fixed in skin coordinates so pores remain attached
		// during a head turn. More grazing light on the cheek and temple.
		float eye_grain = texture(weave_map, UV * 3.53 + vec2(.312, .031)).b;
		vec2 speckle = texture(weave_map, UV * 5.41 + UV2 * .231).rg - .5;
		float diffusion = clamp(.18 + .432 * templeWet + .239 * noseOil, .0, 1.);
		float eye_rim = pow(1. - clamp(dot(NORMAL, VIEW), .0, 1.), 3.);
		bump += speckle * (.025 + .044 * diffusion);
		paint *= 1. + .06 * (eye_grain - .52);
		paint += vec3(.0231, .0109, .0048) * eye_rim * (.62 + .44 * eye_grain);
		float sheen = .061 * noseOil + .047 * templeWet;
		float film = texture(droplet_map, UV * 1.131 + .338).b * templeWet;
		gloss = .554 - .162 * col.b - .044 * damp - .019 * col.g - sheen - .108 * film;
		lacquer = .026 + .043 * noseOil + .145 * film;
		paint *= .982 + .035 * capillary.x;
		reflectance = .236 + .121 * col.b;
		float brows = bell(vec2((abs(tool.x) - .032) / .025, (tool.y - .054) / .009));
		scatter = (.226 + .145 * templeWet) * (1. - .92 * brows);
		// Remove baked-in hair from the moving upper lid. Preserve the
		// tear duct, the inner crease and some irregularity in pigmentation.
		float eyeX = abs(tool.x) - .03134;
		float above = tool.y - .03624;
		float pupil = abs(eyeX + .0004);
		float crease = above + .0021 * (eyeX / .014) * (eyeX / .014) - .00062 * eyeX / .014;
		float oval = 1. - smoothstep(.0108, .0156, pupil);
		float cover = smoothstep(.077, .088, -tool.z);
		float upperMask = (1. - smoothstep(.0031, .007, abs(crease - .0063))) * oval * cover;
		float rootWeight = smoothstep(.1, .8, eyelid_blend);
		vec3 neutral = textureLod(face_texture, UV2 - vec2(.0, .016), 4.83).rgb;
		vec3 rosy = mix(neutral * vec3(.767, .639, .617), vec3(.261, .098, .061), .184);
		rosy *= .929 + .146 * capillary.x;
		vec3 supple = mix(paint, rosy, .424 + .432 * rootWeight);
		paint = mix(paint, supple, upperMask);
		float fold = exp(-pow(abs(crease - .0093) * 1150., 2.));
		paint *= 1. - .103 * fold * upperMask;
		float upperEdge = max(.0002, .00396 - .00315 * pow(clamp(abs(eyeX) / .0125, .0, 1.), 2.23));
		float rimLine = (1. - smoothstep(.00033, .00169, abs(above - upperEdge))) * oval * cover;
		paint *= 1. - .477 * rimLine;
		float lowerEdge = -.00511 + .0033 * pow(clamp(abs(eyeX + .00062) / .0122, .0, 1.), 2.28);
		float tear = (1. - smoothstep(.00013, .00072, abs(above - lowerEdge))) * oval * cover;
		paint = mix(paint, vec3(.603, .241, .159), .32 * tear);
		gloss = mix(gloss, .157, tear);
		reflectance += .184 * tear;
		extra += vec3(.013, .006, .005) * tear * (1. - eyelid_blend);
		// Occlusion from the upper eyelid as it moves toward the iris.
		float rim = length((vec2(abs(tool.x), tool.y) - vec2(.032, .036)) * vec2(.63, 1.));
		paint = mix(paint, paint * .54 + soft * vec3(.376, .302, .29),
		            eyelid_blend * (1. - smoothstep(.004, .011, rim)));
		float upper = smoothstep(.057, .101, tool.y) * smoothstep(.01, .071, -tool.z);
		float temple = smoothstep(.05, .077, abs(tool.x)) * smoothstep(.027, .067, tool.y);
		paint *= 1. - .33 * max(upper, temple);
		float cavity = 1. - smoothstep(.0, .39, col.r);
		paint = mix(paint, vec3(.125, .024, .015), cavity * .51);
		gloss = mix(gloss, .942, cavity);
		reflectance *= 1. - cavity;
		ao = max(.423, col.r);
		float x = abs(tool.x);
		// Prevent the clear wet lip from scattering the sun through the
		// mouth. Use depth to identify the inner roll even on a smile.
		float slit = tool.y + .03431 - .00168 * smoothstep(.00038, .01762, x);
		float depth = .1149 - .0006 * smoothstep(.0, .006, x) - .0101 * smoothstep(.001, .024, x);
		float deep = smoothstep(.00263, .00411, depth + tool.z);
		float body = smoothstep(.084, .096, -tool.z) * (1. - smoothstep(.0202, .0247, x));
		float rimShade = (1. - smoothstep(.00009, .00089, abs(slit))) * body;
		float inner = deep * (1. - smoothstep(.00189, .0048, abs(slit))) * body;
		float lipRim = (1. - smoothstep(.00171, .00412, abs(slit))) * body;
		float shade = max(rimShade, inner);
		float lipFilm = 1. - max(lipRim, inner);
		float corner = bell(vec2((x - .018) / .006, slit / .00192)) * body;
		paint *= mix(vec3(1.), vec3(.658, .491, .48), corner);
		paint = mix(paint, mix(paint * vec3(.59, .429, .388), vec3(.053, .0089, .0102), inner), shade);
		gloss = mix(gloss, .86, max(lipRim, inner));
		reflectance *= lipFilm;
		lacquer *= lipFilm;
		scatter *= lipFilm;
		ao = mix(ao, .47, inner);
		// At grazing light, suppress direct illumination of opposing
		// surfaces inside the mouth.
		float compress = max(shade, corner * .73);
		paint = mix(paint, vec3(.055, .013, .009), compress * .19);
		extra += vec3(.014, .0024, .0029) * compress;
	} else if (m == 14) {
		bump = vec2(.0);
		paint = vec3(.069, .012, .008);
		gloss = .943;
		reflectance = .032;
		ao = .376;
	} else if (m == 9) {
		// The iris sits behind the cornea. At oblique angles its apparent
		// centre slides slightly beneath the surface of the globe.
		vec2 eye = UV;
		float globe = length(eye);
		vec3 localEye = normalize(transpose(mat3(MODEL_MATRIX)) * mat3(INV_VIEW_MATRIX) * VIEW);
		eye += .057 * localEye.xy * (1. - smoothstep(.0, .443, globe));
		float r = length(eye);
		float az = atan(eye.y, eye.x);
		float fibers = .5 + .156 * sin(az * 48. + r * 29.) + .144 * cos(az * 109. + r * 7.) +
		               .122 * sin(az * 149. - r * 51.) + .12 * sin(az * 23. + r * 4.);
		float ridge = sin(19. * az + .227 * sin(az * 36.1) + r * 11.) * .51 + sin(az * 47. - r * 16.) * .49;
		float grain = 1. - smoothstep(.018, .093, length(fwidth(eye)));
		float boundary = .139 + .037 * evening + .025 * mist + .0041 * ridge;
		vec3 iris = mix(vec3(.023, .042, .027), vec3(.111, .153, .103), fibers);
		iris = mix(iris, vec3(.296, .137, .032) * (.427 + fibers),
		           1. - smoothstep(.174, .282, r + .034 * fibers));
		float edge = .378 + .018 * fibers;
		iris *= .161 + .852 * (1. - smoothstep(.297, edge, r));
		iris *= .021 + .979 * smoothstep(boundary - .017, boundary + .028, r);
		vec2 term = vec2(-eye.x, -eye.y);
		vec2 source = tool.x > .0 ? vec2(.3759, .4576) : vec2(.6317, .4605);
		vec3 organic = texture(face_texture, source + term * vec2(.064, .063)).rgb;
		float pupil = (1. - smoothstep(.251, .383, r)) * .53;
		iris = mix(iris, min(organic, vec3(.206, .212, .184)), pupil);
		float ring = 1. - smoothstep(.001, .019, abs(r - .211 - .026 * ridge));
		iris *= 1. + .183 * ridge * grain;
		iris += vec3(.037, .024, .004) * ring * grain;
		float cornerR = smoothstep(.399, .839, r);
		float vasculature = .5 + .5 * sin(eye.y * 189. + sin(52. * eye.x + 9. * eye.y) * 1.36);
		vec3 sclera = mix(vec3(.324, .291, .26), vec3(.281, .172, .136), cornerR * .921);
		sclera.gb *= 1. - .094 * vasculature * cornerR;
		float top = .288 - gaze_target.y * .481 - .211 * pow(clamp(abs(eye.x) / .831, .0, 1.), 2.14);
		float lidShade = smoothstep(top - .177, top + .029, eye.y);
		float bottom = -.307 - gaze_target.y * .597 + .179 * pow(clamp(abs(eye.x) / .812, .0, 1.), 2.);
		float lowerShade = 1. - smoothstep(bottom - .02, bottom + .096, eye.y);
		iris = mix(vec3(.0022, .0029, .0036), iris, smoothstep(boundary - .018, boundary + .021, r));
		paint = mix(iris, sclera, smoothstep(edge, edge + .042, r));
		// Light below the mobile upper lid reaches a much smaller area than
		// the lower half of the iris. Preserve a dark penumbra on the sclera.
		float root = clamp(.48 + .52 * lidShade - .153 * lowerShade, .0, 1.);
		float lid = smoothstep(.031, .197, eye.y + .341 * eye.x * eye.x + .611 * gaze_target.y);
		float limbus = 1. - smoothstep(.017, .073, abs(r - edge + .019));
		float eye_base = smoothstep(.323, .547, r);
		paint *= 1. - .546 * lidShade - .323 * lowerShade;
		paint *= 1. - .247 * lid;
		paint *= mix(vec3(1.), vec3(.887, .847, .832), eye_base);
		paint *= 1. - .173 * limbus;
		paint *= vec3(.938, .954, .956);
		paint += vec3(.0018, .0033, .0047) * (1. - root) * (1. - eye_base);
		float eye_tear =
		    (1. - smoothstep(.002, .047, abs(eye.y - bottom - .011))) * (1. - smoothstep(.47, .849, r));
		paint = mix(paint, paint * vec3(.803, .733, .674), eye_tear * .792);
		gloss = .168;
		reflectance = .289;
		lacquer = .213;
		ao = (1. - smoothstep(-.34, .227, eye.y)) * .748 + .207;
		paint *= mix(.87, 1.13, 1. - smoothstep(-.32, .27, eye.y));
		vec3 ref = reflect(-VIEW, NORMAL);
		vec3 dir = normalize(mat3(INV_VIEW_MATRIX) * ref);
		vec2 polar = vec2(.595 + (atan(dir.z, dir.x) - mix(-2.36, -.35, evening)) * .159155,
		                  .5 - asin(clamp(dir.y, .014, .99999)) * .31831);
		vec3 dome = min(vec3(6.4), texture(harbour, polar).rgb);
		dome *= mix(vec3(.87, 1., 1.19), vec3(1.1, .66, .417), evening);
		dome = mix(dome, vec3(.359, .417, .495), .769 * mist);
		float sky = smoothstep(-.018, .086, dir.y);
		float horizon = exp(-abs(dir.y - .017) * 36.);
		vec3 sea = mix(vec3(.042, .173, .226), vec3(.23, .109, .05), evening);
		vec3 world = mix(sea, dome, sky) + horizon * vec3(.114, .137, .176);
		float fresnel = .028 + .473 * pow(1. - clamp(dot(NORMAL, VIEW), .0, 1.), 4.);
		float lensPower = clamp(1. - .461 * cornerR - .49 * lowerShade, .0, 1.);
		// A long skylight and a narrower, white corneal highlight.
		float film = exp(-abs(ref.y - .235 - .026 * cos(ref.x * 9.1)) * 15.) * smoothstep(.059, .48, ref.z);
		float sun = clamp(dot(ref, normalize(vec3(-.324, .215, .963))), .0, 1.);
		extra = world * fresnel * lensPower;
		extra += mix(vec3(.039, .057, .078), vec3(.091, .056, .039), evening) * film;
		extra += vec3(.667, .648, .629) * (1. - .78 * mist) * pow(sun, 381.) * smoothstep(-.277, .51, dir.y);
		float lightDot = 1. - smoothstep(.029, .059, length(eye - vec2(.109, .075)));
		// A small, broken catchlight next to the sky gradient. Its offset
		// varies with gaze, world direction and viewing angle.
		vec2 delta = ref.xy - vec2(-.217 + .087 * dir.x, .257 + .027 * dir.y);
		float catchlight = exp(-dot(delta, delta) * 119.);
		float pin = exp(-dot(delta, delta) * 318.);
		vec3 tint = mix(vec3(.792, .898, 1.), vec3(1., .672, .354), evening);
		extra += tint * (.484 * catchlight + 1.176 * pin) * (.441 + .559 * sky) * (1. - .68 * mist);
		extra += vec3(.337, .387, .421) * lightDot;
		// A broken patch of skylight on the curved meniscus.
		float curve = eye.y - .104 - .051 * eye.x + .227 * eye.x * eye.x;
		float eye_sky = exp(-abs(curve) * 32.) * (1. - smoothstep(.107, .416, abs(eye.x + .036)));
		float spark = exp(-dot(eye - vec2(-.117, .096), eye - vec2(-.117, .096)) * 959.);
		float eye_lower = exp(-abs(eye.y - bottom - .011) * 116.);
		extra += vec3(.037, .048, .062) * eye_sky;
		extra += vec3(.97, .98, 1.) * spark * .582;
		extra += vec3(.057, .048, .041) * eye_lower * (.41 + .59 * abs(cos(eye.x * 19.1)));
		extra *= mix(1., .629, eye_base);
		float water = exp(-abs(eye.y - bottom) * 83.) * smoothstep(.08, .41, eye.x + .39);
		extra += water * vec3(.046, .037, .032);
		extra *= 1. - .61 * lidShade;
		paint *= .742 + .276 * (1. - smoothstep(.44, .77, r));
		bump = vec2(.0);
	}
	if (m == 8) {
		// Shared brow-to-root projection on both sides of the scalp seam.
		// Fade into strand shading well before the crown.
		float x = abs(tool.x);
		float temple = smoothstep(.036, .069, x);
		float base = .077 - .024 * temple;
		float cap = .118 - .027 * temple;
		float detail =
		    smoothstep(base - .016, base + .004, tool.y) * (1. - smoothstep(cap - .023, cap, tool.y));
		detail *= smoothstep(.013, .059, -tool.z) * (1. - smoothstep(.063, .078, x));
		vec2 uv = vec2(.502 - 4.156 * tool.x, .112 - 4.16 * (tool.y - .09));
		vec3 roots = texture(face_texture, uv).rgb * vec3(.846, .798, .737);
		float sheen = 1. - smoothstep(.18, .425, roots.r);
		paint = mix(paint, min(roots, vec3(.399, .219, .092)), detail * .927);
		bump *= 1. - .786 * detail;
		reflectance = mix(reflectance, .197, detail);
		gloss = mix(gloss, .571 - .149 * sheen, detail);
		ao = mix(ao, .92, detail);
		// Droplets in a local metric chart. Two length scales keep the
		// displaced normals stable at the bridge of the nose and the cheek.
		float cheek = bell(vec2((x - .041) / .025, (tool.y - .008) / .022));
		float high = bell(vec2((x - .031) / .051, (tool.y - .067) / .013));
		float peak = bell(vec2(tool.x / .014, (tool.y - .017) / .031));
		float lower = bell(vec2(tool.x / .028, (tool.y + .052) / .014));
		float side = smoothstep(.054, .092, -tool.z);
		float keep = 1. - smoothstep(.81, .975, length(fwidth(tool)) * 66.);
		vec2 zone = vec2(tool.x + sign(tool.x) * .315 * (tool.z + .098), tool.y - .186 * tool.z);
		vec4 drops = texture(droplet_map, zone * vec2(6.713, 5.847) + vec2(.219, .83));
		vec4 salt = texture(droplet_map, zone * vec2(14.914, 15.267) + vec2(.171, .531));
		float mask = clamp(.913 * cheek + high + .35 * peak + .57 * lower, .0, 1.) * keep * side;
		float moisture = mask * smoothstep(.0, .98, dew * 1.27);
		float bead = clamp(drops.a + .514 * salt.a, .0, 1.) * moisture;
		float spray = moisture * clamp(.3 + .742 * drops.b + .18 * salt.b, .0, 1.);
		bump += moisture * (.768 * (drops.rg - .5) + .41 * (salt.rg - .5));
		gloss = max(.139, gloss - .096 * spray - .245 * bead);
		reflectance += .09 * spray + .21 * bead;
		paint *= 1. - .033 * spray - .105 * bead;
		lacquer += .126 * spray + .682 * bead;
		lens = max(lens, bead);
		scatter *= 1. - .54 * bead;
		float lip = bell(vec2(x / .018, (tool.y + .038) / .0034)) * smoothstep(.092, .106, -tool.z);
		reflectance += .042 * lip;
		lacquer += .203 * lip;
		gloss -= .046 * lip;
	}
	vec2 dp = dFdx(a);
	vec2 dq = dFdy(a);
	vec3 r = cross(dFdy(VERTEX), NORMAL);
	vec3 s = cross(NORMAL, dFdx(VERTEX));
	vec3 T = r * dp.x + s * dq.x;
	vec3 B = r * dp.y + s * dq.y;
	float mag = inversesqrt(max(1.e-18, max(dot(T, T), dot(B, B))));
	NORMAL = normalize(NORMAL + mag * (T * bump.x + B * bump.y));
	ALBEDO = paint * mix(.52, 1., ao);
	AO = ao;
	vec3 world_normal = mat3(INV_VIEW_MATRIX) * NORMAL;
	EMISSION = extra + water_bounce(ALBEDO, world_normal, mat3(INV_VIEW_MATRIX) * VIEW, ao, .418);
	if (m == 8) {
		// Diffuse warm light across the terminator on the face. Keeping the
		// correction local avoids a full-screen scattering pass for one rider.
		float incidence = dot(world_normal, sun_radiance.xyz);
		float wrap = max(.0, (incidence + .31) / 1.31) - max(.0, incidence);
		float sunlight = sun_radiance.w * (1. - .83 * reflected_weather.x);
		EMISSION += ALBEDO * vec3(.304, .142, .078) * (ao * scatter * wrap * sunlight);
	}
	ROUGHNESS = clamp(gloss, .109, .92);
	METALLIC = metal;
	SPECULAR = reflectance;
	CLEARCOAT = lacquer;
	CLEARCOAT_ROUGHNESS = .27 - .14 * lens;
	BACKLIGHT = paint * vec3(.354, .294, .258) * scatter;
}
