extends RefCounted
## Each route has a strip of exact survey positions at equal station intervals.
## Only the shared time and lighting change per frame, including reflections.
var lanes = []
var palette = []
var rng = RandomNumberGenerator.new()
var vehicle_count = 0
var coaches = []


func install(parent, models, colours, read):
	palette = colours
	var f = FileAccess.open(read.call("suburban.bin"), FileAccess.READ)
	for kind in 3:
		var n = f.get_32()
		var k = f.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_CUSTOM0] = f.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
		var coach = ArrayMesh.new()
		coach.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		coaches.append(coach)
	var paths = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("crossings.json")))
	for d in paths:
		rng.seed = bytes_to_seed(d.name)
		lay(parent, d, models)


func bytes_to_seed(tag: String):
	return tag.hash() + 288716


func lay(parent, d, models):
	var mat = ShaderMaterial.new()
	mat.shader = (
		preload("res://shaders/suburban.gdshader")
		if d.mode == "train"
		else preload("res://shaders/causeway.gdshader")
	)
	var points = d.p
	var length = 0.
	var image = Image.create_empty(points.size(), 1, false, Image.FORMAT_RGBAF)
	var previous = Vector3.ZERO
	var bounds = AABB()
	for i in points.size():
		var p = points[i]
		var v = Vector3(p[0], p[1], p[2])
		image.set_pixel(i, 0, Color(v.x, v.y, v.z, p[3]))
		if i > 0:
			length += v.distance_to(previous)
			bounds = bounds.expand(v)
		else:
			bounds = AABB(v, Vector3.ZERO)
		previous = v
	bounds = bounds.grow(27.)
	mat.set_shader_parameter("run_length", length)
	mat.set_shader_parameter("sections", points.size() - 1)
	mat.set_shader_parameter("road_profile", ImageTexture.create_from_image(image))
	var span = length if d.mode == "cars" else maxf(length + 35., d.spacing)
	mat.set_shader_parameter("service_length", span)
	lanes.append(mat)
	if d.mode == "train":
		trains(parent, d, mat, bounds, length)
		return
	var rows = [[], [], [], [], []]
	for lane in d.lanes:
		var shift = lane[0]
		var speed = lane[1]
		var count = maxi(1, roundi(length / d.spacing * rng.randf_range(.81, 1.17))) if d.mode == "cars" else 1
		var first = rng.randf_range(0., span)
		if d.mode == "bus":
			first = length * (.651 if speed > 0. else .159) - speed * 73.1
		for i in count:
			var position = (
				fposmod(first + (i + rng.randf_range(-.247, .247)) * span / count, span) if count > 1 else first
			)
			var chance = rng.randf()
			var family = 0 if chance < .424 else 1 if chance < .78 else 2 if chance < .931 else 4
			if d.mode == "bus" or (chance > .969 and absf(shift) > 3.6):
				family = 3
			var paint = Color(palette[rng.randi() % palette.size()])
			if family == 3:
				paint = Color("3986af")
			elif family >= 2 and rng.randf() > .38:
				paint = Color("ebebea")
			var shape = rng.randf_range(.956, 1.043) if family != 3 else 1.
			rows[family].append([paint.srgb_to_linear(), Color(shift, speed, position, shape)])
	for family in rows.size():
		if rows[family].size() > 0:
			batch(parent, d.name + str(family), models[family], rows[family], bounds, mat)


func trains(parent, d, mat, bounds, length):
	var groups = [[], [], []]
	for lane in d.lanes:
		var speed = lane[1]
		# At a 73.1 s survey photograph, one consist is on the crossing.
		# The two directions continue on independent, staggered headways.
		var reference = (length * .5 + 66.) if speed > .0 else (length * .5 + 919.)
		var distance = 0.
		var last = 0.
		for index in 8:
			var kind = [0, 1, 2, 1, 1, 2, 1, 0][index]
			var long = 20. if kind == 0 else 19.393
			if index > 0:
				distance += (long + last) * .5 + .219
			var start = reference - speed * 73.1 - signf(speed) * distance
			var car = Color(lane[0], speed, start, float(index + 1) * (-1. if index == 7 else 1.))
			groups[kind].append([Color.WHITE, car])
			last = long
	for i in 3:
		batch(parent, "DoubleDeck%d" % i, coaches[i], groups[i], bounds, mat)


func batch(parent, tag, model, instances, bounds, mat):
	var m = MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = model
	m.custom_aabb = bounds
	m.instance_count = instances.size()
	for j in instances.size():
		m.set_instance_transform(j, Transform3D.IDENTITY)
		m.set_instance_color(j, instances[j][0])
		m.set_instance_custom_data(j, instances[j][1])
	vehicle_count += instances.size()
	var node = MultiMeshInstance3D.new()
	node.name = tag
	node.multimesh = m
	node.custom_aabb = bounds
	node.material_override = mat
	node.visibility_range_end = 1710.
	node.visibility_range_end_margin = 145.
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	parent.add_child(node)


func drive(t: float, light: float):
	for m in lanes:
		m.set_shader_parameter("seconds", t)
		m.set_shader_parameter("lamps", light)
