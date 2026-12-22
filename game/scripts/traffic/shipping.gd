extends RefCounted
## Four ferries and launches plus the local passenger services. Their historical paths are world-space curves with
## equal arc-length stations. A timed cut can jump to any point in the route.
const MODELS = ["Friend100", "Flybridge96", "Express78", "Swift114"]
const LANES = [0, 1, 2, 2]
const OFFSET = [0., 0., 0., 1360.]
const SPEED = [7.46, 8.72, 9.23, 9.23]
const HALF = [12.81, 10.76, 16.26, 13.24]
const BEAM = [5.03, 3.13, 4.42, 3.62]
## These four native rigs use +Z toward the bow.
const COUNT = 12
const N = 9
var paths: Array[PackedVector2Array] = []
var services = preload("res://scripts/traffic/service.gd").new()
var hulls: Array[MeshInstance3D] = []
var centres = PackedVector2Array()
var courses = PackedVector2Array()
var running = PackedFloat32Array([.0, .0, .0, .0])
var gates = PackedVector4Array()
var marks = PackedVector4Array()
var params = PackedVector4Array()
var hull_shapes = PackedVector4Array()
var active = false
var lanes: Array
var ellipse_arc: Array[PackedFloat32Array] = []
const CYCLE = [.037, .035, .034, .023, .027]
const ARC_SAMPLES = 512
var last = -1.e9


func install(fleet, read: Callable, boats: Array):
	lanes = boats
	for i in range(4, 9):
		var arc = PackedFloat32Array([0.])
		var previous = ellipse(i, .0)
		var length = .0
		for j in ARC_SAMPLES:
			var q = ellipse(i, (j + 1) * TAU / (CYCLE[i - 4] * ARC_SAMPLES))
			length += q.distance_to(previous)
			arc.append(length)
			previous = q
		ellipse_arc.append(arc)
	var f = FileAccess.open(read.call("shipping157.bin"), FileAccess.READ)
	for j in 3:
		paths.append(f.get_buffer(f.get_32() * 8).to_vector2_array())
	assert(f.get_position() == f.get_length())
	for i in 3:
		schedule(i)
	centres.resize(4)
	courses.resize(4)
	gates.resize(N)
	marks.resize(N * COUNT)
	params.resize(N)
	hull_shapes.resize(N)
	for i in 4:
		var part = fleet.gear_piece(fleet, MODELS[i], "Crossing%d" % i)
		part.layers = 1
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 4640.
		part.visibility_range_end_margin = 180.
		if i == 0:
			for hull_side in [-1., 1.]:
				fleet.attach_sign(
					part, "CHARLOTTE", Vector3(hull_side * 4.923, 2.027, 9.11), .00973, hull_side * PI * .5
				)
			fleet.attach_sign(part, "CHARLOTTE", Vector3(0., 1.944, -12.834), .00761, PI)
			fleet.attach_sign(part, "S Y D N E Y", Vector3(0., 1.57, -12.834), .00417, PI)
		if i == 1:
			preload("res://scripts/traffic/first_fleet.gd").marque(fleet, part)
		if i == 2:
			preload("res://scripts/traffic/first_fleet.gd").decorate(fleet, part)
		hulls.append(part)


func point_at(i: int, s: float) -> Vector2:
	var path = paths[LANES[i]]
	var k = floori(s)
	return path[posmod(k, path.size())].lerp(path[posmod(k + 1, path.size())], s - k)


# Time integral along the actual path in metres. Turn speed is limited by
# the sampled radius and a forward/backward braking envelope on a closed path.
var timetable: Array[PackedFloat64Array] = []


func schedule(i: int):
	var r = paths[i]
	var n = r.size()
	var v = PackedFloat64Array()
	v.resize(n)
	for j in n:
		var curvature = (r[posmod(j - 8, n)] + r[(j + 8) % n] - 2. * r[j]).length() / 64.
		v[j] = clampf(sqrt(.99 / maxf(.0005, curvature)), 3.4, SPEED[i])
	for k in 2 * n:
		var j = k % n
		v[j] = minf(v[j], sqrt(v[posmod(j - 1, n)] ** 2 + 1.12))
	for k in 2 * n:
		var j = n - 1 - k % n
		v[j] = minf(v[j], sqrt(v[(j + 1) % n] ** 2 + 1.19))
	var ts = PackedFloat64Array()
	ts.resize(n + 1)
	for j in n:
		ts[j + 1] = ts[j] + 2. / (v[j] + v[(j + 1) % n])
	timetable.append(ts)


func distance_at(i: int, t: float) -> float:
	var times = timetable[LANES[i]]
	var u = t - 18. + times[int(OFFSET[i])]
	var laps = floorf(u / times[-1])
	u -= laps * times[-1]
	var j = clampi(times.bsearch(u) - 1, 0, times.size() - 2)
	return laps * (times.size() - 1) + j + (u - times[j]) / (times[j + 1] - times[j])


# The same nearest-segment projection and two outward-travelling crests
# drive the water vertices and the rider's sampling points.
var live_count = 0


func wave_height(at: Vector2) -> float:
	if not active:
		return 0.
	var total = .0
	for i in live_count:
		var rect = gates[i]
		if at.x < rect.x or at.x > rect.z or at.y < rect.y or at.y > rect.w:
			continue
		var nearest = 1.e7
		var side = .0
		var arc = .0
		var m = marks[i * COUNT]
		for j in range(1, COUNT):
			var n = marks[i * COUNT + j]
			var line = Vector2(n.x - m.x, n.y - m.y)
			var delta = at - Vector2(m.x, m.y)
			var inv = 1. / maxf(.024, line.length_squared())
			var frac = clampf(delta.dot(line) * inv, .0, 1.)
			var rem = delta - frac * line
			var d = rem.length_squared()
			if d < nearest:
				nearest = d
				side = absf(line.cross(rem) * sqrt(inv))
				arc = lerpf(m.z, n.z, frac)
			m = n
		var ship = params[i]
		var rim = side - 1.2 - .252 * arc
		if absf(rim) > 8. + .155 * arc:
			continue
		var gain = (
			ship.w * smoothstep(.32 * ship.x, 1.07 * ship.x, arc) * (1. - smoothstep(.227, .86, arc / ship.z))
		)
		var k = 1. / (.66 + .168 * ship.y + .018 * arc)
		var x = k * rim
		var lead = exp(-x * x)
		var following = exp(-.72 * (x + 2.22) * (x + 2.22))
		total += gain * (.047 + .029 * ship.y) * (lead - .387 * following)
	return total


func meets(q: Vector2) -> bool:
	if not active:
		return false
	if services.meets(q):
		return true
	for i in 4:
		var gap = q - centres[i]
		if gap.length_squared() > 424.:
			continue
		var lateral = absf(gap.cross(courses[i]))
		var bow = absf(gap.dot(courses[i]))
		if lateral < BEAM[i] + .97 and bow < HALF[i] + 1.04:
			return true
	return false


func travelled(i: int, t: float):
	var lap = t * CYCLE[i - 4] / TAU
	var u = ARC_SAMPLES * (lap - floorf(lap))
	var j = clampi(floori(u), 0, ARC_SAMPLES - 1)
	var arc = ellipse_arc[i - 4]
	return floorf(lap) * arc[ARC_SAMPLES] + lerpf(arc[j], arc[j + 1], u - j)


func ellipse(i: int, t: float) -> Vector2:
	if i == 4:
		return Vector2(45. + 211. * sin(t * .037 - .6), -369. + 42. * cos(t * .037 - .6))
	var path = lanes[i - 5]
	var theta = t * [.035, .034, .023, .027][i - 5] + (i - 5) * 1.6
	return Vector2(path.x + path.z * sin(theta), path.y + path.w * cos(theta))


func update(t: float, material: ShaderMaterial, cinema: bool, flight: bool, focus: Vector2):
	active = not cinema
	services.deploy(t, not cinema and not flight, focus)
	for vessel in hulls:
		vessel.visible = active
	live_count = 0
	if not active:
		material.set_shader_parameter("local_vessel_mask", 0)
		material.set_shader_parameter("vessel_count", 0)
		return
	var num = 0
	var traffic_mask = 0
	for i in N:
		var lead = Vector2.ZERO
		var half = 5.43
		var beam = 1.676
		var pace = 0.
		var radius = 69.
		var way = .0
		if i < 4:
			way = distance_at(i, t)
			lead = point_at(i, way)
			centres[i] = lead
			var tangent = (point_at(i, way + 3.) - point_at(i, way - 3.)).normalized()
			var curvature = tangent.cross((point_at(i, way + 12.) - lead).normalized())
			courses[i] = tangent
			half = HALF[i]
			beam = BEAM[i]
			var craft = hulls[i]
			craft.position = Vector3(lead.x, .036 + .089 * sin(t * 1.924 + 3.713 * i), lead.y)
			craft.rotation = Vector3(
				.0086 * cos(t * 1.81 + i),
				atan2(tangent.x, tangent.y),
				.0197 * sin(t * 1.67 + i) + clampf(curvature * .228, -.059, .059)
			)
			pace = (distance_at(i, t + .125) - distance_at(i, t - .125)) * 4.
			running[i] = pace
			radius = clampf(162. + (pace - 5.) * 13.8 + 5.6 * beam, 166., 264.)
		else:
			if i == 4:
				if flight:
					continue
				half = 12.58
				beam = 4.61
			lead = ellipse(i, t)
			pace = ellipse(i, t - .1).distance_to(ellipse(i, t + .1)) * 5.
			if pace < .86:
				if services.active:
					services.lip(i, t, 0., 0.)
				continue
			radius = clampf(pace * (21.3 if i == 4 else 10.5) + half, 20., 196.)
		var dist2 = focus.distance_squared_to(lead)
		var fade = 1.
		if services.active:
			services.lip(i, t, pace, dist2)
			if dist2 >= services.RANGE * services.RANGE:
				continue
			fade = 1. - smoothstep(648., services.RANGE, sqrt(dist2))
			half = services.LENGTH[i]
			beam = services.BEAM[i]
		elif dist2 > 21780000. and not flight:
			continue
		var lo = lead
		var hi = lead
		var prev = lead
		var arc = 0.
		var oriented = 1. if i < 4 else .0
		for j in COUNT:
			var u = float(j) / (COUNT - 1)
			var s = radius * u * (.61 + .39 * u)
			var q = point_at(i, way - s) if i < 4 else ellipse(i, t - s / maxf(1.1, pace))
			arc += q.distance_to(prev)
			marks[num * COUNT + j] = Vector4(q.x, q.y, arc, 0.)
			lo = lo.min(q)
			hi = hi.max(q)
			prev = q
		if i < 4:
			marks[num * COUNT].w = -courses[i].x
			marks[num * COUNT + 1].w = -courses[i].y
		else:
			var d = (ellipse(i, t + .1) - ellipse(i, t - .1)).normalized()
			marks[num * COUNT].w = -d.x
			marks[num * COUNT + 1].w = -d.y
		marks[num * COUNT + 2].w = way if i < 4 else travelled(i, t)
		hull_shapes[num] = Vector4(1. if i in [0, 2, 3, 4] else .0, float(i == 6), .0, pace)
		var margin = maxf(half * 1.32, beam * 3.5 + .417 * arc + 5.)
		gates[num] = Vector4(lo.x - margin, lo.y - margin, hi.x + margin, hi.y + margin)
		if focus.distance_squared_to(focus.clamp(lo, hi)) < (121. + margin) ** 2:
			traffic_mask |= (1 << num)
		var power = services.ENERGY[i] if services.active else .51 + .49 * maxf(oriented, float(i == 4))
		params[num] = Vector4(half, beam, arc, smoothstep(.69, 5.84, pace) * power * fade)
		num += 1
	var jets = services.mark(self, focus, num)
	traffic_mask |= (jets >> 8)
	num = jets & 255
	last = t
	live_count = num
	material.set_shader_parameter("local_vessel_mask", traffic_mask)
	material.set_shader_parameter("vessel_count", num)
	material.set_shader_parameter("vessel_bounds", gates)
	material.set_shader_parameter("vessel_tracks", marks)
	material.set_shader_parameter("vessel_extents", params)
	material.set_shader_parameter("vessel_shapes", hull_shapes)


# The tour predicts each crossing in path time. It keeps its chosen side
# until clear of the traffic instead of switching targets halfway through a turn.
var preferred = PackedInt32Array([0, 0, 0, 0])


func route_target(player: Vector2, dest: Vector2, speed: float, t: float) -> Vector2:
	if not active or t < .1 or dest.length_squared() < 16.:
		return dest
	var forward = dest.normalized()
	var right = Vector2(-forward.y, forward.x)
	var soonest = 4.42
	var best = dest
	var pace = clampf(speed, 10., 28.)
	for i in 4:
		var delta = centres[i] - player
		if delta.length_squared() > 163. * 163. or delta.dot(forward) < -12.:
			preferred[i] = 0
			continue
		var tangent = courses[i]
		var rel = forward * pace - tangent * ((distance_at(i, t + .13) - distance_at(i, t - .13)) / .26)
		var seconds = delta.dot(rel) / maxf(2., rel.length_squared())
		if seconds < .03 or seconds > soonest:
			continue
		var ahead = distance_at(i, t + seconds)
		var meet = point_at(i, ahead) - player
		var along = meet.dot(forward)
		if along < 1. or along > dest.length() + 13.:
			continue
		var cross_track = meet.dot(right)
		var envelope = HALF[i] * absf(tangent.dot(right)) + BEAM[i] * absf(tangent.dot(forward)) + 9.
		if absf(cross_track) > envelope + 4.:
			continue
		if not preferred[i]:
			preferred[i] = 1 if cross_track < 0. else -1
		var gap = 1. - smoothstep(envelope - 1., envelope + 4., absf(cross_track))
		var steer = (cross_track + preferred[i] * (envelope + 5.5)) * gap
		best = forward * maxf(12., along * .89) + right * steer
		soonest = seconds
	return best
