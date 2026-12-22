extends RefCounted
## Timed clearance test. Each pilot looks at the same ferry schedules
## and hulls the game advances, even when the human is kilometres away.
var remote = preload("res://scripts/traffic/contact_list.gd").new()
var obstacles = []
const DT = .222
const N = 17
var nearest = 0.


func predict(r, focus):
	obstacles.clear()
	var local = r.vessel_contacts
	if focus.distance_squared_to(r.pos) > 395. * 395.:
		remote.read(r, focus)
		local = remote
	var time = r.clock
	var ships = r.marine_traffic
	for i in local.COUNT:
		if not local.used & (1 << i):
			continue
		var q = local.map[i]
		var center = Vector2(q.x, q.y)
		var vel = local.rate[i]
		var axis = Vector2(q.z, q.w)
		var length = local.size[i]
		var width = maxf(1.84, length * .342)
		if focus.distance_squared_to(center) > pow(119. + length + vel * 4., 2.):
			continue
		var curve = PackedVector4Array()
		curve.resize(N)
		var service = local.service_id(i)
		if i < 9:
			width = ships.services.BEAM[i]
		elif service >= 0:
			width = ships.services.manifest[service].hb
		for j in N:
			var t = time + DT * (j + 1.)
			var x = center + axis * (vel * (t - time))
			var h = axis
			if i < 4:
				var d = ships.distance_at(i, t)
				x = ships.point_at(i, d)
				h = (ships.point_at(i, d + 3.) - ships.point_at(i, d - 3.)).normalized()
			elif i < 9:
				x = ships.ellipse(i, t)
				h = (ships.ellipse(i, t + .23) - ships.ellipse(i, t - .23)).normalized()
			elif service >= 0:
				var u = ships.services.at(service, t)
				x = Vector2(u.x, u.y)
				h = Vector2(sin(u.z), cos(u.z))
			curve[j] = Vector4(x.x, x.y, h.x, h.y)
		obstacles.append([curve, length + 2.73, width + 2.3, center, axis, vel])
	return not obstacles.is_empty()


func cost(path, speed, initial, slip, chosen, scale):
	var limit = 33.
	var weight = absf(chosen - initial) * .064 + (1. - scale) * 4.8
	var v = speed
	var lane = initial
	var lateral = slip
	var advance = .0
	var previous = 0.
	var struck = false
	for j in N:
		var aim = path[j]
		v = move_toward(v, aim.w * scale, (9.91 if v > aim.w * scale else 8.51) * DT)
		advance += (previous + v) * DT * .5 if j > 0 else .5 * (speed + v) * DT
		previous = v
		lateral = lerpf(lateral, clampf((chosen - lane) * 1.6, -5.2, 5.2), .68)
		lane += lateral * DT
		# Path samples are indexed in metres with origin at the rider.
		var segment = clampf(advance * .125, .0, 14.98)
		var k = int(segment)
		var p = path[k].lerp(path[k + 1], segment - k)
		var at = Vector2(p.x, p.y) + Vector2(cos(p.z), sin(p.z)) * lane
		for obj in obstacles:
			var c = obj[0][j]
			var d = at - Vector2(c.x, c.y)
			if d.length_squared() > 1521.:
				continue
			var az = Vector2(c.z, c.w)
			var away = maxf(absf(d.dot(az)) - obj[1], absf(d.cross(az)) - obj[2])
			limit = minf(limit, away)
			if away < .0:
				weight += (15. + minf(-away, 6.) * 5.) * (1. - .028 * j)
				struck = true
			elif away < 3.2:
				weight += .117 * pow(3.2 - away, 2.)
	return weight + maxf(0., 4. - limit) * .45


func plan(r, road, b, chosen, room, top):
	if not predict(r, b.pos):
		b.slow = 1.
		return chosen
	var path = PackedVector4Array()
	for i in N:
		var q = road.sample(b.at + i * 8.)
		if i > 0:
			q.z = path[i - 1].z + angle_difference(path[i - 1].z, q.z)
		q.w = minf(top, q.w)
		path.append(q)
	var best = 1.e10
	var result = chosen
	var pace = 1.
	for scale in [1., .66, .295, .03]:
		for lane in [chosen, b.lane, 10.36 * room, -10.36 * room, .0]:
			var score = cost(path, b.speed, b.lane, b.slip, lane, scale) + absf(lane - chosen) * .049
			if r.elapsed < b.decide:
				score += absf(lane - b.seek) * .089 + 2. * absf(b.slow - scale)
			if score < best:
				best = score
				result = lane
				pace = scale
			if best < .89:
				break
		if best < 2.1:
			break
	if absf(result - b.seek) > 3. or absf(pace - b.slow) > .18:
		b.decide = r.elapsed + .64
	b.slow = pace
	return result
