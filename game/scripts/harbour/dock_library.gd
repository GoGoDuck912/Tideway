extends RefCounted
## Decode gear.bin once. The group IDs are also the lookup keys for the
## authored LOD index lists. Keep each group's vertices in file order.
const BATCHED = [
	"Term1121",
	"Term2121",
	"Term3121",
	"Term4121",
	"Term5121",
	"Term6121",
	"Jetty72",
	"Point72",
	"Hall72",
	"Apron72",
	"Covered72",
	"Fenders72",
	"Towers72",
	"Light72",
	"Park72",
	"Portal72",
	"Guest0116",
	"Guest1116",
	"Guest2116",
	"Guest3116",
	"Pier115",
	"Gang115",
	"Swift114",
	"Float114",
	"Phillip105",
	"Commuter103",
	"Viaduct103",
	"Glass103",
	"Figs103",
	"Lift103",
	"Walker0101",
	"Walker1101",
	"Walker2101",
	"Walker3101",
	"Fair101",
	"Shed101",
	"Collaroy100",
	"Friend100",
	"Lobby100",
	"Pile100",
	"Terminal",
	"QuayEast",
	"Apron98",
	"Harbour98",
	"WhiteShip",
	"Rivercat",
	"Friendship",
	"Victor",
	"Liner",
	"Terrace73",
	"Wharf66",
	"Wharf69",
	"Queue69",
	"Supply70",
	"Rail70",
	"Tour68",
	"Deck68",
	"Barque",
	"Bay68",
	"Grey68",
	"Express78"
]
const DOCK = preload("res://shaders/dock.gdshader")
const CAFE = preload("res://shaders/dock_cafe.gdshader")
const BATCH = preload("res://shaders/dock_batch.gdshader")


## The two UV channels carry linear RGB on batched meshes. Combining paint
## colours this way allows a single material submission per surface.
class Surface:
	var mesh: ArrayMesh
	var material: ShaderMaterial
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var red_green := PackedVector2Array()
	var blue := PackedVector2Array()

	func _init(target: ArrayMesh, coating: ShaderMaterial):
		mesh = target
		material = coating

	func append(points: PackedVector3Array, directions: PackedVector3Array, faces: PackedInt32Array, colour: Color):
		var base := vertices.size()
		vertices.append_array(points)
		normals.append_array(directions)
		for i in faces.size():
			faces[i] += base
		indices.append_array(faces)
		var uv := PackedVector2Array()
		uv.resize(points.size())
		uv.fill(Vector2(colour.r, colour.g))
		red_green.append_array(uv)
		uv.fill(Vector2(colour.b, 0.))
		blue.append_array(uv)

	func commit(r, key: String):
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_TEX_UV] = red_green
		arrays[Mesh.ARRAY_TEX_UV2] = blue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], r.detail_levels(key, arrays))
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


var block_base: Texture2D
var block_normal: Texture2D
var block_rough: Texture2D


func install(r):
	block_base = r.load_texture("red_sandstone_tiles_diff_2k.jpg")
	block_normal = r.load_texture("red_sandstone_tiles_nor_gl_2k.jpg")
	block_rough = r.load_texture("red_sandstone_tiles_rough_2k.jpg")
	var surfaces: Dictionary[String, Surface] = {}
	var file := FileAccess.open(r.asset_path("gear.bin"), FileAccess.READ)
	var end := file.get_length()
	while file.get_position() < end:
		var group := file.get_buffer(16).get_string_from_ascii()
		var code := file.get_buffer(6).get_string_from_ascii()
		var n := file.get_32()
		var k := file.get_32()
		var points := file.get_buffer(n * 12).to_vector3_array()
		var directions := file.get_buffer(n * 12).to_vector3_array()
		var indices := file.get_buffer(k * 4).to_int32_array()
		if group == "QuayEast" and code in ["745339", "718338", "344819", "829740", "4c6a28"]:
			# Leave the south arcade open. Keep index ranges and LOD correspondence.
			for i in points.size():
				var p := points[i]
				if p.z > 15. and p.z < 116.:
					p.x += 53.
					points[i] = p
		if not r.kit.has(group):
			r.kit[group] = ArrayMesh.new()
		var mesh: ArrayMesh = r.kit[group]
		var window := group == "Tour68" and code == "236059"
		var paint := Color("d1d6d9" if group == "Liner" and code == "19273d" else code)
		if group in BATCHED and not window:
			# The glazing tint is independent of the per-vertex paint colour.
			var key := group + str(code in ["236059", "406362"])
			if not surfaces.has(key):
				surfaces[key] = Surface.new(mesh, dock(r, group, code, true))
			surfaces[key].append(points, directions, indices, paint.srgb_to_linear())
			continue

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = directions
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material: Material
		if window:
			var glass := ShaderMaterial.new()
			glass.shader = preload("res://shaders/saloon.gdshader")
			glass.set_shader_parameter("environment", r.skies[0])
			material = glass
		elif uses_dock(group):
			material = dock(r, group, code, false)
		else:
			material = standard(group, code, paint)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)

	for key in surfaces:
		var batch: Surface = surfaces[key]
		batch.commit(r, key)
		if key == "Linerfalse":
			r.liner_material = batch.material


func standard(group: String, code: String, paint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = paint
	if group == "Flybridge96" and code == "f7f5ee":
		mat.emission_enabled = true
		mat.emission = Color(.17, .17, .16)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = .61 if code in ["7d8d95", "18313e"] else .09
	mat.roughness = .21 if code in ["7d8d95", "18313e", "f74313", "e0e6df"] else .52
	return mat


func uses_dock(group: String) -> bool:
	return (
		group.begins_with("Term")
		or group.ends_with("116")
		or group.ends_with("115")
		or group.ends_with("114")
		or group.ends_with("105")
		or group.ends_with("103")
		or group.ends_with("101")
		or group.ends_with("100")
		or group.ends_with("98")
		or group in ["Gate82", "Rail81"]
		or group.ends_with("78")
		or group.ends_with("74")
		or group.ends_with("73")
		or group.ends_with("72")
		or (
			group
			in [
				"Terminal",
				"Liner",
				"QuayEast",
				"Rivercat",
				"WhiteShip",
				"Wharf66",
				"Friendship",
				"Victor",
				"Barque",
				"Deck68",
				"Tour68",
				"Bay68",
				"Grey68",
				"Wharf69",
				"Queue69",
				"Sail69",
				"Supply70",
				"Rail70",
				"Cabin70",
				"Bow70",
				"WhiteSail70"
			]
		)
	)


func dock(r, group: String, code: String, batched: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	# Only the cafe canopy needs cutouts. Opaque piers keep early depth testing.
	mat.shader = BATCH if batched else (CAFE if group == "Cafe78" else DOCK)
	if not batched:
		mat.set_shader_parameter("paint", Color("d1d6d9" if group == "Liner" and code == "19273d" else code))
	mat.set_shader_parameter("is_express", group == "Express78")
	mat.set_shader_parameter("is_moored", group in ["Launch78", "Sloop78", "Cutter78", "Cruise78"])
	mat.set_shader_parameter("is_landing", group == "Landing74")
	if group == "Gate82" and code in ["f8ce47", "17264a"]:
		r.awning_materials.append(mat)
	mat.set_shader_parameter("is_south_gate", group == "Gate82")
	mat.set_shader_parameter("is_cafe", group == "Cafe78")
	if group == "Cafe78":
		r.cafe_materials.append(mat)
	if group in ["Gate82", "Cafe78"]:
		r.side_materials.append(mat)
	mat.set_shader_parameter("is_fore_rail", group == "Rail81")
	mat.set_shader_parameter("is_park", group == "Grove78")
	mat.set_shader_parameter("is_launch_deck", group == "Apron78")
	mat.set_shader_parameter("is_flag", group == "Ensign74")
	mat.set_shader_parameter("is_wooden", group == "Landing74" and code in ["eeeef1", "b2aba4", "afa8a3", "857d72"])
	mat.set_shader_parameter(
		"is_beam", group == "Landing74" and code in ["857d72", "944d32", "543b2b", "8e6046", "302a2a"]
	)
	mat.set_shader_parameter("is_fairlight", group == "Emerald74")
	mat.set_shader_parameter("liner", group == "Liner")
	mat.set_shader_parameter("is_supply_boat", group == "Supply70")
	mat.set_shader_parameter("is_rail", group == "Rail70")
	mat.set_shader_parameter("is_western_pier", group.ends_with("72"))
	mat.set_shader_parameter("is_pier", group in ["Fenders72", "Jetty72", "Point72", "Hall72", "Apron72"])
	mat.set_shader_parameter("is_doorway", group == "Portal72")
	mat.set_shader_parameter("watsons", group == "Wharf69")
	mat.set_shader_parameter("is_green_ferry", code in ["236059", "406362"])
	mat.set_shader_parameter("is_pontoon", group in ["Apron98", "Pile100"])
	mat.set_shader_parameter("is_guest", group.begins_with("Guest"))
	mat.set_shader_parameter("is_passenger", group.begins_with("Walker") or group.begins_with("Guest"))
	mat.set_shader_parameter(
		"terminal_section",
		(
			{
				"Tour68": 13,
				"Pier115": 10,
				"Swift114": 9,
				"Float114": 11,
				"Phillip105": 6,
				"Viaduct103": 1,
				"Glass103": 2,
				"Figs103": 3,
				"Lift103": 4,
				"QuayEast": 5,
				"Lobby100": 7,
				"Shed101": 8
			}
			. get(group, 0)
		)
	)
	mat.set_shader_parameter("is_ferry_neighbour", group == "Friend100")
	mat.set_shader_parameter("is_pile", group == "Pile100")
	mat.set_shader_parameter("is_ferry_deck", group == "Fair101")
	mat.set_shader_parameter("is_gangway", group == "Gang115")
	mat.set_shader_parameter(
		"is_quay_ferry", group in ["Victor", "Friendship", "Rivercat", "Collaroy100", "Friend100"]
	)
	mat.set_shader_parameter("scaffold", group.begins_with("Term"))
	mat.set_shader_parameter("harbour_lighting", r.skies[0])
	mat.set_shader_parameter("pores", r.tour_surface)
	if group == "QuayEast":
		mat.set_shader_parameter("block_base", block_base)
		mat.set_shader_parameter("block_normal", block_normal)
		mat.set_shader_parameter("block_rough", block_rough)
	return mat
