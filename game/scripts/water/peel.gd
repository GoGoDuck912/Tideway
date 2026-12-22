extends MeshInstance3D
## Fine breakup on a planing hull. Rows sample the actual strakes, nozzle
## and bow frame. Separate birth time from display rate and shutter phase.
const ROWS = 64
const HZ = 108.
var mat = ShaderMaterial.new()
var centres = PackedVector4Array()
var forward = PackedVector4Array()
var beam = PackedVector4Array()
var inputs = PackedVector4Array()
var origin = Vector3.ZERO
var axis = Vector3.ZERO
var rail = Vector3.ZERO
var drive = Vector4.ZERO
var pump = Vector4.ZERO
var previous_heel = .0
var discharge = PackedVector4Array()
var airborne = -1.
var stamp = -1.
var lastrow = -1
var nrows = 0
var born = 0
var reset_count = 0


func install(negative):
	mat.shader = preload("res://shaders/peel.gdshader")
	mat.render_priority = 1
	var per_row = 672 if negative else 84
	mat.set_shader_parameter("offline", negative)
	# A deterministic index is attached to each drop so that neighbouring
	# image samples see the same water. Unused emitters stay clipped.
	var vertices = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	var corners = [Vector2(-1., -1.), Vector2(1., -1.), Vector2(1., 1.), Vector2(-1., 1.)]
	for i in ROWS:
		for j in per_row:
			var first = vertices.size()
			var sub = j % 12
			var family = 0 if sub < 6 else (1 if sub < 8 else 2)
			var v = Vector3(float(i), float(j), float(family))
			for c in corners:
				vertices.append(v)
				uvs.append(c)
			for index in [0, 1, 2, 0, 2, 3]:
				indices.append(first + index)
	var data = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_INDEX] = indices
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 2
	custom_aabb = AABB(Vector3(-31., -6., -31.), Vector3(62., 15., 62.))
	centres.resize(ROWS)
	forward.resize(ROWS)
	beam.resize(ROWS)
	inputs.resize(ROWS)
	discharge.resize(ROWS)
	clear()


func clear():
	reset_count += 1
	centres.fill(Vector4(.0, .0, .0, -200.))
	forward.fill(Vector4(.0, .0, -1., .0))
	beam.fill(Vector4(1., .0, .0, .0))
	inputs.fill(Vector4.ZERO)
	discharge.fill(Vector4.ZERO)
	pump = Vector4.ZERO
	airborne = -1.
	stamp = -1.
	nrows = 0
	lastrow = -1
	hide()


func emit_rail(v, level = .0):
	if v.flight or v.ferry_tour or v.sail or v.speed < 3.:
		if visible:
			clear()
		return
	var time: float = v.clock
	var body: Transform3D = v.jet.global_transform
	var p = body.origin
	var f = -body.basis.z
	var u = body.basis.x
	var lift: float = v.fly
	var row = floori(time * HZ)
	if time < stamp - .00001 or time - stamp > .184 or p.distance_squared_to(origin) > 42. or v.trail_reset:
		clear()
	if lift > .0005 and airborne < .0:
		airborne = time
	if lift <= .0005:
		airborne = -1.
	var age = time - airborne if airborne >= .0 else .0
	var control = Vector4(v.speed, v.vy, lift, clampf(v.splash / .295, .0, 1.17))
	var jet_output: Vector2 = v.jet_dynamics.pump_state()
	var path_load: Vector4 = v.wake_response[0]
	var braking = clampf(v.jet_dynamics.brake * maxf(.0, -path_load.x) * 1.63, .0, 1.)
	var feed = Vector4(jet_output.x, jet_output.y, level, braking)
	var heel = lerpf(v.bank, -path_load.y * .529, .577)
	mat.set_shader_parameter("now", time)
	mat.set_shader_parameter("colour", v.sun.light_color.srgb_to_linear())
	mat.set_shader_parameter("sunward", v.sun.global_basis.z.normalized())
	mat.set_shader_parameter("exposure", (.514 if v.dusk else 1.) * (1. - .43 * v.storm))
	if stamp < .0:
		origin = p
		axis = f
		rail = u
		drive = control
		pump = feed
		previous_heel = heel
		stamp = time - 1. / HZ
		lastrow = row - 1
	if row == lastrow:
		return
	for k in range(lastrow + 1, row + 1):
		var born_at = k / HZ
		var weight = clampf((born_at - stamp) / maxf(.000001, time - stamp), .0, 1.)
		var i = posmod(k, ROWS)
		var c = origin.lerp(p, weight)
		var a = axis.lerp(f, weight).normalized()
		var b = rail.lerp(u, weight).normalized()
		var d = drive.lerp(control, weight)
		centres[i] = Vector4(c.x, c.y, c.z, born_at)
		forward[i] = Vector4(a.x, a.y, a.z, clampf(age + born_at - time, .0, 2.))
		beam[i] = Vector4(b.x, b.y, b.z, lerpf(previous_heel, heel, weight))
		inputs[i] = d
		discharge[i] = pump.lerp(feed, weight)
		nrows = mini(ROWS, nrows + 1)
		born += 1
	mat.set_shader_parameter("source", centres)
	mat.set_shader_parameter("nose", forward)
	mat.set_shader_parameter("chine", beam)
	mat.set_shader_parameter("force_state", inputs)
	mat.set_shader_parameter("jet_pressure", discharge)
	pump = feed
	previous_heel = heel
	lastrow = row
	stamp = time
	origin = p
	axis = f
	rail = u
	drive = control
	visible = true
