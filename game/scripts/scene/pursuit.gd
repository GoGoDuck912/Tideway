extends RefCounted
## A follow rig with a steering pivot decoupled from the lens axis. Physics
## determines where the vessel is; only the framing carries angular momentum.
var stamp = -1.e4
var before = Vector2.ZERO
var last_course = .0
var boom = .0
var distance = .0
var speed = .0
var elevation = .0
var spring = .0
var roll = .0
var load = .0
var previous_board = false
var sprung = false
var toggle = true
var roll_out = .0
var glance = Vector2.ZERO


func cut():
	stamp = -1.e4
	glance = Vector2.ZERO


func apply(r, h: float):
	var v = r.sail
	var q = r.pos
	var course: float = r.yaw
	var dt: float = r.clock - stamp
	var aboard = r.fly > .001 or r.vy > .34
	var m = absf(r.speed)
	var fresh = (
		dt < -.0001
		or dt > .186
		or before.distance_to(q) > 7.5
		or v != previous_board
		or absf(angle_difference(last_course, course)) > .61
	)
	var up = r.fly * (.61 if v else .67) + h * .43
	var accel = r.jet_dynamics if not v else null
	var full = clampf(m / (13. if v else 27.77), 0., 1.)
	var arm = 7.01 + .63 * full if v else 4.87 + .59 * full
	var kick = clampf(r.splash * 3.32, .0, 1.)
	var target_roll = clampf(r.bank * (.14 if v else .072) + r.hull_roll * .054, -.052, .052)
	if fresh:
		boom = course
		speed = full
		elevation = up
		spring = .0
		distance = arm
		roll = target_roll
		load = .0
	elif dt > .000001:
		var turn = angle_difference(last_course, course) / dt
		# Shortest arcs also work at the heading wrap, during a gybe and in reverse.
		var k = lerpf(10.7, 4.46 if not v else 4.08, smoothstep(.0, .81, full))
		boom = lerp_angle(boom, course, 1. - exp(-k * dt))
		var limit = lerpf(.073, .316, full)
		boom = course - clampf(angle_difference(boom, course), -limit, limit)
		speed = lerpf(speed, full, 1. - exp(-dt * 4.55))
		roll = lerpf(roll, target_roll, 1. - exp(-dt * 5.74))
		load = lerpf(load, clampf(turn, -1., 1.) * smoothstep(.06, .73, full), 1. - exp(-dt * 5.18))
		var impulse = clampf(full - speed, -.21, .18)
		var arm_goal = arm + .685 * impulse + .16 * smoothstep(.07, .39, r.fly) + .13 * load * load
		distance = lerpf(distance, arm_goal, 1. - exp(-dt * 6.94))
		# Obey a fixed upper timestep so a dropped frame doesn't excite the spring.
		var n = maxi(1, ceili(dt * 100.))
		if not aboard and sprung:
			spring -= minf(1.08, .9 * kick)
		for i in n:
			var sub = dt / n
			spring += ((up - elevation) * 194. - 23. * spring) * sub
			elevation += spring * sub
		elevation = clampf(elevation, up - .38, up + .35)
	stamp = r.clock
	before = q
	last_course = course
	sprung = aboard
	previous_board = v
	# A spring-return right stick orbits the rider, never the navigation heading.
	# Rotate the tracking arm and visual lead together so the rider stays framed.
	var target = Vector2.ZERO
	if (
		r.gamepad.focus
		and r.gamepad.active
		and not (
			r.autopilot
			or r.film_active
			or r.paused
			or r.finished
			or r.club.lookout.active
			or r.club.attract and r.club.enabled
		)
	):
		target = r.gamepad.aim
	if fresh:
		glance = Vector2.ZERO
	elif dt > .0:
		glance = glance.lerp(target, 1. - exp(-dt * (8.8 if target == Vector2.ZERO else 12.5)))
		if glance.length_squared() < .0000001:
			glance = Vector2.ZERO
	var angle = 1.71 * glance.x
	var d = Vector3(sin(course + angle), .0, -cos(course + angle))
	var follow = Vector3(sin(boom + angle), .0, -cos(boom + angle))
	var across = Vector3(-d.z, .0, d.x)
	var centre = Vector3(q.x, 0., q.y)
	var head = lerpf(.0, .245, speed) * load
	var a = clampf(full - speed, -.15, .15)
	var turn_ease = absf(load)
	var deck = clampf(up - elevation, -.15, .21)
	var press = 0. if v else clampf(accel.brake, .0, 1.)
	var rise = (3.06 if v else 1.97) + .119 * turn_ease - .084 * speed
	rise += glance.y * ((2.15 if v else 1.62) if glance.y > .0 else (.99 if v else .72))
	r.cam.position = centre - follow * distance + Vector3.UP * (rise + elevation + .034 * press) - across * head
	var drift = (2.238 if v else .784) + .045 * speed + .034 * turn_ease
	var look = (2.7 if v else 3.11) + .36 * speed
	var height = drift + elevation * .933 + .39 * deck - .037 * kick + .024 * press
	height -= glance.y * (.73 if v else .45)
	var offset = across * load * (.243 if v else .355)
	r.cam.look_at(centre + d * look + offset + Vector3.UP * height)
	var fov = 54.8 + 4.86 * speed if v else 54.1 + 7.46 * speed
	r.cam.fov = fov + 2.64 * a + .67 * turn_ease + .28 * kick
	roll_out = roll + .0023 * kick * sin(52. * (r.clock - r.landing.z))
	r.cam.rotate_object_local(Vector3.BACK, roll_out)
