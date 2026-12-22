extends RefCounted
## Berth groups share the six detailed hulls, the moving sea level and the
## same sky texture as the wider harbour. Collision lives in substructure
## and uses the exact authored footprints, independent of visibility.
const COLOURS = [
	"fffcf6",
	"eee8da",
	"f2f1ec",
	"cad5db",
	"e1e4dd",
	"fefeff",
	"b43731",
	"22435f",
	"163447",
	"476465",
	"78948c",
	"3c474b",
	"d1b07b",
	"343b43",
	"9daba9"
]


static func load_hulls(r, paint):
	var ships = []
	var f = FileAccess.open(r.asset_path("drydock.bin"), FileAccess.READ)
	if f.get_buffer(4).get_string_from_ascii() != "YDS1":
		push_error("Damaged berth meshes")
		return ships
	for index in f.get_32():
		var model = f.get_32()
		var n = f.get_32()
		var l = f.get_32()
		var count = f.get_32()
		assert(model == index)
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		arrays[Mesh.ARRAY_CUSTOM0] = f.get_buffer(n * 4)
		arrays[Mesh.ARRAY_INDEX] = f.get_buffer(l * 4).to_int32_array()
		var levels = {}
		for j in count:
			var threshold = f.get_float()
			var size = f.get_32()
			levels[threshold] = f.get_buffer(size * 4).to_int32_array()
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], levels)
		mesh.surface_set_material(0, paint)
		ships.append(mesh)
	assert(f.get_position() == f.get_length())
	return ships


static func install(r, paint):
	var ships = load_hulls(r, paint)
	if ships.size() != 6:
		return
	var rows = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("marinas.json")))
	rows.append_array(
		JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("marinabays.json")))
	)
	rows.append_array(
		JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("yachtclub.json")))
	)
	populate(r, ships, rows)
	return ships


static func populate(r, ships, rows):
	var buckets = {}
	for data in rows:
		var key = Vector3i(int(data[0]), floori(data[1] / 166.), floori(data[2] / 166.))
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(data)
	for key in buckets:
		var group = buckets[key]
		var m = MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		m.mesh = ships[key.x]
		m.instance_count = group.size()
		for j in group.size():
			var d = group[j]
			var size = Vector3(d[5], sqrt(d[4] * d[5]), d[4])
			var basis = Basis(Vector3.UP, d[3]) * Basis.from_scale(size)
			var c = Color(COLOURS[int(d[7])]).srgb_to_linear()
			c.a = d[6]
			m.set_instance_custom_data(j, c)
			m.set_instance_transform(j, Transform3D(basis, Vector3(d[1], 0., d[2])))
		var batch = MultiMeshInstance3D.new()
		batch.name = "HarbourBoats"
		batch.multimesh = m
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		batch.extra_cull_margin = 1.145
		batch.visibility_range_end = [1320., 1580., 996., 1780., 1240., 1460.][key.x]
		batch.visibility_range_end_margin = 81.
		batch.layers = 1
		r.add_child(batch)


static func refit(r, ships):
	# Called once after the course selector has shifted any moorings across
	# the start lane. The physics keeps its original anchors, scale and yaw.
	if ships == null or ships.size() != 6:
		return
	var fleet = []
	var seed = RandomNumberGenerator.new()
	seed.seed = 448804
	for row in r.moored:
		var unit = row[0]
		var scale0 = absf(unit.scale.x)
		var k = [1, 1, 1, 0, 1, 4, 2, 1, 5, 1, 0, 1][seed.randi_range(0, 11)]
		var length = scale0 * [.877, .955, 1.082, .48, .87, .856][k]
		var beam = scale0 * [.879, .973, 1.037, .523, .877, .904][k]
		unit.hide()
		var c = [0, 0, 1, 2, 4, 5, 7, 8, 9, 11, 13, 14][seed.randi_range(0, 11)]
		fleet.append([k, row[1].x, row[1].y, unit.rotation.y, length, beam, seed.randf_range(.0, 12.), c])
	var low = INF
	var high = -INF
	for i in r.manly_anchorage.size():
		var unit = r.manly_anchorage[i]
		var m = r.manly_moorings[i]
		var k = [2, 1, 5, 1, 2, 1, 0][i % 7]
		if i % 8 == 2:
			k = 4
		var c = [0, 1, 2, 0, 4, 5, 7, 0, 8, 9, 0, 0, 11, 14][seed.randi_range(0, 13)]
		var length = m[3] * [.884, .97, 1.075, .455, .879, .862][k]
		var beam = m[3] * [.911, .946, 1.031, .494, .891, .931][k]
		unit.hide()
		fleet.append([k, m[0], m[1], m[2], length, beam, seed.randf_range(.0, 10.), c])
		low = minf(low, m[0])
		high = maxf(high, m[0])
	if fleet.size() > 0:
		populate(r, ships, fleet)
