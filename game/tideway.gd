extends "res://film.gd"
## Scene entry point. Routes keyboard, pointer and gamepad input to the
## active event, in-engine film or free ride.
const SKY_PRESETS = ["drift", "cotton", "cloud", "sunrise", "slant", "bay", "pale"]
const SKY_LABELS = ["Harbour blue", "Cumulus", "East light", "Sunrise", "Golden hour", "Afternoon", "Last light"]
var sky_index = 0


func change_sky(step: int):
	if not lighting_override.is_empty():
		reset_lighting()
	sky_index = posmod(SKY_PRESETS.find(sky_lighting.choice) + step, SKY_PRESETS.size())
	set_sky(SKY_PRESETS[sky_index])
	rider_cockpit.sky = -1
	view()
	say("Light    /    " + SKY_LABELS[sky_index])


var harbour_course: Array[Vector2] = []
var quay_course: Array[Vector2] = []
var harbour_labels = []
var quay_labels = []
var film_audio = AudioStreamPlayer.new()
var film_overlay = Control.new()
var film_shots = []
var shot_times = []
var film_active = false
var film_paused = false
var film_muted = false
var saved_ride = {}
const RideSnapshot = preload("res://scripts/scene/handover.gd")
var ride_snapshot = RideSnapshot.new()
var film_time = .0
var audio_latency = .0
var preload_step = 0
var film_loaded = false
var shot_index = -1
var start_title = null
var destination_title = null
var end_title = null
var pending_seek = .0


func _ready():
	super._ready()
	gamepad.install(self)
	harbour_course = route.duplicate()
	harbour_labels = places.duplicate()
	var trail = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("quay415.json")))
	for xy in trail.points:
		quay_course.append(Vector2(xy[0], xy[1]))
	quay_labels = trail.places.duplicate()
	quay_distance = trail.metres * .001
	quay_best = read_time("quay.txt")
	split_times.setup(self)
	film_shots = JSON.parse_string(
		FileAccess.get_file_as_string(preload("res://assets.gd").path("passage414.json"))
	)
	var t = .0
	for row in film_shots:
		shot_times.append(t)
		t += row.duration
	shot_times.append(t)
	assert(absf(t - 60.) < .001 and film_shots.size() == 28)
	light_set[sky_lighting.choice] = skies[0]
	add_child(film_audio)
	var film_layer = CanvasLayer.new()
	film_layer.layer = 5
	add_child(film_layer)
	film_layer.add_child(film_overlay)
	film_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	film_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film_overlay.draw.connect(draw_film)
	film_overlay.hide()
	reset_trial(true)
	instruments.guide.restore(instruments, self)
	club.install(self)
	preload("res://scripts/harbour/marinas.gd").refit(self, city_berths.berth_hulls)
	finish_loading()


func select_itinerary(short_run: bool):
	if harbour_course.is_empty():
		return
	quay_route = short_run
	route = quay_course.duplicate() if quay_route else harbour_course.duplicate()
	places = quay_labels.duplicate() if quay_route else harbour_labels.duplicate()


func reset():
	# Restore the full itinerary before selecting a course.
	if quay_route:
		select_itinerary(false)
	super.reset()


func reset_trial(west: bool, choose_board: bool = false, announce: bool = true):
	if flight:
		stop_flight()
	reset()
	select_itinerary(west)
	mode = 0
	sail = choose_board
	orbit = false
	glance = Vector2.ZERO
	rest_eyes()
	tack_clock = -1.
	paused = false
	free = false
	speed = .0
	racing = false
	photo = false
	ui.visible = true
	count = 0
	recorded_controls = null
	pilot_shot = false
	drift = Vector2.ZERO
	spawn(1)
	trim = .703
	if sky_lighting.choice != SKY_PRESETS[sky_index]:
		set_sky(SKY_PRESETS[sky_index])
	lighting(false)
	records.clear()
	spray_system.clear_trail()
	maritime(.0)
	view()
	if announce:
		say(
			(
				"Cockle Bay    /    Circular Quay       4.22 km"
				if west
				else "Darling Harbour    /    Manly       14.4 km"
			)
		)
		delay = 2.68
	ui.queue_redraw()


func suspend_ride():
	pointer_input.cancel()
	gamepad.interlock()
	if flight:
		stop_flight()
	if close_camera:
		toggle_close_camera()
	exit_overhead()
	rest_eyes()
	if ferry_local:
		clear_local_ferry()
	saved_ride = {}
	film_traffic.stash(self)
	ride_snapshot.capture(self)
	ride_snapshot.dynamics(split_times)
	for field in [
		"storm",
		"weather",
		"dusk",
		"passage_offset",
		"mode",
		"free",
		"photo",
		"film_speed_limit",
		"paused",
		"elapsed",
		"gate",
		"racing",
		"finished",
		"autopilot",
		"course_ok",
		"count",
		"orbit",
		"radius",
		"azimuth",
		"elevation",
		"glance",
		"quay_route",
		"delay",
		"notice",
		"follow_motion"
	]:
		saved_ride[field] = get(field)
	saved_ride["climate"] = lighting_override.duplicate()
	saved_ride["sound_off"] = audio.stream_paused
	saved_ride["volume"] = audio.volume_db
	saved_ride["daylight"] = sky_lighting.choice
	saved_ride["sky_gain"] = sky_lighting.gain
	saved_ride["sun_gain"] = sky_lighting.power
	saved_ride["shadow"] = sun.directional_shadow_max_distance
	saved_ride["limits"] = marine_traffic.preferred.duplicate()
	saved_ride["main_ui"] = ui.visible
	saved_ride["rig_step"] = rig_step
	saved_ride["cam_near"] = cam.near
	saved_ride["window"] = film_camera
	film_muted = audio.stream_paused
	audio.volume_db = -80.
	audio.stream_paused = true
	soundscape.silence(true)
	ui.hide()
	tour_overlay.hide()
	paused = false
	film_active = true
	film_camera = true
	film_paused = false
	follow_motion = true
	for player in sports:
		player.motion(true)
	realtime_film = true
	rig_step = 1. / 72.


func start_film():
	if exiting or film_active:
		return
	suspend_ride()
	shot_index = -1
	preload_step = 0
	film_time = .0
	pending_seek = .0
	audio_latency = .0
	film_overlay.show()
	film_overlay.queue_redraw()
	if film_loaded:
		play_soundtrack()


func load_film():
	# Decode sky domes on distinct frames so that a window can still receive
	# close, resize or Escape messages during the first screening.
	if film_loaded or not film_active:
		return
	var ids = ["sunrise", "cloud", "drift", "cotton", "pale", "slant", "bay"]
	if preload_step < ids.size():
		read_sky(ids[preload_step])
	elif preload_step < ids.size() + 7:
		var batch_start = (preload_step - ids.size()) * 4
		for i in range(batch_start, batch_start + 4):
			film_traffic.prepare(self, film_shots[i])
	elif preload_step == ids.size() + 7:
		var soundtrack = AudioStreamMP3.new()
		soundtrack.data = FileAccess.get_file_as_bytes(asset_path("score414.mp3"))
		soundtrack.loop = false
		film_audio.stream = soundtrack
		end_title = load_texture("title415.png")
		start_title = load_texture("start415.png")
		destination_title = load_texture("stop415.png")
	else:
		film_loaded = true
		play_soundtrack()
	preload_step += 1
	film_overlay.queue_redraw()


func play_soundtrack():
	sample_film(.0, true)
	film_audio.volume_db = -80. if film_muted else -.85
	film_audio.play(.0)
	film_audio.stream_paused = false
	film_paused = false
	pending_seek = .0
	audio_latency = maxf(0., AudioServer.get_output_latency())


func sample_film(t: float, force: bool = false):
	t = clampf(t, .0, 59.99996)
	var which = 0
	while which + 1 < film_shots.size() and t >= shot_times[which + 1]:
		which += 1
	if force or shot_index != which or t < film_time - .00001:
		# In the launch, underpass and jump cuts only the camera changes. Reuse the
		# same physical run, retaining spray, previous impacts and rider load.
		var next_shot = film_shots[which]
		film_traffic.begin(self, next_shot)
		var chain = not force and which in [3, 4, 7, 19, 20] and which == shot_index + 1 and t - film_time < .78
		shot_index = which
		if chain:
			reel_time -= float(next_shot.time) - float(reel.time)
			reel = next_shot
			film_controls = reel.get("controls", [])
			mode = 0
			pilot_shot = false
			rest_eyes()
			glance = Vector2.ZERO
		else:
			begin_shot(next_shot)
		audio.stream_paused = true
		audio.volume_db = -80.
		ui.hide()
	var sample_time = maxf(.00005, t - shot_times[which])
	if sample_time < .00011 and stage_actor and reel_time == .0:
		sample_time = .0002
	render_shot(sample_time)
	film_traffic.frame(self)
	film_time = t
	# Keep the design field of view on 16:10 and portrait displays.
	var ratio = get_viewport().get_visible_rect().size.aspect()
	if ratio > .1 and ratio < 1.776:
		var dy = tan(deg_to_rad(cam.fov) * .5) * 1.77777778 / ratio
		cam.fov = rad_to_deg(atan(dy) * 2.)
		crop_mirror()
	film_overlay.queue_redraw()


func seek_shot(m: int):
	if not film_loaded or not film_active:
		return
	var t = float(shot_times[clampi(m, 0, film_shots.size() - 1)])
	sample_film(t, true)
	pending_seek = t
	if not film_audio.playing:
		film_audio.play(t)
	else:
		film_audio.seek(t)
	film_audio.stream_paused = film_paused


func advance_film(delta):
	if exiting:
		return
	var asleep = window_minimized()
	if asleep != backgrounded:
		set_backgrounded(asleep)
		if film_loaded:
			film_audio.stream_paused = asleep or film_paused
	if asleep:
		return
	if not film_loaded:
		load_film()
		return
	if film_paused:
		return
	var playback_position = film_time
	if film_audio.playing:
		var mix_position = (
			film_audio.get_playback_position() + AudioServer.get_time_since_last_mix() - audio_latency
		)
		playback_position = maxf(film_time, mix_position)
		# Audio seek can report the previous mix position for a single block.
		if pending_seek >= .0 and absf(mix_position - pending_seek) > .45:
			playback_position = film_time
		pending_seek = -1.
	else:
		playback_position += minf(.12, delta)
		if film_time > 59.554:
			playback_position = 60.
	if playback_position >= 59.999:
		stop_film(false)
	elif playback_position > film_time + .00001:
		sample_film(playback_position)


func restore_ride():
	film_audio.stream_paused = false
	film_audio.stop()
	film_traffic.leave(self)
	film_active = false
	realtime_film = false
	film_paused = false
	film_overlay.hide()
	pilot_shot = false
	shot_ready = false
	recorded_controls = null
	if film_light != null:
		film_light.hide()
	reset()
	var ids = saved_ride
	select_itinerary(ids.quay_route)
	club.film_restore(self)
	for sky_id in ids:
		if (
			sky_id
			in [
				"climate",
				"sound_off",
				"volume",
				"daylight",
				"sky_gain",
				"sun_gain",
				"shadow",
				"limits",
				"main_ui",
				"rig_step",
				"cam_near",
				"window"
			]
		):
			continue
		set(sky_id, ids[sky_id])
	rig_step = ids.rig_step
	film_camera = ids.window
	marine_traffic.preferred = ids.limits.duplicate()
	ride_snapshot.resume(self)
	for player in sports:
		player.motion(follow_motion)
	cam.near = ids.cam_near
	sun.directional_shadow_max_distance = ids.shadow
	if shot_index >= 0:
		set_sky(ids.daylight, ids.sky_gain, ids.sun_gain)
	lighting(ids.dusk)
	if not ids.climate.is_empty():
		apply_lighting(ids.climate)
	animate_passage(clock + passage_offset)
	audio.volume_db = ids.volume
	audio.stream_paused = ids.sound_off
	ui.visible = ids.main_ui
	tour_overlay.hide()
	maritime(.0)
	view()
	resize_reflections()
	ui.queue_redraw()
	saved_ride = {}
	shot_index = -1
	film_time = .0


func stop_film(ride: bool):
	if not film_active:
		return
	var use_film_spawn = stage_actor and shot_index >= 0
	var use_board = use_film_spawn and sail
	var launchpos = pos
	var pick_up = RideSnapshot.new()
	if use_film_spawn:
		pick_up.capture(self)
	var saved_gain = sky_lighting.gain
	var saved_power = sky_lighting.power
	var saved_clock = clock
	var saved_sky = sky_lighting.choice
	var film_index = shot_index
	restore_ride()
	if not ride or film_index < 0:
		motor()
		return
	# An aerial shot may be above land or a pier. In that case choose an
	# actual navigable part of the short course in the same district.
	var nearby = [0, 0, 0, 0, 0, 1, 1, 1, 3, 4, 5, 6, 8, 9, 11, 12, 12, 12, 12, 13, 13, 15, 16, 16, 16, 16, 16, 15]
	var pick = nearby[film_index]
	reset_trial(true, use_board, false)
	free = true
	racing = true
	course_ok = false
	gate = mini(pick + 1, route.size() - 1)
	var track = route[gate] - route[pick]
	yaw = atan2(track.x, -track.y)
	clock = saved_clock
	animate_passage(clock)
	maritime(.0)
	pos = route[pick]
	set_sky(saved_sky, saved_gain, saved_power)
	if use_film_spawn and safe(launchpos) and not near_hull(launchpos):
		pick_up.resume(self)
		for player in sports:
			player.motion(follow_motion)
	else:
		for index in range(pick, -1, -1):
			if safe(route[index]) and not near_hull(route[index]):
				pos = route[index]
				break
		speed = 6.3 if sail else 9.
		spray_system.clear_trail()
		records.clear()
		tack_clock = -1.
	vessel_contacts.read(self)
	view()
	motor()
	say(film_shots[film_index].place + "    /    Free ride")
	club.ride_from_film(self)


func finish_app():
	if not exiting and club.enabled:
		club.chime.finish()
		club.book.save()
	gamepad.stop()
	# Stop the separate screening stream before draining the ride buses.
	if is_instance_valid(film_audio):
		film_audio.stream_paused = false
		film_audio.stop()
	super.finish_app()


func film_input(event):
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE:
			stop_film(false)
		KEY_Q:
			finish_app()
		KEY_P:
			if event.shift_pressed:
				stop_film(false)
			elif film_loaded:
				film_paused = not film_paused
		KEY_ENTER, KEY_KP_ENTER:
			stop_film(film_loaded)
		KEY_SPACE:
			if film_loaded:
				film_paused = not film_paused
		KEY_LEFT:
			seek_shot(shot_index - 1)
		KEY_RIGHT:
			seek_shot(shot_index + 1)
		KEY_HOME:
			seek_shot(0)
		KEY_M:
			film_muted = not film_muted
			film_audio.volume_db = -80. if film_muted else -.85
	if film_active:
		film_audio.stream_paused = film_paused or backgrounded
		film_overlay.queue_redraw()


func _input(event):
	if exiting:
		return
	event = gamepad.route(self, event)
	if event == null:
		return
	if ferry_tour:
		ferry_player.handle(self, event)
		return
	if club.handle(self, event):
		return
	if pointer_input.handle(self, event):
		return
	if gamepad.handle(self, event):
		return
	if film_active:
		film_input(event)
		return
	if not flight and not ferry_tour and instruments.guide.handle(instruments, self, event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if not (event.alt_pressed or event.ctrl_pressed or event.meta_pressed):
			if finished and not flight and not ferry_tour and event.keycode == KEY_F:
				finished = false
				free = true
				autopilot = false
				paused = false
				course_ok = false
				say(("Circular Quay" if quay_route else "Manly") + "    /    Free ride")
				return
			if not flight and not ferry_tour and event.keycode == KEY_BRACKETLEFT:
				change_sky(-1 if event.shift_pressed else 1)
				return
			if event.shift_pressed and event.keycode == KEY_P:
				start_film()
				return
			if event.shift_pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
				reset_trial(not quay_route)
				return
			if quay_route and not flight and not event.shift_pressed and not club.enabled:
				match event.keycode:
					KEY_R:
						reset_trial(true, sail)
						return
					KEY_B:
						if not free:
							reset_trial(true, not sail, false)
							say("Windsurf    /    Quay" if sail else "Jet ski    /    Quay")
							return
					KEY_T:
						if finished or (free and not autopilot) or sail:
							reset_trial(true, false, false)
						autopilot = not autopilot
						toggle_pilot()
						return
					KEY_F:
						if free:
							reset_trial(true, sail)
							return
	super._input(event)
	if event is InputEventKey and event.pressed and not event.echo and not flight and not ferry_tour:
		if paused or finished:
			gamepad.release()
		if (
			event.keycode in [KEY_BRACKETRIGHT, KEY_BACKSLASH, KEY_U, KEY_M]
			or (event.keycode == KEY_H and event.shift_pressed)
		):
			instruments.guide.store(instruments, self)


func toggle_pilot():
	free = autopilot
	paused = false
	sail = false
	racing = true
	course_ok = false
	say("Cockle Bay    /    Guided tour" if autopilot else "Manual steering")


func _process(dt):
	if exiting:
		return
	gamepad.check(self)
	update_frame_limit()
	if film_active:
		advance_film(dt)
	else:
		super._process(dt)
	if club.enabled:
		club.present(self)


func draw_film():
	if not film_active:
		return
	var w = film_overlay.size.x
	var h = film_overlay.size.y
	var size = minf(w, h * 2.)
	var d = size / 3840.
	var x = (w - size) * .5
	var y = (h - size * .5) * .5
	if not film_loaded or shot_index < 0:
		film_overlay.draw_rect(Rect2(0, 0, w, h), Color("081b26"))
		var pct = clampf(float(preload_step) / 15., .0, 1.)
		film_overlay.draw_rect(Rect2(w * .32, h * .52, w * .36, 3), Color("254355"))
		film_overlay.draw_rect(Rect2(w * .32, h * .52, w * .36 * pct, 3), Color("97d6ce"))
		film_overlay.draw_string(
			custom,
			Vector2(w * .32, h * .52 - 29),
			"S Y D N E Y    /    H A R B O U R",
			HORIZONTAL_ALIGNMENT_CENTER,
			w * .36,
			19,
			Color.WHITE
		)
		return
	if y > .0:
		film_overlay.draw_rect(Rect2(0, 0, w, y), Color.BLACK)
		film_overlay.draw_rect(Rect2(0, h - y, w, y), Color.BLACK)
	if x > .0:
		film_overlay.draw_rect(Rect2(0, 0, x, h), Color.BLACK)
		film_overlay.draw_rect(Rect2(w - x, 0, x, h), Color.BLACK)
	var a = smoothstep(.0, .27, film_time) * (1. - smoothstep(59.47, 60., film_time))
	if shot_index in [1, 23]:
		var f = film_time - shot_times[shot_index]
		var g = (
			smoothstep(.043, .467, f)
			* (1. - smoothstep(film_shots[shot_index].duration - .371, film_shots[shot_index].duration, f))
		)
		var item = start_title if shot_index == 1 else destination_title
		var p = Vector2(x + d * (180. + 34. * g), y + d * 1636.)
		var rect = Rect2(p, item.get_size() * d)
		film_overlay.draw_texture_rect(
			item, Rect2(rect.position + Vector2(1, 2), rect.size), false, Color(0, 0, 0, g * .918)
		)
		film_overlay.draw_texture_rect(item, rect, false, Color(1, 1, 1, g))
	elif shot_index == 27:
		var f = smoothstep(55.887, 56.806, film_time)
		var title_scale = d * (.954 + .046 * f)
		var title_position = Vector2(w * .5 - end_title.get_width() * .5 * title_scale, y + d * (225. - 26. * f))
		film_overlay.draw_texture_rect(
			end_title, Rect2(title_position, end_title.get_size() * title_scale), false, Color(1, 1, 1, f)
		)
	if a < .999:
		film_overlay.draw_rect(Rect2(0, 0, w, h), Color(.0, .0, .0, 1. - a))
	if film_paused:
		var bar = Rect2(w * .5 - 335, h * .5 - 66, 670, 132)
		film_overlay.draw_rect(bar, Color("061725e7"))
		var shot_name = "%02d  /  28      " % (shot_index + 1) + film_shots[shot_index].place.to_upper()
		film_overlay.draw_string(
			custom, bar.position + Vector2(0, 42), shot_name, HORIZONTAL_ALIGNMENT_CENTER, 670, 22, mint
		)
		var tip = instruments.l(
			"←  →    Shot          Return    Ride          Space    Play          Esc    Back",
			"←  →    切换镜头          回车    接管驾驶          空格    播放          Esc    返回"
		)
		if gamepad.active:
			tip = gamepad.layout.prompts(
				instruments.l(
					"LB   RB    Shot          A    Ride          Start    Play          B    Exit",
					"LB   RB    切换镜头          A    接管驾驶          Start    播放          B    返回"
				)
			)
		film_overlay.draw_string(
			instruments.f, bar.position + Vector2(0, 79), tip, HORIZONTAL_ALIGNMENT_CENTER, 670, 16, Color.WHITE
		)
		film_overlay.draw_rect(Rect2(bar.position + Vector2(50, 105), Vector2(570, 3)), Color("486570"))
		film_overlay.draw_rect(Rect2(bar.position + Vector2(50, 105), Vector2(570 * film_time / 60., 3)), orange)
