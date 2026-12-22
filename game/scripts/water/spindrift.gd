extends RefCounted
## The race shares a single world-space wake field. The original hero
## ribbon and the three rivals use the same pressure and foam solver.
## Only pose histories are duplicated. The spray mesh is also shared.
const POINTS = 72
var tracks = []
var floor_field
var current = [false, false, false]
var active = false
var draw_calls = 0
var materials = []
var field_was_set = false


class Ribbon:
	var spans = PackedVector4Array()
	var flow = PackedVector4Array()
	var source = PackedVector4Array()
	var drive = PackedVector2Array()
	var surface_impulses = PackedVector4Array()
	var knots = []
	var strip: MeshInstance2D
	var plume = preload("res://scripts/water/spray.gd").new()
	var active = false
	var bank = .0
	var moved = .0
	var updated = -10.
	var part
	var arc = .0
	var total = 0

	func setup(world, r):
		spans.resize(POINTS)
		flow.resize(POINTS)
		source.resize(POINTS)
		drive.resize(POINTS)
		surface_impulses.resize(POINTS)
		var field = r.foam_field
		strip = MeshInstance2D.new()
		strip.mesh = field.main_strip.mesh
		strip.z_index = -1
		strip.material = field.trail_material.duplicate()
		strip.material.set_shader_parameter("foam_pattern", Vector4(.947, 1.027, .669, .69))
		field.add_child(strip)
		world.add_child(plume)
		plume.install(r.trail_texture, false, r.spray_system)
		plume.engine.set_shader_parameter("spray_opacity", Vector4(.772, .94, .567, .483))
		reset()

	func reset():
		strip.hide()
		knots.clear()
		plume.clear_trail()
		active = false
		updated = -10.

	func sample(r, state, steer, opacity, initial):
		var stamp = r.clock
		var q = state.p
		var span = stamp - updated
		var speed = state.v
		if initial or span > .202 or span < -.00013:
			reset()
		updated = stamp
		var distance = q.distance_squared_to(r.pos)
		var power = smoothstep(1., 21.4, speed)
		var contact = (1. - smoothstep(.025, .151, state.lift)) * opacity
		var d = Vector2.UP.rotated(state.yaw)
		if distance < 131. * 131.:
			var shade = (.39 if r.dusk else .947) * (1. - .39 * r.storm) * opacity
			var sun = r.sun.light_color.srgb_to_linear()
			plume.engine.set_shader_parameter("spray_sun", r.sun.global_basis.z.normalized())
			plume.engine.set_shader_parameter("spray_tint", sun)
			plume.feed(
				stamp,
				r.point(q, state.last),
				d,
				speed,
				steer,
				state.lift,
				.297 * state.splash,
				false,
				shade,
				false,
				initial,
				state.pitch,
				r.winddir * r.sea_state(),
				.0,
				state.roll,
				power
			)
		elif plume.visible:
			plume.clear_trail()
		var load_tag = Vector4(speed, state.splash, plume.last_load.y, plume.last_load.z)
		var row = [
			q,
			stamp,
			contact * clampf(speed / 15., .0, 1.),
			clampf(steer * 1.97 + .164 * state.roll, -1., 1.),
			load_tag,
			Vector2(power, steer * 1.54)
		]
		row.append(
			preload("res://scripts/rider/chine.gd").wake_impulse(
				Vector4(q.x, q.y, row[2], stamp), speed, state.yaw, knots, false, true
			)
		)
		if not knots.is_empty() and speed > .17:
			var delta = q.distance_squared_to(knots[0][0])
			if delta > 6.25 or delta > .028 and (stamp - knots[0][1] > .117 or absf(knots[0][2] - row[2]) > .276):
				knots.push_front(row)
			elif stamp <= knots[0][1] + .0001:
				knots[0] = row
		elif knots.is_empty():
			knots.append(row)
		while knots.size() > POINTS - 1 or knots.size() and stamp - knots[-1][1] > 7.56:
			knots.pop_back()
		var n = knots.size()
		active = false
		if n < 2:
			strip.hide()
			return
		var prior = Vector2.ZERO
		arc = .0
		var shift = 0 if speed < .17 or q.distance_squared_to(knots[0][0]) < .01 else 1
		total = n + shift
		for i in total:
			var item = row if i < shift else knots[i - shift]
			var p = item[0]
			var after = prior
			if i < total - 1:
				after = p.direction_to(knots[i + 1 - shift][0])
			if i == 0:
				prior = after
			else:
				var prev = spans[i - 1]
				arc += p.distance_to(Vector2(prev.x, prev.y))
			var average = prior + after
			var tangent = average.normalized() if average.length_squared() > .09 else after
			var age = stamp - item[1]
			var src = item[4]
			var radius = minf(24.7, 1.415 + .287 * minf(arc, src.x * age + 1.) + 1.99 * age)
			var width = radius + smoothstep(1., 23., src.x) * minf(1.36, arc * .137)
			if src.x < 9.:
				width = minf(width, 3.45 + age * (1.688 + .37 * src.x))
			var normal = Vector2(tangent.y, -tangent.x) * width
			spans[i] = Vector4(p.x, p.y, normal.x, normal.y)
			flow[i] = Vector4(arc, age, item[2], item[3])
			source[i] = src
			drive[i] = item[5]
			surface_impulses[i] = item[6]
			prior = after
		active = arc > .51
		strip.visible = active

	func commit(anchor, dim, time):
		var mat = strip.material
		mat.set_shader_parameter("trail_origin", anchor)
		mat.set_shader_parameter("trail_frame", Vector4(dim, float(total - 1), time, .0))
		mat.set_shader_parameter("trail_samples", spans)
		mat.set_shader_parameter("trail_flow", flow)
		mat.set_shader_parameter("knot_speed", source)
		mat.set_shader_parameter("jet_samples", drive)
		mat.set_shader_parameter("motion_samples", surface_impulses)
		mat.set_shader_parameter("trail_length", arc)


func install(r, world):
	floor_field = r.foam_field
	var sectors = r.depth_layers
	materials = [r.water, sectors.near, sectors.crossing, sectors.coastal]
	for i in 3:
		var f = Ribbon.new()
		tracks.append(f)
		f.setup(world, r)


func rider(r, j, sim, bank, fade, reset):
	tracks[j].sample(r, sim, bank, fade, reset)
	current[j] = true


func clear():
	for f in tracks:
		f.reset()
	if field_was_set and is_instance_valid(floor_field) and not floor_field.last_active:
		floor_field.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for mat in materials:
			mat.set_shader_parameter("wake_transform", Vector4.ZERO)
	field_was_set = false
	current = [false, false, false]


func draw(r):
	active = false
	for i in 3:
		if not current[i]:
			if tracks[i].active or tracks[i].plume.visible:
				tracks[i].reset()
		elif tracks[i].active:
			active = true
		current[i] = false
	if not active:
		return
	var field = r.foam_field
	var mid = (r.pos - Vector2.UP.rotated(r.yaw) * clampf(.73 * r.speed, .0, 25.)).snapped(Vector2.ONE * field.STEP)
	var rect = Vector4(mid.x, mid.y, 1. / field.METRES, 1.)
	for f in tracks:
		if f.active:
			f.commit(rect, field.DIM, r.clock)
	if field.last_active:
		field.trail_material.set_shader_parameter("trail_origin", rect)
	for mat in materials:
		mat.set_shader_parameter("wake_transform", rect)
	field.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	field_was_set = true
	draw_calls += 1
