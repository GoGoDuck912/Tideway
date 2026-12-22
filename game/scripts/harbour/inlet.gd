extends RefCounted
var leisure = preload("res://scripts/harbour/promenade.gd").new()


## Packed geographic tiles. The skyline uses one persistent set of meshes,
## including the indices for the mirrored view. Fine layers contain their
## own independent Zstd blocks. As the rider approaches, stage them well
## before the first possible visible frame. Teleports flush synchronously.
class Patch:
	var slot := 0
	var kind := 0
	var n := 0
	var k := 0
	var flags := 0
	var rect: AABB
	var reach := .0
	var raw := 0
	var size := 0
	var offset := 0
	var file: FileAccess
	var centre := Vector2.ZERO
	var radius := .0
	var link: GeometryInstance3D
	var request := false
	var threshold := .0
	var key := ""
	var district := ""


var root: Node3D
var materials = {}
var shared = {}
var shelter = {}
var shaded = {}
var textures = {}
var requests = []
var sectors = {}
var active = {}
const CAMERA_PAD = 364.
var last = Vector2(1.e6, 1.e6)
var render = false
const SIDE = 832.
var batches = [
	"fluvial",
	"banksia",
	"frontier",
	"pilasters",
	"podium",
	"oriel",
	"jewel",
	"shingle",
	"understory",
	"eaves",
	"courseside",
	"parabola",
	"towers",
	"lattice",
	"cantilever",
	"approaches",
	"landings",
	"pilings",
	"boatsheds",
	"islandings",
	"shipyard",
	"pontoons",
	"arches",
	"outlet",
	"parkland",
	"raceway",
	"promenades",
	"relics",
	"dalbora",
	"hawser",
	"classics",
	"riverside",
	"rivendell",
	"linley",
	"longueville",
	"anzac",
	"swing",
	"corso",
	"baths",
	"easternships",
	"lantern",
	"tableland",
	"outcrops",
	"capes",
	"talus",
	"booraghee",
	"denison",
	"spring",
	"gardens",
	"raft",
	"lacuna",
	"eastgate",
	"balmain",
	"pont",
	"green",
	"catchment",
	"graving",
	"shelves",
	"revetments",
	"dockhand",
	"rivergate",
	"verge",
	"pavilions",
	"homeside",
	"dayrooms",
	"sundries",
	"lodges",
	"traces",
	"waterside",
	"insets",
	"crystal",
	"topiary",
	"privet",
	"launches",
	"dinghies",
	"tenders",
	"balmoral",
	"fairlight",
	"rowers",
	"mariners",
	"bistros",
	"alluvium",
	"letterpress"
]


func picture(name):
	if not textures.has(name):
		textures[name] = root.load_texture(name)
	return textures[name]


var shadow_map
var shade_grid


func garden_contact():
	var file = FileAccess.open(root.asset_path("returnlight.bin"), FileAccess.READ)
	var w = file.get_32()
	var h = file.get_32()
	var size: int = file.get_32()
	var unit = file.get_32()
	assert(unit == 124)
	var source = Image.create_from_data(256, 128, false, Image.FORMAT_RG8, file.get_buffer(256 * 128 * 2))
	var data = file.get_buffer(size).decompress(w * h * 2, FileAccess.COMPRESSION_ZSTD)
	assert(data.size() == w * h * 2)
	var surface = Image.create_from_data(w, h, false, Image.FORMAT_RG8, data)
	surface.generate_mipmaps()
	shade_grid = ImageTexture.create_from_image(source)
	shadow_map = ImageTexture.create_from_image(surface)
	if root.surfaces.has("Terrain"):
		assign_garden(root.surfaces["Terrain"])


func assign_garden(m):
	m.set_shader_parameter("gardens", shadow_map)
	m.set_shader_parameter("parcels", shade_grid)
	if m.shader.resource_path != "res://shaders/living.gdshader":
		m.set_shader_parameter("lawn_texture", picture("aerial_grass_rock_diff_1k.jpg"))
		m.set_shader_parameter("paving_texture", picture("asphalt_02_diff_2k.jpg"))


func mat(slot):
	if materials.has(slot):
		return materials[slot]
	var m = ShaderMaterial.new()
	match slot:
		0:
			var ground = root.surfaces.get("Terrain", null)
			m.shader = preload("res://shaders/fluvial.gdshader")
			m.set_shader_parameter("panorama", root.west_atlas)
			m.set_shader_parameter("district", picture("riverland.png"))
			m.set_shader_parameter(
				"greens", ground.get_shader_parameter("tex") if ground else picture("aerial_grass_rock_diff_1k.jpg")
			)
			m.set_shader_parameter(
				"coarse",
				(
					ground.get_shader_parameter("sand_texture")
					if ground
					else picture("coast_sand_rocks_02_diff_1k.jpg")
				)
			)
			m.set_shader_parameter("tide", picture("rock_pitted_mossy_diff_1k.jpg"))
			m.set_shader_parameter("weather", picture("rock_pitted_mossy_nor_gl_1k.jpg"))
		8:
			m.shader = preload("res://shaders/waterside.gdshader")
			m.set_shader_parameter("heights", picture("roofline.png"))
			m.set_shader_parameter("rooms", picture("apartments.png"))
			m.set_shader_parameter("finish", root.waterfront.rock)
			m.set_shader_parameter("roofing", root.roof_texture)
			m.set_shader_parameter("metal", root.waterfront.skin)
			m.set_shader_parameter("masonry", root.brick_texture)
			glass(m)
		82:
			m.shader = preload("res://shaders/tidalmud.gdshader")
			m.set_shader_parameter("fines", picture("coast_sand_rocks_02_diff_1k.jpg"))
			m.set_shader_parameter("stone", picture("rock_pitted_mossy_diff_1k.jpg"))
			m.set_shader_parameter("conch", picture("rock_pitted_mossy_nor_gl_1k.jpg"))
		81:
			m.shader = preload("res://shaders/graphics.gdshader")
			m.set_shader_parameter("marquee_atlas", picture("marquees.png"))
			m.set_shader_parameter("signage_texture", picture("prints.jpg"))
			root.waterfront.blocks.append(m)
			if root.waterfront.chart != null:
				m.set_shader_parameter("sunward", root.waterfront.chart)
		80:
			m.shader = preload("res://shaders/living.gdshader")
			m.set_shader_parameter("heights", picture("roofline.png"))
			m.set_shader_parameter("render_sand", picture("white_plaster_02_diff_1k.jpg"))
			m.set_shader_parameter("pits", picture("white_plaster_02_nor_gl_1k.jpg"))
			m.set_shader_parameter("brickwork", root.brick_texture)
			m.set_shader_parameter("boards", root.waterfront.boards)
			m.set_shader_parameter("sandstone", picture("sandstone_blocks_04_diff_1k.jpg"))
			m.set_shader_parameter("tile", root.roof_texture)
			m.set_shader_parameter("interior", picture("apartments.png"))
			m.set_shader_parameter("grass", picture("aerial_grass_rock_diff_1k.jpg"))
			m.set_shader_parameter("hedge_texture", picture("sprig3.jpg"))
			glass(m)
		14:
			m.shader = preload("res://shaders/lamina.gdshader")
			m.set_shader_parameter("standards", picture("standards.png"))
			m.set_shader_parameter("formwork", picture("concrete_wall_009_diff_2k.jpg"))
			m.set_shader_parameter("pits", picture("concrete_wall_009_nor_gl_2k.jpg"))
			m.set_shader_parameter("wash", picture("dirty_concrete_diff_2k.jpg"))
			m.set_shader_parameter("layers", picture("concrete_layers_diff_2k.jpg"))
			m.set_shader_parameter("ferric", picture("rusty_painted_metal_diff_2k.jpg"))
			m.set_shader_parameter("tarmac", picture("asphalt_02_diff_2k.jpg"))
		10:
			m.shader = preload("res://shaders/windbreak.gdshader")
			m.set_shader_parameter("heights", picture("roofline.png"))
			glass(m)
		33:
			m.shader = preload("res://shaders/strata.gdshader")
			m.set_shader_parameter("quartz", picture("rock_face_03_diff_2k.jpg"))
			m.set_shader_parameter("normal_map", picture("rock_face_03_nor_2k.jpg"))
			m.set_shader_parameter("spall", picture("rock_pitted_mossy_diff_1k.jpg"))
			m.set_shader_parameter("grains", picture("rock_pitted_mossy_nor_gl_1k.jpg"))
			m.set_shader_parameter("joints", picture("bedding.png"))
			m.set_shader_parameter("turf", picture("coast_sand_rocks_02_diff_1k.jpg"))
			m.set_shader_parameter("grove_texture", picture("grovebed506.png"))
			m.set_shader_parameter("cover_map", picture("biome140.png"))
		9:
			var ground = root.surfaces.get("Terrain", null)
			m.shader = preload("res://shaders/hardscape.gdshader")
			m.set_shader_parameter(
				"lawns", ground.get_shader_parameter("tex") if ground else picture("aerial_grass_rock_diff_1k.jpg")
			)
			m.set_shader_parameter("heights", picture("roofline.png"))
			m.set_shader_parameter("rooms", picture("dining.png"))
			m.set_shader_parameter("suites", picture("apartments.png"))
			m.set_shader_parameter("sheds", picture("atelier.png"))
			m.set_shader_parameter("aggregate", root.waterfront.rock)
			m.set_shader_parameter("relief", picture("granite_wall_nor_gl_2k.jpg"))
			m.set_shader_parameter("metal", root.waterfront.skin)
			m.set_shader_parameter("grain", root.waterfront.boards)
			m.set_shader_parameter("brick", root.brick_texture)
			m.set_shader_parameter("stone", root.waterfront.stone)
			m.set_shader_parameter("destination", picture("signal.png"))
			m.set_shader_parameter("roofing", root.roof_texture)
			glass(m)
		_:
			push_error("Unknown surface group " + str(slot))
			return StandardMaterial3D.new()
	if slot in [0, 33, 80]:
		assign_garden(m)
	materials[slot] = m
	return m


func glass(m):
	root.waterfront.glass.append(m)
	root.waterfront.blocks.append(m)
	if root.waterfront.heat != null:
		m.set_shader_parameter("panorama", root.waterfront.heat)
	if root.waterfront.chart != null:
		m.set_shader_parameter("sunward", root.waterfront.chart)


func exposure(a):
	if a.slot != 9 or not shelter.has(a.district):
		return mat(a.slot)
	var bounds = shelter[a.district]
	var key = bounds[0]
	if shaded.has(key):
		return shaded[key]
	var m = mat(9).duplicate()
	m.set_shader_parameter("skyline_map", picture("solar_" + key + ".png"))
	m.set_shader_parameter("skyline_limits", Vector4(bounds[1], bounds[2], 1. / bounds[3], 1. / bounds[4]))
	glass(m)
	shaded[key] = m
	return m


func model(slot):
	if shared.has(slot):
		return shared[slot]
	if slot >= 96 and slot <= 99:
		preload("res://scripts/harbour/bower.gd").new().load_beds(shared, root, true)
		return shared[slot]
	if slot >= 90 and slot <= 95:
		preload("res://scripts/harbour/bower.gd").new().load_beds(shared, root)
		return shared[slot]
	if slot >= 15 and slot <= 19:
		return root.harbour_bridge.road.models[slot - 15]
	if slot >= 11 and slot <= 13:
		var shapes = JSON.parse_string(
			FileAccess.get_file_as_string(preload("res://assets.gd").path("shingle.json"))
		)
		var stone = ShaderMaterial.new()
		stone.shader = preload("res://shaders/shingle.gdshader")
		stone.set_shader_parameter("earth", picture("mossy_sandstone_diff_2k.jpg"))
		stone.set_shader_parameter("relief", picture("rock_pitted_mossy_nor_gl_1k.jpg"))
		stone.set_shader_parameter("lichen", picture("rock_pitted_mossy_diff_1k.jpg"))
		for i in 3:
			var a = []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = PackedFloat32Array(shapes[i].v).to_byte_array().to_vector3_array()
			a[Mesh.ARRAY_INDEX] = PackedInt32Array(shapes[i].f)
			var mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mesh.surface_set_material(0, stone)
			shared[i + 11] = mesh
		return shared[slot]
	if slot == 1:
		return root.tree_groves.grove_model
	if slot >= 2 and slot <= 4:
		return root.shore_plants.distant_trees[slot - 2]
	if slot >= 5 and slot <= 7:
		return root.shore_plants.trees[slot - 5]
	push_error("Unknown model " + str(slot))
	return BoxMesh.new()


func install(parent):
	render = DisplayServer.get_name() != "headless"
	if not render:
		return
	root = parent
	garden_contact()
	leisure.install(parent)
	shelter = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("shelter.json")))
	for key in batches:
		open(key)
	for slot in [8, 9, 10, 14, 33, 80, 81, 82]:
		mat(slot)
	model(11)


func sectorize(a: Patch):
	a.threshold = a.reach + a.radius + CAMERA_PAD
	var reach := a.threshold
	var border := reach + .70712 * SIDE
	var x := a.centre.x
	var z := a.centre.y
	for j in range(floori((z - reach) / SIDE), 1 + floori((z + reach) / SIDE)):
		var dy: float = (j + .5) * SIDE - z
		for i in range(floori((x - reach) / SIDE), 1 + floori((x + reach) / SIDE)):
			var dx: float = (i + .5) * SIDE - x
			if dx * dx + dy * dy > border * border:
				continue
			var key: int = i + j * 4096
			if not sectors.has(key):
				sectors[key] = []
			sectors[key].append(a)


func open(key: String):
	var path = root.asset_path(key + ".bin")
	if not FileAccess.file_exists(path):
		push_error("Missing districts in " + key)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file.get_buffer(4).get_string_from_ascii() != "BAY2":
		push_error("Wrong harbour revision " + path)
		return
	var streaming = file.get_32() == 1
	var size: int = file.get_32()
	var stride := file.get_32()
	if size > 100000 or stride != 56:
		push_error("Invalid shoreline directory " + key)
		return
	# Each directory record is fourteen little-endian 32-bit words. Read both
	# typed views once, instead of allocating a buffer for each tile's bounds.
	var length := file.get_length()
	var table := file.get_buffer(stride * size)
	if table.size() != stride * size:
		push_error("Incomplete shoreline directory " + key)
		return
	var integers := table.to_int32_array()
	var floats := table.to_float32_array()
	var cursor := file.get_position()
	for i in size:
		var at: int = i * 14
		var a := Patch.new()
		a.slot = integers[at]
		a.kind = integers[at + 1]
		a.n = integers[at + 2]
		a.k = integers[at + 3]
		a.flags = integers[at + 4]
		var lo := Vector3(floats[at + 5], floats[at + 6], floats[at + 7])
		var hi := Vector3(floats[at + 8], floats[at + 9], floats[at + 10])
		a.rect = AABB(lo, hi - lo)
		a.centre = Vector2(.5 * (lo.x + hi.x), .5 * (lo.z + hi.z))
		a.radius = .5 * Vector2(a.rect.size.x, a.rect.size.z).length()
		a.reach = floats[at + 11]
		a.raw = integers[at + 12]
		a.size = integers[at + 13]
		a.file = file
		a.key = key + str(i)
		a.district = key
		a.offset = cursor
		cursor += a.size
		if (
			a.raw < 0
			or a.raw > 240000000
			or a.size < 0
			or cursor > length
			or a.n < 0
			or a.k < 0
			or a.kind < 0
			or a.kind > 1
			or a.slot < 0
			or a.slot > 2000
		):
			push_error("Invalid tile " + a.key)
			return
		if streaming and a.reach > 0.:
			sectorize(a)
		else:
			build(a)
	if cursor != length:
		push_error("Mismatched harbour length " + key)


func build(a: Patch):
	if is_instance_valid(a.link):
		return
	a.file.seek(a.offset)
	var raw = a.file.get_buffer(a.size).decompress(a.raw, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != a.raw:
		push_error("Truncated tile " + a.key)
		return
	var item
	if a.kind == 0:
		var buf = StreamPeerBuffer.new()
		buf.data_array = raw
		var b = []
		b.resize(Mesh.ARRAY_MAX)
		b[Mesh.ARRAY_VERTEX] = buf.get_data(a.n * 12)[1].to_vector3_array()
		if a.flags & 128:
			b[Mesh.ARRAY_CUSTOM0] = buf.get_data(a.n * 4)[1]
		if a.flags & 256:
			b[Mesh.ARRAY_CUSTOM1] = buf.get_data(a.n * 4)[1]
		if a.flags & 512:
			b[Mesh.ARRAY_NORMAL] = buf.get_data(a.n * 12)[1].to_vector3_array()
		if a.flags & 1024:
			b[Mesh.ARRAY_TEX_UV] = buf.get_data(a.n * 8)[1].to_vector2_array()
		if a.flags & 2048:
			b[Mesh.ARRAY_TEX_UV2] = buf.get_data(a.n * 8)[1].to_vector2_array()
		b[Mesh.ARRAY_INDEX] = buf.get_data(a.k * 4)[1].to_int32_array()
		var lod = {}
		while buf.get_position() + 8 <= a.raw:
			var cutoff = buf.get_float()
			var n = buf.get_u32()
			if n < 3 or n > a.k:
				push_error("Invalid level " + a.key)
				return
			lod[cutoff] = buf.get_data(n * 4)[1].to_int32_array()
		item = MeshInstance3D.new()
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], lod)
		mesh.surface_set_material(0, exposure(a))
		item.mesh = mesh
		item.lod_bias = .77 if a.slot == 0 else 1.
	else:
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = model(a.slot)
		mm.instance_count = a.n
		mm.buffer = raw.to_float32_array()
		item = MultiMeshInstance3D.new()
		item.multimesh = mm
		item.custom_aabb = a.rect
		if a.slot >= 15 and a.slot <= 19:
			item.material_override = root.harbour_bridge.road.at_rest
	item.name = a.key
	item.layers = a.flags & 63
	item.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if (a.flags & 64)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if a.reach > .0:
		item.visibility_range_end = a.reach
		item.visibility_range_end_margin = minf(54., .077 * a.reach)
	root.add_child(item)
	a.link = item
	if a.threshold > .0:
		active[a] = true


func refresh(pos: Vector2):
	if sectors.is_empty():
		return
	leisure.tick(pos, root.clock)
	var d = pos.distance_squared_to(last)
	var hop = d > 154. * 154.
	if d > 81. * 81.:
		last = pos
		var sector = floori(pos.x / SIDE) + 4096 * floori(pos.y / SIDE)
		for a: Patch in sectors.get(sector, []):
			if a.link == null and not a.request and pos.distance_squared_to(a.centre) < a.threshold * a.threshold:
				a.request = true
				requests.append(a)
		for a: Patch in active.keys():
			var gone = a.threshold + 311.
			if pos.distance_squared_to(a.centre) > gone * gone:
				a.link.queue_free()
				a.link = null
				active.erase(a)
	var till = Time.get_ticks_usec() + 1328
	while not requests.is_empty():
		var a: Patch = requests.pop_front()
		a.request = false
		if pos.distance_to(a.centre) > a.threshold + 109.:
			continue
		build(a)
		if not hop and Time.get_ticks_usec() > till:
			break
