extends RefCounted
## Road traffic is decorative. One instanced draw per body family.
var material = ShaderMaterial.new()
var roads = preload("res://scripts/harbour/causeway.gd").new()
var models = []
var lenses = []
var lanes = []
var smaller = false


func level(compact):
	if compact == smaller:
		return
	smaller = compact
	# Mesh substitution keeps instance colour and animation phase intact.
	for j in lanes.size():
		lanes[j].mesh = lenses[j] if compact else models[j]


var at_rest = ShaderMaterial.new()


func install(parent, read):
	at_rest.shader = preload("res://shaders/parked.gdshader")
	var f = FileAccess.open(read.call("commute.bin"), FileAccess.READ)
	material.shader = preload("res://shaders/commute.gdshader")
	var far_mesh = FileAccess.open(read.call("viaduct.bin"), FileAccess.READ)
	for j in 5:
		var count = far_mesh.get_32()
		var indices = far_mesh.get_32()
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = far_mesh.get_buffer(count * 12).to_vector3_array()
		arr[Mesh.ARRAY_TEX_UV] = far_mesh.get_buffer(count * 8).to_vector2_array()
		arr[Mesh.ARRAY_INDEX] = far_mesh.get_buffer(indices * 4).to_int32_array()
		var model = ArrayMesh.new()
		model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		model.surface_set_material(0, material)
		lenses.append(model)
	assert(far_mesh.get_position() == far_mesh.get_length())
	var rng = RandomNumberGenerator.new()
	rng.seed = 1299385
	var colours = [
		"f0eee5",
		"d6d6d1",
		"878881",
		"24292b",
		"424a56",
		"2c3439",
		"ebebe9",
		"697478",
		"d6dbdb",
		"142137",
		"dededd",
		"b4b5b3",
		"d0c6b1",
		"244664",
		"733336",
		"3e4036",
		"831e18",
		"faf9ed",
		"a7b3b7",
		"b3bebe",
		"204858",
		"908681"
	]
	var rows = [[], [], [], [], []]
	var total = 0
	for lane in 8:
		var centre = (float(lane) - 3.5) * 3.376 + .063
		var span = 1436. + centre * .75
		var count = [42, 47, 41, 39, 34, 35, 42, 41][lane]
		var velocity = [14.5, 16.8, 17.76, 18.4, -18.2, -17.73, -16.21, -14.73][lane]
		var phase = rng.randf_range(0., span)
		for slot in count:
			var u = rng.randf()
			var v = rng.randf()
			var family = 0 if u < .453 else 1 if u < .79 else 2 if u < .966 else 4
			if lane in [0, 7] and (slot % 11 == 0 or u > .955):
				family = 3
			var paint = Color(colours[rng.randi() % colours.size()])
			if family == 3:
				paint = Color("3986af")
			if family >= 2 and family != 3 and v > .44:
				paint = Color("eeeee7")
			var offset = rng.randf_range(-.262, .262)
			var position = fposmod(phase + (slot + offset) * span / count, span)
			rows[family].append(
				[paint.srgb_to_linear(), Color(centre, velocity, position, rng.randf_range(.95, 1.045))]
			)
			total += 1
	for family in 5:
		var n = f.get_32()
		var k = f.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = f.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, material)
		models.append(mesh)
		var traffic = MultiMesh.new()
		traffic.transform_format = MultiMesh.TRANSFORM_3D
		traffic.use_colors = true
		traffic.use_custom_data = true
		traffic.mesh = mesh
		traffic.instance_count = rows[family].size()
		var bounds = AABB(Vector3(-846., 25., -1288.), Vector3(704., 37., 1462.))
		traffic.custom_aabb = bounds
		lanes.append(traffic)
		for j in rows[family].size():
			traffic.set_instance_transform(j, Transform3D.IDENTITY)
			traffic.set_instance_color(j, rows[family][j][0])
			traffic.set_instance_custom_data(j, rows[family][j][1])
		var node = MultiMeshInstance3D.new()
		node.name = "Commuters%d" % family
		node.multimesh = traffic
		node.custom_aabb = bounds
		node.visibility_range_end = 1710.
		node.visibility_range_end_margin = 105.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		parent.add_child(node)
	roads.install(parent, models, colours, read)


func drive(t: float, dusk: bool, storm: float):
	roads.drive(t, maxf(.82 if dusk else .0, .51 * storm))
	material.set_shader_parameter("seconds", t)
	material.set_shader_parameter("lamps", maxf(.82 if dusk else .0, .51 * storm))
