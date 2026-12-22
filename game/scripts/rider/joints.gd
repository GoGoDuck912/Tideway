extends RefCounted
## Elastic wrist key. A compact sweep deforms in the vertex stage. The last
## point is the same cuff vertex that follows the rider's left arm.
var mat = ShaderMaterial.new()
var last = -1.e8
var swing = Vector3.ZERO
var velocity = Vector3.ZERO
var eye = Vector3.ZERO


func mount(r):
	var rings = 176
	var sides = 7
	var v = PackedVector3Array()
	var uv = PackedVector2Array()
	var ix = PackedInt32Array()
	for j in rings + 1:
		for k in sides:
			var a = TAU * float(k) / sides
			var t = float(j) / rings
			v.append(Vector3(.009 * cos(a), t, .009 * sin(a)))
			uv.append(Vector2(t, float(k) / sides))
			if j == rings:
				continue
			var s = sides * j + k
			var b = sides * j + ((k + 1) % sides)
			ix.append_array(PackedInt32Array([s, b, b + sides, s, b + sides, s + sides]))
	var data = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = v
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_INDEX] = ix
	var model = MeshInstance3D.new()
	model.name = "WristKey"
	model.layers = 10
	model.mesh = ArrayMesh.new()
	model.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mat.shader = preload("res://shaders/wrist_lanyard.gdshader")
	model.material_override = mat
	model.custom_aabb = AABB(Vector3(-.56, .4, -.511), Vector3(.64, .823, .516))
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.jet.add_child(model)


func tick(r, grip: Transform3D, cuff: Quaternion):
	# Grip frame, pivot, twist and closure follow kit.gdshader exactly at z=133.
	var key = grip * (Vector3(-.003, .016, .091) + cuff * Vector3(.035, -.027, .042))
	var input = r.jet_dynamics
	var drift = Vector3(
		.031 * r.bank - .024 * input.roll_in,
		clampf(.035 * r.vy - .038 * input.landing, -.068, .067),
		.041 * input.throttle - .044 * input.brake
	)
	var dt = r.clock - last
	if dt < .0 or dt > .143:
		velocity = Vector3.ZERO
		swing = drift
	elif dt > .00001:
		var steps = ceili(dt * 124.)
		var sub = dt / steps
		for j in steps:
			velocity += ((drift - swing) * 248. - velocity * 9.1) * sub
			swing += sub * velocity
	last = r.clock
	eye = key
	mat.set_shader_parameter("lug", eye)
	mat.set_shader_parameter("swing", swing)
