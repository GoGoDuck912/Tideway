extends RefCounted
var looks = []
var people
var footfall_material
var footfall_quad
var flotilla = []
var hazards = []
var piers = []
var deck_outline = PackedVector2Array()
var installed = false


func install(r):
	if installed:
		return
	installed = true
	var data = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("walks347.json")))
	var a = r.waterfront.assembly
	var ship = preload("res://scripts/harbour/foreshore.gd").new()
	for k in [60, 61, 62, 63, 64, 65, 66]:
		var mat = ShaderMaterial.new()
		if k == 60:
			mat.shader = preload("res://shaders/quayglass.gdshader")
			a.library[k] = mat
		else:
			mat.shader = preload("res://shaders/passenger.gdshader")
			mat.set_shader_parameter("kind", k)
			mat.set_shader_parameter("cabin_atlas", r.waterfront.rooms)
			ship.library[k] = mat
		r.waterfront.glass.append(mat)
		r.waterfront.blocks.append(mat)
	# Hand-built charter vessels replace the static placeholders. The same node
	# continues to carry heave and the obstacle list uses the corresponding hull.
	var hull_names = ["SOUTHERN SKY", "JETSTREAM", "AURORA", "SYDNEY BELLE", "LUCIA"]
	for j in 5:
		var old = r.charters[j]
		old.mesh = null
		var row = r.docks[j]
		var hull = Node3D.new()
		old.add_child(hull)
		hull.position = Vector3(row[0].x, .0, row[0].y)
		hull.rotation.y = PI - row[2]
		ship.install(hull, r.asset_path, r.load_texture, ["ksw378_" + str(j) + ".bin"])
		flotilla.append([hull, j * 1.417])
		var aft = -row[1].y + .725
		var y = [1.02, .993, .981, 1.226, .883][j]
		paint_name(r, hull, Vector3(.0, y, aft), PI, hull_names[j], .0088, Color("313a41"))
	a.install(
		r,
		r.asset_path,
		r.load_texture,
		["links343.bin", "lantern376.bin", "shields367.bin", "glass363.bin", "quays347.bin"]
	)
	for b in data["boats"]:
		var ferry
		if b[0] >= 0:
			ferry = r.marine_traffic.hulls[int(b[0])]
			ferry.mesh = null
		else:
			ferry = Node3D.new()
			r.add_child(ferry)
			ferry.position = Vector3(b[1], 0., b[2])
			ferry.rotation.y = b[3]
			flotilla.append([ferry, b[4]])
			hazards.append([Vector2(b[1], b[2]), b[3], Vector2(4.21, 13.85)])
		r.film_traffic.loader.install(ferry, r.asset_path, r.load_texture, ["river347.bin", "river429.bin"])
		var n = b[5]
		for sx in [-1., 1.]:
			paint_name(r, ferry, Vector3(sx * 3.568, 1.02, 9.807), sx * PI * .5, n, .00548, Color("f9f8ed"))
		paint_name(r, ferry, Vector3(0., 1.576, 13.214), .0, n, .00529, Color("1a2228"))
		paint_name(r, ferry, Vector3(0., 1.974, -13.088), PI, n, .00535, Color("1a2228"))
	for row in data["stops"]:
		piers.append([Vector2(row[0], row[1]), row[2], Vector2(row[3], row[4])])
	people = ShaderMaterial.new()
	people.shader = load("res://shaders/concourse.gdshader")
	people.set_shader_parameter("tailoring", r.load_texture("passengers.png"))
	footfall_material = ShaderMaterial.new()
	footfall_material.shader = load("res://shaders/footfall.gdshader")
	footfall_material.render_priority = -3
	footfall_quad = PlaneMesh.new()
	footfall_quad.size = Vector2(2.28, 1.674)
	moor(r)
	berth_hulls = preload("res://scripts/harbour/marinas.gd").install(r, yacht_finish)
	r.waterfront.heat = null
	r.waterfront.chart = null
	models(r)
	var tally = 0
	# Offline spacing keeps stationary pairs clear of walking lanes.
	# Double precision for all original collision rectangles and headings.
	var f = FileAccess.open(r.asset_path("passage.bin"), FileAccess.READ)
	for j in f.get_32():
		deck_outline.append(Vector2(f.get_double(), f.get_double()))
	for j in f.get_32():
		var pos = Vector2(f.get_double(), f.get_double())
		var yaw = f.get_double()
		piers.append([pos, yaw, Vector2(f.get_double(), f.get_double())])
	for group_index in f.get_32():
		var g = []
		var count = f.get_32()
		var numbers = f.get_buffer(count * 80).to_float64_array()
		for j in count:
			g.append(numbers.slice(10 * j, 10 * j + 10))
		if not g.is_empty():
			place_footfalls(r, g)
		var bins = [[], [], [], []]
		var previous = -1
		for b in g:
			var age = fractional_part(4.637 * b[6] + b[7] * 16.217)
			var style = 0 if age < .357 else (1 if age < .641 else (2 if age < .862 else 3))
			if style == previous:
				style = (style + 1 + int(b[9] * 2)) % 4
			previous = style
			bins[style].append(b)
		for k in 4:
			if bins[k].is_empty():
				continue
			var first = bins[k][0]
			var choice = fractional_part(first[7] * 5.159 + first[9] * 3.735 + first[6] * 1.479)
			# One four-batch budget for the whole group. Vary the outfit by berth,
			# so a full ferry and a rowing slip need not share a dress code.
			var cut: int = k + 4 if choice < [.567, .386, .366, .496][k] else k
			if first[1] < 1.8:
				cut = [5, 7, 2, 1][k]
			tally += crowd(r, bins[k], cut)


func paint_name(r, deck, p, angle, caption, scale, c):
	r.attach_sign(deck, caption, p, scale, angle)
	var signboard = deck.get_child(-1)
	signboard.double_sided = false
	signboard.layers = 128
	signboard.modulate = c
	signboard.outline_size = 0
	signboard.visibility_range_end = 143.
	signboard.visibility_range_end_margin = 28.


func fractional_part(x):
	return x - floorf(x)


func models(r):
	var f = FileAccess.open(r.asset_path("commuters.bin"), FileAccess.READ)
	for i in 8:
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		var n = f.get_32()
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = f.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2] = f.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM0] = f.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = f.get_buffer(f.get_32() * 4).to_int32_array()
		var lod = {}
		for threshold in [.0076, .0174, .0392, .075, .164]:
			lod[threshold] = f.get_buffer(f.get_32() * 4).to_int32_array()
		var shape = ArrayMesh.new()
		shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lod)
		looks.append(shape)
	assert(f.get_position() == f.get_length())


# Share the walking transform between each pedestrian and their grounding
# quad. Batch all four body styles together for the shadow pass.
func place_footfalls(r, g):
	var units = MultiMesh.new()
	units.transform_format = MultiMesh.TRANSFORM_3D
	units.use_custom_data = true
	units.mesh = footfall_quad
	units.instance_count = g.size()
	var box = AABB(Vector3(g[0][0], g[0][1], g[0][2]), Vector3(.01, .01, .01))
	for j in g.size():
		var b = g[j]
		var p = Vector3(b[0], b[1], b[2])
		var up = Basis(Vector3.UP, b[3])
		units.set_instance_transform(j, Transform3D(up * Basis.from_scale(Vector3(b[4], b[5], b[4])), p))
		units.set_instance_custom_data(j, Color(b[6], b[7], b[8], b[9]))
		box = box.expand(p - up.x * .51 * b[8]).expand(p + up.x * .51 * b[8])
	units.custom_aabb = box.grow(1.62)
	var contacts = MultiMeshInstance3D.new()
	contacts.name = "Pavement"
	contacts.multimesh = units
	contacts.layers = 2
	contacts.material_override = footfall_material
	contacts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contacts.visibility_range_end = 211.
	contacts.visibility_range_end_margin = 32.
	r.add_child(contacts)


func crowd(r, g, style):
	var units = MultiMesh.new()
	units.transform_format = MultiMesh.TRANSFORM_3D
	units.use_custom_data = true
	units.mesh = looks[style]
	units.instance_count = g.size()
	var box = AABB(Vector3(g[0][0], g[0][1], g[0][2]), Vector3(.01, .01, .01))
	for j in g.size():
		var b = g[j]
		var p = Vector3(b[0], b[1], b[2])
		var up = Basis(Vector3.UP, b[3])
		var xf = Transform3D(up * Basis.from_scale(Vector3(b[4], b[5], b[4])), p)
		units.set_instance_transform(j, xf)
		units.set_instance_custom_data(j, Color(b[6], b[7], b[8], b[9]))
		box = box.expand(p - up.x * .51 * b[8]).expand(p + up.x * .51 * b[8] + Vector3(0., 2., 0.))
	units.custom_aabb = box.grow(.65)
	var travellers = MultiMeshInstance3D.new()
	travellers.name = "Boardwalk"
	travellers.multimesh = units
	travellers.material_override = people
	travellers.layers = 128
	travellers.visibility_range_end = 436.
	travellers.visibility_range_end_margin = 75.
	r.add_child(travellers)
	return g.size()


func tick(t):
	if people == null:
		return
	people.set_shader_parameter("seconds", t)
	footfall_material.set_shader_parameter("seconds", t)
	yacht_finish.set_shader_parameter("seconds", t)
	for f in flotilla:
		var phase = f[1] + 1.74 * t
		f[0].position.y = .043 * sin(phase)
		f[0].rotation.x = .0055 * cos(phase + .141)
		f[0].rotation.z = .0096 * cos(.73 * phase)


func meets(q):
	if (
		q.x > -567.
		and q.x < -400.
		and q.y > -948.
		and q.y < -856.
		and Geometry2D.is_point_in_polygon(q, deck_outline)
	):
		return true
	for h in hazards:
		var d = q - h[0]
		if d.length_squared() > 268.:
			continue
		d = d.rotated(h[1]).abs()
		if d.x < h[2].x and d.y < h[2].y:
			return true
	for h in piers:
		var d = q - h[0]
		if d.length_squared() > 4600.:
			continue
		d = d.rotated(h[1]).abs()
		if d.x < h[2].x and d.y < h[2].y:
			return true
	return false


var yacht_finish
var berth_hulls


func moor(r):
	var f = FileAccess.open(r.asset_path("yards358.bin"), FileAccess.READ)
	yacht_finish = ShaderMaterial.new()
	yacht_finish.shader = preload("res://shaders/mooring.gdshader")
	yacht_finish.set_shader_parameter("harbour", r.water.get_shader_parameter("waves"))
	r.waterfront.glass.append(yacht_finish)
	r.waterfront.blocks.append(yacht_finish)
	var hulls = []
	while f.get_position() < f.get_length():
		var kind = f.get_32()
		assert(kind == hulls.size())
		f.get_32()
		f.get_float()
		var n = f.get_32()
		var k = f.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = f.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM0] = f.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
		var shell = ArrayMesh.new()
		shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		shell.surface_set_material(0, yacht_finish)
		hulls.append(shell)
	var paints = [
		Color("ffffff"), Color("eee1d2"), Color("26455b"), Color("55767d"), Color("b85b3c"), Color("8a9293")
	]
	for manifest in ["boats358.json", "boats385.json", "boats372.json"]:
		var rows = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path(manifest)))
		var sections = {}
		for data in rows:
			var a = int(data[0])
			var bin = Vector3i(a, floori(data[1] / 172.), floori(data[2] / 172.))
			if not sections.has(bin):
				sections[bin] = []
			sections[bin].append(data)
			var w = [2.74, 2.57, 2.12][a]
			var h = [7.63, 6.66, 5.212][a]
			hazards.append([Vector2(data[1], data[2]), data[3], Vector2(w, h) * data[4]])
		for k in sections:
			var mult = MultiMesh.new()
			mult.transform_format = MultiMesh.TRANSFORM_3D
			mult.use_custom_data = true
			mult.mesh = hulls[k.x]
			mult.instance_count = sections[k].size()
			for j in mult.instance_count:
				var data = sections[k][j]
				var mat = paints[int(data[6])].srgb_to_linear()
				mat.a = data[5]
				mult.set_instance_transform(
					j,
					Transform3D(
						Basis(Vector3.UP, data[3]).scaled(Vector3.ONE * data[4]), Vector3(data[1], .0, data[2])
					)
				)
				mult.set_instance_custom_data(j, mat)
			var buoys = MultiMeshInstance3D.new()
			buoys.name = "Cruising"
			buoys.multimesh = mult
			buoys.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			buoys.extra_cull_margin = 1.1
			buoys.layers = 1
			buoys.visibility_range_end = 975.
			buoys.visibility_range_end_margin = 104.
			r.add_child(buoys)
