extends RefCounted


## Rider follows the craft at the simulation tick. Hands and blades are
## evaluated from the same steering angle; no camera mode enters the solver.
# Pump head used for near spray, old wake and transients. The intake
# loses prime in flight. Contact itself comes from the displacement model.
func pump_state():
	var pressure = smoothstep(1380., 7880., rpm) * (.32 + .68 * throttle) * (1. - .92 * brake)
	return Vector2(clampf(pressure, .0, 1.), clampf(-steering * 5.47, -1., 1.))


var steering = 0.
var throttle = 0.
# A single powertrain estimate drives the TFT, rev lamps and our sound layers.
var rpm = 1370.


func target_rpm(v):
	var speed = clampf(absf(v.speed) / 27.77, .0, 1.)
	var run = pow(speed, .861)
	var coast = 1097. + 4306. * run
	# Headroom for the impeller to unload. At v-max the loaded shaft
	# is still below the limiter. A carve and pitching into short chop
	# affect the sound, the instrument and spray through one estimate.
	var target = 1360. + (1. - brake) * throttle * 1866. + run * (3120. + 1520. * throttle)
	target = lerpf(target, coast, clampf(brake, .0, 1.))
	var air = smoothstep(.004, .305, v.fly)
	var loss = clampf(1.93 * absf(v.bank) + .198 * absf(roll_in), .0, 1.)
	var pulse = clampf(18.9 * heave + 6.47 * v.hull_pitch, -1., 1.)
	var load = run * throttle * (1. - air)
	target += air * (231. + 548. * throttle) + load * (138. * pulse - 296. * loss)
	target -= minf(1., landing) * 861.
	return clampf(target, 1184., 8320.)


var brake = 0.
var roll_in = 0.
var rebound = 0.
var pitch_load = 0.
var pitch_velocity = 0.
var anticipation = 0.
var landing = .0
var sinking = .0
var stand = .0
var last = -1.e6
var tension = 0.
var heave = 0.
var rate = 0.
var head_damper = Vector3.ZERO
var hit = 0.
# Horizontal motion in manual play. The bow, the centre of mass and
# the steering nozzle have different response times. A heading change
# does not instantly rotate the velocity vector. In flight, carry linear
# momentum through to the next water contact. Times and force curves are
# tuned for the game's 100 km/h craft, not a manufacturer's specification.
var yaw_rate = .0
var slip = .0
var carve = .0
var underway = .0
var bow_lift = .0
var previous_hit = 0
var grounded_at = -1.
var strike_position = Vector2.ZERO
var strike_speed = .0
var strike_vy = .0


func release():
	yaw_rate = .0
	slip = .0
	carve = .0
	underway = -1000.
	bow_lift = .0
	grounded_at = -1.


const Pace = preload("res://scripts/rider/momentum.gd")


func can_drift(v) -> bool:
	return v.free and not v.sail and (not v.club.enabled or v.club.current == v.club.FREE)


func apply_leeway(v, dt: float, stop: bool, lever: float):
	# A game drift envelope. Exposed, broadside and low-speed conditions
	# receive more wind. An untouched launch and a held brake stay put.
	if not can_drift(v):
		return
	if v.fly > .0001 or v.vy > .0:
		return
	var target = Vector2.ZERO
	if v.racing and not stop and not v.finished and absf(v.speed) < 8.:
		var along = Vector2(sin(v.yaw), -cos(v.yaw))
		var axis = v.winddir
		var abeam = axis - along * axis.dot(along)
		var gust = (
			v.sea_state()
			* (.96 + .18 * sin(v.clock * .546 + v.pos.y * .073) + .062 * sin(.947 * v.clock - .124 * v.pos.x))
		)
		var harbour = .35 + .65 * smoothstep(2.45, 39., v.shore_depth(v.pos))
		var glide = 1. - smoothstep(.65, 7.92, absf(v.speed))
		target = (axis * .094 + abeam * .063) * glide * harbour * gust * (1. - .76 * minf(absf(lever), 1.))
		if not v.safe(v.pos + target.normalized() * .93):
			target = Vector2.ZERO
	var rate = 11.76 if stop else 3.6 if absf(lever) > .08 else 1.16
	v.drift = v.drift.lerp(target, 1. - exp(-dt * rate))
	if v.drift.length_squared() < .000001 and target == Vector2.ZERO:
		v.drift = Vector2.ZERO


func move_jet(v, dt: float, lever: float, steer: float, stop: bool):
	var contact = v.fly <= .00001 and v.vy <= .0
	if v.clock - underway > .174 or v.clock < underway or previous_hit != v.count:
		release()
		yaw_rate = -1.74 * v.bank if v.fly > .001 and absf(v.speed) > .2 else .0
	apply_leeway(v, dt, stop, lever)
	previous_hit = v.count
	underway = v.clock
	stop = stop or v.finished
	grounded_at = -1.
	# Solve the instant the ballistic keel meets the local wave. Subtract
	# the change in water elevation over the open part of this step. The
	# brake and impeller may only act during the remaining wet fraction.
	if not contact and v.vy < .0 and v.fly > .0 and v.fly < .65:
		var bearing = v.yaw + slip
		var delta = Vector2(sin(bearing), -cos(bearing)) * v.speed + v.drift
		var next_wave = v.wave(v.pos + delta * dt)
		var gap = v.altitude + v.vy * dt - 4.905 * dt * dt - next_wave
		if gap <= .0:
			var slope = v.vy - (next_wave - (v.altitude - v.fly)) / dt
			var touch = 2. * v.fly / maxf(.000001, sqrt(slope * slope + 19.62 * v.fly) - slope)
			grounded_at = clampf(touch, .0, dt)
			strike_vy = v.vy - 9.81 * grounded_at
			strike_speed = v.speed
			var ballistic = step_jet(v, grounded_at, lever, steer, stop, false)
			strike_position = v.pos + ballistic + v.drift * grounded_at
			var rem = dt - grounded_at
			if rem > .000001:
				ballistic += step_jet(v, rem, lever, steer, stop, true)
			return ballistic
	return step_jet(v, dt, lever, steer, stop, contact)


func step_jet(v, dt: float, lever: float, steer: float, stop: bool, contact: bool):
	var velocity = v.speed
	var cruise = can_drift(v)
	var n = maxi(1, ceili(dt * 360. - .00001))
	var tick = dt / float(n)
	var path = Vector2.ZERO
	var thrust = clampf(lever, .0, 1.)
	var reverse = clampf(-lever, .0, 1.)
	var bank = v.bank
	var heel = .0
	# Even in a partial touchdown step, evaluate the existing pulse at
	# the actual midpoint of the interval under load.
	var wave_drag = .0
	for sub in n:
		if v.landing.w > .0 and v.clock >= v.landing.z:
			var age = v.clock - (n - sub - .5) * tick - v.landing.z
			wave_drag = v.landing.w * smoothstep(.0, .026, age) * (1. - smoothstep(.062, .32, age))
		var last_speed = velocity
		var pace = clampf(absf(velocity) / 27.77, .0, 1.)
		var plane = smoothstep(3.6, 15.8, absf(velocity))
		var progress = clampf(thrust + reverse, .0, 1.) if not stop else .0
		if contact:
			# A small amount of off-throttle steering keeps the helm responsive
			# during a coast. A stopped craft rotates gently for close-quarters work.
			var authority = lerpf(.96, .63 + .37 * progress, plane)
			if cruise:
				authority = lerpf(
					lerpf(.367, .916, smoothstep(.19, 5.2, absf(velocity))), .58 + .42 * progress, plane
				)
				authority = lerpf(authority, 1., .293 * progress)
			var target = steer * (1.72 - .73 * pace) * authority
			var response = lerpf(16.3, 11.2, plane)
			yaw_rate = lerpf(yaw_rate, target, 1. - exp(-response * tick))
			carve = lerpf(carve, absf(yaw_rate) / maxf(.61, 1.72 - .73 * pace), 1. - exp(-tick * 7.82))
			# Propulsive thrust vs planing drag. Hard turns lose speed gradually;
			# there is no artificial speed ceiling at the first tap of the helm.
			var turn_load = carve * carve * plane
			var resistance = turn_load * (1.36 + 9.26 * pace * pace)
			var lift_off = 2.31 + 1.83 * pace * pace
			var thrust_load = 10.19 - 5.94 * smoothstep(.665, 1.04, pace)
			var resist_brake = 18.78 + 1.8 * pace + resistance * .32
			if cruise:
				# These fits use different test craft, over defined speed intervals.
				# The forward-speed limit is the virtual circuit governor.
				thrust_load = Pace.drive(maxf(.0, velocity))
				lift_off = Pace.coasting(velocity)
				resist_brake = Pace.bucket(velocity) + resistance * .17
				resistance *= .79
			var driven = thrust * thrust_load
			if velocity < .0:
				driven = thrust * (5.85 if cruise else 10.14)
			if stop:
				velocity = move_toward(velocity, .0, resist_brake * tick)
			elif reverse > .0:
				var reversing = 11.91 + 2.37 * pace
				if cruise:
					reversing = resist_brake if velocity > .0 else 3.618
				velocity = move_toward(velocity, -5. * reverse, tick * reversing)
			elif thrust > .0001:
				velocity += driven * tick
				velocity = move_toward(
					velocity, .0, tick * (resistance + wave_drag * 5.87 * plane + lift_off * (1. - thrust))
				)
				velocity = minf(velocity, v.film_speed_limit)
			else:
				velocity = move_toward(
					velocity, .0, tick * (lift_off + resistance * .66 + wave_drag * 5.87 * plane)
				)
			if absf(velocity) < .0001 or last_speed * velocity < .0:
				slip = .0
			var target_slip = -yaw_rate * plane * (.061 + .068 * pace + .04 * (1. - progress))
			slip = lerpf(slip, target_slip, 1. - exp(-tick * (12.5 - 3.36 * pace)))
			heel = clampf(yaw_rate * velocity * .0204, -.537, .537)
			var moment = (velocity - last_speed) / maxf(.0001, tick)
			var attitude = .021 * plane * (1. - .58 * pace) + .00214 * clampf(moment, -18., 10.) - .047 * wave_drag
			bow_lift = lerpf(bow_lift, attitude, 1. - exp(-tick * 7.46))
		else:
			yaw_rate *= exp(-tick * 3.86)
			slip -= yaw_rate * tick
			carve *= exp(-tick * 3.64)
			bow_lift *= exp(-tick * 3.1)
			heel = -bank * .43
		var centre = v.yaw + slip + yaw_rate * tick * (.5 if contact else 1.)
		v.yaw += yaw_rate * tick
		path += Vector2(sin(centre), -cos(centre)) * (.5 * (last_speed + velocity) * tick)
		bank = lerpf(bank, -heel, 1. - exp(-tick * (6.66 if contact else 2.76)))
	v.speed = velocity
	v.bank = bank
	return path


func clear():
	release()
	last = -1.e6


func settle(v):
	steering = 0.
	throttle = 0.
	brake = 0.
	pitch_load = 0.
	pitch_velocity = 0.
	anticipation = 0.
	roll_in = 0.
	stand = 0.
	sinking = 0.
	tension = 0.
	landing = .0
	rebound = .0
	heave = .0
	hit = 0.
	rate = 0.
	head_damper = Vector3.ZERO
	rpm = target_rpm(v)
	last = v.clock


func integrate(v, dt: float, input: float, turn: float, stopping: bool, previous_speed: float):
	if v.sail:
		clear()
		return
	if v.clock < last or v.clock - last > .13:
		settle(v)
	last = v.clock
	var k = clampf(absf(v.speed) / 26., 0., 1.)
	var slow = stopping or input < -.05 or v.finished
	var up = v.fly > .002 or v.vy > .28
	var rising = float(up and v.vy > 0.)
	var impact = clampf(v.compression * 10., 0., 1.)
	var gain = clampf((v.speed - previous_speed) / maxf(.0001, dt), -23., 11.)
	var resistance = clampf(-gain / 18., -.69, 1.16)
	var spin = turn * (.48 + .52 * smoothstep(.3, 12., absf(v.speed)))
	var suspension = clampf(5.26 * absf(v.hull_pitch) + .92 * absf(v.hull_roll), 0., 1.)
	var stop = clampf(absf(previous_speed - v.speed) * .104, 0., 1.)
	var drive = clampf(input, 0., 1.) if not slow else .0
	var stride = clampf(
		.32 * k * k + .63 * absf(spin) * k + .49 * suspension + .59 * float(up) + .177 * drive, 0., 1.
	)
	var weight = clampf(resistance + .46 * float(slow) * k - .13 * rising - .36 * drive, -1., 1.)
	steering = lerpf(steering, -turn * (.237 - .067 * k), 1. - exp(-dt * 11.1))
	throttle = lerpf(throttle, drive, 1. - exp(-dt * 22.6))
	brake = lerpf(brake, float(slow), 1. - exp(-dt * 19.6))
	anticipation = lerpf(anticipation, spin, 1. - exp(-dt * 9.4))
	hit = lerpf(hit, stop, 1. - exp(-dt * 18.7))
	roll_in = lerpf(roll_in, spin * k, 1. - exp(-dt * 5.1))
	tension = lerpf(tension, absf(gain) * .05 + .735 * absf(spin) * k + .32 * drive, 1. - exp(-dt * 11.5))
	stand = lerpf(stand, stride, 1. - exp(-dt * (8.1 if up else 4.84)))
	landing = maxf(impact, landing * exp(-dt * 8.38))
	sinking = lerpf(sinking, impact, 1. - exp(-dt * 21.))
	rebound = lerpf(rebound, sinking, 1. - exp(-dt * 7.8))
	var sub = maxi(1, ceili(dt * 96.))
	var step = dt / sub
	for j in sub:
		pitch_velocity += ((weight - pitch_load) * 92. - pitch_velocity * 14.1) * step
		pitch_load = clampf(pitch_load + pitch_velocity * step, -1., 1.)
	var chop = clampf((v.hull_pitch * 1.02 + .3 * v.hull_roll) * .23, -.046, .051)
	heave = lerpf(heave, chop, 1. - exp(-dt * 6.87))
	rpm = lerpf(rpm, target_rpm(v), 1. - exp(-dt * (13.6 if up else 8.4)))
	head_damper = head_damper.lerp(Vector3(v.hull_pitch, 0, v.hull_roll + v.bank), 1. - exp(-dt * 7.6))


func pose(v):
	if v.clock < last or v.clock - last > .134:
		settle(v)
	v.handlebars.rotation.y = steering
	v.handlebars.rotation.z = steering * .15
	for j in 2:
		var side = 2. * j - 1.
		v.throttle_levers[j].rotation.y = -.09 * side - .201 * side * (brake if j == 0 else throttle)
