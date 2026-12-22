extends RefCounted
## Distance along the Bay Run is the common clock for the human pose,
## cadence and the location on the graded path. The animation textures
## store local 3D positions and normals at 32 moments in each cycle.
const route_box = AABB(Vector3(-6992, -2, -96), Vector3(2347, 31, 1913))
const trail_shader = preload("res://shaders/promenade.gdshader")
var samples = PackedFloat32Array()
var n = 0
var unit = 1.
var dist = 1.
var active = []
var previous = Vector2.INF
var previous_t = -1e5
var visible_count = 0
var trail_map: ImageTexture
var origin = Vector2(-5800., 900.)
var count = 0
var tiles = []
var lengths = 0.
var scene


func make_data(file, m, w, h, format = Image.FORMAT_RGBH):
	var raw = file.get_buffer(m * w * h)
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, format, raw))


func install(r):
	if DisplayServer.get_name() == "headless":
		return
	var path = FileAccess.open(preload("res://assets.gd").path("bayrun.bin"), FileAccess.READ)
	if path.get_buffer(4).get_string_from_ascii() != "BRN1":
		return
	n = path.get_32()
	unit = path.get_float()
	dist = n * unit
	var raw = path.get_buffer(n * 16)
	samples = raw.to_float32_array()
	trail_map = ImageTexture.create_from_image(Image.create_from_data(n, 1, false, Image.FORMAT_RGBAF, raw))
	var file = FileAccess.open(preload("res://assets.gd").path("pace.bin"), FileAccess.READ)
	if file.get_buffer(4).get_string_from_ascii() != "RUN2":
		return
	var types = file.get_32()
	var frames = file.get_32()
	for mesh_index in types:
		var k = mesh_index % 4
		var near_field = mesh_index < 4
		var size = file.get_32()
		var indices = file.get_32()
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = file.get_buffer(size * 12).to_vector3_array()
		arr[Mesh.ARRAY_TEX_UV] = file.get_buffer(size * 8).to_vector2_array()
		var pigment = file.get_buffer(size * 4)
		var swatches = PackedColorArray()
		swatches.resize(size)
		for i in size:
			swatches[i] = Color8(pigment[4 * i], pigment[4 * i + 1], pigment[4 * i + 2], pigment[4 * i + 3])
		arr[Mesh.ARRAY_COLOR] = swatches
		arr[Mesh.ARRAY_INDEX] = file.get_buffer(indices * 4).to_int32_array()
		var tex = make_data(file, 6, size, frames * 2)
		var material = ShaderMaterial.new()
		material.shader = trail_shader
		material.set_shader_parameter("surface_map", trail_map)
		material.set_shader_parameter("pose", tex)
		material.set_shader_parameter("moments", frames)
		material.set_shader_parameter("path_step", unit)
		material.set_shader_parameter("mount", k)
		var model = ArrayMesh.new()
		model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var group = MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_custom_data = true
		group.mesh = model
		var people = []
		var num = [25, 24, 34, 46][k]
		var cadence = [3.162, 3.013, 6.371, 1.427][k]
		var random = RandomNumberGenerator.new()
		random.seed = 55889 + k * 93
		for direction in [1., -1.]:
			for i in num:
				var s = dist * (i + random.randf_range(.108, .89)) / num
				var scale = random.randf_range(.913, 1.047) - (.044 if k == 1 else .0)
				var speed = cadence * scale * direction
				people.append(Color(s, speed, random.randf(), scale))
		group.instance_count = people.size()
		group.visible_instance_count = 0
		for i in people.size():
			group.set_instance_transform(i, Transform3D.IDENTITY)
		group.custom_aabb = route_box
		var crowd = MultiMeshInstance3D.new()
		crowd.multimesh = group
		crowd.material_override = material
		crowd.name = ["Runners", "Joggers", "RoadBikes", "Walkers"][k]
		# Retain the same full silhouette in the water only nearby.
		crowd.layers = 1 if near_field else 128
		r.add_child(crowd)
		if near_field:
			count += people.size()
		active.append([group, material, people, near_field])
	assert(file.get_position() == file.get_length())


func tick(pos: Vector2, t: float):
	if active.is_empty():
		return
	var far = abs(pos.x - origin.x) > 1767. or abs(pos.y - origin.y) > 1508.
	if far and visible_count == 0:
		return
	var update = abs(t - previous_t) > .529 or pos.distance_squared_to(previous) > 29. * 29.
	if update:
		visible_count = 0
		previous = pos
		previous_t = t
	for entry in active:
		var crowd: MultiMesh = entry[0]
		if update:
			var on = 0
			if not far:
				for subject: Color in entry[2]:
					var p = posmod(int(floor((subject.r + t * subject.g) / unit)), n) * 4
					var u = samples[p] - pos.x
					var v = samples[p + 2] - pos.y
					var rr = u * u + v * v
					if rr > 411. * 411. or (rr < 96. * 96.) != entry[3]:
						continue
					crowd.set_instance_custom_data(on, subject)
					on += 1
			crowd.visible_instance_count = on
			visible_count += on
		if crowd.visible_instance_count > 0:
			entry[1].set_shader_parameter("instant", t)
