extends RefCounted
var types = []
var material = ShaderMaterial.new()


func load_cars(read: Callable, day, source = "waratah390.bin"):
	if not types.is_empty():
		return
	var src = FileAccess.open(read.call(source), FileAccess.READ)
	material.shader = preload("res://shaders/waratah.gdshader")
	material.set_shader_parameter("day", day)
	while src.get_position() < src.get_length():
		var id = src.get_32()
		src.get_32()
		src.get_float()
		var n = src.get_32()
		var k = src.get_32()
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = src.get_buffer(n * 12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = src.get_buffer(n * 12).to_vector3_array()
		arr[Mesh.ARRAY_TEX_UV] = src.get_buffer(n * 8).to_vector2_array()
		arr[Mesh.ARRAY_CUSTOM0] = src.get_buffer(n * 4)
		arr[Mesh.ARRAY_INDEX] = src.get_buffer(k * 4).to_int32_array()
		var part = ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		part.surface_set_material(0, material)
		assert(id == types.size())
		types.append(part)


func carriages(parent: Node3D, count: int, at_quay = false):
	var fleet = []
	for j in count:
		var pivot = Node3D.new()
		pivot.name = "EMU" + str(j)
		var shell = MeshInstance3D.new()
		shell.mesh = types[int(j == 0 or j == count - 1)]
		if j == count - 1:
			shell.rotation.y = PI
		shell.visibility_range_end = 1950
		shell.visibility_range_end_margin = 180
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		parent.add_child(pivot)
		pivot.add_child(shell)
		if at_quay:
			pivot.rotation.y = PI * .5
			pivot.position = Vector3(20.37 * (count - 1 - j), -2.109, 0)
		fleet.append(pivot)
	return fleet


func advance(seconds, dusk):
	material.set_shader_parameter("seconds", seconds)
	material.set_shader_parameter("night", float(dusk))
