extends RefCounted
## Silver gulls. Each flight is on a loop over open water. Both cameras
## see the same birds through geometry, including the articulated wings.
var mats = []
var rig
var flocks = []


func install(r):
	var file = FileAccess.open(r.asset_path("silver411.bin"), FileAccess.READ)
	file.seek(12)
	var n = file.get_32()
	var ni = file.get_32()
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = file.get_buffer(n * 12).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = file.get_buffer(n * 12).to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = file.get_buffer(n * 8).to_vector2_array()
	var c = file.get_buffer(n * 4)
	var color = PackedColorArray()
	color.resize(n)
	for i in n:
		color[i] = Color8(c[i * 4], c[i * 4 + 1], c[i * 4 + 2]).srgb_to_linear()
	a[Mesh.ARRAY_COLOR] = color
	a[Mesh.ARRAY_INDEX] = file.get_buffer(ni * 4).to_int32_array()
	rig = ArrayMesh.new()
	rig.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var rng = RandomNumberGenerator.new()
	rng.seed = 15364798
	# xx, height, zz, direction (clockwise from east), crossing, birds,
	# radius along, signed across, velocity, distance between neighbours
	for b in [
		[-1367, 5.41, 1631, .16, 42.86, 4, 28, 22, 8.75, 2.98],
		[-1373, 9.6, 1684, 2.79, 49.94, 3, 37, -20, 9.75, 5.82],
		[-1421, 10.7, 1501, .075, 25.21, 2, 46, -23, 10.7, 7.4],
		[-1482, 9.24, 1292, -.45, 35.71, 4, 33, -23, 9.6, 3.86],
		[-1432, 16.52, 1191, -2.12, 42.96, 5, 31, -20, 10.3, 4.91],
		[-1513, 27.41, 686, .369, 48.55, 4, 48, 39, 11.46, 5.6],
		[-1486, 5.21, 239, -1.726, 56.11, 3, 54, 39, 9.15, 3.97],
		[-1356, 5.66, -191, 2.743, 63.82, 5, 56, 36, 8.2, 4.77],
		[-1195, 18.3, -395, .08, 39.71, 7, 75, -49, 11.97, 4.56],
		[-946, 40.63, -473, 2.78, 42.97, 4, 50, -38, 9.98, 5.69],
		[-768, 11.06, -355, -2.32, 38.15, 5, 65, 39, 10.64, 5.19],
		[-594, 14.36, -570, 1.445, 56.46, 6, 83, 73, 10.26, 6.16],
		[-479, 37.8, -345, -.233, 61.32, 4, 51, -57, 8.21, 5.91],
		[-394, 6.57, -284, 1.571, 62.98, 3, 47, 54, 9.75, 7.53],
		[-206, 14.6, -126, 2.067, 70.61, 4, 38, 37, 10.26, 6.38],
		[-126, 7.09, -59, 1.29, 71.65, 5, 40, 31, 10.34, 3.97],
		[-361, 23.64, 14, .13, 81.41, 4, 38, -52, 8.6, 6.26],
		[-380, 9.25, 213, .263, 82.17, 7, 55, 39, 11.1, 3.65],
		[-389, 7.58, 384, 3.08, 83.596, 2, 33, 27, 8.61, 3.21],
		[-321, 35.41, 339, 3.19, 85.11, 6, 54, 50, 10.5, 4.08],
		[288, 33.24, -135, 1.614, 92.54, 7, 63, -38, 12.51, 6.43],
		[165, 12.68, -117, 1.11, 89.61, 5, 41, 34, 10.32, 6.56],
		[1275, 8.8, -221, 1.11, 26.14, 5, 47, 41, 9.51, 5.99],
		[3236, 12.8, -405, -2.72, 41.6, 7, 51, 54, 10.1, 3.617],
		[5730, 17.1, -5329, 1.42, 52.1, 7, 35, -48, 9.21, 4.3]
	]:
		var mat = ShaderMaterial.new()
		mat.shader = preload("res://shaders/silver.gdshader")
		var move = Vector2(cos(b[3]), sin(b[3]))
		var offset = Vector2(-move.y, move.x)
		mat.set_shader_parameter("direction", move)
		mat.set_shader_parameter("reach", Vector4(b[6], b[7], b[4], b[8]))
		var birds = MultiMesh.new()
		birds.transform_format = MultiMesh.TRANSFORM_3D
		birds.use_custom_data = true
		birds.mesh = rig
		birds.instance_count = b[5]
		for k in b[5]:
			var lead = (k - .5 * (b[5] - 1.) + rng.randf_range(-.24, .24)) * b[9]
			birds.set_instance_transform(k, Transform3D.IDENTITY)
			birds.set_instance_custom_data(
				k, Color(lead, rng.randf_range(-2.77, 3.11), rng.randf_range(-1., 1.), rng.randf_range(-1., 1.))
			)
		var flock = MultiMeshInstance3D.new()
		flock.name = "SilverGulls" + str(mats.size() + 1)
		flock.multimesh = birds
		var half = Vector3(maxf(b[6], absf(b[7])) + 7., 4., maxf(b[6], absf(b[7])) + 7.)
		var extent = AABB(Vector3(offset.x, .0, offset.y) * b[7] - half, 2. * half)
		birds.custom_aabb = extent
		flock.custom_aabb = extent
		flock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flock.position = Vector3(b[0], b[1], b[2])
		flock.material_override = mat
		flock.visibility_range_end = 610.
		flock.visibility_range_end_margin = 16.
		r.add_child(flock)
		mats.append(mat)
		flocks.append(flock)


func update(seconds):
	for m in mats:
		m.set_shader_parameter("seconds", seconds)
