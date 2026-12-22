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

void vertex() {
	forward_axis = vec2(.463, -.886);
	cross_axis = vec2(.886, .463);
	feature = UV.x;
	family = UV.y;
	paint = COLOR.rgb;
	body = VERTEX;
	pace = fract(.7191 * INSTANCE_CUSTOM.z);
	float lane = INSTANCE_CUSTOM.x;
	float speed = INSTANCE_CUSTOM.y;
	float direction = sign(speed);
	float wheelbase = INSTANCE_CUSTOM.w;
	float rail_length = 1436. + .75 * lane;
	float rail_distance = mod(INSTANCE_CUSTOM.z + seconds * speed, rail_length) - 739.;
	float bend = clamp((rail_distance - 286.) / (466. + lane), 0., .75);
	float z = rail_distance - bend * lane;
	float extra = max(z - 635.5, .0);
	// Rigid body tangent to the arc, with the local road gradient.
	vec3 car = VERTEX * wheelbase * vec3(direction, 1., direction);
	float cs = cos(bend), sn = sin(bend);
	float u = (lane + 466. + car.x) * cs - 466. - (extra + car.z) * sn;
	float w = min(z, 286.) + (lane + 466. + car.x) * sn + (extra + car.z) * cs;
	float north = max(.0, z - 432.);
	float south = max(.0, -z - 532.);
	float height = 54. - .000055 * z * z + .000198 * north * north + .000205 * south * south;
	float slope = -.00011 * z + .000396 * north - .00041 * south;
	VERTEX = vec3(-428. + .886 * u + .463 * w, height + car.y + car.z * slope, -501. + .463 * u - .886 * w);
}

#include "res://shaders/include/bonnet.gdshaderinc"
