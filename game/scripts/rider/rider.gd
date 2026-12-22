extends RefCounted
## A single articulation model for deck, chase and orbit cameras. Bone
## transforms map bind-space positions to the moving vehicle's local space.
var parts = {}
var near_fringe
var far_fringe
var dew = .0
var fabric_wetness = .0
var runoff_age = .0
var last_foam = .0
var joint_flex = PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])


func record_hinge(index: int, a: Vector3, b: Vector3, c: Vector3):
	var direction = (a - b).normalized() + (c - b).normalized()
	var flex = smoothstep(.149, 1.896, direction.length())
	direction = direction.normalized()
	joint_flex[index] = Vector4(direction.x, direction.y, direction.z, flex)


var watered = -99.
var balance_point = Vector3.ZERO
var avatar: Node3D
var hair = preload("res://scripts/rider/ponytail.gd").new()
var cut: ShaderMaterial
var straps = []
var compliance = preload("res://scripts/rider/compliance.gd").new()
var supported = []
var visor_offset = Vector3.ZERO


func eye_relief(value: Vector3):
	if value == visor_offset:
		return
	visor_offset = value
	cut.set_shader_parameter("visor_shift", value)
	for garment in supported:
		garment.set_shader_parameter("visor_shift", value)


func motion(on: bool):
	compliance.active = on
	cut.set_shader_parameter("flex_on", on)
	for panel in supported:
		panel.set_shader_parameter("flex_on", on)


func attach_gear(manager, code: String, id):
	var piece = manager.part(avatar, id, code, null, true)
	var kinds = piece.mesh.get_meta("kinds")
	for j in kinds.size():
		var m = ShaderMaterial.new()
		m.shader = preload("res://shaders/riding_gear.gdshader")
		m.set_shader_parameter("gear_kind", float(kinds[j]))
		for key in manager.fabrics:
			m.set_shader_parameter(key, manager.fabrics[key])
		piece.set_surface_override_material(j, m)
		straps.append(m)
		if id == "PFD":
			m.set_shader_parameter("jacket", true)
			supported.append(m)
	return piece


var pivots
var motors = PackedVector4Array()
var duals = PackedVector4Array()
var shoulder_line = Vector3.ZERO
var eyes = Vector3.ZERO
var contacts = [{}, {}]
var max_reach = .0
var face_materials = {}
var hook_point = Vector3.ZERO
var harness_lines: ShaderMaterial
var hanging = [Vector3.ZERO, Vector3.ZERO]
var loaded = Vector2.ZERO


func attach(manager, fleet, parent, title):
	avatar = Node3D.new()
	parent.add_child(avatar)
	avatar.name = title
	cut = manager.cloth()
	pivots = manager.pivots
	motors.resize(20)
	duals.resize(20)
	parts.Torso = manager.part(avatar, "Suit", "body225", cut, true)
	parts.Arms = manager.part(avatar, "Sleeves", "arms225", cut, true)
	parts.Head = Node3D.new()
	avatar.add_child(parts.Head)
	manager.equipment(parts.Head, "Face", "face229")
	for k in [8, 9, 12]:
		face_materials[k] = manager.finish(k)
	parts.Hair = manager.groom(parts.Head)
	parts.Fringe = manager.side_part(parts.Head)
	parts.Fibres = manager.add_flyaways(parts.Head)
	near_fringe = parts.Fringe.mesh
	far_fringe = manager.surface("fringe309")
	parts.Helmet = manager.equipment(parts.Head, "Shell", "cap246")
	parts.Goggles = manager.equipment(parts.Head, "Visor", "lens246")
	hair.attach(manager, avatar)
	parts.Seal = attach_gear(manager, "seal232", "Neck")
	if title == "Rider":
		parts.Vest = attach_gear(manager, "pfd232", "PFD")
	else:
		parts.Harness = attach_gear(manager, "harness264", "Harness")
		harness_lines = ShaderMaterial.new()
		harness_lines.shader = preload("res://shaders/harness_line.gdshader")
		var sling = manager.part(fleet.mast, "Lines", "line264", harness_lines)
		sling.extra_cull_margin = .74
	for i in ["L", "R"]:
		parts["Boot" + i] = attach_gear(manager, "boot244" + i, "Boot" + i)
		parts["Glove" + i] = manager.animate_grip(avatar, "Glove" + i, "grip233" + i)


func motor(k: int, b: Basis, p: Vector3, origin: Vector3):
	var r = b.get_rotation_quaternion()
	var t = p - b * origin
	var q = Quaternion(t.x, t.y, t.z, .0) * r
	motors[k] = Vector4(r.x, r.y, r.z, r.w)
	duals[k] = Vector4(q.x, q.y, q.z, q.w) * .5


func joint(a: Vector3, c: Vector3, pole: Vector3, r1: float, r2: float) -> Vector3:
	var dist = maxf(.0001, a.distance_to(c))
	var n = (c - a) / dist
	var along = clampf((r1 * r1 - r2 * r2 + dist * dist) / (2. * dist), -.975 * r1, .992 * r1)
	var across = (pole - n * pole.dot(n)).normalized()
	return a + n * along + across * sqrt(maxf(.00021, r1 * r1 - along * along))


func armrest(f: Vector3, t: Vector3) -> Basis:
	return Basis(Quaternion(f.normalized(), t.normalized()))


# The knee hinge normally follows the plane of the bend. Keep some
# freedom at the hip and ankle as a foot turns or steps over the mast.
func flex_axis(rest: Vector3, bent: Vector3, ref: Basis, axis: Vector3, weight: float) -> Basis:
	var base = armrest(ref * rest, bent) * ref
	var y = -bent.normalized()
	var x = axis.normalized()
	if x.length_squared() < .9:
		return base
	var target = Basis(x, y, x.cross(y)) * armrest(rest, Vector3.DOWN)
	return base.slerp(target, weight)


func update(fleet):
	var first = fleet.mode == 1 and not fleet.orbit
	parts.Head.visible = not first
	parts.Hair.visible = fleet.rider_outfit in [0, 3]
	parts.Fringe.visible = fleet.rider_outfit == 0
	parts.Fibres.visible = (
		not first
		and parts.Fringe.visible
		and (fleet.close_camera or fleet.pilot_shot or fleet.film_camera or fleet.render_settings.tier == 2)
	)
	if parts.Fibres.visible:
		var layer = parts.Fibres.material_override
		layer.set_shader_parameter("tick", fleet.clock)
		layer.set_shader_parameter("air", clampf(fleet.speed / (13. if fleet.sail else 26.), .0, 1.2))
	if not first and parts.Fringe.visible:
		var mesh = (
			near_fringe
			if (
				fleet.close_camera
				or fleet.pilot_shot
				or fleet.mode == 4
				or (fleet.orbit and fleet.radius < 3.45)
				or fleet.render_settings.tier == 2
			)
			else far_fringe
		)
		if parts.Fringe.mesh != mesh:
			parts.Fringe.mesh = mesh
		parts.Fringe.material_override.set_shader_parameter("tick", fleet.clock)
		parts.Fringe.material_override.set_shader_parameter(
			"air", clampf(fleet.speed / (13. if fleet.sail else 26.), .0, 1.2)
		)
	parts.Helmet.visible = fleet.rider_outfit in [1, 2]
	parts.Goggles.visible = fleet.rider_outfit == 2
	parts.Seal.visible = not first
	if parts.has("Vest"):
		parts.Vest.visible = true
	if parts.has("Harness"):
		parts.Harness.visible = true
	parts.Torso.visible = true
	var sail: bool = fleet.sail
	var s: float = fleet.tack
	var bank: float = fleet.bank
	var t: float = fleet.clock
	var move = clampf(absf(fleet.speed) * .036, 0., 1.)
	var crouch = clampf(.6 * fleet.fly + fleet.splash * .91, 0., .9)
	var shock: float = clampf(fleet.compression, -.036, .103)
	var lean = clampf(bank - fleet.hull_roll * .41, -.64, .64)
	var load_factor = clampf((fleet.wave(fleet.pos) - .06) * move, -.1, .24)
	var controls = fleet.jet_dynamics
	var pitch_load: float = controls.pitch_load
	var press: float = controls.roll_in
	var weight: float = controls.stand
	var hit: float = controls.landing
	var delay: float = controls.rebound
	var look: float = controls.anticipation
	var impact_flex: float = clampf(.49 * controls.sinking + .73 * hit - .23 * delay, -.13, 1.)
	var height = (
		.738
		+ .013 * move
		+ .068 * weight
		+ .053 * crouch
		- .057 * impact_flex
		- .145 * load_factor
		+ .41 * controls.heave
	)
	var hip = Vector3(-.019 * lean + .021 * press, height, .235 - .018 * move + .021 * pitch_load + .019 * weight)
	var lumbar = Vector3(
		-.298 - .123 * move - .083 * crouch - .078 * weight + .122 * pitch_load - .14 * impact_flex,
		lean * .206 - .108 * look,
		lean * .152 - .053 * press
	)
	var ribs = Vector3(
		-.402 - .143 * move - .106 * crouch - .168 * weight + .128 * pitch_load - .128 * hit,
		lean * .217 - .116 * look,
		lean * .177 - .063 * press
	)
	var gaze = Vector3(
		-.044 - .068 * move + .043 * pitch_load - .062 * hit,
		lean * .269 - .257 * look + .026 * sin(t * 1.67),
		lean * .092 - .41 * controls.head_damper.z
	)
	if not sail:
		# The knees yield first. Shoulder and neck load follow at two
		# different rates so a touchdown does not pivot the whole spine.
		var dip = clampf(.82 * controls.sinking + .38 * delay - .32 * hit, -.142, .933)
		var brace = smoothstep(.246, .877, fleet.fly) * smoothstep(.0, 3.6, -fleet.vy)
		var twist = clampf(-fleet.jet_dynamics.slip * 3.37, -.5, .5)
		hip.z += .014 * brace - .017 * dip - .022 * clampf(controls.pitch_load, .0, 1.)
		hip.y += .021 * brace - .012 * dip
		lumbar.x -= .034 * brace + .042 * dip
		ribs.x += .051 * hit - .104 * dip
		ribs.z -= .066 * twist
		gaze.x += .026 * hit - .061 * delay + .018 * brace
		gaze.y -= .065 * twist
	var gaze_time = .0
	var gaze_lead = .0
	if fleet.pilot_shot:
		gaze_time = t - 18.53 if t < 30. else t - 38.
		gaze_lead = 1. - smoothstep(.518, .908, gaze_time)
		if t < 30.:
			gaze.x -= .035 * gaze_lead
			gaze.y -= .071 * gaze_lead
			gaze.z += .013 * sin(gaze_time * 3.16)
		else:
			gaze.x += .023 * smoothstep(.2, .544, gaze_time)
			gaze.y += .067 - .093 * smoothstep(.086, .669, gaze_time)
	var sail_rig = fleet.sailor
	if sail:
		hip = sail_rig.hip
		lumbar = sail_rig.lumbar
		ribs = sail_rig.ribs
		gaze = sail_rig.gaze
	ribs.x -= .75 * shock + .13 * load_factor + .013 * sin(t * 2.67)
	hip.y += .0048 * sin(t * 3.1)
	if not sail:
		# Progressive travel at the bottom of the seat's stroke. Leave room for knee flexion.
		var seat_height = hip.y + .009 * (1. - smoothstep(.742, .777, hip.y))
		var seat_offset = seat_height - .745
		hip.y = .745 + .5 * (seat_offset + sqrt(seat_offset * seat_offset + .000197))
	var poses = [
		Basis.from_euler(lumbar),
		Basis.from_euler(lumbar.lerp(ribs, .338)),
		Basis.from_euler(lumbar.lerp(ribs, .693)),
		Basis.from_euler(ribs),
		Basis.from_euler(gaze.lerp(ribs, .42)),
		Basis.from_euler(gaze)
	]
	var row = ["pelvis", "spine-4", "spine-3", "spine-2", "neck", "head"]
	var hinge = hip
	var chest = Transform3D.IDENTITY
	for i in 6:
		if i:
			hinge += poses[i - 1] * (pivots[row[i]] - pivots[row[i - 1]])
		motor(i, poses[i], hinge, pivots[row[i]])
		if i == 3:
			chest = Transform3D(poses[3], hinge - poses[3] * pivots["spine-2"])
	if sail:
		# Translate the spinal chain as one before solving all four limbs.
		var offset = restrain(fleet)
		if offset.length_squared() > .0000000001:
			var dq = Quaternion(offset.x, offset.y, offset.z, .0)
			for j in 6:
				var rot = motors[j]
				var step = dq * Quaternion(rot.x, rot.y, rot.z, rot.w)
				duals[j] += Vector4(step.x, step.y, step.z, step.w) * .5
			hip += offset
			chest.origin += offset
			hinge += offset
		update_harness(fleet)
	balance_point = hip
	parts.Head.transform = Transform3D(poses[5], hinge)
	eyes = hinge + poses[5] * Vector3(0., .057, -.097)
	shoulder_line = chest * Vector3(0., .47, -.03)
	hair.step(fleet, parts.Head.transform, shoulder_line, first)
	# A splash wets the brow and upper cheeks immediately. Runoff takes
	# longer than a change of speed, including after a manual jump.
	var age = t - watered
	var wet = clampf(.151 + .426 * move + .67 * fleet.storm + .89 * fleet.splash, .0, 1.)
	dew = wet if age < -.00001 or age > .231 else maxf(wet, dew * exp(-.217 * maxf(.0, age)))
	var splash_load = maxf(fleet.splash / .294, .327 * absf(bank) * move + .127 * fleet.storm)
	var reset_fabric = age < -.00001 or age > .231
	if reset_fabric:
		fabric_wetness = wet
		runoff_age = .0
	if splash_load > last_foam + .088:
		runoff_age = .0
	last_foam = splash_load
	if not reset_fabric:
		runoff_age = minf(2.353, runoff_age + maxf(.0, age))
		fabric_wetness = maxf(
			splash_load,
			lerpf(fabric_wetness, .184 + .55 * move + .512 * fleet.storm, 1. - exp(-maxf(.0, age) * .464))
		)
	cut.set_shader_parameter(
		"suit_moisture",
		Vector4(
			runoff_age,
			fabric_wetness,
			maxf(
				splash_load,
				.911 * (1. - smoothstep(.174, 2.09, runoff_age)) * smoothstep(.78, .998, fabric_wetness)
			),
			float(not sail)
		)
	)
	watered = t
	if not first:
		face_materials[8].set_shader_parameter("dew", dew)
		if parts.Fringe.visible:
			parts.Fringe.material_override.set_shader_parameter("moisture", dew)
			if parts.Fibres.visible:
				parts.Fibres.material_override.set_shader_parameter("moisture", dew)
			for lock in hair.loose.pieces:
				lock.material_override.set_shader_parameter("moisture", dew)
		var cycle = fposmod(t + .45 * sin(.788 * t) + .238 * sin(.473 * t + .268), 3.862)
		var blink = smoothstep(.0, .074, cycle) * (1. - smoothstep(.105, .235, cycle))
		var inspection_pose = fleet.close_camera and fleet.orbit and not fleet.tracking_camera
		var ease = 1. - smoothstep(.48, 7.42, absf(fleet.speed))
		var exert = clampf(
			(
				.37 * absf(press)
				+ .31 * weight
				+ .23 * absf(bank)
				+ .75 * hit
				+ .184 * float(sail and sail_rig.kind != 0)
			),
			0.,
			1.
		)
		var squint = clampf(.149 + .051 * move + .071 * exert + .17 * hit + .032 * sin(t * .927), .038, .424)
		var angle = Vector2(
			.111 * look + .019 * tanh(8. * sin(2.83 * t)) + .009 * sin(1.334 * t), .017 * cos(1.41 * t) - .038 * hit
		)
		var relaxed = .157 + .099 * sin(t * 1.331 + .38) + .069 * cos(.719 * t)
		var smile = relaxed - .341 * exert + .162 * ease
		if fleet.pilot_shot:
			if t < 30.:
				var look_up = smoothstep(.368, .523, gaze_time)
				angle += Vector2(
					.063 - .079 * look_up + .043 * smoothstep(.934, 1.04, gaze_time), -.076 * (1. - look_up) + .003
				)
				squint += .052 + .036 * gaze_lead
				smile += .103 - .236 * smoothstep(.511, 1.27, gaze_time)
			else:
				angle += Vector2(
					-.082 + .113 * smoothstep(.105, .19, gaze_time),
					-.046 + .051 * smoothstep(.232, .345, gaze_time)
				)
				squint += .101 + .119 * smoothstep(.302, .55, gaze_time)
				smile -= .106 * smoothstep(.15, .47, gaze_time)
		if inspection_pose:
			var eye_line = fleet.portrait_fixation(parts.Head.global_transform)
			var horizontal = atan2(eye_line.x, -eye_line.z)
			var vertical = atan2(eye_line.y, Vector2(eye_line.x, eye_line.z).length())
			var arc = Vector2(horizontal, vertical)
			var attention = (1. - smoothstep(.332, .883, arc.length())) * (.118 + .87 * ease)
			var fix = Vector2(horizontal, .724 * vertical - .048).limit_length(.461)
			angle += fix * attention
			smile += attention * .241
		var jaw = .136 + .15 * exert + .097 * sin(t * 2.368 + .744) + .184 * hit
		var brow = .073 * sin(t * 1.51) + .04 * cos(1.135 * t) - .51 * exert + .117 * ease
		var action = Vector4(brow, smile, jaw, .127 * sin(t * 1.29) + .18 * look)
		face_materials[8].set_shader_parameter("expression", action)
		var closure = lerpf(squint, 1., blink)
		# The upper eyelid and lashes follow the eyeball. Keep a full seal
		# at the peak of the blink, regardless of gaze and exertion.
		var opening = clampf(.042 + .522 * angle.y, -.057, .226) * (1. - closure)
		for k in [8, 12]:
			face_materials[k].set_shader_parameter("eyelid_blend", closure)
			face_materials[k].set_shader_parameter("opening", opening)
		face_materials[9].set_shader_parameter("gaze_target", angle)
	max_reach = 0.
	for side in 2:
		var i = 1. if side == 0 else -1.
		var suffix = "R" if side == 0 else "L"
		var code = "l-" if side == 0 else "r-"
		var k = 6 + 7 * side
		var pelvis: Vector3 = pivots[code + "upper-leg"]
		var tibia: Vector3 = pivots[code + "knee"]
		var heel: Vector3 = pivots[code + "ankle"]
		var leg: Vector3 = hip + poses[0] * pelvis
		var ankle = Vector3(i * .367, .3945, .187)
		var knee_pole = Vector3(i * (.373 + .126 * absf(press)) + .197 * press, -.064 - .085 * weight, -1.)
		if sail:
			ankle = sail_rig.steps[side].origin
			knee_pole = sail_rig.leg_poles[side]
		if sail:
			knee_pole = Basis(Quaternion(Vector3.DOWN, (ankle - leg).normalized())) * knee_pole
		var knee = joint(leg, ankle, knee_pole, tibia.distance_to(pelvis), tibia.distance_to(heel))
		var foot = sail_rig.steps[side].basis if sail else Basis(Vector3.UP, -i * .058)
		var ankle_gear = parts["Boot" + suffix]
		ankle_gear.visible = true
		var thigh = armrest(tibia - pelvis, knee - leg)
		var shank = armrest(heel - tibia, ankle - knee)
		if sail:
			var facing = Basis(Vector3.UP, lumbar.y)
			var axis = (ankle - leg).cross(knee - leg)
			thigh = flex_axis(tibia - pelvis, knee - leg, facing.slerp(foot, .25), axis, .54)
			shank = flex_axis(heel - tibia, ankle - knee, facing.slerp(foot, .72), axis, .59)
		motor(k + 4, thigh, leg, pelvis)
		compliance.attach(side, hip, poses[0], chest, leg, knee, thigh)
		motor(k + 5, shank, knee, tibia)
		motor(k + 6, foot, ankle, heel)
		var socket: Vector3 = pivots[code + "shoulder"]
		var humerus: Vector3 = pivots[code + "elbow"]
		var radius: Vector3 = pivots[code + "hand"]
		var clavicle: Vector3 = pivots[code + "clavicle"]
		var origin: Vector3 = chest * clavicle
		var shoulder: Vector3 = chest * socket
		var grip = fleet.handlebars.transform * Vector3(.322 * i, .036, .058)
		var hold = fleet.handlebars.basis * Basis(Vector3.UP, -.09 * i) * Basis(Vector3.RIGHT, .191)
		var fore = hold * Vector3(.003 * i, .016, .091)
		if sail:
			grip = sail_rig.grips[side].origin
			hold = sail_rig.grips[side].basis
			fore = hold * Vector3(.003 * i, .016, .091)
		var len1 = socket.distance_to(humerus)
		var len2 = humerus.distance_to(radius)
		var shoulder_origin = shoulder
		var offset = Vector3(.003 * i, .016, .091)
		var pole = (
			Vector3(i * (.79 + .175 * weight + .113 * hit), -1. + .196 * weight, .212 + .122 * press * i)
			if not sail
			else sail_rig.arm_poles[side]
		)
		if sail:
			var shoulder_axis = (poses[3] * Vector3(i * .146, .0, -1.)).normalized()
			pole = Basis(Quaternion(shoulder_axis, (grip - shoulder).normalized())) * pole
			if sail_rig.kind == 1:
				var u = sail_rig.phase if i == sail_rig.side else 1. - sail_rig.phase
				var fling = sin(PI * smoothstep(.042, .412, u))
				pole += Vector3(i * lerpf(1.26, .576, smoothstep(.176, .282, u)), -.06, -1.56) * fling
			if sail_rig.kind == 2 and i != sail_rig.side:
				var stay = sin(PI * smoothstep(.142, .496, sail_rig.phase))
				pole += sail_rig.rig.basis * Vector3(sail_rig.side * .37, -.036, .0) * stay
		if sail:
			# The grip centre is pinned. Find a natural approach direction,
			# then roll the palm around the tangent of the wishbone.
			var bend = sail_rig.opening[side]
			var q = joint(shoulder, grip, pole, len1, len2 + .086)
			var n = (grip - shoulder).normalized()
			var radial = (q - shoulder).slide(n)
			var tangent = n.cross(radial)
			for it in 3:
				var lateral = hold.x.dot(q - grip)
				var slope = tangent.dot(hold.x)
				var turn = -.71 * lateral * slope / (slope * slope + .035)
				radial = radial.rotated(n, turn)
				q = shoulder + radial + n * n.dot(q - shoulder)
				tangent = n.cross(radial)
			pole = radial.normalized()
			var desired = (hold.transposed() * (q - grip)).normalized()
			var arm_axis = Vector2(desired.z, desired.y)
			var initial = Vector2(offset.z, offset.y).normalized()
			var elbow_roll = 2. * atan2(arm_axis.cross(initial), .198 + arm_axis.length() + arm_axis.dot(initial))
			hold = hold * Basis(Vector3.RIGHT, clampf(elbow_roll, -1.74, 1.74))
			var aligned = (hold.transposed() * (q - grip)).normalized()
			var deflect = clampf(.33 * aligned.x, -.151, .151)
			hold = hold * Basis(Vector3.UP, deflect)
			if bend > .0:
				var in_hand = (hold * offset).normalized()
				var ideal = (q - grip).normalized()
				var adjust = Quaternion(in_hand, ideal)
				hold = Basis(Quaternion.IDENTITY.slerp(adjust, .852 * bend * bend)) * hold
			fore = hold * offset
		var wrist = grip + fore
		if not sail:
			var ideal = wrist + len2 * fore.normalized()
			var gap = shoulder.distance_to(ideal) - len1
			shoulder += (ideal - shoulder).normalized() * clampf(.64 * gap, -.024, .058)
		var extension = wrist - shoulder
		var over = maxf(.0, extension.length() - (len1 + len2) * .953)
		shoulder += extension.normalized() * minf(over, .115)
		if shoulder.distance_to(wrist) < .12:
			shoulder -= extension.normalized() * (.12 - shoulder.distance_to(wrist))
		if not sail:
			# The controls fix the fingertips in place. Tuck the inside elbow
			# under braking and let the opposite arm follow the turning grip.
			var n = (wrist - shoulder).normalized()
			var off = fore.normalized().slide(n)
			pole = off + pole.normalized() * .182
		var elbow = joint(shoulder, wrist, pole, len1, len2)
		max_reach = maxf(max_reach, shoulder.distance_to(wrist) / (len1 + len2))
		record_hinge(side, shoulder, elbow, wrist)
		record_hinge(2 + side, leg, knee, ankle)
		var glove = parts["Glove" + suffix]
		glove.transform = Transform3D(hold, grip)
		var wrist_axis = (hold.transposed() * (elbow - wrist)).normalized()
		var cuff = Quaternion(Vector3(.0, -.062, 1.).normalized(), wrist_axis)
		if not sail and side == 1:
			fleet.rider_joints.tick(fleet, glove.transform, cuff)
		var thick = .0
		if sail:
			var location = sail_rig.rig.affine_inverse() * grip
			thick = 1. - smoothstep(.032, .104, Vector2(location.x, location.z).length())
			thick *= 1. - sail_rig.opening[side]
		glove.set_instance_shader_parameter("hand_shape", Vector2(i, thick))
		glove.set_instance_shader_parameter("cuff_rotation", Vector4(cuff.x, cuff.y, cuff.z, cuff.w))
		glove.set_blend_shape_value(0, sail_rig.opening[side] if sail else 0.)
		if not sail:
			var squeeze: float = controls.throttle if side == 0 else controls.brake
			glove.set_blend_shape_value(1, 1. - squeeze)
			glove.set_blend_shape_value(2, squeeze)
		# Solve the sleeves in the torso frame. In a tack the shoulders
		# pass through 180 degrees of yaw relative to the deck.
		var relative = chest.basis if sail else Basis.IDENTITY
		var collar = armrest(relative * (socket - clavicle), shoulder - origin) * relative
		var upper = armrest(relative * (humerus - socket), elbow - shoulder) * relative
		var lower_ref = upper if sail else Basis.IDENTITY
		var distal = armrest(lower_ref * (radius - humerus), wrist - elbow) * lower_ref
		motor(k, collar, origin, clavicle)
		motor(k + 1, upper, shoulder, socket)
		motor(k + 2, distal, elbow, humerus)
		motor(k + 3, distal, wrist, radius)
		contacts[side] = {
			"rest": shoulder_origin,
			"grip": grip,
			"shoulder": shoulder,
			"elbow": elbow,
			"wrist": wrist,
			"hip": leg,
			"knee": knee,
			"ankle": ankle
		}
	compliance.step(fleet, avatar.get_parent().transform)
	cut.set_shader_parameter("response", compliance.result)
	for panel in supported:
		panel.set_shader_parameter("response", compliance.result)
	for m in straps:
		m.set_shader_parameter("soaked", dew)
		m.set_shader_parameter("bone_rotations", motors)
		m.set_shader_parameter("bone_translations", duals)
	cut.set_shader_parameter("bone_rotations", motors)
	cut.set_shader_parameter("bone_translations", duals)
	cut.set_shader_parameter("joint_flex", joint_flex)
	cut.set_shader_parameter("soaked", clampf(.25 + .815 * fabric_wetness, .25, 1.))


func hook_local():
	# Spreader: same hemisphere, normalisation and 8-bit weights as the
	# vertices on the steel hook. Bind point is the centre of the rope.
	var q = Vector4.ZERO
	var d = Vector4.ZERO
	for i in 4:
		var w = [15., 65., 141., 34.][i] * signf(motors[2].dot(motors[i]))
		q += motors[i] * w
		d += duals[i] * w
	d /= q.length()
	q = q.normalized()
	var r = Quaternion(q.x, q.y, q.z, q.w)
	var shift = Quaternion(d.x, d.y, d.z, d.w) * r.inverse()
	return r * Vector3(.0, .181, -.204) + 2. * Vector3(shift.x, shift.y, shift.z)


func line_grip(fleet):
	var u: float = fleet.sailor.phase
	var release = 1. - smoothstep(.0, .103, u) if u < .5 else smoothstep(.892, 1., u)
	return smoothstep(2.86, 5.45, fleet.speed) * release


func restrain(fleet):
	# A taut harness line has two boom anchors. Its spreader lies on an
	# ellipsoid with those two foci. The curve shader rounds the bend.
	var weight = line_grip(fleet)
	if weight < .0001:
		return Vector3.ZERO
	var rig: Transform3D = fleet.sailor.rig
	var side = fleet.sailor.side * (1. if fleet.sailor.phase <= .5 else -1.)
	var first = Vector3(side * fleet.boom_height(.523), 1.224, .523)
	var last = Vector3(side * fleet.boom_height(.722), 1.224, .722)
	var half = (last - first) * .5
	var line = rig.affine_inverse() * hook_local() - (first + last) * .5
	const MAJOR = .417
	var minor_sq = MAJOR * MAJOR - half.length_squared()
	var cosine = half.dot(line.normalized()) / MAJOR
	var radius = sqrt(minor_sq / (1. - cosine * cosine))
	return rig.basis * (line.normalized() * radius - line) * weight


func update_harness(fleet):
	hook_point = hook_local()
	var sail_rig = fleet.sailor
	var frame: Transform3D = sail_rig.rig.affine_inverse()
	var contact = frame * hook_point
	var down: Vector3 = frame.basis * fleet.board.basis.transposed() * Vector3.DOWN
	var u: float = sail_rig.phase
	var pilot: float = sail_rig.side
	if u > .5:
		pilot = -pilot
	var grip = line_grip(fleet)
	for k in 2:
		var s = 1. if k == 0 else -1.
		var a = Vector3(s * fleet.boom_height(.6225), 1.224, .6225)
		var pendulum = (
			(
				down
				+ Vector3(
					.044 * s + .049 * sin(fleet.clock * 4.15 + s),
					.0,
					.075 + .079 * cos(fleet.clock * 3.37) - fleet.bank * .285
				)
			)
			. normalized()
		)
		var free = a + pendulum * .364
		free.x = s * maxf(.182, s * free.x)
		loaded[k] = grip if pilot == s else .0
		hanging[k] = free.lerp(contact, loaded[k])
	harness_lines.set_shader_parameter("windward", hanging[0])
	harness_lines.set_shader_parameter("leeward", hanging[1])
	harness_lines.set_shader_parameter("tension", loaded)
