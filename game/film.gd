extends "res://harbour.gd"
## The camera negative. The heading of the hull and tilt of the rider are
## computed by the game. Camera splines use the same metre coordinates.
var reel = {}
var reel_time = .0
var stage_actor = false
var stage_craft
var stage_hit = false
var stage_action = false
var stage_position = Vector3.ZERO
var stage_target = Vector3.ZERO
var stage_heading = .0
var light_set = {}
var light_root = ""
var stage_gui = false
var film_controls = []
var optical_focus = 100.
var film_light: OmniLight3D
var prev_speed = .0
var previous_yaw = .0
var realtime_film = false
var rig_step = 1. / 176.
var shot_ready = false


func read_sky(id):
	if not light_set.has(id):
		if id == "cotton":
			light_set[id] = load_texture("cotton345.hdr")
		elif id == "bay":
			light_set[id] = load_texture("bay344.hdr")
		elif light_root != "":
			var img = Image.load_from_file(light_root + "/" + id + "_4k.hdr")
			img.generate_mipmaps()
			light_set[id] = ImageTexture.create_from_image(img)
		elif FileAccess.file_exists(asset_path(id + "410.hdr")):
			light_set[id] = load_texture(id + "410.hdr")
		else:
			light_set[id] = load_texture("cotton345.hdr")
	return light_set[id]


func set_sky(id, over = 1., direct = 1., solar = []):
	sky_lighting.active = false
	sky_lighting.choice = id
	sky_lighting.config = sky_lighting.recipes[id].duplicate()
	if solar.size() >= 2:
		sky_lighting.config[0] = solar[0]
		sky_lighting.config[1] = solar[1]
	sky_lighting.gain = over
	sky_lighting.power = direct
	sky_lighting.map = read_sky(id)
	skies[0] = sky_lighting.map
	tailoring.sunlight = -1
	rider_cockpit.sky = -1
	lighting(false)


func sample_curve(s, data):
	# Piecewise Hermite in scene time. Endpoint velocities stay non-zero
	# for an uninterrupted cut. A two-key dolly has exactly constant speed.
	if data.size() < 2:
		return data[0]
	var at = 0
	while at + 2 < data.size() and s > data[at + 1][0]:
		at += 1
	var a = data[at]
	var b = data[at + 1]
	var p = data[maxi(0, at - 1)]
	var q = data[mini(data.size() - 1, at + 2)]
	var key_span = b[0] - a[0]
	var u = clampf((s - a[0]) / key_span, 0., 1.)
	var t = u * u
	var a1 = 1. - t * (3. - 2. * u)
	var b1 = (u - 2. * t + u * t) * key_span / (b[0] - p[0])
	var c1 = (u * t - t) * key_span / (q[0] - a[0])
	var result = [s]
	for i in range(1, a.size()):
		result.append(b[i] + a1 * (a[i] - b[i]) + b1 * (b[i] - p[i]) + c1 * (q[i] - a[i]))
	return result


func begin_shot(sh):
	reel = sh
	pilot_shot = sh.get("lens", "") == "pilot"
	if film_light != null:
		film_light.hide()
	if sh.get("bounce", .0) > .0:
		if film_light == null:
			film_light = OmniLight3D.new()
			film_light.name = "Bounce"
			film_light.omni_range = 4.65
			film_light.shadow_enabled = false
			add_child(film_light)
		film_light.show()
		film_light.light_color = Color(sh.get("gel", "FFEBDB"))
		film_light.light_energy = sh.bounce
		film_light.light_specular = sh.get("spec", .0)
		film_light.light_size = sh.get("soft", .0)
	stage_actor = sh.get("actor", "") != ""
	start_ride(sh.get("actor", "") == "sail")
	stage_craft = board if sail else jet
	stage_position = Vector3.ZERO
	stage_target = Vector3.ZERO
	racing = stage_actor
	free = true
	shot_ready = true
	photo = true
	ui.visible = false
	tour_overlay.hide()
	film_speed_limit = clampf(sh.get("governor", 27.77), 1., 27.77)
	speed = sh.get("speed", .0)
	var start = sh.get("at", [sh["path"][0][1], sh["path"][0][3]])
	pos = Vector2(start[0], start[1])
	yaw = sh.get("yaw", 0.)
	stage_heading = yaw
	previous_yaw = yaw
	bank = .0
	wind = sh.get("wind", 1.)
	trim = sh.get("trim", .68)
	hull_pitch = .0
	hull_roll = .0
	compression = .0
	spring_velocity = .0
	fly = .0
	vy = .0
	landing = Vector4(.0, .0, -100., .0)
	splash = .0
	last_wave = .0
	prev_speed = speed
	reel_time = -sh.get("lead", .0)
	clock = sh.get("time", 38.632) + reel_time
	passage_offset = .0
	elapsed = 0.
	stage_hit = false
	stage_action = false
	count = 0
	recorded_controls = Vector3.ZERO
	film_controls = sh.get("controls", [])
	tack_clock = -1.
	sailor.active = false
	sailor.command = 0
	rider_outfit = int(sh.get("style", 0))
	glance = Vector2.ZERO
	rest_eyes()
	mode = 1 if sh.get("lens", "") == "helmet" else 0
	stage_gui = bool(sh.get("hud", false))
	reset_motion()
	jet_dynamics.clear()
	records.clear()
	spray_system.clear_trail()
	animate_passage(clock)
	maritime(.0)
	set_sky(sh.get("sky", "cotton"), sh.get("gain", 1.), sh.get("power", 1.), sh.get("solar", []))
	cam.set_perspective(55., .07, 18100.)
	view()
	ui.visible = stage_gui


func screen_time(s):
	# Cross-fade between two real-time rates without moving backwards.
	var a = reel.get("rate", 1.)
	var b = reel.get("tailrate", a)
	return s * (a + .5 * (b - a) * s / reel.duration)


func render_shot(s):
	var target = screen_time(s)
	var left = target - reel_time
	var frac = clampf(s / reel.duration, .0, 1.)
	var lens_curve = sample_curve(frac, reel["path"])
	var eye = Vector3(lens_curve[1], lens_curve[2], lens_curve[3])
	var aim = Vector3(lens_curve[4], lens_curve[5], lens_curve[6])
	var vf = lens_curve[7]
	var roll = deg_to_rad(lens_curve[8])
	var lens = reel.get("lens", "world")
	if stage_actor:
		if left < -.00001:
			push_error("Non-monotonic cut " + str(reel.id))
		var preroll = realtime_film and left > .189
		var playback_step = 1. / 43. if preroll else rig_step
		var ticks = clampi(ceili(left / playback_step - .000042), 1, 4500)
		var dt = left / ticks
		if left <= 1.e-7:
			ticks = 0
		for tick in ticks:
			var now = reel_time + dt * .5
			if film_controls.is_empty():
				recorded_controls = Vector3(.0 if sail else 1., .0, .0)
			else:
				var steer = sample_curve(now, film_controls)
				recorded_controls = (
					Vector3(
						clampf(steer[1], .0, 1.) if (not sail and not reel.get("reverse", false)) else steer[1],
						steer[2],
						steer[3]
					)
					. clamp(Vector3(-1., -1., 0.), Vector3.ONE)
				)
			if not stage_hit and now >= reel.get("jump", 1000000.):
				stage_hit = true
				if fly < .028 or reel.has("kick"):
					vy = reel.get("kick", 4.7)
					if fly > 0.:
						altitude = wave(pos) + fly
			if not stage_action and now >= reel.get("order", 1.e7):
				sailor.order(self, int(reel.get("manoeuvre", 2)))
				stage_action = true
			advance(dt)
			reel_time += dt
			scan_eyes(dt)
			# Integrate controls, collisions and heave at each physics tick. On a
			# live screen, update off-screen geometry less often during pre-roll.
			var direct: Vector3
			if (
				not realtime_film
				or tick == ticks - 1
				or (preroll and tick % 4 == 0)
				or (not preroll and tick % 4 == 3)
			):
				view()
				direct = stage_craft.global_position
			else:
				if sail:
					sailor.advance(self)
				var waterline_offset = (
					(-.033 + .048 * smoothstep(1., 11., speed)) if sail else (-.078 - compression * .49)
				)
				direct = point(pos, wave(pos) + fly + waterline_offset)
			var gain = 1. - exp(-dt * reel.get("stability", 9.731))
			if stage_position == Vector3.ZERO:
				stage_position = direct
			stage_position = Vector3(direct.x, lerpf(stage_position.y, direct.y, gain), direct.z)
			stage_heading = lerp_angle(stage_heading, yaw, 1. - exp(-dt * reel.get("chase", 6.86)))
		var base = stage_craft.global_position
		var waterline = stage_position.lerp(base, reel.get("heave", .23))
		var level = Basis(Vector3.UP, -yaw)
		if film_light != null and film_light.visible:
			var source = reel.get("card", [1.64, .917, -1.49])
			film_light.position = (
				sports[int(sail)].parts.Head.global_position + level * Vector3(source[0], source[1], source[2])
			)
		var mount = level.slerp(stage_craft.global_basis, reel.get("attach", .14))
		var offset = Basis(Vector3.UP, -lerp_angle(stage_heading, yaw, reel.get("heading", 1.)))
		var boom = offset.slerp(stage_craft.global_basis, reel.get("roll", .03))
		if lens == "trail":
			eye = waterline + boom * eye
			aim = waterline.lerp(base, reel.get("aim_hull", .36)) + mount * aim
		elif lens == "rail":
			aim = waterline + mount * aim
		elif lens == "pilot":
			var actor = sports[int(sail)]
			var skull = actor.parts.Head.global_transform
			var centre = skull * Vector3(.0, .021, -.015)
			var pivot = level.slerp(skull.basis.orthonormalized(), reel.get("follow", .68))
			eye = centre + pivot * eye
			aim = centre + pivot * aim
		elif lens == "helmet":
			eye = cam.position
			aim = eye + cam.basis * aim
			cam.attributes = null
		elif lens == "kite":
			# An aerial chase camera looks behind the craft rather than down its
			# instantaneous heading. Hold the silver trail in frame at a reversal.
			eye = waterline + eye
			aim = waterline.lerp(base, .33) + aim
		elif lens == "bank":
			eye = waterline + eye
			aim = waterline.lerp(base, .33) + aim
		elif lens == "orbit":
			var ray = Vector3(sin(eye.x) * cos(eye.y), sin(eye.y), cos(eye.x) * cos(eye.y))
			aim = waterline.lerp(base, reel.get("aim_hull", .38)) + mount * aim
			eye = aim + boom * ray * eye.z
		elif lens == "fleeting":
			var fixed = Vector3(reel.anchor[0], reel.anchor[1], reel.anchor[2])
			var subject = waterline + mount * aim
			aim = subject.lerp(fixed, reel.get("blend", .04))
	else:
		# No rider is placed underneath the remote drone. Keep the water's fine
		# adaptive grid centered on the lens and let traffic follow the shot clock.
		if reel.has("anchor"):
			var origin = Vector3(reel.anchor[0], reel.anchor[1], reel.anchor[2])
			eye += origin
			aim += origin
		reel_time = target
		clock = reel.get("time", 38.632) + reel_time
		pos = Vector2(eye.x, eye.z)
		yaw = atan2(aim.x - eye.x, eye.z - aim.z)
		speed = .0
		animate_passage(clock)
		maritime(.0)
		var fclock = clock * .037 - .6
		ferry = Vector2(45 + 211 * sin(fclock), -369 + 42 * cos(fclock))
		fh = Vector2(211 * cos(fclock), -42 * sin(fclock)).normalized()
		view()
		jet.hide()
		board.hide()
	var lift = reel.get("floor", .39)
	if eye.y < lift:
		eye.y = lift
	var wobble = reel.get("noise", .0)
	if wobble > .0:
		var rate = clock * 6.04
		eye += (
			Vector3(
				.63 * sin(rate + .29) + .272 * sin(rate * 2.47),
				.84 * cos(.814 * rate) + .392 * cos(1.419 * rate),
				.221 * sin(rate * .49)
			)
			* wobble
		)
		roll += wobble * .133 * sin(rate * .701)
	stage_target = aim
	optical_focus = reel.get("focus", eye.distance_to(aim))
	if pilot_shot:
		var head_frame = sports[int(sail)].parts.Head.global_transform
		var eye_side = 1. if (head_frame.affine_inverse() * eye).x >= .0 else -1.
		var eye_anchor = head_frame * Vector3(.03127 * eye_side, .03624, -.0921)
		optical_focus = maxf(.17, (eye_anchor - eye).dot((aim - eye).normalized()))
	if reel.has("pull"):
		optical_focus = sample_curve(frac, reel.pull)[1]
	cam.position = eye
	cam.look_at(aim, Vector3.UP)
	cam.rotate_object_local(Vector3.BACK, roll)
	var near_plane = reel.get(
		"near",
		.017 if stage_actor and eye.distance_to(stage_craft.position) < 2.35 else (.37 if eye.y > 25. else .073)
	)
	cam.set_perspective(vf, near_plane, 18100.)
	var invert = Vector3(1., -1., 1.)
	reflected.position = eye * invert
	reflected.look_at(aim * invert, -cam.basis.y * invert)
	reflected.set_perspective(vf, .20, 9700.)
	crop_mirror()
	if not stage_actor:
		water.set_shader_parameter("throttle", 0.)
	if reel.has("density"):
		env.fog_density *= reel.density
	if reel.has("sat"):
		env.adjustment_saturation *= reel.sat
	if reel.has("fill"):
		env.ambient_light_energy = sky_lighting.config[4] * reel.fill
	if reel.has("contrast"):
		env.adjustment_contrast = reel.contrast
	if reel.has("shadows"):
		sun.directional_shadow_max_distance = reel.shadows
