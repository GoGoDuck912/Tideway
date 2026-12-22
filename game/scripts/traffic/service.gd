extends RefCounted
## Curves pre-timed in harbour metres. The double-ender departs the berth
## on its original axis. A negative velocity sends the wake to the other end.
var LINES = 7
const SHOULDER = 805.
const RANGE = 858.
var lengths: Array[PackedFloat32Array] = []
var paths: Array[PackedVector4Array] = []
var craft = []
var manifest = []
var active = false
var p = PackedVector2Array()
var axes = PackedVector2Array()
var speed = PackedFloat32Array()
var station = PackedFloat64Array()
var boxes = PackedVector2Array()
var all_bows = []
var trim = []
var shoulder
var r
var mooring = Vector2()
var turns = PackedFloat32Array()
var capacity = 0
var covered = 0
const FLEET = ["first", "day", "express", "river", "first", "taxi", "sloop", "run", "tender"]
const LENGTH = [12.81, 10.76, 16.26, 13.24, 12.83, 4.62, 5.74, 6.76, 4.62]
const BEAM = [5.03, 3.13, 4.42, 3.62, 4.954, 1.761, 1.645, 2.006, 1.53]
const FIT = [1., 1., 1., 1., 1., 1., .778, .644, 1.]
const MODELS = [
	"Friend100",
	"Flybridge96",
	"Express78",
	"river347",
	"Friend100",
	"kite424.bin",
	"lark425.bin",
	"Flybridge96",
	"stern424.bin"
]
const ENERGY = [.94, .891, 1.036, .939, .935, .784, .37, .713, .78]
var elapsed = 0.
var entered = false


func body(i):
	return {
		"model": MODELS[i],
		"name": ["", "FRIENDSHIP", "Jetstream", "FRANCES BODKIN", "FRIENDSHIP", "ORCA", "", "", "NELL"][i],
		"type": FLEET[i],
		"hl": LENGTH[i],
		"hb": BEAM[i],
		"heel": -.089 if i == 6 else 0.,
		"scale": FIT[i],
		"speed": 0.,
		"energy": ENERGY[i]
	}


func install(host, shipping):
	r = host
	shoulder = r.film_traffic.wakelets
	var f = FileAccess.open(r.asset_path("service522.bin"), FileAccess.READ)
	manifest = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("service522.json")))
	assert(manifest.size() == 7)
	manifest.append_array(
		JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("district.json")))
	)
	LINES = manifest.size()
	assert(LINES + 11 <= r.vessel_contacts.COUNT)
	p.resize(LINES)
	axes.resize(LINES)
	speed.resize(LINES)
	turns.resize(LINES)
	station.resize(LINES)
	boxes.resize(LINES)
	var names = []
	for info in manifest:
		if craft.size() == 7:
			assert(f.get_position() == f.get_length())
			f = FileAccess.open(r.asset_path("district.bin"), FileAccess.READ)
		var track = f.get_buffer(int(info.sample_count) * 16).to_vector4_array()
		paths.append(track)
		var running = PackedFloat32Array([0.])
		var distance = .0
		for j in track.size():
			var a = track[j]
			var b = track[(j + 1) % track.size()]
			distance += Vector2(b.x - a.x, b.y - a.y).length()
			running.append(distance)
		lengths.append(running)
		var inst = r.film_traffic.visual(r, info)
		craft.append(inst)
		names.append(info.type)
		boxes[craft.size() - 1] = Vector2(info.hb + .947, info.hl + .983)
	assert(f.get_position() == f.get_length())
	# Independent of the staging pool. A film cut never re-times free traffic.
	all_bows.append_array(shipping.hulls)
	all_bows.append(r.tour_friendship)
	all_bows.append_array(r.vessels)
	all_bows.append_array(craft)
	for i in all_bows.size():
		var info = body(i) if i < 9 else manifest[i - 9].duplicate()
		var node = all_bows[i]
		shoulder.attach(r, node, info)
		var w = node.get_node("Shoulders")
		w.hide()
		trim.append([node, info, w, -10.])
	mooring = Vector2(r.train_service.ships[2].position.x, r.train_service.ships[2].position.z)
	r.waterfront.heat = null
	r.waterfront.chart = null


func travelled(i: int, u: float) -> float:
	var n = paths[i].size()
	var v = lengths[i]
	var j = floori(u)
	var k = posmod(j, n)
	return floorf(u / n) * v[n] + lerpf(v[k], v[k + 1], u - j)


func sample(i: int, u: float) -> Vector4:
	var track = paths[i]
	var n = track.size()
	var at = floori(u)
	var k = posmod(at, n)
	var step = u - at
	var q = track[k]
	var next = track[(k + 1) % n]
	var out = q.lerp(next, step)
	if absf(q.z - next.z) > 3.14:
		out.z = lerp_angle(q.z, next.z, step)
	return out


func at(i: int, t: float):
	return sample(i, t * paths[i].size() / manifest[i].period)


# Waves are on the same moving transforms as the skin, not screen decals.
func lip(i: int, seconds: float, vel: float, dist2: float):
	var entry = trim[i]
	var live = vel > .82 and dist2 < SHOULDER * SHOULDER and active
	var grip = entry[2]
	if live != grip.visible:
		grip.visible = live
	if live:
		if absf(entry[3] - vel) > .042:
			entry[1].speed = vel
			shoulder.take(entry[0], entry[1])
			entry[3] = vel
		shoulder.step(entry[0], seconds)


func deploy(t: float, enabled: bool, focus: Vector2):
	enabled = enabled and not r.film_camera and not r.quay_traffic
	if enabled != active or not entered:
		active = enabled
		entered = true
		for obj in craft:
			obj.visible = active
		if not active:
			for entry in trim:
				entry[2].hide()
		if not r.film_camera:
			r.train_service.ships[2].visible = not active
	if not enabled:
		return
	r.train_service.ships[2].hide()
	# Interior passengers, glass and flags share a clock across all instances.
	if absf(elapsed - t) > .017:
		elapsed = t
		for material in r.film_traffic.silks:
			material.set_shader_parameter("seconds", t)
	for i in LINES:
		var m = manifest[i]
		var tick_rate = paths[i].size() / m.period
		station[i] = t * tick_rate
		var arm = sample(i, station[i])
		p[i] = Vector2(arm.x, arm.y)
		var back = arm.w < -.0001
		var angle = arm.z + (PI if back else .0)
		axes[i] = Vector2(sin(angle), cos(angle))
		speed[i] = absf(arm.w)
		var boat = craft[i]
		var range2 = p[i].distance_squared_to(focus)
		var far = range2 > 2350. * 2350.
		if far:
			if boat.visible:
				boat.hide()
			continue
		if not boat.visible:
			boat.show()
		var phi = t * (1.516 - .017 * m.hl) + i * 3.84
		var roll = (.0096 + .0123 * absf(m.heel)) * sin(phi * 1.33 + .087)
		var tilt = .0053 * cos(phi * .94 - .671) + .0022 * cos(phi * 2.76)
		var lift = (.019 + .026 * sqrt(9.4 / m.hl)) * (sin(phi) + .29 * sin(1.71 * phi + .56))
		if m.type == "manly":
			tilt *= .469
			roll *= .397
			# Both ends share the same hull, orientation and materials. Reverse
			# only the spray patch, so the ferry never spins round under the wharf.
			trim[9 + i][2].rotation.y = PI if back else .0
		if absf(m.heel) > .001:
			var windload = axes[i].cross(r.winddir)
			roll -= absf(m.heel) * tanh(5.1 * windload)
		var turn = angle_difference(
			sample(i, station[i] - .27 * tick_rate).z, sample(i, station[i] + .27 * tick_rate).z
		)
		turns[i] = turn
		roll += clampf(turn * speed[i] * .142, -.058, .058)
		boat.position = Vector3(arm.x, lift, arm.y)
		boat.rotation = Vector3(tilt, arm.z, roll)
		lip(9 + i, t, speed[i], range2)


func meets(q: Vector2) -> bool:
	if not active:
		return false
	for i in LINES:
		var d = q - p[i]
		if d.length_squared() > 1390.:
			continue
		if absf(d.dot(axes[i])) < boxes[i].y and absf(d.cross(axes[i])) < boxes[i].x:
			return true
	return false


func clear_drifter():
	# A slowly drifting player is pushed against the near side of a moving
	# boat, without getting stuck inside or repeatedly scoring contacts.
	if not active or r.film_camera:
		return
	for i in LINES:
		var d = r.pos - p[i]
		if d.length_squared() > 1390.:
			continue
		var wd = boxes[i].x
		var ln = boxes[i].y
		var axis = axes[i]
		var x = axis.cross(d)
		var z = axis.dot(d)
		if absf(x) >= wd or absf(z) >= ln:
			continue
		var normal = Vector2(-axis.y, axis.x)
		var side = 1. if x >= 0. else -1.
		var reach = 1. if z >= 0. else -1.
		var ahead = p[i] + axis * reach * (ln + .244) + normal * (x + side * .285)
		var rail = p[i] + axis * z + normal * side * (wd + .253)
		var priority = ln - absf(z) < wd - absf(x)
		for next in [ahead, rail] if priority else [rail, ahead]:
			if r.safe(next) and not r.near_hull(next):
				r.pos = next
				r.speed *= .55
				if r.delay <= 0.:
					r.count += 1
					r.say("Boat contact    /    Turn away")
				break


func mark(fleet, focus: Vector2, num: int) -> int:
	var flags = 0
	if not active:
		return num
	for i in LINES:
		var distance2 = focus.distance_squared_to(p[i])
		if distance2 >= RANGE * RANGE or speed[i] < .28:
			continue
		if num >= fleet.N:
			capacity += 1
			continue
		var h = manifest[i]
		var ttl = minf(25., h.hl * 1.25 / maxf(.37, speed[i]) + (17.83 if h.type in ["river", "manly"] else 12.32))
		var side = p[i]
		var lo = side
		var hi = side
		var prev = side
		var arc = .0
		var factor = ttl * paths[i].size() / h.period
		for j in fleet.COUNT:
			var u = float(j) / float(fleet.COUNT - 1)
			var t = station[i] - factor * (.61 * u + .39 * u * u)
			var a = sample(i, t)
			var q = Vector2(a.x, a.y)
			arc += prev.distance_to(q)
			prev = q
			lo = lo.min(q)
			hi = hi.max(q)
			fleet.marks[num * fleet.COUNT + j] = Vector4(
				q.x, q.y, arc, -axes[i].x if j == 0 else (-axes[i].y if j == 1 else 0.)
			)
		if arc < maxf(.34, h.hl * .093):
			continue
		# Distance at release, in travelled metres, gives the old prop wash
		# a fixed frame in the harbour even as the hull accelerates away.
		fleet.marks[num * fleet.COUNT + 2].w = travelled(i, station[i])
		var margin = maxf(h.hl * 1.33, h.hb * 3.5 + .417 * arc + 5.)
		fleet.gates[num] = Vector4(lo.x - margin, lo.y - margin, hi.x + margin, hi.y + margin)
		if focus.distance_squared_to(focus.clamp(lo, hi)) < (124. + margin) ** 2:
			flags |= (1 << num)
		var gain = (1. - smoothstep(648., RANGE, sqrt(distance2))) * smoothstep(.31, 5.13, speed[i]) * h.energy
		fleet.params[num] = Vector4(h.hl, h.hb, arc, gain)
		fleet.hull_shapes[num] = Vector4(
			float(h.type == "river"), float(absf(h.heel) > .001), float(h.type == "manly"), speed[i]
		)
		num += 1
	covered = maxi(covered, num)
	return num | (flags << 8)
