extends SubViewport
## Rasterise a time-stamped ribbon once per frame. The 3D surface samples
## it for displacement, refracted sky and entrained air. No GPU readback.
const DIM = 1216
const METRES = 226.10
const STEP = METRES / DIM
const POINTS = 72
const COLUMNS = 12
var trail_material = ShaderMaterial.new()
var spans = PackedVector4Array()
var flow = PackedVector4Array()
var source = PackedVector4Array()
var jets = PackedVector2Array()
var wake_impulses = PackedVector4Array()
var last_active = false
var last_anchor = Vector2.ZERO
var last_count = 0
var last_span = 0.
var last_max = 0.
var airborne_gaps = PackedVector4Array()
var gap_count = 0
var main_strip: MeshInstance2D


func install(water, noise):
	size = Vector2i(DIM, DIM)
	disable_3d = true
	transparent_bg = true
	use_hdr_2d = true
	handle_input_locally = false
	render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var strip = MeshInstance2D.new()
	main_strip = strip
	var trail_mesh = ArrayMesh.new()
	var vertices = PackedVector2Array()
	var index = PackedInt32Array()
	# Draw the oldest reaches first. A new pressure front displaces the
	# previous one, leaving undisturbed water and its bubbles in place.
	for row in POINTS:
		for col in COLUMNS + 1:
			vertices.append(Vector2(row, col))
	for j in range(POINTS - 2, -1, -1):
		for i in COLUMNS:
			var a = j * (COLUMNS + 1) + i
			var b = a + COLUMNS + 1
			for n in [a, b, a + 1, b, b + 1, a + 1]:
				index.append(n)
	var data = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_INDEX] = index
	trail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	strip.mesh = trail_mesh
	trail_material.shader = preload("res://shaders/wash.gdshader")
	trail_material.set_shader_parameter("trail_noise", noise)
	strip.material = trail_material
	add_child(strip)
	spans.resize(POINTS)
	flow.resize(POINTS)
	source.resize(POINTS)
	jets.resize(POINTS)
	wake_impulses.resize(POINTS)
	airborne_gaps.resize(8)
	water.set_shader_parameter("wake_texture", get_texture())
	water.set_shader_parameter("wake_transform", Vector4.ZERO)


func update_foam(water, path, steer, t, live, sail, birth, inputs, loads, number):
	gap_count = 0
	last_count = 0
	last_span = 0.
	if live:
		for i in mini(number, POINTS):
			var knot: Vector4 = path[i]
			var spot = Vector2(knot.x, knot.y)
			if last_count > 0:
				var prev = Vector2(spans[last_count - 1].x, spans[last_count - 1].y)
				var length = spot.distance_to(prev)
				if length < .065:
					continue
				last_span += length
			spans[last_count] = Vector4(spot.x, spot.y, 0., 0.)
			flow[last_count] = Vector4(last_span, maxf(0., t - knot.w), knot.z, steer[i])
			source[last_count] = birth[i]
			jets[last_count] = inputs[i]
			wake_impulses[last_count] = loads[i]
			last_count += 1
			if t - knot.w > 7.765:
				break
	last_active = last_count > 1 and live and last_span > .48
	main_strip.visible = last_active
	if not last_active:
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		water.set_shader_parameter("wake_transform", Vector4.ZERO)
		return
	# A gap can start at the current transom. Each entry stores the
	# arc bounds and the contact strengths before and after the gap.
	var scan = 0
	while scan < last_count and gap_count < 8:
		if flow[scan].z > .052:
			scan += 1
			continue
		var begin = scan
		while scan < last_count and flow[scan].z <= .052:
			scan += 1
		var newer = flow[begin - 1] if begin > 0 else Vector4(-100., 0., 0., 0.)
		var older = flow[scan] if scan < last_count else Vector4(420., 0., 0., 0.)
		if maxf(newer.z, older.z) < .24:
			continue
		var at = .5 * (newer.x + flow[begin].x)
		var stop = .5 * (older.x + flow[scan - 1].x)
		airborne_gaps[gap_count] = Vector4(at, stop, newer.z, older.z)
		gap_count += 1
	trail_material.set_shader_parameter("break_count", gap_count)
	if gap_count > 0:
		trail_material.set_shader_parameter("trail_breaks", airborne_gaps)
	var lo = Vector2(INF, INF)
	var hi = -lo
	var prior = Vector2.ZERO
	for i in last_count:
		var spot = Vector2(spans[i].x, spans[i].y)
		var after = prior
		if i < last_count - 1:
			after = spot.direction_to(Vector2(spans[i + 1].x, spans[i + 1].y))
		if i == 0:
			prior = after
		var arrow = prior + after
		var tangent = arrow.normalized() if arrow.length_squared() > .095 else after
		var age = flow[i].y
		# Avoid folding back across a low-speed turn. Long after the passage,
		# the breaking edge fades and only the disturbed centre remains.
		var knot = source[i]
		var swell = smoothstep(1., 23., knot.x)
		var width = (
			(
				1.32
				+ minf(
					25.,
					(
						(.296 + .026 * absf(flow[i].w)) * minf(flow[i].x, knot.x * age + 1.1)
						+ age * (1.6 + .34 * swell)
						+ knot.y * age * 1.2
					)
				)
			)
			* (.691 if sail else 1.)
		)
		width = minf(width, 3.1 + age * (1.7 + .35 * knot.x))
		if i == last_count - 1:
			width = maxf(1.16, width * .776)

		if not sail:
			width += minf(1.347, flow[i].x * .137) * swell
		var m = wake_impulses[i]
		width += minf(3.61, (.85 * absf(m.y) + .43 * absf(m.x)) * age * 1.51)
		var n = Vector2(tangent.y, -tangent.x) * width
		spans[i] = Vector4(spot.x, spot.y, n.x, n.y)
		lo = lo.min(spot - n.abs())
		hi = hi.max(spot + n.abs())
		prior = after
	# Snap to world texels. A trimmed knot or camera movement can no longer
	# shift the entire field by a fraction of a sample.
	last_max = maxf((hi - lo).x, (hi - lo).y)
	var step = maxf(STEP, ceilf((last_max + 1.) * 8.) / (DIM * 8.))
	last_anchor = ((hi + lo) * .5).snapped(Vector2.ONE * step)
	var rect = Vector4(last_anchor.x, last_anchor.y, 1. / (step * DIM), 1.)
	trail_material.set_shader_parameter("trail_origin", rect)
	trail_material.set_shader_parameter("trail_frame", Vector4(DIM, float(last_count - 1), t, float(sail)))
	trail_material.set_shader_parameter("trail_samples", spans)
	trail_material.set_shader_parameter("trail_flow", flow)
	trail_material.set_shader_parameter("knot_speed", source)
	trail_material.set_shader_parameter("jet_samples", jets)
	trail_material.set_shader_parameter("motion_samples", wake_impulses)
	trail_material.set_shader_parameter("trail_length", last_span)
	water.set_shader_parameter("wake_transform", rect)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
