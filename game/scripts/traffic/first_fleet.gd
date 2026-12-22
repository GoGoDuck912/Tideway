extends RefCounted


## Hull stations, side glass, passenger silhouettes, bridge and both ensigns
## are authored in ship space. Use the existing traffic transforms everywhere.
static func load_ferry(r):
	register(r, "fleet533", "Friend100", "First Fleet Class", 0)
	register(r, "fast568", "Express78", "Jetstream", 1)
	register(r, "cove570", "Flybridge96", "Marlow", 2)


static func register(r, key, model, caption, kind):
	var src = FileAccess.open(r.asset_path(key + ".bin"), FileAccess.READ)
	var levels = FileAccess.open(r.asset_path(key + "_lod.bin"), FileAccess.READ)
	var finishes = r.film_traffic.loader.library.duplicate()
	for k in [101, 104]:
		var m = ShaderMaterial.new()
		m.shader = preload("res://shaders/first_fleet.gdshader")
		m.set_shader_parameter("kind", k)
		m.set_shader_parameter("family", kind)
		r.waterfront.glass.append(m)
		r.waterfront.blocks.append(m)
		r.film_traffic.silks.append(m)
		finishes[k] = m
	var combined = ArrayMesh.new()
	var total = 0
	while src.get_position() < src.get_length():
		var k = src.get_32()
		src.get_32()
		src.get_float()
		var n = src.get_32()
		var m = src.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = src.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = src.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = src.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM0] = src.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = src.get_buffer(m * 4).to_int32_array()
		total += m / 3
		if levels.get_32() != k or levels.get_32() != n or levels.get_32() != m:
			push_error("Invalid LOD group in " + key)
			return
		var lods = {}
		for j in levels.get_32():
			var threshold = levels.get_float()
			lods[threshold] = levels.get_buffer(levels.get_32() * 4).to_int32_array()
		combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods)
		combined.surface_set_material(combined.get_surface_count() - 1, finishes[k])
	assert(levels.get_position() == levels.get_length())
	r.kit[model] = combined


static func decorate(r, v):
	for s in [-1., 1.]:
		r.attach_sign(v, "M A N L Y    /    E X P R E S S", Vector3(3.919 * s, 4.712, .08), .01074, PI * .5 * s)
		var fascia = v.get_child(-1)
		fascia.basis = Basis(Vector3.BACK, .237 * s) * fascia.basis
		fascia.modulate = Color("1b5580")
		fascia.double_sided = false
		fascia.outline_size = 0
		fascia.visibility_range_end = 181.
		fascia.visibility_range_end_margin = 13.
		r.attach_sign(v, "J E T S T R E A M", Vector3(4.117 * s, 1.777, 13.406), .00353, s * 1.523)
		var nameplate = v.get_child(-1)
		nameplate.outline_size = 0
		nameplate.double_sided = false
		nameplate.visibility_range_end = 91.
		nameplate.visibility_range_end_margin = 12.
	r.attach_sign(v, "JETSTREAM    /    SYDNEY", Vector3(.0, 1.195, -15.997), .00691, PI)
	var transom = v.get_child(-1)
	transom.outline_size = 0
	transom.visibility_range_end = 121.
	transom.double_sided = false


static func marque(r, v):
	r.attach_sign(v, "M A R L O W", Vector3(.0, 1.359, -9.683), .00626, PI)
	var stern = v.get_child(-1)
	stern.modulate = Color("234365")
	stern.outline_size = 0
	stern.double_sided = false
	stern.visibility_range_end = 110.
	stern.visibility_range_end_margin = 11.
