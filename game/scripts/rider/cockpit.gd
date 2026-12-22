extends Node3D
## Instrument glass and a shared rear camera. A fresh rear image is
## requested only while a rider can actually see the mirror faces.
var lcd = SubViewport.new()
var panel = Control.new()
var rear = SubViewport.new()
var camera = Camera3D.new()
var face = ShaderMaterial.new()
var dash_strip: ShaderMaterial
var shift = 1370.
var goal = Vector2.ZERO
var course = false
var contact = 0.
var water = 0.
var silver: ShaderMaterial
var visor: ShaderMaterial
var faces: Dictionary
var custom: Font
var chart: Texture2D
var sky = -1
var stamp = -99.
var echo = -99.
var moving = 0.
var press = 0.
var brake = 0.
var angle = 0.
var grade = .0
var spot = Vector2.ZERO
var salt = Color("a6bdc4")
var ice = Color("81ffdf")
var flame = Color("ff7240")
var muted = Color("2a4653")
var white = Color("f7fffe")
var lit = false
var contacts = []


func setup(f):
	name = "Cockpit"
	f.jet.add_child(self)
	custom = f.custom
	chart = f.maptex
	dash_strip = f.tailoring.finish(19)
	silver = f.tailoring.finish(16)
	visor = f.tailoring.finish(5)
	lcd.size = Vector2i(808, 344)
	lcd.disable_3d = true
	lcd.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(lcd)
	lcd.add_child(panel)
	panel.size = lcd.size
	panel.draw.connect(paint)
	var screen = MeshInstance3D.new()
	add_child(screen)
	screen.name = "Chart"
	screen.mesh = QuadMesh.new()
	screen.mesh.size = Vector2(.28, .1192)
	screen.rotation.x = -.521
	screen.position = Vector3(0., .978, -.738) + screen.basis.z * .042
	face.shader = preload("res://shaders/dashboard.gdshader")
	face.set_shader_parameter("instrument_glass", lcd.get_texture())
	face.set_shader_parameter("droplet_map", f.tailoring.fabrics.droplet_map)
	screen.material_override = face
	screen.layers = 2
	screen.cast_shadow = 0
	rear.size = Vector2i(352, 120)
	rear.mesh_lod_threshold = 5.1
	rear.render_target_update_mode = SubViewport.UPDATE_DISABLED
	rear.positional_shadow_atlas_size = 0
	add_child(rear)
	rear.add_child(camera)
	camera.cull_mask = 65
	camera.fov = 41.
	camera.near = .35
	camera.far = 5400.
	camera.current = true
	silver.set_shader_parameter("rear_view", rear.get_texture())
	f.sea.layers |= 64
	for piece in f.sea.get_children():
		if piece is MeshInstance3D:
			piece.layers |= 64


func update(f):
	if int(f.dusk) != sky:
		sky = int(f.dusk)
		visor.set_shader_parameter("cockpit_sky", f.skies[sky])
		visor.set_shader_parameter("twilight_mix", float(sky))
		silver.set_shader_parameter("cockpit_sky", f.skies[sky])
		silver.set_shader_parameter("twilight_mix", float(sky))
		face.set_shader_parameter("cockpit_dusk", float(sky))
	var board = f.sail or f.flight or f.ferry_tour
	var watch = not board and f.mode == 1 and not f.orbit
	var close = (
		not board
		and (
			watch
			or (
				f.orbit
				and f.radius < 5.3
				and (
					absf(
						wrapf(
							(
								f.azimuth
								+ (
									f.athlete_angle()
									if f.tracking_camera
									else (f.portrait_angle() if f.close_camera else .0)
								)
							),
							-PI,
							PI
						)
					)
					< 1.36
				)
			)
		)
	)
	if close != lit:
		if close:
			echo = -99.
			stamp = -99.
		lit = close
		silver.set_shader_parameter("display_gain", float(lit))
	if board:
		return
	var t = f.clock
	if (
		t < stamp
		or t - stamp >= (.032 if close else .18)
		or absf(moving - f.speed) > 1.75
		or absf(angle - f.yaw) > .38
		or spot.distance_to(f.pos) > 6.
	):
		shift = f.jet_dynamics.rpm
		goal = f.route[f.gate] - f.pos
		course = not f.free and not f.finished
		contact = f.fly
		water = f.storm
		dash_strip.set_shader_parameter(
			"instrument_reading", Vector4(shift / 8290., f.jet_dynamics.brake, float(f.dusk), f.fly)
		)
		moving = f.speed
		angle = f.yaw
		spot = f.pos
		contacts.clear()
		if close:
			var charted = f.vessel_contacts
			for j in charted.COUNT:
				if not (charted.used & (1 << j)):
					continue
				var target = charted.map[j]
				var diff = Vector2(target.x, target.y) - spot
				if diff.length_squared() > 422. * 422.:
					continue
				var alert = charted.closing == j and charted.danger > .131 and not f.autopilot
				contacts.append([diff, Vector2(target.z, target.w).normalized(), alert])
		press = f.jet_dynamics.throttle
		brake = f.jet_dynamics.brake
		grade = f.bank + f.hull_roll
		panel.queue_redraw()
		lcd.render_target_update_mode = SubViewport.UPDATE_ONCE
		stamp = t
	if close and (t < echo or t - echo >= .0661):
		camera.global_position = f.jet.to_global(Vector3(0., 1.041, .496))
		var astern = Vector3(-sin(angle), .0, cos(angle))
		camera.look_at(camera.global_position + astern * 11. - Vector3.UP * .61)
		camera.rotate_object_local(Vector3.BACK, -grade * .24)
		camera.force_update_transform()
		rear.render_target_update_mode = SubViewport.UPDATE_ONCE
		echo = t


func word(txt, x: float, y: float, size: int, col: Color = Color.WHITE):
	var width = custom.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	panel.draw_string(custom, Vector2(x - .5 * width, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func bar(x, y, w, h, c):
	panel.draw_rect(Rect2(x, y, w, h), c)


func paint():
	lcd.render_target_update_mode = SubViewport.UPDATE_ONCE
	var speed = absf(moving)
	var rpm = clampf(shift / 8300., .133, 1.)
	var heading = posmod(roundi(rad_to_deg(angle)), 360)
	var units = "KM/H" if moving >= 0. else "REV"
	var activity = (
		"AIR"
		if contact > .022
		else (
			"BACK"
			if moving < 0.
			else "BRAKE" if brake > .206 else "IDLE" if speed < .266 else "SPORT" if not course else "RACE"
		)
	)
	var hot = flame if brake > .2 else ice
	bar(0, 0, 808, 344, Color("030a10"))
	bar(0, 0, 808, 45, Color("0e252e"))
	word("TIDEWAY", 97, 33, 26, Color("aec6ca"))
	word(activity, 332, 34, 31, hot)
	word(
		"%03d°   %s" % [heading, ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][roundi(heading / 45.) % 8]],
		659,
		34,
		31,
		white
	)
	# White on dark, centre stays legible when the mirror is less than 100px wide.
	var point = Vector2(320, 193)
	for j in 13:
		var x = 25. + (12. - j) * 1.9
		var y = 286. - j * 12.
		var color = muted if rpm < (j + .5) / 13. else (flame if j >= 11 else ice)
		bar(x, y, 118. - (12. - j) * 1.5, 8., color)
	word("RPM", 94, 83, 24, salt)
	word(str(roundi(shift / 50.) * 50), 94, 120, 38, white)
	word("%d" % roundi(speed * 3.6), 319, 231, 160 if speed >= 27.635 else 186, white)
	word(units, 322, 284, 37, hot)
	# Centre-marked inclinometer, ±35°. The physical direction follows roll.
	bar(208, 310, 224, 4, muted)
	for j in range(-2, 3):
		bar(318 + j * 47., 305, 3., 12., salt)
	panel.draw_circle(Vector2(320. + clampf(grade, -.61, .61) * 175., 312), 9., flame, true, -1., true)
	bar(174, 62, 3, 246, muted)
	bar(471, 62, 3, 246, muted)
	var area = Rect2(495, 56, 298, 278)
	bar(495, 56, 298, 278, Color("092632"))
	var uv = (spot + Vector2(15714., 9500.)) * .25
	var scale = .863
	panel.draw_texture_rect_region(chart, area, Rect2(uv - area.size * .5 * scale, area.size * scale), Color.WHITE)
	panel.draw_rect(area, muted, false, 2.)
	var pin = area.get_center()
	for radius in [60., 119.]:
		panel.draw_arc(pin, radius, 0., TAU, 48, Color(1., 1., 1., .371), 1.7, true)
	for i in [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT]:
		panel.draw_line(pin + 71. * i, pin + 127. * i, salt, 2.)
	var bow = Vector2.UP.rotated(angle)
	var side = bow.orthogonal()
	if course:
		var dest = pin + (goal * .25 / scale).limit_length(114.)
		panel.draw_dashed_line(pin, dest, flame, 5., 12., true, true)
		panel.draw_circle(dest, 14., Color("10262d"))
		panel.draw_circle(dest, 12., flame, false, 4., true)
		bar(506, 290, 134, 41, Color("05151d"))
		word("%d m" % roundi(goal.length()), 574, 321, 30, white)
	# Preserve the bearing of close contacts as symbols move clear of the
	# own-ship marker. The game chart and the LCD plot the very same hulls.
	for each in contacts:
		var q = each[0] * .25 / scale
		var behind = each[1]
		var orth = behind.orthogonal()
		var loc = pin + q.normalized() * maxf(40., q.length())
		var tone = Color("ff7551") if each[2] else Color("ffd18b")
		if each[2]:
			panel.draw_circle(loc, 19., Color("ba3d1f"), false, 4., true)
		panel.draw_colored_polygon(
			PackedVector2Array([loc + behind * 14., loc + orth * 7. - behind * 7., loc - orth * 7. - behind * 7.]),
			tone
		)
	panel.draw_circle(pin, 27., Color(.012, .047, .059, .72))
	panel.draw_colored_polygon(
		PackedVector2Array(
			[pin + bow * 27., pin - bow * 20. + side * 17., pin - bow * 12., pin - bow * 20. - side * 17.]
		),
		ice
	)
	word("N", 769, 91, 28, white)
