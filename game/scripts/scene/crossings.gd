extends RefCounted
## Traffic shared by the ride and directed sequences. Paths are expressed in harbour metres at a
## shared simulation instant. A camera can cut in at any point. The centroid,
## tangent, paint, water displacement, foam and reflection all use that time.
const N = 9
const TRACK = 12
var wakelets = preload("res://scripts/water/breakers.gd").new()
var pool = {}
# Deck geometry and materials are immutable. Only clone the transforms and
# sign plates, so two names on the same class share vertex/index memory.
var hull_sets = {}
var parked = {}


func stash(r):
	parked.clear()
	for obj in [r.boat, r.moored_cruiser] + r.vessels + r.marine_traffic.hulls + r.train_service.ships:
		if is_instance_valid(obj):
			parked[obj] = obj.visible


func leave(r):
	job = {}
	for a in pool.values():
		a.hide()
	current.clear()
	for obj in parked:
		obj.visible = parked[obj]
	parked.clear()


var current = []
var job = {}
var loader
var gates = PackedVector4Array()
var marks = PackedVector4Array()
var shapes = PackedVector4Array()
var params = PackedVector4Array()
var clear4 = PackedVector4Array()
var silks = []


func mount(r):
	loader = preload("res://scripts/harbour/foreshore.gd").new()
	shapes.resize(N)
	gates.resize(N)
	marks.resize(N * TRACK)
	params.resize(N)
	clear4.resize(4)
	for i in 4:
		clear4[i] = Vector4(-13000., -13000., .0, 1.)
	for k in range(61, 67):
		var m = ShaderMaterial.new()
		m.shader = preload("res://shaders/passenger.gdshader")
		m.set_shader_parameter("kind", k)
		m.set_shader_parameter("cabin_atlas", r.waterfront.rooms)
		silks.append(m)
		r.waterfront.glass.append(m)
		r.waterfront.blocks.append(m)
		loader.library[k] = m
	for k in range(101, 110):
		var m = ShaderMaterial.new()
		m.shader = preload("res://shaders/enamel.gdshader")
		m.set_shader_parameter("kind", k)
		r.waterfront.glass.append(m)
		r.waterfront.blocks.append(m)
		silks.append(m)
		loader.library[k] = m
	var windows = ShaderMaterial.new()
	windows.shader = preload("res://shaders/cabglass.gdshader")
	r.waterfront.glass.append(windows)
	r.waterfront.blocks.append(windows)
	silks.append(windows)
	loader.library[110] = windows


func label(r, deck, p, angle, title, s, c):
	r.city_berths.paint_name(r, deck, p, angle, title, s, Color(c))
	var plate = deck.get_child(-1)
	plate.visibility_range_end = 320.
	plate.visibility_range_end_margin = 64.


func visual(r, info):
	var v = Node3D.new()
	v.name = "Passage_" + info.type
	r.add_child(v)
	if info.model.ends_with(".bin") or info.model == "river347":
		var file = info.model if info.model.ends_with(".bin") else "river347.bin"
		if hull_sets.has(file):
			for part in hull_sets[file]:
				var piece = MeshInstance3D.new()
				piece.mesh = part.mesh
				piece.material_override = part.material_override
				piece.layers = part.layers
				piece.cast_shadow = part.cast_shadow
				piece.visibility_range_end = part.visibility_range_end
				piece.visibility_range_end_margin = part.visibility_range_end_margin
				v.add_child(piece)
		else:
			loader.install(
				v, r.asset_path, r.load_texture, [file, "river429.bin"] if info.model == "river347" else [file]
			)
			hull_sets[file] = v.get_children()
	else:
		var h = r.gear_piece(v, info.model, "Harbour")
		h.layers = 1
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if info.model == "Fair101":
			h.rotation.y = PI
		if info.model == "Express78":
			preload("res://scripts/traffic/first_fleet.gd").decorate(r, v)
		if info.model == "Flybridge96":
			preload("res://scripts/traffic/first_fleet.gd").marque(r, v)
	if info.model in ["kite424.bin", "stern424.bin"]:
		var ink = "151b22"
		for side in [-1., 1.]:
			label(r, v, Vector3(side * 1.311, 1.291, -.09), side * PI * .5, "WATER TAXI", .00352, ink)
		for end in [-1., 1.]:
			label(r, v, Vector3(.0, 2.695, -.929 + end * .233), 0. if end > 0. else PI, "T A X I", .00611, ink)
	if info.name != "":
		var text = info.name
		if info.model == "river347":
			for side in [-1., 1.]:
				label(r, v, Vector3(side * 3.57, 1.018, 9.79), side * PI * .5, text, .00532, "efefe7")
			label(r, v, Vector3(0., 1.974, -13.098), PI, text, .00532, "1a2228")
		elif info.model == "Friend100":
			label(r, v, Vector3(0., 1.944, -12.828), PI, text, .00761, "f7f3e6")
			label(r, v, Vector3(0., 1.58, -12.835), PI, "S Y D N E Y", .00427, "eee9d8")
		elif info.model == "heads426.bin":
			for side in [-1., 1.]:
				for endSign in [-1., 1.]:
					var angle = atan2(side * .8574, endSign * .51473)
					label(r, v, Vector3(side * 3.851, 5.181, endSign * 31.11), angle, text, .0086, "eee9df")
					label(
						r, v, Vector3(side * 3.851, 4.795, endSign * 31.11), angle, "S Y D N E Y", .00457, "f3f3da"
					)
				label(r, v, Vector3(side * 2.901, 11.603, .0), side * .5 * PI, text, .00761, "ece3d4")
	v.scale = Vector3.ONE * info.scale
	if info.heel > 0. and info.type in ["sloop", "blue", "cutter"]:
		for section in v.get_children():
			if section is Node3D:
				section.scale.x *= -1.
	return v


func prepare(r, data, immediate = false):
	var counts = {}
	assert(data.crossings.size() <= N)
	for info in data.crossings:
		var code = info.type + ":" + info.name + ("R" if info.heel > 0. else "L")
		var id = counts.get(code, 0)
		counts[code] = id + 1
		var key = code + str(id)
		if not pool.has(key):
			pool[key] = visual(r, info)
			wakelets.attach(r, pool[key], info)
			pool[key].hide()
		if immediate:
			var instance = pool[key]
			wakelets.take(instance, info)
			if info.slot >= 0:
				r.train_service.ships[int(info.slot)].hide()
			instance.show()
			current.append(instance)


func begin(r, data):
	job = data
	for actor in current:
		actor.hide()
	for i in r.train_service.ships:
		i.show()
	current = []
	if data.has("crossings"):
		prepare(r, data, true)


func trace(p: Vector2, d: Vector2, rad: float, distance: float) -> Vector2:
	if absf(rad) < .001:
		return p + distance * d
	var a = distance / rad
	return p + rad * (sin(a) * d + (1. - cos(a)) * Vector2(-d.y, d.x))


func frame(r):
	if not job.has("crossings"):
		return
	r.boat.hide()
	for v in r.vessels:
		v.hide()
	for v in r.marine_traffic.hulls:
		v.hide()
	if r.moored_cruiser != null:
		r.moored_cruiser.hide()
	var count = current.size()
	var mask = 0
	var clock = r.clock
	var w = r.water
	for m in silks:
		m.set_shader_parameter("seconds", clock)
	w.set_shader_parameter("traffic", clear4)
	w.set_shader_parameter("ferry", clear4[0])
	for i in count:
		var v = current[i]
		wakelets.step(v, clock)
		var h = job.crossings[i]
		var axis = Vector2(h.vx, h.vz).normalized()
		var origin = Vector2(h.x, h.z)
		var step = h.speed * (clock - h.epoch)
		var offset = trace(origin, axis, h.radius, step)
		var direction = axis.rotated(step / h.radius) if absf(h.radius) > .001 else axis
		var yaw = atan2(direction.x, direction.y)
		var phi = clock * (1.511 - .0203 * h.hl) + 1.856 * i
		var sea = .018 + .023 * sqrt(10.4 / h.hl)
		var altitude = sea * (sin(phi) + .29 * sin(1.71 * phi + .56))
		var heel = h.heel + (.0073 + .00961 * absf(h.heel)) * sin(phi * 1.329 + .087)
		var pitch = .0061 * cos(phi * .94 - .671) + .0023 * cos(phi * 2.76)
		if absf(h.radius) > .001:
			heel += clampf(h.speed * h.speed / (13.5 * h.radius), -.039, .039)
		v.position = Vector3(offset.x, altitude, offset.y)
		v.rotation = Vector3(pitch, yaw, heel)
		var lo = offset
		var hi = offset
		for j in TRACK:
			var u = float(j) / float(TRACK - 1)
			var arc = h.trail * (.633 * u + .367 * u * u)
			var q = trace(origin, axis, h.radius, step - arc)
			marks[i * TRACK + j] = Vector4(
				q.x, q.y, arc, -direction.x if j == 0 else (-direction.y if j == 1 else .0)
			)
			lo = lo.min(q)
			hi = hi.max(q)
		marks[i * TRACK + 2].w = step
		var margin = maxf(h.hl * 1.33, h.hb * 2.74 + h.trail * .41 + 5.)
		gates[i] = Vector4(lo.x - margin, lo.y - margin, hi.x + margin, hi.y + margin)
		if r.pos.distance_squared_to(r.pos.clamp(lo, hi)) < (124. + margin) ** 2:
			mask |= (1 << i)
		shapes[i] = Vector4(
			1. if h.type in ["river", "river2", "first", "emerald"] else .0,
			1. if h.type in ["sloop", "cutter", "blue"] else .0,
			1. if h.type == "manly" else .0,
			h.speed
		)
		params[i] = Vector4(h.hl, h.hb, h.trail, smoothstep(.54, 5.88, h.speed) * h.energy)
	w.set_shader_parameter("local_vessel_mask", mask)
	w.set_shader_parameter("vessel_count", count)
	w.set_shader_parameter("vessel_bounds", gates)
	w.set_shader_parameter("vessel_extents", params)
	w.set_shader_parameter("vessel_shapes", shapes)
	w.set_shader_parameter("vessel_tracks", marks)
