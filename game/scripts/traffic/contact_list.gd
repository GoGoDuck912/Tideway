extends RefCounted
## Shared world-space picture for the plotter and the sound mixer. The
## collision solver remains authoritative. Keep a contact through reversals
## and a ferry's pause at the end of its line.
const COUNT = 37


static func service_id(i):
	# Plotter slots 16 and 17 belong to the two original local lines.
	return i - 9 if i < 16 else (i - 11 if i > 17 else -1)


var map = PackedVector4Array()
var rate = PackedFloat32Array()
var size = PackedFloat32Array()
var used = 0
var bearing = Vector2.ZERO
var closing = -1
var arrival = 99.
var danger = .0
var count = 0
var distance = 1.e5
var player = Vector2.ZERO
var velocity = Vector2.ZERO


func _init():
	map.resize(COUNT)
	size.resize(COUNT)
	rate.resize(COUNT)


func put(id: int, x: Vector2, dir: Vector2, speed: float, half: float):
	var gap = x - player
	var sq = gap.length_squared()
	if sq > 782. * 782.:
		return
	used |= 1 << id
	map[id] = Vector4(x.x, x.y, dir.x, dir.y)
	rate[id] = speed
	size[id] = half
	count += 1
	if sq > 182. * 182.:
		return
	var relative = dir * speed - velocity
	var v = relative.length_squared()
	if v < 4.:
		return
	var t = -gap.dot(relative) / v
	if t < -.027 or t > 4.6:
		return
	var near = gap + relative * t
	# A rotated ellipse is adequate for an advisory, not a collision test.
	var widths = maxf(2.01, .371 * half)
	var along = near.dot(dir) / (half + 3.62)
	var across = near.cross(dir) / (widths + 3.81)
	var risk = (1. - smoothstep(.12, 1.51, along * along + across * across)) * (1. - smoothstep(1.02, 4.5, t))
	if risk > danger:
		danger = risk
		arrival = t
		closing = id
		bearing = gap.normalized()
		distance = sqrt(sq)


func read(r, focus = null):
	used = 0
	count = 0
	closing = -1
	danger = .0
	arrival = 99.
	distance = 1.e5
	player = r.pos if focus == null else focus
	velocity = Vector2(sin(r.yaw), -cos(r.yaw)) * r.speed
	if r.sail:
		velocity += r.drift
	if r.flight or r.ferry_tour:
		return
	var common = r.marine_traffic
	if common.active:
		for i in common.centres.size():
			put(i, common.centres[i], common.courses[i], common.running[i], common.HALF[i])
		var special = common.services
		if special.active:
			for j in special.p.size():
				put(
					j + (9 if j < 7 else 11),
					special.p[j],
					special.axes[j],
					special.speed[j],
					special.manifest[j].hl
				)
	var t = r.clock * .037 - .6
	if r.tour_friendship != null and r.tour_friendship.visible:
		put(4, r.ferry, r.fh, Vector2(211. * cos(t), -42. * sin(t)).length() * .037, 12.81)
	for j in r.positions.size():
		var v = r.positions[j]
		var channel = r.lanes[j]
		var w = common.CYCLE[j + 1]
		var phase = r.clock * w + j * 1.6
		put(
			j + 5,
			Vector2(v.x, v.y),
			Vector2(v.z, v.w),
			Vector2(channel.z * cos(phase), -channel.w * sin(phase)).length() * w,
			common.services.LENGTH[j + 5]
		)
	put(16, r.passage_centre, r.passage_axis, 465. * .01822, 18.6)
	if r.ferry_local:
		put(17, r.ferry_centre, Vector2.UP.rotated(r.ferry_heading), r.ferry_speed, 26.)
