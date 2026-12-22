extends RefCounted
## Harbour log. Independent per event, difficulty and route. Times are
## simulation seconds. A ghost belongs to a single uninterrupted finish.
## No deserialisation of engine objects or acceptance of partial recordings.
const ProfileStore = preload("res://scripts/events/profile_store.gd")
const REV = 2
const STEP = .1
const STRIDE = 9
var root = ""
var data = {"v": REV, "results": {}, "seals": {}, "options": {}, "cups": {}, "distance": 0., "finishes": 0}
var paths = {}
var message = ""


func install(r, catalogue: Dictionary):
	paths = catalogue
	root = r.save_root
	var path = root.path_join("harbour.json")
	if not FileAccess.file_exists(path):
		return
	var f = FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > 1024000:
		return
	var loaded = JSON.parse_string(f.get_as_text())
	if not loaded is Dictionary or loaded.get("v", 0) != REV:
		return
	for v in ["results", "seals", "options"]:
		if not loaded.get(v) is Dictionary:
			return
	preload("res://scripts/events/series.gd").new().load_data(self, loaded.get("cups"))
	for key in ["finishes", "distance"]:
		var x = loaded.get(key)
		if valid_num(x) and x >= 0:
			data[key] = x
	for k in loaded.seals:
		if loaded.seals[k] == true:
			data.seals[k] = true
	for k in loaded.options:
		var v = loaded.options[k]
		if v is bool or v is String or valid_num(v):
			data.options[k] = v
	for k in loaded.results:
		var a = loaded.results[k]
		if not a is Dictionary or not valid_num(a.get("value")) or a.value <= .0:
			continue
		if not valid_num(a.get("star")) or not valid_num(a.get("attempts")):
			continue
		if not a.get("times") is Array or not a.get("signature") is String:
			continue
		var last = .0
		var ok = true
		for v in a.times:
			if not valid_num(v) or v <= last:
				ok = false
				break
			last = v
		if ok:
			data.results[k] = a


func valid_num(v):
	return (v is int or v is float) and is_finite(v)


func signature(key):
	return JSON.stringify(paths[key].points).sha256_text().substr(0, 18) if paths.has(key) else "bay-" + str(REV)


func read(id_, track):
	var row = data.results.get(id_, {})
	if row.get("signature", "") != signature(track):
		return {}
	if (
		not row.times.is_empty()
		and (
			not paths.has(track)
			or row.times.size() + 1 != paths[track].points.size()
			or absf(row.times[-1] - row.value) > .001
		)
	):
		return {}
	return row


func write_bytes(path: String, bytes: PackedByteArray):
	if root.is_empty():
		return false
	if not ProfileStore.write(root.path_join(path), bytes):
		message = "Save unavailable"
		return false
	message = ""
	return true


func save():
	return write_bytes("harbour.json", JSON.stringify(data, "", true, true).to_utf8_buffer())


func stamp(code):
	if data.seals.has(code):
		return false
	data.seals[code] = true
	save()
	return true


func submit(code, track, value, star: int, higher: bool, times: Array):
	var old = read(code, track)
	var fresh = old.is_empty() or (value > old.value if higher else value < old.value)
	var record = old.duplicate(true)
	if fresh:
		record.value = value
		record.signature = signature(track)
		record.times = times.duplicate()
	record.star = maxi(star, int(old.get("star", 0)))
	record.attempts = maxi(0, int(old.get("attempts", 0))) + 1
	data.results[code] = record
	data.finishes += 1
	save()
	return fresh


func grade():
	var sum = 0
	for k in data.results:
		sum += clampi(int(data.results[k].star), 0, 3)
	return sum


func write_track(key, points: PackedFloat32Array, stamp_time: float):
	if points.size() < STRIDE * 3 or points.size() % STRIDE != 0 or not paths.has(key):
		return
	var head = PackedFloat32Array([float(REV), stamp_time, float(STRIDE), STEP])
	var stream = points.to_byte_array()
	var checksum = HashingContext.new()
	checksum.start(HashingContext.HASH_SHA256)
	checksum.update(stream)
	var b = head.to_byte_array()
	b.append_array(checksum.finish())
	b.append_array(stream)
	write_bytes("trial_" + key + "_" + signature(key) + ".trace", b)


func load_track(key, stamp_time: float) -> PackedFloat32Array:
	var missing = PackedFloat32Array()
	if root.is_empty() or not is_finite(stamp_time) or stamp_time <= .0 or not paths.has(key):
		return missing
	var path = root.path_join("trial_" + key + "_" + signature(key) + ".trace")
	if not FileAccess.file_exists(path):
		return missing
	var f = FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > 3400000 or f.get_length() < 48 + STRIDE * 12:
		return missing
	var head = f.get_buffer(16).to_float32_array()
	if head.size() != 4 or not is_finite(head[1]) or not is_finite(head[3]):
		return missing
	if head[0] != REV or absf(head[1] - stamp_time) > .001 or head[2] != STRIDE or absf(head[3] - STEP) > .00001:
		return missing
	var sha = f.get_buffer(32)
	var payload = f.get_buffer(f.get_length() - 48)
	if payload.size() % (STRIDE * 4) != 0:
		return missing
	var checksum = HashingContext.new()
	checksum.start(HashingContext.HASH_SHA256)
	checksum.update(payload)
	if sha != checksum.finish():
		return missing
	var a = payload.to_float32_array()
	var last = -.001
	for i in range(0, a.size(), STRIDE):
		for j in STRIDE:
			if not is_finite(a[i + j]):
				return missing
		if (
			a[i] <= last
			or a[i] - last > .233
			or absf(a[i + 1]) > 15800
			or absf(a[i + 2]) > 9600
			or absf(a[i + 4]) > 40.
		):
			return missing
		last = a[i]
	if absf(last - stamp_time) > .001:
		return missing
	return a
