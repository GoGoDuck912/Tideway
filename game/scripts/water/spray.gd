extends MeshInstance3D
## Fixed-rate emitter. One row stores one historical water contact. Only
## the source poses move from CPU to GPU. Airborne water stays in world space.
const ROWS = 64
const SAMPLES = 80.
const DROPS = 76
var engine = ShaderMaterial.new()
var inlet = PackedVector4Array()
# Specific lateral load, short-wave impact, deceleration and run-up.
# Stored at birth so a later countersteer never steers an airborne cloud.
var loads = PackedVector4Array()
var last_load = Vector4.ZERO
var last_air = Vector2.ZERO
var helm = PackedVector4Array()
var load_arr = PackedVector4Array()
var last_t = -1.
var last_tick = -1
var active_rows = 0
var last_p: Vector3
var last_d: Vector2
var last_speed: float
var last_bank: float
var last_input: Vector4
var last_emit = -10.
var sailing = false


func install(foam_texture, cinema = false, shared = null):
	# Use separate streams for the jet plume, the heavier fan at the chine,
	# and the fine droplets released from the tip of the wave in turns.
	var drops_per_row = DROPS * (4 if cinema else 1)
	inlet.resize(ROWS)
	loads.resize(ROWS)
	helm.resize(ROWS)
	load_arr.resize(ROWS)
	if shared:
		mesh = shared.mesh
		engine = shared.engine.duplicate()
		material_override = engine
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layers = 2
		custom_aabb = shared.custom_aabb
		clear_trail()
		return
	var coords = PackedVector3Array()
	var uvs = PackedVector2Array()
	var ids = PackedInt32Array()
	var corners = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	for k in ROWS * drops_per_row:
		var row = k / drops_per_row
		var grain = k % drops_per_row
		var v = coords.size()
		for corner in corners:
			coords.append(Vector3(float(row), float(grain), 0.))
			uvs.append(corner)
		for j in [0, 1, 2, 0, 2, 3]:
			ids.append(v + j)
	# Two banks of ballistic clusters. A group's root shares one wake
	# sample. The crown breaks into heavy fingers and fine windblown mist.
	var plume_samples = 128
	for k in ROWS * plume_samples:
		var row = k / plume_samples
		var grain = k % plume_samples
		var v = coords.size()
		for corner in corners:
			coords.append(Vector3(float(row), float(grain), 2.))
			uvs.append(corner)
		for j in [0, 1, 2, 0, 2, 3]:
			ids.append(v + j)
	# Curled spray strips are evaluated on the same clock as the droplets.
	for spray_side in [-1, 1, 0]:
		var strip_start = coords.size()
		for spray_row in 44:
			for spray_column in 11:
				coords.append(Vector3(float(spray_row), float(spray_side), 1.))
				uvs.append(Vector2(spray_column * .1, spray_row / 43.))
				if spray_column < 10 and spray_row < 43:
					var strip_index = strip_start + spray_row * 11 + spray_column
					for corner_offset in [0, 11, 1, 1, 11, 12]:
						ids.append(strip_index + corner_offset)
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = coords
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = ids
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	engine.shader = load("res://shaders/droplets.gdshader")
	engine.set_shader_parameter("blended_spray", cinema)
	engine.set_shader_parameter("foam_noise", foam_texture)
	material_override = engine
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 2
	custom_aabb = AABB(Vector3(-34., -4., -34.), Vector3(68., 12., 68.))
	clear_trail()


func clear_trail():
	inlet.fill(Vector4(0., 0., 0., -100.))
	helm.fill(Vector4(0., -1., 0., 0.))
	load_arr.fill(Vector4.ZERO)
	loads.fill(Vector4.ZERO)
	last_load = Vector4.ZERO
	last_t = -1.
	last_emit = -10.
	active_rows = 0
	hide()


func feed(
	t: float,
	location: Vector3,
	dir: Vector2,
	speed: float,
	bank: float,
	fly: float,
	impact: float,
	board: bool,
	lit: float,
	stop: bool,
	reset: bool,
	trim: float,
	air: Vector2,
	cant = .0,
	beam = .0,
	pump_load = .0
):
	if stop:
		if visible:
			clear_trail()
		return
	if reset or sailing != board or t < last_t or t - last_t > .35 or location.distance_squared_to(last_p) > 64.:
		clear_trail()
	sailing = board
	var tick = floori(t * SAMPLES)
	var power = smoothstep(2., 10. if board else 16., speed)
	var contact = 1. - smoothstep(.012, .135, fly)
	# The sign of the turn is independent of which edge digs into the
	# water when the rig is swept across. Preserve both on each contact.
	var face = clampf(beam * 1.56, -.23, .23)
	var lean = cant - face if board else bank
	var input = Vector4(
		power * contact, clampf(impact / .288, 0., 1.), float(board), face if board else contact * pump_load
	)
	if last_t < 0.:
		last_p = location
		last_d = dir
		last_speed = speed
		last_bank = lean
		last_input = input
		last_t = t - 1. / SAMPLES
		last_tick = tick - 1
	var dt = maxf(.00001, t - last_t)
	var roll = clampf(bank * (3.98 if board else 1.92), -1., 1.)
	var curve = clampf(-last_d.angle_to(dir) / dt, -1.3, 1.3)
	var outside = clampf((.59 * roll + .44 * curve) * smoothstep(2.7, 9.8 if board else 19., speed), -1., 1.)
	var dip = clampf((last_speed - speed) / dt * .058, -.47, 1.)
	# Following an up-slope pushes the rail through a locally advancing face.
	var strike = clampf(maxf(.0, (location.y - last_p.y) / dt) * .217 + .281 * maxf(.0, trim * 6.), .0, 1.)
	if fly > .038:
		strike = .0
	var incoming = Vector4(outside, strike, maxf(0., dip - .23), maxf(0., -dip))
	if board:
		incoming.w = clampf(trim * 1.16, -.2, .2)
	var filtered_load = last_load.lerp(incoming, 1. - exp(-13.73 * dt))
	filtered_load.y = lerpf(last_load.y, strike, 1. - exp(-dt * (23.11 if strike > last_load.y else 8.06)))
	filtered_load.z = maxf(filtered_load.z, .53 * incoming.z)
	if air != last_air:
		last_air = air
		engine.set_shader_parameter("spray_wind", air)
	engine.set_shader_parameter("bow_load", filtered_load)
	# The shutter may open several times within a single emission tick.
	# Advance the flight and the swept front edge continuously between births.
	if visible:
		engine.set_shader_parameter("spray_clock", t)
		engine.set_shader_parameter("bow_pose", Vector4(location.x, location.y, location.z, t))
		engine.set_shader_parameter("emitter_heading", Vector4(dir.x, dir.y, speed, lean))
		engine.set_shader_parameter("emitter_wake", input)
	if tick == last_tick:
		return
	for step in range(last_tick + 1, tick + 1):
		var at = step / SAMPLES
		active_rows = mini(ROWS, active_rows + 1)
		var index = posmod(step, ROWS)
		var k = clampf((at - last_t) / maxf(.00001, t - last_t), 0., 1.)
		var loc = last_p.lerp(location, k)
		var d = last_d.lerp(dir, k).normalized()
		var mass = last_input.lerp(input, k)
		if mass.x > .001 or mass.y > .04:
			last_emit = at
		inlet[index] = Vector4(loc.x, loc.y, loc.z, at)
		helm[index] = Vector4(d.x, d.y, lerpf(last_speed, speed, k), lerpf(last_bank, lean, k))
		load_arr[index] = mass
		loads[index] = last_load.lerp(filtered_load, k)
	last_t = t
	last_tick = tick
	last_load = filtered_load
	last_p = location
	last_d = dir
	last_bank = lean
	last_speed = speed
	last_input = input
	visible = t - last_emit < .80
	if not visible:
		return
	position = location
	engine.set_shader_parameter("bow_pose", Vector4(location.x, location.y, location.z, t))
	engine.set_shader_parameter("emitter_heading", Vector4(dir.x, dir.y, speed, lean))
	engine.set_shader_parameter("emitter_wake", input)
	engine.set_shader_parameter("spray_origins", inlet)
	engine.set_shader_parameter("spray_headings", helm)
	engine.set_shader_parameter("spray_masses", load_arr)
	engine.set_shader_parameter("spray_loads", loads)
	engine.set_shader_parameter("spray_intensity", lit)
	engine.set_shader_parameter("first_spray", posmod(tick, ROWS))
	engine.set_shader_parameter("spray_count", active_rows)
	engine.set_shader_parameter("spray_clock", t)
