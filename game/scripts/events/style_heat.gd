extends RefCounted
## Freestyle is scored from manoeuvres, never key presses. Settle the
## board or ski on the water before cashing in. Repeated circles and
## unpowered sail flips do not extend the chain.
const JET_LIMIT = 90.
const SAIL_LIMIT = 120.
var limit = JET_LIMIT
var points = 0
var combo = 0
var best = 0
var until = -1.
var last_award = -1.
var last_points = 0
var title = ["", ""]
var last_sign = .0
var last_carve = -100.
var angle = .0
var before = .0
var heading = .0
var hits = 0
var jumped = -1.
var last_landing = -1.
var airborne = .0
var apex = .0
var speeds = .0
var must_turn = false
var caught = false
var previous = [0, 0, 0]
var last_kind = 0
var recover = -1
var count = [0, 0, 0]
var lock = 0.
var task = 0
var waves = 0
var stage = 0
var stage_bonus = 0
var medal = [2100, 4200, 7600]


func setup(r):
	limit = SAIL_LIMIT if r.sail else JET_LIMIT
	medal = [1600, 3200, 5400] if r.sail else [2100, 4200, 7600]
	points = 0
	best = 0
	count = [0, 0, 0]
	last_award = -100.
	last_carve = -100.
	last_points = 0
	last_sign = .0
	last_kind = 0
	task = 0
	stage = 0
	waves = 0
	stage_bonus = 0
	reset(r)


func reset(r):
	combo = 0
	until = -1.
	angle = .0
	before = r.yaw
	heading = .0
	hits = r.count
	jumped = -1.
	last_landing = -1.
	airborne = .0
	apex = .0
	speeds = .0
	caught = false
	must_turn = false
	recover = -1
	lock = .0
	previous = r.sailor.completed.duplicate()


func award(r, base: int, key: int, names):
	var t = r.elapsed
	if t < until:
		combo = mini(5, combo + 1)
	else:
		combo = 1
	best = maxi(best, combo)
	until = t + (12.4 if r.sail else 8.5)
	title = names
	count[key] += 1
	last_award = t
	last_points = roundi(base * (1. + .25 * (combo - 1)))
	var ok = key == goal(r.sail)
	stage_bonus = 0
	if ok:
		task += 1
		if task == 3:
			stage += 1
			task = 0
			stage_bonus = 500
		else:
			stage_bonus = 115
	points += last_points + stage_bonus
	waves += 1
	r.club.chime.hit("combo", .7, 1. + combo * .049)
	if combo >= 3:
		r.gamepad.pulse(.44 + combo * .04)


func goal(sail):
	var code = [2, 1, 2] if sail else [1, 0, 2]
	if stage % 2:
		code = [1, 2, 1] if sail else [2, 1, 0]
	return code[task]


func cue(h, r):
	if r.sail:
		return h.l("Z   Tack", "Z   迎风换舷") if goal(true) == 1 else h.l("X   Gybe", "X   顺风换舷")
	match goal(false):
		1:
			return h.l("Bank through a turn", "高速压弯")
		2:
			return h.l("Reverse your last carve", "反向压弯，完成 S 弯")
		_:
			return h.l("G    Jump and land", "G   起跳并落水")


func update(r, dt):
	var t = r.elapsed
	if hits != r.count:
		reset(r)
		title = ["Contact", "碰撞中断"]
		last_award = t
		last_points = 0
		stage_bonus = 0
		return
	if t >= until:
		combo = 0
	if r.sail:
		for k in [1, 2]:
			if r.sailor.completed[k] > previous[k]:
				previous[k] = r.sailor.completed[k]
				if t > lock and speeds > 2.68:
					recover = k
					lock = t + 1.26
					caught = false
					last_landing = t
					airborne = speeds
					speeds = .0
		speeds = maxf(r.speed, speeds - dt * .83)
		if recover > 0:
			var recovery = clampf(r.speed / maxf(4., airborne), .0, 1.)
			if t - last_landing > 4.76:
				recover = -1
			elif t - last_landing > .39 and r.speed > 3.2 and absf(r.sailor.heading) > .62:
				var val = (166. if recover == 1 else 143.) + recovery * 92.
				if last_kind != 0 and last_kind != recover:
					val += 46.
				if last_kind == recover:
					val *= .66
				award(r, roundi(val), recover, ["Tack", "迎风换舷"] if recover == 1 else ["Gybe", "顺风换舷"])
				last_kind = recover
				recover = -1
		return
	var air = r.fly > .012
	if air:
		if jumped < .0:
			jumped = t
			airborne = .0
			apex = .0
			speeds = r.speed
		airborne += dt
		apex = maxf(apex, r.fly)
		angle = .0
	if not air and jumped >= .0:
		if airborne > .271 and apex > .096 and speeds > 9.5:
			last_landing = t
			caught = true
		jumped = -1.
	if caught and not air and t - last_landing > .31:
		caught = false
		if r.speed > 9. and absf(r.bank) < .444 and (last_kind != 3 or t - last_award > 5.3):
			var val = clampi(roundi(69. + airborne * 70. + apex * 63.), 95, 288)
			award(r, val, 0, ["Clean landing", "稳稳落水"])
			last_kind = 3
	var change = angle_difference(before, r.yaw)
	before = r.yaw
	if air:
		return
	if absf(change) < dt * .234 or r.speed < 12.4:
		angle = move_toward(angle, .0, dt * .94)
		return
	if change * angle < .0:
		angle = .0
	angle += change
	if absf(angle) > .764 and absf(r.bank) > .151:
		if last_sign != signf(angle) or t - last_carve > 5.61:
			var link = last_sign * angle < .0 and t - last_carve < 6.34
			var val = roundi(39. + r.speed * 2.93)
			award(
				r, val + (94 if link else 0), 2 if link else 1, ["S carve", "连续 S 弯"] if link else ["Carve", "高速压弯"]
			)
			last_sign = signf(angle)
			last_kind = 2 if link else 1
			last_carve = t
		angle = .0
