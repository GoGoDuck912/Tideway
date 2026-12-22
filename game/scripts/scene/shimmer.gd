extends CompositorEffect
## Reproject geometry from the actual (projection-corrected) render camera.
## The history uses the square root of scene-linear light. Store previous eye-space depth in
## the fourth channel. A separate history pair belongs to each viewport.
## The active player camera alone owns this effect, never either mirror.
const NAMESPACE = &"Foreshore"
const PASS = [&"rising", &"falling"]
const SHADER = """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D hdr;
layout(set = 0, binding = 1) uniform sampler2D distance_texture;
layout(set = 0, binding = 2) uniform sampler2D history;
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2D plate;

layout(push_constant, std430) uniform Parameters {
	vec4 raster; // inverse width, inverse height, history weight, padding
	vec4 lens; // inverse xy, z coefficient, z constant (reverse Z)
	vec4 prev; // previous xy, maximum history slope, rejection scale
	vec4 up; // world height
	vec4 east;
	vec4 down;
	vec4 aft;
	vec4 contact; // gain, local radius, bias, maximum pixel reach
} camera;

// aerial perspective. Push constants are full (128 bytes).
layout(set = 0, binding = 4, std140) uniform Air {
	vec4 haze; // horizon in-scatter (scene linear), marine layer density per metre
	vec4 ray; // Rayleigh scale, layer scale height, blue gain, unused
} air;
const vec3 axis = vec3(.25, .58, .17);

// Reconstruct the normal from the least discontinuous pairs of depth taps.
// The tiled GPU already has main-camera depth. Reusing it here avoids
// submitting the entire city once more just to obtain a normal texture.
vec3 abut(ivec2 point, ivec2 delta, vec3 pos, vec2 stepUV) {
	ivec2 p = clamp(point + delta, ivec2(0), imageSize(hdr) - 1);
	float raw = texelFetch(distance_texture, p, 0).r;
	float s = camera.lens.w / max(.00000001, raw + camera.lens.z);
	return pos * (s / (-pos.z) - 1.) + vec3(stepUV * vec2(p - point) * s, .0);
}

float lobe(vec3 v, vec3 n, float falloff) {
	float len = dot(v, v);
	return max(.0, dot(v, n) * inversesqrt(max(len, 1e-10)) - camera.contact.z) * max(.0, 1. - len * falloff);
}

float port(ivec2 px, vec3 pos, float world) {
	float d = -pos.z;
	// the open sea surface (|height| under the chop) no longer pays for the
	// 20 depth taps; contact shading starts just above the waterline.
	float mask = (1. - smoothstep(150., 430., d)) * smoothstep(.1, .46, world);
	if (mask <= .00001)
		return 1.;
	vec2 stepUV = 2. * camera.lens.xy * camera.raster.xy;
	vec3 ex = abut(px, ivec2(1, 0), pos, stepUV);
	vec3 wx = abut(px, ivec2(-1, 0), pos, stepUV);
	vec3 ey = abut(px, ivec2(0, 1), pos, stepUV);
	vec3 wy = abut(px, ivec2(0, -1), pos, stepUV);
	vec3 x = abs(ex.z) < abs(wx.z) ? ex : -wx;
	vec3 y = abs(ey.z) < abs(wy.z) ? ey : -wy;
	vec3 n = cross(x, y);
	float n2 = dot(n, n);
	n *= inversesqrt(max(1e-21, n2));
	if (dot(n, pos) > .0)
		n = -n;
	float radius = camera.contact.y * clamp(.234 + .174 * d, .095, 3.4);
	float falloff = 1. / (radius * radius);
	float pixel = clamp(radius / (d * abs(stepUV.y)), 3.6, camera.contact.w);
	float near = lobe(ex, n, falloff) + lobe(wx, n, falloff) + lobe(ey, n, falloff) + lobe(wy, n, falloff);
	// Paired, rotated samples. No random phase, grain or frame-to-frame jitter.
	// Every contact sample refers to the current frame, including moving limbs.
	vec2 axis = vec2(.36464, .93115);
	mat2 turn = mat2(vec2(.36235775, .93203909), vec2(-.93203909, .36235775));
	float sum = .0;
	for (int i = 0; i < 8; i++) {
		float t = (float(i) + .5) * .125;
		float rad = 1.57 + (pixel - 1.57) * t * t;
		ivec2 k = ivec2(round(axis * rad));
		sum += lobe(abut(px, k, pos, stepUV), n, falloff);
		sum += lobe(abut(px, -k, pos, stepUV), n, falloff);
		axis = turn * axis;
	}
	float loss = .21 * near + sum * .0625;
	return 1. - clamp(loss * mask * camera.contact.x, .0, .59);
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, imageSize(hdr))))
		return;
	vec2 uv = (vec2(px) + .5) * camera.raster.xy;
	float raw = texelFetch(distance_texture, px, 0).r;
	float d = camera.lens.w / max(1e-9, raw + camera.lens.z);
	vec4 sight = vec4(d * vec3((uv * 2. - 1.) * camera.lens.xy, -1.), 1.);
	float world = dot(sight, camera.up);
	// Only resolve the static shoreline. A translucent wake or a stamped
	// droplet over the near sea must not be fed back through history.
	float mask = smoothstep(16., 54., d) * smoothstep(.49, 2.7, world);
	if (raw < 1e-8 || d > 7150.)
		mask = 0.;
	vec4 latest = imageLoad(hdr, px);
	vec3 c = latest.rgb;
	float ao = 1.;
	if (camera.contact.x > .0) {
		ao = port(px, sight.xyz, world);
		// Protect reflected sky, helmet glints and the illuminated speed readout.
		c *= mix(ao, 1., smoothstep(.08, .926, dot(c, axis)) * .685);
	}
	vec3 l = sqrt(max(c, vec3(.0)));
	float confidence = mask * camera.raster.z;
	if (confidence > .001) {
		float expected = -dot(sight, camera.aft);
		vec2 previous = .5 + .5 * camera.prev.xy * vec2(dot(sight, camera.east), dot(sight, camera.down)) /
		                         max(.01, expected);
		vec2 displacement = (uv - previous) / camera.raster.xy;
		vec4 delayed = textureLod(history, previous, 0.);
		float mismatch = abs(expected - delayed.a) / max(2.3, expected);
		float valid = 1. - smoothstep(.009, .138, mismatch);
		float travel = length(displacement);
		vec2 boundary = min(previous, 1. - previous) / camera.raster.xy;
		float edge = smoothstep(.5, 2., min(boundary.x, boundary.y));
		float speed = (1. - smoothstep(29., 86., travel)) * smoothstep(.018, .36, travel);
		// Suppress extra blur in the direction of sub-pixel bilinear travel.
		// A negatively weighted pair on each axis restores mid-band contrast.
		vec2 frac = fract(displacement);
		vec2 fracGain = frac * (1. - frac) * 4.;
		vec3 lr = textureLodOffset(history, previous, 0., ivec2(-1, 0)).rgb +
		          textureLodOffset(history, previous, 0., ivec2(1, 0)).rgb;
		vec3 ud = textureLodOffset(history, previous, 0., ivec2(0, -1)).rgb +
		          textureLodOffset(history, previous, 0., ivec2(0, 1)).rgb;
		vec3 h = delayed.rgb;
		vec3 detail = ((2. * h - lr) * fracGain.x + (2. * h - ud) * fracGain.y) * (.25 * camera.prev.z);
		h += clamp(detail, -.105 * h - .016, .103 * h + .022) * valid;
		float change = abs(dot(l - h, axis)) / (.117 + dot(l + h, axis));
		float animate = 1. - smoothstep(.071, .241, change);
		// Foreground edges win immediately. Tiny gaps between distant rails
		// still receive a bounded contribution, even on a mixed-depth texel.
		float cover = mix(valid, 1., camera.prev.w * smoothstep(57., 151., d));
		confidence *= edge * cover * speed * (.274 + .726 * animate);
		vec3 interval = vec3(.299) * (.285 + l);
		l += clamp(h - l, -interval, interval) * confidence;
		c = l * l;
	} else
		confidence = .0;
	imageStore(plate, px, vec4(l, clamp(d, .0, 10000.)));
	if (air.haze.a > .0 && raw >= 1e-8) {
		// Wavelength dependent extinction (distance blueing) plus a low marine
		// layer integrated analytically along the ray: far shores and the sea
		// horizon join the sky while tower crowns and the arch stay clear.
		float len = d * length(vec3((uv * 2. - 1.) * camera.lens.xy, 1.));
		float h0 = max(camera.up.w, .0);
		float k = clamp((world - h0) / air.ray.y, -30., 30.);
		float layer = exp(-h0 / air.ray.y) * (abs(k) < .002 ? 1. : (1. - exp(-k)) / k);
		float tm = exp(-air.haze.a * len * layer);
		vec3 tr = exp(-vec3(5.8, 13.5, 33.1) * 1e-6 * air.ray.x * len);
		c = c * tr * tm + (1. - tr) * tm * air.haze.rgb * vec3(.52, .8, 1.3) * air.ray.z +
		    (1. - tm) * air.haze.rgb;
	}
	imageStore(hdr, px, vec4(c, latest.a));
}
"""
var device: RenderingDevice
var pipeline: RID
var program: RID
var sampler: RID
var depth_sampler: RID
var previous = Transform3D.IDENTITY
var prior_lens = Vector2.ONE
var tick = 0
var reduce = .713
var shape = Vector2(.552, .445)
var viewport_size = Vector2i.ZERO
var local_ao = Vector4.ZERO
var haze = Vector4.ZERO
var ray = Vector4(.68, 110., 1., 0.)
var air_buffer: RID
var loaded = false


func _init():
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	device = RenderingServer.get_rendering_device()
	if device != null:
		RenderingServer.call_on_render_thread(prepare)


func prepare():
	var source = RDShaderSource.new()
	source.source_compute = SHADER
	var spirv = device.shader_compile_spirv_from_source(source, true)
	if not spirv.compile_error_compute.is_empty():
		push_error(spirv.compile_error_compute)
		return
	program = device.shader_create_from_spirv(spirv, "Harbour depth history")
	if not program.is_valid():
		return
	pipeline = device.compute_pipeline_create(program)
	var point = RDSamplerState.new()
	point.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	point.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	depth_sampler = device.sampler_create(point)
	var linear = RDSamplerState.new()
	linear.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	linear.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler = device.sampler_create(linear)
	air_buffer = device.uniform_buffer_create(32, PackedFloat32Array([0, 0, 0, 0, 1, 110, 1, 0]).to_byte_array())
	loaded = pipeline.is_valid() and sampler.is_valid() and depth_sampler.is_valid() and air_buffer.is_valid()


func _notification(what):
	if what == NOTIFICATION_PREDELETE and device:
		if program.is_valid():
			device.free_rid(program)
		if sampler.is_valid():
			device.free_rid(sampler)
		if depth_sampler.is_valid():
			device.free_rid(depth_sampler)
		if air_buffer.is_valid():
			device.free_rid(air_buffer)


func slot(idx, resource, kind = false):
	var uniform = RDUniform.new()
	uniform.binding = idx
	if kind:
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		uniform.add_id(depth_sampler if idx == 1 else sampler)
	else:
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.add_id(resource)
	return uniform


func _render_callback(where, data):
	if where != effect_callback_type or not loaded:
		return
	var buffers: RenderSceneBuffersRD = data.get_render_scene_buffers()
	var optics: RenderSceneData = data.get_render_scene_data()
	if not buffers or not optics or buffers.get_view_count() != 1:
		return
	var size = buffers.get_internal_size()
	if size.x < 32 or size.y < 32:
		return
	var initial = not buffers.has_texture(NAMESPACE, PASS[1])
	if not initial and size != viewport_size:
		buffers.clear_context(NAMESPACE)
		initial = true
	var source = buffers.get_color_layer(0)
	var depth = buffers.get_depth_layer(0)
	if not source.is_valid() or not depth.is_valid():
		return
	if initial:
		var flags = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		for key in PASS:
			var rid = buffers.create_texture(
				NAMESPACE,
				key,
				RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
				flags,
				RenderingDevice.TEXTURE_SAMPLES_1,
				size,
				1,
				1,
				true,
				false
			)
			if not rid.is_valid():
				return
		viewport_size = size
	var view = optics.get_cam_transform()
	var lens = optics.get_cam_projection()
	var relative = previous.affine_inverse() * view
	var f = relative.basis
	var eye = relative.origin
	var use = (
		not initial
		and tick > 0
		and eye.length_squared() < 13.5
		and f.z.z > .996
		and f.y.y > .997
		and absf(lens.y.y / prior_lens.y - 1.) < .09
	)
	var pc = (
		PackedFloat32Array(
			[
				1. / size.x,
				1. / size.y,
				reduce if use else .0,
				.0,
				1. / lens.x.x,
				1. / lens.y.y,
				lens.z.z,
				lens.w.z,
				prior_lens.x,
				prior_lens.y,
				shape.x,
				shape.y,
				view.basis.x.y,
				view.basis.y.y,
				view.basis.z.y,
				view.origin.y,
				f.x.x,
				f.y.x,
				f.z.x,
				eye.x,
				f.x.y,
				f.y.y,
				f.z.y,
				eye.y,
				f.x.z,
				f.y.z,
				f.z.z,
				eye.z,
				local_ao.x,
				local_ao.y,
				local_ao.z,
				local_ao.w
			]
		)
		. to_byte_array()
	)
	var history = buffers.get_texture(NAMESPACE, PASS[tick & 1])
	var next = buffers.get_texture(NAMESPACE, PASS[(tick + 1) & 1])
	device.buffer_update(
		air_buffer,
		0,
		32,
		PackedFloat32Array([haze.x, haze.y, haze.z, haze.w, ray.x, ray.y, ray.z, ray.w]).to_byte_array()
	)
	var block = RDUniform.new()
	block.binding = 4
	block.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	block.add_id(air_buffer)
	var inputs = [slot(0, source), slot(1, depth, true), slot(2, history, true), slot(3, next), block]
	var set0 = UniformSetCacheRD.get_cache(program, 0, inputs)
	var encoder = device.compute_list_begin()
	device.compute_list_bind_compute_pipeline(encoder, pipeline)
	device.compute_list_bind_uniform_set(encoder, set0, 0)
	device.compute_list_set_push_constant(encoder, pc, pc.size())
	device.compute_list_dispatch(encoder, (size.x + 7) / 8, (size.y + 7) / 8, 1)
	device.compute_list_end()
	previous = view
	prior_lens = Vector2(lens.x.x, lens.y.y)
	tick += 1
