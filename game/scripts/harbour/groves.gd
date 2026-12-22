extends RefCounted
## WRI & Meta CHMv2 arrangement. Single instanced buffer per coastal cell.
## Terrain offsets and exclusion masks are computed when the grove tiles are built.
const LAYERS = 20
const SIDE = 512
const VIEW = [1620., 2460., 3580., 4910.]
var pieces: Array[MultiMeshInstance3D] = []
var budgets = PackedFloat32Array()
var focused = false
var grove_model: QuadMesh


func focus(tele: bool):
	if focused == tele:
		return
	focused = tele
	for j in pieces.size():
		var piece = pieces[j]
		piece.visibility_range_end = minf(10550., budgets[j] * 3.48) if tele else budgets[j]


func install(parent: Node3D, read: Callable):
	var material = ShaderMaterial.new()
	material.shader = load("res://shaders/grove.gdshader")
	var src = FileAccess.open(read.call("crown138.bin"), FileAccess.READ)
	var layers: Array[Image] = []
	for i in LAYERS:
		var img = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, src.get_buffer(SIDE * SIDE * 4))
		img.generate_mipmaps()
		layers.append(img)
	var texture = Texture2DArray.new()
	var code = texture.create_from_images(layers)
	if code != OK:
		push_error("Tree textures could not be uploaded: " + str(code))
		return
	material.set_shader_parameter("crowns", texture)
	var plane = QuadMesh.new()
	grove_model = plane
	plane.material = material
	plane.size = Vector2(1, 1)
	plane.center_offset = Vector3(0, .5, 0.)
	var total = 0
	var blocks = 0
	src = FileAccess.open(read.call("trees140.bin"), FileAccess.READ)
	while src.get_position() < src.get_length():
		var count = src.get_32()
		var level = src.get_32()
		var box = src.get_buffer(24).to_vector3_array()
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = plane
		mm.instance_count = count
		mm.buffer = src.get_buffer(count * 64).to_float32_array()
		var patch = MultiMeshInstance3D.new()
		patch.name = "Canopy%d" % blocks
		patch.multimesh = mm
		patch.custom_aabb = AABB(box[0], box[1])
		patch.visibility_range_end = VIEW[level]
		pieces.append(patch)
		budgets.append(VIEW[level])
		patch.visibility_range_end_margin = 160.
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		parent.add_child(patch)
		total += count
		blocks += 1
