extends MultiMeshInstance3D
## Draw the rain in harbour coordinates. A translation changes the set of
## visible drops, not their absolute flight paths. Use the camera velocity
## for the exposure streak, so apparent angle differs at rest and on plane.
const MAXIMUM = 9732
var shader = ShaderMaterial.new()
var velocity = Vector3.ZERO
var previous = Vector3.ZERO
var old = -10000.
var materialized = false
var dome: ImageTexture
var grade = Vector4(.592, .993, .83, 1.)
var strength = 0.
var lee = 0.
var headwind = 0.


func setup(r):
	name = "Squall"
	visible = false
	r.add_child(self)
	if DisplayServer.get_name() == "headless":
		return
	dome = r.load_texture("squall559.hdr")
	r.env.sky.sky_material.set_shader_parameter("wet_dome", dome)
	r.env.sky.sky_material.set_shader_parameter("grey_dome", r.load_texture("neap559.hdr"))
	layers = 2
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shader.shader = preload("res://shaders/rain_streaks.gdshader")
	var panel = QuadMesh.new()
	panel.material = shader
	panel.size = Vector2.ONE
	var field = MultiMesh.new()
	field.transform_format = MultiMesh.TRANSFORM_3D
	field.use_custom_data = true
	field.mesh = panel
	field.instance_count = MAXIMUM
	var rng = RandomNumberGenerator.new()
	rng.seed = 32688573
	var stream = PackedFloat32Array()
	stream.resize(MAXIMUM * 16)
	for i in MAXIMUM:
		var k = 16 * i
		stream[k] = 1.
		stream[k + 5] = 1.
		stream[k + 10] = 1.
		for j in 4:
			stream[k + 12 + j] = rng.randf()
	field.buffer = stream
	field.custom_aabb = AABB(Vector3(-30, -26, -30), Vector3(60, 52, 60))
	multimesh = field
	materialized = true


func overhead(p: Vector2):
	var west = p - Vector2(-1540.2, 1491.6)
	var bay = absf(west.dot(Vector2(-.20024, .97975)))
	# Local u=0 is the west abutment, u=369 the east one.
	var along = west.dot(Vector2(.97975, .20024))
	var pier = (1. - smoothstep(5.32, 11.36, bay)) * (1. - smoothstep(179., 186., absf(along - 184.5)))
	var reach = p + Vector2(428., 501.)
	var wide = absf(reach.dot(Vector2(.886, .463)))
	var span = absf(reach.dot(Vector2(.463, -.886)))
	# Wind can carry drops well underneath the high deck. Restrict the
	# strongest attenuation to the much lower swing bridge.
	return maxf(.94 * pier, .496 * (1. - smoothstep(9., 35., wide)) * (1. - smoothstep(251., 327., span)))


func adjust(r):
	strength = smoothstep(.55, .94, r.storm)
	lee = overhead(r.pos) if strength > .0 else .0
	headwind = clampf(r.speed * .0297 - r.winddir.dot(Vector2(sin(r.yaw), -cos(r.yaw))) * .21, .0, 1.)
	if not materialized:
		return
	var eye = r.cam.global_position
	var t = r.clock
	var dt = t - old
	var d = eye - previous
	if dt < -.0001 or dt > .25 or d.length_squared() > 45.:
		velocity = Vector3.ZERO
	elif dt > .00001:
		velocity = velocity.lerp((d / dt).limit_length(41.), 1. - exp(-dt * 9.48))
	previous = eye
	old = t
	var draw = strength > .001 and not r.flight and not r.ferry_tour and not r.film_camera
	if visible != draw:
		visible = draw
	if not draw:
		return
	position = eye
	var wind = r.winddir.normalized()
	shader.set_shader_parameter("journey", Vector4(velocity.x, velocity.y, velocity.z, t))
	shader.set_shader_parameter("shower", Vector4(wind.x, wind.y, strength * (1. - lee), .57 if r.dusk else 1.))
	shader.set_shader_parameter("grade", grade)
