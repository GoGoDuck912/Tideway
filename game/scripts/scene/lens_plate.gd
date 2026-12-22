extends CanvasLayer
## The image is exposed before the instrument layer. Drops are born only at
## contacts, in a loaded turn or in rain. They can drift, coalesce and drain.
var sheet = ColorRect.new()
var glass = Control.new()
var stock = ShaderMaterial.new()
var salt = ShaderMaterial.new()
var mounted = false
var optics = true
var dry = false
var stamp = -1.e7
var previous_pos = Vector2.ZERO
var forward = Vector3.ZERO
var roll = .0
var motion = Vector4.ZERO
var drops = []
var rng = RandomNumberGenerator.new()
var wet_clock = .0
var count = 0
var lifetime = -99.
var mode = -1
var rigged = false
var kick_stamp = -100.
var last_visible = 0
var coverage = .0
var last_fire = -12.
var serial = 0
const UNIT = [Vector2(.0, .0), Vector2(1., .0), Vector2(1., 1.), Vector2(.0, 1.)]
const CAP = 48


func install(r):
	r.add_child(self)
	name = "CameraGlass"
	layer = 0
	stock.shader = preload("res://shaders/motion_blur.gdshader")
	salt.shader = preload("res://shaders/lens_droplets.gdshader")
	glass.material = salt
	sheet.material = stock
	for node in [sheet, glass]:
		add_child(node)
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.draw.connect(paint)
	rng.seed = 1488433
	mounted = true
	hide()


func clean():
	drops.clear()
	wet_clock = 0.
	lifetime = -99.
	motion = Vector4.ZERO
	last_fire = -12.
	kick_stamp = -100.
	rng.seed = 1488433
	stamp = -1.e7
	serial = 0
	if mounted:
		glass.queue_redraw()


func allowed(r):
	return not (r.flight or r.ferry_tour or r.film_camera or r.close_camera)


func _process(_dt):
	if visible and not allowed(get_parent()):
		hide()


func bead(c: Vector2, side: float, force: float, shower: bool, small: bool = false):
	if drops.size() >= CAP:
		drops.pop_front()
	var seed = rng.randf()
	var fine = rng.randf()
	var size = lerpf(4.8, 23.6, pow(fine, 2.34)) * (.63 + .76 * force)
	var opacity = rng.randf_range(.59, .96) * (.61 + .57 * force)
	var dir = Vector2(-side * rng.randf_range(.09, .276), rng.randf_range(-.112, -.025))
	if small:
		size *= .369
		opacity *= .918
	if shower:
		dir = Vector2(rng.randf_range(-.025, .025), .159)
	var life = clampf(.566 + force * .34 + rng.randf_range(.08, .812) + fine * .62, .51, 2.63)
	var aspect = rng.randf_range(.825, 1.304)
	if shower:
		life *= 1.35
		aspect *= 1.34
		opacity *= .69
	var neck = Vector2(c.x - .5, c.y - .534)
	if neck.length() < .137:
		opacity *= .341
	for other in drops:
		if ((other[0] - c) * Vector2(1.68, 1.)).length_squared() < pow(minf(size, other[1]) * .00066, 2.):
			other[1] = minf(39., sqrt(other[1] * other[1] + size * size))
			other[2] = maxf(other[2], life + other[3] * .58)
			other[4] += dir * .362
			return
	drops.append([c, size, life, .0, dir, seed, opacity, aspect])
	count += 1


func scatter(side: float, force: float, number: int, shower: bool = false):
	var base = Vector2(
		rng.randf_range(.61, .982) if side > .0 else rng.randf_range(.018, .39), rng.randf_range(.363, .87)
	)
	if shower:
		base = Vector2(rng.randf(), rng.randf())
	for i in number:
		var dest = base + Vector2(rng.randfn(.0, .084), rng.randfn(.0, .128))
		if not shower and i % 4 == 0:
			dest = Vector2(.5 + side * rng.randf_range(.136, .492), rng.randf_range(.192, .924))
		dest = dest.clamp(Vector2(.008, .018), Vector2(.992, .982))
		bead(dest, side, force, shower)
		if rng.randf() < .386 and not shower:
			bead(dest + Vector2(.031, -.018) * rng.randf_range(.72, 1.63), side, force, false, true)


func drip(r, dt, watched):
	var airflow = clampf(absf(r.speed) * .035, .0, 1.)
	var kick = r.splash > 0. and r.landing.z > kick_stamp + .001 and r.clock - r.landing.z < .167
	var dirty = not drops.is_empty()
	if kick:
		var energy = clampf(r.landing.w, .11, 1.125)
		if energy > .29:
			for side in [-1., 1.]:
				scatter(side, energy * 1.01, roundi((10 if watched else 6) * energy))
		kick_stamp = r.landing.z
	var storm = r.rain.strength * (1. - r.rain.lee) * (.81 + .28 * r.rain.headwind)
	var current = clampf(absf(r.bank) * (6.64 if r.sail else 2.04), .0, 1.25)
	var event = smoothstep(.41, .96, current) * smoothstep(7., 17., absf(r.speed))
	var factor = event * (3.03 if watched else 1.274)
	if r.fly > .076:
		factor = .0
	wet_clock += dt * (factor + storm * 5.7)
	if wet_clock > 1. and r.clock - last_fire > .114:
		wet_clock -= 1.
		last_fire = r.clock
		if storm > .17 and rng.randf() < storm:
			scatter(-1. + randi_bit() * 2., .496, 3, true)
		elif event > .15:
			scatter(-signf(r.bank), .51 + .26 * event, 4 if watched else 2)
	for j in range(drops.size() - 1, -1, -1):
		var d = drops[j]
		d[3] += dt
		if d[3] >= d[2] or d[0].y > 1.076 or d[0].x < -.09 or d[0].x > 1.09:
			drops.remove_at(j)
			continue
		var runoff = smoothstep(.166, .879, d[3] / d[2])
		var centrifugal = Vector2((d[0].x - .5) * .137 * airflow, .031 + .0048 * d[1] - .05 * airflow)
		d[4] = d[4].lerp(centrifugal * (runoff + .11), 1. - exp(-dt * 7.88))
		d[0] += d[4] * dt
	if dirty or not drops.is_empty():
		glass.queue_redraw()


func randi_bit():
	return rng.randi_range(0, 1)


func tick(r):
	if not mounted or DisplayServer.get_name() == "headless":
		return
	var active = allowed(r) and optics
	if not active:
		if visible:
			hide()
			clean()
		return
	show()
	var camera = r.cam
	var aim = -camera.global_basis.z
	var current_roll = camera.rotation.z
	var s = r.clock
	var v = absf(r.speed)
	var dt = s - stamp
	var watched = r.mode == 1 and not r.orbit
	var enabled = not dry and not r.orbit and (watched or r.mode in [0, 4])
	var fresh = (
		dt > .231
		or dt < -.0001
		or previous_pos.distance_squared_to(r.pos) > 103.
		or mode != r.mode
		or rigged != r.sail
		or not is_equal_approx(aim.length_squared(), 1.)
	)
	if fresh:
		clean()
		dt = .0
	elif dt > .00001:
		var focal = 450. / maxf(.01, tan(deg_to_rad(camera.fov) * .5))
		var gyro = (forward - aim) * focal / (dt * 132.)
		var dx = gyro.dot(camera.global_basis.x)
		var dy = -gyro.dot(camera.global_basis.y)
		var spin = angle_difference(roll, current_roll) * 2.71 / dt
		var power = clampf((v - 1.) / 25., .0, 1.13)
		var target = Vector4(clampf(dx, -4., 4.), clampf(dy, -3., 3.), power, clampf(spin, -2., 2.))
		motion = motion.lerp(target, 1. - exp(-dt * 10.64))
	stamp = s
	previous_pos = r.pos
	forward = aim
	mode = r.mode
	rigged = r.sail
	roll = current_roll
	var dim = r.render_settings.tier == 0
	sheet.visible = not dim
	glass.visible = enabled
	var center = Vector2(.5, clampf(.5 + aim.y * .5 / maxf(.14, tan(deg_to_rad(camera.fov) * .5)), .16, .69))
	if not dim:
		stock.set_shader_parameter("principal", center)
		stock.set_shader_parameter("shutter", motion)
		var factor = .0 if r.orbit or r.mode == 2 else (.67 if watched else 1.)
		stock.set_shader_parameter("film", Vector4(s, factor, 1. if watched else 0., 1. if r.dusk else .0))
	if enabled:
		if dt > .00001:
			drip(r, dt, watched)
		var sun = r.sun.global_basis.z
		var unit = Vector2(camera.global_basis.x.dot(sun), -camera.global_basis.y.dot(sun))
		salt.set_shader_parameter("key", unit.normalized())
		var c = r.sun.light_color
		salt.set_shader_parameter("sun", Vector3(c.r, c.g, c.b))
	elif not drops.is_empty():
		clean()


func paint():
	var ratio = glass.size.y / 900.
	coverage = .0
	var uv = PackedVector2Array(UNIT)
	last_visible = 0
	for d in drops:
		var u = d[3] / d[2]
		var fade = smoothstep(.0, .065, d[3]) * (1. - smoothstep(.33, 1., u))
		if fade < .012:
			continue
		var size = d[1] * ratio * (.82 + .21 * smoothstep(.0, .13, u))
		var dim = Vector2(size, size * d[7])
		var p = d[0] * glass.size
		var c = Color(d[5], clampf(fade * d[6], 0., 1.), minf(1., d[1] / 31.), .67)
		var corners = PackedVector2Array([p - dim, p + dim * Vector2(1., -1.), p + dim, p + dim * Vector2(-1., 1.)])
		glass.draw_polygon(corners, PackedColorArray([c]), uv)
		coverage += PI * dim.x * dim.y * fade
		last_visible += 1
	coverage /= maxf(.01, glass.size.x * glass.size.y)
