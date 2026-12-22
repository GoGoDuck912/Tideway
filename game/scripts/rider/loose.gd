extends RefCounted
## Side part and seven swept guides. The scalp moves rigidly with the
## skull. The free ends are integrated at the game rate with a bounded
## angular response, volume constraints and transported local frames.
const LANES = 7
const N = 16
const K = N * LANES
var position = PackedVector4Array()
var twist = PackedVector4Array()
var nodes = PackedVector3Array()
var directions = PackedVector3Array()
var previous = PackedVector3Array()
var roots = PackedVector3Array()
var axes = PackedVector3Array()
var pieces = []
var fine = []
var light = []
var detail = true
var old = -99.
var segment = .0315
# Guides are stored in the earth frame. Previous motion does not roll with
# the rider's spine or the hull. The ribbons still use avatar-local positions.
var air_spring = PackedVector3Array()
var velocity = PackedVector3Array()
var low_root = Vector3.ZERO
var trailing_root = Vector3.ZERO
var ride_frame: Node3D
var immersion = .0
var prior_up = .0


func bind(manager, parent):
	ride_frame = parent
	air_spring.resize(K)
	velocity.resize(K)
	var guide = JSON.parse_string(FileAccess.get_file_as_string(manager.path.call("flow283.json")))
	for dir in guide.axes:
		axes.append(Vector3(dir[0], dir[1], dir[2]))
	for src in guide.roots:
		roots.append(Vector3(src[0], src[1], src[2]))
	segment = guide.length / (N - 1.)
	position.resize(K)
	twist.resize(K)
	nodes.resize(K)
	directions.resize(K)
	previous.resize(K)
	for k in 2:
		var m = ShaderMaterial.new()
		m.shader = preload("res://shaders/swell.gdshader") if not k else preload("res://shaders/silk.gdshader")
		m.set_shader_parameter("fibres", manager.fibre_map)
		if k:
			m.set_shader_parameter("haircoat", manager.haircoat)
		var piece = manager.part(
			parent, "Swell" if not k else "Strands", "swell283" if not k else "silk283", m, true
		)
		if k:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.render_priority = 1
		pieces.append(piece)
		fine.append(piece.mesh)
		light.append(manager.surface("course309" if not k else "light309"))
	var thread = ShaderMaterial.new()
	thread.shader = preload("res://shaders/flyaway_hair.gdshader")
	thread.render_priority = 3
	var crest = manager.part(parent, "Lift", "salt479", thread, true)
	crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crest.layers = 2
	pieces.append(crest)
	fine.append(crest.mesh)
	light.append(manager.surface("sprig479"))


func show(active):
	for piece in pieces:
		piece.visible = active
	if not active:
		old = -99.


func step(v, skull: Transform3D, c: Vector3):
	# Keep all seven guides. Only the number of rasterised wisps changes.
	var close = (
		v.close_camera
		or v.pilot_shot
		or v.film_camera
		or (v.orbit and v.radius < 3.65)
		or v.mode == 4
		or v.render_settings.tier == 2
	)
	pieces[2].visible = close or v.render_settings.tier != 0
	if detail != close:
		detail = close
		for j in pieces.size():
			pieces[j].mesh = fine[j] if detail else light[j]
	var t: float = v.clock
	var dt = t - old
	var reset = dt < -.00001 or dt > .126
	if not reset and dt < .000001:
		return
	var sail: bool = v.sail
	var speed = clampf(v.speed / (14. if sail else 26.), 0., 1.2)
	var drive = smoothstep(.015, .932, speed)
	var turn = clampf((v.bank + v.hull_roll * .25) * 1.98, -1., 1.)
	var world: Basis = ride_frame.global_basis.orthonormalized()
	var hull: Basis = world.transposed()
	var local = Basis(Vector3.UP, -v.yaw)
	var right = local.x
	var back = local.z
	var core = skull * Vector3(0., .036, .0)
	var carrier = world * skull.origin
	var ambient = Vector3(v.winddir.x, 0., v.winddir.y) * v.wind * (.67 if sail else .46)
	var crosswind = right.dot(ambient)
	var following = back.dot(ambient)
	var heave = clampf(float(v.vy) / 5.7, -1.06, 1.06)
	var airborne = smoothstep(.0, .39, float(v.fly))
	var jolt = clampf(v.splash * 3.37 + v.compression * 6.37, 0., 1.15)
	if reset:
		low_root = carrier
		trailing_root = carrier
		immersion = .14 + .38 * drive
		prior_up = heave
		velocity.fill(Vector3.ZERO)
	var h = .0 if reset else dt
	# Two time constants retain the shoulders' initial acceleration, followed
	# by a much slower recovery. Do not difference two world-space coordinates
	# at sub-frame intervals (single precision at harbour scale).
	low_root = low_root.lerp(carrier, 1. - exp(-h * 27.5))
	trailing_root = trailing_root.lerp(low_root, 1. - exp(-h * 11.4))
	prior_up = lerpf(prior_up, heave, 1. - exp(-h * 11.9))
	immersion = maxf(.16 + .291 * drive + jolt * .547, immersion * exp(-h * .84))
	var inertia = (trailing_root - low_root).limit_length(.182)
	var slip = clampf(crosswind + .54 * turn + inertia.dot(right) * 1.786, -.954, .954)
	# Out of the wind shadow at the lip, the apparent crosswind both
	# strengthens and changes with height. Let the guides filter it in time.
	slip += airborne * (crosswind * 1.131 + .21 * sin(t * 8.12 + 1.417))
	var drag = clampf(.123 + speed * speed * 1.304 + following * .39, -.046, 1.74)
	# On the ramp the ends lag behind the rising head. Across the crest they
	# unload, then lift in the relative wind on descent and recoil at contact.
	var ballistic = airborne * .809 - heave * .859 - prior_up * .386 - jolt * .842
	var vertical = -.897 + drive * .434 + ballistic + inertia.y * 2.28 - .287 * immersion
	var jetwash = .148 + .975 * drive + .482 * airborne
	if not sail:
		drag -= .283 * v.jet_dynamics.pitch_load
		slip += clampf(.974 * v.jet_dynamics.slip, -.155, .155)
	var current = Vector3.UP * vertical + back * drag + right * slip
	var head_back = skull.basis.z
	var head_side = skull.basis.x
	var sub = maxi(1, ceili(h * 175.))
	var step = h / sub
	for i in LANES:
		var start = i * N
		var root = skull * roots[i]
		var origin = skull.basis * axes[i]
		var side = (float(i) - 3.) / 3.
		var wing = absf(side)
		var spin = skull.basis.get_rotation_quaternion()
		var aim = origin
		nodes[start] = root
		var pitch = t * (.956 + .0148 * i) + side * .038
		for j in N:
			var k = j + start
			if j > 0:
				var u = j / 15.
				var pos = nodes[k - 1]
				var freedom = smoothstep(.026, .548 + .079 * wing, u)
				var distal = smoothstep(.124, .988, u)
				# Convected eddies reach adjacent locks at different times. The pressure
				# field is coherent across the back but not synchronised at the tips.
				var wave = t - .127 * u - .026 * side
				var fine = pitch - .195 * u
				var lateral = sin(11.714 * wave + .51) * .244 + sin(18.93 * wave - 1.139 * side) * .177
				lateral += distal * (.233 * sin(24.76 * fine + 1.013 * i) + .138 * sin(36.12 * fine + .48 * i))
				var updraft = .211 * cos(14.228 * wave + .72 * side) + .128 * sin(24.8 * wave + side * .81)
				updraft += distal * (.269 * sin(21.35 * fine + .942 * i) + .116 * cos(35.18 * fine))
				var wind = current + jetwash * (.325 + .675 * distal) * (right * lateral + Vector3.UP * updraft)
				wind += world * (head_side * (side * (.063 + .138 * airborne)) + head_back * (.068 + .091 * wing))
				wind += Vector3.UP * (wing * .194 - .094 + side * slip * .157)
				var rest = (world * origin).lerp(wind.normalized(), freedom).normalized()
				var g = rest if reset else air_spring[k]
				var speed_vec = velocity[k]
				var omega = lerpf(62., 19.45 + .736 * i, distal) * lerpf(1., 1.207, drive)
				var loss = 1.692 + .427 * immersion - .363 * distal
				if not reset:
					for l in sub:
						speed_vec += step * ((rest - g) * omega * omega - speed_vec * (loss * omega))
						g = (g + step * speed_vec).normalized()
						speed_vec = speed_vec.slide(g)
				velocity[k] = speed_vec
				air_spring[k] = g
				var a = origin.lerp(hull * g, smoothstep(.004, .141, u)).normalized()
				var face = pos - core
				var shoulder = pos - c
				var ray = Vector3(shoulder.x, 0., shoulder.z)
				var lift = 1. - smoothstep(.075, .224, shoulder.y)
				var shell = 1. - smoothstep(.123, .176, (face + a * segment).length())
				var future = ray + Vector3(a.x, 0., a.z) * segment
				var block = (1. - smoothstep(.149, .239, future.length())) * lift
				var clear = 1. - smoothstep(.074, .509, a.dot(ray.normalized()))
				var contact = (1. - smoothstep(.13, .272, shoulder.dot(head_back))) * lift
				a = (
					(
						a
						+ face.normalized() * .276 * shell
						+ ray.normalized() * .76 * clear * block
						+ head_back * contact * .441
					)
					. normalized()
				)
				var angle = aim.angle_to(a)
				var bend = lerpf(.067, .302, smoothstep(.022, .239, u))
				if angle > bend:
					a = aim.slerp(a, bend / angle)
				a = a.normalized()
				nodes[k] = pos + a * segment
				spin = Quaternion(aim, a) * spin
				aim = a
				directions[k] = a
			position[k] = Vector4(nodes[k].x, nodes[k].y, nodes[k].z, .0)
			var r = spin.normalized()
			twist[k] = Vector4(r.x, r.y, r.z, r.w)
		for j in range(1, N - 1):
			var k = start + j
			var next = Quaternion(twist[k + 1].x, twist[k + 1].y, twist[k + 1].z, twist[k + 1].w)
			var q = Quaternion(twist[k].x, twist[k].y, twist[k].z, twist[k].w).slerp(next, .5)
			twist[k] = Vector4(q.x, q.y, q.z, q.w)
	# Smooth the transported coordinates used for rasterisation while
	# keeping the inextensible solver nodes intact. Continuous curvatures
	# keep the stretched sides of a bundle clear of sharp elbows.
	for j in range(1, K - 1):
		if j % N == 0 or j % N == N - 1:
			continue
		var point = nodes[j] + .264 * (nodes[j - 1] + nodes[j + 1] - 2. * nodes[j])
		position[j] = Vector4(point.x, point.y, point.z, .0)
		var r = twist[j]
		twist[j] = (
			(
				r * .476
				+ .262 * (twist[j - 1] * signf(twist[j - 1].dot(r)) + twist[j + 1] * signf(twist[j + 1].dot(r)))
			)
			. normalized()
		)
	old = t
	for p in pieces:
		p.material_override.set_shader_parameter("centre", position)
		p.material_override.set_shader_parameter("turn", twist)
		p.material_override.set_shader_parameter("air", speed)
		p.material_override.set_shader_parameter("tick", t)
