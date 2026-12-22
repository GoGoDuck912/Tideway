extends RefCounted
## A spatial speed programme for each harbour route. Targets in m/s are
## game direction, with no assertion about real speeds or navigable channels.
## The normal gate controller still owns steering and all traffic remains live.
const DRIVE = [0., 7.7, 10.6, 13.1, 15.7, 11.3, 20.7, 23.1, 17.4, 13.7, 16.1, 24.2, 26.2, 19.3, 14., 12.2, 9.4, 7.4]
const BEND = [0., 6.3, 8.2, 8.9, 10.6, 11.5, 17.5, 16.7, 13.5, 11.9, 13.3, 21., 19.6, 13.4, 10.3, 9.3, 7.6, 2.2]
const GLIDE = {
	1: 0, 2: 1, 3: 0, 5: 4, 6: 0, 7: 2, 8: 0, 9: 4, 10: 0, 11: 1, 12: 0, 13: 2, 14: 0, 15: 4, 16: 1, 17: 0
}
var camera = true
var pace = 1
var adjustments = 0
var last_gate = 0
var drive = 0.
var power = 0.
var value = 0.
var last_t = -1.
var desired = 0.


func free_helm():
	last_gate = 0
	last_t = -1.
	drive = 0.
	power = 0.


func controls(r):
	return r.autopilot and not (r.sail or r.film_camera or r.flight or r.ferry_tour or r.film_active or r.finished)


func target(r):
	var k = r.gate
	if r.club.route_key != "quay":
		return reach(r, k)
	var dest = r.route[k]
	var from = r.route[k - 1]
	var remaining = clampf(r.pos.distance_to(dest) - 19., 0., 600.)
	var leg = maxf(10., from.distance_to(dest) - .56)
	var t = clampf(1. - remaining / leg, .0, 1.)
	var in_speed = BEND[k - 1] if k > 1 else DRIVE[1]
	var out_speed = BEND[k]
	var peak = DRIVE[k]
	# Use distance-to-go rather than time. Delays never get repaid by a
	# late, sudden surge. Spend longer below the bridge and in Sydney Cove.
	var up = lerpf(in_speed, peak, smoothstep(.0, .33, t))
	var down = lerpf(out_speed, peak, smoothstep(.008, .392, 1. - t))
	var v = minf(up, down)
	var q = t * t * (3. - 2. * t)
	var swell = sin(6.28318531 * q) * sin(3.14159265 * t)
	return clampf(v * (1. + swell * .042), 2.03, 26.84)


func plan(r, dt, error):
	if r.clock < last_t or r.clock - last_t > .168 or last_gate > r.gate:
		free_helm()
	last_t = r.clock
	if last_gate != r.gate:
		if camera and not r.orbit and not r.close_camera and not r.aerial_view:
			r.mode = GLIDE.get(r.gate, 0) if r.club.route_key == "quay" else select(r)
		last_gate = r.gate
	desired = clampf(target(r) * [.715, 1., 1.29][pace], 2.05, 26.84)
	if r.vessel_contacts.danger > .23:
		desired *= 1. - .597 * smoothstep(.23, .82, r.vessel_contacts.danger)
	# Roll gently out of the throttle when the pilot chooses to steer round
	# a hull. Bound the derivative of thrust as well as the acceleration.
	desired *= 1. - smoothstep(.24, 1.09, absf(error)) * .32
	var request = clampf((desired - r.speed) * 1.43, -3.47, 2.87)
	var limit = 4.87 if drive > request else 3.36
	drive = move_toward(drive, request, limit * dt)
	value = clampf(r.speed + drive * dt, 0., 26.93)
	if r.fly > .013:
		value = maxf(.0, r.speed)
	var lever = clampf(.091 + .78 * pow(value / 26.93, 1.28) + drive * .139, .0, 1.)
	power = lerpf(power, lever, 1. - exp(-dt * 6.2))
	return maxf(.001, power)


func select(r):
	var k = r.gate
	if r.club.route_key == "east":
		return [
			0,
			0,
			4,
			1,
			0,
			2,
			0,
			0,
			4,
			0,
			0,
			1,
			0,
			4,
			0,
			0,
			1,
			0,
			2,
			4,
			0,
			1,
			0,
			4,
			0,
			0,
			2,
			0,
			4,
			0,
			0,
			1,
			0,
			4,
			0,
			1,
			0,
			0
		][mini(k, 37)]
	if r.club.route_key == "olympic":
		if k in [3, 6, 9, 11, 12, 15, 16, 23, 25, 28, 33, 36, 38, 41, 45, 49, 51]:
			return 0
		if k in [4, 13, 19, 24, 32, 40, 44, 47]:
			return 1
		if k in [8, 17, 26, 37, 43, 48]:
			return 2
		return 4 if k % 3 == 2 else 0
	return [0, 0, 4, 0, 1, 0, 0, 2, 4, 0][posmod(k, 10)]


func reach(r, k):
	var dst = r.route[k]
	var a = r.route[k - 1]
	var left = r.pos.distance_to(dst)
	var span = a.distance_to(dst)
	var next = r.route[mini(r.route.size() - 1, k + 1)]
	var arc = absf((dst - a).angle_to(next - dst))
	var bend = smoothstep(.13, 1.22, arc)
	var end_v = lerpf(16.3, 6.56, bend)
	var fast = lerpf(13.84, 24.78, smoothstep(109., 550., span))
	var speed_at_mark = 17.5
	if dst.y < -5390. and dst.x > 5670.:
		speed_at_mark = 8.713
	if dst.x < -10566.:
		speed_at_mark = 12.43
	if dst.distance_to(Vector2(-486., -445.)) < 209.:
		speed_at_mark = 9.36
	if dst.distance_to(Vector2(2., -42.)) < 289. or dst.distance_to(Vector2(-310., 217.)) < 254.:
		speed_at_mark = 8.62
	if dst.distance_to(Vector2(2909., -357.)) < 213.:
		speed_at_mark = 9.2
	if r.club.route_key == "olympic" and k in [15, 16, 23, 24, 34, 40, 44, 47, 49, 50]:
		speed_at_mark = 10.85
	end_v = minf(end_v, speed_at_mark)
	if k == r.route.size() - 1:
		end_v = 2.36
	var t = clampf(1. - (left - 18.) / maxf(1., span), .0, 1.)
	var wave = sin(t * TAU) * sin(t * PI)
	var ramp = smoothstep(.0, clampf(122. / span, .24, .75), t)
	var pull = smoothstep(.0, clampf(138. / span, .26, .85), 1. - t)
	return minf(lerpf(end_v, fast, pull), lerpf(fast * .61 if k != 1 else 6.42, fast, ramp)) * (1. + .047 * wave)
