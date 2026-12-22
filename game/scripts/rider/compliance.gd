extends RefCounted
## Relative motion of the fitted wetsuit over three compliant regions.
## The two sides sample different moving points on the solved skeleton.
## All offsets are in metres in the anatomical frame. These values are
## for this character and costume, not physiological measurements.
const COUNT = 6
const ZERO = Vector3.ZERO
const PELVIS = 0
const CHEST = 2
const QUAD = 4
const PAIRS = [1, 0, 3, 2, 5, 4]
var last = -100.
var ready_samples = 0
var last_position = Vector2.ZERO
var last_splash = .0
var mount = PackedVector3Array()
var prior = PackedVector3Array()
var filtered = PackedVector3Array()
var acceleration = PackedVector3Array()
var offset = PackedVector3Array()
var velocity = PackedVector3Array()
var result = PackedVector4Array()
var bases = [Basis(), Basis(), Basis(), Basis(), Basis(), Basis()]
var active = true
var intensity = .0
var support = .0


func _init():
	for list in [mount, prior, filtered, acceleration, offset, velocity, result]:
		list.resize(COUNT)


func reset():
	last = -100.
	ready_samples = 0
	velocity.fill(ZERO)
	offset.fill(ZERO)
	filtered.fill(ZERO)
	acceleration.fill(ZERO)
	result.fill(Vector4.ZERO)
	last_splash = .0
	intensity = .0


func attach(side: int, hip: Vector3, pelvis: Basis, chest: Transform3D, leg: Vector3, knee: Vector3, thigh: Basis):
	var hand = 1. if side == 0 else -1.
	mount[PELVIS + side] = hip + pelvis * Vector3(.091 * hand, .016, .103)
	mount[CHEST + side] = chest * Vector3(.082 * hand, .375, -.119)
	mount[QUAD + side] = leg.lerp(knee, .415) + thigh * Vector3(.046 * hand, .0, -.034)
	bases[PELVIS + side] = pelvis
	bases[CHEST + side] = chest.basis
	bases[QUAD + side] = thigh


func solve(k: int, dt: float, omega: float, damping: float, force: Vector3, cap: float):
	# Closed-form underdamped solution for constant force over this step.
	# Integration is independent of the number of camera draws.
	var beta = omega * damping
	var damped = omega * sqrt(1. - damping * damping)
	var decay = exp(-beta * dt)
	var s = sin(damped * dt) * decay / damped
	var c = cos(damped * dt) * decay
	var eq = force / (omega * omega)
	var x = offset[k] - eq
	var v = velocity[k]
	var movement = eq + x * (c + beta * s) + v * s
	velocity[k] = v * (c - beta * s) - x * (omega * omega * s)
	offset[k] = movement
	# The garment progressively tightens, without a hard-clamped flat crest.
	var d = movement / sqrt(1. + movement.length_squared() / (cap * cap))
	result[k] = Vector4(d.x, d.y, d.z, .0)


func step(game, vehicle: Transform3D):
	var t: float = game.clock
	var dt = t - last
	var pace = absf(game.speed)
	var sail: bool = game.sail
	var flight = game.fly > .0
	var jump: float = game.splash
	var reset_needed = (
		dt < -.00001 or dt > .144 or last_position.distance_to(game.pos) > maxf(.72, dt * (pace + 5.) + .62)
	)
	if not reset_needed and dt < .00001:
		return
	if reset_needed:
		reset()
	var posture = game.jet_dynamics.stand
	support = .0 if sail else 1. - smoothstep(.126, .816, posture + .716 * float(flight))
	var turn = .0
	if sail and game.sailor.kind:
		turn = sin(PI * game.sailor.phase)
	intensity = clampf(
		smoothstep(.29, 11.8 if sail else 18., pace) + .63 * turn + .7 * float(flight) + jump * 3.13, .0, 1.
	)
	# A broad heave is absorbed by the leg and seat; abrupt touchdowns
	# recruit a faster free response while loading and unloading the legs.
	var impact = smoothstep(.0, .29, jump)
	var swing = smoothstep(.0, .94, absf(game.jet_dynamics.anticipation)) if not sail else turn
	var envelope = intensity * (.417 + .583 * intensity) * (.614 + .124 * swing + .214 * impact)

	var hit = clampf((jump - last_splash) / .293, .0, 1.16) if ready_samples >= 2 else .0
	last_splash = jump
	# Linear speed carries turning acceleration. The remaining derivative is
	# local to the craft, so millimetre deltas survive the 10 km map scale.
	var lateral = Vector3(sin(game.yaw), .0, -cos(game.yaw)) * game.speed
	var heave = Vector3.UP * vehicle.origin.y
	for k in COUNT:
		var p = heave + vehicle.basis * mount[k]
		if ready_samples > 0:
			var v = lateral + (p - prior[k]) / dt
			if ready_samples == 1:
				filtered[k] = v
			var before = filtered[k]
			filtered[k] = before.lerp(v, 1. - exp(-dt * 18.86))
			acceleration[k] = (filtered[k] - before) / dt
		prior[k] = p
	ready_samples = mini(ready_samples + 1, 3)
	last_position = game.pos
	last = t
	if ready_samples < 3:
		return
	for k in COUNT:
		var a = acceleration[k].lerp(acceleration[PAIRS[k]], .163)
		var frame: Basis = vehicle.basis * bases[k]
		var local = frame.transposed() * (-a)
		var force = local.limit_length(46.) * envelope
		var impulse = frame.transposed() * Vector3.DOWN * hit
		if k < CHEST:
			var hold = 1. - .29 * support
			velocity[k] += impulse * .272 * hold
			solve(
				k,
				dt,
				TAU * (3.37 + .352 * support),
				.421 + .071 * support,
				force * Vector3(.231, .432, .294) * hold,
				.0168 * hold
			)
		elif k < QUAD:
			# The flotation vest spreads the impulse across the breastplate.
			var hold = 1. if sail else .641
			velocity[k] += impulse * .233 * hold
			solve(
				k,
				dt,
				TAU * (3.43 if sail else 4.072),
				.422 if sail else .538,
				force * Vector3(.218, .395, .287) * hold,
				.0134 if sail else .0076
			)
		else:
			velocity[k] += impulse * .196
			solve(k, dt, TAU * 4.463, .47, force * Vector3(.227, .148, .312), .0098)
	if not sail:
		result[0].w = 1.
