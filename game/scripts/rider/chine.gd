extends RefCounted


## Two time-centred secants, ending at a wet contact. Their change in
## direction measures path curvature, not handlebar position or roll.
## Body impulse and planing slip are retained on the old patch of water.
static func wake_sample(row: Array, rival: bool) -> Vector4:
	if not rival:
		return row[0]
	return Vector4(row[0].x, row[0].y, row[2], row[1])


static func wake_impulse(
	knot: Vector4, v: float, heading: float, trail: Array, board: bool, rival: bool = false
) -> Vector4:
	if trail.is_empty() or knot.z <= .008 or v < .42:
		return Vector4.ZERO
	var i = 0
	var a: Vector4 = wake_sample(trail[0], rival)
	while knot.w - a.w < .068 and i + 1 < trail.size():
		i += 1
		a = wake_sample(trail[i], rival)
	var da = knot.w - a.w
	if da <= .012 or da > .304 or a.z <= .006:
		return Vector4.ZERO
	var older: Vector4 = trail[i][4 if rival else 2]
	var gain = (v - older.x) / da
	var pulse = clampf(gain / (10.6 if gain > 0. else 20.4), -1., 1.)
	var step = Vector2(knot.x - a.x, knot.y - a.y)
	var d = step.length()
	if d < .054:
		return Vector4(pulse, .0, .0, .0)
	var surge = smoothstep(1.7, 7.4 if board else 11.6, v)
	var side = clampf(angle_difference(atan2(step.x, -step.y), heading) / .209, -1., 1.) * surge
	var k = i
	var b = a
	while a.w - b.w < .068 and k + 1 < trail.size():
		k += 1
		b = wake_sample(trail[k], rival)
	var early = Vector2(a.x - b.x, a.y - b.y)
	var db = a.w - b.w
	if db < .012 or db > .305 or early.length_squared() < .003 or b.z <= .006:
		return Vector4(pulse, .0, .0, side)
	var sweep = early.angle_to(step)
	var curvature = clampf(2. * sweep / (d + early.length()), -.38, .38)
	var omega = clampf(2. * sweep / (da + db), -2.4, 2.4)
	var lateral = clampf(omega * v / (13.2 if board else 24.6), -1., 1.) * surge
	return Vector4(pulse, lateral, curvature * surge, side)
