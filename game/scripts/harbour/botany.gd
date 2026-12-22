extends RefCounted
## Rigid tree stem + light-baked branches arranged in depth. No camera-facing rotation.
var trees = []
var distant_trees = []
var branch = []
var last = -99.
var last_wind = -1.


func install(r):
	var stem = FileAccess.open(r.asset_path("bole868.bin"), FileAccess.READ)
	var f = FileAccess.open(r.asset_path("crowns349.bin"), FileAccess.READ)
	var field = FileAccess.open(r.asset_path("canopy504.bin"), FileAccess.READ)
	assert(field.get_length() == 3 * 1536 * 1536 * 4)
	var bark = ShaderMaterial.new()
	bark.shader = preload("res://shaders/bark.gdshader")
	bark.set_shader_parameter("noise_tex", r.waterfront.stone)
	for species in 3:
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		var n = f.get_32()
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = f.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_CUSTOM0] = f.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = f.get_buffer(f.get_32() * 4).to_int32_array()
		var lod = {}
		for t in [.00277, .0092]:
			lod[t] = f.get_buffer(f.get_32() * 4).to_int32_array()
		lod[.0401] = stem.get_buffer(stem.get_32() * 4).to_int32_array()
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lod)
		mesh.surface_set_material(0, bark)
		var slices = f.get_buffer(16 * 4 * 8 * 4).to_float32_array()
		var pos = PackedVector3Array()
		var normals = PackedVector3Array()
		var uv = PackedVector2Array()
		var indices = PackedInt32Array()
		for j in 64:
			var ix = j * 8
			pos.append(Vector3(slices[ix], slices[ix + 1], slices[ix + 2]))
			normals.append(Vector3(slices[ix + 3], slices[ix + 4], slices[ix + 5]))
			uv.append(Vector2(slices[ix + 6], slices[ix + 7]))
			if j % 4 == 0:
				for k in [0, 1, 2, 0, 2, 3]:
					indices.append(j + k)
		var cards = []
		cards.resize(Mesh.ARRAY_MAX)
		cards[Mesh.ARRAY_VERTEX] = pos
		cards[Mesh.ARRAY_NORMAL] = normals
		cards[Mesh.ARRAY_TEX_UV] = uv
		cards[Mesh.ARRAY_INDEX] = indices
		var foliage = ShaderMaterial.new()
		foliage.shader = preload("res://shaders/leaves.gdshader")
		foliage.set_shader_parameter("branches", r.load_texture("crown349_%d.png" % species))
		foliage.set_shader_parameter("variety", species)
		var bent = Image.create_from_data(1536, 1536, false, Image.FORMAT_RGBA8, field.get_buffer(1536 * 1536 * 4))
		bent.generate_mipmaps()
		foliage.set_shader_parameter("canopy", ImageTexture.create_from_image(bent))
		r.waterfront.blocks.append(foliage)
		branch.append(foliage)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cards)
		mesh.surface_set_material(1, foliage)
		trees.append(mesh)
		# Shore stands away from the Quay have a finer cull grid. Use a
		# lightweight wood model and the same 16 depth sections in stereo.
		var ext = ArrayMesh.new()
		a[Mesh.ARRAY_INDEX] = lod[.00277]
		ext.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {.0145: lod[.0092], .0418: lod[.0401]})
		ext.surface_set_material(0, bark)
		ext.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cards)
		ext.surface_set_material(1, foliage)
		distant_trees.append(ext)
	assert(f.get_position() == f.get_length())
	var total = 0
	for path in [
		"garden515.json",
		"nest514.json",
		"grove506.json",
		"dawes434.json",
		"walk349.json",
		"palms410green.json",
		"east409green.json",
		"lower408green.json",
		"alfred405green.json",
		"cahill402green.json",
		"tall399green.json",
		"opt398green.json",
		"quay397green.json",
		"stores396green.json",
		"park395green.json",
		"tree393.json",
		"green388.json",
		"roof387.json",
		"walk385.json",
		"back383.json",
		"walama382.json",
		"chips381.json",
		"lime376.json",
		"ramp374.json",
		"eucalypt372.json",
		"drives367.json",
		"gardens363.json",
		"jardin361.json",
		"green360.json",
		"leaf357.json",
		"approach353.json",
		"low355.json"
	]:
		var data = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path(path)))
		for cell in data:
			plant(r, cell, path == "grove506.json" or path == "garden515.json")
			total += cell.size()
	preload("res://scripts/harbour/tussocks.gd").new().install(r)


func plant(r, data, beyond = false):
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = (distant_trees if beyond else trees)[int(data[0][0])]
	mm.instance_count = data.size()
	for j in data.size():
		var b = data[j]
		var p = Vector3(b[1], b[2], b[3])
		var rot = Basis(Vector3.UP, b[4]) * Basis(Vector3.FORWARD, b[5])
		var scale = Basis.from_scale(Vector3(b[6], b[7], b[8]))
		mm.set_instance_transform(j, Transform3D(rot * scale, p))
		mm.set_instance_custom_data(j, Color(b[9], b[10], b[11], 1.))
	var draw = MultiMeshInstance3D.new()
	draw.name = "Saltwind"
	draw.multimesh = mm
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	draw.layers = 1
	draw.visibility_range_end = 1124. if beyond else 1475.
	draw.visibility_range_end_margin = 160.
	r.add_child(draw)


func move(t, breeze = 1.):
	if not is_equal_approx(last_wind, breeze):
		for leaf in branch:
			leaf.set_shader_parameter("branch_wind", breeze)
		last_wind = breeze
	if is_equal_approx(last, t):
		return
	last = t
	for leaf in branch:
		leaf.set_shader_parameter("seconds", t)
