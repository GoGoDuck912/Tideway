extends RefCounted


## Two relief meshes in the same coordinates as the harbour. The coarse
## level keeps shared tile vertices on the detailed level's boundary.
func install(parent, read, texture):
	var mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/skyline.gdshader")
	mat.set_shader_parameter("panorama", texture)
	var f = FileAccess.open(read.call("outer156.bin"), FileAccess.READ)
	var total = 0
	while f.get_position() < f.get_length():
		var n = f.get_32()
		var k = f.get_32()
		var l = f.get_32()
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		arr[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
		var lo = f.get_buffer(l * 4).to_int32_array()
		var surf = ArrayMesh.new()
		var lod = {}
		if l < k:
			lod[8.7] = lo
		surf.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lod)
		surf.surface_set_material(0, mat)
		var part = MeshInstance3D.new()
		part.mesh = surf
		part.name = "Foothill%d" % total
		part.layers = 1
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(part)
		total += 1
	var skin = ShaderMaterial.new()
	skin.shader = load("res://shaders/suburb.gdshader")
	var brick = BoxMesh.new()
	brick.size = Vector3.ONE
	brick.material = skin
	var field = FileAccess.open(read.call("outer169.bin"), FileAccess.READ)
	var buildings = 0
	while field.get_position() < field.get_length():
		var grade = field.get_32()
		var count = field.get_32()
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = brick
		mm.instance_count = count
		mm.buffer = field.get_buffer(count * 64).to_float32_array()
		var group = MultiMeshInstance3D.new()
		group.name = "Outer%d" % buildings
		group.layers = 16
		group.multimesh = mm
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.visibility_range_end = 15450. if grade == 0 else 11400.
		group.visibility_range_end_margin = 220.
		parent.add_child(group)
		buildings += count
