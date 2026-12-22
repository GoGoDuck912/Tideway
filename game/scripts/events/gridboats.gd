extends RefCounted
## One draw per hull, at most three callers. A PB is a separate translucent
## instance with no race logic, audio, incoming wake or collision.
var banks = []
var paints = []
var rigs = []
var last = -10.
var render = false
var use_water = false
var rigging = []
var ids = PackedInt32Array()
var world: Node3D
var effects = preload("res://scripts/water/spindrift.gd").new()


func install(r):
	render = DisplayServer.get_name() != "headless"
	if not render:
		return
	world = Node3D.new()
	r.add_child(world)
	world.name = "Regatta"
	var input = FileAccess.open(r.asset_path("regatta.bin"), FileAccess.READ)
	for lod in 3:
		var n = input.get_32()
		var k = input.get_32()
		var h = input.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = input.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = input.get_buffer(n * 12).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = input.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2] = input.get_buffer(n * 8).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM1] = input.get_buffer(n * 4)
		a[Mesh.ARRAY_CUSTOM0] = input.get_buffer(n * 4)
		a[Mesh.ARRAY_INDEX] = input.get_buffer(k * 4).to_int32_array()
		var bank = ArrayMesh.new()
		bank.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		banks.append(bank)
		var img = Image.create_from_data(1024, h * 5, false, Image.FORMAT_RGBAH, input.get_buffer(1024 * h * 40))
		var tex = ImageTexture.create_from_image(img)
		var row = []
		for variant in [preload("res://shaders/rivals.gdshader"), preload("res://shaders/benchmark.gdshader")]:
			var mat = ShaderMaterial.new()
			mat.shader = variant
			mat.set_shader_parameter("knit", r.tailoring.fabrics.weave_map)
			mat.set_shader_parameter("raintex", r.tailoring.fabrics.droplet_map)
			mat.set_shader_parameter("poses", tex)
			mat.set_shader_parameter("stride", h)
			row.append(mat)
		paints.append(row)
	input.close()
	for j in 4:
		var m = MeshInstance3D.new()
		m.name = "PB" if j == 3 else "Racer" + str(j + 1)
		world.add_child(m)
		m.layers = 2 if j == 3 else 10
		m.hide()
		m.custom_aabb = AABB(Vector3(-1., -.2, -1.92), Vector3(2., 2.22, 3.88))
		m.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if j == 3
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		rigs.append(m)
		ids.append(-1)
	effects.install(r, world)
	clear()


func clear():
	last = -10.
	for rig in rigs:
		rig.visible = false
	rigging.clear()
	for i in 4:
		rigging.append(
			{
				"pitch": .0,
				"roll": .0,
				"p": Vector2.ZERO,
				"splash": .0,
				"vy": .0,
				"lift": .0,
				"peak": .0,
				"last": .0,
				"t": -50.,
				"at": -10.,
				"yaw": .0,
				"acc": .0,
				"v": .0
			}
		)
	if use_water:
		effects.clear()
		use_water = false


func pose(r, c):
	if not render:
		return
	var race = c.current == c.RACE and c.live and c.pack.active
	var pb = c.current == c.TRIAL and c.live and c.holder.size() == 9 and c.show_ghost
	if not (race or pb) or r.flight or r.film_active or r.ferry_tour or c.attract:
		if last > -9. or use_water:
			clear()
		return
	var dt = clampf(r.clock - last, 0., .112)
	if r.clock < last - .001:
		clear()
	last = r.clock
	var draw = false
	for j in 4:
		var skin = rigs[j]
		var personal = j == 3
		if (personal and not pb) or (not personal and not race):
			skin.visible = false
			continue
		var sim = rigging[j]
		var rival = null if personal else c.pack.riders[j]
		var sample = c.holder
		var pos = Vector2(sample[1], sample[2]) if personal else rival.pos
		var yaw = sample[3] if personal else rival.yaw
		var speed = sample[4] if personal else rival.speed
		var bank = sample[5] if personal else rival.bank
		var fade = 1.
		if not personal and rival.time > 0.:
			var coast = r.elapsed - rival.time
			# Run off the line after a finish. Clear the receiver after the wake.
			pos += Vector2.UP.rotated(yaw) * speed * coast / (1. + coast * .66)
			speed /= 1. + coast
			fade = 1. - smoothstep(.62, 1.91, coast)
		var distance = Vector2(r.cam.position.x, r.cam.position.z).distance_to(pos)
		var range_m = pos.distance_to(r.pos)
		var alpha = smoothstep(.79, 3.25, range_m) if personal else smoothstep(.31, 1.267, range_m)
		if distance > 374. or fade <= .002:
			skin.visible = false
			continue
		var separation = pos - sim.p
		var reset = r.clock - sim.t > .176 or separation.length_squared() > 121.
		var base = r.wave(pos)
		var acc = 1. - exp(-dt * 10.4)
		var forward = Vector2.UP.rotated(yaw)
		if personal:
			sim.pitch = sample[6]
			sim.roll = sample[8]
			sim.lift = sample[7]
		elif reset or r.clock > sim.t + .0001:
			var slope = .0
			var roll = .0
			if distance < 133.:
				var star = Vector2(-forward.y, forward.x) * .55
				slope = atan2(r.wave(pos + forward * 1.12) - r.wave(pos - forward * 1.12), 2.24)
				roll = atan2(r.wave(pos + star) - r.wave(pos - star), 1.1)
			if reset:
				sim.lift = .0
				sim.vy = .0
				sim.splash = .0
				sim.roll = roll * .63
				sim.pitch = slope * .81
			if sim.lift <= 0. and sim.last > .256 and base < sim.last and speed > 12. and not reset:
				var lip = clampf((sim.last - .235) * .5 + .066 + maxf(0., sim.pitch) * .38, .063, .166)
				if lip > .095:
					sim.vy = lip * speed
					sim.peak = sim.last
			var trim = clampf(slope * .81 + rival.pitch - .002 * speed, -.18, .18)
			if sim.vy > .0 or sim.lift > .0:
				sim.peak += sim.vy * dt - 4.905 * dt * dt
				sim.vy -= 9.81 * dt
				sim.lift = maxf(.001, sim.peak - base)
				trim = clampf(sim.vy * .046, -.18, .22)
				if sim.vy <= 0. and sim.peak <= base:
					sim.splash = clampf(-sim.vy * .29, .17, 1.)
					sim.lift = .0
					sim.vy = .0
			sim.roll = lerpf(sim.roll, clampf(roll * .63, -.137, .137) if sim.lift <= 0. else .0, acc)
			sim.pitch = lerpf(sim.pitch, trim, acc)
			sim.splash *= exp(-dt * 6.2)
		sim.p = pos
		sim.yaw = yaw
		sim.t = r.clock
		sim.v = speed
		sim.last = base
		var level = (
			0 if distance < (18. if ids[j] != 0 else 21.) else 1 if distance < (66. if ids[j] != 1 else 72.) else 2
		)
		if ids[j] != level:
			ids[j] = level
			skin.mesh = banks[level]
			skin.material_override = paints[level][int(personal)]
		var rise = base - .078 + sim.lift - .054 * sim.splash
		skin.position = r.point(pos, rise)
		skin.rotation = Vector3(sim.pitch + speed * .002, -yaw, bank + sim.roll)
		var opacity = fade * alpha * smoothstep(1.21, 2.31, distance)
		skin.visible = opacity > .012
		skin.transparency = .0 if personal else 1. - opacity
		var colour = Color.WHITE if personal else c.pack.INK[j].srgb_to_linear()
		skin.set_instance_shader_parameter("team", Vector4(colour.r, colour.g, colour.b, opacity))
		var lean = clampf(-bank / .51, -.995, .995)
		var off = 1. - smoothstep(1., 18., speed)
		var air = smoothstep(.032, .57, sim.lift)
		var action = maxf(air, maxf(sim.splash, off))
		var pose_key = 2. if action == off else (3. if action == air else 4.)
		skin.set_instance_shader_parameter("effort", Vector4(lean * (1. - .78 * action), action, pose_key, .0))
		if not personal and range_m < 195.:
			draw = true
			effects.rider(r, j, sim, bank, fade, reset)
	if draw:
		use_water = true
		effects.draw(r)
	elif use_water:
		effects.clear()
		use_water = false
