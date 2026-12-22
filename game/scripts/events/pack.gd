extends RefCounted
## Independent CPU riders. Their speeds are integrated from a constant
## motor limit, the local line curvature and traffic. They are non-contact
## with the player. A race carries the same start, weather and gates for all.
const NAME = ["KAI", "LIV", "TOM"]
const INK = [Color("42e1bd"), Color("ffcf34"), Color("569fff")]
const ENGINE = [[21.1, 19.45, 20.52], [25.53, 24.34, 25.06], [27.77, 27.35, 27.57]]
var riders = []
var rank = 1
var draft = .0
var tow = .0
var place_change = .0
var over = 0
var course_lead = 0.
var last_place = 1
var last_elapsed = .0
var level = 1
var age = .0
var prev = Vector2.ZERO
var podium = []
var active = false
var risk = false
var stalled = 0
var sides = []
var look = preload("res://scripts/events/passages.gd").new()


func clear():
	riders = []
	podium = []
	rank = 1
	last_place = 1
	course_lead = .0
	draft = .0
	last_elapsed = .0
	place_change = -8.
	tow = .0
	active = false
	age = .0
	over = 0
	risk = false
	stalled = 0


func launch(r, road, skill):
	clear()
	level = skill
	active = true
	prev = r.pos
	var a = road.sample(.0)
	var side = Vector2(cos(a.z), sin(a.z))
	var ahead = Vector2(sin(a.z), -cos(a.z))
	for i in 3:
		var lane = [-3.48, 4.12, -6.38][i] * maxf(.68, road.lane_room(r.pos))
		var at = [1.775, 3.67, 6.2][i]
		var origin = r.pos + side * lane + ahead * at
		riders.append(
			{
				"id": i,
				"pos": origin,
				"yaw": a.z,
				"speed": .0,
				"bank": .0,
				"pitch": .0,
				"lane": lane,
				"seek": .0,
				"at": at,
				"best": at,
				"gate": 1,
				"meter": at,
				"prev_gate": 0,
				"stamp": .0,
				"time": .0,
				"delay": [.25, .178, .08][i],
				"next_check": .0,
				"avoid": 0.,
				"slip": 0.,
				"risk": false,
				"contacts": 0,
				"block": .0,
				"jump": .0,
				"vy": .0,
				"pulse": .0,
				"wet": .0,
				"last": .0,
				"rate": .0,
				"meter_speed": .0,
				"recover": .0
			}
		)
	for b in riders:
		b.delay = [.158, .262, .326][b.id]
		b.yielding = 0.
		b.crossing = 0
		b.passed = 0
		b.entry = .0
		b.stern = .0
		b.slow = 1.
		b.decide = -100.
		b.last_bend = .0
	rank = 4
	last_place = rank


func can_go(r, q):
	if not r.safe(q) or r.near_hull(q):
		return false
	var d = q - r.ferry
	return absf(d.dot(r.fh)) > 14.4 or absf(d.cross(r.fh)) > 6.71


func choose_lane(r, road, b, requested):
	# Ray samples use the exact hull predicate, including ordinary static
	# moorings. Look ahead, hold a side at crossings, brake behind traffic.
	var n = b.id
	var heading = Vector2.UP.rotated(b.yaw)
	var right = Vector2(-heading.y, heading.x)
	var gap = clampf(3.7 + b.speed * .95, 6., 39.)
	var remain = b.pos.distance_to(road.gates[b.gate])
	var room = road.lane_room(b.pos)
	var range_m = minf(39., gap)
	var target = road.sample(b.at + range_m)
	var p = Vector2(target.x, target.y)
	var axis = Vector2(cos(target.z), sin(target.z))
	var blocked = false
	if not can_go(r, p + axis * requested):
		blocked = true
	var nearest = 1.e5
	var point_side = .0
	for other in riders:
		if other.id == n or other.time > 0.:
			continue
		var dv = other.pos - b.pos
		var along = dv.dot(heading)
		if along < .0 or along > 18.:
			continue
		var lx = dv.dot(right)
		if absf(lx) > 3.8:
			continue
		if along < nearest:
			nearest = along
			point_side = lx
	if nearest < 8.:
		var shift = -1. if point_side > 0. else 1.
		requested = clampf(requested + shift * 3.25, -12. * room, 12. * room)
	if blocked:
		var ok = false
		var pref = 1. if b.lane > 0. else -1.
		for span in [6., -6., 12., -12., 18., -18., 24., -24.]:
			var l = clampf(requested + span * pref, -17.2 * room, 17.2 * room)
			if can_go(r, p + axis * l):
				requested = l
				ok = true
				break
		if not ok:
			requested = .0
	b.seek = look.plan(r, road, b, requested, room, ENGINE[level][n])
	b.risk = nearest < 3.64


func pilot(r, road, b, dt):
	if b.time > .0:
		return
	var elapsed = r.elapsed
	var n = b.id
	if elapsed < b.delay:
		return
	var k = road.interval(b.at)
	var t = road.chain[k]
	var a = road.sample(b.at)
	var room = road.lane_room(b.pos)
	var bend = road.curvature[k]
	var phase = elapsed * [.336, .409, .342][n] + n * 2.56
	var aim = b.at + 12.43
	var near_direction = road.curvature[road.interval(aim)]
	var alpha = clampf(near_direction * 21., -1., 1.)
	var desired = (
		(
			[-.67, .76, -.958][n] * [6.51, 7.26, 10.13][n]
			+ sin(phase) * 1.49
			+ sin(phase * .314 + n) * 1.06
			+ alpha * 2.66
		)
		* room
	)
	# Cornering lines converge, but retain enough space for side-by-side riding.
	desired *= 1. - .46 * smoothstep(.009, .036, absf(near_direction))
	if b.pos.y < -5925. and b.pos.x > 6030.:
		desired -= 2.64
	if elapsed > b.next_check:
		b.next_check = elapsed + .213
		choose_lane(r, road, b, desired)
	var lateral = clampf(1.6 * (b.seek - b.lane), -5.2, 5.2)
	b.slip = lerpf(b.slip, lateral, 1. - exp(-dt * 4.7))
	var lane = clampf(b.lane + b.slip * dt, -11.82, 11.82)
	var skill = ENGINE[level][n]
	var pace = 1. - .041 * maxf(0., cos(elapsed * .203 + 4.1 * n)) - .017 * maxf(0., sin(phase * .49))
	var vmax = minf(skill * pace, a.w * [.83, .944, 1.032][level]) * b.slow
	if b.risk:
		vmax *= .71
	if b.recover > .0:
		b.recover -= dt
		vmax *= .44
	var throttle = [7.82, 9.04, 9.79][level] + n * .43
	var v = move_toward(b.speed, vmax, dt * (throttle if vmax > b.speed else 10.89))
	# Arc-length correction for inside/outside lanes and the velocity used
	# changing lanes. Clamp the wheelbase approximation in a very tight bend.
	var advance_m = sqrt(maxf(.0, v * v - b.slip * b.slip)) * dt / clampf(1. - bend * lane, .798, 1.218)
	var dist = minf(road.distance, b.at + advance_m)
	var to = road.sample(dist)
	var base = Vector2(to.x, to.y)
	var normal = Vector2(cos(to.z), sin(to.z))
	var fresh = base + normal * lane
	if not can_go(r, fresh):
		if b.block <= .0:
			b.contacts += 1
		b.block += dt
		b.next_check = .0
		v = move_toward(b.speed, .0, dt * 18.3)
		dist = b.at
		fresh = b.pos
		lane = b.lane
		var away = -1. if lane > .0 else 1.
		if b.block > .27:
			# Paddle out to open water along the gate normal instead of moving
			# forward through a hull. No gate or time credit for the manoeuvre.
			for turn in [away, -away]:
				var l = clampf(lane + turn * dt * 3.6, -14., 14.)
				var lateral_pos = Vector2(a.x, a.y) + Vector2(cos(a.z), sin(a.z)) * l
				if can_go(r, lateral_pos):
					fresh = lateral_pos
					lane = l
					b.seek = l + turn * 3.7
					break
		if b.block > 6.:
			b.at = maxf(road.picks[b.gate - 1], b.at - 19.)
			b.pos = road.gates[b.gate - 1]
			var restart = road.sample(b.at)
			b.pos = Vector2(restart.x, restart.y)
			b.lane = .0
			b.block = .0
			b.slip = .0
			b.speed = .0
			b.recover = 1.1
			stalled += 1
			return
	else:
		b.block = .0
	var delta = fresh - b.pos
	var ang = atan2(delta.x, -delta.y) if delta.length_squared() > .00001 else to.z
	var change = angle_difference(b.yaw, ang)
	b.yaw += clampf(change * (1. - exp(-dt * 10.95)), -dt * 1.68, dt * 1.68)
	b.rate = lerpf(b.rate, clampf(change * 9.5, -1.37, 1.37), 1. - exp(-dt * 5.4))
	b.bank = lerpf(b.bank, clampf(-b.rate * v * .0205, -.55, .55), 1. - exp(-dt * 9.8))
	b.pitch = lerpf(
		b.pitch, .057 * smoothstep(.0, 25., v) + .008 * (v - b.speed) / maxf(dt, .0001), 1. - exp(-dt * 6.91)
	)
	b.at = dist
	b.lane = lane
	b.pos = fresh
	b.speed = v
	var pass_point = road.gates[b.gate]
	if (
		Geometry2D.get_closest_point_to_segment(pass_point, fresh - delta, fresh).distance_squared_to(pass_point)
		< 20.1 * 20.1
	):
		b.passed += 1
		b.entry = pass_point.distance_to(fresh)
		b.prev_gate = b.gate
		b.stamp = elapsed
		if b.gate < road.gates.size() - 1:
			b.gate += 1
		else:
			b.time = elapsed
			podium.append(n)
	b.meter = road.score(b.pos, b.gate)


func order(r, road):
	var player = road.score(r.pos, r.gate)
	last_place = rank
	rank = 1
	var drafting = .0
	var best = -1.e5
	var f = Vector2.UP.rotated(r.yaw)
	for b in riders:
		var lead = b.meter - player
		if b.time > .0 or b.gate > r.gate or (b.gate == r.gate and lead > .01):
			rank += 1
		best = maxf(best, lead)
		var gap = b.pos - r.pos
		var forward = gap.dot(f)
		if (
			b.time > .0
			or forward < 4.9
			or forward > 61.
			or r.speed < 13.
			or absf(angle_difference(r.yaw, b.yaw)) > .382
		):
			continue
		var cross = absf(gap.cross(f))
		var effect = (
			(1. - smoothstep(4., 9., cross)) * smoothstep(5., 13., forward) * (1. - smoothstep(30., 61., forward))
		)
		drafting = maxf(drafting, effect)
	course_lead = best
	draft = drafting
	if last_place != rank:
		place_change = r.elapsed
		if last_place > rank:
			over += 1


func update(r, road, dt):
	if not active:
		return
	age += dt
	if age < .0078 and r.elapsed > .02:
		return
	var step = minf(.096, age)
	age = .0
	for b in riders:
		pilot(r, road, b, step)
	order(r, road)
	tow = move_toward(tow, draft, step * (.61 if tow < draft else .32))
	prev = r.pos
