extends RefCounted


## Width, floor pitch and depth are in metres. Share one template for each
## trim, so a new storey doesn't cost a separate submission or a lightmap.
func install(parent: Node3D, read: Callable):
	var input = FileAccess.open(read.call("terraces210.bin"), FileAccess.READ)
	var kit = []
	var paint = ShaderMaterial.new()
	paint.shader = load("res://shaders/terraces.gdshader")
	for j in 4:
		var key = input.get_32()
		assert(j == key)
		input.get_32()
		input.get_float()
		var n = input.get_32()
		var k = input.get_32()
		var parts = []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = input.get_buffer(n * 12).to_vector3_array()
		parts[Mesh.ARRAY_NORMAL] = input.get_buffer(n * 12).to_vector3_array()
		parts[Mesh.ARRAY_TEX_UV] = input.get_buffer(n * 8).to_vector2_array()
		parts[Mesh.ARRAY_CUSTOM0] = input.get_buffer(n * 4)
		parts[Mesh.ARRAY_INDEX] = input.get_buffer(k * 4).to_int32_array()
		var part = ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		part.surface_set_material(0, paint)
		kit.append(part)
	var total = 0
	while input.get_position() < input.get_length():
		var count = input.get_32()
		var kind = input.get_32()
		var bounds = input.get_buffer(24).to_vector3_array()
		var multi = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = kit[kind]
		multi.instance_count = count
		multi.buffer = input.get_buffer(count * 64).to_float32_array()
		var node = MultiMeshInstance3D.new()
		node.name = "Terrace%d" % kind
		node.multimesh = multi
		node.custom_aabb = AABB(bounds[0], bounds[1])
		node.visibility_range_end = [1310., 1880., 1880., 1375.][kind]
		node.visibility_range_end_margin = 100.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Rail caps and soffits disappear into the reflection lobe. Keep the
		# deeper porches and retaining walls in the reflected view.
		node.layers = 1 if kind >= 2 else 2
		parent.add_child(node)
		total += count
