extends RefCounted
## Shared hero geometry, authored in metres. Load a surface once and instance
## it on either vehicle. Only the active sport updates its joint palette.
var path: Callable
var geometry = {}
var fabrics = {}
var skeleton = {}
var pivots = {}
var names = []


func setup(reader: Callable, face_texture: Texture2D):
	path = reader
	portrait = face_texture
	skeleton = JSON.parse_string(FileAccess.get_file_as_string(path.call("figure225.json")))
	for key in skeleton.joints:
		var v = skeleton.joints[key]
		pivots[key] = Vector3(v[0], v[1], v[2])
	names = skeleton.bones
	var patterns = {"weave_map": "knit225.bin", "droplet_map": "rain225.bin"}
	for item in patterns:
		var raw = FileAccess.get_file_as_bytes(path.call(patterns[item]))
		var image = Image.create_from_data(1024, 1024, false, Image.FORMAT_RGBA8, raw)
		image.generate_mipmaps()
		fabrics[item] = ImageTexture.create_from_image(image)


func surface(code: String) -> ArrayMesh:
	if geometry.has(code):
		return geometry[code]
	var asset = ArrayMesh.new()
	var file = FileAccess.open(path.call(code + ".bin"), FileAccess.READ)
	var kinds = []
	while file.get_position() < file.get_length():
		var kind = file.get_16()
		var rigged = file.get_16()
		var n = file.get_32()
		var k = file.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = file.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = file.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = file.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2] = file.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM2] = file.get_buffer(n * 4)
		if code == "face229" and kind == 8:
			a[Mesh.ARRAY_CUSTOM0] = FileAccess.get_file_as_bytes(path.call("facefit325.bin"))
		if rigged:
			a[Mesh.ARRAY_CUSTOM0] = file.get_buffer(n * 4)
			a[Mesh.ARRAY_CUSTOM1] = file.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = file.get_buffer(k * 4).to_int32_array()
		asset.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		kinds.append(kind)
	asset.set_meta("kinds", kinds)
	geometry[code] = asset
	return asset


func cloth():
	var material = ShaderMaterial.new()
	material.shader = preload("res://shaders/compression.gdshader")
	for key in fabrics:
		material.set_shader_parameter(key, fabrics[key])
	return material


func part(
	parent: Node3D, id: String, code: String, material: Material = null, rigged: bool = false
) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	parent.add_child(m)
	m.name = id
	m.layers = 10
	m.mesh = surface(code)
	if material:
		m.material_override = material
	if rigged:
		m.custom_aabb = AABB(Vector3(-1.51, -.85, -1.53), Vector3(3.02, 3.22, 3.31))
	return m


var finishes = {}
var face_map: Texture2D
var portrait: Texture2D


func skin_tiles():
	var file = FileAccess.open(path.call("skin229.bin"), FileAccess.READ)
	var num = file.get_32()
	var ids = file.get_buffer(num * 4).to_int32_array()
	var atlas = Image.create(2048, 2048, false, Image.FORMAT_RGB8)
	for index in ids:
		var tile = Image.create_from_data(64, 64, false, Image.FORMAT_RGB8, file.get_buffer(64 * 64 * 3))
		atlas.blit_rect(tile, Rect2i(0, 0, 64, 64), Vector2i((index % 32) * 64, (index / 32) * 64))
	atlas.generate_mipmaps()
	face_map = ImageTexture.create_from_image(atlas)


func finish(kind: int) -> ShaderMaterial:
	if finishes.has(kind):
		return finishes[kind]
	if not face_map:
		skin_tiles()
	var m = ShaderMaterial.new()
	if kind == 12:
		m.shader = preload("res://shaders/lashes.gdshader")
		finishes[kind] = m
		return m
	if kind in [8, 9, 14]:
		m.shader = preload("res://shaders/complexion.gdshader")
		m.set_shader_parameter("skin_texture", face_map)
		m.set_shader_parameter("face_texture", portrait)
	else:
		m.shader = preload("res://shaders/kit.gdshader")
	m.set_shader_parameter("skin_finish", kind)
	for key in fabrics:
		m.set_shader_parameter(key, fabrics[key])
	finishes[kind] = m
	return m


func equipment(parent, id: String, code: String):
	var m = part(parent, id, code)
	var keys = m.mesh.get_meta("kinds")
	for j in keys.size():
		m.mesh.surface_set_material(j, finish(keys[j]))
	return m


func animate_grip(parent, id: String, code: String) -> MeshInstance3D:
	var m = equipment(parent, id, code)
	var key = code + "-morph"
	if geometry.has(key):
		m.mesh = geometry[key]
		return m
	var shapes = [surface(code + "_open"), surface(code + "_cover"), surface(code + "_press")]
	var closed = m.mesh
	var morph = ArrayMesh.new()
	for label in ["Release", "Standby", "Press"]:
		morph.add_blend_shape(label)
	morph.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for i in closed.get_surface_count():
		var a = closed.surface_get_arrays(i)
		var targets = []
		for shape in shapes:
			var exposed = shape.surface_get_arrays(i)
			var target = []
			target.resize(Mesh.ARRAY_MAX)
			for item in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
				target[item] = exposed[item]
			assert(a[Mesh.ARRAY_VERTEX].size() == exposed[Mesh.ARRAY_VERTEX].size())
			targets.append(target)
		morph.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, targets)
		morph.surface_set_material(i, closed.surface_get_material(i))
	m.mesh = morph
	geometry[key] = morph
	return m


var fibre_map: ImageTexture


func groom(parent: Node3D):
	if not fibre_map:
		var raw = FileAccess.get_file_as_bytes(path.call("fibres271.bin"))
		var image = Image.create_from_data(2048, 1024, false, Image.FORMAT_RGBA8, raw)
		image.generate_mipmaps()
		fibre_map = ImageTexture.create_from_image(image)
	var hair_root = Node3D.new()
	hair_root.name = "Hair"
	parent.add_child(hair_root)
	for k in 3:
		var material = ShaderMaterial.new()
		material.shader = [
			preload("res://shaders/hair.gdshader"),
			preload("res://shaders/roots.gdshader"),
			preload("res://shaders/wisps.gdshader")
		][k]
		material.set_shader_parameter("fibres", fibre_map)
		material.set_shader_parameter("portrait", portrait)
		if k == 1:
			material.render_priority = -2
		if k == 2:
			material.render_priority = -1
		var piece = part(
			hair_root, ["Crown", "Roots", "Wisps"][k], ["hair230", "roots274", "wisps271"][k], material
		)
		if k > 0:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return hair_root


func add_flyaways(parent):
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/filament.gdshader")
	mat.render_priority = 3
	var veil = part(parent, "Flyaways", "filament417", mat)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.extra_cull_margin = .07
	veil.hide()
	return veil


var haircoat: Texture2D


func side_part(parent):
	if not haircoat:
		var data = FileAccess.get_file_as_bytes(path.call("strand287.bin"))
		var field = Image.create_from_data(2048, 2048, false, Image.FORMAT_RGBA8, data)
		field.generate_mipmaps()
		haircoat = ImageTexture.create_from_image(field)
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/part.gdshader")
	mat.set_shader_parameter("haircoat", haircoat)
	mat.render_priority = 2
	var garnish = part(parent, "Side part", "part287", mat)
	garnish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return garnish


# Both riders instance the same optical surfaces. Refresh the reflected
# environment only when the harbour lighting or the weather has changed.
var sunlight = -1
var last_weather = -1.


func portrait_light(game):
	var eye = finishes[9]
	if int(game.dusk) != sunlight:
		sunlight = int(game.dusk)
		eye.set_shader_parameter("harbour", game.skies[sunlight])
		eye.set_shader_parameter("evening", float(sunlight))
	if absf(game.storm - last_weather) > .003:
		last_weather = game.storm
		eye.set_shader_parameter("mist", last_weather)
