extends RefCounted
## Waterfront, west to east. Only hide the old individual building surfaces
## that now share a volume with a new one. Independent of gameplay collision.
var patches = {}
var sills = {}
var coast = preload("res://scripts/harbour/distance_water.gd").new()
var ledges = {}
var mats = {}
var glass = []
var blocks = []
var assembly
var city
var heat
var boards
var relief
var age
var wood
var rooms
var dining_atlas
var apartment_atlas
var stone
var rock
var brick
var skin
var chart
var load_map
var files = [
	"slope515.bin",
	"high514.bin",
	"landing513.bin",
	"park512.bin",
	"dawes434.bin",
	"murray433.bin",
	"fascia432.bin",
	"crowns431.bin",
	"towers340.bin",
	"palms410.bin",
	"east409.bin",
	"lower408.bin",
	"terraces407.bin",
	"vault406.bin",
	"alfred405.bin",
	"gateway404.bin",
	"quarter403.bin",
	"cahill402.bin",
	"ferries401.bin",
	"tall399.bin",
	"opt398.bin",
	"quay397.bin",
	"stores396.bin",
	"park395.bin",
	"dawes393.bin",
	"granite392.bin",
	"lattice391.bin",
	"hick388.bin",
	"apart387.bin",
	"sheds386.bin",
	"rigging438.bin",
	"apron385.bin",
	"cutaway383.bin",
	"walama382.bin",
	"riprap381.bin",
	"landings377.bin",
	"lime376.bin",
	"sussex374.bin",
	"aquatic372.bin",
	"annex370.bin",
	"yards369.bin",
	"museum367.bin",
	"murray366.bin",
	"terrace363.bin",
	"lumiere361.bin",
	"forum360.bin",
	"pontoon358.bin",
	"cockle357.bin",
	"park356.bin",
	"cove342.bin",
	"span351.bin",
	"approach353.bin",
	"ribbon354.bin",
	"freeway355.bin",
	"dressing.bin",
	"navy014.bin"
]


func open(read: Callable):
	var coast = FileAccess.open(read.call("bank346.bin"), FileAccess.READ)
	while coast.get_position() < coast.get_length():
		var id = coast.get_32()
		var old = coast.get_32()
		var n = coast.get_32()
		var k = coast.get_32()
		var p = coast.get_buffer(n * 12).to_vector3_array()
		var c = coast.get_buffer(n * 3)
		var colour = PackedColorArray()
		for i in n:
			colour.append(Color8(c[3 * i], c[3 * i + 1], c[3 * i + 2]).srgb_to_linear())
		ledges[id] = [old, p, colour, coast.get_buffer(k * 4).to_int32_array()]
	var src = FileAccess.open(read.call("cut339.bin"), FileAccess.READ)
	while src.get_position() < src.get_length():
		var id = src.get_32()
		var n = src.get_32()
		var k = src.get_32()
		patches[id] = [n, src.get_buffer(k * 4).to_int32_array()]
	# The residential mask also has reduced index sets. A retired triangle
	# must stay retired when a distant camera switches to its lower LOD.
	var file = FileAccess.open(read.call("sill.bin"), FileAccess.READ)
	for i in file.get_32():
		var id = file.get_32()
		var levels = {}
		for j in file.get_32():
			var d = file.get_float() * .42
			var count = file.get_32()
			levels[d] = file.get_buffer(count * 4).to_int32_array()
		sills[id] = levels


func fix(sequence: int, a, lods):
	if ledges.has(sequence):
		var shore = ledges[sequence]
		assert(shore[0] == a[Mesh.ARRAY_VERTEX].size())
		ledges.erase(sequence)
		# The coastal remesh starts with the retained face list. A wharf
		# shared by a beach and a new pier has already had its cuts applied.
		if patches.has(sequence):
			assert(patches[sequence][0] == shore[0])
			patches.erase(sequence)
		lods.clear()
		a[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX] + shore[1]
		a[Mesh.ARRAY_COLOR] = a[Mesh.ARRAY_COLOR] + shore[2]
		a[Mesh.ARRAY_INDEX] = shore[3]
		return not shore[3].is_empty()
	if not patches.has(sequence):
		return true
	var row = patches[sequence]
	if row[0] != a[Mesh.ARRAY_VERTEX].size():
		push_error("Waterfront topology error in group " + str(sequence))
		return true
	patches.erase(sequence)
	lods.clear()
	if sills.has(sequence):
		lods.merge(sills[sequence])
		sills.erase(sequence)
	a[Mesh.ARRAY_INDEX] = row[1]
	return not row[1].is_empty()


func add_material(k):
	if mats.has(k):
		return
	var mat = ShaderMaterial.new()
	if k < 40:
		mat.shader = preload("res://shaders/building_shell.gdshader")
	elif k >= 50:
		mat.shader = preload("res://shaders/glaze.gdshader")
		mat.set_shader_parameter("radar", city)
		var label = 1 if k in [80, 56, 53] else (2 if k in [79, 55, 73, 78] else (3 if k in [57, 51] else 0))
		mat.set_shader_parameter(
			"suites", dining_atlas if label == 1 else (apartment_atlas if label == 2 else rooms)
		)
		mat.set_shader_parameter("suite_type", label)
		mat.set_shader_parameter("panorama", heat)
		glass.append(mat)
	else:
		mat.shader = preload("res://shaders/frontage.gdshader")
		if k == 41:
			glass.append(mat)
		mat.set_shader_parameter("red", brick)
		mat.set_shader_parameter("boards", boards)
		mat.set_shader_parameter("relief", relief)
		mat.set_shader_parameter("age", age)
		mat.set_shader_parameter("stone", stone)
		mat.set_shader_parameter("metal", skin)
		mat.set_shader_parameter("granite", rock)
	mat.set_shader_parameter("kind", k)
	mats[k] = mat
	assembly.library[k] = mat
	blocks.append(mat)


func install(parent, read: Callable, load_texture: Callable):
	if not ledges.is_empty():
		push_error("Missing terrain " + str(ledges))
	if not patches.is_empty():
		push_error("Unmatched patches " + str(patches.keys()))
	assembly = preload("res://scripts/harbour/foreshore.gd").new()
	load_map = load_texture
	rooms = load_texture.call("rooms364.jpg")
	dining_atlas = load_texture.call("dining.png")
	apartment_atlas = load_texture.call("apartments.png")
	wood = parent.roof_texture
	boards = load_texture.call("wood_planks_grey_diff_2k.jpg")
	relief = load_texture.call("wood_planks_grey_nor_gl_2k.jpg")
	age = load_texture.call("wood_planks_grey_rough_2k.jpg")
	brick = parent.brick_texture
	rock = load_texture.call("granite_wall_diff_2k.jpg")
	skin = load_texture.call("metal_plate_02_diff_2k.jpg")
	stone = load_texture.call("sandstone_blocks_04_diff_1k.jpg")
	var base = Image.create_from_data(
		3072, 3072, false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(read.call("radar339.bin"))
	)
	base.generate_mipmaps()
	city = ImageTexture.create_from_image(base)
	parent.surfaces["Buildings"].set_shader_parameter("city_survey", city)
	var strand = ShaderMaterial.new()
	strand.shader = preload("res://shaders/bridge_cables.gdshader")
	assembly.library[33] = strand
	mats[33] = strand
	blocks.append(strand)
	for k in [29, 30, 31, 32]:
		var fair = ShaderMaterial.new()
		fair.shader = preload("res://shaders/lido.gdshader")
		fair.set_shader_parameter("kind", k)
		fair.set_shader_parameter("stone", stone)
		assembly.library[k] = fair
		mats[k] = fair
		blocks.append(fair)
	for k in range(35, 60):
		add_material(k)
	add_material(73)
	add_material(78)
	add_material(79)
	add_material(80)
	add_material(89)
	add_material(91)
	var topaz_glass = ShaderMaterial.new()
	topaz_glass.shader = preload("res://shaders/opera_glass.gdshader")
	topaz_glass.set_shader_parameter("panorama", heat)
	mats[91] = topaz_glass
	assembly.library[91] = topaz_glass
	blocks.append(topaz_glass)
	glass.append(topaz_glass)
	var navy_surface = ShaderMaterial.new()
	navy_surface.shader = preload("res://shaders/garden_island.gdshader")
	assembly.library[197] = navy_surface
	add_material(92)
	var tile = ShaderMaterial.new()
	tile.shader = preload("res://shaders/ceramic.gdshader")
	tile.set_shader_parameter("panorama", heat)
	assembly.library[90] = tile
	mats[90] = tile
	blocks.append(tile)
	glass.append(tile)
	var traffic = ShaderMaterial.new()
	traffic.shader = preload("res://shaders/expressway.gdshader")
	blocks.append(traffic)
	mats[74] = traffic
	assembly.library[74] = traffic
	var oxides = load_texture.call("metal_plate_02_nor_gl_2k.jpg")
	var ashlar = load_texture.call("old_sandstone_02_nor_gl_2k.jpg")
	var worn = load_texture.call("old_sandstone_02_diff_2k.jpg")
	var lime = load_texture.call("rock_pitted_mossy_diff_1k.jpg")
	var grit = load_texture.call("rock_pitted_mossy_nor_gl_1k.jpg")
	var marine = load_texture.call("mossy_sandstone_diff_2k.jpg")
	var wall = load_texture.call("mossy_sandstone_nor_gl_2k.jpg")
	var sward = load_texture.call("aerial_grass_rock_diff_1k.jpg")
	var plinth = ShaderMaterial.new()
	plinth.shader = preload("res://shaders/podium.gdshader")
	plinth.set_shader_parameter("aggregate", rock)
	plinth.set_shader_parameter("veins", worn)
	plinth.set_shader_parameter("age", marine)
	plinth.set_shader_parameter("cut", ashlar)
	mats[93] = plinth
	assembly.library[93] = plinth
	blocks.append(plinth)
	for k in [84, 85]:
		var bed = ShaderMaterial.new()
		bed.shader = preload("res://shaders/bennelong.gdshader")
		bed.set_shader_parameter("kind", k)
		bed.set_shader_parameter("grit", worn)
		bed.set_shader_parameter("relief", ashlar)
		bed.set_shader_parameter("chips", lime)
		bed.set_shader_parameter("pits", grit)
		bed.set_shader_parameter("strata", marine)
		bed.set_shader_parameter("moss", wall)
		bed.set_shader_parameter("sward", sward)
		assembly.library[k] = bed
		mats[k] = bed
		blocks.append(bed)
	for k in range(69, 73):
		var patina = ShaderMaterial.new()
		patina.shader = preload("res://shaders/foundry.gdshader")
		patina.set_shader_parameter("kind", k)
		if k == 70:
			patina.set_shader_parameter("pennant_atlas", load_texture.call("pennants.png"))
		patina.set_shader_parameter("ore", skin)
		patina.set_shader_parameter("grit", worn)
		patina.set_shader_parameter("lime", lime)
		patina.set_shader_parameter("salt", grit)
		patina.set_shader_parameter("lichen", marine)
		patina.set_shader_parameter("rock", wall)
		patina.set_shader_parameter("pine", boards)
		patina.set_shader_parameter("bark", relief)
		patina.set_shader_parameter("cast", oxides)
		patina.set_shader_parameter("grain", ashlar)
		mats[k] = patina
		assembly.library[k] = patina
		blocks.append(patina)
	for k in range(75, 78):
		var facade = ShaderMaterial.new()
		facade.shader = (
			preload("res://shaders/atrium.gdshader") if k == 75 else preload("res://shaders/soffit.gdshader")
		)
		facade.set_shader_parameter("kind", k)
		if k == 75:
			facade.set_shader_parameter("radar", city)
			glass.append(facade)
		blocks.append(facade)
		assembly.library[k] = facade
		mats[k] = facade
	for k in [87, 88]:
		var granite = ShaderMaterial.new()
		granite.shader = preload("res://shaders/patina.gdshader")
		granite.set_shader_parameter("part", k - 86)
		granite.set_shader_parameter("scan", rock)
		granite.set_shader_parameter("fine", load_texture.call("granite_wall_nor_gl_2k.jpg"))
		assembly.library[k] = granite
	var net = ShaderMaterial.new()
	net.shader = preload("res://shaders/chainwire.gdshader")
	assembly.library[86] = net
	for k in [82, 83]:
		var arch = ShaderMaterial.new()
		arch.shader = (
			preload("res://shaders/aviary.gdshader") if k == 83 else preload("res://shaders/sailcloth.gdshader")
		)
		if k == 82:
			arch.set_shader_parameter("kind", k)
		assembly.library[k] = arch
		blocks.append(arch)
	# Ground maps are shared across all four deck batches.
	for row in [[94, 97, "asphalt_02"], [95, 95, "herringbone_brick_03"]]:
		var material = ShaderMaterial.new()
		material.shader = preload("res://shaders/paving.gdshader")
		material.set_shader_parameter("ground", load_texture.call(row[2] + "_diff_2k.jpg"))
		material.set_shader_parameter("relief", load_texture.call(row[2] + "_nor_gl_1k.jpg"))
		material.set_shader_parameter("variation", load_texture.call(row[2] + "_rough_1k.jpg"))
		material.set_shader_parameter("wash", stone)
		material.set_shader_parameter("kind", row[0])
		assembly.library[row[0]] = material
		if row[0] != row[1]:
			var street = material.duplicate()
			street.set_shader_parameter("kind", row[1])
			assembly.library[row[1]] = street
			var plaza = material.duplicate()
			plaza.set_shader_parameter("kind", 96)
			plaza.set_shader_parameter("ground", rock)
			plaza.set_shader_parameter("relief", ashlar)
			assembly.library[96] = plaza
	coast.load_index(read.call("quay444.bin"))
	coast.load_index(read.call("quay507.bin"))
	coast.load_index(read.call("quay516.bin"))
	coast.load_index(read.call("quay730.bin"))
	assembly.detail = coast
	assembly.install(parent, read, load_texture, files)
	assert(coast.records.is_empty())
	# Legacy fixed names are now printed surfaces in letterpress.bin.
	# Moving vessel labels remain attached to their original parents.


func light(lamp, sky, dusk, t):
	if mats.has(84):
		mats[84].set_shader_parameter("seconds", t)
	if mats.has(93):
		mats[93].set_shader_parameter("seconds", t)
	if mats.has(74):
		mats[74].set_shader_parameter("seconds", t)
	if mats.has(69):
		for k in range(69, 73):
			mats[k].set_shader_parameter("seconds", t)
	if sky == null:
		return
	if heat != sky:
		heat = sky
		if mats.has(49):
			mats[49].set_shader_parameter("panorama", heat)
		for mat in glass:
			mat.set_shader_parameter("panorama", heat)
	var dir = lamp.global_basis.z.normalized()
	var v = Vector4(dir.x, dir.y, dir.z, float(dusk))
	if v == chart:
		return
	chart = v
	for s in blocks:
		s.set_shader_parameter("sunward", v)
