extends RefCounted


## Hull clearance remains based on the original shoreline and bathymetry.
func install(parent: Node3D, read: Callable, load_texture: Callable):
	var rock = ShaderMaterial.new()
	rock.shader = load("res://shaders/shelf.gdshader")
	rock.set_shader_parameter("albedo", load_texture.call("shelf149.jpg"))
	rock.set_shader_parameter("detail", load_texture.call("shelf149_n.jpg"))
	rock.set_shader_parameter("sandstone", load_texture.call("rock_face_03_diff_2k.jpg"))
	var src = FileAccess.open(read.call("outcrop149.bin"), FileAccess.READ)
	var n = src.get_32()
	var levels = src.get_32()
	var lod = {}
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = src.get_buffer(n * 12).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = src.get_buffer(n * 12).to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = src.get_buffer(n * 8).to_vector2_array()
	a[Mesh.ARRAY_TANGENT] = src.get_buffer(n * 16).to_float32_array()
	for i in levels:
		var d = src.get_float()
		var idx = src.get_buffer(src.get_32() * 4).to_int32_array()
		if i == 0:
			a[Mesh.ARRAY_INDEX] = idx
		else:
			lod[d] = idx
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lod)
	mesh.surface_set_material(0, rock)
	src = FileAccess.open(read.call("shelves149.bin"), FileAccess.READ)
	var count = 0
	var cells = 0
	while src.get_position() < src.get_length():
		var k = src.get_32()
		var ext = src.get_buffer(24).to_vector3_array()
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = k
		mm.buffer = src.get_buffer(k * 64).to_float32_array()
		var part = MultiMeshInstance3D.new()
		part.name = "Rock%d" % cells
		part.multimesh = mm
		part.lod_bias = .748
		part.custom_aabb = AABB(ext[0], ext[1])
		part.visibility_range_end = 1350.
		part.visibility_range_end_margin = 64.
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(part)
		count += k
		cells += 1
