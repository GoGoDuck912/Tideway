extends RefCounted
## All static structures share the same coordinates in both render passes.
var library = {}
var detail = null
var loader


func material(k):
	if library.has(k):
		return library[k]
	var m = ShaderMaterial.new()
	m.shader = load("res://shaders/araucaria.gdshader" if k == 1 else "res://shaders/stone.gdshader")
	m.set_shader_parameter("kind", k)
	if k == 1:
		m.set_shader_parameter("leaf", loader.call("araucaria141.png"))
	else:
		m.set_shader_parameter("grit", loader.call("sandstone_blocks_04_diff_1k.jpg"))
	library[k] = m
	return m


func install(
	parent: Node3D,
	read: Callable,
	load_texture: Callable,
	files = ["araucaria141.bin", "point151.bin", "site154.bin", "east178.bin", "west211.bin", "landing213.bin"],
	layer = 1
):
	loader = load_texture
	var total = 0
	for file in files:
		var src = FileAccess.open(read.call(file), FileAccess.READ)
		var section = 0
		while src.get_position() < src.get_length():
			var kind = src.get_32()
			var shadow = src.get_32()
			var distance = src.get_float()
			var n = src.get_32()
			var k = src.get_32()
			var a = []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = src.get_buffer(n * 12).to_vector3_array()
			a[Mesh.ARRAY_NORMAL] = src.get_buffer(n * 12).to_vector3_array()
			a[Mesh.ARRAY_TEX_UV] = src.get_buffer(n * 8).to_vector2_array()
			a[Mesh.ARRAY_CUSTOM0] = src.get_buffer(n * 4)
			a[Mesh.ARRAY_INDEX] = src.get_buffer(k * 4).to_int32_array()
			var piece = MeshInstance3D.new()
			piece.name = file.get_basename()
			piece.mesh = ArrayMesh.new()
			var data = null
			if detail != null:
				data = detail.take(file, section, kind, n, k)
			section += 1
			piece.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], data[3] if data != null else {})
			# Keep this tint and tideline specific to Bennelong Point.
			var selected = 93 if file == "terraces407.bin" and kind == 40 and library.has(93) else kind
			piece.material_override = material(selected)
			piece.layers = layer
			piece.visibility_range_end = distance
			piece.visibility_range_end_margin = 80.
			piece.cast_shadow = shadow
			parent.add_child(piece)
			if data != null:
				detail.attach(piece, data)
			total += k / 3
