extends RefCounted
var bank = {}
var channels = []
var motors = []
var silent = false
var cursor = 0


func install(r):
	var specs = JSON.parse_string(FileAccess.get_file_as_string(r.asset_path("bells.json")))
	var payload = FileAccess.get_file_as_bytes(r.asset_path("bells.bin"))
	for k in specs:
		var row = specs[k]
		var a = AudioStreamWAV.new()
		a.stereo = true
		a.mix_rate = int(row[2])
		a.format = AudioStreamWAV.FORMAT_16_BITS
		a.data = payload.slice(int(row[0]), int(row[0] + row[1]))
		bank[k] = a
	for i in 5:
		var player = AudioStreamPlayer.new()
		r.add_child(player)
		channels.append(player)
	if r.soundscape.ready:
		for i in 3:
			var m = AudioStreamPlayer3D.new()
			r.add_child(m)
			m.stream = r.soundscape.stems["waterbox" if i != 1 else "cylinder"].stream
			m.max_distance = 137.
			m.unit_size = 6.7
			m.volume_db = -10.
			m.max_db = -6.4
			m.attenuation_filter_cutoff_hz = 9100.
			m.bus = AudioServer.get_bus_name(r.soundscape.final)
			motors.append(m)
	silent = r.audio.stream_paused


func hit(cue, vol = .7, tone = 1.):
	if silent or channels.is_empty() or not bank.has(cue):
		return
	cursor = (cursor + 1) % channels.size()
	var m = channels[cursor]
	m.stream = bank[cue]
	m.pitch_scale = tone
	m.volume_db = linear_to_db(vol) - 9.9
	m.play()


func live(r, racers):
	var muted = r.audio.stream_paused or r.film_active or r.flight or r.ferry_tour or r.backgrounded
	if muted and not silent:
		for ch in channels:
			ch.stop()
	silent = muted
	for i in motors.size():
		var m = motors[i]
		if (
			muted
			or i >= racers.size()
			or r.paused
			or r.finished
			or racers[i].pos.distance_squared_to(r.pos) > 155. * 155.
		):
			if m.playing:
				m.stop()
			continue
		var b = racers[i]
		if b.time > .0:
			if m.playing:
				m.stop()
			continue
		var radial = (b.pos - r.pos).normalized()
		var relative = Vector2.UP.rotated(b.yaw) * b.speed - Vector2.UP.rotated(r.yaw) * r.speed
		var doppler = 343. / (343. + clampf(relative.dot(radial), -44., 44.))
		m.position = r.point(b.pos, .43)
		m.pitch_scale = clampf((.424 + .0385 * b.speed) * (1.03 - .063 * i) * doppler, .46, 1.79)
		m.volume_db = -20.4 + 9.1 * smoothstep(1., 22., b.speed)
		if not m.playing:
			m.play(.113 * i)


func finish():
	for p in channels:
		p.stop()
	for p in motors:
		p.stop()
