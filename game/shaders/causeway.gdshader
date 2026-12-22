shader_type spatial;
render_mode cull_disabled;
uniform float seconds;
uniform float lamps;
varying flat vec3 paint;
varying flat float feature;
varying vec3 body;
varying flat float family;
varying flat float pace;
varying flat vec2 forward_axis;
varying flat vec2 cross_axis;

uniform sampler2D road_profile : filter_nearest, repeat_disable;
uniform float run_length = 1.;
uniform float service_length = 1.;
uniform int sections = 1;

// Position is sampled once per vehicle, not at the wheels or vertex.
// Keeps every car rigid through the crest and the turning approaches.
void vertex() {
	feature = UV.x;
	family = UV.y;
	paint = COLOR.rgb;
	body = VERTEX;
	pace = fract(.7191 * INSTANCE_CUSTOM.z);
	float lane = INSTANCE_CUSTOM.x;
	float direction = sign(INSTANCE_CUSTOM.y);
	float s = mod(seconds * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z, service_length);
	float u = s * float(sections) / run_length;
	int i = clamp(int(floor(u)), 0, sections - 1);
	vec4 lo = texelFetch(road_profile, ivec2(i, 0), 0);
	vec4 hi = texelFetch(road_profile, ivec2(i + 1, 0), 0);
	vec4 along = mix(lo, hi, clamp(u - float(i), 0., 1.));
	vec3 baseline = normalize(hi.xyz - lo.xyz);
	vec3 across = normalize(vec3(baseline.z, 0., -baseline.x));
	vec3 upright = cross(baseline, across);
	forward_axis = baseline.xz;
	cross_axis = across.xz;
	vec3 car = VERTEX * INSTANCE_CUSTOM.w * vec3(direction, 1., direction);
	VERTEX = along.xyz + across * (lane * along.w + car.x) + upright * car.y + baseline * car.z;
	// A low approach wall or a cutting masks the end of the road. Buses
	// and rail services may have substantial gaps between crossings.
	if (s > run_length) {
		VERTEX = hi.xyz - vec3(0., 123., 0.);
	}
}

#include "res://shaders/include/bonnet.gdshaderinc"
