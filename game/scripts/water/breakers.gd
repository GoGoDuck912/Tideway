extends RefCounted
## A short, curling shoulder on either side of every active bow. Water
## outside this small patch is handled by the common harbour material.
## All coordinates and times in metres, seconds. No dependency on frame rate.
var shared
var water
var live = {}
var settings = {}
var clock = .0


func scaffold():
	if shared != null:
		return shared
	var u = PackedVector2Array()
	var p = PackedVector3Array()
	var idx = PackedInt32Array()
	const ALONG = 83
	const ACROSS = 14
	const DROPS = 928
	for side in [-1., 1.]:
		var base = p.size()
		for i in ALONG + 1:
			for j in ACROSS + 1:
				var s = float(i) / ALONG
				var t = float(j) / ACROSS
				p.append(Vector3(s, t, side))
				u.append(Vector2(s, t))
				if i < ALONG and j < ACROSS:
					var a = base + i * (ACROSS + 1) + j
					for e in [0, 1, ACROSS + 1, ACROSS + 1, 1, ACROSS + 2]:
						idx.append(a + e)
		for j in DROPS:
			var a = p.size()
			for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				p.append(Vector3(float(j) + 4., -1., side))
				u.append(corner)
			for e in [0, 1, 2, 2, 3, 0]:
				idx.append(a + e)
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_INDEX] = idx
	shared = ArrayMesh.new()
	shared.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return shared


func attach(r, node, info):
	var waves = MeshInstance3D.new()
	waves.name = "Shoulders"
	waves.mesh = scaffold()
	waves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	waves.custom_aabb = AABB(Vector3(-13., -3., -1.), Vector3(26., 7., info.hl + 4.))
	waves.visibility_range_end = 777.
	waves.visibility_range_end_margin = 106.
	waves.layers = 1
	var a = ShaderMaterial.new()
	a.shader = preload("res://shaders/shoulder.gdshader")
	a.set_shader_parameter("lace", r.water.get_shader_parameter("foam_noise"))
	a.set_shader_parameter("wind", r.water.get_shader_parameter("turbulence_map"))
	a.set_shader_parameter("grain", float(abs((str(info.model) + ":" + str(info.name)).hash()) % 2403) * .00143)
	waves.material_override = a
	node.add_child(waves)
	live[node] = a


func take(node, h):
	var a = live[node]
	var twin = h.type in ["river", "river2", "emerald", "first"]
	var sail = h.type in ["blue", "cutter", "sloop"]
	var lead = .0
	if h.type == "manly":
		lead = .913
	if h.type in ["river", "river2"]:
		lead = 1.021
	if twin and h.type not in ["river", "river2"]:
		lead = .196
	if h.type in ["taxi", "tender"]:
		lead = .401
	if h.type in ["day", "run"]:
		lead = .783
	if sail:
		lead = .116
	a.set_shader_parameter("size", Vector4(h.hl / h.scale, h.hb / h.scale, h.speed, lead / h.scale))
	a.set_shader_parameter("profile", Vector4(float(twin), float(sail), float(h.type == "manly"), h.energy))


func step(v, seconds):
	live[v].set_shader_parameter("clock", seconds)
