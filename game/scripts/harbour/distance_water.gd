extends RefCounted
## Visibility on the normal camera, reflected camera and in the rear mirrors.
## Main geometry stays unchanged at close range. Distant index ranges are
## selected from projected pixel width by the engine, per view and FOV.
const DETAIL = 128
const MIRROR = 256
const HULL = 512
var records = {}
var panels = []
var tint = ShaderMaterial.new()
var depth = StandardMaterial3D.new()
var active = true
var inherited = false


func load_index(file):
	var src = FileAccess.open(file, FileAccess.READ)
	# Never advance a file cursor inside a debug-only assertion.
	if not src or src.get_length() < 12 or src.get_32() != 0xD11D0444:
		push_error("Missing or incompatible shoreline geometry index")
		return
	var n = src.get_32()
	var bytes = src.get_32()
	if n < 1 or n > 8192 or bytes < 4 or bytes > 536870912:
		push_error("Invalid shoreline geometry sizes")
		return
	var data = StreamPeerBuffer.new()
	data.data_array = src.get_buffer(src.get_length() - 12).decompress(bytes, FileAccess.COMPRESSION_DEFLATE)
	if data.get_size() != bytes:
		push_error("Truncated shoreline geometry")
		return
	tint.shader = preload("res://shaders/silhouette.gdshader")
	depth.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in n:
		var key = data.get_data(data.get_u32())[1].get_string_from_ascii()
		var index = data.get_u32()
		var tag = data.get_u32()
		var vertices = data.get_u32()
		var elements = data.get_u32()
		var lod = {}
		for j in data.get_u32():
			var cutoff = data.get_float()
			var amount = data.get_u32()
			lod[cutoff] = data.get_data(amount * 4)[1].to_int32_array()
		var nv = data.get_u32()
		var ni = data.get_u32()
		var ar = []
		ar.resize(Mesh.ARRAY_MAX)
		ar[Mesh.ARRAY_VERTEX] = data.get_data(nv * 12)[1].to_vector3_array()
		ar[Mesh.ARRAY_CUSTOM0] = data.get_data(nv * 4)[1]
		ar[Mesh.ARRAY_INDEX] = data.get_data(ni * 4)[1].to_int32_array()
		records[key + ":" + str(index)] = [tag, vertices, elements, lod, ar]
	assert(data.get_position() == bytes)


func take(file, index, tag, n, k):
	var key = file + ":" + str(index)
	if not records.has(key):
		return null
	var row = records[key]
	records.erase(key)
	if row[0] != tag or row[1] != n or row[2] != k:
		push_error("Wrong detail data for " + key)
		return null
	return row


func attach(piece, row):
	var pane = MeshInstance3D.new()
	pane.name = "Reflect"
	pane.mesh = ArrayMesh.new()
	pane.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, row[4])
	pane.layers = MIRROR
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.material_override = tint
	pane.visibility_range_end = piece.visibility_range_end
	pane.visibility_range_end_margin = piece.visibility_range_end_margin
	piece.layers = DETAIL
	piece.add_child(pane)
	if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return
	var shadow = MeshInstance3D.new()
	shadow.name = "Caster"
	shadow.layers = 1
	shadow.mesh = pane.mesh
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.material_override = depth
	shadow.visibility_range_end = piece.visibility_range_end
	shadow.visibility_range_end_margin = piece.visibility_range_end_margin
	piece.add_child(shadow)
	panels.append([piece, shadow, piece.cast_shadow])
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_quality(compact: bool):
	if compact == active:
		return
	active = compact
	for group in panels:
		group[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if compact else group[2]
		group[1].visible = compact


# A second, camera-specific mesh follows the same rigid parents, UVs, skin
# transforms and cloth deformation. A shadow caster is never drawn twice.
const CODES = {
	"Hydro": "hydro247",
	"Carve": "deck262",
	"Console": "bar233",
	"Crown": "hair230",
	"PFD": "pfd232",
	"Suit": "body225",
	"Sleeves": "arms225",
	"Laminate": "sail263",
	"Spar": "spar263",
	"Footstraps": "loops262",
	"Battens": "battens263",
	"Harness": "harness264"
}


func hero(root, manager):
	for piece in root.find_children("*", "MeshInstance3D", true, false):
		if not CODES.has(piece.name):
			continue
		var code = CODES[piece.name]
		if not manager.geometry.has(code) or manager.geometry[code] != piece.mesh:
			push_error("Unexpected reflection mesh " + code)
			continue
		var pane = MeshInstance3D.new()
		pane.mesh = manager.surface(code + "_water")
		assert(pane.mesh.get_meta("kinds") == piece.mesh.get_meta("kinds"))
		pane.name = "Return"
		pane.layers = HULL
		pane.custom_aabb = piece.custom_aabb
		pane.extra_cull_margin = piece.extra_cull_margin
		pane.material_override = piece.material_override
		if not pane.material_override:
			for i in pane.mesh.get_surface_count():
				pane.mesh.surface_set_material(i, piece.mesh.surface_get_material(i))
		pane.cast_shadow = piece.cast_shadow
		panels.append([piece, pane, piece.cast_shadow])
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.add_child(pane)
		# Main camera excludes the HULL layer even during shadow-map culling.
		# Layer 2 restores its self-shadow without submitting the original rig.
		var caster = MeshInstance3D.new()
		caster.name = "Shade"
		caster.mesh = pane.mesh
		caster.layers = 2
		caster.material_override = pane.material_override
		caster.extra_cull_margin = pane.extra_cull_margin
		caster.custom_aabb = pane.custom_aabb
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		pane.add_child(caster)
		if code in ["hydro247", "deck262", "loops262"]:
			piece.set_meta("contact_maps", [pane, caster])


func imprint(piece, uniforms):
	if not active:
		return
	for key in uniforms:
		var v = piece.get_instance_shader_parameter(key)
		for node in piece.get_meta("contact_maps", []):
			node.set_instance_shader_parameter(key, v)


func cameras(r):
	r.cam.cull_mask &= ~(MIRROR | HULL)
	# Keep the original craft in the primary view at all quality levels.
	r.rider_cockpit.camera.cull_mask |= MIRROR
	hero(r.jet, r.tailoring)
	hero(r.board, r.tailoring)


func sync(r):
	if r.film_camera or r.ferry_tour or r.flight:
		r.reflected.cull_mask = (r.reflected.cull_mask & ~MIRROR) | DETAIL
		return
	r.reflected.cull_mask = 5 | (MIRROR if active else DETAIL)
	if r.mode != 1 or r.orbit:
		r.reflected.cull_mask |= (HULL if active else 8)
