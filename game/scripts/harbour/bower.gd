extends RefCounted


# CC0 clumps and hand-built harbour date palms, in four real mesh LODs.
func load_beds(bank, root, extra = false):
	var reader = FileAccess.open(root.asset_path("mangrove.bin" if extra else "bower.bin"), FileAccess.READ)
	for plant in reader.get_32():
		var k = reader.get_32()
		var n = reader.get_32()
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = reader.get_buffer(12 * n).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = reader.get_buffer(12 * n).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV] = reader.get_buffer(8 * n).to_vector2_array()
		arrays[Mesh.ARRAY_CUSTOM0] = reader.get_buffer(4 * n)
		arrays[Mesh.ARRAY_INDEX] = reader.get_buffer(4 * reader.get_32()).to_int32_array()
		var options = {}
		for step in [.0142, .0426, .124]:
			options[step] = reader.get_buffer(4 * reader.get_32()).to_int32_array()
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], options)
		var material = ShaderMaterial.new()
		material.shader = (
			preload("res://shaders/avicennia.gdshader") if extra else preload("res://shaders/arbours.gdshader")
		)
		material.set_shader_parameter("kind", int(k) - 90)
		if extra:
			material.set_shader_parameter("clumps", root.load_texture("crown349_%d.png" % (1 if k == 96 else 2)))
			material.set_shader_parameter("grain", root.waterfront.stone)
			material.set_shader_parameter("fronds", root.load_texture("sprig2.jpg"))
			material.set_shader_parameter("die", root.load_texture("sprig2.png"))
		elif k < 94:
			material.set_shader_parameter("fronds", root.load_texture("sprig%d.jpg" % (k - 90)))
			material.set_shader_parameter("die", root.load_texture("sprig%d.png" % (k - 90)))
		mesh.surface_set_material(0, material)
		bank[k] = mesh
	assert(reader.get_position() == reader.get_length())
