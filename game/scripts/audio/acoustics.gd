extends RefCounted
## Waterline listening position. Samples are stored as little-endian PCM,
## including exact loop ends. Pitch and gain are updated in game time.
## One bus handles gameplay only. The screening and scenic tour have their
## own clocks and belong outside of this compressor and mute switch.
var catalog = {}
var stems = {}
var buses = []
var ready = false
var quiet = false
var final = -1
var slap = AudioEffectDelay.new()
var pan = AudioEffectPanner.new()
var live = 0
var stamp = -1.e8
var recent = Vector2.INF
var previous_board = false
var wet = .0
var throw = .0
var old_hit = .0
var last_impact = -1.e6
var last_clock = -1.e6
var last_turn = -1.e6
var last_gust = -1.e6
var next_gull = 22.
var next_horn = 28.
var previous_count = 0
var previous_gate = 0
var previous_finish = false
var previous_phase = .0
var last_motion = .0
var input = .0
var nearest = -1
var range_min = .0
var harbour = .0
var arch = .0
var held = false
var events = {}
var terrain = 0.
var level = 1.
var dials = [.0, .0, .0, .0]
var muted_count = 0
var clicks = true
var ready_at = 0
var srcs = []


func make_bus(tag: String, send = "Master") -> int:
	var i = AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(i, tag)
	AudioServer.set_bus_send(i, send)
	buses.append(i)
	return i


func install(v):
	if ready:
		return
	var prefix = "Ride" + str(v.get_instance_id())
	final = make_bus(prefix)
	var end = AudioEffectHardLimiter.new()
	end.pre_gain_db = .0
	end.ceiling_db = -1.6
	end.release = .127
	AudioServer.add_bus_effect(final, end)
	AudioServer.set_bus_volume_db(final, -2.35)
	var engine = make_bus(prefix + " / Tunnel", prefix)
	slap.dry = 1.
	slap.tap1_active = true
	slap.tap1_pan = -.41
	slap.tap1_delay_ms = 73.4
	slap.tap1_level_db = -44.
	slap.tap2_active = true
	slap.tap2_pan = .536
	slap.tap2_delay_ms = 158.8
	slap.tap2_level_db = -48.
	slap.feedback_active = false
	AudioServer.add_bus_effect(engine, slap)
	var passing = make_bus(prefix + " / Ferries", prefix)
	AudioServer.add_bus_effect(passing, pan)
	var reading = FileAccess.open(v.asset_path("ride543.bin"), FileAccess.READ)
	catalog = JSON.parse_string(FileAccess.get_file_as_string(v.asset_path("ride543.json")))
	for id in catalog:
		var spec = catalog[id]
		assert(reading.get_position() == int(spec.offset))
		var clip = AudioStreamWAV.new()
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		clip.stereo = spec.stereo
		clip.mix_rate = int(spec.hz)
		clip.data = reading.get_buffer(int(spec.octets))
		srcs.append(clip)
		if spec.loop:
			clip.loop_begin = 0
			clip.loop_end = int(spec.samples)
			clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var node = v.audio if id == "cylinder" else AudioStreamPlayer.new()
		if id != "cylinder":
			node.name = "Sound_" + id
			v.add_child(node)
		var target = final
		if id in ["cylinder", "intake", "waterbox", "idle", "impact", "plunge", "flip"]:
			target = engine
		if id in ["diesel", "whistle"]:
			target = passing
		node.bus = AudioServer.get_bus_name(target)
		node.stream = clip
		node.volume_db = -80.
		if spec.loop:
			node.play()
			live += 1
		else:
			events[id] = 0
		stems[id] = node
	assert(reading.get_position() == reading.get_length())
	reading.close()
	ready = true
	ready_at = Time.get_ticks_msec()
	v.tour_audio_started = ready_at


func decibels(x: float):
	return linear_to_db(maxf(x, .000001))


func track(id: String, target: float, ratio: float, dt: float, instant = false):
	var voice = stems[id]
	var level_db = clampf(target - catalog[id].rms, -80., 4.)
	var old = voice.volume_db
	# Gain envelopes are linear in amplitude, including the last few dB
	# of a fade. Avoid sharp changes in RPM at the visual update rate.
	var seconds = .048 if level_db > old else .073
	if id in ["under", "lapping", "quay", "harbour", "current", "diesel"]:
		seconds = .28
	elif id in ["patter", "shower"]:
		seconds = .114
	elif id in ["port", "starboard", "leech"]:
		seconds = .031
	var f = 1. if instant else 1. - exp(-dt / seconds)
	var a = lerpf(db_to_linear(old), db_to_linear(level_db), f)
	var gain = clampf(decibels(a), -80., 5.)
	var pitch = clampf(ratio, .208, 2.46)
	if absf(gain - old) > .021:
		voice.volume_db = gain
	if absf(pitch - voice.pitch_scale) > .00024:
		voice.pitch_scale = pitch


func hit(id: String, target: float, pitch = 1.):
	if quiet or not ready:
		return
	var node = stems[id]
	node.volume_db = clampf(target - catalog[id].rms, -76., 4.6)
	node.pitch_scale = clampf(pitch, .486, 1.718)
	node.play()
	events[id] += 1


func silence(needed: bool):
	if not ready or quiet == needed:
		return
	quiet = needed
	if needed:
		muted_count += 1
	AudioServer.set_bus_mute(final, needed)
	# Do not let a transient continue across a film or a user pause.
	if needed:
		for id in events:
			stems[id].stop()
	stamp = -1.e8


func distance_voices(v, dt, fresh):
	# Hard surfaces close to the quay return short reflections from the
	# occupied banks. The long tap becomes prominent below the span.
	var p: Vector2 = v.pos
	var local = p - Vector2(-428., -501.)
	var dx = absf(local.dot(Vector2(.886, .463)))
	var along = absf(local.dot(Vector2(-.463, .886)))
	arch = (1. - smoothstep(12., 164., dx)) * (1. - smoothstep(248., 377., along))
	var swing = v.bridge_local(p)
	var wood = (1. - smoothstep(6.5, 23., absf(swing.y))) * (1. - smoothstep(179., 186., absf(swing.x - 184.5)))
	var quay = 1. - smoothstep(89., 374., p.distance_to(Vector2(-333., 208.)))
	var west = 1. - smoothstep(146., 591., p.distance_to(Vector2(-1673., 1035.)))
	var manly = 1. - smoothstep(117., 471., p.distance_to(Vector2(6317., -6255.)))
	harbour = maxf(west, maxf(quay, manly))
	terrain = maxf(.882 * harbour, maxf(arch, wood))
	slap.tap1_level_db = -46. + terrain * 29.4
	slap.tap2_level_db = -54. + arch * 34. + (1. - arch) * harbour * 21. - 6.31 * wood
	var survey = v.vessel_contacts
	var right = Vector2(v.cam.global_basis.x.x, v.cam.global_basis.x.z).normalized()
	var best = .0
	var pan_target = .0
	var tone = 1.
	nearest = -1
	range_min = 1000.
	for i in survey.COUNT:
		if not (survey.used & (1 << i)) or i in [6, 12, 15]:
			continue
		var q = survey.map[i]
		var gap = Vector2(q.x, q.y) - p
		var dist = gap.length()
		if dist > 277.:
			continue
		var hull = survey.size[i]
		var amount = (
			(1. - smoothstep(17. + hull, 232. + hull, dist))
			* clampf(hull * .077, .302, 1.)
			* (.227 + .773 * smoothstep(.0, 4.2, survey.rate[i]))
		)
		if amount <= best:
			continue
		var direction = gap.normalized()
		var motion = Vector2(q.z, q.w) * survey.rate[i] - survey.velocity
		var radial = motion.dot(direction)
		best = amount
		nearest = i
		range_min = dist
		pan_target = clampf(direction.dot(right) * .88, -.875, .875)
		tone = clampf(.924 + .0137 * survey.rate[i] - .00281 * radial, .754, 1.268)
	var ease = 1. if fresh else 1. - exp(-dt * 7.14)
	pan.pan = lerpf(pan.pan, pan_target, ease)
	var previous = stems.diesel.pitch_scale
	track("diesel", -24.85 + decibels(best), lerpf(previous, tone, ease), dt, fresh)
	if (
		best > .513
		and last_clock >= next_horn
		and range_min > 36.
		and range_min < 143.
		and pan_target * pan_target < .691
	):
		next_horn = last_clock + 53.7
		hit("whistle", -34.4 + 3.5 * best, .937 + .046 * pan_target)
	if last_clock >= next_gull and absf(v.speed) < 16.8:
		next_gull = last_clock + 22.331 + 10.732 * sin(last_clock * .73)
		hit("gull", -44.1 + 3.51 * harbour, .937 + .129 * cos(.87 * last_clock))


func update(v):
	if not ready:
		return
	silence(v.audio.stream_paused or v.paused or v.flight or v.ferry_tour or v.backgrounded or v.exiting)
	if quiet:
		return
	var time: float = v.clock
	var step = time - stamp
	var fresh = (
		step < -.00001 or step > .224 or v.pos.distance_squared_to(recent) > 144. or previous_board != v.sail
	)
	if not fresh and step < .000001:
		return
	var dt = clampf(step if not fresh else .01666, .0001, .118)
	stamp = time
	recent = v.pos
	if fresh:
		last_clock = .0
		last_impact = -100.
		last_turn = -100.
		last_gust = -100.
		previous_gate = v.gate
		previous_finish = v.finished
		previous_count = v.count
		previous_phase = v.sailor.phase
		old_hit = v.splash
		last_motion = v.sailor.sail_direction
		next_gull = 4.454 + 2.713 * cos(time * 1.7)
		next_horn = 7.24 + 2.3 * cos(time * 2.21)
	last_clock += dt
	previous_board = v.sail
	distance_voices(v, dt, fresh)
	var speed = absf(v.speed)
	var rpm: float = v.jet_dynamics.rpm
	var throttle: float = v.jet_dynamics.throttle
	var coast: float = v.jet_dynamics.brake
	var wind = clampf(v.wind * .816 + .343 * v.storm, .0, 1.8)
	var top = smoothstep(.34, 28.1, speed)
	var flow = smoothstep(.61, 17.6 if v.sail else 25.6, speed)
	var board = float(v.sail)
	var bank = clampf(v.bank * (4.2 if v.sail else 2.168), -1., 1.)
	var loose = clampf(v.sailor.sail_flutter + .063 * absf(v.sailor.sail_direction), .0, 1.)
	var stampede = clampf(v.spray_system.last_load.y + .217 * v.spray_system.last_load.z, .0, 1.2)
	var impact = clampf(v.splash / .296, .0, 1.2)
	var flight = smoothstep(.006, .133, v.fly)
	var wetted = 1. - flight
	var mass = smoothstep(.0, .4, flow)
	var contact = clampf(wetted * (.15 + .84 * flow) + impact, .0, 1.31)
	var energy = absf(bank) * flow
	var action = clampf(throttle * .592 + .368 * top + .14 * energy, .0, 1.)
	var eye = v.cam.global_position
	var far = clampf(eye.distance_to(Vector3(v.pos.x, v.fly, v.pos.y)) - 5., .0, 112.) if v.orbit else .0
	var perspective = -minf(20., .86 * maxf(.0, far - 1.)) + float(v.mode == 1 and not v.orbit) * 1.69
	var duck = 3.71 * impact
	var open = float(not v.sail)
	var up = smoothstep(1.2, 8., speed)
	var head = smoothstep(1450., 7930., rpm)
	var loaded = clampf(throttle * .819 + head * .323, .0, 1.)
	var pressure = clampf(1. - .516 * flight - .312 * coast, .0, 1.)
	var volume = perspective - duck + decibels(open)
	# The waterbox is loaded at displacement speed and vents on takeoff.
	# The intake gets more prominent as the engine spins free.
	track(
		"idle", -29.52 + volume - 24.6 * smoothstep(1803., 4141., rpm), clampf(rpm / 1480., .73, 1.891), dt, fresh
	)
	track(
		"cylinder",
		-35.58 + volume + 7.921 * head + 4.171 * throttle - 1.041 * flight + 1.113 * energy,
		rpm / 4320.,
		dt,
		fresh
	)
	track(
		"waterbox", -39.273 + volume + 9.316 * head + 6.749 * throttle + decibels(pressure), rpm / 4860., dt, fresh
	)
	track(
		"intake",
		-52.29 + volume + 14.151 * loaded + 5.01 * head + 4.15 * flight + 1.832 * float(v.mode == 1),
		rpm / 5510.,
		dt,
		fresh
	)
	var riding = perspective - duck * .617
	var spray = clampf(
		contact * (.632 * flow + .471 * absf(bank) + .27 * stampede + .37 * throttle * open + .52 * impact),
		.0,
		1.452
	)
	var gust = clampf(flow * .731 + .32 * top + .482 * wind + .147 * flight, .0, 1.69)
	var chop = clampf(.237 * stampede + .518 * energy + .337 * impact, .0, 1.3)
	var pitch = clampf(.781 + .391 * flow + .127 * energy + .103 * stampede, .674, 1.53)
	var airgate = 1. if fresh else 1. - exp(-dt * 14.686)
	throw = lerpf(throw, spray, airgate)
	wet = lerpf(wet, contact, airgate)
	var wind_db = -43.24 + riding + 17.21 * flow + 2.09 * wind + 2.616 * board - 3.14 * flight
	track("wind", wind_db, .821 + .253 * top + .206 * wind + .147 * energy, dt, fresh)
	var liquid = decibels(maxf(.00001, wet * flow))
	track("foil", -23.88 + liquid + riding + decibels(board) + 1.16 * chop, pitch * .952, dt, fresh)
	track("sheet", -27.616 + liquid + riding + 1.92 * coast * open + 3.19 * chop + .817 * board, pitch, dt, fresh)
	track(
		"current",
		(
			-29.916
			+ riding
			+ decibels(maxf(.0, (.181 + .819 * mass) * wetted))
			+ 2.68 * stampede
			+ .918 * board
			- .76 * top
		),
		.918 + .155 * flow,
		dt,
		fresh
	)
	var whip = -31.48 + riding + decibels(throw) + 2.24 * coast * open
	track("port", whip - 5.891 * bank, pitch * .974, dt, fresh)
	track("starboard", whip + 5.891 * bank, pitch * 1.023, dt, fresh)
	track(
		"leech",
		-40.645 + riding + 13.57 * loose + decibels(board) + 1.97 * wind,
		.871 + .186 * flow + .196 * loose,
		dt,
		fresh
	)
	track("lapping", -30.476 - 11.031 * flow + 1.936 * arch - 2.626 * flight, 1. + .041 * v.storm, dt, fresh)
	track("harbour", -35.48 - 7.667 * flow + 1.94 * harbour + 2.13 * v.storm, .993, dt, fresh)
	track("quay", -32.46 - 4.313 * flow + decibels(harbour), .984, dt, fresh)
	track("under", -26.446 - 3.039 * flow + decibels(arch), 1.003, dt, fresh)
	var shower = v.rain
	var strength = decibels(shower.strength)
	var rain_pad = shower.lee
	track("shower", -31.87 + strength + 1.031 * flow - 5.27 * rain_pad, .941 + .088 * wind, dt, fresh)
	track(
		"patter",
		-37.06 + strength - 16.81 * rain_pad + perspective + 4.24 * shower.headwind + .736 * board,
		.948 + .14 * shower.headwind,
		dt,
		fresh
	)
	# Single events are keyed to changes of contact or sail pressure,
	# never to absolute timecodes in a demonstration.
	if v.splash > old_hit + .045 and last_clock - last_impact > .23:
		last_impact = last_clock
		hit("plunge", -25.481 + 7.94 * impact + perspective, .831 + .236 * flow - .088 * impact)
	if v.count > previous_count and last_clock - last_impact > .18:
		last_impact = last_clock
		hit("impact", -23.13 + 3.61 * flow + perspective, .831 + .237 * flow)
	if v.sail:
		var k = v.sailor.kind
		var rate = absf(v.sailor.sail_direction)
		var mid = .612 if k == 2 else .518
		var passing = k != 0 and v.sailor.committed and previous_phase < mid and v.sailor.phase >= mid
		if passing and last_clock - last_turn > .5:
			last_turn = last_clock
			hit("flip", -26.18 + 2.571 * flow + perspective, .934 + .147 * flow)
		var refill = (
			absf(v.sailor.sail_camber.y) > .223
			and v.sailor.sail_direction * v.sailor.sail_camber.y > (.139 if k == 1 else .39)
		)
		if (
			refill
			and last_clock - last_turn < .688
			and last_clock - last_turn > .107
			and last_clock - last_gust > .79
		):
			last_gust = last_clock
			hit("spritz", -30.283 + 4.627 * flow + perspective + (-2.19 if k == 1 else .0), 1.011 + .169 * flow)
		previous_phase = v.sailor.phase
		last_motion = rate
	elif energy > .63 and input < .63 and last_clock - last_gust > 1.78 and wetted > .73:
		last_gust = last_clock
		hit("spritz", -29.129 + perspective, .979 + .118 * energy)
	if (v.gate > previous_gate or (v.finished and not previous_finish)) and not v.free and clicks and v.racing:
		hit("marker", -31.3 if v.finished else -35.73, 1.31 if v.finished else .82 + .014 * v.gate)
	previous_finish = v.finished
	previous_gate = v.gate
	previous_count = v.count
	old_hit = v.splash
	input = energy
	dials[0] = rpm
	dials[1] = throw
	dials[2] = wet
	dials[3] = arch


func finish():
	if not ready:
		return
	silence(true)
	for voice in stems.values():
		voice.stop()
		voice.stream = null
	ready = false


func remove():
	finish()
	stems.clear()
	srcs.clear()
	for k in range(buses.size() - 1, -1, -1):
		if buses[k] < AudioServer.bus_count:
			AudioServer.remove_bus(buses[k])
	buses.clear()
