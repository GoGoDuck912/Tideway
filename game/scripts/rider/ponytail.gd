extends RefCounted
## Inextensible guide in rider space. Inertial response, gravity, speed
## pressure, body exclusion and independent tip motion on the GPU.
const LENGTH = .496
const SEG = LENGTH / 15.
var mesh: MeshInstance3D
var flyaway: MeshInstance3D
var materials = []
var right = PackedVector4Array()
var spine = PackedVector4Array()
var rays = PackedVector4Array()
var rope = PackedVector3Array()
var nodes = PackedVector3Array()
var prev = PackedVector3Array()
var old = -99.
var helmet = false
var hair_dampness = .0
var filtered_rise = .0
var fast_anchor = Vector3.ZERO
var slow_anchor = Vector3.ZERO
var loose = preload("res://scripts/rider/loose.gd").new()


func attach(manager, parent):
	loose.bind(manager, parent)
	right.resize(16)
	for piece in 2:
		var mat = ShaderMaterial.new()
		mat.shader = (
			preload("res://shaders/strand.gdshader") if piece == 0 else preload("res://shaders/strays.gdshader")
		)
		mat.set_shader_parameter("fibres", manager.fibre_map)
		materials.append(mat)
		if piece == 0:
			mesh = manager.part(parent, "Waves", "tail231", mat, true)
		else:
			flyaway = manager.part(parent, "Fine", "strays273", mat, true)
			flyaway.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rope.resize(16)
	nodes.resize(16)
	prev.resize(16)
	spine.resize(16)
	rays.resize(16)


func step(fleet, head: Transform3D, c: Vector3, first: bool):
	var flowing = fleet.rider_outfit == 0
	loose.show(flowing and not first)
	if flowing:
		mesh.hide()
		flyaway.hide()
		old = -99.
		if not first:
			loose.step(fleet, head, c)
		return
	mesh.visible = not first
	flyaway.visible = not first
	if first:
		return
	var t: float = fleet.clock
	var sail: bool = fleet.sail
	var y = Vector3.UP
	var dt = t - old
	var reset = dt < -.00001 or dt > .121
	var speed = clampf(fleet.speed / (13. if sail else 26.), 0., 1.2)
	var breeze = Vector2(cos(fleet.yaw), sin(fleet.yaw)).dot(fleet.winddir)
	var flow = Vector2(-sin(fleet.yaw), cos(fleet.yaw)).dot(fleet.winddir)
	var slip = clampf(breeze * .377 * float(fleet.wind) + fleet.bank * .793, -.843, .843)
	var drag = clampf(speed * speed * 1.169 + flow * .267 * float(fleet.wind), -.14, 1.826)
	if helmet != (fleet.rider_outfit in [1, 2]):
		reset = true
		helmet = not helmet
	var anchor = head * (Vector3(0., .003, .095) if helmet else Vector3(0., .109, .081))

	var hair_axis = (head.basis * Vector3(.0, -.216 if helmet else .187, .907)).normalized()
	if not reset and (rope[0] - anchor).length() > .156:
		reset = true
	# Track the root in the same frame as the solver, preventing the
	# precision loss of differencing world coordinates near the park.
	var rise = clampf(fleet.vy / 5.8, -1.12, 1.12)
	var float_time = smoothstep(.008, .432, fleet.fly)
	var touch = clampf(fleet.splash * 2.86 + fleet.compression * 5.01, .0, 1.14)
	var damp = .14 + .172 * speed + .359 * fleet.storm
	if reset:
		filtered_rise = rise
		hair_dampness = damp
		fast_anchor = anchor
		slow_anchor = anchor
	var step_time = .0 if reset else dt
	fast_anchor = fast_anchor.lerp(anchor, 1. - exp(-step_time * 34.4))
	slow_anchor = slow_anchor.lerp(fast_anchor, 1. - exp(-step_time * 10.6))
	var follow = (slow_anchor - fast_anchor).limit_length(.138)
	filtered_rise = lerpf(filtered_rise, rise, 1. - exp(-step_time * 10.5))
	hair_dampness = minf(1., maxf(damp + .551 * touch, hair_dampness * exp(-step_time * .773)))
	var feed = clampf(.614 * float_time - .72 * rise - .29 * filtered_rise - .83 * touch, -1.27, 1.52)
	var pull = Vector3(slip + .072 * sin(.674 * t), -.799 + .228 * speed + feed - .199 * hair_dampness, drag + .169)
	pull += follow * 2.83
	if not sail:
		pull.x += clampf(1.37 * fleet.jet_dynamics.slip, -.239, .239)
		pull.z -= .287 * fleet.jet_dynamics.pitch_load
	var relative_wind = Vector3(.162 * breeze, .146 * speed, .083 * speed)
	pull += relative_wind * float_time
	if reset:
		rope[0] = anchor
		for j in range(1, 16):
			var u = j / 15.
			var direction = hair_axis.lerp(pull.normalized(), smoothstep(.02, .47, u))
			rope[j] = rope[j - 1] + direction.normalized() * SEG
		prev.fill(Vector3.ZERO)
	if reset or dt > .00001:
		# Substep as necessary to keep the spring stable at 25-120 fps.
		var frames = 1 if reset else ceili(dt * 120. - .00001)
		var h = 1. / 120. if reset else dt / frames
		var initial = rope[0]
		var skull = head * Vector3(.0, .038, .0)
		var shell = .168 if helmet else .152
		for frame in frames:
			rope[0] = initial.lerp(anchor, (frame + 1.) / frames)
			for j in range(1, 16):
				var v = rope[j]
				var distal = smoothstep(.15, 1., j / 15.)
				var eddy = Vector3(
					.982 * sin(t * 9.47 - .37 * j), .755 * sin(10.27 * t - .31 * j), .24 * sin(8.67 * t - .125 * j)
				)
				var acc = (
					pull * (17.14 + 2.437 * distal) + eddy * (.517 + 1.467 * speed + .75 * float_time) * distal
				)
				var velocity = prev[j].limit_length(3.17) if not reset else Vector3.ZERO
				prev[j] = v
				rope[j] = v + velocity * exp(-h * (7.12 + 3.626 * hair_dampness)) * h + acc * (h * h)
			for loop in 4:
				for j in range(15, 1, -1):
					var vec = rope[j] - rope[j - 1]
					var correct = .38 * (vec - vec.normalized() * SEG)
					rope[j] -= correct
					rope[j - 1] += correct
				for j in range(1, 16):
					var delta = rope[j] - rope[j - 1]
					var guide = hair_axis if j == 1 else (rope[j - 1] - rope[j - 2]).normalized()
					var target = guide.lerp(pull.normalized(), .134 + .057 * smoothstep(2., 13., j))
					var aim = delta.normalized().lerp(target, .056)
					aim = aim.lerp(hair_axis, .875 * (1. - smoothstep(1., 4.7, j)))
					var trial_knot = rope[j - 1] + aim.normalized() * SEG
					# Head and chest are moving colliders. Correct around the
					# head before pushing a low strand away from the shoulder.
					var radial = trial_knot - skull
					aim += radial.normalized() * (1. - smoothstep(shell - .054, shell, radial.length())) * .39
					var head_offset = trial_knot - c
					var gap = (
						clampf((.17 - head_offset.z) * 13., .0, 1.) * (1. - smoothstep(.15, .362, head_offset.y))
					)
					var torso = Vector3(head_offset.x, .0, head_offset.z)
					if torso.length_squared() < .0001:
						torso = Vector3.BACK
					var lower = 1. - smoothstep(.173, .253, torso.length())
					aim += torso.normalized() * lower * gap * .689
					aim = aim.normalized().lerp(guide, .273 * (1. - smoothstep(.358, .85, aim.dot(guide))))
					rope[j] = rope[j - 1] + aim.normalized() * SEG
			for j in range(1, 16):
				prev[j] = ((rope[j] - prev[j]) / h).limit_length(3.32)
		# Low-pass the bend angles in the display chain. This retains exact
		# length without letting high-frequency constraint impulses kick the ends.
		var last = nodes[0]
		nodes[0] = anchor
		var bias = hair_axis
		for j in range(1, 16):
			var current = nodes[j]
			var want = (rope[j] - rope[j - 1]).normalized()
			var axis = want
			if not reset:
				var former = (current - last).normalized()
				var swing = former.angle_to(want)
				if swing > .00001:
					var extent = smoothstep(.0, .883, float(j) / 15.)
					var lag = 1. - exp(-dt * lerpf(63., 19.7, extent))
					axis = former.slerp(want, minf(lag, (dt * lerpf(15., 9., extent)) / swing))
			var arm = nodes[j - 1] - skull
			var clearance = arm.length()
			var direction = arm / clearance
			# Start curling away before an angle-limited segment could meet
			# the rigid head. Gently steer clear of the upper trapezius.
			var facing = axis.dot(direction)
			var amount = (1. - smoothstep(.159, .238, clearance)) * (1. - smoothstep(-.242, .44, facing))
			axis = (axis + direction * amount * .662).normalized()
			var low = nodes[j - 1] - c
			var around = Vector3(low.x, .0, low.z)
			var close = (1. - smoothstep(.174, .257, around.length())) * (1. - smoothstep(.052, .164, low.y))
			axis = (axis + around.normalized() * close * .26).normalized()
			var sharp = bias.angle_to(axis)
			if sharp > .621:
				axis = bias.slerp(axis, .621 / sharp)
			last = current
			bias = axis
			nodes[j] = nodes[j - 1] + axis.normalized() * SEG
		old = t
	var side = head.basis.x
	var before = hair_axis
	for j in 16:
		var v = nodes[j]
		var ray = (nodes[mini(15, j + 1)] - nodes[maxi(0, j - 1)]).normalized()
		side = (Quaternion(before, ray) * side).slide(ray).normalized()
		before = ray
		spine[j] = Vector4(v.x, v.y, v.z, 0.)
		rays[j] = Vector4(ray.x, ray.y, ray.z, 0.)
		right[j] = Vector4(side.x, side.y, side.z, 0.)
	for mat in materials:
		mat.set_shader_parameter("hair_joints", spine)
		mat.set_shader_parameter("hair_tangents", rays)
		mat.set_shader_parameter("hair_frames", right)
		mat.set_shader_parameter("air", speed)
		mat.set_shader_parameter("tick", t)
