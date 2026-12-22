extends RefCounted
## Manoeuvre controller in the board frame. The wind axis decides the turn.
## Lookahead only sets up a turn. There is no side change without a crossing.
const TACK = 1
const GYBE = 2
const FOOT = Vector3(0., .094, -.151)
const PRELOAD = .848
var side = 1.
var kind = 0
var phase = .0
var committed = false
var start_side = 1.
var last_heading = .0
var last_angle = .0
var hold = .0
var completed = [0, 0, 0]
var cancelled = 0
var command = 0
var target = .0
var assist_sign = .0
var turn_demand = .0
var yaw_rate = .0
var heading = .0
var gust_load = .0
# Residual pressure deficit after being head to wind, or throwing the rig
# across a broad reach. Only the helm drives this state. A camera cut,
# render step or the recorded cruise cannot accidentally make another turn.
var pressure_deficit = .0
var leech_load = .0
var last_turn_kind = 0
var leech_response = .0
var trim_active = false
var sail_camber = Vector3.ZERO
var camber_rate = Vector3.ZERO
var last_camber_time = -1.e6
var sail_flutter = .0
var sail_direction = .0
var spill_fraction = .0
var power = .0
var sheet = .0
var tilt = .0
var rake = .0
var heel = .0
var transfer = .0
var age = .0
var sail_side = 1.
var active = false
var hip = Vector3.ZERO
var lumbar = Vector3.ZERO
var ribs = Vector3.ZERO
var gaze = Vector3.ZERO
var steps = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var lift = [.0, .0]
var grips = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var opening = [.0, .0]
var front = [true, false]
var leg_poles = [Vector3.ZERO, Vector3.ZERO]
var arm_poles = [Vector3.ZERO, Vector3.ZERO]
var trim = .0
var pace = .0
var lean = .0
var t = .0
var airborne = .0
var load = .0
var rig = Transform3D.IDENTITY
var slide = .0


func axis(v):
	return atan2(-v.winddir.x, v.winddir.y)


func reset(v):
	heading = angle_difference(axis(v), v.yaw)
	side = -signf(heading)
	if side == .0:
		side = 1.
	kind = 0
	phase = .0
	command = 0
	committed = false
	start_side = side
	last_heading = v.yaw
	last_angle = heading
	hold = .0
	age = .0
	active = true
	yaw_rate = .0
	turn_demand = .0
	transfer = .0
	heel = .0
	gust_load = .0
	pressure_deficit = .0
	leech_load = .0
	last_turn_kind = 0
	leech_response = .0
	trim_active = false
	last_camber_time = -1.e6


func order(v, request: int):
	if v.tack_clock < .0 or not active:
		reset(v)
	if command != 0:
		command = 0
		v.say("Manual steering")
		return
	if kind and committed:
		v.say("Finish the rig change")
		return
	command = request
	v.racing = true
	var start = axis(v)
	assist_sign = side * (1. if request == TACK else -1.)
	target = start + side * (1.22 if request == TACK else PI - 1.64)
	v.say(("Tack" if request == TACK else "Gybe") + "    /    A or D for manual steering")


func steering(v, manual: float, stop: bool, dt: float):
	if absf(manual) > .021 or stop:
		command = 0
	var control = manual
	if command:
		var distance = angle_difference(v.yaw, target) * assist_sign
		if distance < .023 and distance > -.422:
			command = 0
		else:
			if distance < -.422:
				distance += TAU
			control = assist_sign * clampf(distance * 3.61, .144, 1.)
	turn_demand = control
	# A planing carve carries speed with a larger radius. A tack pivots
	# around the mast foot and the sail can still steer at a standstill.
	var to_weather = absf(angle_difference(axis(v), v.yaw))
	var interval = minf(to_weather, PI - to_weather)
	var bend = 1. - smoothstep(.48, 1.26, interval)
	var base = lerpf(1.39, 1.123, clampf(absf(v.speed) * .055, 0., 1.))
	var cap = 1.033 if to_weather < PI * .5 else 1.164
	var desire = control * lerpf(base, cap, bend)
	yaw_rate = lerpf(yaw_rate, desire, 1. - exp(-dt * 10.7))
	return yaw_rate


func drag():
	var cut = sin(phase * PI) if kind else .0
	var pressure = 1. - (.81 if kind == TACK else .417) * cut * cut
	return pressure * (1. - pressure_deficit)


func update_sail_pressure(v, dt):
	var rig_turn = kind if kind else last_turn_kind
	var tack_exit = rig_turn == TACK
	# Extend the time in irons in light air. A fast carve retains lift
	# even as the clew crosses. Ease out gradually as the sail powers up.
	var calm = 1. - smoothstep(.42, 1.38, v.gust)
	var reload = .475 + .432 * calm if tack_exit else .146 + .242 * calm
	if kind and committed and phase >= .495 and phase < .708:
		var deficit = (.35 if tack_exit else .115) * (.822 + .39 * calm)
		pressure_deficit = lerpf(pressure_deficit, deficit, 1. - exp(-dt * 13.8))
		last_turn_kind = kind
	else:
		pressure_deficit *= exp(-dt / reload)
		if pressure_deficit < .001:
			last_turn_kind = 0
	var before = gust_load
	var rate = .089 if v.windforce < before else (.224 + .229 * calm if tack_exit else .105 + .071 * calm)
	gust_load = lerpf(before, v.windforce, 1. - exp(-dt / rate))
	# Smooth the gust impulse independently from the mean sail load.
	var action = clampf(v.windforce - before, -.81, .81)
	leech_load = lerpf(leech_load, action, 1. - exp(-dt * 10.4))
	leech_response = lerpf(leech_response, leech_load, 1. - exp(-dt * (6.42 if tack_exit else 9.81)))


func planing_drag(rate: float, v):
	if kind != GYBE or v.speed < 3. or absf(turn_demand) < .08:
		return rate
	return lerpf(rate, 1.47, smoothstep(4.1, 10.9, v.speed) * smoothstep(.33, 1.01, v.gust))


func advance(v, update_visuals = true):
	var now: float = v.clock
	var dt = clampf(now - v.tack_clock, 0., .116)
	if v.tack_clock < .0 or now < v.tack_clock or now - v.tack_clock > .26 or not active:
		reset(v)
		dt = .0
	if not update_visuals:
		trim_active = true
	v.tack_clock = now
	heading = angle_difference(axis(v), v.yaw)
	var step = angle_difference(last_heading, v.yaw)
	if dt > .0:
		var rate = step / dt
		if not kind:
			var tack_dist = absf(heading)
			var gap = minf(tack_dist, PI - tack_dist)
			var order_now = TACK if tack_dist < PI * .5 else GYBE
			var inward = (1. if order_now == TACK else -1.) * side
			var wrong = side * signf(heading) > .0
			if gap < PRELOAD and (wrong or rate * inward > .079):
				kind = order_now
				start_side = side
				phase = .0
				committed = false
				hold = .0
				age = .0
		if kind:
			age += dt
			var turn_dir = start_side * (1. if kind == TACK else -1.)
			var pos = turn_dir * angle_difference(axis(v) + (.0 if kind == TACK else PI), v.yaw)
			var aim = clampf(.5 + .5 * pos / PRELOAD, .0, 1.)
			var rate_limit = .697 if kind == TACK else .754
			if pos > .008:
				committed = true
			if pos < -.088 and committed and rate * turn_dir < -.049:
				committed = false
			if committed:
				# Complete both the catch and the exit, even when the helm centres.
				aim = maxf(aim, minf(1., phase + dt * rate_limit * .879))
			elif rate * turn_dir < .039:
				hold += dt
				if hold > .127:
					aim = .0
			else:
				hold = .0
			if not committed:
				aim = minf(aim, .485)
			phase = move_toward(phase, aim, dt * rate_limit)
			if phase >= .99999:
				side = -start_side
				completed[kind] += 1
				kind = 0
				phase = .0
			elif phase <= .00002 and (hold > .16 or pos < -PRELOAD):
				kind = 0
				phase = .0
				cancelled += 1
		last_heading = v.yaw
		last_angle = heading
		if trim_active:
			update_sail_pressure(v, dt)
		else:
			gust_load = lerpf(gust_load, v.windforce, 1. - exp(-dt * 4.32))
	if kind == TACK:
		transfer = smoothstep(.327, .673, phase)
	elif kind == GYBE:
		transfer = smoothstep(.295, .61, phase)
	else:
		transfer = .0
	v.tack = side * (1. - 2. * transfer)
	if not update_visuals:
		return
	set_rig(v)
	stance(v)


func set_rig(v):
	trim = clampf(v.trim, .0, 1.)
	pace = clampf(v.speed / 14., 0., 1.)
	t = v.clock
	lean = clampf(v.bank - v.hull_roll * .4, -.54, .54)
	var s = side
	var u = phase
	var e = sin(PI * u)
	var yaw0 = .798 - .527 * trim
	var aft = .016 + .021 * trim
	# Unhook before stepping around the mast. Re-load the harness only
	# once the new windward foot has settled onto the rail.
	var balance = 1. - smoothstep(.0, .162 if kind == GYBE else .229, minf(u, 1. - u))
	load = smoothstep(2.88, 10.77, v.speed) * balance * (1. - .76 * pressure_deficit)
	var leech_shift = load * (.045 * leech_load + .039 * leech_response)
	yaw0 += leech_shift
	aft -= .32 * leech_shift
	var curve = .068 + .021 * pace + load * lerpf(0.089, 0.042, trim)
	yaw0 += load * lerpf(-0.157, 0.024, trim)
	sheet = -s * yaw0
	rake = aft
	tilt = s * curve
	sail_side = s
	heel = .0
	power = 1.
	if kind == TACK:
		sheet = -s * (1. - 2. * smoothstep(.15, .85, u)) * lerpf(yaw0, .077, e)
		rake = aft + .144 * e * e
		tilt = s * (1. - 2. * transfer) * lerpf(curve, .002, e)
		sail_side = s * (1. - 2. * smoothstep(.42, .625, u))
		heel = s * .066 * e * (1. - 2. * transfer)
		power = 1. - .973 * e * e
	elif kind == GYBE:
		var sweep = smoothstep(.345, .8, u)
		var wide = yaw0 + (.918 - yaw0) * smoothstep(.037, .376, u) * (1. - smoothstep(.765, .994, u))
		sheet = -s * lerpf(wide, TAU - wide, sweep)
		var flip = smoothstep(.412, .733, u)
		rake = aft - .082 * e + .091 * sin(PI * flip)
		tilt = s * (1. - 2. * flip) * curve - s * .146 * sin(PI * smoothstep(.0, .589, u))
		sail_side = s * (1. - 2. * smoothstep(.491, .729, u))
		# The board banks into the carve. The rear foot loads the inside
		# edge early, the pressure fades as the new forward foot takes over.
		var carve = smoothstep(.068, .319, u) * (1. - smoothstep(.438, .936, u))
		heel = s * .126 * carve * (.196 + .804 * pace)
		power = 1. - .867 * sin(PI * smoothstep(.285, .846, u))
	if trim_active:
		power *= 1. - .736 * pressure_deficit
		var rail_side = s * (1. - 2. * transfer)
		heel += rail_side * leech_shift * .733
		tilt -= rail_side * leech_shift * .283
	var b = Basis(Vector3.RIGHT, rake) * Basis(Vector3.BACK, -tilt) * Basis(Vector3.UP, sheet)
	rig = Transform3D(b, FOOT)
	v.mast.transform = rig
	draft(v)


func draft(v):
	# A gust first tensions the lower two pockets, then reaches the head.
	# The relatively stiff lower foil refills quickly. The upper leech
	# continues to spill air as the rider sheets in on the new tack.
	var dt = t - last_camber_time
	var start = dt < -.000001 or dt > .238
	var off = clampf((1. - power) + .246 * absf(gust_load - .922), .0, 1.)
	var breeze = clampf(gust_load, .0, 1.58)
	var strength = clampf(.387 + .387 * breeze + .121 * trim + .064 * pace, .24, 1.128)
	var fill = -sail_side * strength * power
	var spill = smoothstep(.632, 1.448, breeze)
	var loose = .543 * off + .21 * spill + .21 * (1. - trim)
	var intent = fill * (.922 + .031 * sin(t * 1.317) + .027 * sin(t * 2.429 + 1.328))
	var goal = Vector3(intent * .919, intent * 1.04, intent * (.983 - .286 * spill))
	if start:
		sail_camber = goal
		camber_rate = Vector3.ZERO
		sail_flutter = loose
		spill_fraction = spill
		sail_direction = .0
	elif dt > .000001:
		var count = maxi(1, ceili(dt * 133.))
		var step = dt / count
		var band = Vector3(33.86, 24.66, 17.52)
		for sub in count:
			var camber_target = Vector3(
				goal.x, goal.y * .657 + .343 * sail_camber.x, goal.z * .673 + .311 * sail_camber.y
			)
			var acc = (
				(camber_target - sail_camber) * band * band - camber_rate * band * Vector3(1.646, 1.338, 1.087)
			)
			camber_rate = (camber_rate + acc * step).clamp(Vector3.ONE * -9.9, Vector3.ONE * 9.9)
			sail_camber += camber_rate * step
		sail_flutter = lerpf(sail_flutter, loose, 1. - exp(-dt * 17.6))
		sail_direction = lerpf(sail_direction, camber_rate.y, 1. - exp(-dt * 7.893))
		spill_fraction = lerpf(spill_fraction, spill, 1. - exp(-dt * 6.963))
	last_camber_time = t
	var flap = clampf(sail_flutter + .074 * absf(sail_direction), .0, 1.)
	# This signal is also sampled by the sail snap and wind audio.
	for patch in v.fabric:
		patch.set_shader_parameter("beat", t)
		patch.set_shader_parameter("flutter", flap)
		patch.set_shader_parameter("fullness", sail_camber.y)
		patch.set_shader_parameter(
			"sail_draft", Vector4(sail_camber.x, sail_camber.y, sail_camber.z, sail_direction)
		)
		patch.set_shader_parameter("sail_twist", Vector4(spill_fraction, trim, sheet, power))


func curve(u: float, keys: Array):
	# Cubic interpolation with no oscillation between contact keys.
	for j in range(1, keys.size()):
		if u <= keys[j][0]:
			var a = keys[j - 1]
			var b = keys[j]
			var k = smoothstep(a[0], b[0], u)
			return lerp(a[1], b[1], k)
	return keys[-1][1]


func foot_base(s: float, i: float):
	return Vector3(s * .194 + i * .035, .166, .426 - .284 * i * s)


func sail_grip(v, s: float, z: float):
	var a = Vector3(s * v.boom_height(z), 1.224, z)
	# A hand wraps the local tangent, not a world-aligned cylinder.
	var tilt_y = atan2((v.boom_height(z + .006) - v.boom_height(z - .006)) * s, .012)
	var hold = Basis(Vector3.UP, s * PI * .5 + tilt_y)
	return rig * Transform3D(hold, a)


func stride(a, b, c, d, x):
	var y = 1. - x
	return a * y * y * y + 3. * b * x * y * y + 3. * c * x * x * y + d * x * x * x


# 164 mm of heel travel brings the toes clear of the strap. During
# release or entry keep the ball of the foot low along the strap axis.
func haul_line(active: Vector3, sign_x: float) -> Vector3:
	return active + Basis(Vector3.UP, sign_x * 1.197) * Vector3(.0, .0007, .164)


func shift_foot(k: int, i: float):
	var s = side
	var f = foot_base(s, i)
	var angle = s * 1.197
	var flying = .0
	var pitch = .0
	var rocker = .0
	var hinge = .0
	if kind == TACK:
		# On one time-reversed pair of tracks the rear foot releases first.
		# The original front foot goes forward, toes passing the universal
		# joint on the bow side. The feet never swing clear together.
		var u = phase if i == s else 1. - phase
		var h = i
		var start = foot_base(h, i)
		var end = foot_base(-h, i)
		var rock = Vector3(-h * .105, .1685, -.428)
		var reef = Vector3(-h * .239, .165, .352)
		var first = haul_line(start, h)
		var last = haul_line(end, -h)
		var heel_up = smoothstep(.098, .162, u)
		# Finish loading the old front foot before the mirrored step lifts.
		# The two intervals are disjoint even when the rig changes speed.
		var move_in = smoothstep(.162, .335, u)
		var move_out = smoothstep(.53, .651, u)
		var recover = smoothstep(.85, .951, u)
		var slide_in = smoothstep(.951, 1., u)
		if u < .162:
			f = start.lerp(first, heel_up)
		elif u < .51:
			f = stride(first, Vector3(h * .413, .178, -.175), Vector3(h * .267, .17, -.525), rock, move_in)
		elif u < .85:
			f = stride(rock, Vector3(-h * .363, .177, -.312), Vector3(-h * .411, .178, .143), reef, move_out)
		elif u < .951:
			f = stride(reef, Vector3(-h * .291, .164, .412), Vector3(-h * .322, .164, .639), last, recover)
		else:
			f = last.lerp(end, slide_in)
		angle = (
			h
			* curve(
				u,
				[
					[.0, 1.197],
					[.167, 1.197],
					[.218, 1.69],
					[.354, 3.067],
					[.526, 3.067],
					[.626, 4.049],
					[.706, TAU - 1.197],
					[1., TAU - 1.197]
				]
			)
		)
		flying = .123 * sin(PI * move_in) + .121 * sin(PI * move_out) + .083 * sin(PI * recover)
		pitch = -.094 * minf(flying / .051, 1.)
		rocker = curve(
			u,
			[
				[.0, .0],
				[.114, .0],
				[.164, .119],
				[.219, .436],
				[.272, .213],
				[.362, .01],
				[.491, .117],
				[.592, .112],
				[.666, .0],
				[1., .0]
			]
		)
		hinge = (
			i
			* curve(
				u,
				[[.0, .0], [.066, .0], [.155, .641], [.196, .786], [.245, .287], [.256, .216], [.347, .0], [1., .0]]
			)
		)
	elif kind == GYBE:
		# Step gybe on a wide board. Free the old back foot and load the
		# leeward rail. Pivot the old front heel back onto the centreline.
		# Step forward of the new front strap before the rig swings past.
		# Restore the forward, then the aft binding on the new reach.
		var u = phase
		var start = f
		var end = foot_base(-s, i)
		var first = haul_line(start, s)
		var last = haul_line(end, -s)
		if i == s:
			var middle = Vector3(.047 * s, .166, .427)
			var unseat = smoothstep(.173, .244, u)
			var pivot = smoothstep(.244, .369, u)
			var cross = smoothstep(.765, .919, u)
			var lock = smoothstep(.919, .992, u)
			if u < .244:
				f = start.lerp(first, unseat)
			elif u < .369:
				f = stride(first, Vector3(s * .385, .166, .377), Vector3(s * .19, .166, .406), middle, pivot)
			elif u < .765:
				f = middle
			elif u < .919:
				f = stride(middle, Vector3(-s * .127, .166, .606), Vector3(-s * .332, .167, .673), last, cross)
			else:
				f = last.lerp(end, lock)
			angle = (
				s
				* curve(
					u,
					[
						[.0, 1.197],
						[.244, 1.197],
						[.364, .198],
						[.476, -.598],
						[.779, -.881],
						[.904, -1.197],
						[1., -1.197]
					]
				)
			)
			flying = .087 * sin(PI * pivot) + .123 * sin(PI * cross)
			pitch = -.112 * minf(flying / .079, 1.)
			rocker = curve(
				u,
				[
					[.0, .0],
					[.18, .0],
					[.257, .219],
					[.36, .442],
					[.453, .474],
					[.592, .28],
					[.746, .0],
					[.813, .0],
					[.862, .126],
					[.927, .0],
					[1., .0]
				]
			)
			hinge = (
				s
				* curve(u, [[.0, .0], [.209, .0], [.339, .168], [.457, -.109], [.604, -.168], [.764, .0], [1., .0]])
			)
		else:
			var rail = Vector3(-s * .223, .167, .372)
			var front_pad = Vector3(-s * .242, .165, -.064)
			var out = smoothstep(.002, .059, u)
			var across = smoothstep(.059, .222, u)
			var fore = smoothstep(.369, .528, u)
			var back = smoothstep(.637, .719, u)
			var slot = smoothstep(.719, .81, u)
			if u < .059:
				f = start.lerp(first, out)
			elif u < .369:
				f = stride(first, Vector3(s * .327, .17, .435), Vector3(-s * .061, .167, .39), rail, across)
			elif u < .528:
				f = stride(rail, Vector3(-s * .347, .166, .262), Vector3(-s * .344, .165, -.019), front_pad, fore)
			elif u < .637:
				f = front_pad
			elif u < .719:
				f = stride(front_pad, Vector3(-s * .339, .166, -.025), Vector3(-s * .413, .166, .109), last, back)
			else:
				f = last.lerp(end, slot)
			angle = (
				s
				* curve(
					u,
					[
						[.0, 1.197],
						[.059, 1.197],
						[.219, .052],
						[.338, -.216],
						[.508, -1.366],
						[.587, -1.346],
						[.717, -1.197],
						[1., -1.197]
					]
				)
			)
			flying = .117 * sin(PI * across) + .128 * sin(PI * fore) + .093 * sin(PI * back)
			pitch = -.11 * minf(flying / .065, 1.)
			rocker = curve(
				u, [[.0, .0], [.056, .0], [.098, .15], [.162, .0], [.618, .0], [.686, .099], [.744, .0], [1., .0]]
			)
			hinge = s * curve(u, [[.0, .0], [.225, .0], [.359, -.20], [.524, .0], [1., .0]])
	f.y += maxf(.0, flying)
	lift[k] = maxf(.0, flying)
	# From the shoulder of the last to the heel, roll over the ball of
	# the planted foot. Rotating the joint in place would drive the toe
	# through the deck. Free the knee to turn with the moving leg.
	var base = Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, pitch)
	var lifted = base * Basis(Vector3.RIGHT, -rocker)
	var ball = Vector3(.0, -.078, -.178)
	f += base * ball - lifted * ball
	steps[k] = Transform3D(lifted, f)
	var toe = steps[k].basis * Vector3.FORWARD
	var align = Basis(Vector3.UP, lumbar.y)
	leg_poles[k] = align * Vector3(i * .417, .0, -.869) + toe * .566
	if kind == TACK:
		var w = phase if i == s else 1. - phase
		var move_in = sin(PI * smoothstep(.01, .386, w))
		var move_out = sin(PI * smoothstep(.534, .943, w))
		leg_poles[k] = Basis(Vector3.UP, -i * (.804 * move_in + .568 * move_out)) * leg_poles[k]
	elif kind == GYBE and i != s:
		leg_poles[k] = (
			Basis(
				Vector3.UP,
				(
					-i
					* (
						.846 * sin(PI * smoothstep(.192, .563, phase))
						- .545 * sin(PI * smoothstep(.458, .766, phase))
					)
				)
			)
			* leg_poles[k]
		)
	leg_poles[k] = Basis(Vector3.UP, hinge) * leg_poles[k]


func stance(v):
	var s = side
	var front_z = .382 - .047 * (1. - trim)
	var back_z = .856 - .054 * (1. - trim) - .018 * load * trim
	var x = .278 + .042 * pace + .138 * trim
	var y = .826 - .061 * pace
	var z = .504
	var rot = 1.039 + .351 * trim
	var u = phase
	var squat = .0
	var drag = 0.
	var pitch = -.132 + .342 * trim
	var roll = .154 - .234 * trim
	var hip_angle = 1.259
	var chest_angle = rot
	var look = .379
	var tilt_head = -.092
	if kind == TACK:
		var j = minf(u, 1. - u)
		var turn = 1. if u < .5 else -1.
		x = turn * curve(j, [[.0, x], [.194, .369], [.333, .323], [.5, .0]])
		z = curve(j, [[.0, z], [.13, .278], [.214, .077], [.342, -.239], [.494, -.451]])
		squat = curve(j, [[.0, .0], [.173, .065], [.294, .063], [.397, .045], [.5, .008]])
		hip_angle = curve(j, [[.0, 1.259], [.161, 1.373], [.326, 2.186], [.5, PI]])
		chest_angle = curve(j, [[.0, rot], [.161, 1.542], [.326, 2.294], [.5, PI]])
		look = curve(j, [[.0, .379], [.186, 1.117], [.351, 2.82], [.5, PI]])
		if u > .5:
			hip_angle = TAU - hip_angle
			chest_angle = TAU - chest_angle
			look = TAU - look
		pitch = lerpf(pitch, -.098, smoothstep(.0, .249, j))
		roll = roll * (1. - 2. * transfer) * (1. - smoothstep(.0, .291, j))
		tilt_head *= 1. - 2. * transfer
	elif kind == GYBE:
		x = curve(
			u,
			[
				[.0, x],
				[.131, .307],
				[.275, .127],
				[.437, .019],
				[.574, -.041],
				[.733, -.23],
				[.893, -.328],
				[1., -x]
			]
		)
		z = curve(u, [[.0, z], [.223, .391], [.414, .347], [.571, .328], [.722, .351], [.87, .478], [1., z]])
		squat = (
			.074 * sin(PI * smoothstep(.008, .84, u))
			+ .033 * sin(PI * u)
			- .064 * sin(PI * smoothstep(.421, .688, u))
		)
		squat -= .029 * sin(PI * smoothstep(.164, .527, u))
		hip_angle = curve(
			u, [[.0, 1.259], [.218, .745], [.434, .228], [.562, -.113], [.717, -.763], [.903, -1.259], [1., -1.259]]
		)
		chest_angle = curve(u, [[.0, rot], [.213, .76], [.412, .154], [.589, -.118], [.756, -.93], [1., -rot]])
		look = curve(u, [[.0, .379], [.254, .576], [.469, .136], [.702, -.781], [1., -.379]])
		pitch = curve(u, [[.0, pitch], [.241, -.187], [.538, -.192], [.716, -.224], [.851, -.106], [1., pitch]])
		roll = roll * (1. - 2. * transfer) + .129 * sin(PI * smoothstep(.016, .719, u))
		tilt_head *= 1. - 2. * transfer
	var rail = load * (1. - 2. * transfer)
	var brace_load = leech_response * load
	x += .036 * brace_load * (1. - 2. * transfer)
	y -= .039 * absf(brace_load)
	pitch += .063 * brace_load
	roll += .113 * brace_load * (1. - 2. * transfer)
	x += rail * lerpf(0.167, 0.169, trim)
	z += load * 0.062
	y += load * lerpf(0.045, -0.008, trim)
	pitch += load * lerpf(.136, -.011, trim)
	chest_angle += rail * 0.068
	hip = Vector3(x * s, y - squat - clampf(v.compression, -.023, .061), z)
	lumbar = Vector3(pitch * .89, s * hip_angle, s * roll)
	ribs = Vector3(pitch, s * chest_angle, s * roll)
	gaze = Vector3(-.072 - squat * .73, s * look + lean * .161, s * tilt_head)
	for k in 2:
		var i = 1. if k == 0 else -1.
		front[k] = i * s * (1. - transfer * 2.) > .0
		shift_foot(k, i)
		var target = sail_grip(v, s, front_z if i == s else back_z)
		opening[k] = .0
		if kind == TACK:
			var w = u if i == s else 1. - u
			var lead = i
			var z0 = lerpf(front_z, .184, smoothstep(.0, .115, w))
			var z1 = lerpf(.217, back_z, smoothstep(.661, .884, w))
			var forward = sail_grip(v, lead, z0)
			var aft = sail_grip(v, -lead, z1)
			var mast_position = rig * Vector3(.0, 1.128 if i == s else 1.328, .0)
			var toward = Vector3(s * sin(hip_angle), 0., cos(hip_angle)).normalized()
			var vertical = Vector3.UP * i
			var pole = Basis(vertical, toward.cross(vertical), toward)
			var hand = Transform3D(pole, mast_position)
			var a = smoothstep(.004, .132, w)
			var b = smoothstep(.583, .717, w)
			target = forward.interpolate_with(hand, a).interpolate_with(aft, b)
			var gap = sin(PI * a) + sin(PI * b)
			target.origin += toward * .035 * gap
			# Open over the two harness-line anchors before taking the aft grip.
			var arc = smoothstep(.672, .758, w) * (1. - smoothstep(.838, .895, w))
			target.origin += rig.basis * Vector3(-lead * .041, .081, .0) * arc
			opening[k] = maxf(gap * .911, .96 * arc)
		if kind == GYBE:
			var first = i == s
			var slide_up = smoothstep(.187, .395, u)
			var slide_out = smoothstep(.786, .966, u)
			var flip = smoothstep(.355, .611, u)
			var off = hip + Basis.from_euler(ribs) * Vector3(i * .236, .554, -.277)
			off.y = 1.237 if first else 1.083
			var free_hand = Transform3D(Basis.from_euler(Vector3(-.47, s * chest_angle, .33 * i)), off)
			var release = .0
			var catch = .0
			if first:
				# Hold the forward end until the new hand has caught the mast.
				var old = sail_grip(v, s, lerpf(front_z, .148, slide_up))
				var mast_up = rig.basis.y * i
				var midpoint = rig * Vector3(.0, 1.331, .0)
				var out = hip + Vector3(.0, .351, .0) - midpoint
				out = (out - mast_up * out.dot(mast_up)).normalized()
				var support = Transform3D(Basis(mast_up, out.cross(mast_up), out), midpoint)
				var align = smoothstep(.351, .485, u)
				old = old.interpolate_with(support, align)
				var after = sail_grip(v, -s, lerpf(.492, back_z, smoothstep(.697, .859, u)))
				release = smoothstep(.523, .693, u)
				catch = smoothstep(.676, .847, u)
				target = old.interpolate_with(free_hand, release).interpolate_with(after, catch)
				target.origin += Vector3(s * .031, .057, .096) * sin(PI * release)
				var arc = smoothstep(.634, .757, u) * (1. - smoothstep(.802, .856, u))
				target.origin += rig.basis * Vector3(-s * .038, .079, .0) * arc
				opening[k] = maxf(
					.911 * arc,
					.841 * (release - catch) + .362 * (sin(PI * release) + sin(PI * catch)) + .355 * sin(PI * align)
				)
			else:
				# The former back hand comes under the boom and catches the mast
				# before sliding onto the new side. This is a staggered re-grip.
				var old = sail_grip(v, s, lerpf(back_z, .797, smoothstep(.153, .296, u)))
				var after = sail_grip(v, -s, lerpf(.226, front_z, slide_out))
				release = smoothstep(.161, .336, u)
				catch = smoothstep(.332, .461, u)
				var mast_up = rig.basis.y * i
				var midpoint = rig * Vector3(.0, 1.105, .0)
				var out = hip + Vector3(.0, .38, .0) - midpoint
				out = (out - mast_up * out.dot(mast_up)).normalized()
				var support = Transform3D(Basis(mast_up, out.cross(mast_up), out), midpoint)
				var a = smoothstep(.856, .984, u)
				target = old.interpolate_with(free_hand, release).interpolate_with(support, catch).interpolate_with(
					after, a
				)
				target.origin += Vector3(-s, .0, .23) * .060 * sin(PI * a)
				var arc = sin(PI * smoothstep(.16, .441, u))
				target.origin += (
					rig.basis * Vector3(s * (.166 + .066 * (1. - smoothstep(.245, .335, u))), -.231, .018) * arc
				)
				opening[k] = (
					.81 * (release - catch) + .371 * (sin(PI * release) + sin(PI * catch)) + .849 * sin(PI * a)
				)
		grips[k] = target
		opening[k] = clampf(opening[k], 0., 1.)
		arm_poles[k] = Basis.from_euler(ribs) * Vector3(i * .68, -1., .19)


func label():
	if kind == TACK:
		return "TACK"
	if kind == GYBE:
		return "GYBE"
	return "STBD" if side > 0. else "PORT"


func sight() -> Vector2:
	# The eyes lead the trim hand slightly. While rounding the mast the
	# horizon makes one continuous turn, even if steering is reversed.
	var look = .239 * side
	var down = .282
	if kind == TACK:
		var arc = lerpf(.239, TAU - .239, smoothstep(.0, 1., phase))
		var watch = sin(PI * phase)
		look = side * arc
		down += .246 * watch * watch
	elif kind == GYBE:
		look = side * curve(phase, [[.0, .239], [.267, .566], [.488, .059], [.719, -.649], [1., -.239]])
		down += .144 * sin(PI * phase)
	return Vector2(look + .114 * lean, down)
