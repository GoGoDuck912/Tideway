extends RefCounted
## Bridge geometry stays in east/up/south coordinates. Arch, monumental
## piers and main deck use fixed silhouettes at every draw distance.
var flag_material = ShaderMaterial.new()
var rod_material = ShaderMaterial.new()
var surfaces = {}
var road = preload("res://scripts/harbour/commute.gd").new()


func install(parent, loader, load_texture):
	road.install(parent, loader)
	var stream = FileAccess.open(loader.call("harbour_span.bin"), FileAccess.READ)
	var stone = load_texture.call("granite_wall_diff_2k.jpg")
	var stone_n = load_texture.call("granite_wall_nor_gl_2k.jpg")
	var steel = load_texture.call("metal_plate_02_diff_2k.jpg")
	var steel_n = load_texture.call("metal_plate_02_nor_gl_2k.jpg")
	var pieces = 0
	var triangles = 0
	flag_material.shader = preload("res://shaders/ensigns.gdshader")
	rod_material.shader = preload("res://shaders/suspenders.gdshader")
	surfaces[4] = rod_material
	surfaces[5] = flag_material
	while stream.get_position() < stream.get_length():
		var tag = stream.get_32()
		var lod = stream.get_float()
		var n = stream.get_32()
		var k = stream.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = stream.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = stream.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM0] = stream.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = stream.get_buffer(k * 4).to_int32_array()
		var p = MeshInstance3D.new()
		p.name = "HarbourSpan%d" % pieces
		p.mesh = ArrayMesh.new()
		p.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if not surfaces.has(tag):
			var mat = ShaderMaterial.new()
			mat.shader = preload("res://shaders/patina.gdshader")
			mat.set_shader_parameter("part", tag)
			mat.set_shader_parameter("scan", stone if tag in [1, 2] else steel)
			mat.set_shader_parameter("fine", stone_n if tag in [1, 2] else steel_n)
			surfaces[tag] = mat
		p.material_override = surfaces[tag]
		p.visibility_range_end = lod
		p.visibility_range_end_margin = 45. if lod > 0 else 0.
		p.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			if lod <= 0. and tag in [0, 1, 2, 3, 6, 8]
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		p.extra_cull_margin = 3.
		parent.add_child(p)
		pieces += 1
		triangles += k / 3


func advance(t: float, night: bool, cloud: float):
	road.drive(t, night, cloud)
	flag_material.set_shader_parameter("seconds", t)
	rod_material.set_shader_parameter("brightness", (.77 if night else 1.) * (1. - .24 * cloud))
