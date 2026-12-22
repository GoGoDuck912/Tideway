extends RefCounted


# Wind-bent blade clusters. LOD retains connected tips, not a cross plane.
func install(r):
	var f = FileAccess.open(r.asset_path("tufts509.bin"), FileAccess.READ)
	var grass = ShaderMaterial.new()
	grass.shader = preload("res://shaders/matrush.gdshader")
	var bed = []
	for kind in f.get_32():
		var n = f.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TANGENT] = f.get_buffer(n * 16).to_float32_array()
		a[Mesh.ARRAY_TEX_UV] = f.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM0] = f.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = f.get_buffer(f.get_32() * 4).to_int32_array()
		var lod = {}
		for step in [.0286, .073, .171]:
			lod[step] = f.get_buffer(f.get_32() * 4).to_int32_array()
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lod)
		mesh.surface_set_material(0, grass)
		bed.append(mesh)
	var total = 0
	for patch in f.get_32():
		var kind = f.get_32()
		var count = f.get_32()
		var plant_instances = MultiMesh.new()
		plant_instances.transform_format = MultiMesh.TRANSFORM_3D
		plant_instances.mesh = bed[kind]
		plant_instances.use_custom_data = true
		plant_instances.instance_count = count
		plant_instances.buffer = f.get_buffer(count * 64).to_float32_array()
		var leaves = MultiMeshInstance3D.new()
		leaves.name = "Tussock%d" % patch
		leaves.multimesh = plant_instances
		leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		leaves.visibility_range_end = 381.
		leaves.visibility_range_end_margin = 46.
		leaves.extra_cull_margin = .147
		leaves.lod_bias = .816
		leaves.layers = 129
		r.add_child(leaves)
		total += count
	assert(f.get_position() == f.get_length())
