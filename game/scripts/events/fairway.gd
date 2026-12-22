extends RefCounted
## Metered racing line. A circular gate has a tolerance, so apex curves
## can be continuous without cutting tight corners. Each pilot owns their
## motor, lane choices and odometer. No dependence on the player's speed.
var points = PackedVector2Array()
var chain = PackedFloat32Array()
var picks = PackedFloat32Array()
var headings = PackedFloat32Array()
var curvature = PackedFloat32Array()
var distance = .0
var breaks = PackedFloat32Array()
var gates = PackedVector2Array()
var track = ""
var input_chain = PackedFloat32Array()
var length = .0


func add(p):
	if points.size():
		var gap = points[-1].distance_to(p)
		if gap < .02:
			return
		distance += gap
	points.append(p)
	chain.append(distance)


func line(p):
	var a = points[-1]
	var n = maxi(1, ceili(p.distance_to(a) / 7.5))
	for i in n:
		add(a.lerp(p, (i + 1.) / n))


func build(waypoints: Array, key):
	track = key
	gates = PackedVector2Array(waypoints)
	input_chain.clear()
	points.clear()
	chain.clear()
	picks.clear()
	distance = .0
	length = .0
	add(gates[0])
	picks.append(.0)
	input_chain.append(.0)
	for i in range(1, gates.size()):
		var before = gates[i - 1]
		var p = gates[i]
		var back = before - p
		length += back.length()
		input_chain.append(length)
		if i == gates.size() - 1:
			line(p)
			picks.append(distance)
			break
		var out = gates[i + 1] - p
		var u = back.normalized()
		var v = out.normalized()
		# Smaller setback in the enclosed wharves, and when a hairpin
		# needs the whole width of the gate. Stay inside each legal pass.
		var close = key == "quay" and i < 6 or (p.y < -5770. and p.x > 5830.)
		var margin = 3.6 if close else 7.195
		var setback = minf(
			minf(back.length(), out.length()) * .365, minf(67., 4. * margin / maxf(.112, (u + v).length()))
		)
		var a = p + u * setback
		var b = p + v * setback
		line(a)
		var n = maxi(4, ceili(setback / 3.7))
		for j in range(1, 2 * n + 1):
			var x = j / (2. * n)
			add(a.lerp(p, x).lerp(p.lerp(b, x), x))
			if j == n:
				picks.append(distance)
	headings.resize(points.size())
	breaks.resize(points.size())
	curvature.resize(points.size())
	for i in points.size():
		var tangent = points[mini(i + 1, points.size() - 1)] - points[maxi(0, i - 1)]
		headings[i] = atan2(tangent.x, -tangent.y)
	for i in points.size():
		var lo = maxi(0, i - 2)
		var hi = mini(i + 2, points.size() - 1)
		var bend = angle_difference(headings[lo], headings[hi]) / maxf(1., chain[hi] - chain[lo])
		curvature[i] = bend
		breaks[i] = clampf(sqrt(21.8 / maxf(.001, absf(bend))), 10.5, 31.)
	for i in range(points.size() - 2, -1, -1):
		var limit = sqrt(breaks[i + 1] * breaks[i + 1] + 17. * (chain[i + 1] - chain[i]))
		breaks[i] = minf(limit, breaks[i])


func interval(at):
	return clampi(chain.bsearch(at) - 1, 0, chain.size() - 2)


func sample(at: float) -> Vector4:
	var i = interval(at)
	var ratio = clampf((at - chain[i]) / (chain[i + 1] - chain[i]), .0, 1.)
	var p = points[i].lerp(points[i + 1], ratio)
	var yaw = lerp_angle(headings[i], headings[i + 1], ratio)
	return Vector4(p.x, p.y, yaw, lerpf(breaks[i], breaks[i + 1], ratio))


func score(p: Vector2, k: int):
	var v = gates[k] - gates[k - 1]
	var t = clampf((p - gates[k - 1]).dot(v) / v.length_squared(), .0, .9998)
	return lerpf(input_chain[k - 1], input_chain[k], t)


func along(at, k):
	return lerpf(
		input_chain[k - 1], input_chain[k], clampf((at - picks[k - 1]) / (picks[k] - picks[k - 1]), .0, .9998)
	)


func lane_room(p):
	if track == "flypast" and p.y > 1020. and p.y < 1380.:
		return .26
	if track == "riverbend" and p.x < -6190.:
		return .48
	if track == "bayrun" and p.x > -5090. and p.x < -4720.:
		return .65
	if track == "wrecks" and p.y < -3070.:
		return .71
	if p.x > 6000. and p.y < -5780.:
		return .46
	if p.x < -1100. and p.y > 830.:
		return .38
	if p.x < -11000.:
		return .78
	if p.x < -420. and p.x > -800. and p.y < -410.:
		return .8
	return 1.


func harbour_line(r, desire, waypoint = false):
	var desired: Vector2 = desire
	# Traffic is a set of oriented hulls. Anticipate all services that are
	# already in the player contact list, including the inner ferry loop.
	var chart = r.vessel_contacts
	var d = desired.normalized()
	var normal = Vector2(-d.y, d.x)
	var range_m = desired.length()
	var earliest = 4.76
	var aim = desired
	var own_speed = clampf(absf(r.speed), 5.5, 29.)
	for id in chart.COUNT:
		if not chart.used & (1 << id):
			continue
		var v = chart.map[id]
		var rel = Vector2(v.x, v.y) - r.pos
		if rel.length_squared() > 219. * 219. or rel.dot(d) < -6.:
			continue
		var axis = Vector2(v.z, v.w)
		var obj_speed = axis * chart.rate[id]
		var velocity = d * own_speed - obj_speed
		var time = rel.dot(velocity) / maxf(1., velocity.length_squared())
		if time < .0 or time >= earliest:
			continue
		var meet = rel + obj_speed * time
		var along_m = meet.dot(d)
		if along_m > range_m + 8. or along_m < .0:
			continue
		var across = meet.dot(normal)
		var half = chart.size[id]
		var safe_range = half * absf(axis.dot(normal)) + maxf(3.2, .42 * half) * absf(axis.dot(d)) + 5.8
		if absf(across) > safe_range + 4.:
			continue
		var side = -1. if across > .0 else 1.
		# Keep the suggested line behind crossing traffic as it approaches.
		# Flipping at 2.2 seconds can reverse the cue in the middle of a turn.
		# Slow or parallel traffic needs a nearby clear side for overtaking.
		var opening = .32 if waypoint and chart.rate[id] > 5.5 else 2.2
		if chart.rate[id] > 1.3 and absf(axis.dot(normal)) > .26 and time > opening:
			side = -signf(axis.dot(normal))
		var amount = (
			(across + side * (safe_range + 4.)) * (1. - smoothstep(safe_range - .5, safe_range + 4., absf(across)))
		)
		var steer = d * maxf(10., along_m * .81) + normal * amount
		if r.safe(r.pos + steer):
			aim = steer
		earliest = time
	return aim
